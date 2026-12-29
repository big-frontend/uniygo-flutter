import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../service_providers.dart';
import '../duel/room/duel_room_provider.dart';

/// 重新进房时先卸载旧房间和消息订阅，等待共享连接关闭后再创建新 scope。
class DuelSession extends StatefulWidget {
  const DuelSession({super.key, required this.args, required this.builder});
  final Map<String, Object?> args;
  final Widget Function(void Function(Ref)) builder;
  static DuelSessionState? of(BuildContext context) =>
      context.findAncestorStateOfType<DuelSessionState>();
  @override
  DuelSessionState createState() => DuelSessionState();
}

class DuelSessionState extends State<DuelSession> {
  bool _closing = false;
  Future<void>? _closed;
  Uri? get server => widget.args['uri'] as Uri?;
  String? get roomId => widget.args['roomId'] as String?;
  bool get isAiRoom => widget.args['aiRoom'] == true;
  bool get canShare =>
      roomId?.trim().isNotEmpty == true && widget.args['aiRoom'] != true;

  void _lifetime(Ref ref) {
    final service = ref.read(duelServiceProvider);
    ref.onDispose(() {
      _closed = service.disconnect();
    });
  }

  Future<void> restart() async {
    if (_closing) return;
    setState(() => _closing = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      await _closed;
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text('旧连接关闭异常：$e')));
    }
    if (mounted) setState(() => _closing = false);
  }

  @override
  Widget build(BuildContext context) => _closing
      ? const Center(child: CircularProgressIndicator())
      : widget.builder(_lifetime);
}

/// 场地始终保留分享位置，不能生成有效邀请时说明原因。
class FieldShareButton extends ConsumerWidget {
  const FieldShareButton({super.key, required this.color, required this.open});
  final Color color;
  final void Function(BuildContext, String, {String? host, int? port}) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = DuelSession.of(context);
    final current = ref.watch(duelRoomProvider.select((s) => s.roomId));
    final id = current?.trim().isNotEmpty == true ? current : session?.roomId;
    return IconButton(
      tooltip: '分享房间',
      icon: Icon(Icons.share_outlined, size: 20, color: color),
      onPressed: () {
        final ai = session?.isAiRoom == true;
        if (ai || id == null || id.trim().isEmpty) {
          showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('分享房间'),
              content: Text(ai ? '人机房间不支持邀请好友' : '当前房间暂无可分享的房间号'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('关闭'),
                ),
              ],
            ),
          );
          return;
        }
        open(
          context,
          id,
          host: session?.server?.host,
          port: session?.server?.port,
        );
      },
    );
  }
}

class ObserverButton extends ConsumerWidget {
  const ObserverButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(duelRoomProvider.select((s) => s.observerCount));
    return IconButton(
      tooltip: '观众数',
      icon: Badge.count(
        count: count,
        child: const Icon(Icons.visibility_outlined, size: 20),
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (ctx) => UncontrolledProviderScope(
          container: ProviderScope.containerOf(context, listen: false),
          child: Consumer(
            builder: (_, ref, _) {
              final room = ref.watch(duelRoomProvider);
              return AlertDialog(
                title: const Text('观战信息'),
                content: Text(
                  '当前观众：${room.observerCount} 人${room.selfType.isDuelist ? "" : "\\n你正在观战"}',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('关闭'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
