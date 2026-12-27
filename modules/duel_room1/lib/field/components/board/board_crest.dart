import 'dart:math' as math;
import 'dart:ui';

import '../../../duel_room_layout.dart';
import '../../../theme/celestial_art.dart';
import '../../../theme/duel_theme.dart';

/// 星盘在龙纹背后转动。两层均以设计尺寸缓存，窗口缩放时直接复用。
class BoardCrest {
  BoardCrest({required this.right});

  final bool right;
  Color get tone => right ? DuelTheme.rose : DuelTheme.aqua;

  static const _radius = 129.0;
  static const _tail = 1.4;
  Picture? _dial;
  Picture? _dragon;

  Picture _recordDial() {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    CelestialArt.dial(canvas, Offset.zero, _radius, tone.withAlpha(70));

    // 两颗对向的星沿外圈滑行，尾迹沿圆弧渐隐。
    const head = Offset(_radius, 0);
    final trail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = Gradient.sweep(
        Offset.zero,
        [tone.withAlpha(0), tone.withAlpha(190)],
        [1 - _tail / (2 * math.pi), 1],
      );
    final glow = Paint()
      ..shader = Gradient.radial(head, 16, [
        tone.withAlpha(165),
        tone.withAlpha(0),
      ]);
    final spark = Paint()..color = DuelTheme.ivory;
    for (var i = 0; i < 2; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: _radius),
        -_tail,
        _tail,
        false,
        trail,
      );
      canvas.drawCircle(head, 16, glow);
      CelestialArt.star(canvas, head, 6, spark);
      canvas.rotate(math.pi);
    }
    return recorder.endRecording();
  }

  Picture _recordDragon() {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(-100, -100);
    DragonCrest(
      Color.lerp(DuelTheme.background, tone, .4)!,
    ).paint(canvas, const Size.square(200));
    return recorder.endRecording();
  }

  void paint(Canvas canvas, DuelRoomLayoutSpec layout, double angle) {
    final center = layout.crestCenter(right: right);
    final scale = layout.scale * 1.62;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    // 镜像整个坐标系，使两侧星盘反向旋转，尾迹始终跟在星后。
    canvas.scale(right ? -scale : scale, scale);
    canvas.save();
    canvas.rotate(angle);
    canvas.drawPicture(_dial ??= _recordDial());
    canvas.restore();
    canvas.drawPicture(_dragon ??= _recordDragon());
    canvas.restore();
  }

  void dispose() {
    _dial?.dispose();
    _dial = null;
    _dragon?.dispose();
    _dragon = null;
  }
}
