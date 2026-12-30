---
name: sim-results-sanity-check
description: "Before interpreting any SPICE result, check it against each part's datasheet ratings and model fit range; a result outside them is invalid, not a finding. Never infer a circuit should cut off because the signal band ends"
metadata:
  type: feedback
---

Before reporting or interpreting any simulation result (LTspice, numpy solver, any model), check it against the component parameters:
- Each part's rated range (bandwidth, frequency, voltage, current, temperature) and the range its model was fitted or validated over.
- If a feature of the result (a peak, a pole, a gain, a swing) depends on a part operating outside that range, say the result is invalid there
  and stop. Do not explain the feature, quote its numbers, or build conclusions on it.
- State the valid range alongside any plotted or quoted result.

Separately: a circuit's frequency response need not cut off just because the signal has no content past some frequency. Judge a response
against what the circuit must do, not against the signal band.

For a feedback loop, also check what the models leave out:
- Refer every offset to one node and compare it with the largest signal available there. Lowering a gain ahead of an offset raises it at the input.
- Repeat this check after every gain or time constant change, even when crossover and phase margin stay the same.
- Say whether a figure uses typical or maximum values, and which conclusions change between them.

**Why:** Claude explained a response peak far above a part's rated frequency, where its lumped model had never been fitted.
That alone disqualified the result. Claude then called it a problem that the response does not roll off above the signal band, which
was also wrong.

**How to apply:** every sim run or result read, including the user's pasted logs; LTspice detail in the ltspice-circuit-design skill.
Related: [[confirm-plot-is-live-data]].
