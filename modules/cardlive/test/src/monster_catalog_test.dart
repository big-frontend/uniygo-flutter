import 'package:cardlive/src/monster_catalog.dart';
import 'package:flame/flame.dart';
import 'package:flame_3d/model.dart' show AnimationState;
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_model/resource_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('黑暗大法师展示完整体，移除原封印头部条目', () {
    expect(monsterCatalog.any((m) => m.code == 33396948), isFalse);
    final exodia = monsterCatalog.singleWhere((m) => m.code == 58604027);
    expect(exodia.name, '黑暗大法师（完整体）');
  });

  const models = {
    'legendary-exodia-incarnate': 58604027,
    'obelisk-the-tormentor': 10000000,
    'slifer-the-sky-dragon': 10000020,
    'the-winged-dragon-of-ra': 10000010,
    'rainbow-dragon': 79856792,
    'cyber-dragon': 70095154,
    'blue-eyes-white-dragon': 89631139,
    'dark-magician': 46986414,
    'dark-magician-girl': 38033121,
    'red-eyes-black-dragon': 74677422,
    'elemental-hero-neos': 89943723,
    'elemental-hero-bladedge': 59793705,
    'elemental-hero-wildheart': 86188410,
    'elemental-hero-sparkman': 20721928,
    'elemental-hero-clayman': 84327329,
    'elemental-hero-bubbleman': 79979666,
    'elemental-hero-avian': 21844576,
    'elemental-hero-burstinatrix': 58932615,
  };

  test('并发加载多只怪兽后还原资源路径', () async {
    final prefix = Flame.assets.prefix;
    final loaded = await Future.wait([
      for (final code in [89631139, 74677422, 10000020])
        loadModelResource(ResourceModel.getModelAssetByPassword(code)!),
    ]);
    expect(Flame.assets.prefix, prefix);
    expect(loaded.every((m) => m.animationNames.contains('Roar')), isTrue);
  });

  test('天空龙的三段尾骨分别摆动，各动作结束时回到初始姿势', () async {
    final model = await loadModelResource(
      ResourceModel.getModelAssetByPassword(10000020)!,
    );
    final tail = [
      for (final name in ['Tail', 'TailMid', 'TailTip'])
        model.nodes.values.singleWhere((node) => node.name == name),
    ];
    expect(tail[1].parentNodeIndex, tail[0].nodeIndex);
    expect(tail[2].parentNodeIndex, tail[1].nodeIndex);
    for (final clip in model.animations) {
      for (final bone in tail) {
        // 直接核对局部旋转关键帧，排除仅跟着父骨骼移动的情况。
        final channel = clip.nodes[bone.nodeIndex]!.channels.single.animation;
        final deltas = channel.values.map((key) {
          final pose = bone.transform.clone();
          channel.transform(pose, key.value);
          return (pose - bone.transform).infinityNorm();
        });
        final label = '${clip.name} ${bone.name}';
        expect(deltas.first, lessThan(.0001), reason: label);
        expect(deltas, anyElement(greaterThan(.01)), reason: label);
        expect(deltas.last, lessThan(.0001), reason: label);
      }
    }
  });

  for (final MapEntry(key: id, value: code) in models.entries) {
    test('$id 通过鉴赏页卡密加载专属 GLB', () async {
      final entry = monsterCatalog.singleWhere((monster) => monster.id == id);
      expect(entry.code, code);
      expect(monsterCatalog.singleWhere((m) => m.code == code), same(entry));
      final rig = ResourceModel.createModelRig(
        password: entry.code,
        onCompleted: () {},
        loop: true,
      );
      expect(rig, isA<GlbModelRig>());
      final path = (rig as GlbModelRig).assetPath;
      final filename = switch (id) {
        'cyber-dragon' => 'cyber_dragon_serpent',
        'elemental-hero-neos' => 'elemental_hero_neos_blender',
        _ => id.replaceAll('-', '_'),
      };
      expect(path, 'models/$filename.glb');
      expect(rig.faceCamera, isTrue);

      final model = await loadModelResource(path);
      expect(
        model.animationNames,
        unorderedEquals([
          'Idle',
          'Summon',
          'Attack',
          if (id.contains('dragon')) 'Roar',
          if (id == 'dark-magician-girl') 'Flight',
          if (id == 'blue-eyes-white-dragon' || id == 'slifer-the-sky-dragon')
            'Breach',
          if (id == 'elemental-hero-sparkman') ...['Walk', 'Raise'],
        ]),
      );
      expect(model.nodeNames, contains('Root'));
      if (id.contains('dragon')) expect(model.nodeNames, contains('Jaw'));
      for (final clip in model.animations) {
        final state = AnimationState()..startAnimation(clip);
        final rest = model.processNodes(state);
        state.update(clip.lastTime * .37);
        final moving = model.processNodes(state);
        var changed = false;
        for (final entry in moving.entries) {
          final original = rest[entry.key]!.jointTransforms;
          for (final jointList in entry.value.jointTransforms.entries) {
            expect(jointList.value.length, lessThanOrEqualTo(16));
            for (final (i, matrix) in jointList.value.indexed) {
              if ((matrix - original[jointList.key]![i]).infinityNorm() >
                  .001) {
                changed = true;
              }
            }
          }
        }
        expect(changed, isTrue, reason: '$id ${clip.name} 未驱动蒙皮骨骼');
      }
      if (id == 'elemental-hero-sparkman') {
        expect(model.nodeNames, containsAll(['SparkLight.L', 'SparkLight.R']));
      }
      if (id == 'elemental-hero-burstinatrix') {
        expect(model.nodeNames, containsAll(['FireLight.L', 'FireLight.R']));
      }
      final surfaces = model.nodes.values
          .where((node) => node.mesh != null)
          .expand((node) => node.mesh!.surfaces);
      expect(surfaces, isNotEmpty);
      for (final surface in surfaces) {
        expect(surface.vertexCount, inInclusiveRange(3, 65535));
        expect(surface.indexCount, greaterThanOrEqualTo(3));
        expect(surface.indexCount % 3, 0);
        expect(surface.indices.every((i) => i < surface.vertexCount), isTrue);
      }
    });
  }
}
