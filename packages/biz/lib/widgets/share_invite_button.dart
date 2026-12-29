import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

class ShareInviteButton extends StatelessWidget {
  const ShareInviteButton({super.key, required this.link});
  final String link;

  @override
  Widget build(BuildContext context) {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return TextButton.icon(
      icon: const Icon(Icons.share_outlined),
      label: Text(mobile ? '分享到微信等' : '分享'),
      onPressed: () async {
        final box = context.findRenderObject() as RenderBox;
        try {
          final result = await SharePlus.instance.share(
            ShareParams(
              text: link,
              sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
            ),
          );
          if (result.status != ShareResultStatus.unavailable) return;
        } catch (_) {
          // 平台没有可用的分享服务时保留复制入口。
        }
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('系统分享不可用，请复制分享链接')));
      },
    );
  }
}
