import 'package:account_mycard/mycard_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openMyCardRegistration(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.parse(MyCardAccountNotifier.signUpUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('无法打开浏览器');
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('无法打开注册页，请访问 accounts.moecube.com/signup'),
        ),
      );
    }
  }
}
