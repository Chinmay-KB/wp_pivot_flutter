/// Physical pixels per WP8.1 *view* pixel on the WVGA 480×800 reference.
///
/// The WP8.1 SDK (`Windows Phone Kits\8.1\...\generic.xaml` and
/// `themeresources.xaml`) states geometry in view pixels; a WVGA phone lays
/// them out at 1.2 physical pixels each (400 view pixels across 480). This
/// package measures in the 480-wide space, so SDK values are multiplied by
/// this factor. Provisional: it is the documented WVGA scale, not yet
/// confirmed by a capture of a WinRT (8.1) control.
const double wpViewPixelScale = 1.2;

/// An SDK view-pixel length in 480-wide pixels, rounded to a whole pixel as
/// XAML layout rounding (`UseLayoutRounding`, on by default) does.
double wpViewPx(double viewPixels) =>
    (viewPixels * wpViewPixelScale).roundToDouble();

/// An SDK view-pixel size that layout rounding does not touch (font sizes).
double wpViewPxExact(double viewPixels) => viewPixels * wpViewPixelScale;
