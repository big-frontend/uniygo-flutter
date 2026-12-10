import 'dart:async';

import 'package:flutter/material.dart';

import '../duel/states/select_state.dart';

/// 抛硬币 / 掷骰子的结果揭示层。
///
/// 数据来自 [SelectState.tossEvent] + [SelectState.tossTick]：每次结果到达
/// tick 自增，本层据此播放一次性揭示动画（放大回弹 + 停留 + 淡出），
/// 不拦截点击（IgnorePointer）。
///
/// 纯展示组件：event / tick / isSelf 全部由调用方（三个房间的场地页与
/// debug 预览页）从 provider 取好后注入；tick 变化经 [didUpdateWidget]
/// 比较触发动画（替代原来的 ref.listen 订阅）。
class TossResultOverlay extends StatefulWidget {
  const TossResultOverlay({
    super.key,
    required this.event,
    required this.tick,
    required this.isSelf,
  });

  /// 最近一次抛硬币/掷骰子的结果（selectProvider.tossEvent）。
  final TossEvent? event;

  /// 结果序号（selectProvider.tossTick）：每来一次新结果自增。
  final int tick;

  /// 该结果是否由我方发起（event.player == board.myController）。
  final bool isSelf;

  @override
  State<TossResultOverlay> createState() => _TossResultOverlayState();
}

class _TossResultOverlayState extends State<TossResultOverlay>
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

  /// 已播放过的序号，避免同一结果重复播放。
  int _playedTick = 0;
  TossEvent? _event;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // 挂载时把当前序号记为已播放：只对「新到达」的结果播动画。
    _playedTick = widget.tick;
  }

  @override
  void didUpdateWidget(covariant TossResultOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 原实现用 ref.listen(selectProvider.select((s) => s.tossTick)) 播动画；
    // 纯组件改为比较 tick 是否前进，语义一致（同一 tick 不重播）。
    if (widget.tick == _playedTick) return;
    _playedTick = widget.tick;
    final event = widget.event;
    if (event != null) _play(event);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _play(TossEvent event) {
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
        child: ScaleTransition(
          scale: _scale,
          child: _TossPanel(event: event, isSelf: widget.isSelf),
        ),
      ),
    );
  }
}

/// 结果面板：标题 + 每个结果一枚硬币/骰子图标。
class _TossPanel extends StatelessWidget {
  const _TossPanel({required this.event, required this.isSelf});

  final TossEvent event;
  final bool isSelf;
  @override
  Widget build(BuildContext context) {
    final isCoin = event.kind == TossKind.coin;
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
            (isCoin ? '抛硬币' : '掷骰子') + (isSelf ? '（我方）' : '（对方）'),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < event.results.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                isCoin
                    ? _CoinFace(head: event.results[i] == 1)
                    : _DiceFace(value: event.results[i]),
              ],
            ],
          ),
        ],
      ),
    );
  }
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
