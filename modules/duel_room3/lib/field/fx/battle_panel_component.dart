/// 战斗演出信息牌（攻击 / 被攻击时显示攻守双方名字 + ATK/DEF）。
///
/// 为什么单独成一个组件，而不是继续堆进 `EffectsManager`：
/// - **锚点由调用方给**（卡位中心），组件不查 `ZoneGridComponent`、也不读
///   `DuelFieldState`。数据只有一份 [BattlePresentation] 快照，单测里给两个
///   `Vector3` 就能跑，换房间 / 换入口复用也不用改组件；
/// - 生命周期是「弹入 → 停留 → 淡出」的定长演出（180 / 900 / 300 ms），
///   和光束、闪光那种瞬时特效不是一类东西，自带 [TweenEngine3D] 收尾
///   比借用全局 tweens 更干净（播完自己摘牌，管理器不用记账）。
///
/// 视觉约定（沿用场景里已有的表现语言）：
/// - 牌面 = Canvas 程序化贴图贴在一块 `PlaneMesh` 上。flame_3d 没有文本
///   组件，而名字可能是中文，只能用 [ui.ParagraphBuilder] 让字体引擎排版，
///   **不能**走 `DigitAtlas`（那里只烘了 0-9 / + / - / C / L）；
/// - 朝向 = billboard 永远面向相机（与 `ChainMarkerComponent`、
///   `EffectsManager.playDamageNumber` 同一算法）；
/// - 攻方青 / 守方品红，与场地「我方青 / 对方品红」同一套侧别语义；
/// - 守备表示（[POS_DEFENSE] 位）高亮 DEF，攻击表示高亮 ATK。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/models/battle_presentation.dart';
import 'package:duelink/duelink.dart' show POS_DEFENSE;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart';

import '../../theme/cyber_skin.dart';
import '../util/tween_3d.dart';

// ── 牌面布局（贴图像素坐标系，原点左上）─────────────────────────────
//
// 所有尺寸都从这几个常量推出来：改一处，牌高、文字带、格子宽全部跟着走，
// 不会出现「贴图变高了但文字还按老位置画」的半截错位。
const int _texWidth = 512;

/// 牌的世界宽度（略宽于一张卡 0.66：名字 + 两个数值格要横得下）。
const double _worldW = 1.10;

/// 贴图像素 → 世界单位。世界高度一律由像素高度反算，
/// 这样直接攻击多出来的那条 DIRECT 条带也按同一比例缩放，不会变形。
const double _pxPerUnit = _texWidth / _worldW;

const double _padX = 26;
const double _padTop = 18;
const double _padBottom = 20;

/// 名字带高度（段落实际高度由字体度量决定，这里给的是**带**高）。
const double _nameBandH = 64;
const double _nameSepGap = 10;
const double _sepThickness = 2;
const double _statsGap = 14;
const double _statCellH = 104;
const double _directGap = 14;
const double _directH = 44;

/// 普通战斗牌高（名字 + ATK/DEF）。
const double _normalHeightPx =
    _padTop +
    _nameBandH +
    _nameSepGap +
    _sepThickness +
    _statsGap +
    _statCellH +
    _padBottom;

/// 直接攻击牌高（多一条 DIRECT 徽标带）。
const double _directHeightPx = _normalHeightPx + _directGap + _directH;

/// 弹出起始缩放：0 → 会给 [Quaternion] / 法线算出零长，用极小的正数。
const double _popStart = 0.01;

/// 底板填充：近黑深蓝，与 HUD 面板 / 连锁徽标同一色系。
const ui.Color _plateFill = ui.Color(0xE60A1421);

/// 高亮格里的字色（深色压在亮色底上，透视缩小后仍然读得清）。
const ui.Color _highlightInk = ui.Color(0xFF061018);

/// 信息牌当前所处的时间轴阶段。
///
/// 渲染不依赖它，纯粹给单测 / 调试一个可断言的中间态：
/// 什么时候还在弹入、什么时候进停留、什么时候开始淡出。
enum BattlePanelPhase { idle, popIn, hold, fadeOut }

/// 战斗演出信息牌：攻击（或被攻击）时在攻守双方卡位上方各弹一块 billboard。
///
/// 用法（调用方算锚点，组件不查游戏状态）：
/// ```dart
/// world.add(panel);
/// panel.show(presentation, attackerAnchor: attackerCenter, defenderAnchor: defenderCenter);
/// ```
/// 播完（180 + 900 + 300 ms）自动 `removeFromParent()`，调用方不必回收。
class BattlePanelComponent extends Component3D {
  BattlePanelComponent({required this.camera});

  /// 弹入时长：起手要快，不能让信息和光束抢同一拍。
  static const double popDuration = 0.18;

  /// 停留时长：够读完名字 + 两个数值（约 0.9s），又不会拖住下一次宣言。
  static const double holdDuration = 0.9;

  /// 淡出时长：比弹入慢一档，收得柔和一些。
  static const double fadeDuration = 0.3;

  /// 信息牌离锚点（卡位中心）的高度。
  ///
  /// 卡是平铺在格子上的一张薄卡（卡心离地仅 0.03），0.7 的高度让牌面
  /// 悬在卡上方、既不压住卡图，也不至于飘到对方半场。
  static const double anchorLift = 0.7;

  /// billboard 的 roll 常量（平面默认躺在 XZ 平面，立起来正好 90°）。
  static const double _halfPi = 1.5707963;

  final CameraComponent3D camera;
  final TweenEngine3D _tweens = TweenEngine3D();

  /// 当前挂在身上的牌（最多两块：攻方 + 守方）。
  final List<_PanelNode> _panels = [];

  BattlePanelPhase _phase = BattlePanelPhase.idle;
  bool _showing = false;

  /// 动画令牌：每次 show / 摘牌自增，旧补间与旧烘焙结果立刻失效
  /// （[TweenEngine3D] 只支持整体 clear，没有单条取消）。
  int _animToken = 0;

  Future<void>? _pendingBake;

  /// 是否正在演出（从 show 到淡出结束都算 true）。
  bool get isShowing => _showing;

  /// 当前时间轴阶段。
  BattlePanelPhase get phase => _phase;

  /// 当前画面上的牌数：0 = 还没烘好 / 已收场，1 = 直接攻击，2 = 普通战斗。
  int get panelCount => _panels.length;

  /// 贴图烘焙（[ui.Picture.toImage]）与挂牌的 Future。
  ///
  /// 生产代码不需要等它；单测要断言「牌真的挂上去了」时 `await` 一下，
  /// 免得和离屏渲染的异步时序打架。
  @visibleForTesting
  Future<void>? get pendingBake => _pendingBake;

  /// 弹出一次战斗信息。
  ///
  /// - [attackerAnchor] / [defenderAnchor] 是**卡位中心**的世界坐标，
  ///   抬升量由组件自己加（见 [anchorLift]）；
  /// - 直接攻击（[BattlePresentation.isDirectAttack]）只画攻方一块，
  ///   并在牌上写 DIRECT；此时即使传了 [defenderAnchor] 也不会画第二块；
  /// - 重复调用会先摘掉上一批牌、作废旧烘焙，不会两块叠在一起。
  void show(
    BattlePresentation presentation, {
    required Vector3 attackerAnchor,
    Vector3? defenderAnchor,
  }) {
    final token = ++_animToken;
    _tweens.clear();
    _clearPanels();
    _phase = BattlePanelPhase.popIn;
    _showing = true;

    // 直接攻击没有守方数值可写：以 isDirectAttack 为准，不信锚点。
    final defender = presentation.isDirectAttack ? null : defenderAnchor;
    final bake = _buildPanels(
      presentation,
      attackerAnchor: attackerAnchor,
      defenderAnchor: defender,
      token: token,
    );
    _pendingBake = bake;
    // 烘焙失败（极少数无 GPU / 离屏环境 toImage 会抛）时不留下永久隐形的
    // 组件：复位成 idle，等下一次 show 重来。
    unawaited(
      bake.catchError((Object _) {
        if (token != _animToken) return;
        _phase = BattlePanelPhase.idle;
        _showing = false;
        _clearPanels();
      }),
    );
  }

  /// 烘焙贴图 → 挂牌 → 起播。
  Future<void> _buildPanels(
    BattlePresentation presentation, {
    required Vector3 attackerAnchor,
    required Vector3? defenderAnchor,
    required int token,
  }) async {
    final specs = <_PanelSpec>[
      _PanelSpec(
        name: presentation.attackerName,
        attack: presentation.attackerAttack,
        defense: presentation.attackerDefense,
        defensePosition: _isDefense(presentation.attackerPosition),
        anchor: attackerAnchor + Vector3(0, anchorLift, 0),
        accent: _attackerAccent,
        direct: presentation.isDirectAttack,
      ),
      if (defenderAnchor != null)
        _PanelSpec(
          name: presentation.defenderName ?? '',
          attack: presentation.defenderAttack,
          defense: presentation.defenderDefense,
          defensePosition: _isDefense(presentation.defenderPosition),
          anchor: defenderAnchor + Vector3(0, anchorLift, 0),
          accent: _defenderAccent,
          direct: false,
        ),
    ];

    // 两块牌并行烘焙：toImage 是异步的，串行会让第二块白等一帧。
    final images = await Future.wait([
      for (final spec in specs) _paintPanel(spec),
    ]);
    if (token != _animToken) {
      // 烘焙期间又 show 了一次：这批图作废，别让旧牌盖住新牌。
      // 这里只有「废弃」分支需要主动 dispose——正常路径的图交给
      // ImageTexture 转成字节后由 GC 回收（与 DigitAtlas 的惯例一致）。
      for (final image in images) {
        image.dispose();
      }
      return;
    }

    final textures = await Future.wait([
      for (final image in images) ImageTexture.create(image),
    ]);
    if (token != _animToken) return;

    for (var i = 0; i < specs.length; i++) {
      final spec = specs[i];
      final material = UnlitMaterial(albedoTexture: textures[i]);
      final plate = MeshComponent(
        mesh: PlaneMesh(
          // 高度按贴图像素反算：DIRECT 牌更高，宽高比始终等于贴图比例。
          size: Vector2(_worldW, spec.heightPx / _pxPerUnit),
          material: material,
        ),
      );
      final node = _PanelNode(
        anchor: spec.anchor,
        material: material,
        plate: plate,
      );
      _panels.add(node);
      add(node);
    }

    // 弹入：scale 0.01 → 1，easeOutBack（与连锁徽标 / 伤害数字同一缓动）。
    for (final panel in _panels) {
      _tweens.addScalar(
        ScalarTween(
          from: _popStart,
          to: 1.0,
          duration: popDuration,
          ease: easeOutBack,
          apply: (v) {
            if (token != _animToken) return;
            panel.scale.setFrom(Vector3.all(v));
          },
        ),
      );
    }
    _after(popDuration, () {
      if (token != _animToken) return;
      _phase = BattlePanelPhase.hold;
    });
    _after(popDuration + holdDuration, () {
      if (token != _animToken) return;
      _startFadeOut(token);
    });
  }

  /// 淡出并摘牌。
  void _startFadeOut(int token) {
    _phase = BattlePanelPhase.fadeOut;
    for (final panel in _panels) {
      // 只动 alpha：牌面是程序化贴图（自带 alpha 通道），把 albedoColor
      // 的 alpha 从 1 拉到 0 就是整块渐隐；底板和文字一起淡，不会出现
      // 「字没了板还在」的两段。
      final base = panel.material.albedoColor;
      _tweens.addScalar(
        ScalarTween(
          from: 1.0,
          to: 0.0,
          duration: fadeDuration,
          ease: easeInCubic,
          apply: (alpha) {
            if (token != _animToken) return;
            panel.material.albedoColor = base.withValues(alpha: alpha);
          },
        ),
      );
    }
    // 收尾统一挂一条延时补间：写在每块牌的 onComplete 上会被摘两次。
    _after(fadeDuration, () {
      if (token != _animToken) return;
      _phase = BattlePanelPhase.idle;
      _showing = false;
      _removeSelf();
    });
  }

  /// 延迟 [delay] 秒后执行 [fn]（借道补间引擎的空标量补间）。
  void _after(double delay, void Function() fn) {
    _tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: delay,
        apply: (_) {},
        onComplete: fn,
      ),
    );
  }

  void _clearPanels() {
    for (final panel in _panels) {
      panel.removeFromParent();
    }
    _panels.clear();
  }

  void _removeSelf() {
    _clearPanels();
    if (isMounted) removeFromParent();
  }

  @override
  void update(double dt) {
    _tweens.tick(dt);
    // billboard：**每块牌各自**转向相机。两块牌在同一世界的不同位置，
    // 与相机的连线方向不同，共用一个朝向会让其中一块明显侧倾。
    for (final panel in _panels) {
      final toCam = camera.position - panel.position;
      final dist = toCam.length;
      // 相机贴在牌上时 atan2(0,0) 没有意义——保持上一帧朝向即可。
      if (dist <= 1e-4) continue;
      final yaw = math.atan2(toCam.x, toCam.z);
      final pitch = -math.asin((toCam.y / dist).clamp(-1.0, 1.0));
      panel.rotation.setFrom(Quaternion.euler(yaw, _halfPi + pitch, 0));
    }
  }

  @override
  void onRemove() {
    _tweens.clear();
    _panels.clear();
    _showing = false;
    _phase = BattlePanelPhase.idle;
    super.onRemove();
  }

  // ───────────────────────── 贴图烘焙 ─────────────────────────

  /// 攻方强调色：赛博皮肤亮青，经典皮肤回落青。
  static ui.Color get _attackerAccent =>
      CyberSkin.isOn ? CyberPalette.cyan : CyberPalette.classicCyan;

  /// 守方强调色：赛博皮肤品红，经典皮肤回落红（对应场地「对方」色）。
  static ui.Color get _defenderAccent =>
      CyberSkin.isOn ? CyberPalette.magenta : CyberPalette.classicDanger;

  /// 是否守备表示。
  ///
  /// 只能用表示形式位判断：[POS_DEFENSE] 同时盖住表侧守备
  /// （`POS_FACEUP_DEFENSE`）与里侧守备（`POS_FACEDOWN_DEFENSE`）。
  /// 不能看卡牌 yaw：对方侧还要叠加 180° 朝向翻转（见
  /// `Field3DLayout.orientedCardYaw`），攻击表示的对方卡 yaw 也是 π。
  static bool _isDefense(int? position) =>
      position != null && position & POS_DEFENSE != 0;

  /// 数值缺省（biz 侧可能没给）时画问号，不要假装是 0。
  static String _statText(int? value) => value == null ? '?' : '$value';

  /// 烘焙一块牌（Canvas 程序化贴图）。
  ///
  /// 顺序即阅读顺序：侧别色顶条 → 名字 → 分隔线 → ATK/DEF 两格 →
  /// （直接攻击时）DIRECT 徽标。
  Future<ui.Image> _paintPanel(_PanelSpec spec) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final h = spec.heightPx;

    // 底板 + 侧别色描边（编程式贴图没有阴影，靠描边读出牌的轮廓）
    final plate = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, _texWidth.toDouble(), h),
      const ui.Radius.circular(22),
    );
    canvas.drawRRect(plate, ui.Paint()..color = _plateFill);
    canvas.drawRRect(
      plate.deflate(2),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = spec.accent,
    );

    // 顶部侧别色条：不看名字也能一眼分出攻守
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(_padX, _padTop, _texWidth - _padX * 2, 4),
        const ui.Radius.circular(2),
      ),
      ui.Paint()..color = spec.accent.withValues(alpha: 0.55),
    );

    // 名字（唯一可能出现中文的一行，必须走 ParagraphBuilder）
    _drawText(
      canvas,
      text: spec.name,
      left: _padX,
      top: _padTop + 8,
      width: _texWidth - _padX * 2,
      height: _nameBandH,
      style: ui.TextStyle(
        color: CyberPalette.textPrimary,
        fontSize: 50,
        fontWeight: ui.FontWeight.w700,
        letterSpacing: 1,
        shadows: [
          ui.Shadow(color: spec.accent.withValues(alpha: 0.55), blurRadius: 12),
        ],
      ),
      ellipsis: '…',
    );

    // 分隔线
    final sepY = _padTop + _nameBandH + _nameSepGap;
    canvas.drawLine(
      ui.Offset(_padX, sepY),
      ui.Offset(_texWidth - _padX, sepY),
      ui.Paint()
        ..strokeWidth = _sepThickness
        ..color = spec.accent.withValues(alpha: 0.30),
    );

    // ATK / DEF 两格：守备高亮 DEF、攻击高亮 ATK
    final statsTop = sepY + _sepThickness + _statsGap;
    final cellW = (_texWidth - _padX * 2 - _statsGap) / 2;
    _drawStatCell(
      canvas,
      left: _padX,
      top: statsTop,
      width: cellW,
      height: _statCellH,
      label: 'ATK',
      value: _statText(spec.attack),
      accent: spec.accent,
      highlighted: !spec.defensePosition,
    );
    _drawStatCell(
      canvas,
      left: _padX + cellW + _statsGap,
      top: statsTop,
      width: cellW,
      height: _statCellH,
      label: 'DEF',
      value: _statText(spec.defense),
      accent: spec.accent,
      highlighted: spec.defensePosition,
    );

    if (spec.direct) {
      // DIRECT 徽标：直接攻击时牌面上没有任何守方数值，用一条居中徽标
      // 把「这次是打脸」说清楚，免得读成守方数值缺失。
      final directTop = statsTop + _statCellH + _directGap;
      const badgeW = 220.0;
      final badgeLeft = (_texWidth - badgeW) / 2;
      final badge = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(badgeLeft, directTop, badgeW, _directH),
        const ui.Radius.circular(_directH / 2),
      );
      canvas.drawRRect(
        badge,
        ui.Paint()..color = spec.accent.withValues(alpha: 0.18),
      );
      canvas.drawRRect(
        badge.deflate(2),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = spec.accent,
      );
      _drawText(
        canvas,
        text: 'DIRECT',
        left: badgeLeft,
        top: directTop,
        width: badgeW,
        height: _directH,
        style: ui.TextStyle(
          color: spec.accent,
          fontSize: 30,
          fontWeight: ui.FontWeight.w900,
          letterSpacing: 6,
        ),
      );
    }

    // toImage 是异步的（Impeller 下 toImageSync 可能拿到空白图），
    // 与 `CardBadges` / `SlotLabelPainter` 同一管线。
    return recorder.endRecording().toImage(_texWidth, h.round());
  }

  /// 画一格 ATK / DEF。
  ///
  /// 高亮格用实心侧别色 + 深色字（整块亮起来），另一格只留暗描边 + 灰字。
  /// 这样「这次战斗生效的是哪一项」在透视缩小、牌面只有几十像素时也能读出来。
  void _drawStatCell(
    ui.Canvas canvas, {
    required double left,
    required double top,
    required double width,
    required double height,
    required String label,
    required String value,
    required ui.Color accent,
    required bool highlighted,
  }) {
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(left, top, width, height),
      const ui.Radius.circular(14),
    );
    if (highlighted) {
      canvas.drawRRect(
        rrect,
        ui.Paint()..color = accent.withValues(alpha: 0.92),
      );
      _drawText(
        canvas,
        text: label,
        left: left,
        top: top + 10,
        width: width,
        height: 30,
        style: ui.TextStyle(
          color: _highlightInk.withValues(alpha: 0.72),
          fontSize: 26,
          fontWeight: ui.FontWeight.w700,
          letterSpacing: 4,
        ),
      );
      _drawText(
        canvas,
        text: value,
        left: left,
        top: top + 40,
        width: width,
        height: 58,
        style: ui.TextStyle(
          color: _highlightInk,
          fontSize: 56,
          fontWeight: ui.FontWeight.w900,
        ),
      );
      return;
    }
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0x14FFFFFF));
    canvas.drawRRect(
      rrect.deflate(1.5),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent.withValues(alpha: 0.28),
    );
    _drawText(
      canvas,
      text: label,
      left: left,
      top: top + 10,
      width: width,
      height: 30,
      style: ui.TextStyle(
        color: CyberPalette.textSecondary,
        fontSize: 26,
        fontWeight: ui.FontWeight.w700,
        letterSpacing: 4,
      ),
    );
    _drawText(
      canvas,
      text: value,
      left: left,
      top: top + 40,
      width: width,
      height: 58,
      style: ui.TextStyle(
        color: CyberPalette.textSecondary,
        fontSize: 56,
        fontWeight: ui.FontWeight.w900,
      ),
    );
  }

  /// 在 [top] 起、高 [height] 的带内垂直居中画一行字。
  ///
  /// 段落的实际高度依赖字体度量，只有 build 之后才知道，所以统一在这里
  /// 做「带内居中」，布局常量只管带的位置，不会因为换字体而错位。
  void _drawText(
    ui.Canvas canvas, {
    required String text,
    required double left,
    required double top,
    required double width,
    required double height,
    required ui.TextStyle style,
    ui.TextAlign align = ui.TextAlign.center,
    String? ellipsis,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: align, maxLines: 1, ellipsis: ellipsis),
    )..pushStyle(style);
    builder.addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(left, top + (height - paragraph.height) / 2),
    );
  }
}

/// 单块牌：一个 billboard 组 + 一张贴图平面。
///
/// 为什么额外套一层组：billboard 的旋转中心、弹入的缩放中心都必须是
/// **这块牌自己的中心**。若把贴图直接挂在 [BattlePanelComponent] 根上，
/// 两块牌会共享根节点（世界原点）作为缩放中心，弹出时会从原点飞过来，
/// 而不是从卡位上方长出来。
class _PanelNode extends Component3D {
  _PanelNode({
    required Vector3 anchor,
    required this.material,
    required Component3D plate,
  }) : super(
         position: anchor,
         scale: Vector3.all(_popStart),
         children: [plate],
       );

  /// 牌面材质：淡出时改它的 albedoColor alpha。
  final UnlitMaterial material;
}

/// 一块牌要画的全部内容（烘焙与布局之间唯一的契约）。
class _PanelSpec {
  const _PanelSpec({
    required this.name,
    required this.attack,
    required this.defense,
    required this.defensePosition,
    required this.anchor,
    required this.accent,
    required this.direct,
  });

  final String name;
  final int? attack;
  final int? defense;

  /// 是否守备表示（true → 高亮 DEF）。
  final bool defensePosition;

  /// 牌心世界坐标（锚点已抬升过）。
  final Vector3 anchor;

  /// 侧别强调色：攻方青、守方品红。
  final ui.Color accent;

  /// 是否直接攻击（只有攻方牌为 true，牌会多一条 DIRECT 条带）。
  final bool direct;

  /// 贴图像素高度：直接攻击多一条 DIRECT 徽标带，牌更高。
  double get heightPx => direct ? _directHeightPx : _normalHeightPx;
}