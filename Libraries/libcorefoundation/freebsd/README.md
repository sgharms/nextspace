# FreeBSD hybrid CoreFoundation

`Packaging/Sources/1_build_libcorefoundation.sh` builds a hybrid
CoreFoundation on FreeBSD instead of plain `trunkmaster/apple-corefoundation`.

## Why

trunkmaster's CF carries its own `CFFileDescriptor` implementation (its
commit "Added implementation of CFFileDescriptor", patch 0002 in its series).
On FreeBSD that implementation busy-spins: its libdispatch `READ` source on
the X11 connection fd re-signals the CFRunLoop source every pass, so
`__CFRunLoopRun` never reaches its blocking wait (`__CFRunLoopDoSources0`
runs ~1M×/s). Workspace pegs a core at idle.

## What is built instead

1. Base: `swiftlang/swift-corelibs-foundation` at `swift-5.10.1-RELEASE`,
   its `CoreFoundation/` subtree, plus the FreeBSD ports(7) CF patches
   (`patches/patch-swift-corelibs-foundation_CoreFoundation_*`, vendored from
   `lang/swift510`). This base carries the working BSD `CFRunLoop` /
   `CFFileDescriptor` path.
2. trunkmaster's own edits (`dbca8c7d..9e27fa55`) layered on top with
   `git apply --reject`, **minus** `0002-Added-implementation-of-CFFileDescriptor`.
3. `patches/0001-CoreFoundation_RunLoop.subproj_CFFileDescriptor.h.patch` —
   widens the CFFileDescriptor.h guard to `TARGET_OS_BSD`.

This mirrors the CoreFoundation that `developer-release-1.03` ships (its
`Installer/FreeBSD/1_build_libcorefoundation.sh`). This adaptation differs
deliberately in two ways: it sources the base from the release tarball +
vendored patches rather than driving the full `lang/swift510` port through
`bsdmake patch`, and it does NOT rebuild/reinstall libdispatch (the existing
stage-0 libdispatch is kept, so the main-queue drainer fix is undisturbed).

## Prefix note

Installs under `/usr/NextSpace` to match the rest of this Packaging build.
Migrating the whole tree to `/usr/local/NextSpace` (FreeBSD convention, what
developer-release-1.03 uses) is tracked separately in TODO.md.
