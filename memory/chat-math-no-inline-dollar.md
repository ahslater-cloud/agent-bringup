---
name: chat-math-no-inline-dollar
description: "Chat math: never inline $..$; only a single-line $$..$$ alone on its line renders; 3+ term expressions go in $$, Unicode for symbols in passing"
metadata:
  type: feedback
---

Only a `$$ ... $$` block **alone on one source line** renders in chat. Multi-line blocks and blocks sharing a line with prose (even one lead-in word) break and get mangled as markdown.

- Inline `$...$` never renders (paired `_` subscripts get eaten as italics). The four inline workarounds tried (`_`, `\_`, mid-line `$$`, `\sb`) all failed; don't offer any.
- Expressions of **3+ terms** (count both sides of relations, every link in chains) go in a `$$` block. Symbols in passing use Unicode: cos φ, α, N_LO, ⟨â†â⟩.
- No multi-line environments (`aligned`, `cases`, `matrix`, `gathered`): one single-line `$$` block per step.
- Rejected: code blocks of symbols, whole equations in Unicode. Declined: equation numbering, "where…" symbol lists.
- Math that truly exceeds `$$` blocks: [[chat-math-widget-fallback]].
- Outside chat use the medium's real math (KaTeX/MathJax in HTML, OMML in Word, LaTeX environments).

**Why:** broken repeatedly; e.g. an inline `$\hat a_{LO}$` reached the user with its subscripts stripped.

**How to apply:** before sending any reply with math, check every `$`; a single `$` anywhere means the reply is broken.
