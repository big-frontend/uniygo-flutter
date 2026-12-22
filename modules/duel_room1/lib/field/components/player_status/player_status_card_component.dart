import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../../duel_field_game.dart';
import 'player_status_layout.dart';

/// 玩家状态卡（LP 芯片，viewport 屏幕空间）：头像 + 名字 + LP。
///
/// 位置参考 r3：我方贴靠左下额外卡组外侧、对方贴靠右上额外卡组外侧。
/// 横/纵位置经 [DuelFieldGame.worldToWidget] 对齐棋盘边缘与额外卡组行，
/// 随相机缩放/平移同步。手牌栏隐藏（等待室/猜拳等）时一并隐藏。
class PlayerStatusCardComponent extends PositionComponent
    with HasGameReference<DuelFieldGame> {
  PlayerStatusCardComponent({required this.isSelf})
    : super(
        anchor: Anchor.center,
        size: Vector2(
          PlayerStatusLayout.cardWidth,
          PlayerStatusLayout.cardHeight,
        ),
      );

  final bool isSelf;

  static const _accent = DuelTheme.aqua;
  static const _oppBorder = DuelTheme.rose;
  static const _oppLp = DuelTheme.rose;

  static final _fillPaint = Paint()..color = DuelTheme.panelGlass;

  static final _namePaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
    ),
  );

  static final _avatarTextPaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 12,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
    ),
  );

  /// 头像首字母使用 Flame 内置 [TextComponent]。
  late final TextComponent<TextPaint> _avatarText = TextComponent<TextPaint>(
    text: '',
    textRenderer: _avatarTextPaint,
    anchor: Anchor.center,
    position: Vector2(
      PlayerStatusLayout.cardWidth / 2,
      PlayerStatusLayout.avatarCenterY,
    ),
  );

  /// 玩家名使用 Flame 内置 [TextComponent]。
  late final TextComponent<TextPaint> _nameText = TextComponent<TextPaint>(
    text: '',
    textRenderer: _namePaint,
    anchor: Anchor.center,
    position: Vector2(
      PlayerStatusLayout.cardWidth / 2,
      PlayerStatusLayout.nameCenterY,
    ),
  );

  /// LP 数值使用 Flame 内置 [TextComponent]，颜色随阵营固定。
  late final TextPaint _lpTextPaint = TextPaint(
    style: TextStyle(
      color: isSelf ? _accent : _oppLp,
      fontSize: 17,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  late final TextComponent<TextPaint> _lpText = TextComponent<TextPaint>(
    text: '',
    textRenderer: _lpTextPaint,
    anchor: Anchor.center,
    position: Vector2(
      PlayerStatusLayout.cardWidth / 2,
      PlayerStatusLayout.lpCenterY,
    ),
  );

  final _StatusFlashOverlay _flashOverlay = _StatusFlashOverlay();
  Color? _flashColor;
  double _flashElapsed = 0;
  static const double _flashDuration = 0.52;

  /// 受到伤害/回复时整块名牌闪一下（红/绿），对齐 r3 状态名牌反馈。
  void flash({required bool heal}) {
    _flashColor = heal ? const Color(0xFF7CFF9B) : DuelTheme.danger;
    _flashElapsed = 0;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    addAll([_avatarText, _nameText, _lpText, _flashOverlay]);
    _syncTexts();
    _syncLayout();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_flashColor != null) {
      _flashElapsed += dt;
      if (_flashElapsed >= _flashDuration) {
        _flashColor = null;
        _flashElapsed = 0;
      }
    }
    _syncTexts();
    _syncLayout();
  }

  /// 把手牌栏显隐、玩家名与 LP 同步给内置 [TextComponent]；内容未变不重排。
  void _syncTexts() {
    if (!game.handBarsVisible) {
      if (_avatarText.text.isNotEmpty) {
        _avatarText.text = '';
        _nameText.text = '';
        _lpText.text = '';
      }
      return;
    }
    final name = isSelf ? game.selfName : game.oppName;
    final lp = isSelf ? game.lpState.selfLp : game.lpState.opponentLp;
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : '?';
    if (_avatarText.text != initial) _avatarText.text = initial;
    if (_nameText.text != name) {
      _nameText.text = name;
      _nameText.scale = Vector2.all(
        _nameText.width > 130 ? 130 / _nameText.width : 1.0,
      );
    }
    final lpLabel = 'LP  $lp';
    if (_lpText.text != lpLabel) {
      _lpText.text = lpLabel;
      _lpText.scale = Vector2.all(
        _lpText.width > 132 ? 132 / _lpText.width : 1.0,
      );
    }
  }

  /// 贴到各自额外卡组外侧（屏幕坐标）：我方左下、对方右上。
  void _syncLayout() {
    scale = Vector2.all(1.0);
    final boardHalfW = DuelFieldLayout.lastColX + DuelFieldLayout.slotWidth / 2;
    final boardLeftScreen = game.worldToWidget(Vector2(-boardHalfW, 0)).dx;
    final boardRightScreen = game.worldToWidget(Vector2(boardHalfW, 0)).dx;
    final halfW = PlayerStatusLayout.cardWidth / 2;
    final x = isSelf
        ? boardLeftScreen - PlayerStatusLayout.boardGap - halfW
        : boardRightScreen + PlayerStatusLayout.boardGap + halfW;
    final y = game
        .worldToWidget(
          Vector2(
            0,
            isSelf
                ? PlayerStatusLayout.selfCenterY
                : PlayerStatusLayout.oppCenterY,
          ),
        )
        .dy;
    position = Vector2(x, y);
  }

  @override
  void render(Canvas canvas) {
    if (!game.handBarsVisible) return;
    final color = isSelf ? _accent : _oppBorder;
    final borderColor = isSelf
        ? _accent.withValues(alpha: 0.3)
        : _oppBorder.withValues(alpha: 0.34);

    // 底板。
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size.toSize(),
      const Radius.circular(8),
    );
    canvas.drawRRect(rect, _fillPaint);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final lp = game.lpState;
    final life = isSelf ? lp.selfLp : lp.opponentLp;
    final fraction = lp.startLp == 0
        ? 0.0
        : (life / lp.startLp).clamp(0.0, 1.0);
    final meter = Rect.fromLTWH(9, size.y - 6, size.x - 18, 3);
    canvas.drawRect(meter, Paint()..color = DuelTheme.panelBorder);
    canvas.drawRect(
      Rect.fromLTWH(
        meter.left,
        meter.top,
        meter.width * fraction,
        meter.height,
      ),
      Paint()..color = fraction <= .2 ? DuelTheme.danger : color,
    );
    final cx = size.x / 2;
    final avatarRadius = PlayerStatusLayout.avatarRadius;
    final avatarCenter = Offset(cx, PlayerStatusLayout.avatarCenterY);
    final avatarRect = Rect.fromCircle(
      center: avatarCenter,
      radius: avatarRadius,
    );

    // 头像圆：渐变底 + 描边 + 首字母。
    canvas.drawCircle(
      avatarCenter,
      avatarRadius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isSelf
              ? const [_accent, Color(0xFF104862)]
              : const [DuelTheme.rose, Color(0xFF702636)],
        ).createShader(avatarRect),
    );
    canvas.drawCircle(
      avatarCenter,
      avatarRadius,
      Paint()
        ..color = isSelf ? _accent : DuelTheme.rose
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }
}

/// 叠在名牌文字之上的闪烁染色层（priority 保证在子 TextComponent 之后绘制）。
class _StatusFlashOverlay extends PositionComponent {
  _StatusFlashOverlay() : super(priority: 2);

  @override
  void render(Canvas canvas) {
    final owner = parent;
    if (owner is! PlayerStatusCardComponent) return;
    if (!owner.game.handBarsVisible) return;
    final color = owner._flashColor;
    if (color == null) return;
    final t = (owner._flashElapsed / PlayerStatusCardComponent._flashDuration)
        .clamp(0.0, 1.0);
    final k = t < 0.45 ? t / 0.45 : (1 - t) / 0.55;
    if (k <= 0) return;
    final rect = RRect.fromRectAndRadius(
      Offset.zero & owner.size.toSize(),
      const Radius.circular(8),
    );
    canvas.drawRRect(rect, Paint()..color = color.withValues(alpha: 0.34 * k));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.65 * k)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }
}
