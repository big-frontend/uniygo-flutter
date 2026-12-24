import 'dart:async';

import 'package:flutter/material.dart';

import '../duel/states/random_event_state.dart';

/// 随机判定事件的揭示层（抛硬币 / 掷骰子 / 随机选中 / 猜拳结果）。
///
/// 数据来自 [RandomEventState.event] + [RandomEventState.tick]：每次事件到达
/// tick 自增，本层据此播放一次性揭示动画（放大回弹 + 停留 + 淡出），
/// 不拦截点击（IgnorePointer）。
///
/// 为什么四种事件共用一层：它们同属「随机判定」，都是一次性、只展示、
/// 不需要回包；各自一套浮层会让 tick/动画/停留时长各写一遍。分支差异只在
/// 面板内容（硬币点数 / 骰面 / 选中张数 / 双方出拳），由 [_EventPanel] 承担。
///
/// 猜拳**出题**（[RpsChallenge]）不走这里：它由 `DuelRpsDialog` 独占展示，
/// 本层遇到它会直接不渲染，避免同一个题面弹两次。
///
/// 纯展示组件：event / tick / isSelf 全部由调用方（三个房间的场地页与
/// debug 预览页）从 provider 取好后注入；tick 变化经 [didUpdateWidget]
/// 比较触发动画（替代原来的 ref.listen 订阅）。
class RandomEventOverlay extends StatefulWidget {
  const RandomEventOverlay({
    super.key,
    required this.event,
    required this.tick,
    required this.isSelf,
    this.scale = 1.0,
  });

  /// 面板整体局部缩放（宿主按视口注入，默认 1.0）。
  final double scale;

  /// 最近一次随机判定事件（randomEventProvider.event）。
  final RandomEvent? event;

  /// 事件序号（randomEventProvider.tick）：每来一次新事件自增。
  final int tick;

  /// 该事件是否由我方发起（event.player == board.myController）。
  final bool isSelf;

  @override
  State<RandomEventOverlay> createState() => _RandomEventOverlayState();
}

class _RandomEventOverlayState extends State<RandomEventOverlay>
    with SingleTickerProviderStateMixin {
  static const Duration _hold = Duration(milliseconds: 1200);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 0.55, end: 1.08),
      weight: 60,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.08, end: 1.0),
      weight: 40,
    ),
  ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  /// 已播放过的序号，避免同一事件重复播放。
  int _playedTick = 0;
  RandomEvent? _event;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // 挂载时把当前序号记为已播放：只对「新到达」的事件播动画。
    _playedTick = widget.tick;
  }

  @override
  void didUpdateWidget(covariant RandomEventOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tick == _playedTick) return;
    _playedTick = widget.tick;
    final event = widget.event;
    // 猜拳出题由 DuelRpsDialog 展示，这里不重复弹。
    if (event != null && event is! RpsChallenge) _play(event);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _play(RandomEvent event) {
    _hideTimer?.cancel();
    setState(() => _event = event);
    _controller.forward(from: 0);
    _hideTimer = Timer(_hold, () {
      if (!mounted) return;
      setState(() => _event = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    if (event == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Transform.scale(
          scale: widget.scale.isFinite && widget.scale > 0 ? widget.scale : 1.0,
          child: ScaleTransition(
            scale: _scale,
            child: _EventPanel(event: event, isSelf: widget.isSelf),
          ),
        ),
      ),
    );
  }
}

/// 结果面板：标题 + 与事件类型对应的内容（硬币 / 骰面 / 张数 / 出拳）。
class _EventPanel extends StatelessWidget {
  const _EventPanel({required this.event, required this.isSelf});

  final RandomEvent event;
  final bool isSelf;

  /// 面板标题：类型名 + 归属（无发起者的事件不标归属）。
  String get _title {
    final base = switch (event) {
      CoinToss() => '抛硬币',
      DiceRoll() => '掷骰子',
      RandomSelected() => '随机选中',
      RpsReveal() => '猜拳结果',
      RpsChallenge() => '猜拳',
    };
    if (event.player == null) return base;
    return base + (isSelf ? '（我方）' : '（对方）');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xE6111722),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x66FFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _title,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          _buildBody(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (event) {
      case CoinToss(:final results):
        final coin = event as CoinToss;
        return _row([
          for (var i = 0; i < results.length; i++)
            _CoinFace(head: coin.isHeads(i)),
        ]);
      case DiceRoll(:final results):
        return _row([for (final face in results) _DiceFace(value: face)]);
      case RandomSelected(:final count):
        return Text(
          '共 $count 张',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        );
      case RpsReveal(:final mine, :final theirs, :final outcome):
        final label = switch (outcome) {
          RpsOutcome.win => '胜',
          RpsOutcome.lose => '负',
          RpsOutcome.draw => '平',
        };
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${handLabelOf(mine)}  vs  ${handLabelOf(theirs)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      case RpsChallenge():
        return const SizedBox.shrink();
    }
  }

  Widget _row(List<Widget> children) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        children[i],
      ],
    ],
  );
}

/// 硬币：正面（1）金色实心 + 「正」，反面（0）灰底 + 「反」。
class _CoinFace extends StatelessWidget {
  const _CoinFace({required this.head});

  final bool head;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: head ? const Color(0xFFFFC857) : const Color(0xFF4A4F58),
        border: Border.all(
          color: head ? const Color(0xFFFFE9A8) : const Color(0x99FFFFFF),
          width: 2,
        ),
      ),
      child: Text(
        head ? '正' : '反',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w900,
          color: head ? const Color(0xFF3A2A00) : Colors.white,
        ),
      ),
    );
  }
}

/// 骰子：圆角方块 + 点数。
class _DiceFace extends StatelessWidget {
  const _DiceFace({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBDBDBD), width: 2),
      ),
      child: Text(
        '$value',
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w900,
          color: Color(0xFF1B1F26),
        ),
      ),
    );
  }
}
