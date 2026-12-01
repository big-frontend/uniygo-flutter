// 正式对局页（duel_room3 的 `DuelFieldPage3D`）的无服务器预览壳。
//
// 为什么需要它：HUD 帧（F00）、阶段横幅（F03）、先后攻提示（F18）这些浮层
// 只挂在**真对局页**上，而真对局页要连对局服务器、走完猜拳/选先后攻/入场
// 演出才会被 `duel_room_page` 挂出来。调试 Hub 里原有的是「3D 场景预览」，
// 它自己摆 mock 立牌、不经过正式页，所以看不到这些浮层的真实层叠关系。
//
// 这里只做三件事：
// 1. 盖一个干净的 Riverpod 作用域（debug 包的 main 没有全局 `ProviderScope`）；
// 2. 横屏 + 沉浸式全屏，与正式 App（`ygo_settings/system_ui.dart` 默认全屏）
//    一致——否则状态栏会压住 HUD 左上名牌，看起来像 HUD 画错了；
// 3. 塞两个假座位让名牌有名字。
//
// 战场状态保持 `DuelFieldState()` 的默认值（双 8000 LP、空手牌、`idle` 阶段），
// 所以它验的是**版式与层级**，不是数据联动——数据请用真对局验。
import 'package:duel_room3/field/duel_field_page.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DuelFieldPreviewPage extends StatefulWidget {
  const DuelFieldPreviewPage({super.key});

  /// 座位 0 = 我方，座位 1 = 对方（与 `board.myController = 0` 一致）。
  static const _players = [
    PlayerInfo(name: '混沌龙博士', pos: 0),
    PlayerInfo(name: 'NEON_RIVAL', pos: 1),
  ];

  @override
  State<DuelFieldPreviewPage> createState() => _DuelFieldPreviewPageState();
}

class _DuelFieldPreviewPageState extends State<DuelFieldPreviewPage> {
  @override
  void initState() {
    super.initState();
    // 与正式 App 的对局画幅一致：横屏 + 隐藏系统栏。
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: const Scaffold(
          backgroundColor: Color(0xFF0C1220),
          body: DuelFieldPage3D(players: DuelFieldPreviewPage._players),
        ),
      ),
    );
  }
}
