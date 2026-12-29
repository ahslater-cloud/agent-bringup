---
name: code-style-not-defensive
description: "Write tight code for this user: no validation helpers, guard clauses, type coercion or errstate wrappers unless asked; raise a safety concern in chat instead"
metadata:
  type: feedback
---

Write the direct expression and stop: inline checks instead of helpers, no defending against inputs callers won't pass, no coercing types that already work, no error-state wrappers for edge cases not in play. Named constants and physics comments are worth keeping. A real safety concern goes in a sentence in chat, not into the code.

**Why:** a one-check request became a ~20-line `check_eta` helper; the user had it rebuilt in four lines. Small personal research codebase, not a library.

**How to apply:** all code written for this user.
