"""Training B: a skippable level that shows every job and hazard of levels 06 to 10 once.

Each station is one job. Its gate opens when the job is done, and a hazard station starts at a checkpoint,
so a hit knocks the hero back to the start of that station. The rack station puts the parts so that the
first one taken has to be swapped for the chassis.
"""

from tools.levels.expansion import WorkLayout
from tools.levels.training import gate

HEADER = {
    "name": "Training B",
    "sla_seconds": 600,
    "par_seconds": 300,
    "music": "level1",
    "background": "cooling-gallery",
    "training": True,
    "visual_cues": True,
    "gates": [{"x": 34, "task": "cable"}, {"x": 64, "task": "cool"}, {"x": 98, "task": "leak"},
              {"x": 121, "task": "rack"}, {"x": 139, "task": "branch"}, {"x": 162, "task": "fire"}],
    "tasks": [
        {"id": "cable", "type": "run_cable", "required": True, "label": "Run a cable",
         "sites": [[18, 18], [24, 18], [30, 18]], "resources": [{"kind": "spool", "cell": [12, 18]}]},
        {"id": "cool", "type": "restore_cooling", "required": True, "label": "Restore cooling",
         "sites": [[48, 18], [54, 18]], "resources": [{"kind": "filter", "cell": [42, 18]}],
         "effect_cells": [[60, 18]]},
        {"id": "leak", "type": "contain_leak", "required": True, "label": "Contain a leak",
         "sites": [[78, 18], [84, 18]], "resources": [{"kind": "seal", "cell": [72, 18]}],
         "effect_cells": [[column, 18] for column in range(88, 97)]},
        {"id": "rack", "type": "assemble_rack", "required": True, "label": "Assemble a rack", "require_swap": True,
         "sites": [[117, 18]],
         "resources": [{"kind": "chassis", "cell": [109, 18]}, {"kind": "psu", "cell": [106, 18]},
                       {"kind": "dimm", "cell": [112, 18]}]},
        {"id": "branch", "type": "restore_power", "required": True, "label": "Restore power",
         "sites": [[135, 18]], "resources": [{"kind": "fuse", "cell": [129, 18]}]},
        {"id": "fire", "type": "extinguish_fire", "required": True, "label": "Put out a fire",
         "sites": [[153, 18]], "resources": [{"kind": "extinguisher", "cell": [147, 18]}],
         "effect_cells": [[157, 18]]},
    ],
}


def build():
    L = WorkLayout(170)
    low = L.stand
    # Run a cable: one spool, three points in order.
    L.checkpoint(8)
    L.go(12)
    L.action()
    for column in (18, 24, 30):
        L.go(column)
        L.action()
    gate(L, 34)
    # Restore cooling: the heat vent past the fan stops once the fan runs.
    L.checkpoint(38)
    L.put(60, low, "v")
    L.go(42)
    L.action()
    L.go(48)
    L.action("interact")
    L.go(54)
    L.action()
    L.go(48)
    L.lock("TB/cool")
    L.pressure("TB/cool")
    gate(L, 64)
    # Contain a leak: the liquid is deadly until the leak is drained.
    L.checkpoint(68)
    for column in range(88, 97):
        L.put(column, low, "~")
    L.go(72)
    L.action()
    L.go(78)
    L.action()
    L.lock("TB/leak")
    L.go(84)
    L.pressure("TB/leak")
    gate(L, 98)
    # Assemble a rack: the part taken first is swapped for the chassis.
    L.checkpoint(102)
    L.go(106)
    L.action()
    L.go(109)
    L.action()
    L.go(117)
    L.action()
    L.go(106)
    L.action()
    L.go(117)
    L.action()
    L.go(112)
    L.action()
    L.go(117)
    L.action()
    L.action("interact", 1.7)
    gate(L, 121)
    # Restore power.
    L.checkpoint(125)
    L.go(129)
    L.action()
    L.go(135)
    L.action()
    L.action()
    L.balance("branch")
    gate(L, 139)
    # Put out a fire.
    L.checkpoint(143)
    L.put(157, low, "f")
    L.go(147)
    L.action()
    L.go(153)
    L.sweep("TB/fire")
    gate(L, 162)
    L.exit(166)
    L.trim(170)
    return L, HEADER


if __name__ == "__main__":
    L, header = build()
    L.write("TB-training-b", header)
