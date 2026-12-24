"""Training A: a skippable level that shows every element of levels 01 to 05 once.

Each station is one element. A job station ends in a gate that opens when the job is done; a hazard station
starts at a checkpoint, so a hit knocks the hero back to the start of that station.
"""

from tools.levels.layout import Layout

HEADER = {
    "name": "Training A",
    "sla_seconds": 600,
    "par_seconds": 300,
    "music": "level1",
    "background": "cold-aisle",
    "training": True,
    "gates": [{"x": 80, "task": "r1"}, {"x": 94, "task": "d24"}, {"x": 112, "task": "f1"},
              {"x": 126, "task": "c3"}, {"x": 142, "task": "s1"}],
    "tasks": [
        {"id": "r1", "type": "repair", "at": ["A"], "required": True, "label": "Repair rack"},
        {"id": "d24", "type": "diagnose_repair", "at": ["B"], "required": True, "label": "Diagnose rack"},
        {"id": "f1", "type": "fetch", "at": ["F"], "part_at": "D", "part": "psu", "required": True, "label": "Fit the part"},
        {"id": "c3", "type": "reseat", "at": ["G"], "required": True, "label": "Reseat cable"},
        {"id": "s1", "type": "reboot", "at": ["H", "J", "K"], "required": True, "label": "Throw switches"},
    ],
}


def gate(L, col):
    for row in range(L.stand - 2):
        L.put(col, row, "#")


def build():
    L = Layout(240)
    S = L.stand
    L.start(2)
    # Run, then jump.
    L.checkpoint(18)
    L.run_to(L.cx(18))
    L.pit(24, 26)
    # Ladder up and over a block.
    L.run_to(L.cx(33))
    L.ladder(36, 7, 37, 46)
    for x in range(41, 44):
        for row in range(8 + 1, S + 1):
            L.put(x, row, "#")
    L.run_to(L.cx(48))
    # Lift up and over a block.
    L.run_to(L.cx(52))
    L.lift_up(54, 56, 63)
    L.run_to(L.cx(66))
    # Repair a rack.
    L.rack(72, S, "A", settle=0.2)
    gate(L, 80)
    L.run_to(L.cx(82))
    # Diagnose, then repair.
    L.rack(86, S, "B", "diagnose", "i/0.1 i i 0.6", settle=0.2)
    gate(L, 94)
    L.run_to(L.cx(96))
    # Fetch a part and fit it.
    L.part(100, S, "D")
    L.rack(106, S, "F", "deliver", settle=0.2)
    gate(L, 112)
    L.run_to(L.cx(114))
    # Reseat a cable.
    L.port(120, "G", reel=[(1.5, 0.4667), (1.1, 0.6), (0.8, 0)])
    gate(L, 126)
    L.run_to(L.cx(128))
    # Throw three switches in order.
    L.switch(132, "H")
    L.switch(135, "J")
    L.switch(138, "K")
    gate(L, 142)
    L.run_to(L.cx(144))
    # Hazards, one at a time, each right after a checkpoint.
    L.checkpoint(148)
    L.snag(156)
    L.checkpoint(164)
    L.vent(170)
    L.checkpoint(178)
    L.mover(188)
    L.checkpoint(198)
    L.arc(204)
    L.checkpoint(212)
    L.drone(220)
    L.coolant(228)
    L.exit(234)
    L.trim(238)
    return L, HEADER


if __name__ == "__main__":
    L, header = build()
    L.write("TA-training-a", header)
