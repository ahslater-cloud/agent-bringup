"""Example: RC low-pass into a unity-gain buffer. Run from any folder; writes ./RC_Buffer/."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "scripts"))
from inkschem import Sch

s = Sch("RC_Buffer")
Y = 60                                                   # signal row
vin = s.node("Vin", 20, Y)
r = s.place("res", "R1", 40, Y, pin="1")
j = s.dot(76, Y)
c = s.place("cap", "C1", 76, Y + 12, pin="2")
g = s.place("GND", "G1", c["1"][0], c["1"][1] + 6, pin="1")
a = s.place("DiffAmp", "A1", 104, Y, pin="in_plus")
out = a["out"]
k = s.dot(out[0] + 12, out[1])
vout = s.node("Vout", k[0] + 22, k[1])

s.wire((vin[0] + 2.25, Y), r["1"])
s.wire(r["2"], j); s.wire(j, a["in_plus"])
s.wire(j, c["2"]); s.wire(c["1"], g["1"])
s.wire(out, k); s.wire(k, (vout[0] - 2.25, vout[1]))
yf = a["in_minus"][1] + 24                                # feedback on its own lower row
xf = a["in_minus"][0] - 10
s.wire(k, (k[0], yf), (xf, yf), (xf, a["in_minus"][1]), a["in_minus"])

s.label(vin[0], Y - 7, "V_in"); s.label(vout[0], vout[1] - 7, "V_out")
s.label((r["1"][0] + r["2"][0]) / 2, Y - 8, "1 kΩ")
s.label(c["1"][0] - 9, Y + 24, "1 nF", anchor="end")
s.save((6, 34, 176, 76))
