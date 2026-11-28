// wpfidelity web harness, spike for #86: deterministic frame stepping in
// headless Chrome. The page exposes window.wpf* functions that the host
// drives over the DevTools protocol.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:wp_pivot_flutter/wp_components.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

/// A binding whose frames run only when the host steps them, at the
/// timestamp the host chooses. Engine-scheduled frames are deferred.
class SteppedBinding extends WidgetsFlutterBinding {
  static SteppedBinding ensureInitialized() {
    SteppedBinding();
    return WidgetsBinding.instance as SteppedBinding;
  }

  bool stepping = false;
  bool _allow = true; // allow frames until the host takes over
  Duration _stamp = Duration.zero;

  @override
  void scheduleFrame() {
    if (_allow || !stepping) super.scheduleFrame();
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (stepping) {
      _allow = false; // frames requested during this frame wait for the next step
      super.handleBeginFrame(_stamp);
    } else {
      super.handleBeginFrame(rawTimeStamp);
    }
  }

  Future<void> step(Duration stamp) {
    stepping = true;
    _stamp = stamp;
    _allow = true;
    super.scheduleFrame();
    return endOfFrame;
  }
}

final boundary = GlobalKey();
final wifi = ValueNotifier(false);

void main() {
  final binding = SteppedBinding.ensureInitialized();
  final g = globalContext;
  g['wpfReady'] = false.toJS;
  // Take the frame clock before any input, so no engine frame can advance
  // an animation in real time between host steps.
  g['wpfTakeover'] = ((JSNumber ms) {
    binding.stepping = true;
    return binding
        .step(Duration(microseconds: (ms.toDartDouble * 1000).round()))
        .then((_) => null)
        .toJS;
  }).toJS;
  g['wpfStep'] = ((JSNumber ms) => binding
      .step(Duration(microseconds: (ms.toDartDouble * 1000).round()))
      .then((_) => null)
      .toJS).toJS;
  g['wpfPointer'] = ((JSString kind, JSNumber x, JSNumber y, JSNumber ms) {
    final stamp = Duration(microseconds: (ms.toDartDouble * 1000).round());
    final pos = Offset(x.toDartDouble, y.toDartDouble);
    final event = switch (kind.toDart) {
      'down' => PointerDownEvent(timeStamp: stamp, position: pos, pointer: 1),
      'move' => PointerMoveEvent(timeStamp: stamp, position: pos, pointer: 1),
      _ => PointerUpEvent(timeStamp: stamp, position: pos, pointer: 1),
    } as PointerEvent;
    GestureBinding.instance.handlePointerEvent(event);
  }).toJS;
  g['wpfCapture'] = (() => _capture().then((s) => s.toJS).toJS).toJS;
  g['wpfValue'] = (() => _thumb().toJS).toJS;
  runApp(const HarnessApp());
  binding.addPostFrameCallback((_) => g['wpfReady'] = true.toJS);
}

double _thumb() {
  double value = double.nan;
  void visit(Element e) {
    if (e.widget is CustomPaint && e.widget.key == WpToggleSwitch.trackKey && value.isNaN) {
      value = ((e.widget as CustomPaint).painter! as ToggleTrackPainter).thumbRect.left;
    }
    e.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return value;
}

Future<String> _capture() async {
  final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await render.toImage(pixelRatio: 1);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return base64Encode(data!.buffer.asUint8List());
}

class HarnessApp extends StatelessWidget {
  const HarnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: Colors.black, fontFamily: wpPivotFontFamily),
        home: Material(
          color: Colors.black,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 144, 12, 0),
            child: ValueListenableBuilder<bool>(
              valueListenable: wifi,
              builder: (context, on, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WpToggleSwitch(
                    value: on,
                    header: 'Wi-Fi',
                    accentColor: const Color(0xff3e65ff),
                    onChanged: (v) => wifi.value = v,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
