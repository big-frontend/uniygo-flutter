@TestOn('browser')
library;

import 'package:cardlive/src/nodes/judges/concert_judges_node.dart';
import 'package:cardlive/src/nodes/venue/concert_venue_node.dart';
import 'package:cardlive/src/monster_catalog.dart';
import 'package:cardlive/src/nodes/stage_actor_node.dart';
import 'package:cardlive/src/stage/stage_controller.dart';
import 'package:cardlive/src/util/model_bounds.dart';
import 'package:flutter_scene/scene.dart' as scene;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:resource_model/resource_model.dart';
import 'package:vector_math/vector_math.dart' as v;

const assetBase = String.fromEnvironment('CARDLIVE_ASSET_BASE');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      message,
    ) async {
      final key = utf8.decode(
        message!.buffer.asUint8List(
          message.offsetInBytes,
          message.lengthInBytes,
        ),
      );
      final response = await http.get(
        Uri.parse(
          assetBase,
        ).resolve(key == 'AssetManifest.bin.json' ? 'AssetManifest.bin' : key),
      );
      if (response.statusCode != 200) return null;
      if (key == 'AssetManifest.bin.json') {
        return ByteData.sublistView(
          Uint8List.fromList(
            utf8.encode(jsonEncode(base64Encode(response.bodyBytes))),
          ),
        );
      }
      return ByteData.sublistView(response.bodyBytes);
    });
  });
  tearDown(
    () => binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      null,
    ),
  );
  test(
    'Web 完整初始化物理材质、会场、评委与真实怪兽模型',
    () async {
      await rootBundle
          .load('packages/flutter_scene/assets/ltc.bin')
          .timeout(const Duration(seconds: 8));
      debugPrint('Web stage: asset bundle loaded');
      // 必须实际加载物理材质着色器；只有几何包围盒测试无法发现空 shader bundle。
      await scene.Scene.initializeStaticResources().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw StateError('static resources timeout'),
      );
      debugPrint('Web stage: static resources ready');
      final stage = scene.Scene();
      final venue = ConcertVenueNode();
      final judges = await ConcertJudgesNode.create().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw StateError('judges timeout'),
      );
      debugPrint('Web stage: venue and judges ready');
      venue.add(judges);
      stage.add(venue);
      expect(judges.children, hasLength(4));

      final controller = StageController();
      addTearDown(controller.dispose);
      final monster = monsterCatalog.firstWhere(
        (monster) => monster.code == 10000010,
      );
      final asset = ResourceModel.getModelAssetByPassword(monster.code)!;
      final model = await scene.Node.fromGlbAsset(
        'packages/resource_model/assets/$asset',
      );
      final actor = StageActorNode.fromTemplate(controller.add(monster), model);
      actor.localTransform = v.Matrix4.identity();
      stage.add(actor);
      final bounds = stageModelBounds(actor.model)!;
      final size = bounds.max - bounds.min;
      expect(size.y, inInclusiveRange(.01, 2.501));
      expect(size.x, inInclusiveRange(.01, 3.001));
      expect(bounds.min.y, closeTo(0, .001));
      stage.removeAll();
    },
    timeout: const Timeout(Duration(minutes: 2)),
    skip: assetBase.isEmpty
        ? '使用 python3 tool/test_web_stage.py 启动真实资源服务'
        : false,
  );
}
