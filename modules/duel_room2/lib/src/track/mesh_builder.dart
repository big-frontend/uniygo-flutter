import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;
import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';

/// Batches solid faces into a single surface. UnlitMaterial samples a small
/// palette texture so the cel shading does not require one draw per colour.
class MeshBuilder {
  final _vertices = <Vertex>[];
  final _indices = <int>[];
  final _palette = <int, Vector2>{};
  final _pixels = ByteData(64 * 64 * 4);

  Vector2 _texel(int rgb) => _palette.putIfAbsent(rgb, () {
    final i = _palette.length;
    _pixels.setUint32(i * 4, rgb * 256 + 255);
    return Vector2((i % 64 + .5) / 64, (i ~/ 64 + .5) / 64);
  });

  void face(Vector3 a, Vector3 b, Vector3 c, Vector3 d, int color) {
    final uv = _texel(color);
    textured(a, b, c, d, uv, uv, uv, uv);
  }

  void textured(
    Vector3 a,
    Vector3 b,
    Vector3 c,
    Vector3 d,
    Vector2 uv0,
    Vector2 uv1,
    Vector2 uv2,
    Vector2 uv3,
  ) {
    final i = _vertices.length;
    _vertices.addAll([
      Vertex(position: a, texCoord: uv0),
      Vertex(position: b, texCoord: uv1),
      Vertex(position: c, texCoord: uv2),
      Vertex(position: d, texCoord: uv3),
    ]);
    _indices.addAll([i, i + 1, i + 2, i, i + 2, i + 3]);
  }

  void box(
    double x,
    double y,
    double z,
    double width,
    double height,
    double depth,
    int color,
  ) {
    final l = x - width / 2, r = x + width / 2;
    final top = y + height / 2, base = y - height / 2;
    final near = z + depth / 2, far = z - depth / 2;
    final a = Vector3(l, top, near), b = Vector3(r, top, near);
    final c = Vector3(r, top, far), d = Vector3(l, top, far);
    final e = Vector3(l, base, near), f = Vector3(r, base, near);
    final g = Vector3(r, base, far), h = Vector3(l, base, far);
    face(a, b, c, d, shade(color, 1.23));
    face(e, f, g, h, shade(color, .52));
    face(a, b, f, e, color);
    face(c, d, h, g, color);
    face(a, d, h, e, shade(color, .78));
    face(b, c, g, f, shade(color, .85));
  }

  /// Tapered section joining arbitrary axles. Works for tubes, fork struts,
  /// bent limbs and wheel rims. End caps are optional for closed profiles.
  void tube(
    Vector3 a,
    Vector3 b,
    double ra,
    double rb,
    int rgb, {
    int sides = 10,
  }) {
    final axis = (b - a).normalized();
    final u = axis
        .cross(axis.x.abs() > .9 ? Vector3(0, 1, 0) : Vector3(1, 0, 0))
        .normalized();
    final v = axis.cross(u);
    Vector3 spoke(double angle) => u * math.cos(angle) + v * math.sin(angle);
    for (var i = 0; i < sides; i++) {
      final p = spoke(2 * math.pi * i / sides),
          q = spoke(2 * math.pi * (i + 1) / sides);
      final col = shade(rgb, .84 + .31 * (p.y + q.y) / 2 + .08 * p.x);
      face(a + p * ra, a + q * ra, b + q * rb, b + p * rb, col);
      face(a, a + p * ra, a + q * ra, a, rgb);
      face(b, b + p * rb, b + q * rb, b, rgb);
    }
  }

  /// Aircraft-style bodywork. Each cross section is (z, centre y, radii x/y).
  void hull(
    List<(double, double, double, double)> sections,
    int color, {
    double x = 0,
    int sides = 10,
  }) {
    List<Vector3>? previous;
    for (final (z, y, rx, ry) in sections) {
      final ring = List.generate(sides, (i) {
        final a = (i + .5) * 2 * math.pi / sides;
        return Vector3(x + math.sin(a) * rx, y + math.cos(a) * ry, z);
      });
      if (previous != null) {
        for (int i = 0; i < sides; i++) {
          final j = (i + 1) % sides;
          final light = .88 + .38 * math.cos((i + 1) * 2 * math.pi / sides);
          face(previous[i], previous[j], ring[j], ring[i], shade(color, light));
        }
      }
      previous = ring;
    }
  }

  Mesh build({Texture? texture}) {
    assert(_vertices.length <= 65536);
    final material = UnlitMaterial(
      albedoTexture: texture ?? ImageTexture(_pixels, width: 64, height: 64),
    );
    return Mesh()..addSurface(
      Surface(
        vertices: _vertices,
        indices: _indices,
        material: material,
        calculateNormals: false,
      ),
    );
  }
}

int shade(int rgb, double factor) {
  final c = Color(0xff000000 | rgb);
  int channel(double component) =>
      (component * factor * 255).round().clamp(0, 255);
  return channel(c.r) << 16 | channel(c.g) << 8 | channel(c.b);
}
