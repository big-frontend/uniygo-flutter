import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'board_effects.dart';

/// 决斗场地装饰组件（纯 2D）：棋盘地毯 + 参考网格线 + 中央辉光光束 + 背景尘埃。
///
/// 3D 投影已彻底移除（duel_room1 不走伪 3D），因此这里直接用世界/像素坐标
/// 绘制，也不再缓存投影结果：
/// 地毯是固定轴对齐矩形，中线端点固定，尘埃是纯 2D 漂移。
///
/// 仅在世界坐标系内做自定义绘制，不涉及 size/anchor/命中测试，因此直接挂在
/// World 下的轻量 Component 即可（camera 负责世界变换）。
class BoardComponent extends Component with HasGameReference<DuelFieldGame> {
  // 棋盘地毯尺寸（根据图示比例：宽且扁平）
  static const double _matW = 580;
  // ST 行顶部 = stY + slotHeight/2 = 200+48 = 248；matH=260 留 12px 边距。
  static const double _matH = 260;

  /// 地毯矩形：中心为原点。
  static final Rect _matRect = Rect.fromCenter(
    center: Offset.zero,
    width: _matW * 2,
    height: _matH * 2,
  );

  /// 中央高亮线端点（0.9 宽度，水平）。
  static final Offset _dividerStart = Offset(-_matW * 0.9, 0);
  static final Offset _dividerEnd = Offset(_matW * 0.9, 0);

  // ── 渲染缓存（颜色/几何固定的 Paint 与渐变 shader 一次性构建）──

  static final _bgPaint = Paint()..color = const Color(0xFF050B1F);

  /// 棋盘内底色：中心微弱青色径向光 (100% 匹配 HTML radial-gradient 氛围)
  static final _matFillPaint = Paint()
    ..shader =
        RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [
            const Color(0xFF00F0FF).withValues(alpha: 0.06),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCenter(center: Offset.zero, width: 1200, height: 600),
        );

  /// 精细外边框：1.2px 的青色细线 (Matches thin border in image)
  static final _matBorderPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.35)
    ..strokeWidth = 1.2
    ..style = PaintingStyle.stroke;

  /// 边框微弱外发光
  static final _matGlowPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.1)
    ..strokeWidth = 3.0
    ..style = PaintingStyle.stroke
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  /// 极其微弱的参考网格线
  static final _gridPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.03)
    ..strokeWidth = 0.8;

  /// 背景环境尘埃
  static final _dustPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.12);

  // 辉光光束：透明度随 pulse 呼吸，Paint 复用仅改 color。
  final _wideBloomPaint = Paint()
    ..strokeWidth = 35.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
  final _secondaryBloomPaint = Paint()
    ..strokeWidth = 8.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

  /// 核心极细高亮线：端点固定，渐变 shader 一次构建。
  final _dividerPaint = Paint()
    ..strokeWidth = 2.0
    ..shader = LinearGradient(
      colors: [
        Colors.transparent,
        const Color(0xFF00F0FF),
        const Color(0xFFB026FF).withValues(alpha: 0.8),
        const Color(0xFF00F0FF),
        Colors.transparent,
      ],
      stops: const [0.1, 0.4, 0.5, 0.6, 0.9],
    ).createShader(Rect.fromPoints(_dividerStart, _dividerEnd));

  final BoardEffects _effects = BoardEffects();

  // ───────────────────────── Component 生命周期 ─────────────────────────

  /// 顶层画布尺寸变化时由 Flame 调用（也会在每次 [onMount] 前触发）。
  ///
  /// 本组件不缓存世界/屏幕尺寸：背景矩形使用固定世界坐标，可见区域在
  /// [render] 中从 `game.camera.visibleWorldRect` 实时读取，因此这里只需
  /// 调用 `super` 让 Flame 继续向子节点传播尺寸变更。
  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
  }

  /// 组件一次性加载完成时调用（异步资源初始化入口）。
  ///
  /// 本组件完全由 Canvas 即时绘制，不加载图片/音频等异步资源，也没有
  /// 需要预处理的数据，因此只保留生命周期标记并调用 `super`。
  @override
  Future<void> onLoad() async {
    await super.onLoad();
  }

  /// 每次挂到父组件（World）上时、真正加入 children 前调用。
  ///
  /// 本组件不注册事件监听、不启动 Timer，也没有挂载期状态需要重置；
  /// 背景呼吸与尘埃时间由 [BoardEffects] 自己持有。仅调用 `super`。
  @override
  void onMount() {
    super.onMount();
  }

  /// 每次从父组件移除前调用（组件销毁/热重载/切换场景）。
  ///
  /// 本组件没有子组件、订阅、定时器或临时图像需要释放；静态 `Paint`
  /// 与实例绘制缓存随组件实例保留，不在这里手动 dispose。
  @override
  void onRemove() {
    super.onRemove();
  }

  /// 父组件尺寸变化时调用（以及首次 onMount 前）。
  ///
  /// 本组件直接挂在 World 下、以固定世界坐标绘制，不依赖父组件尺寸，
  /// 因此无需根据 [maxSize] 重算布局；调用 `super` 保持生命周期完整。
  @override
  void onParentResize(Vector2 maxSize) {
    super.onParentResize(maxSize);
  }

  /// 子组件增删时由 Flame 调用。
  ///
  /// 本组件是无子节点的纯装饰组件，不依赖 children 变更；调用 `super`
  /// 维持标准生命周期链。
  @override
  void onChildrenChanged(Component child, ChildrenChangeType type) {
    super.onChildrenChanged(child, type);
  }

  /// 调试模式热重载时调用。
  ///
  /// 背景绘制只依赖静态几何常量、`Paint` 实例和 [BoardEffects] 的动画
  /// 时间，没有需要随热重载重建的缓存；调用 `super` 继续广播给子节点。
  @override
  void onHotReload() {
    super.onHotReload();
  }

  /// 每帧由 Flame 游戏循环调用（[dt] 单位：秒）。
  ///
  /// 仅推进背景自身动效（呼吸脉冲与漂浮尘埃）；本组件不读取 Provider，
  /// 不参与对局状态同步，因此不存在状态变化触发的全量刷新问题。
  @override
  void update(double dt) {
    super.update(dt);
    _effects.update(dt);
  }

  /// 每帧即时绘制回调：棋盘地毯、网格线、中央辉光光束与环境尘埃。
  ///
  /// 全部使用世界坐标绘制，由 camera 完成世界→屏幕变换；绘制过程只读
  /// 自身动画状态与相机可见区域，不修改组件/业务状态。
  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!game.hasLayout) return;

    // 世界坐标：原点为棋盘中心；整个可见区域由 camera 决定。
    final viewRect = game.camera.visibleWorldRect;

    // 1. 底部背景：深邃蓝黑（在原 #02050A 基础上提升蓝通道）。
    canvas.drawRect(viewRect, _bgPaint);

    // 2. 棋盘地毯：中心微弱青色径向光 + 1.2px 细边框 + 外发光。
    canvas.drawRect(_matRect, _matFillPaint);
    canvas.drawRect(_matRect, _matBorderPaint);
    canvas.drawRect(_matRect, _matGlowPaint);

    // 3. 极其微弱的参考网格线
    for (double y = -_matH; y <= _matH; y += _matH / 2) {
      canvas.drawLine(Offset(-_matW, y), Offset(_matW, y), _gridPaint);
    }
    for (double x = -_matW; x <= _matW; x += _matW / 3.5) {
      canvas.drawLine(Offset(x, -_matH), Offset(x, _matH), _gridPaint);
    }

    // 4. 核心：强力水平辉光光束 (100% 还原效果图中的 Intense Horizontal Beam)
    final double pulse = _effects.pulse;

    // 4.1 底层广域辉光 (Wide Bloom)
    canvas.drawLine(
      Offset(-_matW * 0.8, 0),
      Offset(_matW * 0.8, 0),
      _wideBloomPaint
        ..color = const Color(0xFF00F0FF).withValues(alpha: 0.15 * pulse),
    );

    // 4.2 中层扩散光 (Secondary Bloom)
    canvas.drawLine(
      Offset(-_matW * 0.9, 0),
      Offset(_matW * 0.9, 0),
      _secondaryBloomPaint
        ..color = const Color(0xFF00F0FF).withValues(alpha: 0.25 * pulse),
    );

    // 4.3 核心极细高亮线（固定渐变 shader）
    canvas.drawLine(_dividerStart, _dividerEnd, _dividerPaint);

    // 5. 背景环境尘埃 (微小、淡雅，增加视觉深度)
    for (var i = 0; i < _effects.dustCount; i++) {
      canvas.drawCircle(_effects.dustPosition(i), 0.8, _dustPaint);
    }
  }
}
