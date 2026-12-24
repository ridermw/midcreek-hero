"""Frame plans that win the cooling, leak and fire mini-games the way a player would.

Each job has its own seeded notches and drift, so each route replays a fixed plan: a lock-down plan taps B
when the marker crosses the notch, and a hold-the-pressure plan holds A to nudge the needle up and lets it
fall back. A sweep-the-flames plan holds B in short bursts while the nozzle is over a flame and lets go in
between so the tank refills. Waits and holds are counted in frames at 60 per second, and a plan starts on the frame after the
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
 '15/seal': [('wait', 52), ('tap',), ('wait', 45), ('tap',), ('wait', 64), ('tap',)],
 'TB/cool': [('wait', 57), ('tap',), ('wait', 76), ('tap',), ('wait', 44), ('tap',)],
 'TB/leak': [('wait', 66), ('tap',), ('wait', 46), ('tap',), ('wait', 35), ('tap',)]}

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
             ('wait', 33)],
 'TB/cool': [('wait', 1), ('hold', 88), ('wait', 96), ('hold', 32)],
 'TB/leak': [('wait', 1), ('hold', 51), ('wait', 38), ('hold', 35), ('wait', 87)]}

SWEEP = {'10/bay-a': [('wait', 1), ('hold', 69), ('wait', 19), ('hold', 6), ('wait', 20), ('hold', 25),
                      ('wait', 1), ('hold', 52), ('wait', 22), ('hold', 10), ('wait', 30)],
 '10/bay-b': [('wait', 1), ('hold', 74), ('wait', 21), ('hold', 10), ('wait', 16), ('hold', 17),
              ('wait', 9), ('hold', 54), ('wait', 20), ('hold', 11), ('wait', 30)],
 '13/yard': [('wait', 1), ('hold', 96), ('wait', 23), ('hold', 5), ('wait', 21), ('hold', 12),
             ('wait', 14), ('hold', 18), ('wait', 8), ('hold', 31), ('wait', 30)],
 '14/gate': [('wait', 1), ('hold', 54), ('wait', 26), ('hold', 3), ('wait', 23), ('hold', 83),
             ('wait', 17), ('hold', 11), ('wait', 15), ('hold', 12), ('wait', 30)],
 '15/safe': [('wait', 1), ('hold', 55), ('wait', 27), ('hold', 4), ('wait', 22), ('hold', 81),
             ('wait', 19), ('hold', 11), ('wait', 15), ('hold', 10), ('wait', 30)],
 'TB/fire': [('wait', 1), ('hold', 102), ('wait', 23), ('hold', 9), ('wait', 17), ('hold', 12),
             ('wait', 14), ('hold', 9), ('wait', 17), ('hold', 29), ('wait', 10)]}
