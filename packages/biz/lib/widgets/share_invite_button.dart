import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// 由宿主注册。仅在用户主动分享或复制时创建短链，扫码仍可离线使用。
class ShareInviteButton extends StatefulWidget {
  const ShareInviteButton({super.key, required this.link});
  final String link;
  static Future<String> Function(String)? publish;
  static Future<bool> Function(String)? wechat;

  static Future<String?> _prepare(BuildContext context, String link) async {
    try {
      return await publish?.call(link) ?? link;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法生成邀请链接，请重试或复制房间号')));
      }
      return null;
    }
  }

  static Future<void> copyLink(BuildContext context, String link) async {
    final url = await _prepare(context, link);
    if (url == null || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('分享链接已复制')));
    }
  }

  @override
  State<ShareInviteButton> createState() => _ShareInviteButtonState();
}

class _ShareInviteButtonState extends State<ShareInviteButton> {
  bool busy = false;

  Future<void> _share() async {
    setState(() => busy = true);
    try {
      final link = await ShareInviteButton._prepare(context, widget.link);
      if (!mounted || link == null) return;
      if (link.startsWith('https://') && !kIsWeb) {
        try {
          if (await ShareInviteButton.wechat?.call(link) == true) return;
        } catch (_) {
          // 微信未安装或未配置时使用系统分享。
        }
      }
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox;
      final result = await SharePlus.instance.share(
        ShareParams(
          text: link,
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (result.status != ShareResultStatus.unavailable) return;
    } catch (_) {
      // 保留复制入口。
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('系统分享不可用，请复制分享链接')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return TextButton.icon(
      icon: const Icon(Icons.share_outlined),
      label: Text(
        busy
            ? '准备中…'
            : mobile
            ? '分享到微信等'
            : '分享',
      ),
      onPressed: busy ? null : _share,
    );
  }
}
