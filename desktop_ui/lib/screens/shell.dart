import 'package:flutter/material.dart';
import '../engine.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import 'dashboard.dart';
import 'pos.dart';
import 'sales.dart';

class _Dest {
  final IconData icon;
  final String label;
  final Widget Function() build;
  final bool keepAlive; // the POS keeps its cart when you switch pages; the others reload when opened
  const _Dest(this.icon, this.label, this.build, {this.keepAlive = false});
}

/// Sidebar (collapsible, with a gold indicator that slides between items) + animated page area.
class Shell extends StatefulWidget {
  final VoidCallback onLogout;
  const Shell({super.key, required this.onLogout});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  bool _wide = true;
  final Set<int> _visited = {0};
  final Map<int, int> _gen = {};
  static const _itemH = 54.0;

  late final List<_Dest> _dests = [
    _Dest(Icons.point_of_sale, 'نقطة البيع', () => const PosScreen(), keepAlive: true),
    if (Engine.user!.isManager) _Dest(Icons.insights_outlined, 'اليوم', () => const DashboardScreen()),
    _Dest(Icons.receipt_long_outlined, 'المبيعات', () => const SalesScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final w = _wide ? 220.0 : 76.0;
    return Row(children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: w,
        decoration: const BoxDecoration(color: JC.surface, border: Border(left: BorderSide(color: JC.border))),
        child: Column(children: [
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _wide
                ? const Text('JØ PHARMA', key: ValueKey('w'), style: TextStyle(color: JC.gold, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5))
                : const Text('JØ', key: ValueKey('n'), style: TextStyle(color: JC.gold, fontSize: 22, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: SizedBox(
              height: _itemH * _dests.length,
              child: Stack(children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  top: _i * _itemH,
                  left: 0,
                  right: 0,
                  height: _itemH - 6,
                  child: Container(
                    decoration: BoxDecoration(
                      color: JC.gold.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: JC.gold.withOpacity(0.7)),
                    ),
                  ),
                ),
                for (var k = 0; k < _dests.length; k++)
                  Positioned(
                    top: k * _itemH,
                    left: 0,
                    right: 0,
                    height: _itemH - 6,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        if (k != _i && !_dests[k].keepAlive) _gen[k] = (_gen[k] ?? 0) + 1;
                        _i = k;
                        _visited.add(k);
                      }),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(children: [
                            AnimatedScale(
                                scale: k == _i ? 1.12 : 1,
                                duration: const Duration(milliseconds: 220),
                                child: Icon(_dests[k].icon, color: k == _i ? JC.gold : JC.muted, size: 24)),
                            if (_wide) ...[
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Text(_dests[k].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                      style: TextStyle(color: k == _i ? JC.gold : JC.silverDim, fontWeight: FontWeight.w700, fontSize: 15))),
                            ],
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          const Spacer(),
          if (_wide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(Engine.user!.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: JC.silverDim, fontSize: 13)),
            ),
          IconButton(tooltip: 'تسجيل الخروج', onPressed: widget.onLogout, icon: const Icon(Icons.logout, color: JC.muted)),
          IconButton(
              tooltip: _wide ? 'تصغير' : 'توسيع',
              onPressed: () => setState(() => _wide = !_wide),
              icon: AnimatedRotation(
                  turns: _wide ? 0 : 0.5, duration: const Duration(milliseconds: 260), child: const Icon(Icons.chevron_right, color: JC.muted))),
          const SizedBox(height: 10),
        ]),
      ),
      Expanded(
        child: IndexedStack(index: _i, children: [
          for (var k = 0; k < _dests.length; k++)
            _visited.contains(k)
                ? _PageHost(
                    key: ValueKey('p$k-${_gen[k] ?? 0}'),
                    active: k == _i,
                    child: Padding(padding: const EdgeInsets.all(18), child: _dests[k].build()))
                : const SizedBox(),
        ]),
      ),
    ]);
  }
}

/// Fades / slides a page in each time it becomes the active one (inactive pages are kept alive by the IndexedStack).
class _PageHost extends StatelessWidget {
  final bool active;
  final Widget child;
  const _PageHost({super.key, required this.active, required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: active ? 1 : 0),
        duration: const Duration(milliseconds: active ? 340 : 1),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: c)),
        child: child,
      );
}
