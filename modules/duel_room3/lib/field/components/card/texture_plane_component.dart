import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

/// 贴图平面：一块小平面 + 一张按需加载的贴图。
///
/// 纯 UI：调用方只决定「显示什么 / 放在哪」，本组件负责 mesh、材质、
/// 贴图异步加载、显隐、透明度与热重载。卡面角标和卡槽短码共用。
class TexturePlaneComponent extends MeshComponent {
  factory TexturePlaneComponent({
    required Vector2 size,
    required Vector3 position,
  }) {
    // 贴图就绪前保持透明：否则异步加载期间会画出一块纯白平面
    //（槽位短码在 onLoad 期间创建时尤其明显）。
    final material = UnlitMaterial(albedoColor: const ui.Color(0x00000000));
    return TexturePlaneComponent._(
      material,
      position,
      PlaneMesh(size: size, material: material),
    );
  }

  /// 供专用子类（如 CardBadge）复用同一 Mesh/材质/加载生命周期。
  TexturePlaneComponent.custom({
    required Vector2 size,
    required Vector3 position,
    required UnlitMaterial material,
  }) : this._(material, position, PlaneMesh(size: size, material: material));

  TexturePlaneComponent._(this._material, Vector3 position, Mesh mesh)
    : super(mesh: mesh, position: position, scale: Vector3.zero());

  final UnlitMaterial _material;

  Future<ImageTexture> Function()? _loader;
  int _revision = 0;
  bool _visible = false;
  double _opacity = 1;
  bool _hasTexture = false;
  ui.Color _tint = const ui.Color(0xFFFFFFFF);

  /// 叠加在贴图上的材质颜色（默认白色；用于纯白遮罩贴图着色）。
  set tint(ui.Color value) {
    if (_tint == value) return;
    _tint = value;
    _applyOpacity();
  }

  bool get visible => _visible;

  /// 显示角标，并用 [loader] 加载当前贴图。
  ///
  /// 组件未挂载时只暂存 loader，等 [onLoad] 再加载。重复调用会递增
  /// revision，旧的异步结果自动丢弃。
  void show(Future<ImageTexture> Function() loader) {
    _loader = loader;
    _visible = true;
    _hasTexture = false;
    _applyOpacity();
    _applyVisibility();
    final revision = ++_revision;
    // 不要求已挂载：槽位短码在 onLoad 期间就 show，此时组件还没 add，
    // 但贴图可以先加载，否则这里跳过会让平面一直停在白色。
    _load(revision);
  }

  /// 隐藏角标；未完成的加载结果会被 revision 丢弃。
  void hide() {
    _visible = false;
    _loader = null;
    _hasTexture = false;
    _revision++;
    _applyVisibility();
  }

  /// 热重载后重新取贴图（保持当前显隐）。
  void reload() {
    if (!_visible || _loader == null) return;
    _hasTexture = false;
    _applyOpacity();
    final revision = ++_revision;
    _load(revision);
  }

  set opacity(double value) {
    final v = value.clamp(0.0, 1.0);
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
    _applyOpacity();
  }

  void _load(int revision) {
    final loader = _loader;
    if (loader == null) return;
    loader()
        .then((texture) {
          if (revision != _revision || !_visible) return;
          _hasTexture = true;
          _material.albedoTexture = texture;
          _applyOpacity();
          _applyVisibility();
        })
        .catchError((Object _) {
          // 烘焙失败保持旧贴图，不把异常抛进游戏循环。
        });
  }

  void _applyVisibility() {
    scale = _visible && _hasTexture ? Vector3.all(1) : Vector3.zero();
  }

  void _applyOpacity() {
    final base = _hasTexture ? _tint : const ui.Color(0x00000000);
    _material.albedoColor = base.withValues(alpha: base.a * _opacity);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _applyVisibility();
    _applyOpacity();
    if (_visible && _loader != null && !_hasTexture) {
      _load(_revision);
    }
  }

  @override
  void onHotReload() {
    super.onHotReload();
    if (!isMounted) return;
    _applyVisibility();
    _applyOpacity();
    reload();
  }
}
