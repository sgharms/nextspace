# Terminal parser review

## b48e6fc8 — optional Ghostty VT backend

This adds a pinned libghostty-vt build and a TerminalParser adapter. TerminalView
selects the adapter when available and continues to support TerminalParser_Linux
when the optional backend is disabled or unavailable. Ghostty interprets terminal
escape sequences and supplies cell and mode state. TerminalView still handles
drawing through GNUstep. Review backend selection, state synchronization, and
the adapter tests for cursor movement, screen updates, and terminal replies.

## 8009d9af — Unicode and full RGB rendering

This builds on the adapter by carrying grapheme clusters, cell widths, and RGB
attributes from its grid into TerminalView. It adds fallback glyph rendering
and updates selection, search, and history to account for multi-codepoint
cells. Users can display combining characters, wide glyphs, and emoji and copy
the underlying text. True-color applications retain their RGB colors. Review
cell ownership, wide-cell boundaries, selection offsets, and redraws where
only the color changes. UNICODE.md and FULL-COLOR.md describe the behavior and
test coverage.
