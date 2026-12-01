import 'package:duel_room3/field/fx/digit_atlas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('字形表含 0-9 / + / - 与连锁标记前缀 C / L', () {
    expect(DigitAtlas.chars, hasLength(14));
    expect(
      DigitAtlas.chars,
      containsAll(<String>['0', '5', '9', '+', '-', 'C', 'L']),
    );
  });

  test('ensureBaked 后 C / L 与数字一样可取到字形', () async {
    await DigitAtlas.instance.ensureBaked();
    expect(DigitAtlas.instance.glyph('C'), isNotNull);
    expect(DigitAtlas.instance.glyph('L'), isNotNull);
    expect(DigitAtlas.instance.glyph('7'), isNotNull);
  });
}
