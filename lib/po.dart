import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'db.dart';
import 'i18n.dart';
import 'lan.dart';
import 'orders.dart';

/// A supplier profile kept on the PC (contact, my account / customer code, terms, default channel).  The API key never leaves the PC.
class PoSupplier {
  final String name;
  final String channel; // whatsapp | email | api | file
  final bool apiReady;
  final String phone;
  final String payment;
  final String delivery;
  const PoSupplier(this.name, this.channel, this.apiReady, this.phone, this.payment, this.delivery);

  static PoSupplier? fromJson(Object? o) {
    if (o is! Map || '${o['name'] ?? ''}'.isEmpty) return null;
    return PoSupplier('${o['name']}', '${o['channel'] ?? 'whatsapp'}', o['api_ready'] == true, '${o['whatsapp'] ?? o['phone'] ?? ''}',
        '${o['payment_terms'] ?? ''}', '${o['delivery_terms'] ?? ''}');
  }
}

/// One product the PC suggests buying (from its real sales speed).
class PoSuggestion {
  final String barcode;
  final String name;
  final String nameAr;
  final String supplier;
  final String stock;
  final int packs;
  final double cost;
  final String reason; // out | low | fast
  const PoSuggestion(this.barcode, this.name, this.nameAr, this.supplier, this.stock, this.packs, this.cost, this.reason);

  static PoSuggestion? fromJson(Object? o) {
    if (o is! Map || '${o['barcode'] ?? ''}'.isEmpty) return null;
    return PoSuggestion('${o['barcode']}', '${o['name'] ?? ''}', '${o['name_ar'] ?? ''}', '${o['supplier'] ?? ''}', '${o['stock_txt'] ?? ''}',
        o['packs'] is num ? (o['packs'] as num).toInt() : 1, o['cost'] is num ? (o['cost'] as num).toDouble() : 0, '${o['reason'] ?? 'low'}');
  }
}

class PoLine {
  final String barcode;
  final String name;
  int qty;
  final double cost; // 0 = unknown here: the PC fills its own cost
  PoLine(this.barcode, this.name, this.qty, this.cost);
}

/// One order of this phone as the PC reported it.  status: queued (waiting for the PC) | ready (link to open: WhatsApp / mail) | sent (the
/// supplier's system accepted it) | failed | draft.
class PoRecord {
  final String clientId;
  final String supplier;
  String channel;
  String status;
  String poNumber;
  final String created;
  final int items;
  String error;
  String link;
  PoRecord(this.clientId, this.supplier, this.channel, this.status, this.poNumber, this.created, this.items, {this.error = '', this.link = ''});

  Map<String, dynamic> toJson() => {
        'id': clientId,
        'supplier': supplier,
        'channel': channel,
        'status': status,
        'po': poNumber,
        'created': created,
        'items': items,
        'error': error,
        'link': link,
      };

  static PoRecord? fromJson(Object? o) {
    if (o is! Map || '${o['id'] ?? ''}'.isEmpty) return null;
    return PoRecord('${o['id']}', '${o['supplier'] ?? ''}', '${o['channel'] ?? ''}', '${o['status'] ?? ''}', '${o['po'] ?? ''}', '${o['created'] ?? ''}',
        o['items'] is num ? (o['items'] as num).toInt() : 0,
        error: '${o['error'] ?? ''}', link: '${o['link'] ?? ''}');
  }
}

/// Purchase orders CREATED ON THE PHONE and sent to a supplier through the PC (which holds the supplier's account, codes, terms and API key).
/// Offline is normal: the order waits in a queue on the phone and goes out the moment the PC answers.
class Po {
  static const int _keepHistory = 40;
  static final ValueNotifier<List<PoRecord>> history = ValueNotifier(const <PoRecord>[]);
  static void Function()? onOpen; // set by main.dart: opens the order screen (a tapped notification)
  static bool _loaded = false;
  static bool _flushing = false;

  // ------------------------------------------------------------- storage (settings table: no schema change)
  static Future<void> load() async {
    if (_loaded) return;
    try {
      final j = jsonDecode(await Db.getSetting('po_history', '[]'));
      if (j is List) {
        final rows = <PoRecord>[];
        for (final x in j) {
          final r = PoRecord.fromJson(x);
          if (r != null) rows.add(r);
        }
        history.value = List<PoRecord>.unmodifiable(rows);
      }
    } catch (_) {}
    _loaded = true;
  }

  static Future<void> _saveHistory() async {
    final rows = history.value.take(_keepHistory).toList();
    await Db.setSetting('po_history', jsonEncode([for (final r in rows) r.toJson()]));
  }

  static Future<List<Map<String, dynamic>>> _queue() async {
    try {
      final j = jsonDecode(await Db.getSetting('po_queue', '[]'));
      if (j is List) return [for (final x in j) if (x is Map<String, dynamic>) x];
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  static Future<void> _saveQueue(List<Map<String, dynamic>> q) => Db.setSetting('po_queue', jsonEncode(q));

  static Future<int> queued() async => (await _queue()).length;

  static void _upsert(PoRecord r) {
    final rows = [...history.value];
    final i = rows.indexWhere((x) => x.clientId == r.clientId);
    if (i >= 0) {
      rows[i] = r;
    } else {
      rows.insert(0, r);
    }
    history.value = List<PoRecord>.unmodifiable(rows);
  }

  // ------------------------------------------------------------------ reading from the PC (cached for offline use)
  static Future<List<PoSupplier>> suppliers({bool refresh = true}) async {
    final p = await Lan.load();
    if (p != null && refresh) {
      try {
        final r = await http.get(Uri.parse('${p.base}/suppliers'), headers: Lan.headers(p)).timeout(const Duration(seconds: 10));
        if (r.statusCode == 200) {
          await Db.setSetting('po_suppliers', utf8.decode(r.bodyBytes));
        }
      } catch (_) {}
    }
    try {
      final j = jsonDecode(await Db.getSetting('po_suppliers', '{}'));
      if (j is Map) {
        final out = <PoSupplier>[];
        final seen = <String>{};
        for (final x in (j['suppliers'] is List ? j['suppliers'] as List : const [])) {
          final s = PoSupplier.fromJson(x);
          if (s != null && seen.add(s.name.toLowerCase())) out.add(s);
        }
        for (final n in (j['names'] is List ? j['names'] as List : const [])) {
          final name = '$n'.trim();
          if (name.isNotEmpty && seen.add(name.toLowerCase())) out.add(PoSupplier(name, 'whatsapp', false, '', '', ''));
        }
        return out;
      }
    } catch (_) {}
    return <PoSupplier>[];
  }

  /// Suggestions + whether they are fresh (true) or the last copy kept on the phone (false).
  static Future<(List<PoSuggestion>, bool)> suggestions({bool refresh = true}) async {
    var fresh = false;
    final p = await Lan.load();
    if (p != null && refresh) {
      try {
        final r = await http.get(Uri.parse('${p.base}/po/suggestions'), headers: Lan.headers(p)).timeout(const Duration(seconds: 25));
        if (r.statusCode == 200) {
          await Db.setSetting('po_suggestions', utf8.decode(r.bodyBytes));
          fresh = true;
        }
      } catch (_) {}
    }
    final out = <PoSuggestion>[];
    try {
      final j = jsonDecode(await Db.getSetting('po_suggestions', '{}'));
      if (j is Map && j['rows'] is List) {
        for (final x in j['rows'] as List) {
          final s = PoSuggestion.fromJson(x);
          if (s != null) out.add(s);
        }
      }
    } catch (_) {}
    return (out, fresh);
  }

  // ------------------------------------------------------------------------------------------------ sending
  static String newId() {
    final r = Random.secure();
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}-${r.nextInt(1 << 31).toRadixString(16)}${r.nextInt(1 << 31).toRadixString(16)}';
  }

  static String _stamp() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)} ${two(n.hour)}:${two(n.minute)}';
  }

  static bool _isNetwork(Object e) =>
      e is SocketException || e is TimeoutException || e is http.ClientException || e is HandshakeException || e is LanException && e.unreachable;

  /// Sends (or queues when the PC cannot be reached).  Returns the record; for WhatsApp / e-mail the record carries the link to open.
  /// Throws LanException only for an order the PC REFUSES (nothing to retry).
  static Future<PoRecord> send(String supplier, List<PoLine> lines, {required String channel, String notes = '', bool prices = false}) async {
    await load();
    final id = newId();
    final payload = <String, dynamic>{
      'client_po_id': id,
      'supplier': supplier,
      'channel': channel,
      'notes': notes,
      'prices': prices,
      'lang': L.ar ? 'ar' : 'en',
      'device_name': await Db.getSetting('device_name'),
      'created': _stamp(),
      'items': [
        for (final l in lines.where((x) => x.qty > 0))
          {'barcode': l.barcode, 'name': l.name, 'qty': l.qty, if (l.cost > 0) 'unit_cost': l.cost}
      ],
    };
    final n = (payload['items'] as List).length;
    if (n == 0) throw LanException(tr('po_empty'));
    final rec = PoRecord(id, supplier, channel, 'queued', '', '${payload['created']}', n);
    try {
      await _post(payload, rec);
    } catch (e) {
      if (!_isNetwork(e)) rethrow;
      final q = await _queue();
      q.add(payload);
      await _saveQueue(q);
    }
    _upsert(rec);
    await _saveHistory();
    return rec;
  }

  /// POST one payload and fill `rec` from the answer.
  static Future<void> _post(Map<String, dynamic> payload, PoRecord rec) async {
    final p = await Lan.load();
    if (p == null) throw LanException(tr('lan_not_paired'));
    final r = await http
        .post(Uri.parse('${p.base}/purchase_orders'), headers: {...Lan.headers(p), 'Content-Type': 'application/json; charset=utf-8'}, body: utf8.encode(jsonEncode(payload)))
        .timeout(const Duration(seconds: 45));
    if (r.statusCode == 401) throw LanException(tr('lan_bad_token'));
    if (r.statusCode == 404) throw LanException(tr('po_old_pc'));
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final m = j is Map ? j : const {};
    if (r.statusCode == 400) throw LanException('${m['error'] ?? 'bad order'}');
    if (r.statusCode != 200) throw LanException('HTTP ${r.statusCode}', unreachable: true);
    rec.status = '${m['status'] ?? 'sent'}';
    rec.poNumber = '${m['po_number'] ?? ''}';
    rec.link = '${m['link'] ?? ''}';
    rec.error = '${m['error'] ?? ''}';
    if (m['channel'] != null) rec.channel = '${m['channel']}';
  }

  /// Called by every sync round (and by the background task): sends what waited for the PC.
  static Future<int> flush() async {
    if (_flushing) return 0;
    _flushing = true;
    var sent = 0;
    try {
      await load();
      final q = await _queue();
      if (q.isEmpty) return 0;
      final keep = <Map<String, dynamic>>[];
      for (final payload in q) {
        final id = '${payload['client_po_id']}';
        final old = history.value.where((x) => x.clientId == id).toList();
        final rec = old.isNotEmpty
            ? old.first
            : PoRecord(id, '${payload['supplier']}', '${payload['channel']}', 'queued', '', '${payload['created'] ?? _stamp()}', (payload['items'] as List).length);
        try {
          await _post(payload, rec);
          _upsert(rec);
          sent++;
          final ok = rec.status == 'sent' || rec.status == 'ready' || rec.status == 'draft';
          await Notifier.show(id.hashCode & 0x7fffffff, tr(ok ? 'po_notif_ok' : 'po_notif_fail'),
              ok ? tr(rec.status == 'ready' ? 'po_notif_ready_body' : 'po_notif_ok_body', [rec.supplier, rec.poNumber]) : tr('po_notif_fail_body', [rec.supplier, rec.error]),
              payload: 'po');
        } catch (e) {
          if (_isNetwork(e)) {
            keep.add(payload); // still offline: next round
          } else {
            rec.status = 'failed';
            rec.error = e is LanException ? e.message : '$e';
            _upsert(rec); // refused for good: not retried
          }
        }
      }
      await _saveQueue(keep);
      await _saveHistory();
    } finally {
      _flushing = false;
    }
    return sent;
  }

  static void open() => onOpen?.call();
}
