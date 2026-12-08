import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

void main() {
  test('CtosGameMsgResponse.selectRps 编码为 1 字节猜拳值', () {
    for (final hand in [HandType.scissors, HandType.rock, HandType.paper]) {
      final response = CtosGameMsgResponse.selectRps(hand);
      expect(response.isSelectRps, isTrue);
      expect(response.encode(), [hand.value]);
    }
  });
}
