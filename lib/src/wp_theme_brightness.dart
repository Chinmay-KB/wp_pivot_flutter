import 'dart:ui' show Color;

/// Whether [background] is a light Windows Phone theme's background.
///
/// Until `WpPhoneThemeData` says which theme it is, components tell the
/// SDK's light theme (`PhoneBackgroundColor` #FFFFFFFF) from the dark one
/// (#FF000000) by the background's luminance. Not exported.
bool wpIsLightBackground(Color background) =>
    background.computeLuminance() > 0.5;
