"""Frame plans that win the cooling and leak mini-games the way a player would.

Each job has its own seeded notches and drift, so each route replays a fixed plan: a lock-down plan taps B
when the marker crosses the notch, and a hold-the-pressure plan holds A to nudge the needle up and lets it
fall back. Waits and holds are counted in frames at 60 per second, and a plan starts on the frame after the
panel opens. The tests replay every route, so a change to either rule set shows up there.
"""

LOCK = {'06/cooling': [('wait', 73), ('tap',), ('wait', 63), ('tap',), ('wait', 53), ('tap',)],
 '06/leak': [('wait', 33), ('tap',), ('wait', 32), ('tap',), ('wait', 29), ('tap',)],
 '09/trench': [('wait', 105), ('tap',), ('wait', 83), ('tap',), ('wait', 70), ('tap',)],
 '10/extract': [('wait', 53), ('tap',), ('wait', 76), ('tap',), ('wait', 15), ('tap',)],
 '11/east': [('wait', 78), ('tap',), ('wait', 26), ('tap',), ('wait', 24), ('tap',)],
 '11/pumps': [('wait', 26), ('tap',), ('wait', 79), ('tap',), ('wait', 64), ('tap',)],
 '11/west': [('wait', 77), ('tap',), ('wait', 20), ('tap',), ('wait', 44), ('tap',)],
 '12/air': [('wait', 102), ('tap',), ('wait', 83), ('tap',), ('wait', 72), ('tap',)],
 '14/road': [('wait', 106), ('tap',), ('wait', 72), ('tap',), ('wait', 16), ('tap',)],
 '15/cool': [('wait', 30), ('tap',), ('wait', 83), ('tap',), ('wait', 44), ('tap',)],
 '15/seal': [('wait', 52), ('tap',), ('wait', 45), ('tap',), ('wait', 64), ('tap',)]}

PRESSURE = {'06/cooling': [('wait', 1), ('hold', 71), ('wait', 17), ('hold', 21), ('wait', 79)],
 '06/leak': [('wait', 1), ('hold', 57), ('wait', 58), ('hold', 22), ('wait', 18), ('hold', 19),
             ('wait', 14)],
 '09/trench': [('wait', 1), ('hold', 54), ('wait', 31), ('hold', 23), ('wait', 18), ('hold', 18),
               ('wait', 38)],
 '10/extract': [('wait', 1), ('hold', 68), ('wait', 71), ('hold', 22), ('wait', 18), ('hold', 19)],
 '11/east': [('wait', 1), ('hold', 66), ('wait', 70), ('hold', 23), ('wait', 18), ('hold', 18),
             ('wait', 2)],
 '11/pumps': [('wait', 1), ('hold', 92), ('wait', 103), ('hold', 10)],
 '11/west': [('wait', 1), ('hold', 97), ('wait', 101), ('hold', 22), ('wait', 1)],
 '12/air': [('wait', 1), ('hold', 54), ('wait', 49), ('hold', 22), ('wait', 18), ('hold', 19),
            ('wait', 22)],
 '14/road': [('wait', 1), ('hold', 57), ('wait', 57), ('hold', 23), ('wait', 18), ('hold', 18),
             ('wait', 14)],
 '15/cool': [('wait', 1), ('hold', 97), ('wait', 101), ('hold', 23)],
 '15/seal': [('wait', 1), ('hold', 53), ('wait', 37), ('hold', 22), ('wait', 18), ('hold', 19),
             ('wait', 33)]}
