import 'package:resource_card_mycard/src/card_info.dart';
import 'package:test/test.dart';

void main() {
  test('Web 卡池保留超过 JS 安全整数范围的四个系列编号', () {
    final card = CardInfo(
      code: 37279096,
      alias: 0,
      setcode: BigInt.parse('132858190492402150'),
      type: 1,
      atk: 0,
      def: 0,
      level: 0,
      race: 0,
      attribute: 0,
      ot: 0,
      category: 0,
      name: '',
      desc: '',
      strings: const [],
    );
    expect(List.generate(4, card.setcodeAt), [486, 461, 466, 472]);
  });
}
