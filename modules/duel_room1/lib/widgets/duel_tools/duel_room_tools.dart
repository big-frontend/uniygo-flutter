import 'package:biz/widgets/duel_session.dart';
import '../../lobby/widgets/invite_dialog.dart';
import 'dart:math' as math;
import 'duel_chat_overlay.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../duel_room_layout.dart';
import 'tools_theme.dart';
import 'duel_log_drawer.dart';
import 'duel_tool_group.dart';
import 'duel_voice_dialog.dart';

enum _Panel { log, chat }

extension on ChainResponseMode {
  String get title => switch (this) {
    ChainResponseMode.always => '每次询问',
    ChainResponseMode.smart => '智能响应',
    ChainResponseMode.off => '不响应',
  };
  String get description => switch (this) {
    ChainResponseMode.always => '每次有可选连锁时都询问',
    ChainResponseMode.smart => '跳过接在自己效果后的普通可选连锁',
    ChainResponseMode.off => '自动放弃所有可选连锁',
  };
}

/// 决斗常驻工具，按能力分为三组并各自独立定位（设计坐标 = 视口逻辑像素）：
/// - 系统（设置）：屏幕右上角，当前仅一个按钮，后续在此组追加；
/// - 沟通（弹幕 / 决斗日志 / 聊天）：回合轨道右侧竖排；
/// - 连锁/托管（托管 / 连锁响应）：紧靠决斗场地（棋盘）右缘、垂直排列。
///
/// 未传 [railRect] 的旧调用（无场地锚点）退化为原右下角单条工具栏。
class DuelRoomTools extends ConsumerStatefulWidget {
  const DuelRoomTools({
    super.key,
    required this.playing,
    required this.replay,
    required this.duelist,
    required this.onSettings,
    this.top,
    this.scale = 1.0,
    this.railRect,
    this.boardRight,
    this.chainAnchor,
  });
  final VoidCallback onSettings;
  final double? top;

  /// 整体等比缩放（桌面基准 1080 屏高 → scale；1.0 为桌面原尺寸）。
  final double scale;

  /// 回合轨道（含底板）矩形，来自场地锚点或相机推算；为空时退化为右下角工具栏。
  final Rect? railRect;

  /// 棋盘右缘（世界 → 屏幕）；为空时连锁/托管组贴轨道，但仍与其合并避免重叠。
  final double? boardRight;

  /// 连锁组右下角的屏幕锚点。
  final Offset? chainAnchor;

  final bool playing, replay, duelist;

  /// 屏幕右缘内缩：避开安全区与系统手势区。
  static double _screenRight(MediaQueryData media) =>
      math.max(media.viewPadding.right, media.systemGestureInsets.right) + 12;
  static double _screenTop(MediaQueryData media) =>
      math.max(media.viewPadding.top, media.systemGestureInsets.top) + 8;
  static double _screenBottom(MediaQueryData media) =>
      math.max(media.padding.bottom, media.systemGestureInsets.bottom);

  @override
  ConsumerState<DuelRoomTools> createState() => _DuelRoomToolsState();
}

class _DuelRoomToolsState extends ConsumerState<DuelRoomTools> {
  _Panel? panel;
  final draft = TextEditingController();

  bool expanded = false;
  bool danmakuEnabled = false;
  bool get quickChat => panel == _Panel.chat;
  bool get drawerVisible => panel != null && !quickChat;
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  void open(_Panel? next) {
    setState(() {
      expanded = false;
      panel = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canPlay = widget.playing && widget.duelist && !widget.replay;
    final mode = canPlay
        ? ref.watch(selectProvider.select((s) => s.chainResponseMode))
        : null;
    final chainMultiSelect = ref.watch(
      ygoSettingsProvider.select((s) => s.chainMultiSelect),
    );

    final media = MediaQuery.of(context);
    final phone = media.size.height < 540 || media.size.width < 960;
    final baseScale = widget.scale.isFinite && widget.scale > 0
        ? widget.scale
        : 1.0;
    final s = drawerVisible && phone
        ? math.min(
            baseScale,
            (.78 * math.min(media.size.width / 844, media.size.height / 390))
                .clamp(.75, 1.0),
          )
        : baseScale;
    // 以下坐标均按「工具自身设计坐标」计算，最后由外层按 s 缩放。
    final padRight = DuelRoomTools._screenRight(media) / s;
    final padBottom = (DuelRoomTools._screenBottom(media) + 10) / s;
    final padTop = DuelRoomTools._screenTop(media) / s;
    final availableWidth = math.max(
      0.0,
      media.size.width - media.padding.left - padRight * s - 8,
    );

    final rail = widget.railRect;
    final hasRail =
        rail != null &&
        rail.width > 0 &&
        rail.height > 0 &&
        media.size.width > media.size.height;
    final compact =
        widget.top == null &&
        media.size.width - media.padding.horizontal < 780 * s;
    final vertical =
        widget.top == null &&
        widget.playing &&
        s < 1 &&
        media.size.width > media.size.height &&
        media.size.height < 600 &&
        media.size.height / s - padTop - padBottom >= 96 * s;

    // 贴轨道 / 贴场地时的布局缝隙（设计坐标）。
    final railGap = 6.0 * s;
    final fieldGap = 8.0 * s;

    final content = _overlay(
      context: context,
      media: media,
      s: s,
      padRight: padRight,
      padTop: padTop,
      padBottom: padBottom,
      availableWidth: availableWidth,
      hasRail: hasRail,
      rail: rail,
      compact: compact,
      vertical: vertical,
      canPlay: canPlay,
      mode: mode,
      chainMultiSelect: chainMultiSelect,

      railGap: railGap,
      fieldGap: fieldGap,
    );
    final themed = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: Size.square(
            !drawerVisible ? 48 : math.max(48.0, 44.1 / s),
          ),
          visualDensity: VisualDensity.standard,
        ),
      ),
      child: content,
    );
    final tools = (s - 1).abs() < 1e-4
        ? themed
        : LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth / s;
              final height = constraints.maxHeight / s;
              return ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: width,
                  maxWidth: width,
                  minHeight: height,
                  maxHeight: height,
                  child: Transform.scale(
                    scale: s,
                    alignment: Alignment.topLeft,
                    child: MediaQuery(
                      data: media.copyWith(
                        size: Size(width, height),
                        padding: EdgeInsets.fromLTRB(
                          media.padding.left / s,
                          media.padding.top / s,
                          media.padding.right / s,
                          media.padding.bottom / s,
                        ),
                        viewPadding: EdgeInsets.fromLTRB(
                          media.viewPadding.left / s,
                          media.viewPadding.top / s,
                          media.viewPadding.right / s,
                          media.viewPadding.bottom / s,
                        ),
                        systemGestureInsets: EdgeInsets.fromLTRB(
                          media.systemGestureInsets.left / s,
                          media.systemGestureInsets.top / s,
                          media.systemGestureInsets.right / s,
                          media.systemGestureInsets.bottom / s,
                        ),
                        viewInsets: EdgeInsets.fromLTRB(
                          media.viewInsets.left / s,
                          media.viewInsets.top / s,
                          media.viewInsets.right / s,
                          media.viewInsets.bottom / s,
                        ),
                      ),
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: themed,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!widget.replay)
          DuelChatOverlay(
            danmaku: danmakuEnabled,
            boardLeft: widget.chainAnchor?.dx,
            bottomLimit: widget.chainAnchor == null
                ? null
                : widget.chainAnchor!.dy - 144 * s,
          ),
        tools,
        if (quickChat)
          DuelChatInput(
            clearance: !hasRail && widget.top == null ? 56 * s + 8 : 0,
            draft: draft,
            close: () => open(null),
          ),
      ],
    );
  }

  /// 构建当前可用的三个工具组（不依赖定位）。
  List<DuelToolGroup> _buildGroups({
    required bool canPlay,
    required ChainResponseMode? mode,
    required bool chainMultiSelect,
  }  ) {
    final session = DuelSession.of(context);
    final system = DuelToolGroup(
      id: 'system',
      layout: DuelToolGroupLayout.horizontal,
      tools: [
        if (widget.playing && !widget.replay) ...[
          DuelTool(
            id: 'observers',
            icon: Icons.visibility_outlined,
            color: ToolsTheme.gold,
            builder: (_) => const ObserverButton(),
          ),
          DuelTool(
            id: 'share',
            icon: Icons.share_outlined,
            color: ToolsTheme.gold,
            builder: (_) => const FieldShareButton(
              color: ToolsTheme.gold,
              open: showInviteFriendDialog,
            ),
          ),
        ],
        if (widget.playing)
          DuelTool(
            id: 'settings',
            icon: Icons.settings_outlined,
            color: ToolsTheme.gold,
            tooltip: '设置',
            onTap: widget.onSettings,
          ),
      ],
    );
    final communication = DuelToolGroup(
      id: 'communication',
      layout: DuelToolGroupLayout.vertical,
      tools: [
        if (!widget.replay)
          DuelTool(
            id: 'danmaku',
            icon: danmakuEnabled
                ? Icons.subtitles
                : Icons.subtitles_off_outlined,
            color: danmakuEnabled ? ToolsTheme.aqua : ToolsTheme.gold,
            tooltip: danmakuEnabled ? '关闭弹幕' : '开启弹幕',
            onTap: () => setState(() {
              danmakuEnabled = !danmakuEnabled;
              if (panel == _Panel.chat) panel = null;
            }),
          ),
        DuelTool(
          id: 'log',
          icon: Icons.history_edu,
          color: ToolsTheme.gold,
          tooltip: '决斗日志',
          onTap: () => open(_Panel.log),
        ),
        if (!widget.replay)
          DuelTool(
            id: 'chat',
            icon: Icons.forum_outlined,
            color: ToolsTheme.gold,
            tooltip: '聊天',
            onTap: () => open(panel == _Panel.chat ? null : _Panel.chat),
          ),
        if (!widget.replay &&
            session != null &&
            session.roomId?.trim().isNotEmpty == true)
          DuelTool(
            id: 'voice',
            icon: Icons.mic_none,
            color: ToolsTheme.gold,
            tooltip: '决斗语音',
            onTap: () => showDuelVoiceDialog(
              context,
              roomId: session.roomId!.trim(),
            ),
          ),
      ],
    );
    final chainTools = <DuelTool>[];
    if (canPlay && mode != null) {
      chainTools.add(
        DuelTool(
          id: 'chain-response',
          icon: Icons.link,
          color: ToolsTheme.aqua,
          builder: (_) => _chainResponseButton(mode, vertical: true),
        ),
      );
      chainTools.add(
        DuelTool(
          id: 'chain-multi',
          icon: chainMultiSelect
              ? Icons.playlist_add_check
              : Icons.playlist_add,
          color: chainMultiSelect ? ToolsTheme.aqua : ToolsTheme.textSecondary,
          tooltip: chainMultiSelect ? '连锁多选：已开启' : '连锁多选：已关闭',
          onTap: () => ref
              .read(ygoSettingsProvider.notifier)
              .setChainMultiSelect(!chainMultiSelect),
        ),
      );
      chainTools.add(
        const DuelTool(
          id: 'auto-play',
          icon: Icons.smart_toy_outlined,
          color: ToolsTheme.textMuted,
          disabledColor: ToolsTheme.textMuted,
          tooltip: '自动托管 · 暂未开放',
          enabled: false,
        ),
      );
    }
    final chain = DuelToolGroup(
      id: 'chain',
      layout: DuelToolGroupLayout.vertical,
      tools: chainTools,
    );
    return [system, communication, chain];
  }

  Widget _overlay({
    required BuildContext context,
    required MediaQueryData media,
    required double s,
    required double padRight,
    required double padTop,
    required double padBottom,
    required double availableWidth,
    required bool hasRail,
    required Rect? rail,
    required bool compact,
    required bool vertical,
    required bool canPlay,
    required ChainResponseMode? mode,
    required bool chainMultiSelect,

    required double railGap,
    required double fieldGap,
  }) {
    Widget panelOverlay() => _logDrawer(context, media, s);
    final groups = _buildGroups(
      canPlay: canPlay,
      mode: mode,
      chainMultiSelect: chainMultiSelect,
    );
    final system = groups[0];
    final communication = groups[1];
    final chain = groups[2];

    if (!hasRail) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: padRight + (drawerVisible ? availableWidth + 8 : 0),
            top: widget.top,
            bottom: widget.top == null ? padBottom : null,
            child: SafeArea(
              right: false,
              bottom: false,
              child: _legacyBar(
                compact: compact,
                vertical: vertical,
                system: system,
                communication: communication,
                chain: chain,
                mode: mode,
              ),
            ),
          ),
          if (drawerVisible) panelOverlay(),
        ],
      );
    }

    // 以下坐标均为工具层「设计坐标」：工具层整体由外层按 [s] 等比缩放，
    // 传入的 [DuelRoomTools.railRect] / [DuelRoomTools.boardRight] 是未缩放视口
    // 的逻辑像素，因此统一除以 s 换算；gap 也按设计坐标（6/8）定义。
    final railLeftD = rail!.left / s;
    final railRightD = rail.right / s;

    final railCenterYD = rail.center.dy / s;
    final boardRightD = widget.boardRight == null
        ? null
        : widget.boardRight! / s;
    // _overlay 收到的 media 是外层（未缩放）逻辑尺寸；设计坐标下屏宽 = 屏宽/s，
    // 与 railRect/s、padRight 同属设计坐标。

    // 连锁/托管组：紧靠（棋盘右缘与轨道左缘之间）垂直排列并以轨道中心居中。
    final chainWidth = 48.0; // 垂直排列，组宽为单按钮宽
    final chainHeight = 48.0 * chain.tools.length;
    final gapX = 6.0;
    // 贴靠对象取棋盘右缘与轨道左缘中更靠右者（r1 中轨道通常已越过棋盘右缘，
    // 因此实际贴轨道左缘），再让出 6px 缝隙，确保不与棋盘/轨道重叠。
    final anchorRight = boardRightD == null
        ? railLeftD
        : math.max(boardRightD, railLeftD);
    final double chainToolLeft = widget.chainAnchor != null
        ? widget.chainAnchor!.dx / s - chainWidth
        : anchorRight - gapX - chainWidth;
    final chainToolTop =
        (widget.chainAnchor != null
                ? widget.chainAnchor!.dy / s - chainHeight
                : railCenterYD - chainHeight / 2)
            .clamp(
              padTop,
              math.max(padTop, media.size.height / s - padBottom - chainHeight),
            )
            .toDouble();

    // 沟通组沿轨道右侧竖排，底部与轨道对齐。
    final groupWidth = 48.0;
    final groupHeight = 48.0 * communication.tools.length;
    final railGroupLeft = math.min(
      railRightD + gapX,
      media.size.width / s - padRight - groupWidth,
    );
    final railGroupTop = (rail.bottom / s - groupHeight).clamp(
      padTop,
      math.max(padTop, media.size.height / s - padBottom - groupHeight),
    );
    const railGroupLayout = DuelToolGroupLayout.vertical;

    final settingsGroupTop = padTop;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (chain.tools.isNotEmpty)
          Positioned(
            left: chainToolLeft,
            top: chainToolTop,
            child: duelToolGroup(chain),
          ),
        if (communication.tools.isNotEmpty)
          Positioned(
            left: railGroupLeft,
            top: railGroupTop.toDouble(),
            child: duelToolGroup(
              communication.copyWith(layout: railGroupLayout),
            ),
          ),
        if (system.tools.isNotEmpty)
          Positioned(
            right: padRight,
            top: settingsGroupTop,
            child: duelToolGroup(system),
          ),
        if (drawerVisible) panelOverlay(),
      ],
    );
  }

  Widget _chainResponseButton(
    ChainResponseMode mode, {
    required bool vertical,
  }) {
    return Builder(
      builder: (anchor) => Tooltip(
        message: '连锁响应',
        child: InkWell(
          onTap: () async {
            final box = anchor.findRenderObject() as RenderBox;
            final center = box.localToGlobal(box.size.center(Offset.zero));
            final value = await showDialog<ChainResponseMode>(
              context: anchor,
              useSafeArea: false,
              barrierColor: Colors.transparent,
              builder: (_) => _ChainChoices(mode: mode, anchor: center),
            );
            if (mounted && value != null) {
              ref.read(selectProvider.notifier).setChainResponseMode(value);
            }
          },
          child: SizedBox(
            width: vertical ? 48 : null,
            height: 48,
            child: Center(
              child: vertical
                  ? Tooltip(
                      message: mode.title,
                      child: Icon(
                        mode == ChainResponseMode.off
                            ? Icons.link_off
                            : Icons.link,
                        color: mode == ChainResponseMode.off
                            ? ToolsTheme.rose
                            : ToolsTheme.aqua,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mode == ChainResponseMode.off
                              ? Icons.link_off
                              : Icons.link,
                          color: mode == ChainResponseMode.off
                              ? ToolsTheme.rose
                              : ToolsTheme.aqua,
                          size: 18,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          mode.title,
                          style: const TextStyle(
                            color: ToolsTheme.ivory,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// 无场地锚点时的旧版单条工具栏（右下角 / 窄屏折叠为菜单按钮）。
  Widget _legacyBar({
    required bool compact,
    required bool vertical,
    required DuelToolGroup system,
    required DuelToolGroup communication,
    required DuelToolGroup chain,
    required ChainResponseMode? mode,
  }) {
    final allTools = [...communication.tools, ...chain.tools];
    return Material(
      color: ToolsTheme.panelGlass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: ToolsTheme.panelBorder),
      ),
      child: compact && !expanded
          ? IconButton(
              tooltip: '决斗工具',
              onPressed: () => setState(() => expanded = true),
              icon: const Icon(Icons.menu_rounded, color: ToolsTheme.gold),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flex(
                  direction: vertical ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: vertical
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (compact)
                      IconButton(
                        tooltip: '收起工具',
                        onPressed: () => setState(() => expanded = false),
                        icon: const Icon(Icons.close, color: ToolsTheme.ivory),
                      ),
                    if (system.tools.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: system.tools.map(duelToolButton).toList(),
                      ),
                    for (final tool in allTools)
                      if (tool.id == 'chain-response' && mode != null)
                        _chainResponseButton(mode, vertical: vertical)
                      else
                        duelToolButton(tool),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _logDrawer(BuildContext context, MediaQueryData media, double s) {
    final width = math.min(
      368.0,
      math.min(panelWidthFor(media), media.size.width) / s,
    );
    return Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      width: width,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (_, x, child) =>
            FractionalTranslation(translation: Offset(x, 0), child: child),
        child: Material(
          color: ToolsTheme.panelGlass,
          textStyle: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Colors.white),
          key: const ValueKey('duel-tools-drawer'),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          elevation: 14,
          child: Builder(
            builder: (context) => MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              removeRight: true,
              removeTop: true,
              removeBottom: true,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => open(null),
                          icon: const Icon(
                            Icons.close,
                            color: ToolsTheme.ivory,
                          ),
                        ),
                        Icon(Icons.history_edu, color: ToolsTheme.gold),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '决斗日志',
                            style: ToolsTheme.display.copyWith(fontSize: 17),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: ToolsTheme.brass),
                  Expanded(
                    child: DuelLogDrawer(
                      entries: ref.watch(
                        duelLogProvider.select((s) => s.entries),
                      ),
                      duelist: widget.duelist,
                      myController: ref.watch(
                        duelBoardProvider.select((s) => s.myController),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  double panelWidthFor(MediaQueryData media) =>
      media.orientation == Orientation.landscape
      ? math.max(220.0, media.size.width * .26)
      : media.size.width * .88;
}

/// 弹层脱离工具栏的 Transform，按窗口重新排版，给底部连锁确认栏留位。
class _ChainChoices extends StatelessWidget {
  const _ChainChoices({required this.mode, required this.anchor});
  final ChainResponseMode mode;
  final Offset anchor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final profile = DuelViewport.forSize(size);
      final (width, row, font) = switch (profile) {
        DuelViewport.phone => (224.0, 44.0, 12.0),
        DuelViewport.tablet => (264.0, 54.0, 14.0),
        DuelViewport.desktop => (304.0, 62.0, 16.0),
      };
      final w = math.min(width, math.max(0.0, size.width - 16));
      final maxHeight = size.height * .68;
      final left = (anchor.dx < size.width / 2 ? anchor.dx - w : anchor.dx)
          .clamp(8.0, math.max(8.0, size.width - w - 8));
      final top = (anchor.dy - row * 2).clamp(
        8.0,
        math.max(8.0, size.height * .72 - math.min(maxHeight, row * 4)),
      );
      return Stack(
        children: [
          Positioned(
            left: left.toDouble(),
            top: top.toDouble(),
            width: w,
            child: Material(
              key: const ValueKey('chain-response-menu'),
              color: ToolsTheme.panel,
              elevation: 8,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.min(maxHeight, size.height * .74 - top),
                ),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Text(
                          '下次生效 · 强制连锁始终询问',
                          style: TextStyle(
                            color: ToolsTheme.gold,
                            fontSize: font - 1,
                          ),
                        ),
                      ),
                      for (final option in ChainResponseMode.values)
                        Semantics(
                          selected: option == mode,
                          button: true,
                          child: InkWell(
                            onTap: () => Navigator.pop(context, option),
                            child: Ink(
                              color: option == mode
                                  ? ToolsTheme.aqua.withValues(alpha: .12)
                                  : null,
                              child: Container(
                                constraints: BoxConstraints(minHeight: row),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      option == mode
                                          ? Icons.check_circle
                                          : Icons.circle_outlined,
                                      size: font + 4,
                                      color: option == mode
                                          ? ToolsTheme.aqua
                                          : ToolsTheme.textMuted,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            option.title,
                                            style: TextStyle(
                                              color: ToolsTheme.ivory,
                                              fontWeight: FontWeight.bold,
                                              fontSize: font,
                                            ),
                                          ),
                                          Text(
                                            option.description,
                                            style: TextStyle(
                                              color: ToolsTheme.textSecondary,
                                              fontSize: font - 1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
