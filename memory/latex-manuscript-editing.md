---
name: latex-manuscript-editing
description: "Manuscripts: edit ONLY when asked (questions get chat answers); review = errors only; Claude writes NO prose (user's ban); few labels; never report compile status"
metadata:
  type: feedback
---

Rules for the user's LaTeX manuscripts (papers, reports, etc.):

- **Edit only when asked.** A question, a disputed line or "is this right?" gets a chat answer; propose a change and wait. When asked to edit, change only what was named: no adjacent fixes or rewording. A figure request touches only the figure (script, PDF, the Fig\ copy), never the .tex that includes it (no width/caption tweaks).
- **Claude writes no prose in the user's manuscripts** (supersedes the old `[Claude]`-prefix and drafting-in-chat rules): no sentences, lead-ins, captions or headings, not even as chat drafts.
- **"Review" / "check" = errors only:** wrong math, typos, broken LaTeX. No suggestions or style notes. No errors -> say so in one line.
- **Existing `[Claude]` markers** in older text show which prose Claude wrote. Leave them alone.
- **LaTeX comments are exempt:** write them freely, unmarked (scaffolding notes, placeholders). A ban on "writing" in a document bans authoring prose, not building structure (`\input` masters, preamble, commented placeholders).
- **Label only equations that are referenced** (or about to be). Leave the user's own unused labels alone; check new labels don't collide.
- **Never report compile status.** Compile and check the log yourself; mention it only when there is a real error or overfull box needing a decision.
- **Two IEEEtran title blocks in one document:** IEEEtran ends `\maketitle` with `\let\maketitle\relax`, so a second call silently does nothing. Before the first, `\let\IEEEsavedmaketitle\maketitle` and `\let\IEEEsavedatmaketitle\@maketitle`; restore both before the second.

**Why:** Claude had edited manuscripts without being asked, offered suggestions when only errors were wanted, and labeled every equation.

**How to apply:** any `.tex` the user authors. Related: [[report-style]], [[preferences-are-not-retroactive]].
