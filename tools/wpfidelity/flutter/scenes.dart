// Scene registry: component id -> scene mirroring its native fixture page.
import '../components/slider/scene.dart';
import '../components/toggle-switch/scene.dart';
import 'probe_core.dart';

final Map<String, ProbeScene Function()> scenes = {
  'slider': SliderScene.new,
  'toggle-switch': ToggleSwitchScene.new,
};
