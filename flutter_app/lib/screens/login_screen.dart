import '../widgets/monkey_mark.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/session.dart';
import '../core/ledger_file_io.dart' if (dart.library.js_interop) '../core/ledger_file_web.dart';
import '../theme.dart';
import '../widgets/connection_dialog.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController(text: classicUsername());
  final _password = TextEditingController();
  final _displayName = TextEditingController();

  bool _registering = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    final api = context.read<ApiClient>();
    final session = context.read<Session>();

    try {
      final user = _registering
          ? await api.post(
              '/auth/register',
              queueOnFailure: false,
              body: {
                'budget_sync': true,
                'username': _username.text.trim(),
                'display_name': _displayName.text.trim(),
                'password': _password.text,
              },
            )
          : await api.post(
              '/auth/login',
              queueOnFailure: false,
              body: {'budget_sync': true, 'username': _username.text.trim(), 'password': _password.text},
            );

      if (user is Map) {
        await session.signIn(Map<String, dynamic>.from(user));
      } else {
        setState(() => _error = 'Сервер вернул неожиданный ответ');
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final t = AppTheme.spec;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final art = switch (t.id) {
      AppThemeId.bento => 'day_astro',
      AppThemeId.paper => 'day_print',
      _ => 'train',
    };
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: Image.asset('assets/atlas/$art.webp', fit: BoxFit.cover, alignment: Alignment.center),
    );
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const MonkeyMark(),
            const SizedBox(width: 12),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Monkey App', style: AppText.display(25, height: 1.3)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (!wide) ...[SizedBox(height: compact ? 102 : 148, child: picture), const SizedBox(height: 24)],
        Text(
          _registering ? 'Создать аккаунт' : 'С возвращением',
          style: AppText.display(compact ? 24 : 30, height: 1.3),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _username,
          autofillHints: const [AutofillHints.username],
          decoration: const InputDecoration(hintText: 'Логин'),
          textInputAction: TextInputAction.next,
        ),
        if (_registering) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _displayName,
            decoration: const InputDecoration(hintText: 'Как тебя показывать'),
            textInputAction: TextInputAction.next,
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: InputDecoration(hintText: _registering ? 'Пароль' : 'Пароль, если задан'),
          onSubmitted: (_) => _busy ? null : _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: TextStyle(color: AppColors.red, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.bg))
              : Text(_registering ? 'Зарегистрироваться' : 'Войти'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _registering = !_registering;
                  _error = null;
                }),
          child: Text(_registering ? 'У меня уже есть аккаунт' : 'Создать аккаунт'),
        ),
        TextButton.icon(
          onPressed: _busy ? null : () => showConnectionDialog(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
          icon: const Icon(Icons.network_check_rounded, size: 18),
          label: const Text('Проверить подключение'),
        ),
      ],
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 16 : 26),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1140 : 390),
              child: wide
                  ? Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: MediaQuery.sizeOf(context).height.clamp(540.0, 780.0) - 54,
                            child: picture,
                          ),
                        ),
                        const SizedBox(width: 48),
                        SizedBox(width: 360, child: form),
                        const SizedBox(width: 24),
                      ],
                    )
                  : form,
            ),
          ),
        ),
      ),
    );
  }
}
