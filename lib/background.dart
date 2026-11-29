import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'db.dart';
import 'lan.dart';
import 'orders.dart';
import 'po.dart';

/// Background checks WITHOUT any cloud: Android wakes the app about every 15 minutes (the OS minimum, and only when the phone has a network)
/// and runs one quiet round: send unsent invoices / returns / queued purchase orders, and look for purchase orders the PC has handed over
/// (the usual "new purchase order" notification then appears even if the app was closed).  If the PC is not on the same network, nothing happens.
const String _task = 'jo_background_round';

@pragma('vm:entry-point')
void joBackgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await Db.db;
      if (await Db.getSetting('bg_on', '1') != '1') return true;
      await Notifier.init();
      await Orders.load();
      await Po.load();
      await Lan.tick();
    } catch (_) {
      // a failed round just waits for the next one
    }
    return true;
  });
}

class Background {
  static Future<void> init() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().initialize(joBackgroundDispatcher);
      if (await Db.getSetting('bg_on', '1') == '1') await enable();
    } catch (_) {}
  }

  static Future<void> enable() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().registerPeriodicTask(
        _task,
        _task,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (_) {}
  }

  static Future<void> disable() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().cancelByUniqueName(_task);
    } catch (_) {}
  }
}
