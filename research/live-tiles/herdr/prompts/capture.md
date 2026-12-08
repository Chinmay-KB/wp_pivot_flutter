# Pane `capture`: #127

Issue: #127. Owned paths: C:/Users/Chinmay/wp-mirror (Glance).

Implement E1 in the Glance repo:
- **Lumia:** raw USB frames at about 47 fps, lossless (PNG or a lossless sequence), one host timestamp per frame, in one long-lived capture process so a batched manual session needs one consent tap.
- **Emulator:** measure XDE desktop-window capture (`ffmpeg` `ddagrab`, 60 fps) against Glance's screenshot loop. Report both interval distributions, and choose.
- Optionally, a hold-move-release gesture primitive for edit-mode reorder.

You are also the **only** pane that may use the emulator or the Lumia. Run captures other panes request on #127, following the plan's evidence rules (3 repeats, r03 held out, gap rejection). Store frames under `D:\wpwork\captures`, never in git.

Owned: the Glance repo. Coordinate there with its own conventions.

From the spikes (#126):
- on the emulator, all tile motion on Start stops 34–40 s after the last input. Passive captures need a periodic harmless input (state it in the pack), and the stop needs checking on the Lumia;
- the spike runs were disqualified for timing because the host CPU was at 100% from an unrelated process. Record the host load before every timed run, and don't time a run under load;
- the Lumia part of S1 and S2 is still open on #126: do them in the first manual Lumia session.
