import 'package:flutter/material.dart';
import 'engine.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'theme.dart';
import 'widgets/anim.dart';

void main() => runApp(const JoApp());

class JoApp extends StatelessWidget {
  const JoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'JØ PHARMA',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child ?? const SizedBox()),
        home: const Root(),
      );
}

enum _Stage { connecting, offline, login, app }

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  _Stage _s = _Stage.connecting;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    setState(() => _s = _Stage.connecting);
    final ok = await Engine.connect();
    if (!mounted) return;
    setState(() => _s = ok ? _Stage.login : _Stage.offline);
  }

  @override
  Widget build(BuildContext context) {
    Widget w;
    switch (_s) {
      case _Stage.connecting:
        w = const Center(key: ValueKey('c'), child: CircularProgressIndicator(color: JC.gold));
        break;
      case _Stage.offline:
        w = Center(
          key: const ValueKey('o'),
          child: FadeSlide(
            child: JCard(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.power_off_outlined, color: JC.warn, size: 46),
                const SizedBox(height: 12),
                const Text('محرك JO PHARMA غير شغّال', style: TextStyle(color: JC.gold, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('شغّل jo_engine.py (أو jo_engine.exe) ثم اضغط إعادة المحاولة.',
                    textAlign: TextAlign.center, style: TextStyle(color: JC.silverDim)),
                const SizedBox(height: 18),
                GoldButton(label: 'إعادة المحاولة', icon: Icons.refresh, onPressed: _connect),
              ]),
            ),
          ),
        );
        break;
      case _Stage.login:
        w = LoginScreen(key: const ValueKey('l'), onDone: () => setState(() => _s = _Stage.app));
        break;
      case _Stage.app:
        w = Shell(
            key: const ValueKey('a'),
            onLogout: () {
              Engine.logout();
              setState(() => _s = _Stage.login);
            });
        break;
    }
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
        child: w,
      ),
    );
  }
}
