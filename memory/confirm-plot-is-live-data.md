---
name: confirm-plot-is-live-data
description: "A plot file in the user's folders may be stale or idealized: confirm it is current data before writing analysis around it; measure a disputed slope from the pixels"
metadata:
  type: feedback
---

Treat a plot file as unknown vintage: before writing captions or results around its numbers, confirm with the user it is the current data. If it disagrees with the user's bench observation, the bench wins; flag the file.

To settle a disputed slope, extract it: PIL, classify trace pixels by color, find the axis frame, calibrate on gridlines/limits, mask the legend, fit dB vs log f; validate against a known annotation.

**Why:** a plot file in a report folder fit to a different slope than the one the user measured on the bench.

**How to apply:** any figure Claude did not generate this session.
