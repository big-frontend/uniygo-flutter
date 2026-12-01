// 临时可视化脚本：把两个扇形按 1600×900 设计比例渲染成 PNG 自检用。
// 用完即删（不属于测试套件）。
import 'dart:io';
import 'dart:ui' as ui;

import 'package:duel_room3/field/models/hand_fan_spec.dart';
import 'package:duel_room3/field/widgets/hud_card_fan.dart';
import 'package:duel_room3/field/widgets/hud_hand_fan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('dump fans', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('rb'),
        child: Container(
          color: const Color(0xFF0A1A28),
          child: Column(
            children: [
              // 顶部卡背：设计稿盒 x657 y0，宽 286。
              Padding(
                padding: const EdgeInsets.only(left: 657),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: HudCardFan(s: 1, count: 5),
                ),
              ),
              const Spacer(),
              Padding(
                padding: EdgeInsets.only(
                  bottom: HandFanSpec.bottomInset.toDouble(),
                ),
                child: Center(child: HudHandFan(s: 1, count: 6)),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('rb')),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('/tmp/fan_preview.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
