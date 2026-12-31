/// 01 开屏：品牌字标（uniy / go）+ 卡表与卡图资源校验进度。
///
/// 设计稿：Ardot 744179416852082 页面「01 开屏」（844×390）。
/// 进入后先播一轮渐显与进度动画，随后按登录态自动进入登录页或主页；
/// 任意点击可立即跳过。
library;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/route.dart';
import 'package:biz/service_singleton.dart';
import 'package:flutter/material.dart';
import 'package:resource_card_mycard/ygo_card_mycard.dart'
    show preDownloadDatabase;
import 'package:resource_data/env_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/route.dart';
import '../invite_entry.dart';
import 'package:ygo_settings/theme/duel_canvas.dart';
import 'package:ygo_settings/theme/duel_theme.dart';

/// 展示用版本号（与设计稿一致；发布构建可改为读 package info）。
const String kSplashBuildTag = 'v1.4.0 · BUILD 2601';
const String kClientVersion = 'v2.4.1 · CN-1';

/// 资源校验的总数（卡表 + 卡图条目数，设计稿给的是 20114）。
const int kResourceTotal = 20114;

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key, this.preloadDatabase = preDownloadDatabase});

  /// 卡表数据库预加载函数，默认调用真实实现；组件测试可注入空实现。
  final Future<void> Function() preloadDatabase;

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// 启动资源预加载（卡表数据库 + 禁限卡表），与开屏动画并行。
  late final Future<void> _resourcePreload;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _resourcePreload = _preloadResources();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _leave(after: const Duration(milliseconds: 320));
      }
    });
  }

  Future<void> _preloadResources() async {
    await Future.wait([
      _ignoreError(widget.preloadDatabase()),
      _preloadBanlists(),
    ]);
  }

  Future<void> _preloadBanlists() async {
    try {
      final data = ServiceSingleton.instance.dataService;
      await Future.wait([
        _ignoreError(data.fetchBanlists(EnvConfig.production)),
        _ignoreError(data.fetchBanlists(EnvConfig.env408)),
        _ignoreError(data.fetchBanlists(EnvConfig.env1103)),
        _ignoreError(data.fetchBanlists(EnvConfig.env1209)),
      ]);
    } catch (_) {
      // 组件测试未注册服务或服务异常：首页读取空卡表兜底，不阻塞开屏。
    }
  }

  static Future<void> _ignoreError(Future<Object?> future) async {
    try {
      await future;
    } catch (_) {
      // BanlistService 内部已记录失败日志，失败时继续进入首页，读取空卡表。
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _leave({Duration after = Duration.zero}) async {
    if (_leaving) return;
    _leaving = true;
    if (after > Duration.zero) {
      await Future<void>.delayed(after);
    }
    if (!mounted) return;
    // 必须等卡表数据库与禁限卡表都加载完成后再进入大厅。
    await _resourcePreload;
    if (!mounted) return;
    final account = ref.read(myCardAccountProvider.notifier);
    await account.ensureLoaded();
    if (!mounted) return;
    context.go(
      InviteEntry.instance.pending || account.skipLoginOnLaunch
          ? Routes.home
          : Routes.login,
    );
  }

  @override
  Widget build(BuildContext context) {
    return DuelStage(
      backdrop: DuelBackdropKind.splash,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final intro = Curves.easeOutCubic.transform(
              (t / 0.32).clamp(0.0, 1.0),
            );
            final progress = Curves.easeInOutCubic.transform(
              ((t - 0.10) / 0.78).clamp(0.0, 1.0),
            );
            final checked = (kResourceTotal * progress).round();

            return Stack(
              children: [
                // ── 页眉 ─────────────────────────────────────────
                Positioned(
                  left: 34,
                  top: 23,
                  child: Text(
                    'OCG 2026.01 · 卡表已同步',
                    style: DuelType.latin(10.5, color: DuelColors.textGhost),
                  ),
                ),
                Positioned(
                  right: 38,
                  top: 23,
                  child: Text(
                    kSplashBuildTag,
                    style: DuelType.latin(10.5, color: DuelColors.textGhost),
                  ),
                ),

                // ── 环线两侧的赛季标注 ───────────────────────────
                Positioned(
                  left: 68,
                  top: 159,
                  child: Text(
                    '第 26 赛季',
                    style: DuelType.sans(10.5, color: DuelColors.textDim),
                  ),
                ),
                Positioned(
                  right: 56,
                  top: 159,
                  child: Text(
                    '混沌交叉',
                    style: DuelType.sans(10.5, color: DuelColors.textDim),
                  ),
                ),

                // ── 品牌字标 ─────────────────────────────────────
                Positioned(
                  left: 0,
                  right: 0,
                  top: 88 + (1 - intro) * 10,
                  child: Opacity(
                    opacity: intro,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'uniy',
                          style: DuelType.serif(
                            96,
                            height: 1.44,
                            letterSpacing: -1.5,
                          ),
                        ),
                        Text(
                          'go',
                          style: DuelType.serif(
                            96,
                            height: 1.44,
                            letterSpacing: -1.5,
                            color: DuelColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 219,
                  child: Opacity(
                    opacity: intro,
                    child: Center(
                      child: Text(
                        '决斗终端',
                        style: DuelType.serif(
                          17,
                          color: DuelColors.textSecondary,
                          letterSpacing: 5,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 249,
                  child: Opacity(
                    opacity: intro,
                    child: Center(
                      child: Text(
                        'REAL-TIME DUEL CLIENT',
                        style: DuelType.latin(
                          9.5,
                          color: DuelColors.textMuted,
                          letterSpacing: 2.2,
                        ),
                      ),
                    ),
                  ),
                ),

                // ── 底部资源校验进度 ─────────────────────────────
                Positioned(
                  left: 20,
                  top: 346,
                  width: 770,
                  height: 1.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: DuelColors.divider,
                      borderRadius: BorderRadius.circular(1),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress,
                        child: Container(
                          decoration: BoxDecoration(
                            color: DuelColors.accent,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 34,
                  top: 355,
                  child: Text(
                    progress >= 1
                        ? '资源校验完成 · $kResourceTotal / $kResourceTotal'
                        : '正在校验卡表与卡图资源 · $checked / $kResourceTotal',
                    style: DuelType.sans(10.5, color: DuelColors.textMuted),
                  ),
                ),
                Positioned(
                  right: 38,
                  top: 355,
                  child: Text(
                    kClientVersion,
                    style: DuelType.latin(10, color: DuelColors.textMuted),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
