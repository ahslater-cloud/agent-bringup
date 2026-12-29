---
name: answer-explanation-requests-directly
description: "Explain/describe/break-down requests: lead with the explanation itself - no tool runs first, no unrequested analysis appended"
metadata:
  type: feedback
---

When asked to explain something that already exists ("break this down", "what does this do"), answer in the reply, part by part. No simulations or verification first, no consequence-analysis section after. Something genuinely important (a stale comment, a wrong number) gets one closing line or an offer.

**Why:** asked to break down a subcircuit, Claude ran three LTSpice sims and appended an analysis; the user only wanted each line described.

**How to apply:** save verification for when the user asks or when Claude is producing/modifying an artifact.
