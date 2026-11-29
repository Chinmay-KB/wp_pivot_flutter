# Native probe

`FidelityProbe.cs` is one C# file linked into every `tools/wpfidelity/fixtures/native_*` fixture.
It records what a reference pack needs, on the guest's own clock, and
`wpfidelity.native.convert` turns the export into a pack.

## Link it into a fixture

```xml
<Compile Include="..\wpfidelity\native\FidelityProbe.cs"><Link>FidelityProbe.cs</Link></Compile>
```

```csharp
probe = WpFidelity.FidelityProbe.Attach(this, "Wifi", "Bluetooth", "Disabled"); // x:Name of each instance
App.SaveEvidence = () => { Save(); probe.Save(); };   // from Closing and Deactivated
probe.Mark("checked", sender.Name);                   // optional fixture events
```

Element keys are `<instance>/<x:Name>`, or `page/<x:Name>` outside every
instance. `components/<component>/map.json` maps them to pack node ids.

## What it writes (isolated storage)

| file | content |
|---|---|
| `probe_tree_initial.json` | every named element, plus unnamed `TextBlock`s (`<owner>~TextBlock#n`), on the last rendering tick before the page first sees input: bounds (page coordinates, render transform included), own and effective opacity, visibility, transform, background, fill, border, foreground, and text (content, family, size, weight, foreground, baseline) |
| `probe_tree_final.json` | the same tree at exit |
| `probe_ticks.csv` | `t_ms` of every `CompositionTarget.Rendering` tick |
| `probe_values.csv` | `t_ms,key,property,value` whenever translate, scale, rotate or opacity changes |
| `probe_inputs.csv` | `t_ms,event,pointer,x,y` from `Touch.FrameReported` |
| `probe_events.csv` | `t_ms,name,detail` from `Mark` |
| `probe_platform.json` | probe version, OS, Toolkit assembly, viewport, theme, accent (`PhoneAccentColor`), row count, `truncated`, `initial_tree_ms` (when the rest tree was taken) |

Times are Stopwatch milliseconds.

Silverlight raises the promoted `MouseLeftButtonDown` and `ManipulationStarted`
events, and can render a frame, before `Touch.FrameReported` reports the
touch-down. A control that reacts on press, like Slider or TiltEffect, has
already moved by then. So since probe version 2 (#114) the rest tree is
refreshed on every rendering tick until the page first sees input by any of
those routes, and an `input_started` mark records the first route and its
time. The converter makes that mark t = 0: it is the press as the page
received it. Touch rows shift back by the measured delivery lag (1 to 2 ms on
the emulator), so the first touch-down stays at t = 0, and `pack.json`
`clock.note` states the lag. Exports without the mark (version 1) use the
reported touch-down as t = 0.

The #69 spike showed UI-thread reads during
compositor animations are accurate to about 0.1 px. Memory is bounded: after
200,000 rows the probe stops logging and sets `truncated`.
