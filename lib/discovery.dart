import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A JO PHARMA PC that answered the "who is there?" broadcast (or a Bluetooth beacon).  The pairing KEY is never part of the answer.
class FoundPc {
  final String name;
  final String ip;
  final int port;
  final String device;
  const FoundPc(this.name, this.ip, this.port, this.device);
}

/// Finds the main PC without typing its address: UDP broadcast on every network the phone is on (home Wi-Fi, the PC's hotspot, the phone's own
/// hotspot, a USB / Ethernet tether).  Bluetooth discovery lives in ble.dart (kept apart: it is the optional, least predictable layer).
class Discovery {
  static const int udpPort = 8766;
  static const String magic = 'JO-DISCOVER?';

  static Future<List<FoundPc>> udp({Duration wait = const Duration(milliseconds: 2200)}) async {
    final out = <String, FoundPc>{};
    RawDatagramSocket? sock;
    StreamSubscription<RawSocketEvent>? sub;
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock = s;
      s.broadcastEnabled = true;
      sub = s.listen((e) {
        if (e != RawSocketEvent.read) return;
        Datagram? d = s.receive();
        while (d != null) {
          try {
            final j = jsonDecode(utf8.decode(d.data));
            if (j is Map && '${j['jo']}' == '1') {
              final port = j['port'] is num ? (j['port'] as num).toInt() : int.tryParse('${j['port']}') ?? 0;
              if (port > 0 && port < 65536) {
                final ip = d.address.address; // the address the answer really came from (the PC may have several adapters)
                out['$ip:$port'] = FoundPc('${j['name'] ?? ''}'.isEmpty ? 'JO PHARMA' : '${j['name']}', ip, port, '${j['device'] ?? ''}');
              }
            }
          } catch (_) {}
          d = s.receive();
        }
      });
      final targets = <String>{'255.255.255.255'};
      try {
        for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
          for (final a in ni.addresses) {
            final o = a.address.split('.');
            if (o.length == 4) targets.add('${o[0]}.${o[1]}.${o[2]}.255');
          }
        }
      } catch (_) {}
      final data = utf8.encode(magic);
      for (var round = 0; round < 2; round++) {
        // twice: a single UDP packet is easily lost on Wi-Fi
        for (final t in targets) {
          try {
            s.send(data, InternetAddress(t), udpPort);
          } catch (_) {}
        }
        await Future<void>.delayed(wait ~/ 2);
      }
    } catch (_) {
      // no network / blocked: the caller falls back to the subnet scan
    } finally {
      await sub?.cancel();
      sock?.close();
    }
    return out.values.toList();
  }
}
