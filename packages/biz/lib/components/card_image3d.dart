import 'dart:async';
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../card_image_loader.dart';

/// 卡图纹理缓存：CardImageLoader（biz，基于 cached_network_image +
/// Flutter ImageCache 的薄适配）→ flame_3d [ImageTexture]。
///
/// - 纹理命中 → 同步出纹理；miss → 异步加载完成后回调（立牌先显示占位色）
/// - 卡背纹理由 Canvas 程序化烘焙（移植 duel_room1 card_paint 的卡背视觉）
class CardTextureCache {
  CardTextureCache._();
  static final CardTextureCache instance = CardTextureCache._();

  /// 纹理上限（LRU）：跨场对局累积的 GPU 纹理不再单调增长。
  /// LinkedHashMap 保持插入序；命中时重插到末尾，淘汰最久未用条目
  /// （ImageTexture 无 dispose API，释放引用交给 GC/GPU 回收）。
  static const int _maxEntries = 128;

  final Map<int, ImageTexture> _textures = {};

  /// 加载中的卡号 → 等待回调队列（同卡多立牌都要拿到纹理）。
  final Map<int, List<void Function(ImageTexture texture)>> _pending = {};

  /// 程序化烘焙纹理缓存（角标/前景图等按 key 跨卡共享）。
  final Map<Object, Future<ImageTexture>> _bakedTextures = {};
  ImageTexture? _cardBack;

  /// 按 key 共享一张程序化烘焙纹理；相同 key 的卡片复用同一 Future/贴图。
  Future<ImageTexture> bakedTexture(
    Object key,
    Future<ImageTexture> Function() create,
  ) {
    return _bakedTextures.putIfAbsent(key, create);
  }

  /// 已缓存的纹理（未加载返回 null）。命中重插末尾（LRU）。
  ImageTexture? getCached(int code) {
    final texture = _textures.remove(code);
    if (texture != null) _textures[code] = texture;
    return texture;
  }

  /// 当前缓存条数（测试用）。
  int get cachedCount => _textures.length;

  /// 确保纹理加载（纹理缓存命中则同步回调，否则异步加载后回调）。
  /// ImageTexture.create 本身是异步的（ui.Image → ByteData），统一走回调。
  void ensure(int code, void Function(ImageTexture texture) onReady) {
    final cached = getCached(code);
    if (cached != null) {
      onReady(cached);
      return;
    }
    if (code <= 0) return;
    final waiters = _pending[code];
    if (waiters != null) {
      waiters.add(onReady);
      return;
    }
    _pending[code] = [onReady];
    unawaited(_load(code));
  }

  /// 加载失败时的退避间隔（最多重试 3 次）。
  ///
  /// 单次网络抖动 / 解码失败不该让卡面永远停在占位灰上：原先失败一次就
  /// 把等待回调整批丢掉，实机表现是「刚抽到的那张卡没图，点一下触发了二次
  /// 加载才出来」。现在失败后保留等待者，等一会儿自己再试。
  static const List<Duration> _retryDelays = CardImageLoader.retryDelays;

  Future<void> _load(int code) async {
    for (var attempt = 0; ; attempt++) {
      final texture = await _tryBuildTexture(code);
      if (texture != null) {
        // LRU 淘汰最久未用条目。
        while (_textures.length > _maxEntries) {
          _textures.remove(_textures.keys.first);
        }
        final callbacks = _pending.remove(code) ?? const [];
        for (final cb in callbacks) {
          cb(texture);
        }
        return;
      }
      if (attempt >= _retryDelays.length) {
        // 彻底放弃：清掉等待队列；之后再有 ensure（点击/重排重新取纹理）
        // 会从头再加载一次。
        _pending.remove(code);
        return;
      }
      await Future<void>.delayed(_retryDelays[attempt]);
      if (!_pending.containsKey(code)) return;
    }
  }

  Future<ImageTexture?> _tryBuildTexture(int code) async {
    ui.Image? image;
    try {
      image = await CardImageLoader.I.load(code, targetWidth: 300);
      if (image == null) return null;
      return _textures[code] ??= await ImageTexture.create(image);
    } catch (_) {
      return null;
    } finally {
      // ImageTexture.create 已把像素拷到 ByteData，克隆可立即释放。
      image?.dispose();
    }
  }

  /// Flutter 热重载：丢掉**程序化烘焙**的卡背 / 角标 / 前景图等贴图，
  /// 下次取用时按新代码重烘焙。卡图本身来自磁盘图片（[CardImageLoader]），
  /// 不受影响，所以不动 `_textures`。
  void invalidateBaked() {
    _cardBack = null;
    _bakedTextures.clear();
  }

  /// 卡背纹理（懒烘焙一次）。
  Future<ImageTexture> cardBack() async {
    final cached = _cardBack;
    if (cached != null) return cached;
    final texture = await ImageTexture.create(await _bakeCardBack());
    _cardBack = texture;
    return texture;
  }

  /// 可见卡面加载中的 code 占位贴图（按卡号共享）。
  Future<ImageTexture> placeholderTexture(int code) {
    return bakedTexture((
      'placeholder',
      code,
    ), () async => ImageTexture.create(await _bakePlaceholder(code)));
  }

  static Future<ui.Image> _bakePlaceholder(int code) async {
    const w = 264.0;
    const h = 384.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final card = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(14),
    );
    canvas.drawRRect(card, ui.Paint()..color = const ui.Color(0xFFA1887F));
    canvas.drawRRect(
      card.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const ui.Color(0x99FFFFFF),
    );
    final text = '$code';
    final fontSize = text.length <= 5 ? 64.0 : (text.length <= 7 ? 52.0 : 42.0);
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: fontSize,
              fontWeight: ui.FontWeight.w800,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(ui.TextStyle(color: const ui.Color(0xFFFFFFFF)))
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
    return recorder.endRecording().toImage(w.toInt(), h.toInt());
  }

  /// 烘焙卡背：深渐变底 + 斜纹 + 金框 + 中心徽记（简化自 room1 卡背）。
  static Future<ui.Image> _bakeCardBack({int w = 236, int h = 344}) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final rect = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    final rrect = ui.RRect.fromRectAndRadius(
      rect,
      const ui.Radius.circular(10),
    );

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      rect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset.zero,
          ui.Offset(0, h.toDouble()),
          const [ui.Color(0xFF1A1206), ui.Color(0xFF3A2A10)],
        ),
    );
    final stripe = ui.Paint()..color = const ui.Color(0x14FFD700);
    const step = 8.0;
    for (var x = -h.toDouble(); x < w.toDouble(); x += step) {
      canvas.drawLine(
        ui.Offset(x, 0),
        ui.Offset(x + h.toDouble(), h.toDouble()),
        stripe,
      );
    }
    canvas.restore();

    final inner = rect.deflate(8);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(inner, const ui.Radius.circular(6)),
      ui.Paint()
        ..color = const ui.Color(0xCCFFD700)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final center = rect.center;
    final radius = w * 0.2;
    canvas.drawCircle(
      center,
      radius,
      ui.Paint()
        ..color = const ui.Color(0xFFFFD700)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      center,
      radius - 4,
      ui.Paint()
        ..color = const ui.Color(0x8C00F0FF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final diamond = ui.Path()
      ..moveTo(center.dx, center.dy - radius * 0.6)
      ..lineTo(center.dx + radius * 0.6, center.dy)
      ..lineTo(center.dx, center.dy + radius * 0.6)
      ..lineTo(center.dx - radius * 0.6, center.dy)
      ..close();
    canvas.drawPath(diamond, ui.Paint()..color = const ui.Color(0xD900F0FF));

    // Picture.toImage 是异步的：Impeller 下 toImageSync 可能拿到空白图。
    return recorder.endRecording().toImage(w, h);
  }
}

/// 3D 卡面图片组件（Flame3D [Component3D]）。
///
/// 负责卡面纹理加载、材质更新与占位/里侧切换；几何仍是默认单位平面，
/// 由父级（如 r3 的 CardComponent）控制位置、朝向和整体缩放。
class CardImage3D extends Component3D {
  CardImage3D({
    int code = 0,
    required this.width,
    required this.height,
    this.decodeWidth = 300,
  }) {
    _code = code;
  }

  final double width;
  final double height;
  final int? decodeWidth;

  final UnlitMaterial _material = UnlitMaterial(
    albedoColor: const ui.Color(0xFF8A93A8),
  );

  /// 卡面材质（供卡体统一控制材质/测试读取）。
  UnlitMaterial get material => _material;

  int _code = 0;
  bool _visible = true;
  MeshComponent? _plane;
  double _opacity = 1;
  bool _disposed = false;
  bool _hasTexture = false;
  int _revision = 0;

  int get code => _code;
  bool get hasTexture => _hasTexture;
  bool get visible => _visible;

  /// 是否显示卡面平面；里侧/未知卡的卡背由独立 CardBack 组件显示。
  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    _plane?.scale = value ? Vector3.all(1) : Vector3.zero();
  }

  set opacity(double value) {
    final v = value.clamp(0.0, 1.0);
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
    _applyMaterialColor();
  }

  void _applyMaterialColor() {
    _material.albedoColor =
        (!_hasTexture ? const ui.Color(0xFF8A93A8) : const ui.Color(0xFFFFFFFF))
            .withValues(alpha: _opacity);
  }

  /// 卡号；变化才重新取卡面纹理。
  void setFace({required int code}) {
    if (code == _code) return;
    _code = code;
    _hasTexture = false;
    _applyMaterialColor();
    _loadFace();
  }

  void _loadFace() {
    _revision++;
    final revision = _revision;
    final requestCode = _code;
    bool valid() => !_disposed && revision == _revision && _code == requestCode;

    if (requestCode <= 0) return;
    {
      CardTextureCache.instance.placeholderTexture(requestCode).then((texture) {
        if (!valid() || _hasTexture) return;
        _material
          ..albedoTexture = texture
          ..albedoColor = const ui.Color(
            0xFFFFFFFF,
          ).withValues(alpha: _opacity);
      });
      CardTextureCache.instance.ensure(requestCode, (texture) {
        if (!valid()) return;
        _hasTexture = true;
        _material.albedoTexture = texture;
        _applyMaterialColor();
      });
    }
  }

  /// 热重载后重新取纹理（保持当前卡号/里侧状态）。
  void reload() {
    _disposed = false;
    _loadFace();
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _disposed = false;
    final plane = MeshComponent(
      mesh: PlaneMesh(size: Vector2(width, height), material: _material),
    );
    plane.scale = _visible ? Vector3.all(1) : Vector3.zero();
    _plane = plane;
    add(plane);
    _applyMaterialColor();
    _loadFace();
  }

  @override
  void onRemove() {
    _disposed = true;
    super.onRemove();
  }
}
