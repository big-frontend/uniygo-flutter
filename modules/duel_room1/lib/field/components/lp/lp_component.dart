import 'dart:math';

import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import 'lp_toast_feed.dart';

/// 单侧 LP 变动锚定 toast（viewport 屏幕空间）。
///
/// 一个实例只负责一块 toast 牌面：外部按事件归属选择 self/opp 实例，
/// 通过 [show] 投递事件（可传 [anchor] 覆盖本次落点）；内部负责同侧同
/// kind 0.8s 合并、150ms 弹入、停留与末 350ms 上飘淡出。
///
/// 不持有 `DuelFieldGame`/`HandFanComponent` 等其他组件，仅使用外部
/// 设置的屏幕坐标锚点与 [zoom] 视觉倍率。
class LpComponent extends PositionComponent {
  LpComponent({required Vector2 anchor})
    : _anchor = anchor.clone(),
      super(anchor: Anchor.center, size: Vector2(toastWidth, toastHeight)) {
    position = _anchor;
  }

  /// toast 牌面尺寸与与手牌栏的间距（屏幕坐标）。
  static const double toastWidth = 116;
  static const double toastHeight = 46;
  static const double gap = 8;

  final LpToastFeed _feed = LpToastFeed();

  Vector2 _anchor;
  Vector2? _overrideAnchor;

  /// 相机 zoom 缓存（由外部按帧/布局变化更新）：渲染时等比放大，
  /// 保持与旧世界层观感一致，但夹紧在可读范围。
  double zoom = 1.0;

  static const _totalMs = 1400.0;
  static const _scaleInMs = 150.0;
  static const _fadeOutMs = 350.0;

  /// 设置本侧默认锚点（toast 中心屏幕坐标）。
  void setAnchor(Vector2 anchor) {
    _anchor = anchor.clone();
    _syncPosition();
  }

  /// 显示一条 LP toast（Android Toast 风格接口）。
  ///
  /// [anchor] 可选：传了就用它定位本次 toast，不传则使用本侧默认锚点。
  void show(LpChangeEvent event, {Vector2? anchor}) {
    _feed.add(event);
    _overrideAnchor = anchor?.clone();
    _syncPosition();
  }

  /// 清空未播完的 toast（新对局 / tick 回退）。
  void reset() {
    _feed.reset();
    _overrideAnchor = null;
    _syncPosition();
  }

  void _syncPosition() {
    position = (_overrideAnchor ?? _anchor).clone();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _feed.tick(Duration(microseconds: (dt * 1000000).round()));
    if (_feed.current == null) _overrideAnchor = null;
    _syncPosition();
  }

  @override
  void render(Canvas canvas) {
    final entry = _feed.current;
    if (entry == null) return;

    final elapsedMs = _feed.elapsed.inMicroseconds / 1000.0;

    // 弹入缩放（easeOutBack）。
    final scaleT = (elapsedMs / _scaleInMs).clamp(0.0, 1.0);
    final scale = _easeOutBack(scaleT);
    // 末段上飘 + 淡出。
    final fadeT = ((elapsedMs - (_totalMs - _fadeOutMs)) / _fadeOutMs).clamp(
      0.0,
      1.0,
    );
    final opacity = 1.0 - fadeT;
    final rise = fadeT * 18;

    final color = switch (entry.kind) {
      LpChangeKind.damage => const Color(0xFFFF5252),
      LpChangeKind.recover => const Color(0xFF69F0AE),
      LpChangeKind.pay => const Color(0xFFFFD740),
      LpChangeKind.set => const Color(0xFF90A4AE),
    };
    final label = switch (entry.kind) {
      LpChangeKind.damage => '伤害',
      LpChangeKind.recover => '回复',
      LpChangeKind.pay => '支付',
      LpChangeKind.set => '变动',
    };
    final deltaText = entry.delta > 0 ? '+${entry.delta}' : '${entry.delta}';

    canvas.save();
    canvas.translate(size.x / 2, size.y / 2 - rise * zoom);
    canvas.scale(scale * zoom);

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: size.x, height: size.y),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      rect,
      Paint()..color = const Color(0xE6080E18).withValues(alpha: 0.9 * opacity),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.7 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    TextPaint(
      style: TextStyle(
        color: color.withValues(alpha: opacity),
        fontSize: 18,
        fontWeight: FontWeight.w900,
        fontFamily: 'Orbitron',
      ),
    ).render(canvas, deltaText, Vector2(0, -7), anchor: Anchor.center);
    TextPaint(
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.85 * opacity),
        fontSize: 9,
        fontWeight: FontWeight.w700,
      ),
    ).render(canvas, label, Vector2(0, 12), anchor: Anchor.center);

    canvas.restore();
  }

  double _easeOutBack(double x) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2);
  }
}
