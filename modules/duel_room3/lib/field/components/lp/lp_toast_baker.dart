import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import 'lp_plate.dart';
import 'plate_key.dart';

/// LP toast 贴图烘焙器：按需把数值/标签画成贴图并缓存，
/// 同一数值的并发请求共享一次烘焙。
class LpToastBaker {
  /// 烘焙画布尺寸（2 倍于最坏情况下的屏幕尺寸，保证字形清晰）。
  static const double _bakeW = 640;
  static const double _bakeH = 192;

  /// 已烘焙贴图（键相同直接复用，绝不每帧重建）。
  final Map<PlateKey, ImageTexture> _textures = {};

  /// 烘焙中的键 → 等待挂图的回调。
  final Map<PlateKey, List<void Function(ImageTexture)>> _pending = {};

  /// 确保牌面挂上目标键的贴图（命中缓存同步挂，否则异步烘一次）。
  void bind(LpPlate plate, PlateKey key) {
    if (plate.key == key && plate.textureReady) return;
    plate.key = key;
    plate.textureReady = false;

    final cached = _textures[key];
    if (cached != null) {
      plate.material.albedoTexture = cached;
      plate.textureReady = true;
      return;
    }

    void attach(ImageTexture texture) => _attach(plate, key, texture);

    final waiters = _pending[key];
    if (waiters != null) {
      // 同一张图正在烘：排队，烘好后一起挂（两侧同时弹出时只烘一次）。
      waiters.add(attach);
      return;
    }
    _pending[key] = [attach];
    unawaited(_bake(key));
  }

  /// 烘一张贴图：深色圆角底板 + 类型色描边 + 大字号数字 + 中文标签。
  Future<void> _bake(PlateKey key) async {
    try {
      final image = await _bakePlate(key);
      final texture = await ImageTexture.create(image);
      // ImageTexture.create 已经把像素拷进 ByteData（见 flame_3d 源码），
      // ui.Image 本身不再被引用：及时释放 native 内存，否则一局下来会攒下
      // 几十张 640×192 的位图，等 GC 回收太晚。
      image.dispose();
      _textures[key] = texture;
      final waiters =
          _pending.remove(key) ?? const <void Function(ImageTexture)>[];
      for (final waiter in waiters) {
        waiter(texture);
      }
    } catch (_) {
      // 烘焙失败（如 GPU 上下文已销毁）：清掉等待队列，下一次事件重试。
      // 这里不 rethrow：演出层的问题不该把整场对局带崩。
      _pending.remove(key);
    }
  }

  void _attach(LpPlate plate, PlateKey key, ImageTexture texture) {
    // 不检查 isMounted：烘焙回调可能在组件摘除之后才回来，而牌面 / 材质
    // 都是普通 Dart 对象（没有 GPU 资源可泄漏），写进已摘除的引用上无害；
    // 反过来加一道"必须已挂载"的闸，会让装配前/摘除后的烘焙全部作废。
    // 等待期间可能又来了新数值：只有牌面仍需要这张图时才挂。
    if (plate.key != key) return;
    plate.material.albedoTexture = texture;
    plate.textureReady = true;
  }

  /// 画布排版：底板 / 数字 / 标签。
  ///
  /// 为什么用 ParagraphBuilder 而不是逐个画字形：中文标签没有现成的
  /// 字形图集，而 `DigitAtlas` 只有 0-9 与 CL 前缀；整段排版同时解决
  /// 中英文混排、居中和字距，一次 drawParagraph 就够。
  Future<ui.Image> _bakePlate(PlateKey key) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = _accentFor(key.kind);

    final rect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, _bakeW, _bakeH),
      const ui.Radius.circular(26),
    );
    // 底板：近黑深蓝（与 HUD 面板同色）+ 类型色描边。圆角外保持透明，
    // 这样淡出时牌面边缘不会糊成一个方块。
    canvas.drawRRect(rect, ui.Paint()..color = const ui.Color(0xE60A1220));
    canvas.drawRRect(
      rect,
      ui.Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    final number = _paragraph(
      _signedText(key),
      color: accent,
      fontSize: 104,
      fontWeight: ui.FontWeight.w900,
      shadows: const [ui.Shadow(color: ui.Color(0xFF000000), blurRadius: 6)],
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(number, const ui.Offset(0, 4));

    final label = _paragraph(
      _labelFor(key.kind),
      color: const ui.Color(0xD9EAF6FF),
      fontSize: 34,
      fontWeight: ui.FontWeight.w700,
      letterSpacing: 4,
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(label, ui.Offset(0, _bakeH - label.height - 14));

    final picture = recorder.endRecording();
    final image = await picture.toImage(_bakeW.toInt(), _bakeH.toInt());
    picture.dispose();
    return image;
  }

  /// 单段居中文本（数字与中文标签共用，字号/颜色/阴影由参数区分）。
  static ui.Paragraph _paragraph(
    String text, {
    required ui.Color color,
    required double fontSize,
    required ui.FontWeight fontWeight,
    double letterSpacing = 0,
    List<ui.Shadow> shadows = const [],
  }) {
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center))
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: fontWeight,
              letterSpacing: letterSpacing,
              shadows: shadows,
            ),
          )
          ..addText(text);
    return builder.build();
  }

  /// 带符号的数值文案：+800 / -1500 / 0（set 为 0 差值时不能写成 -0）。
  static String _signedText(PlateKey key) {
    if (key.amount == 0) return '0';
    return '${key.heal ? '+' : '-'}${key.amount}';
  }

  static String _labelFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage => '伤害',
    LpChangeKind.recover => '回复',
    LpChangeKind.pay => '支付',
    LpChangeKind.set => '变更',
  };

  /// 类型色：伤害/支付红、回复绿、直接改值青。
  static ui.Color _accentFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage || LpChangeKind.pay => CyberPalette.danger,
    LpChangeKind.recover => CyberPalette.heal,
    LpChangeKind.set => CyberPalette.cyan,
  };
}
