import 'dart:async';
import 'package:flutter/material.dart';
import '../engine.dart';
import '../theme.dart';
import '../widgets/anim.dart';

class CartLine {
  final Map<String, dynamic> med;
  int qty;
  CartLine(this.med, this.qty);
  int get id => med['id'] as int;
  double get price => (med['price'] as num).toDouble();
  int get stock => (med['quantity'] as num?)?.toInt() ?? 0;
  double get total => price * qty;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});
  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _q = TextEditingController();
  final _focus = FocusNode();
  final _disc = TextEditingController();
  Timer? _deb;
  int _seq = 0; // drops answers of older searches
  List<Map<String, dynamic>> _res = [];
  bool _loading = true;
  String _err = '';
  final List<CartLine> _cart = [];

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _deb?.cancel();
    _q.dispose();
    _disc.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>?> _search(String q) async {
    final my = ++_seq;
    try {
      final r = await Engine.meds(q.trim());
      if (!mounted || my != _seq) return null;
      setState(() {
        _res = r;
        _loading = false;
        _err = '';
      });
      return r;
    } on EngineError catch (e) {
      if (mounted && my == _seq) {
        setState(() {
          _loading = false;
          _err = e.message;
        });
      }
      return null;
    }
  }

  void _onChanged(String v) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 220), () => _search(v));
  }

  /// Enter (a scanner sends Enter after the code): an exact single hit goes straight to the cart.
  Future<void> _onSubmit(String v) async {
    _deb?.cancel();
    final r = await _search(v);
    if (r != null && r.length == 1 && v.trim().isNotEmpty) {
      _add(r.first);
      _q.clear();
      _search('');
    }
    _focus.requestFocus();
  }

  void _add(Map<String, dynamic> m) {
    setState(() {
      final i = _cart.indexWhere((l) => l.id == m['id']);
      if (i >= 0) {
        _cart[i].qty++;
      } else {
        _cart.insert(0, CartLine(m, 1));
      }
    });
  }

  void _clear() => setState(() {
        _cart.clear();
        _disc.clear();
      });

  double get _sub => _cart.fold(0.0, (a, l) => a + l.total);
  double get _discount {
    final d = double.tryParse(_disc.text.trim().replaceAll(',', '.')) ?? 0;
    return d.clamp(0, _sub).toDouble();
  }

  double get _tax => (_sub - _discount) * Engine.taxRate / 100;
  double get _net => _sub - _discount + _tax;

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    final lim = Engine.maxDiscount;
    if (lim != null && _discount > _sub * lim / 100 + 0.005) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('الحد الأقصى للخصم ${lim.toStringAsFixed(0)}٪')));
      return;
    }
    final receipt = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CheckoutDialog(lines: List<CartLine>.from(_cart), discount: _discount, net: _net),
    );
    if (receipt != null && mounted) {
      _clear();
      _search(_q.text);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ الفاتورة $receipt')));
    }
    _focus.requestFocus();
  }

  Color _stockColor(Map<String, dynamic> m) {
    final q = (m['quantity'] as num?)?.toInt() ?? 0;
    final u = (m['unit_quantity'] as num?)?.toInt() ?? 0;
    if (q == 0 && u == 0) return JC.danger;
    if (q <= ((m['min_quantity'] as num?)?.toInt() ?? 0)) return JC.warn;
    return JC.success;
  }

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const PageTitle('نقطة البيع'),
          TextField(
            controller: _q,
            focusNode: _focus,
            autofocus: true,
            onChanged: _onChanged,
            onSubmitted: _onSubmit,
            decoration: const InputDecoration(hintText: 'ابحث بالاسم أو امسح الباركود ثم Enter', prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: JC.gold))
                : _err.isNotEmpty
                    ? Center(child: Text(_err, style: const TextStyle(color: JC.danger)))
                    : _res.isEmpty
                        ? const Center(child: Text('لا توجد نتائج', style: TextStyle(color: JC.muted)))
                        : GridView.builder(
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 230, mainAxisExtent: 112, crossAxisSpacing: 10, mainAxisSpacing: 10),
                            itemCount: _res.length,
                            itemBuilder: (_, i) {
                              final m = _res[i];
                              final c = _stockColor(m);
                              return FadeSlide(
                                key: ValueKey('${m['id']}-${_seq}'),
                                delay: Duration(milliseconds: i < 16 ? 25 * i : 0),
                                child: Pressable(
                                  onTap: () => _add(m),
                                  child: JCard(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Expanded(
                                          child: Text('${m['name']}',
                                              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                                      Row(children: [
                                        Text(money((m['price'] as num).toDouble()),
                                            style: const TextStyle(color: JC.gold, fontWeight: FontWeight.w800, fontSize: 16)),
                                        const Spacer(),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: c.withOpacity(0.16), borderRadius: BorderRadius.circular(10)),
                                          child: Text('${m['quantity']}', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
                                        ),
                                      ]),
                                    ]),
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ]),
      ),
      const SizedBox(width: 14),
      SizedBox(width: 400, child: _cartPanel()),
    ]);
  }

  Widget _cartPanel() => JCard(
        padding: const EdgeInsets.all(14),
        borderColor: JC.gold.withOpacity(0.35),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.shopping_bag_outlined, color: JC.gold),
            const SizedBox(width: 8),
            const Text('السلة', style: TextStyle(color: JC.gold, fontSize: 18, fontWeight: FontWeight.w800)),
            const Spacer(),
            if (_cart.isNotEmpty) TextButton(onPressed: _clear, child: const Text('تفريغ', style: TextStyle(color: JC.danger))),
          ]),
          const Divider(),
          Expanded(
            child: _cart.isEmpty
                ? const Center(child: Text('السلة فارغة', style: TextStyle(color: JC.muted)))
                : ListView.builder(
                    itemCount: _cart.length,
                    itemBuilder: (_, i) {
                      final l = _cart[i];
                      final over = l.qty > l.stock;
                      return FadeSlide(
                        key: ObjectKey(l),
                        from: const Offset(0.08, 0),
                        duration: const Duration(milliseconds: 280),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: JC.surface3,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: over ? JC.warn.withOpacity(0.7) : JC.border)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${l.med['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Row(children: [
                              _qtyBtn(Icons.remove, () => setState(() => l.qty > 1 ? l.qty-- : _cart.remove(l))),
                              SizedBox(
                                  width: 40,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 150),
                                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                                    child: Text('${l.qty}',
                                        key: ValueKey(l.qty), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                  )),
                              _qtyBtn(Icons.add, () => setState(() => l.qty++)),
                              const SizedBox(width: 8),
                              Text('× ${money(l.price)}', style: const TextStyle(color: JC.muted, fontSize: 12)),
                              if (over) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.warning_amber_rounded, color: JC.warn, size: 16)),
                              const Spacer(),
                              Text(money(l.total), style: const TextStyle(color: JC.gold, fontWeight: FontWeight.w800)),
                              IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => setState(() => _cart.remove(l)),
                                  icon: const Icon(Icons.close, size: 18, color: JC.muted)),
                            ]),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
          const Divider(),
          _row('المجموع', money(_sub)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              const Text('خصم', style: TextStyle(color: JC.silverDim)),
              const Spacer(),
              SizedBox(
                  width: 110,
                  child: TextField(
                      controller: _disc,
                      onChanged: (_) => setState(() {}),
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(isDense: true, hintText: '0', contentPadding: EdgeInsets.symmetric(vertical: 10)))),
            ]),
          ),
          if (Engine.taxRate > 0) _row('ضريبة ${Engine.taxRate.toStringAsFixed(Engine.taxRate % 1 == 0 ? 0 : 1)}٪', money(_tax)),
          const SizedBox(height: 6),
          Row(children: [
            const Text('الصافي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const Spacer(),
            CountUp(value: _net, format: money, style: const TextStyle(color: JC.gold, fontSize: 26, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 12),
          GoldButton(label: 'دفع', icon: Icons.payments_outlined, onPressed: _cart.isEmpty ? null : _checkout),
        ]),
      );

  Widget _row(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Text(a, style: const TextStyle(color: JC.silverDim)), const Spacer(), Text(b)]));

  Widget _qtyBtn(IconData i, VoidCallback f) => Pressable(
      onTap: f,
      radius: BorderRadius.circular(10),
      child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: JC.surface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: JC.borderHi)),
          child: Icon(i, size: 17, color: JC.gold)));
}

class _CheckoutDialog extends StatefulWidget {
  final List<CartLine> lines;
  final double discount, net;
  const _CheckoutDialog({required this.lines, required this.discount, required this.net});
  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<_CheckoutDialog> {
  String _pay = 'Cash';
  final _recv = TextEditingController();
  final _cust = TextEditingController();
  bool _busy = false;
  String _err = '';
  String? _done;

  static const _pays = [('Cash', 'نقدي', Icons.payments_outlined), ('Card', 'بطاقة', Icons.credit_card), ('Wallet', 'محفظة', Icons.account_balance_wallet_outlined), ('Credit', 'آجل', Icons.schedule)];

  @override
  void dispose() {
    _recv.dispose();
    _cust.dispose();
    super.dispose();
  }

  double get _received => double.tryParse(_recv.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _pay1() async {
    if (_pay == 'Cash' && _received > 0 && _received + 0.001 < widget.net) {
      setState(() => _err = 'المبلغ المستلم أقل من الصافي');
      return;
    }
    if (_pay == 'Credit' && _cust.text.trim().isEmpty) {
      setState(() => _err = 'البيع الآجل يحتاج اسم عميل');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final r = await Engine.sell(
        [for (final l in widget.lines) {'id': l.id, 'barcode': l.med['barcode'], 'name': l.med['name'], 'price': l.price, 'qty': l.qty}],
        customer: _cust.text.trim(),
        discount: widget.discount,
        payment: _pay,
        received: _received,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = '${r['receipt_no']}';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted) Navigator.of(context).pop(_done);
    } on EngineError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final change = _pay == 'Cash' && _received > widget.net ? _received - widget.net : 0.0;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _done != null
                ? Column(key: const ValueKey('done'), mainAxisSize: MainAxisSize.min, children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.elasticOut,
                      builder: (_, v, c) => Transform.scale(scale: v, child: c),
                      child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: JC.success.withOpacity(0.16)),
                          child: const Icon(Icons.check_rounded, color: JC.success, size: 54)),
                    ),
                    const SizedBox(height: 14),
                    const Text('تمت العملية', style: TextStyle(color: JC.success, fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(_done!, style: const TextStyle(color: JC.silverDim)),
                  ])
                : Column(key: const ValueKey('form'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('إتمام البيع', style: TextStyle(color: JC.gold, fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    Center(child: Text(money(widget.net), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: JC.silver))),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                      for (final p in _pays)
                        ChoiceChip(
                          avatar: Icon(p.$3, size: 18, color: _pay == p.$1 ? JC.onGold : JC.muted),
                          label: Text(p.$2),
                          selected: _pay == p.$1,
                          selectedColor: JC.gold,
                          labelStyle: TextStyle(color: _pay == p.$1 ? JC.onGold : JC.silverDim, fontWeight: FontWeight.w700),
                          onSelected: _busy ? null : (_) => setState(() => _pay = p.$1),
                        ),
                    ]),
                    const SizedBox(height: 14),
                    if (_pay == 'Cash') ...[
                      TextField(
                          controller: _recv,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _pay1(),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'المبلغ المستلم (اختياري)')),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        child: change > 0
                            ? Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text('الباقي: ${money(change)}', style: const TextStyle(color: JC.success, fontWeight: FontWeight.w800, fontSize: 18)))
                            : const SizedBox(width: double.infinity),
                      ),
                    ],
                    if (_pay == 'Credit') TextField(controller: _cust, decoration: const InputDecoration(labelText: 'اسم العميل')),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      child: _err.isEmpty
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err, style: const TextStyle(color: JC.danger))),
                    ),
                    const SizedBox(height: 18),
                    Row(children: [
                      Expanded(child: TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('إلغاء'))),
                      const SizedBox(width: 8),
                      Expanded(
                          flex: 2,
                          child: _busy
                              ? const Center(child: SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: JC.gold)))
                              : GoldButton(label: 'تأكيد', icon: Icons.check, onPressed: _pay1)),
                    ]),
                  ]),
          ),
        ),
      ),
    );
  }
}
