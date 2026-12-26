import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../access.dart';
import '../api.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets.dart';
import 'shell.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final user = auth.currentSession?.user;
        if (user == null) return const LoginPage();
        return MemberGate(key: ValueKey(user.id));
      },
    );
  }
}

class MemberGate extends StatelessWidget {
  const MemberGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surface,
      child: FutureLoader<Access>(
        load: () async => access = await Api.access() ?? const Access(),
        builder: (context, current) {
          if (current.admin || current.permissions.isNotEmpty) return const Shell();
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('الحساب ده مالوش صلاحيات لسه، كلم مدير النظام يفعّلك'),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: Api.signOut, child: const Text('تسجيل الخروج')),
              ],
            ),
          );
        },
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_login.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'اكتب اسم المستخدم وكلمة السر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.signIn(_login.text.trim(), _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = Align(
      alignment: isWide(context) ? Alignment.center : Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تسجيل الدخول', style: type(26, weight: FontWeight.w700)),
                const SizedBox(height: 28),
                TextField(
                  controller: _login,
                  keyboardType: TextInputType.text,
                  autocorrect: false,
                  enableSuggestions: false,
                  textDirection: TextDirection.ltr,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _password,
                  obscureText: true,
                  textDirection: TextDirection.ltr,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(labelText: 'كلمة السر'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: danger)),
                ],
                const SizedBox(height: 20),
                FilledButton(onPressed: _busy ? null : _submit, child: const Text('دخول')),
              ],
            ),
          ),
        ),
      ),
    );
    if (!isWide(context)) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            const SizedBox(height: 190, width: double.infinity, child: _Cover(compact: true)),
            Expanded(child: form),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          const Expanded(flex: 6, child: _Cover()),
          Expanded(flex: 5, child: form),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final plate = compact ? 210.0 : 560.0;
    return ClipRect(
      child: ColoredBox(
        color: navy,
        child: Stack(
          children: [
            PositionedDirectional(
              end: -plate * 0.28,
              bottom: -plate * 0.3,
              child: PlateMark(size: plate),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? 24 : 56),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Text(
                    appName,
                    style: type(compact ? 34 : 56, weight: FontWeight.w700, color: Colors.white, height: 1.3),
                  ),
                  SizedBox(height: compact ? 6 : 12),
                  Text(
                    'من شراء الخامة لحد ربح الطبق',
                    style: type(compact ? 15 : 21, color: const Color(0xFFC5CDE6)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
