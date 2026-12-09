# Sung-office emulator (PNG captures)

`dev-tools/emulateur_office.sh <YYYY-MM-DD> <output-dir> [pages…]` generates the
Office cum cantu for the date in a throwaway HOME, under Xvfb (never the user's
screen), then captures the requested pages as `<output-dir>/pNNN.png` (plus
`emulateur.log`). It tests the current worktree's code: the emulator's
`plugins/breviarium.koplugin` link is redirected for the duration of the run and
restored afterwards; an already linked `gabc.koplugin` is left untouched. Sizes:
`EMU_W` / `EMU_H` (default 1072x1448, close to the HiBreak; Kobo in portrait:
608x1792) and `EMU_DPI` (default 160). Both runs (generation by the plugin's
background preparation under libfaketime, then direct opening of the generated
HTML) are bounded to 300 s; exit codes 0/1/2 as in
`boardgames.koplugin/test/smoke_emulateur.sh`. Page navigation goes through the
menu's "Go to page" dialog (keyboard: 6 × Down, Return, number, Return):
recalibrate if KOReader's menu order changes.
