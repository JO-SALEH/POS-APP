import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class EngineError implements Exception {
  final String code;
  final String message;
  EngineError(this.code, [this.message = '']);
  @override
  String toString() => message.isEmpty ? code : message;
}

class AppUser {
  final int id;
  final String username, fullName, role;
  AppUser(this.id, this.username, this.fullName, this.role);
  bool get isManager => role == 'admin' || role == 'manager';
}

/// Talks to the Python engine (jo_engine.py) on 127.0.0.1.  The engine owns the database, license, sync, suppliers and EDA.
class Engine {
  static String _base = '';
  static String _token = '';
  static String? _session;
  static AppUser? user;
  static String pharmacy = '';
  static double taxRate = 0;
  static double? maxDiscount; // null = unlimited

  static File _file() {
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
    return File('$home${Platform.pathSeparator}.jo_pharma${Platform.pathSeparator}engine.json');
  }

  /// Reads engine.json and pings the engine.  False = the engine is not running.
  static Future<bool> connect() async {
    try {
      final f = _file();
      if (!await f.exists()) return false;
      final j = jsonDecode(await f.readAsString()) as Map;
      _base = 'http://${j['host'] ?? '127.0.0.1'}:${j['port']}';
      _token = '${j['token']}';
      final r = await http.get(Uri.parse('$_base/ping'), headers: _h()).timeout(const Duration(seconds: 3));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Map<String, String> _h({bool json = false}) => {
        'X-JO-Token': _token,
        'X-JO-Client': 'desktop',
        if (_session != null) 'X-JO-Session': _session!,
        if (json) 'Content-Type': 'application/json',
      };

  static Future<Map<String, dynamic>> _req(String method, String path, {Map<String, dynamic>? body}) async {
    http.Response r;
    try {
      final u = Uri.parse('$_base$path');
      r = method == 'POST'
          ? await http.post(u, headers: _h(json: true), body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 30))
          : await http.get(u, headers: _h()).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw EngineError('timeout', 'المحرك لا يرد');
    } on SocketException {
      throw EngineError('offline', 'المحرك غير شغّال');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw EngineError('bad_response', 'رد غير مفهوم من المحرك');
    }
    if (r.statusCode == 401 && j['error'] == 'no_session') {
      _session = null;
      user = null;
    }
    if (j['ok'] != true) throw EngineError('${j['error'] ?? 'error'}', '${j['message'] ?? j['error'] ?? 'خطأ'}');
    return j;
  }

  static Future<void> login(String username, String password) async {
    final j = await _req('POST', '/ui/login', body: {'username': username, 'password': password});
    _session = '${j['session']}';
    final u = j['user'] as Map;
    user = AppUser(u['id'] as int, '${u['username']}', '${u['full_name']}', '${u['role']}');
    pharmacy = '${j['pharmacy'] ?? ''}';
    taxRate = (j['tax_rate'] as num?)?.toDouble() ?? 0;
    maxDiscount = (j['max_discount'] as num?)?.toDouble();
  }

  static void logout() {
    _session = null;
    user = null;
  }

  static Future<Map<String, dynamic>> stats() => _req('GET', '/ui/stats');

  static Future<List<Map<String, dynamic>>> meds(String q, {int limit = 40}) async {
    final j = await _req('GET', '/ui/meds?q=${Uri.encodeQueryComponent(q)}&limit=$limit');
    return (j['meds'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> sales({String? from, String? to, String q = ''}) async {
    final p = <String>[if (from != null) 'from=$from', if (to != null) 'to=$to', 'q=${Uri.encodeQueryComponent(q)}'];
    final j = await _req('GET', '/ui/sales?${p.join('&')}');
    return (j['sales'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<Map<String, dynamic>> sell(List<Map<String, dynamic>> lines,
          {String customer = '', double discount = 0, String payment = 'Cash', double received = 0}) =>
      _req('POST', '/ui/sell',
          body: {'lines': lines, 'customer': customer, 'discount': discount, 'payment': payment, 'received': received});
}
