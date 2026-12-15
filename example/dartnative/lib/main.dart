import 'package:dartnative/dartnative.dart';
import 'package:oref_examples/profile.dart';

import 'dartnative_plugin_registrant.dart';
import 'profile_page.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  runApp(App(home: ProfilePage(demoEditor())));
}
