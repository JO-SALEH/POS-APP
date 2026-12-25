import 'package:flutter/material.dart';
import '../engine.dart';
import '../theme.dart';
import '../widgets/anim.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LoginScreen({super.key, required this.onDone});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _u = TextEditingController(text: 'admin');
  final _p = TextEditingController();
  final _pf = FocusNode();
  String _err = '';
  bool _busy = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void dispose() {
    _u.dispose();
    _p.dispose();
    _pf.dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      await Engine.login(_u.text, _p.text);
      if (mounted) widget.onDone();
    } on EngineError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.code == 'bad_login' ? 'اسم المستخدم أو كلمة المرور غير صحيحة' : e.message;
      });
      _shake.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FadeSlide(
        from: const Offset(0, 0.08),
        duration: const Duration(milliseconds: 600),
        child: AnimatedBuilder(
          animation: _shake,
          builder: (_, child) {
            final dx = (1 - _shake.value) * 14 * (_shake.value == 0 ? 0 : ((_shake.value * 8).floor().isEven ? 1 : -1));
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: SizedBox(
            width: 380,
            child: JCard(
              padding: const EdgeInsets.all(28),
              borderColor: JC.gold.withOpacity(0.5),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('JØ PHARMA',
                    textAlign: TextAlign.center, style: TextStyle(color: JC.gold, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2)),
                const SizedBox(height: 4),
                Text(Engine.pharmacy.isEmpty ? 'تسجيل الدخول' : Engine.pharmacy,
                    textAlign: TextAlign.center, style: const TextStyle(color: JC.silverDim)),
                const SizedBox(height: 22),
                TextField(
                    controller: _u,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _pf.requestFocus(),
                    decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person_outline))),
                const SizedBox(height: 12),
                TextField(
                    controller: _p,
                    focusNode: _pf,
                    obscureText: true,
                    autofocus: true,
                    onSubmitted: (_) => _go(),
                    decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock_outline))),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  child: _err.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: JC.danger))),
                ),
                const SizedBox(height: 18),
                _busy
                    ? const Center(child: SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: JC.gold)))
                    : GoldButton(label: 'دخول', icon: Icons.login, onPressed: _go),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
