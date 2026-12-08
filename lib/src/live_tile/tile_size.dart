/// The three Windows Phone 8.1 Start tile sizes.
///
/// Spans are in [WpTileGrid] cells (99 reference units with 12-unit gutters at
/// a 480-unit width), measured on the WP8.1 WVGA emulator: small is one cell,
/// medium is 2 x 2 (210 x 210 reference units) and wide is 4 x 2.
///
/// Part of the live tiles contract (Freeze A, #123). Not exported yet.
enum WpTileSize {
  small(columnSpan: 1, rowSpan: 1),
  medium(columnSpan: 2, rowSpan: 2),
  wide(columnSpan: 4, rowSpan: 2);

  const WpTileSize({required this.columnSpan, required this.rowSpan});

  /// Width in [WpTileGrid] cells.
  final int columnSpan;

  /// Height in [WpTileGrid] cells.
  final int rowSpan;
}
