/// MyCard 账号密码登录对话框（应用内直登，不走网页 SSO）。
library;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:flutter/material.dart';
import 'open_registration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 弹出登录表单；成功返回账号（已通过统一接口写入登录态），取消返回 null。
Future<MyCardAccount?> showMyCardLoginDialog(
  BuildContext context, {
  String? reason,
}) {
  return showDialog<MyCardAccount>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _MyCardLoginDialog(reason: reason),
  );
}

class _MyCardLoginDialog extends ConsumerStatefulWidget {
  const _MyCardLoginDialog({this.reason});

  final String? reason;

  @override
  ConsumerState<_MyCardLoginDialog> createState() => _MyCardLoginDialogState();
}

class _MyCardLoginDialogState extends ConsumerState<_MyCardLoginDialog> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _submitting = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final account = await ref
          .read(myCardAccountProvider.notifier)
          .signIn(username, password);
      if (!mounted) return;
      Navigator.of(context).pop(account);
    } on MyCardAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '登录失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF101C29),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFF2D495A)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.account_circle_outlined,
            size: 36,
            color: Color(0xFF65DCE5),
          ),
          SizedBox(height: 12),
          Text(
            '欢迎回来',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 25,
            ),
          ),
          SizedBox(height: 6),
          Text(
            '登录 MyCard，继续你的决斗',
            style: TextStyle(color: Color(0xFFA7BAC9), fontSize: 13),
          ),
        ],
      ),
      scrollable: true,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, minWidth: 260),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.reason != null) ...[
              Text(
                widget.reason!,
                style: TextStyle(color: Colors.blueGrey.shade400, fontSize: 12),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              style: const TextStyle(color: Colors.white),
              key: const ValueKey('mycard-login-username'),
              controller: _usernameCtrl,
              enabled: !_submitting,
              autofocus: true,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              decoration: const InputDecoration(
                labelText: '用户名',
                prefixIcon: Icon(Icons.person_outline),
                filled: true,
                fillColor: const Color(0xFF192B3B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                labelStyle: TextStyle(color: Color(0xFFA7BAC9)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              style: const TextStyle(color: Colors.white),
              key: const ValueKey('mycard-login-password'),
              controller: _passwordCtrl,
              focusNode: _passwordFocus,
              enabled: !_submitting,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: '密码',
                prefixIcon: const Icon(Icons.lock_outline),
                filled: true,
                fillColor: const Color(0xFF192B3B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                labelStyle: TextStyle(color: Color(0xFFA7BAC9)),
                isDense: true,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility_off : Icons.visibility,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const ValueKey('mycard-login-error'),
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      actions: [
        TextButton.icon(
          key: const ValueKey('mycard-register'),
          onPressed: _submitting ? null : () => openMyCardRegistration(context),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('注册账号'),
        ),
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF65DCE5),
            foregroundColor: const Color(0xFF10212B),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          ),
          key: const ValueKey('mycard-login-submit'),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('登录'),
        ),
      ],
    );
  }
}
