---
name: pptx-native-equations
description: "Slide equations must be native editable PowerPoint math, not images: UnicodeMath text + ExecuteMso EquationInsertNew/EquationProfessional via COM"
metadata:
  type: feedback
---

Build every slide equation as a native PowerPoint equation the user can click and edit, not a LaTeX/mathtext image.

**Method (COM, deck open live):** add a textbox per display line; set its text to UnicodeMath linear format; `ActiveWindow.View.GotoSlide(n)`, `ActiveWindow.Panes(2).Activate()`, select the text range, `CommandBars.ExecuteMso('EquationInsertNew')` then `ExecuteMso('EquationProfessional')`, unselect; set font size after conversion.

**Linear-format rules:** group with 〖 〗 (U+3016/7), because spaces do not end a fraction: `〖1/2〗 C_(EOM) 〖1/N^2〗`. N-ary operand marker ▒ (U+2592) after the limits: `∑_(i=1)^(N-1)▒`. Overbar `¯(E_(added))`. Multi-letter subscripts in parentheses.

**Gotchas:** ExecuteMso with no live selection inserts empty "Type equation here." boxes: delete them. Selection fails with E_FAIL unless the slide pane is active. PowerShell variables are case-insensitive (`$S` overwrites `$s`).

**How to apply:** any new or edited slide equation. Related: [[slide-metric-cards]], [[never-close-user-open-files]].
