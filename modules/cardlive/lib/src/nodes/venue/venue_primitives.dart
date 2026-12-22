import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

/// 场馆各 Node 共享的自发光材质。
class VenuePalette {
  final s.UnlitMaterial ink = flatMaterial(.004, .007, .014);
  final s.UnlitMaterial gold = flatMaterial(.65, .38, .12);
  final s.UnlitMaterial warm = flatMaterial(.95, .76, .43);
  final s.UnlitMaterial ice = flatMaterial(.12, .50, .67);
}

s.UnlitMaterial flatMaterial(double r, double g, double b) =>
    s.UnlitMaterial()..baseColorFactor = v.Vector4(r, g, b, 1);

s.PhysicallyBasedMaterial litMaterial(
  double r,
  double g,
  double b, {
  double metallic = 0,
  double roughness = .55,
}) => s.PhysicallyBasedMaterial()
  ..baseColorFactor = v.Vector4(r, g, b, 1)
  ..metallicFactor = metallic
  ..roughnessFactor = roughness;

s.Node boxNode(v.Vector3 size, s.Material material, v.Vector3 at) => s.Node(
  mesh: s.Mesh(s.CuboidGeometry(size), material),
  localTransform: v.Matrix4.translation(at),
);

s.Node cylinderNode(
  double radius,
  double height,
  s.Material material,
  v.Vector3 at,
) => s.Node(
  mesh: s.Mesh(
    s.CylinderGeometry(
      bottomRadius: radius,
      topRadius: radius,
      height: height,
      radialSegments: 16,
    ),
    material,
  ),
  localTransform: v.Matrix4.translation(at),
);

s.Node ringNode(
  double radius,
  double thickness,
  s.Material material,
  v.Vector3 at, {
  double depthScale = 1,
}) => s.Node(
  mesh: s.Mesh(
    s.TorusGeometry(
      radius: radius,
      tubeRadius: thickness,
      radialSegments: 96,
      tubularSegments: 6,
    ),
    material,
  ),
  localTransform: v.Matrix4.translation(at)..scaleByDouble(1, 1, depthScale, 1),
);

s.Node rodNode(
  v.Vector3 start,
  v.Vector3 end,
  double width,
  s.Material material,
) {
  final direction = end - start;
  return s.Node(
    mesh: s.Mesh(
      s.CuboidGeometry(v.Vector3(width, direction.length, width)),
      material,
    ),
    localTransform: v.Matrix4.compose(
      (start + end) * .5,
      v.Quaternion.fromTwoVectors(v.Vector3(0, 1, 0), direction.normalized()),
      v.Vector3.all(1),
    ),
  );
}
