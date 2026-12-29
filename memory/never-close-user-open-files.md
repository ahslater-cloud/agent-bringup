---
name: never-close-user-open-files
description: "Never close a deck/document the user has open (even unmodified) to overwrite it; write the next version file (_v3, _v4) instead"
metadata:
  type: feedback
---

When a file Claude regenerates is open in the user's app (PowerPoint, Word, PDF viewer), never close it through COM or otherwise to free the lock, even if it shows no unsaved changes. Write to the next version name (`_v3`, `_v4`) and tell the user.

**Why:** Claude closed and reopened the user's deck in PowerPoint to rebuild it; PowerPoint dropped its RPC connection and restarted.

**Exception, open PowerPoint decks:** separate decks don't work for the user, so edit the deck **live through COM** (GetActiveObject, match the presentation by FullName); the open deck is the source of truth, not any generator script. Never close or save it; the user saves.

**How to apply:** any rebuild of a file the user may be viewing; exporting slide images through COM from a separate scratch copy is fine (open/close only that copy). Related: [[external-process-automation-safety]].
