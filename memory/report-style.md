---
name: report-style
description: "Reports: terse, figure-driven LaTeX (.tex, user edits in TeXworks); ~3 high-level top bullets, 1-3 sentences per section, every symbol defined; design reports add datasheet tables + per-layer copper PDF"
metadata:
  type: feedback
---

Reports are very terse and rely on figures.

- **Top = bulleted status list**, no abstract. High level: one takeaway per bullet, at most one headline number, a caveat where data is thin (user cut a 7-bullet summary to 3). Detail goes in the body.
- **Each section: 1-3 plain sentences** saying how it was done or what was seen, pointing at a figure. At most one key equation per topic, stated not derived.
- **Captions are short labels.** No results tables, Results recap, Next Steps, or interpretive asides (raise those in chat). `~` approximations and blunt statements are fine.
- **Define every symbol** used in equations, figures, tables and captions inside the report, preferably with a labeled block diagram; a figure reused from another report must carry its own definitions.
- **Design reports (boards):** summary = circuit performance only (input DC level, gains, input range, impedance, noise), one bullet each; parts/checks/process go in the body or chat. Include **Absolute Maximum Ratings** and **Electrical Characteristics** tables, general equations in a Notes column (overrides "no tables").
- **Board design docs: no commentary at all**. Body text matches the user's summary style, e.g. "**<Port>:** <main part and function>, <connector>": one bold-labeled fragment per item, no sentences, no explanations, no provenance ("copied from", "test-board values"), no interpretation of sims. Figures, equations, tables and symbol-only captions carry the content. Name parts generically in text, tables and captions ("micro coax", "transformer balun", "diff amp", "+3V3 LDO"), never by reference designator (J2, U3, R6); symbols that a figure labels (R_1, C_SET) may be used in equations and tables.
- **No packed definition runs.** Never string values, definitions or pin connections together in a paragraph with commas, semicolons or "=". Pick the form by content:
  - 3+ symbols with values: one table per section (Symbol, Nominal, limits, Definition). List each symbol once, not again under every equation.
  - 1-2 symbols: one short "where" line under the equation.
  - Component values already shown in a figure: do not repeat them in running text. A compact symbol table that maps equation symbols to values and tolerances may include them. Every symbol a table or equation uses for a drawn part is labeled in the figure next to its value ([[figure-style]]).
  - Pin or strap connections: table, pins as rows, parts as columns. A cell for every part, so no "Both:" or "alike".
  - Computed results per rail, channel or case: table, cases as rows.
  - A relation between quantities: equation, not words.
  - Unrelated facts: one bold-labeled bullet each, one fact per bullet.
  - Captions: name the figure and define at most ~3 symbols; more go in a table.
  - Check before delivering: any text line or caption with 3+ "=" signs, or that covers two topics (values and wiring), gets restructured.
- **After a value change**, search the figure scripts, plot legends, tables, bullets and captions for the old value, then look at the rendered pages. Values typed into a drawing do not show up in a text search of the report.
- **Final board reports ship a per-layer copper PDF** (one page per copper layer, board outline, cropped, labeled; kicad-cli `pcb export pdf --mode-multipage`), next to the report.
- **Format:** `.tex` built with pdflatex, plain sections and figures, easy to hand-edit. No Quarto/Markdown. The user edits between turns, so re-read before changing.
- **Design-decision reports hold only the user's ideas**: record decisions the user stated; no Claude rationale, recommendations, TBD flags or "Basis" commentary. Raise Claude's views in chat.
- Additions: figure plus a sentence or two, `[Claude]`-marked ([[latex-manuscript-editing]]). Default to less text.

**Why:** the user rewrote Claude's drafts down to this, deleting abstracts, tables and explanations, and edits the LaTeX by hand.

**How to apply:** every technical report.
