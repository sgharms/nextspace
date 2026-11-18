# Terminal VT engine on FreeBSD

Terminal uses libghostty-vt for the terminal state machine while retaining
its GNUstep/back-art view, PTY handling, selection, scrollbar and font preferences.
The Linux parser remains available for comparison and builds without Ghostty.

## Build

`freebsd/build.sh SOURCE_DIRECTORY PREFIX` builds the pinned VT library.
It pins Ghostty to `74d0c72fd9318ad3ab95bfb56f6c2d995e267e2e`, the last
revision before the Zig 0.16 transition, and requires Zig **0.15.2** (`zig015`).
The helper verifies the revision and compiler instead of following `main`.
It produces the C headers, static archive and shared library under PREFIX.
The only Zig build artifact enabled is libghostty-vt; SIMD is disabled for
this portable FreeBSD build.

The terminal-state C API is not in the v1.3.1 application release. Current
Ghostty main uses a newer compiler and has a different API. Updating this pin
requires checking both the C API and the adapter tests.
