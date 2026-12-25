import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../theme/celestial_art.dart';
import '../../../theme/duel_theme.dart';
import '../../duel_field_game.dart';
import 'board_effects.dart';

/// World-space art only. Card placement and hit testing stay with the zone grid.
class BoardComponent extends Component with HasGameReference<DuelFieldGame> {
  final BoardEffects _effects = BoardEffects();
  ui.Picture? _art;
  ui.Picture? _sky;
  Size? _skySize;
  double? _skyScale;

  // 星空和双龙跟随视口，棋盘跟随世界相机。只在窗口尺寸变化时重录背景。
  void _paintSky(Canvas canvas) {
    final size = Size(game.size.x, game.size.y);
    if (size.isEmpty) return;
    final layout = game.activeLayout;
    if (_skySize != size || _skyScale != layout.scale) {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder);
      CelestialArt.sky(c, size);
      for (final sign in [-1, 1]) {
        c.save();
        final center = layout.crestCenter(right: sign > 0);
        c.translate(center.dx, center.dy);
        c.scale(layout.scale * 1.62);
        final tone = sign < 0 ? DuelTheme.aqua : DuelTheme.rose;
        CelestialArt.dial(c, Offset.zero, 129, tone.withAlpha(50));
        c.translate(-100, -100);
        DragonCrest(
          Color.lerp(DuelTheme.background, tone, .4)!,
          flip: sign > 0,
        ).paint(c, const Size.square(200));
        c.restore();
      }
      _skyScale = layout.scale;
      _sky?.dispose();
      _sky = recorder.endRecording();
      _skySize = size;
    }
    final visible = game.camera.visibleWorldRect;
    canvas.save();
    canvas.translate(visible.left, visible.top);
    canvas.scale(visible.width / size.width, visible.height / size.height);
    canvas.drawPicture(_sky!);
    canvas.restore();
  }

  static final _dust = Paint()..color = DuelTheme.gold.withAlpha(125);
  final _light = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
    ..strokeWidth = 6;

  /// Record the hundreds of fixed stars, dial ticks and facets once. The
  /// visible world can move or zoom without regenerating the playmat.
  ui.Picture _record() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    // Cool lower half, warm upper half. Keep the centre quiet for the timer.
    const rect = DuelFieldLayout.boardRect;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..color = DuelTheme.brass.withAlpha(184);
    c.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF5251927), Color(0xF2091220), Color(0xF3092534)],
        ).createShader(rect),
    );
    c.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(10)), rim);
    CelestialArt.dial(c, Offset.zero, 248, DuelTheme.gold.withAlpha(28));
    CelestialArt.dial(c, Offset.zero, 46, DuelTheme.gold.withAlpha(116));
    CelestialArt.star(
      c,
      Offset.zero,
      22,
      Paint()..color = DuelTheme.gold.withAlpha(134),
    );
    final accent = Paint()..color = DuelTheme.gold;
    for (final x in [-1.0, 1.0]) {
      for (final y in [-1.0, 1.0]) {
        c.save();
        c.scale(x, y);
        c.drawPath(
          Path()
            ..moveTo(193, 258)
            ..lineTo(280, 258)
            ..lineTo(294, 244)
            ..lineTo(294, 206),
          rim..strokeWidth = 2,
        );
        CelestialArt.star(c, const Offset(283, 247), 6, accent);
        c.restore();
      }
    }
    c.drawLine(
      const Offset(-292, 0),
      const Offset(292, 0),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00EDC781), DuelTheme.gold, Color(0x00EDC781)],
        ).createShader(rect),
    );
    return recorder.endRecording();
  }

  @override
  void onRemove() {
    _sky?.dispose();
    _sky = null;
    _skySize = null;
    _art?.dispose();
    _art = null;
    super.onRemove();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _effects.update(dt);
  }

  @override
  void render(Canvas canvas) {
    if (!game.hasLayout) return;
    _paintSky(canvas);
    canvas.save();
    canvas.scale(1 + game.columnExtension / DuelFieldLayout.boardHalfWidth, 1);
    canvas.drawPicture(_art ??= _record());
    canvas.restore();
    canvas.drawLine(
      const Offset(-292, 0),
      const Offset(292, 0),
      _light..color = DuelTheme.gold.withValues(alpha: .25 * _effects.pulse),
    );
    for (int i = 0; i < _effects.dustCount; i++) {
      canvas.drawCircle(_effects.dustPosition(i), .8, _dust);
    }
  }
}
