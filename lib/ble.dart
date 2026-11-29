import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'discovery.dart';

/// Bluetooth LE discovery of the main PC - DISCOVERY ONLY: the beacon carries the PC's IPv4 address + port, the data always travels over
/// Wi-Fi / hotspot / cable.  Everything is wrapped: no Bluetooth, no permission, an unsupported phone or a PC that cannot advertise simply
/// give an empty list.  (The PC side advertises only when its Windows has the optional 'winrt' package; see jo_discovery.py.)
class Ble {
  static const int companyId = 0xFFFF;

  static Future<List<FoundPc>> scan({Duration timeout = const Duration(seconds: 4)}) async {
    final out = <String, FoundPc>{};
    StreamSubscription<List<ScanResult>>? sub;
    try {
      if (!await FlutterBluePlus.isSupported) return const <FoundPc>[];
      if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) return const <FoundPc>[];
      sub = FlutterBluePlus.onScanResults.listen((list) {
        for (final r in list) {
          final md = r.advertisementData.manufacturerData[companyId];
          if (md == null || md.length < 6) continue;
          final ip = '${md[0]}.${md[1]}.${md[2]}.${md[3]}';
          final port = (md[4] << 8) | md[5];
          final nm = r.advertisementData.advName;
          out['$ip:$port'] = FoundPc(nm.isEmpty ? 'JO PHARMA' : nm, ip, port, nm.startsWith('JO-') ? nm.substring(3) : '');
        }
      });
      await FlutterBluePlus.startScan(timeout: timeout, withMsd: [MsdFilter(companyId)]);
      await FlutterBluePlus.isScanning.where((v) => v == false).first.timeout(timeout + const Duration(seconds: 2), onTimeout: () => false);
    } catch (_) {
      // never breaks pairing
    } finally {
      await sub?.cancel();
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
    return out.values.toList();
  }
}
