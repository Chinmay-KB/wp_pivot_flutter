# Native WP8 Slider reference

A Windows Phone Silverlight 8.0 app for the WP8.1 WVGA 480×800 emulator,
hosting two platform `System.Windows.Controls.Slider` controls with their
default style and template:
- `ValueSlider`: 0–100 at 35;
- `DisabledSlider`: 0–100 at 60, `IsEnabled="False"`.

The fixture assigns no `Style`, no `ControlTemplate` and no visual state.
Names, values and margins are scene setup.

It links the testbench probe (`../../native/FidelityProbe.cs`). The
component is `tools/wpfidelity/components/slider`, and
`wpfidelity capture slider` builds, deploys and records it. `scenarios.json`
holds two taps, a 1 s drag, a 2.5 s slow drag that measures the drag
threshold, and two drags past both ends.

## Why not `native_micro_controls`
- Its indeterminate ProgressBar never stops animating, so a capture never
  sees a still screen.
- Its labels sit 8 px into the sliders (`Margin="0,-8,0,12"`), so label
  glyphs fall inside the compared area. Page text is not under test.

This page keeps the same title, labels and control order without that
negative margin. The sliders' tops are at y = 163 and y = 286, and the
interaction line, the track centre, is y = 191.

## Build
`build.ps1` (MSBuild 14, Windows Phone 8.0 SDK) produces
`bin/Release/SliderReference.xap`.
- ProductID: `44f1e2a7-d620-473f-81d3-592c0c5ba658`.
- Project GUID: `8cfe97ab-8c13-4997-b209-e411111bc567`.
- It needs no Toolkit.
- `bin/` and `obj/` are git-ignored.

The `Slider` comes from the SDK platform assemblies. No platform source,
font or binary is committed. The icon is the repository's own fixture icon.
