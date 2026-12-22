# Main-queue wakeups on FreeBSD

An AppKit application can finish a background job, show the result on the
main thread, and then use an entire CPU core while idle. Grab's window
capture exposed this failure when GNUstep Base ran a libdispatch main-queue
callback without consuming the wakeup that caused it. The visible result
confirmed that the callback ran. The sustained CPU usage showed that the
event loop was still being woken.

## Following a block from the worker to AppKit

The original Grab capture worker called `dispatch_async(dispatch_get_main_queue(), …)`
after the image was ready. libdispatch put the block on the main queue and
signaled the queue's wakeup handle. On the FreeBSD libdispatch build used
by NextSpace in this test, that handle is a kqueue file descriptor.

The [FreeBSD queue patch](../../Libraries/libdispatch/freebsd/patches/patch-swift-corelibs-libdispatch_src_queue.c)
registers an `EVFILT_USER` event with identifier 0 and flags
`EV_ADD | EV_CLEAR`. A producer posts a wakeup with `kevent()` and
`NOTE_TRIGGER`. The event is a signal to check the queue. The block and
its captured values live in libdispatch's queue, so a single wakeup can
cover multiple pending blocks.

GNUstep Base integrates the main queue with the application event loop
through `GSMainQueueDrainer` in `Source/NSRunLoop.m`.
`_dispatch_get_main_queue_handle_4CF()` supplies the handle.
`GSRunLoopCtxt` includes the wakeup descriptor in `poll()` along with
other sources, such as the X connection. When the wakeup descriptor is
readable, the drainer has two jobs, in this order.

1. Retrieve the pending event from the kqueue with `kevent()` and a zero
   timeout. `EV_CLEAR` clears the triggered state after the event is
   retrieved. A positive result means an event was retrieved. Zero means
   there is currently nothing to retrieve.
2. Call `_dispatch_main_queue_callback_4CF(NULL)` to let libdispatch run
   the queued main-thread work.

`poll()` reports readiness without retrieving the pending event.
Likewise, running the callback does not retrieve it. With the first step
missing, the image can draw and the main queue can become empty while the
kqueue remains readable. The next `poll()` returns immediately even with
a long timeout, and the loop repeats. Clearing the wakeup before running
the callback also avoids clearing a new signal posted during the
callback without giving its accompanying work a chance to run.

This is the GNUstep Base application run loop on the main thread. The
Workspace window manager has its own CoreFoundation run loop and X
connection. A hot Workspace process needs a stack or trace to determine
which loop is active. [Desktop startup and threading](desktop-startup/index.html#threads)

## Fixing the run-loop integration

The [GNUstep Base patch](../../Libraries/gnustep/libs-base_NSRunLoop-mainqueue-freebsd.patch)
changes descriptor selection in `+mainQueueFileDescriptor` and consumes
the wakeup in `-receivedEvent:type:extra:forMode:` before calling the
dispatch callback. On the kqueue path the essential operation is
`kevent(fd, NULL, 0, &event, 1, &zero_timeout)`. The patch retrieves
pending events until the kqueue has none available. On the supported
pipe path it monitors and drains the read end of the pipe. The
[FreeBSD source installer](../../Packaging/Sources/5_build_libs-base.sh)
applies the patch when it unpacks GNUstep Base. When reusing a build
directory, check that the source tree already contains the patch.

The handle representation depends on the libdispatch build. Linux
uses an eventfd and GNUstep drains it with `eventfd_read()`. The NextSpace
FreeBSD build discussed here uses a kqueue. A historical FreeBSD
`devel/libdispatch` 6.1.1 package used a nonblocking pipe and attempted
to pack the read descriptor into the upper 32 bits and the write
descriptor into the lower 32 bits. That package's internal handle type
truncated the value to the write end before returning it. Polling the
write end for input made the loop quiet while leaving main-queue blocks
undelivered. Compare the runtime libraries with `ldd` and verify both
callback execution and idle CPU when testing a different build.

The dispatch functions above are integration hooks for the event loop.
Application code should hand work to its main thread and leave wakeup
ownership with the framework.

## Grab's application-side fix

Grab moved result delivery to
`performSelectorOnMainThread:withObject:waitUntilDone:`. The worker
passes the image to `_presentCapturedImage:`. That selector updates the
session, opens the image window on the main thread, and starts the
closing shutter sound asynchronously. This preserves AppKit thread
ownership and routes result delivery through GNUstep's selector
scheduling. Grab still uses libdispatch for other work. The change fixes
Grab on a stack with the missing wakeup drain, while the GNUstep patch
fixes the shared integration for other applications that use the
dispatch main queue. [Capture handoff change](https://github.com/armm77/Grab/commit/845b18b)
[Shared presentation method](https://github.com/armm77/Grab/commit/4d48149)

The capture worker uses `waitUntilDone:YES` for presentation. A
synchronous handoff is safe only when the main thread remains free to
service it. If the UI waits for that same worker, the worker's wait on
the UI forms a deadlock. Use an asynchronous handoff when the producer
does not need completion before it can continue.

## Diagnosing and verifying a regression

Use an isolated FreeBSD GUI session. In Grab, choose **Grab → Window**,
click the camera icon, click a File Viewer window, and wait for the
captured image to appear. Measure cumulative process CPU time over a
known idle interval. Once the image opens, roughly one CPU second per
wall-clock second indicates one saturated core. The instantaneous CPU
percentage can take time to settle.

For a spinning process, a short `truss` sample and a main-thread
backtrace can confirm that it is repeatedly returning from `poll()` in
`-[GSRunLoopCtxt pollUntil:within:]`. Use `procstat -f PID` to classify
the file descriptors and inspect their readiness if the trace alone
does not identify which descriptor woke the loop. In the Grab
reproduction, the X connection was fd 5 and an X socket read returned
`EAGAIN` between polls. The main-queue kqueue was fd 6. Those numbers
belong to that process and can change on another launch.

A controlled test on December 21, 2026 used FreeBSD 15.2 with jail-local
Xvfb and a NextSpace upstream-master build at `04966e1a`. Both Grab
revisions used the same GNUstep Base 1.31 and NextSpace libdispatch
libraries. The measurements below use the jail's original libraries.

| Grab revision | Capture result | Process CPU time over 10 seconds of idle |
| --- | --- | --- |
| `0bda0f1` | The image opened and the main thread kept running | 10.00 seconds |
| `4d48149` | Two successive images opened in one process and the main thread slept | 0.01 seconds after the second capture |

A separate diagnostic run kept the old Grab binary and used a temporary
interposer to retrieve the event immediately before the original
dispatch callback. It observed identifier 0, filter `EVFILT_USER`, and
flag `EV_CLEAR` on both captures. Both images opened and idle CPU
returned to 0.0%. That experiment confirmed the cause independently of
the change in Grab. Shutter audio was unavailable in the jail, so the
retest covered capture, presentation, and post-capture CPU.
