/// 全局设置弹窗：画面 / 音效 / 对局 / 账号 / AI 设置。
///
/// 设计稿：Ardot 744179416852082 页面「03 主页大厅 · 设置弹窗」+「03g AI」。
/// 所有设置属性都放在 biz 的 ygoSettingsProvider，弹窗只负责展示与修改；
/// 账号页直接读写 account_mycard 的 myCardAccountProvider。
library;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/settings/system_ui.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'theme/duel_controls.dart';
import 'theme/duel_sound.dart';
import 'theme/duel_theme.dart';

/// 设置弹窗附加动作（宿主注入的自定义入口，如「3D 场景预览」）。
class SettingsExtraAction {
  const SettingsExtraAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final void Function(BuildContext context) onTap;
}

class YgoSettingsDialog extends ConsumerStatefulWidget {
  const YgoSettingsDialog({
    super.key,
    this.extraActions = const [],
    this.onClose,
    this.onOpenPreview,
    this.scrim = true,
  });

  /// 附加动作（宿主自定义入口）。
  final List<SettingsExtraAction> extraActions;

  /// 关闭回调；为空时走 Navigator.maybePop。
  final VoidCallback? onClose;

  /// 是否绘制内部遮罩（嵌入舞台时为 true；showDialog 自带 barrier 时为 false）。
  final bool scrim;

  /// 画面页的 2D/3D 场景预览入口。
  final void Function(bool is3d)? onOpenPreview;

  @override
  ConsumerState<YgoSettingsDialog> createState() => _YgoSettingsDialogState();
}

class _YgoSettingsDialogState extends ConsumerState<YgoSettingsDialog> {
  static const _navItems = ['画面', '音效', '对局', '账号', 'AI 设置'];

  int _nav = 0;

  static const _replaySpeeds = [0.5, 1.0, 2.0, 4.0];
  static const _replayLabels = ['0.5x', '1x', '2x', '4x'];

  void _close() {
    final close = widget.onClose;
    if (close != null) {
      close();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  final ScrollController _duelScroll = ScrollController();

  @override
  void dispose() {
    _duelScroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = ref.read(ygoSettingsProvider);
    await applyFullscreenSetting(settings.fullscreen);
    if (!mounted) return;
    _toast('设置已保存');
    _close();
  }

  /// 恢复默认：默认值立即写回偏好，不再依赖随后点「保存」。
  Future<void> _restoreDefaults() async {
    final notifier = ref.read(ygoSettingsProvider.notifier);
    notifier.setShowChain1Animation(false);
    notifier.setAutoMonsterPosition(false);
    notifier.setAutoSpellTrapPosition(false);
    notifier.setSpectateJumpToCurrent(false);
    notifier.setReplaySpeedFactor(1.0);
    notifier.setAutoHand(false);
    notifier.setAutoTurnOrder(false);
    notifier.setFullscreen(true);
    notifier.setSoundEnabled(true);
    notifier.setAiServer233(false);
    notifier.setAiModel(AiModel.onDevice);
    notifier.setDuelRoomRenderer(DuelRoomRenderer.room2d);
    notifier.setDuelServer(YgoSettingsState.defaults.duelServer);
    await applyFullscreenSetting(true);
    if (!mounted) return;
    _toast('已恢复默认设置');
  }

  void _signOut() {
    ref.read(myCardAccountProvider.notifier).signOut();
    _toast('已退出 MyCard 登录，可点击头像重新登录');
    _close();
  }

  void _goLogin() {
    final router = GoRouter.maybeOf(context);
    _close();
    router?.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(myCardAccountProvider);
    final loggedIn = account != null;
    final settings = ref.watch(ygoSettingsProvider);

    return Stack(
      children: [
        if (widget.scrim)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: Container(color: const Color(0xB8000000)),
            ),
          ),
        Positioned(
          left: 102,
          top: 45,
          width: 640,
          height: 300,
          child: Container(
            decoration: BoxDecoration(
              color: DuelColors.panel,
              border: Border.all(color: DuelColors.borderPanel),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  child: Container(height: 2, color: DuelColors.accent),
                ),
                Positioned(
                  left: 20,
                  top: 9,
                  child: Text('设置', style: DuelType.sans(14, height: 1.2)),
                ),
                Positioned(
                  left: 20,
                  top: 30,
                  child: Text(
                    'SETTINGS · 即时生效 · 保存后留存',
                    style: DuelType.latin(7.5, color: DuelColors.textFaint),
                  ),
                ),
                Positioned(
                  right: 16,
                  top: 8,
                  child: DuelHit(
                    onTap: _close,
                    borderRadius: BorderRadius.circular(2),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: DuelColors.textMuted,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  top: 49,
                  right: 22,
                  child: Container(height: 1, color: DuelColors.divider),
                ),
                for (var i = 0; i < _navItems.length; i++) _navItem(i),
                Positioned(
                  left: 142,
                  top: 61,
                  child: Container(
                    width: 1,
                    height: 180,
                    color: DuelColors.divider,
                  ),
                ),
                ..._pane(loggedIn, settings, account),
                _footer(loggedIn),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _navItem(int index) {
    final selected = index == _nav;
    return Positioned(
      left: 16,
      top: 61 + index * 42,
      width: 116,
      height: 36,
      child: DuelHit(
        onTap: () {
          if (selected) return;
          DuelSounds.tabSwitch();
          setState(() => _nav = index);
        },
        child: Stack(
          children: [
            if (selected) ...[
              Positioned.fill(
                child: Container(color: DuelColors.surfaceSelected),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: DuelColors.accent),
              ),
            ],
            Positioned(
              left: 14,
              top: 9,
              child: Text(
                _navItems[index],
                style: DuelType.sans(
                  11,
                  color: selected ? DuelColors.accent : DuelColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _pane(
    bool loggedIn,
    YgoSettingsState settings,
    MyCardAccount? account,
  ) {
    return switch (_nav) {
      0 => _screenPane(settings),
      1 => _soundPane(settings),
      2 => [_duelPane(settings)],
      3 => _accountPane(loggedIn, account),
      _ => _aiPane(settings),
    };
  }

  List<Widget> _screenPane(YgoSettingsState settings) {
    final notifier = ref.read(ygoSettingsProvider.notifier);
    // 分辨率 / 画质 / 帧率没有消费方（渲染层不读这些键），做成可点项会
    // 造成「改完保存了却不生效」。这里只展示自动值，可调的只有全屏。
    return [
      _label('分辨率', 75),
      _staticValue(75, '自动 · 跟随屏幕'),
      _divider(109),
      _label('画质', 127),
      _staticValue(127, '自动 · 跟随设备性能'),
      _divider(161),
      _label('帧率上限', 179),
      _staticValue(179, '自动 · 跟随屏幕刷新率'),
      _divider(213),
      _label('全屏显示', 231),
      Positioned(
        left: 576,
        top: 229,
        child: _DuelSwitch(
          value: settings.fullscreen,
          onChanged: notifier.setFullscreen,
        ),
      ),
    ];
  }

  List<Widget> _soundPane(YgoSettingsState settings) {
    final notifier = ref.read(ygoSettingsProvider.notifier);
    return [
      _label('音效总开关', 75),
      Positioned(
        left: 576,
        top: 73,
        child: _DuelSwitch(
          key: const ValueKey('settings-sound-switch'),
          value: settings.soundEnabled,
          onChanged: notifier.setSoundEnabled,
        ),
      ),
      _divider(109),
      _label('音效资源', 127),
      _staticValue(127, '随包分发（本地 wav）'),
      _divider(151),
      _label('音量控制', 169),
      _staticValue(169, '跟随系统音量'),
      _note(205, '关闭总开关后界面与对局音效全部静音'),
    ];
  }

  Widget _duelPane(YgoSettingsState settings) {
    final notifier = ref.read(ygoSettingsProvider.notifier);
    final speedIndex = _replaySpeeds.indexWhere(
      (s) => (s - settings.replaySpeedFactor).abs() < 0.01,
    );
    final replaySpeedIndex = speedIndex < 0 ? 1 : speedIndex;
    return Positioned(
      left: 160,
      top: 61,
      width: 458,
      height: 184,
      child: Scrollbar(
        controller: _duelScroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _duelScroll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Web 端联机服务器固定为 Koishi，不展示不可选的服务器项。
              if (!kIsWeb) ...[
                _sectionLabel('联机服务器'),
                _chipRow(
                  '对战服务器',
                  const ['Koishi', 'mercury233'],
                  settings.duelServer.index,
                  (index) => notifier.setDuelServer(
                    DuelServerPreference.values[index],
                  ),
                  width: 100,
                ),
                _hDivider(),
              ],
              _sectionLabel('等候厅'),
              _switchRow('自动猜拳', settings.autoHand, notifier.setAutoHand),
              _hDivider(),
              _switchRow(
                '自动选先后手',
                settings.autoTurnOrder,
                notifier.setAutoTurnOrder,
              ),
              _hDivider(),
              _sectionLabel('决斗场地'),
              _switchRow('连锁1 也要显示连锁动画', settings.showChain1Animation, (v) {
                notifier.setShowChain1Animation(v);
              }),
              _hDivider(),
              _switchRow(
                '自动选择怪兽卡片位置',
                settings.autoMonsterPosition,
                notifier.setAutoMonsterPosition,
              ),
              _hDivider(),
              _switchRow(
                '自动选择魔陷卡片位置',
                settings.autoSpellTrapPosition,
                notifier.setAutoSpellTrapPosition,
              ),
              if (!kIsWeb) ...[
                _hDivider(),
                _chipRow(
                  '渲染模式',
                  const ['2D', '3D'],
                  settings.duelRoomRenderer == DuelRoomRenderer.room3d ? 1 : 0,
                  (index) => notifier.setDuelRoomRenderer(
                    index == 0
                        ? DuelRoomRenderer.room2d
                        : DuelRoomRenderer.room3d,
                  ),
                  width: 64,
                ),
              ],
              _hDivider(),
              _chipRow(
                '观战历史',
                const ['带节奏回放', '跳到当前局面'],
                settings.spectateJumpToCurrent ? 1 : 0,
                (index) {
                  notifier.setSpectateJumpToCurrent(index == 1);
                },
                width: 86,
              ),
              _noteLine('中途进入观战时，开局以来的历史消息如何呈现'),
              _hDivider(),
              _chipRow('回放速度', _replayLabels, replaySpeedIndex, (index) {
                notifier.setReplaySpeedFactor(_replaySpeeds[index]);
              }),
              _noteLine('带节奏回放的播放速度；跳到当前局面时无效'),
              for (final action in widget.extraActions) ...[
                _hDivider(),
                _linkRow(action.label, () => action.onTap(context)),
              ],
              if (!kIsWeb) ...[
                _hDivider(),
                _linkRow('2D 场景预览', () {
                  _close();
                  widget.onOpenPreview?.call(false);
                }),
                _linkRow('3D 场景预览', () {
                  _close();
                  widget.onOpenPreview?.call(true);
                }),
              ],
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(text, style: DuelType.sans(9, color: DuelColors.textGhost)),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    // 整行可点（老实现就是整行切换，保持调用方与既有测试的交互习惯）。
    return DuelHit(
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 40,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 12,
              child: Text(
                label,
                style: DuelType.sans(10, color: DuelColors.textBody),
              ),
            ),
            Positioned(
              right: 0,
              top: 9,
              child: _DuelSwitch(value: value, onChanged: onChanged),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipRow(
    String label,
    List<String> options,
    int selected,
    ValueChanged<int> onSelected, {
    double width = 54,
  }) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: DuelType.sans(10, color: DuelColors.textBody),
            ),
          ),
          for (var i = 0; i < options.length; i++)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: DuelHit(
                onTap: () {
                  if (i == selected) return;
                  DuelSounds.tabSwitch();
                  onSelected(i);
                },
                child: Container(
                  width: width,
                  height: 26,
                  decoration: BoxDecoration(
                    color: i == selected
                        ? DuelColors.accent
                        : const Color(0xFF0A121C),
                    border: Border.all(
                      color: i == selected
                          ? DuelColors.accent
                          : DuelColors.border,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    options[i],
                    style: DuelType.sans(
                      9,
                      color: i == selected
                          ? DuelColors.inkOnAccent
                          : DuelColors.textMuted,
                      weight: i == selected ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _noteLine(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Text(text, style: DuelType.sans(8, color: DuelColors.textGhost)),
    );
  }

  Widget _hDivider() => Container(height: 1, color: DuelColors.divider);

  Widget _linkRow(String label, VoidCallback onTap) {
    return SizedBox(
      height: 26,
      child: DuelHit(
        onTap: onTap,
        child: Row(
          children: [
            Text(label, style: DuelType.sans(9, color: DuelColors.textMuted)),
            const Spacer(),
            Text('›', style: DuelType.sans(10, color: DuelColors.accent)),
          ],
        ),
      ),
    );
  }

  List<Widget> _accountPane(bool loggedIn, MyCardAccount? account) {
    return [
      _label('当前账号', 75),
      _staticValue(75, loggedIn ? (account?.displayName ?? '已登录') : '游客'),
      _divider(109),
      _label('用户名', 127),
      _staticValue(127, loggedIn ? '@${account?.username ?? ''}' : '未登录'),
      _divider(161),
      _label('登录方式', 179),
      _staticValue(179, loggedIn ? 'MyCard' : '—'),
      _note(215, loggedIn ? '退出后回到游客态，可重新登录' : '登录后可参与竞技/休闲匹配'),
    ];
  }

  Widget _footer(bool loggedIn) {
    final isAccount = _nav == 3;
    final actionLabel = isAccount ? (loggedIn ? '退出账号' : '前往登录') : '恢复默认';
    return Stack(
      children: [
        Positioned(
          left: 160,
          top: 261,
          width: 92,
          height: 28,
          child: DuelHit(
            key: const ValueKey('settings-secondary'),
            onTap: isAccount
                ? (loggedIn ? _signOut : _goLogin)
                : _restoreDefaults,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: DuelColors.borderPanel),
              ),
              alignment: Alignment.center,
              child: Text(
                actionLabel,
                style: DuelType.sans(9.5, color: DuelColors.textBody),
              ),
            ),
          ),
        ),
        Positioned(
          left: 268,
          top: 269,
          child: Text(
            '设置会保存在本机 · 云同步需登录',
            style: DuelType.sans(8, color: DuelColors.textGhost),
          ),
        ),
        Positioned(
          left: 526,
          top: 261,
          width: 92,
          height: 28,
          child: DuelHit(
            key: const ValueKey('settings-save'),
            onTap: _save,
            child: Container(
              color: DuelColors.accent,
              alignment: Alignment.center,
              child: Text(
                '保存',
                style: DuelType.sans(
                  9.5,
                  color: DuelColors.inkOnAccent,
                  weight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(String text, double top) {
    return Positioned(
      left: 160,
      top: top,
      child: Text(text, style: DuelType.sans(10, color: DuelColors.textBody)),
    );
  }

  Widget _staticValue(double top, String text) {
    return Positioned(
      left: 348,
      top: top,
      width: 270,
      child: Text(text, style: DuelType.sans(9.5, color: DuelColors.textMuted)),
    );
  }

  Widget _note(double top, String text) {
    return Positioned(
      left: 160,
      top: top,
      width: 440,
      child: Text(text, style: DuelType.sans(8, color: DuelColors.textGhost)),
    );
  }

  /// AI 设置页（设计稿 03g）：来源 + 本地推理模型。
  List<Widget> _aiPane(YgoSettingsState settings) {
    final notifier = ref.read(ygoSettingsProvider.notifier);
    final local = !settings.aiServer233;
    return [
      _label('AI 来源', 67),
      _aiOption(160, 83, 172, '本地 AI', local, () {
        notifier.setAiServer233(false);
      }),
      _aiOption(
        340,
        83,
        278,
        '${settings.effectiveDuelServer.label} AI（远端）',
        !local,
        () {
          notifier.setAiServer233(true);
        },
      ),
      _note(121, '本地 AI 离线运行；服务器 AI 需联网，使用所选对战服务器'),
      _divider(145),
      if (local) ...[
        _label('推理模型', 155),
        _aiOption(
          160,
          171,
          146,
          '端侧模型',
          settings.aiModel == AiModel.onDevice,
          () {
            notifier.setAiModel(AiModel.onDevice);
          },
        ),
        _aiOption(314, 171, 146, '规则 AI', settings.aiModel == AiModel.rule, () {
          notifier.setAiModel(AiModel.rule);
        }),
        _aiOption(
          468,
          171,
          146,
          '远端模型',
          settings.aiModel == AiModel.remote,
          () {
            notifier.setAiModel(AiModel.remote);
          },
        ),
        _note(209, '端侧 = 本地 ygo-agent 神经网络（首次加载约 17MB 模型）'),
        _divider(233),
      ] else
        Positioned(
          left: 160,
          top: 243,
          width: 458,
          child: Text(
            '服务器 AI 无需选择推理模型，模型由服务端决定',
            style: DuelType.sans(8.5, color: DuelColors.accent),
          ),
        ),
    ];
  }

  Widget _aiOption(
    double left,
    double top,
    double width,
    String text,
    bool selected,
    VoidCallback onTap,
  ) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: 30,
      child: DuelHit(
        onTap: () {
          if (selected) return;
          DuelSounds.tabSwitch();
          onTap();
        },
        child: Container(
          decoration: BoxDecoration(
            color: selected
                ? DuelColors.surfaceSelected
                : const Color(0xFF0A121C),
            border: Border.all(
              color: selected ? DuelColors.accent : DuelColors.border,
            ),
          ),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            text,
            style: DuelType.sans(
              10,
              color: selected ? DuelColors.accent : DuelColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider(double top) {
    return Positioned(
      left: 160,
      top: top,
      width: 458,
      child: Container(height: 1, color: DuelColors.divider),
    );
  }
}

class _DuelSwitch extends StatelessWidget {
  const _DuelSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return DuelHit(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(11),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 44,
        height: 22,
        decoration: BoxDecoration(
          color: value ? DuelColors.accent : const Color(0xFF1A2C3E),
          borderRadius: BorderRadius.circular(11),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 120),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: value ? DuelColors.inkOnAccent : const Color(0xFF8A93A8),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
