import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db.dart';
import '../i18n.dart';
import '../lan.dart';
import '../po.dart';
import '../theme.dart';
import 'home.dart';

/// Create a purchase order on the phone and send it to the supplier through the PC (WhatsApp / e-mail / the supplier's API / PDF).
/// Works offline: the order waits in a queue and goes out when the PC answers.
class PoNewScreen extends StatefulWidget {
  const PoNewScreen({super.key});
  @override
  State<PoNewScreen> createState() => _PoNewScreenState();
}

class _PoNewScreenState extends State<PoNewScreen> {
  List<PoSupplier> _sups = [];
  List<PoSuggestion> _sugg = [];
  bool _fresh = false;
  bool _loading = true;
  bool _sending = false;
  String? _supplier;
  String _channel = 'whatsapp';
  bool _prices = false;
  final _notes = TextEditingController();
  final _find = TextEditingController();
  final Map<String, PoLine> _lines = {}; // barcode -> chosen line
  final Set<String> _off = {}; // suggestions the user un-ticked
  List<Product> _found = [];
  Timer? _deb;

  @override
  void initState() {
    super.initState();
    unawaited(Po.load());
    unawaited(_load());
  }

  @override
  void dispose() {
    _deb?.cancel();
    _notes.dispose();
    _find.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = true}) async {
    setState(() => _loading = true);
    final s = await Po.suppliers(refresh: refresh);
    final g = await Po.suggestions(refresh: refresh);
    if (!mounted) return;
    setState(() {
      _sups = s;
      _sugg = g.$1;
      _fresh = g.$2;
      _loading = false;
      _supplier ??= _names().isEmpty ? null : _names().first;
      _applyDefaultChannel();
    });
  }

  List<String> _names() {
    final set = <String>{for (final s in _sups) s.name, for (final g in _sugg) if (g.supplier.isNotEmpty) g.supplier};
    final l = set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return l;
  }

  PoSupplier? get _prof {
    for (final s in _sups) {
      if (s.name == _supplier) return s;
    }
    return null;
  }

  void _applyDefaultChannel() {
    final p = _prof;
    _channel = (p != null && (p.channel != 'api' || p.apiReady)) ? p.channel : 'whatsapp';
  }

  List<PoSuggestion> get _visible => [for (final g in _sugg) if (g.supplier == _supplier) g];

  int _qtyOf(PoSuggestion g) => _lines[g.barcode]?.qty ?? g.packs;

  void _setQty(PoSuggestion g, int q) => setState(() {
        final v = q.clamp(0, 100000);
        _lines[g.barcode] = PoLine(g.barcode, g.name, v, g.cost);
        if (v == 0) {
          _off.add(g.barcode);
        } else {
          _off.remove(g.barcode);
        }
      });

  List<PoLine> _chosen() {
    final out = <PoLine>[];
    for (final g in _visible) {
      if (_off.contains(g.barcode)) continue;
      final q = _qtyOf(g);
      if (q > 0) out.add(PoLine(g.barcode, g.name, q, g.cost));
    }
    // products added by hand (not among the suggestions of this supplier)
    for (final l in _lines.values) {
      if (_visible.any((g) => g.barcode == l.barcode)) continue;
      if (l.qty > 0) out.add(l);
    }
    return out;
  }

  void _search(String q) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 250), () async {
      final t = q.trim();
      if (t.length < 2) {
        if (mounted) setState(() => _found = []);
        return;
      }
      final r = await Db.searchProducts(t, limit: 8);
      if (mounted) setState(() => _found = r);
    });
  }

  void _addProduct(Product p) {
    setState(() {
      final cur = _lines[p.barcode];
      _lines[p.barcode] = PoLine(p.barcode, p.name, (cur?.qty ?? 0) + 1, cur?.cost ?? 0);
      _off.remove(p.barcode);
      _find.clear();
      _found = [];
    });
  }

  Future<void> _send() async {
    final sup = _supplier;
    if (sup == null || sup.isEmpty) return toast(context, tr('po_pick_sup'));
    final lines = _chosen();
    if (lines.isEmpty) return toast(context, tr('po_empty'));
    if (!await confirmDialog(context, tr('po_confirm', [lines.length, sup]), tr('po_send'), tr('cancel'))) return;
    setState(() => _sending = true);
    try {
      final rec = await Po.send(sup, lines, channel: _channel, notes: _notes.text.trim(), prices: _prices);
      if (!mounted) return;
      if (rec.status == 'queued') {
        toast(context, tr('po_queued'));
      } else if (rec.status == 'failed') {
        toast(context, tr('po_failed', [rec.error]));
      } else if ((rec.status == 'ready') && rec.link.isNotEmpty) {
        final ok = await launchUrl(Uri.parse(rec.link), mode: LaunchMode.externalApplication);
        if (mounted) toast(context, ok ? tr('po_opened') : tr('po_open_fail'));
      } else {
        toast(context, tr('po_sent', [rec.poNumber]));
      }
      setState(() {
        _lines.clear();
        _off.clear();
        _notes.clear();
      });
    } on LanException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => _sending = false);
  }

  Widget _row(PoSuggestion g) {
    final on = !_off.contains(g.barcode);
    final q = _qtyOf(g);
    final name = L.ar && g.nameAr.isNotEmpty ? g.nameAr : g.name;
    final color = g.reason == 'out' ? JC.danger : (g.reason == 'low' ? JC.warn : JC.silverDim);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: JCard(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(children: [
          Checkbox(
            value: on,
            activeColor: JC.gold,
            checkColor: JC.onGold,
            onChanged: (v) => setState(() => v == true ? _off.remove(g.barcode) : _off.add(g.barcode)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w700)),
              Text('${tr('po_stock')}: ${g.stock}  ·  ${tr('po_why_${g.reason}')}', style: TextStyle(color: color, fontSize: 12)),
            ]),
          ),
          IconButton(onPressed: on ? () => _setQty(g, q - 1) : null, icon: const Icon(Icons.remove_circle_outline, color: JC.gold)),
          SizedBox(
            width: 34,
            child: Text('$q', textAlign: TextAlign.center, style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          IconButton(onPressed: on ? () => _setQty(g, q + 1) : null, icon: const Icon(Icons.add_circle_outline, color: JC.gold)),
        ]),
      ),
    );
  }

  Widget _manualRow(PoLine l) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: JCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(children: [
            Expanded(child: Text(l.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w700))),
            IconButton(onPressed: () => setState(() => l.qty = (l.qty - 1).clamp(0, 100000)), icon: const Icon(Icons.remove_circle_outline, color: JC.gold)),
            Text('${l.qty}', style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w800, fontSize: 16)),
            IconButton(onPressed: () => setState(() => l.qty += 1), icon: const Icon(Icons.add_circle_outline, color: JC.gold)),
          ]),
        ),
      );

  void _history() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: JC.surface2,
      isScrollControlled: true,
      builder: (_) => const _PoHistory(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = _names();
    final manual = [for (final l in _lines.values) if (!_visible.any((g) => g.barcode == l.barcode) && l.qty > 0) l];
    final prof = _prof;
    final chans = <String>['whatsapp', 'email', if (prof?.apiReady ?? false) 'api', 'file'];
    return Column(children: [
      PageTitle(tr('po_title'), actions: [
        IconButton(onPressed: _loading ? null : () => _load(), icon: const Icon(Icons.refresh, color: JC.gold)),
        IconButton(onPressed: _history, icon: const Icon(Icons.history, color: JC.gold)),
      ]),
      if (_loading) const LinearProgressIndicator(color: JC.gold, backgroundColor: JC.surface3),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [
          if (!_fresh && !_loading)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(tr('po_stale'), style: const TextStyle(color: JC.warn, fontSize: 12))),
          if (names.isEmpty && !_loading) EmptyState(icon: Icons.local_shipping_outlined, title: tr('po_none'), subtitle: tr('po_none_hint')),
          if (names.isNotEmpty) ...[
            JCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: DropdownButton<String>(
                value: _supplier,
                isExpanded: true,
                dropdownColor: JC.surface2,
                underline: const SizedBox.shrink(),
                style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w800, fontSize: 16),
                hint: Text(tr('po_pick_sup'), style: const TextStyle(color: JC.muted)),
                items: [for (final n in names) DropdownMenuItem<String>(value: n, child: Text(n))],
                onChanged: (v) => setState(() {
                  _supplier = v;
                  _lines.clear();
                  _off.clear();
                  _applyDefaultChannel();
                }),
              ),
            ),
            if (prof != null && (prof.payment.isNotEmpty || prof.delivery.isNotEmpty))
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                child: Text([if (prof.payment.isNotEmpty) '${tr('po_pay')}: ${prof.payment}', if (prof.delivery.isNotEmpty) '${tr('po_deliv')}: ${prof.delivery}'].join('   |   '),
                    style: const TextStyle(color: JC.muted, fontSize: 12)),
              ),
            const SizedBox(height: 10),
            if (_visible.isEmpty && manual.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(tr('po_no_sugg'), style: const TextStyle(color: JC.muted))),
            for (final g in _visible) _row(g),
            for (final l in manual) _manualRow(l),
            const SizedBox(height: 6),
            TextField(
              controller: _find,
              onChanged: _search,
              style: const TextStyle(color: JC.silver),
              decoration: InputDecoration(labelText: tr('po_add_product'), prefixIcon: const Icon(Icons.search, color: JC.gold)),
            ),
            for (final p in _found)
              ListTile(
                dense: true,
                title: Text(p.name, style: const TextStyle(color: JC.silver)),
                subtitle: Text(p.barcode, style: const TextStyle(color: JC.muted, fontSize: 12)),
                trailing: const Icon(Icons.add, color: JC.gold),
                onTap: () => _addProduct(p),
              ),
            const SizedBox(height: 12),
            JCard(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('po_channel'), style: const TextStyle(color: JC.gold, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, children: [
                  for (final c in chans)
                    ChoiceChip(
                      label: Text(tr('po_ch_$c')),
                      selected: _channel == c,
                      selectedColor: JC.gold.withOpacity(0.25),
                      labelStyle: TextStyle(color: _channel == c ? JC.gold : JC.silverDim, fontWeight: FontWeight.w700),
                      onSelected: (_) => setState(() => _channel = c),
                    ),
                ]),
                const SizedBox(height: 8),
                TextField(controller: _notes, style: const TextStyle(color: JC.silver), decoration: InputDecoration(labelText: tr('po_notes'))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: JC.gold,
                  title: Text(tr('po_prices'), style: const TextStyle(color: JC.silverDim, fontSize: 13)),
                  value: _prices,
                  onChanged: (v) => setState(() => _prices = v),
                ),
              ]),
            ),
          ],
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: SizedBox(
          width: double.infinity,
          child: GoldButton(
            label: '${tr('po_send')}  (${_chosen().length})',
            icon: Icons.send,
            onPressed: (_sending || _supplier == null) ? null : _send,
          ),
        ),
      ),
    ]);
  }
}

class _PoHistory extends StatelessWidget {
  const _PoHistory();

  Future<void> _open(BuildContext c, PoRecord r) async {
    if (r.link.isNotEmpty) await launchUrl(Uri.parse(r.link), mode: LaunchMode.externalApplication);
  }

  Color _col(String s) => s == 'sent' ? JC.success : (s == 'failed' ? JC.danger : (s == 'queued' ? JC.warn : JC.gold));

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ValueListenableBuilder<List<PoRecord>>(
          valueListenable: Po.history,
          builder: (_, rows, __) => rows.isEmpty
              ? Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(tr('po_hist_empty'), style: const TextStyle(color: JC.muted))))
              : ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
                  for (final r in rows)
                    ListTile(
                      title: Text('${r.supplier}  ·  ${r.poNumber.isEmpty ? '…' : r.poNumber}', style: const TextStyle(color: JC.silver, fontWeight: FontWeight.w700)),
                      subtitle: Text('${r.created}  ·  ${tr('orders_items', [r.items])}  ·  ${r.channel}${r.error.isEmpty ? '' : '\n${r.error}'}',
                          style: const TextStyle(color: JC.muted, fontSize: 12)),
                      trailing: Text(tr('po_st_${r.status}'), style: TextStyle(color: _col(r.status), fontWeight: FontWeight.w800)),
                      onTap: r.status == 'ready' ? () => _open(context, r) : null,
                    ),
                ]),
        ),
      );
}
