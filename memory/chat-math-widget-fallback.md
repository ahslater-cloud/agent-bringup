---
name: chat-math-widget-fallback
description: "Math too complex for a $$ block: show_widget in SVG mode (not HTML+KaTeX), hand-typeset; never call the visualize read_me first"
metadata:
  type: reference
---

Use `show_widget` only when the math genuinely exceeds single-line `$$` blocks ([[chat-math-no-inline-dollar]]): equations mixed with drawn elements, or an interactive derivation.

- **SVG mode, not HTML+KaTeX.** Widget scripts run only after streaming ends, and KaTeX must then fetch CSS/JS from cdnjs; a raw `<svg>` needs no script or network and renders progressively.
- Hand-typeset: `font-family="Georgia, 'Times New Roman', serif"`; variables italic, function names (cosh, sinh) upright; fraction bar as a `<line>` with numerator/denominator centered on one axis; superscripts `<tspan font-size="17" dy="-10">` then `<tspan dy="10">` back to baseline; `−` (U+2212) not a hyphen; fill `var(--text-primary)` for dark mode; `role="img"` with `<title>` and `<desc>`.
- **Do not call the visualize server's `read_me` first:** it returns ~63k characters and overflows. Saved copies exist under the session folders' `tool-results/` if ever needed.

**Why:** HTML+KaTeX widgets paint late or not at all; the read_me call wastes a round trip.

**How to apply:** reach for this only after confirming a `$$` sequence can't carry the math.
