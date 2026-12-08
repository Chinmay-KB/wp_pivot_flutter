# Native reference fixtures

Windows Phone 8 Silverlight apps that host the real controls on the
emulator. They are the native side of every comparison. Each builds with its
`build.ps1` (MSBuild 14 and the WP 8.0 SDK). Toolkit controls come from the
hash-pinned `WPtoolkit` NuGet package, restored into the fixture's
`packages/` by its `Restore-Toolkit.ps1` (`native_application_bar` borrows
the toggle-switch copy). `packages/`, `bin/` and `obj/` are git-ignored.

| fixture | control | used by |
|---|---|---|
| [`native_toggle_switch/`](native_toggle_switch) | Toolkit `ToggleSwitch`. Links the testbench probe ([`../native/FidelityProbe.cs`](../native)) | `wpfidelity capture toggle-switch`; the `components` study |
| [`native_slider/`](native_slider) | SDK `Slider`, enabled and disabled. Links the testbench probe | `wpfidelity capture slider` |
| [`native_micro_controls/`](native_micro_controls) | `Slider`, `ProgressBar`, TiltEffect | the `components` study; ProgressBar and TiltEffect in the testbench (#85). Not capturable as is: its indeterminate ProgressBar never lets the screen settle |
| [`native_application_bar/`](native_application_bar) | `ApplicationBar` | the `components` study; the testbench in #85 |
| [`native_panorama/`](native_panorama) | `Panorama` | the `components` study; the testbench in #85 |
| [`native_pivot/`](native_pivot) | `Pivot` | the `capture` study; the testbench in #85 |
| [`native_live_tiles/`](native_live_tiles) | `ShellTile` Flip, Cycle and Iconic tiles, marker contacts, and a WNS build (`build.ps1 -Wns`) for peek and the notification queue. No probe: Start is the shell | the live-tile spikes (#126); the `kind = shell` live-tile captures (#134) |

A fixture's `scenarios.json` drives its captures. `native_pivot` has none:
its scenarios are in [`../studies/capture`](../studies/capture)
(`pivot_*scenarios.json`). To bring a fixture into the testbench:
- link the probe and call `FidelityProbe.Attach` (see [`../native/README.md`](../native/README.md));
- point the component's `component.toml` `fixture` at it;
- capture with `wpfidelity capture`.

Fixtures moved here from `tools/<name>/`. Packs and evidence recorded
earlier still name the old path, which is an identifier. `wpfidelity list`
checks freshness by the fixture source hash. That hash ignores line endings
and where the csproj says the linked probe lives (see CONTRACT, `list`), so
the move kept the toggle-switch packs fresh. Any other edit to a fixture
makes its packs stale until they are recaptured.

Never commit build outputs (`bin/`, `obj/`, `packages/`) or SDK and Toolkit
binaries.
