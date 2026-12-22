import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 光束能量着色器 [ui.FragmentProgram] 的加载、缓存与 uniform 更新。
///
/// 设计要点：
/// * 全进程只加载一次，实例由 [instance] 共享；调用方（组件）不负责释放，
///   避免同一份 shader 被多处 dispose 后继续使用。
/// * 加载是异步的，且**永不抛异常**：加载失败（asset 缺失、热重载后失效、
///   flutter test 无 GPU 着色器支持）时 [shader] 保持 null，调用方回退到
///   原来的 LinearGradient 描边实现。
/// * 每帧只更新 uniform（[update]），不重建 FragmentShader / Paint。
class BeamEnergyShader {
  BeamEnergyShader._();

  /// 进程级共享实例。
  static final BeamEnergyShader instance = BeamEnergyShader._();

  /// 候选 asset key：
  /// * 本模块被 App 依赖时（如 apps/debug），shader 会打包在
  ///   `packages/duel_room1/` 前缀下；
  /// * 在 modules/duel_room1 内部跑 flutter test / 独立运行时，
  ///   key 就是包根下的 `shaders/`。
  /// 逐个尝试，避免同一份代码在两种 asset 根下失效。
  static const List<String> _assetKeys = <String>[
    'packages/duel_room1/shaders/beam_energy.frag',
    'shaders/beam_energy.frag',
  ];

  /// 与旧 LinearGradient 一致的配色：黄白（施法者）→ 橙（中段）→ 青（目标）。
  static const ui.Color _colorStart = ui.Color(0xFFFFF6AA);
  static const ui.Color _colorMid = ui.Color(0xFFF67B4B);
  static const ui.Color _colorEnd = DuelTheme.accent;

  ui.FragmentShader? _shader;
  bool _loadStarted = false;
  bool _unavailable = false;

  // uniform 绑定按名字取一次后缓存，热路径只写值。
  ui.UniformVec2Slot? _rectOriginSlot;
  ui.UniformVec2Slot? _sizeSlot;
  ui.UniformVec2Slot? _startSlot;
  ui.UniformVec2Slot? _controlSlot;
  ui.UniformVec2Slot? _endSlot;
  ui.UniformFloatSlot? _timeSlot;
  ui.UniformFloatSlot? _widthSlot;
  ui.UniformFloatSlot? _glowSlot;
  ui.UniformVec3Slot? _colorStartSlot;
  ui.UniformVec3Slot? _colorMidSlot;
  ui.UniformVec3Slot? _colorEndSlot;
  ui.UniformFloatSlot? _intensitySlot;

  /// 就绪的 shader；null 表示调用方应走渐变回退路径。
  ui.FragmentShader? get shader => _shader;

  /// 是否已就绪。
  bool get isReady => _shader != null;

  /// 发起一次异步加载（幂等）。加载失败或环境不支持时静默回退。
  void ensureLoaded() {
    if (_loadStarted || _unavailable) return;
    _loadStarted = true;
    _load();
  }

  Future<void> _load() async {
    for (final String key in _assetKeys) {
      try {
        final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
          key,
        );
        _adopt(program.fragmentShader());
        return;
      } catch (error) {
        // 该 key 不存在 / 当前环境不支持着色器：继续尝试下一个候选。
        if (kDebugMode) {
          debugPrint('BeamEnergyShader: 加载 $key 失败，尝试下一个候选（$error）');
        }
      }
    }
    _unavailable = true;
    if (kDebugMode) {
      debugPrint('BeamEnergyShader: 所有候选 asset 均不可用，光束回退到渐变绘制');
    }
  }

  /// 接管 shader 并缓存 uniform 绑定。
  ///
  /// 这里按名字取 uniform：名字对不上会抛 [ArgumentError]，由 [_load] 的
  /// try/catch 兜住并回退到渐变，不把着色器问题和光束绘制失败耦合起来。
  void _adopt(ui.FragmentShader shader) {
    _shader = shader;
    _rectOriginSlot = shader.getUniformVec2('uRectOrigin');
    _sizeSlot = shader.getUniformVec2('uSize');
    _startSlot = shader.getUniformVec2('uStart');
    _controlSlot = shader.getUniformVec2('uControl');
    _endSlot = shader.getUniformVec2('uEnd');
    _timeSlot = shader.getUniformFloat('uTime');
    _widthSlot = shader.getUniformFloat('uWidth');
    _glowSlot = shader.getUniformFloat('uGlow');
    _colorStartSlot = shader.getUniformVec3('uColorStart');
    _colorMidSlot = shader.getUniformVec3('uColorMid');
    _colorEndSlot = shader.getUniformVec3('uColorEnd');
    _intensitySlot = shader.getUniformFloat('uIntensity');
  }

  /// 热重载 / 重新进对局时丢弃缓存：`FragmentProgram` 可能随热重载失效，
  /// 下一帧 [ensureLoaded] 会按需重新加载（再失败就继续落在渐变回退上）。
  /// 旧 shader 的 native 资源在这里主动释放，释放失败忽略。
  void invalidate() {
    final ui.FragmentShader? old = _shader;
    _shader = null;
    _rectOriginSlot = null;
    _sizeSlot = null;
    _startSlot = null;
    _controlSlot = null;
    _endSlot = null;
    _timeSlot = null;
    _widthSlot = null;
    _glowSlot = null;
    _colorStartSlot = null;
    _colorMidSlot = null;
    _colorEndSlot = null;
    _intensitySlot = null;
    _loadStarted = false;
    _unavailable = false;
    if (old != null) {
      try {
        old.dispose();
      } catch (_) {
        // 热重载后旧 shader 可能已失效，忽略释放异常。
      }
    }
  }

  /// 每帧刷新 uniform。
  ///
  /// [rect] 是覆盖整条光束 + 光晕余量的包围矩形（画布局部坐标），
  /// [start] / [control] / [end] 是光束的二次贝塞尔三点（同一坐标系），
  /// 着色器内部会换算成矩形局部坐标。
  void update({
    required ui.Rect rect,
    required ui.Offset start,
    required ui.Offset control,
    required ui.Offset end,
    required double time,
    required double halfWidth,
    required double glowRadius,
    required double intensity,
  }) {
    if (_shader == null) return;
    final ui.Offset origin = rect.topLeft;
    _rectOriginSlot?.set(origin.dx, origin.dy);
    _sizeSlot?.set(rect.width, rect.height);
    _startSlot?.set(start.dx - origin.dx, start.dy - origin.dy);
    _controlSlot?.set(control.dx - origin.dx, control.dy - origin.dy);
    _endSlot?.set(end.dx - origin.dx, end.dy - origin.dy);
    _timeSlot?.set(time);
    _widthSlot?.set(halfWidth);
    _glowSlot?.set(glowRadius);
    _colorStartSlot?.set(_colorStart.r, _colorStart.g, _colorStart.b);
    _colorMidSlot?.set(_colorMid.r, _colorMid.g, _colorMid.b);
    _colorEndSlot?.set(_colorEnd.r, _colorEnd.g, _colorEnd.b);
    _intensitySlot?.set(intensity);
  }
}
