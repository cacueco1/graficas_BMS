"""Patch Main.qml to wire BMS analysis chart X axis to container.useTime.

Replaces the pattern:
    var xvals = []
    for (var k = 0; k < yvals.length; k++) xvals.push(k)

With:
    var xvals = bmsAnalysisContainer.xArray(src)

And a secondary variant with `for (k =` (no `var`). Also swaps every
`showTimeAxis: false` in cell-based pyqtgraph chart blocks to
`showTimeAxis: bmsAnalysisContainer.useTime`, but only in the BMS analysis
section and leaving the balancing bar charts (F5 C2C/P2C) untouched.
"""
import re, io, sys

PATH = r"c:\Users\joseaar\OneDrive - Cox\Escritorio\graficas\src\qml\Main.qml"
with io.open(PATH, "r", encoding="utf-8") as f:
    txt = f.read()

orig = txt

# 1) Replace the x-values loop with a helper call.
#    Allow `var k` or plain `k`.
pat_loop = re.compile(
    r"var xvals = \[\]\n(\s*)for \((?:var )?k = 0; k < yvals\.length; k\+\+\) xvals\.push\(k\)"
)
txt = pat_loop.sub(lambda m: f"var xvals = bmsAnalysisContainer.xArray(src)", txt)

# 2) Replace all `showTimeAxis: false` with the wired version, EXCEPT the two
#    balance bar charts F5 (which use cell ID on the X axis).
#    Strategy: process occurrences and skip those whose chartKey contains "f5".
pattern = re.compile(r"showTimeAxis: false")
lines = txt.splitlines(keepends=True)

out = []
i = 0
while i < len(lines):
    line = lines[i]
    if "showTimeAxis: false" in line:
        # Look ahead / back a few lines to find the chartKey
        window = "".join(lines[max(0, i - 12): i + 3])
        if "bms_f5_" in window:
            out.append(line)  # keep as is
        else:
            out.append(line.replace("showTimeAxis: false",
                                    "showTimeAxis: bmsAnalysisContainer.useTime"))
    else:
        out.append(line)
    i += 1

txt = "".join(out)

if txt == orig:
    print("NO CHANGES")
    sys.exit(1)

with io.open(PATH, "w", encoding="utf-8") as f:
    f.write(txt)
print("Patched Main.qml")
