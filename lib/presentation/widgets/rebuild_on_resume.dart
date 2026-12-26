import 'package:flutter/widgets.dart';

/// Rebuilds the widget when the app returns to the foreground. For screens
/// that show today's date and stay open while the app is in the background.
mixin RebuildOnResume<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }
}
