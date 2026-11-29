import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jo_pos_mobile/db.dart';
import 'package:jo_pos_mobile/po.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A stand-in for the PC endpoints of supplier orders (jo_supplier_api.py): same paths and reply shapes.
class FakePc {
  late HttpServer server;
  final String token;
  final Set<String> seen = {};
  final List<Map> orders = [];
  FakePc(this.token);

  Future<void> start([int port = 0]) async {
    server = await HttpServer.bind('127.0.0.1', port);
    server.listen((req) async {
      Future<void> send(int code, Object obj) async {
        req.response.statusCode = code;
        req.response.headers.contentType = ContentType.json;
        req.response.add(utf8.encode(jsonEncode(obj)));
        await req.response.close();
      }

      if (req.headers.value('X-JO-Token') != token) return send(401, {'ok': false});
      final path = req.uri.path;
      if (path == '/suppliers') {
        return send(200, {
          'ok': true,
          'suppliers': [
            {'name': 'ACME', 'channel': 'api', 'api_ready': true, 'whatsapp': '0100', 'payment_terms': '30d'}
          ],
          'names': ['ACME', 'Beta']
        });
      }
      if (path == '/po/suggestions') {
        return send(200, {
          'ok': true,
          'rows': [
            {'barcode': '111', 'name': 'Panadol', 'name_ar': '', 'supplier': 'ACME', 'stock_txt': '2', 'packs': 5, 'cost': 10, 'reason': 'low'}
          ]
        });
      }
      if (path == '/purchase_orders' && req.method == 'POST') {
        final b = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        if ((b['items'] as List).isEmpty) return send(400, {'ok': false, 'error': 'empty_items'});
        final dup = !seen.add(b['client_po_id'] as String);
        if (!dup) orders.add(b);
        final wa = b['channel'] == 'whatsapp';
        return send(200, {
          'ok': true,
          'duplicate': dup,
          'status': wa ? 'ready' : 'sent',
          'po_number': 'PO-1',
          'link': wa ? 'https://wa.me/20100?text=x' : '',
          'error': ''
        });
      }
      return send(404, {'ok': false});
    });
  }

  Future<void> stop() => server.close(force: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late FakePc pc;

  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    await Db.reset();
    await Db.useForTest(await Db.openAt(inMemoryDatabasePath));
    pc = FakePc('tok');
    await pc.start();
    await Db.setSetting('lan_ip', '127.0.0.1');
    await Db.setSetting('lan_port', '${pc.server.port}');
    await Db.setSetting('lan_token', 'tok');
  });
  tearDown(() => pc.stop());

  test('suppliers and suggestions are read and cached', () async {
    final s = await Po.suppliers();
    expect(s.map((x) => x.name), ['ACME', 'Beta']);
    expect(s.first.apiReady, isTrue);
    final g = await Po.suggestions();
    expect(g.$2, isTrue);
    expect(g.$1.single.packs, 5);
    await pc.stop(); // offline: the cached copy is used
    final off = await Po.suggestions();
    expect(off.$2, isFalse);
    expect(off.$1.length, 1);
    await pc.start(); // so tearDown can close it
  });

  test('send: WhatsApp returns the link; items with qty 0 are dropped', () async {
    final r = await Po.send('ACME', [PoLine('111', 'Panadol', 3, 10), PoLine('222', 'X', 0, 0)], channel: 'whatsapp');
    expect(r.status, 'ready');
    expect(r.link, startsWith('https://wa.me/'));
    expect(pc.orders.single['items'], hasLength(1));
    expect(pc.orders.single['client_po_id'], isNotEmpty);
  });

  test('offline order is queued and flushed once, never twice', () async {
    final port = pc.server.port;
    await pc.stop();
    final r = await Po.send('ACME', [PoLine('111', 'Panadol', 2, 0)], channel: 'api');
    expect(r.status, 'queued');
    expect(await Po.queued(), 1);
    pc = FakePc('tok');
    await pc.start(port);
    expect(await Po.flush(), 1);
    expect(await Po.queued(), 0);
    expect(pc.orders, hasLength(1));
    expect(Po.history.value.first.status, 'sent');
    expect(await Po.flush(), 0);
  });

  test('an empty order is refused before any network call', () async {
    expect(() => Po.send('ACME', [PoLine('111', 'Panadol', 0, 0)], channel: 'api'), throwsA(anything));
  });
}
