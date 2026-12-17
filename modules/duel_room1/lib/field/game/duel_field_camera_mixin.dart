import 'dart:math' as math;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../util/camera_viewport_layout.dart';

/// 沉浸式相机：自适应 fit、双指缩放/平移、滚轮缩放与坐标换算。
mixin DuelFieldCameraMixin on FlameGame
    implements ScaleDetector, ScrollDetector {
  /// 视口四周需为 HUD 预留的空间。
  EdgeInsets get viewPadding;

  // ── 布局常量 ──

  double get boardContentWidth;
  double get boardContentHeight;
  double get horizontalReserved;

  /// 用户缩放倍率（叠在自适应 fit zoom 之上）。
  double _userZoom = 1.0;

  /// 相对适配位的屏幕平移量（px）。
  final Vector2 _panScreen = Vector2.zero();

  /// 最近一次自适应计算的 fit zoom 与棋盘中心。
  double _fitZoom = 1.0;
  final Vector2 _fitCenter = Vector2.zero();

  double? _lastPinchScale;

  static const double _minZoom = 0.1;
  static const double _maxZoom = 2.6;

  // ── 事件震屏（交换 / Match Kill 等）──
  double _shakeIntensity = 0;
  double _shakeElapsed = 0;
  double _shakeDuration = 0;
  int _shakeSerial = 0;

  /// 触发一次短促震屏；intensity 为世界坐标下的最大偏移。
  void shakeCamera({double intensity = 10, double duration = 0.25}) {
    if (intensity <= 0 || duration <= 0) return;
    _shakeIntensity = intensity;
    _shakeDuration = duration;
    _shakeElapsed = 0;
    _shakeSerial++;
  }

  /// 每帧推进震屏；由宿主 [DuelFieldGame.update] 调用。
  void tickCameraShake(double dt) {
    if (_shakeDuration <= 0) return;
    _shakeElapsed += dt;
    if (_shakeElapsed >= _shakeDuration) {
      _shakeDuration = 0;
      _shakeElapsed = 0;
      _shakeIntensity = 0;
    }
    applyUserTransform();
  }

  /// 锚点重算回调（相机变化后由宿主刷新）。
  void emitAnchors();

  /// 手牌栏重排（布局参数变化时）。
  void relayoutHandBars();

  static const double _topReserved = 96.0;
  static const double _bottomReserved = 96.0;

  EdgeInsets cameraHudInsetsFor({required bool hudVisible}) {
    if (!hudVisible) return EdgeInsets.zero;
    return EdgeInsets.only(top: _topReserved, bottom: _bottomReserved);
  }

  void applyImmersiveCamera() {
    final insets = cameraHudInsetsFor(hudVisible: true);
    final vw = size.x;
    final vh = size.y;
    if (vw <= 0 || vh <= 0) return;
    final layout = CameraViewportLayout.resolve(
      Size(vw, vh),
      safePadding: viewPadding,
      hudInsets: EdgeInsets.fromLTRB(
        horizontalReserved,
        insets.top,
        horizontalReserved,
        insets.bottom,
      ),
    );
    final fit = CameraViewportFit.resolve(
      layout: layout,
      contentSize: Size(boardContentWidth, boardContentHeight),
      minZoom: _minZoom,
      maxZoom: _maxZoom,
    );
    _fitZoom = fit.zoom;
    _fitCenter.setValues(fit.worldCenter.dx, fit.worldCenter.dy);
    applyUserTransform();
  }

  void applyUserTransform() {
    final zoom = clampCameraZoom(
      _fitZoom,
      _userZoom,
      minZoom: _minZoom,
      maxZoom: _maxZoom,
    );
    camera.viewfinder.zoom = zoom;
    final position = _fitCenter - _panScreen / zoom;
    if (_shakeDuration > 0) {
      final remaining = (1 - _shakeElapsed / _shakeDuration).clamp(0.0, 1.0);
      final amp = _shakeIntensity * remaining;
      final phase = _shakeElapsed * 68 + _shakeSerial * 1.7;
      position.x += math.sin(phase * 1.7) * amp;
      position.y += math.cos(phase * 2.3) * amp;
    }
    camera.viewfinder.position = position;
  }

  @override
  void onScaleStart(ScaleStartInfo info) {
    _lastPinchScale = null;
  }

  @override
  void onScaleUpdate(ScaleUpdateInfo info) {
    if (info.pointerCount < 2) {
      _lastPinchScale = null;
      return;
    }
    final scaleNow = info.scale.global.x;
    final last = _lastPinchScale;
    _lastPinchScale = scaleNow;
    final factor = last == null || last <= 0 ? 1.0 : scaleNow / last;
    zoomAround(
      focal: info.eventPosition.widget,
      factor: factor,
      panDelta: info.delta.global,
    );
  }

  @override
  void onScaleEnd(ScaleEndInfo info) {
    _lastPinchScale = null;
    if (_userZoom < 1.08) resetCameraTransform();
  }

  @override
  void onScroll(PointerScrollInfo info) {
    final dy = info.scrollDelta.global.y;
    if (dy == 0) return;
    zoomAround(
      focal: info.eventPosition.widget,
      factor: math.pow(0.998, dy).toDouble(),
    );
  }

  void zoomAround({
    required Vector2 focal,
    required double factor,
    Vector2? panDelta,
  }) {
    final vf = camera.viewfinder;
    final oldZoom = vf.zoom;
    if (oldZoom <= 0) return;
    final desiredZoom = clampCameraZoom(
      _fitZoom,
      _userZoom * factor,
      minZoom: _minZoom,
      maxZoom: _maxZoom,
    );
    _userZoom = (desiredZoom / _fitZoom).clamp(1.0, double.infinity);
    final newZoom = clampCameraZoom(
      _fitZoom,
      _userZoom,
      minZoom: _minZoom,
      maxZoom: _maxZoom,
    );
    final center = size / 2;
    final worldAtFocal = vf.position + (focal - center) / oldZoom;
    vf.zoom = newZoom;
    vf.position = worldAtFocal - (focal - center) / newZoom;
    if (panDelta != null) {
      vf.position -= panDelta / newZoom;
    }
    _panScreen.setFrom((_fitCenter - vf.position) * newZoom);
    clampPan();
    vf.position = _fitCenter - _panScreen / newZoom;
    emitAnchors();
  }

  void clampPan() {
    _panScreen.x = _panScreen.x.clamp(-size.x * 0.45, size.x * 0.45);
    _panScreen.y = _panScreen.y.clamp(-size.y * 0.45, size.y * 0.45);
  }

  void resetCameraTransform() {
    if (_userZoom == 1.0 && _panScreen.x == 0 && _panScreen.y == 0) return;
    _userZoom = 1.0;
    _panScreen.setZero();
    applyUserTransform();
    emitAnchors();
  }

  Offset worldToWidget(Vector2 point) {
    final viewfinder = camera.viewfinder;
    return Offset(
      (point.x - viewfinder.position.x) * viewfinder.zoom + size.x / 2,
      (point.y - viewfinder.position.y) * viewfinder.zoom + size.y / 2,
    );
  }
}
