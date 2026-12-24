# Issue 91 live check (merge e03de22, PR 133)

Chromium emulating a landscape phone, 844 x 390, real touch events (CDP touch input), https://ridermw.github.io/midcreek-hero/ after the Pages deploy for e03de22 succeeded. Emulated phone only; no real device, no gamepad.

Level 03 (Cable Jungle) was played by hand with a touch stick, A and B on a test browser profile with levels unlocked. Level 05 (Outage Night) was checked with the `?route=05` replay.
Measured by reading the panel pixels on each screenshot (about 0.3 s apart in this environment).

1. 01: B at the loose cable opens the panel; HUD timer stays 02:57 over 3 s and the world is still, so the game is paused. B shows the reel icon, A the slack icon.
2. 02 (read left to right, top to bottom): holding B the cable straightens and turns red as the plug creeps in; frame 4 is the snap (red frame, plug back at start); frames 5-6 keep holding and it tries again at once; frames 7-8: after letting go the gauge falls and the plug slips back a little.
3. 03: success: panel turns green, plug in, port lit; the next frames show the panel closed, the port still lit.
4. A slack: from 0.43 gauge: with A 0.43 -> 0.22 -> 0 in about 0.7 s and the plug does not slip back; letting go only: 0.49 -> 0.27 -> 0.01 in about 0.6 s and the plug slips back slowly.
5. A catch: gauge rose 0.61 -> 0.88 in one frame (~0.3 s) while the plug barely moved; a knot shows on the cable during a catch.
6. After three snaps in a row the gauge climbed about 0.24 per second instead of 0.31-0.34. In one run, B held steadily after repeated snaps did nothing (gauge 0, plug still) until released, which matches the intended hold-then-release guard.
7. First try, careful play with touch: 4.9 s open to done; with keyboard (E and Space): 6.3 s.
8. Plug height at gauge above 0.75: 25-28 px in normal motion; 27 every frame with prefers-reduced-motion (steady cable, red marks past the red line).
9. Forced alert via MidcreekTouch.reportError sits at the top right (y 59-115), clear of A and B; elementFromPoint on both returns the A and B buttons.
10. After closing: B held through the close did not reopen it; a B held for 50 s afterward did nothing; a tap on A jumped normally.
11. Keyboard: E opens and reels, Space gives slack, both work.
