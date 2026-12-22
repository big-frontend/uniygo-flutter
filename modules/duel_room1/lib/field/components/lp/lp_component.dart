import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import 'lp_toast_effect.dart';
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
      // 手牌扇形（含上浮/放大）在 viewport 里先挂载；用更高 priority 保证
      // LP toast 永远盖在手牌之上，不再被抬起的手牌遮住。
      super(
        anchor: Anchor.center,
        priority: 200,
        size: Vector2(toastWidth, toastHeight),
      ) {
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

  final LpToastEffect _toastEffect = LpToastEffect();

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
    _toastEffect.paint(
      canvas,
      entry: entry,
      elapsedMs: _feed.elapsed.inMicroseconds / 1000.0,
      size: size,
      zoom: zoom,
    );
  }
}
