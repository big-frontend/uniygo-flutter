import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'config/route.dart';
import 'config/servers.dart';
import 'create_room/widgets/join_room_button.dart';
import 'invite_api.dart';
import 'util/snack_bar_util.dart';

/// 微信回调和系统链接可能重复到达。冷启动等开屏完成，热启动保护当前对局。
class InviteEntry {
  InviteEntry(this.api, this.navigation, this.join);
  final InviteApi api;
  final GoRouter navigation;
  final Future<void> Function(BuildContext, String) join;
  static final instance = InviteEntry(
    InviteApi.instance,
    router,
    (context, raw) =>
        joinRoomByInviteText(context, raw, fallback: DuelEnvironment.koishi),
  );
  String? _pending;
  String? _last;
  DateTime? _received;
  bool _busy = false;
  bool get pending => _pending != null;

  void receive(String link) {
    final id = api.idOf(link);
    if (id == null) return;
    final now = DateTime.now();
    if (_last == id &&
        now.difference(_received!) < const Duration(seconds: 3)) {
      return;
    }
    _last = _pending = id;
    _received = now;
    schedule();
  }

  void schedule() {
    if (!pending || _busy) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_process()));
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _process() async {
    final id = _pending;
    if (id == null || _busy) return;
    final delegate = navigation.routerDelegate;
    final context = delegate.navigatorKey.currentState?.overlay?.context;
    if (context == null || delegate.currentConfiguration.isEmpty) return;
    String path() => delegate.currentConfiguration.last.matchedLocation;
    if (path() == Routes.splash) return;
    _pending = null;
    if (path() == Routes.duelRoom ||
        path() == Routes.deckEditor ||
        delegate.currentConfiguration.matches.any(
          (m) => m.matchedLocation == Routes.duelRoom,
        )) {
      showSnackBar(context, '请先退出当前对局或编辑器，再打开邀请');
      return;
    }
    _busy = true;
    final route = delegate.currentConfiguration;
    try {
      final local = await api.resolve(id);
      if (!context.mounted ||
          pending ||
          delegate.currentConfiguration != route) {
        return;
      }
      await join(context, local);
    } on InviteError catch (error) {
      if (context.mounted) showSnackBar(context, error.message);
    } catch (_) {
      if (context.mounted) showSnackBar(context, '加入房间失败，请重新打开邀请');
    } finally {
      _busy = false;
      schedule();
    }
  }
}
