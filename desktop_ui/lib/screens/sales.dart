import 'package:flutter/material.dart';
import '../engine.dart';
import '../theme.dart';
import '../widgets/anim.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});
  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  List<Map<String, dynamic>>? _rows;
  String _err = '';
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Engine.sales(q: _q.text.trim());
      if (mounted) setState(() => _rows = r);
    } on EngineError catch (e) {
      if (mounted) setState(() => _err = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows == null ? 0.0 : rows.fold<double>(0, (a, e) => a + ((e['net_total'] as num?)?.toDouble() ?? 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageTitle('مبيعات اليوم', actions: [
        if (rows != null) CountUp(value: total, format: money, style: const TextStyle(color: JC.silver, fontSize: 18, fontWeight: FontWeight.w800)),
        IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh, color: JC.gold)),
      ]),
      TextField(
          controller: _q,
          onSubmitted: (_) => _load(),
          decoration: const InputDecoration(hintText: 'بحث برقم الفاتورة أو العميل أو الكاشير', prefixIcon: Icon(Icons.search))),
      const SizedBox(height: 12),
      Expanded(
        child: rows == null
            ? Center(child: _err.isEmpty ? const CircularProgressIndicator(color: JC.gold) : Text(_err, style: const TextStyle(color: JC.danger)))
            : rows.isEmpty
                ? const Center(child: Text('لا توجد فواتير', style: TextStyle(color: JC.muted)))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final net = (r['net_total'] as num?)?.toDouble() ?? 0;
                      final isReturn = r['ref_sale_id'] != null || net < 0;
                      return FadeSlide(
                        delay: Duration(milliseconds: i < 12 ? 30 * i : 0),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: JCard(
                            child: Row(children: [
                              Icon(isReturn ? Icons.undo : Icons.receipt_long_outlined, color: isReturn ? JC.warn : JC.gold),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${r['receipt_no']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text('${r['date_time'] ?? ''}  ·  ${r['customer_name'] ?? ''}  ·  ${r['cashier_name'] ?? ''}',
                                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JC.muted, fontSize: 12)),
                                ]),
                              ),
                              Text(money(net), style: TextStyle(color: net < 0 ? JC.warn : JC.silver, fontWeight: FontWeight.w800, fontSize: 16)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    ]);
  }
}
