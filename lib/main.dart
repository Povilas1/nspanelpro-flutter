import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'boot.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A wall panel: no status bar, no navigation bar, ever.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // One round trip to Android and two small file reads, before the first
  // frame: that frame is then already the dashboard, not a blank page.
  runApp(NsPanelApp(boot: await Boot.load()));
}
