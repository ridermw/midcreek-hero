# Live check for #142 (cable slack on a quick tap)

Build: merge 46d2acb (PR #145); live files were mobile-46d2acb... then mobile-3b108fc... after #148.
Chromium, headless, software rendered (~18 fps). Phone captures are emulated 844x390 touch.
Level 03 unlocked via the test browser's save (levels 01-02 not played).

Phone, B held:
- no A: cable snapped twice in 5 s
- A tapped down/up back to back (55 taps): no snap, plug 100% at ~5.5 s
- ordinary A taps (32): no snap, plug 100% at ~7.5 s
- A held: stays slack, plug flat at 30% for 2.5 s; B pulls again after release (30 to 80%)
Desktop 1280x720 keys: E held, Space tapped down/up 95 times: cable done, task ticked.
Replays ?route=02, 03, 04: RESULT stars=3 respawns=0.
