# Chrome frame-stepping spike (#86)

**Chosen mechanism: the stepped binding.** It produces byte-identical frames
in 20 of 20 runs, for both web renderers. The in-app capture and the DevTools
screenshot agree exactly, and the animated values equal `flutter test` to the
last digit.

## Setup (pinned)

| | |
|---|---|
| Flutter | 3.47.1 (framework 6655482ec0, engine 11d79658c4), Dart 3.13.1 |
| Chrome | Chrome for Testing **158.0.8127.88**, `chrome-headless-shell`, downloaded by `wpfidelity.chrome.install()` into the git-ignored cache |
| Flags | headless, `--use-angle=swiftshader --enable-unsafe-swiftshader` (software GL), `--window-size=480,800 --force-device-scale-factor=1`, no LCD text, no subpixel positioning, no hinting, no background throttling |
| Build | `flutter build web --release --no-web-resources-cdn` (CanvasKit, loaded locally) and the same with `--wasm` (skwasm). Fonts are bundled; nothing loads from the network |
| Harness | `tools/wpfidelity/flutter/web_harness` (Wi-Fi toggle scene) |

## Candidate 1: stepped binding (preferred, chosen)

`SteppedBinding` (a `WidgetsFlutterBinding` subclass):
- After `wpfTakeover(t)`, it defers every engine-scheduled frame.
- `wpfStep(t)` runs exactly one frame, through `handleBeginFrame(t)` and
  `handleDrawFrame()`, at the host's timestamp, on the real web renderer.
- Pointer events are injected with explicit timestamps through
  `GestureBinding.handlePointerEvent`.

The host drives it over DevTools `Runtime.evaluate`.

The takeover has to happen **before** any input. In an early version the tap
scheduled an ordinary engine frame before the first step, and the animation
ran to completion in real time. That was 1 run in 3, with the thumb at 69 at
step 0. With `wpfTakeover` first, no engine frame runs between steps.

The sequence: tap at t = 0 on the Wi-Fi switch, then frames at 0, 16.7, 33.3,
50, 66.7 and 100 ms. Each frame is captured two ways:
`RepaintBoundary.toImage` (inside) and `Page.captureScreenshot` (outside).

| renderer | runs | distinct frame hashes per step (inside) | distinct (outside) | inside == outside |
|---|---:|---|---|---|
| CanvasKit | 20 | 1, 1, 1, 1, 1, 1 | 1, 1, 1, 1, 1, 1 | yes, every step |
| skwasm (`--wasm`, confirmed by loaded `skwasm.wasm` / `main.dart.wasm`) | 20 | 1, 1, 1, 1, 1, 1 | n/a | yes, every step |

CanvasKit and skwasm frames are also byte-identical to each other at every
step.

**Animated values against `flutter test`** (`tester_values_test.dart`, same
tap and step times):

```
Chrome (both renderers): [0, 63.375315964221954, 68.67300993204117, 69, 69, 69]
flutter test:            [0.0, 63.375315964221954, 68.67300993204117, 69.0, 69.0, 69.0]
```

They are identical. These are the pre-#84 `easeOutExpo` values, because this
branch is based on `master`; the comparison is about the stepping, not the
curve.

## Candidate 2: Chrome virtual time (rejected)

`virtual_time.py`: the app's clock is left to the engine, and virtual time is
paused with `Emulation.setVirtualTimePolicy`. A real mouse click goes in
through `Input.dispatchMouseEvent`, then each step advances a budget and takes
a screenshot.

Five runs are consistent with each other (1 distinct sequence, 1 hash per
step), but every step already shows the thumb at its end position:
`[69, 69, 69, 69, 69, 69]`. Producing a screenshot forces frames, so the
animation completes before the first observation and no intermediate frame
can be sampled. It cannot measure motion.

## Recommendation for #87 and #88

- Standardise on the **stepped binding** and **CanvasKit**, the default build
  and the more widely supported renderer. Keep skwasm as an optional second
  renderer: it was byte-identical here, but #88 should key goldens by
  renderer in case that changes.
- **Byte-stable output needs:** the pinned Chrome for Testing version, the
  flags above, the pinned Flutter version, bundled fonts and
  `--no-web-resources-cdn`.
- **Exact pixel equality is achievable**, so #88 can use exact comparison for
  Chrome goldens.
- The harness must take the clock (`wpfTakeover`) before the first input.
