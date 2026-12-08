# Pane `edit`: #132

Issue: #132. Owned paths: lib/src/wp_tile_grid.dart, lib/src/start_edit/*.

Implement the edit scope (lift and recede), animated `WpTileGrid` placement (using `WpTilePlacement.key`), `wpStartReflow` (a pure, tested function), resize, unpin, pin arrival, and the launch-order helper.

The native reflow rule must come from emulator evidence: request captures on #127. Until then, mark it provisional.

Your contract is Freeze B (#142): `WpStartEditController` (lift, drag,
empty selection), `WpStartEditScope.onChange` (a `WpStartMove` on drop),
`wpStartReflow` over `WpStartSlot` and `WpStartChange` (pin, unpin, resize,
move, `WpStartSetColumns`; errors are specified), and `wpStartNextSize`.
Edit mode does not pause live tiles (S5).
