import 'package:flutter/material.dart';
import '../engine.dart';
import '../theme.dart';
import '../widgets/anim.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _s;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await Engine.stats();
      if (mounted) setState(() => _s = s);
    } on EngineError catch (e) {
      if (mounted) setState(() => _err = e.message);
    }
  }

  double _n(String k) => (_s?[k] as num?)?.toDouble() ?? 0;

  Widget _kpi(String label, double v, IconData icon, Color color, int i, {bool isMoney = true}) => Expanded(
        child: FadeSlide(
          delay: Duration(milliseconds: 80 * i),
          child: JCard(
            child: Row(children: [
              Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: color.withOpacity(0.14), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: JC.muted, fontSize: 13)),
                  const SizedBox(height: 4),
                  CountUp(
                      value: v,
                      format: (x) => isMoney ? money(x) : x.round().toString(),
                      style: const TextStyle(color: JC.silver, fontSize: 22, fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_s == null) {
      return Center(child: _err.isEmpty ? const CircularProgressIndicator(color: JC.gold) : Text(_err, style: const TextStyle(color: JC.danger)));
    }
    final week = (_s!['week'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final top = (_s!['top'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final maxRev = week.fold<double>(1, (m, e) => ((e['revenue'] as num).toDouble() > m) ? (e['revenue'] as num).toDouble() : m);
    return ListView(children: [
      PageTitle('اليوم', actions: [IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh, color: JC.gold))]),
      Row(children: [
        _kpi('مبيعات اليوم', _n('revenue'), Icons.payments_outlined, JC.gold, 0),
        const SizedBox(width: 12),
        _kpi('عدد الفواتير', _n('orders'), Icons.receipt_long_outlined, JC.success, 1, isMoney: false),
        const SizedBox(width: 12),
        _kpi('الربح', _n('profit'), Icons.trending_up, JC.success, 2),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        _kpi('نواقص', _n('low'), Icons.warning_amber_rounded, JC.warn, 3, isMoney: false),
        const SizedBox(width: 12),
        _kpi('قريبة الانتهاء', _n('expiring'), Icons.hourglass_bottom, JC.danger, 4, isMoney: false),
        const SizedBox(width: 12),
        _kpi('قيمة المخزون (بيع)', _n('stock_retail'), Icons.inventory_2_outlined, JC.gold, 5),
      ]),
      const SizedBox(height: 18),
      FadeSlide(
        delay: const Duration(milliseconds: 420),
        child: JCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('آخر 7 أيام', style: TextStyle(color: JC.gold, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 16),
            SizedBox(
              height: 190,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < week.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text(money((week[i]['revenue'] as num).toDouble()), style: const TextStyle(color: JC.silverDim, fontSize: 11)),
                        const SizedBox(height: 4),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: (week[i]['revenue'] as num).toDouble() / maxRev),
                          duration: Duration(milliseconds: 700 + i * 90),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => Container(
                            height: 120 * v + 2,
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [JC.goldHi, JC.goldDark]),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('${week[i]['d']}'.substring(5), style: const TextStyle(color: JC.muted, fontSize: 11)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      FadeSlide(
        delay: const Duration(milliseconds: 520),
        child: JCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('الأكثر مبيعاً', style: TextStyle(color: JC.gold, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            if (top.isEmpty) const Text('لا توجد مبيعات بعد', style: TextStyle(color: JC.muted)),
            for (var i = 0; i < top.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(width: 24, child: Text('${i + 1}', style: const TextStyle(color: JC.gold, fontWeight: FontWeight.w800))),
                  Expanded(child: Text('${top[i]['name']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${top[i]['qty']}', style: const TextStyle(color: JC.silverDim)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}
