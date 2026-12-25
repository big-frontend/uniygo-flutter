import 'package:biz/card_image_loader.dart';
import 'package:biz/components/card_image.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('首次挂载已知手牌立即请求卡图，盖卡保持隐藏', (tester) async {
    final loader = CardImageLoader.I;
    final previous = loader.urlResolver;
    addTearDown(() => loader.urlResolver = previous);
    final requests = <int>[];
    loader.urlResolver = (code) {
      requests.add(code);
      return '';
    };
    final game = FlameGame();
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    game.addAll([
      CardImage(width: 64, height: 92, code: 12345678),
      CardImage(width: 64, height: 92, code: 87654321, faceDown: true),
    ]);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(requests, [12345678]);
  });
}
