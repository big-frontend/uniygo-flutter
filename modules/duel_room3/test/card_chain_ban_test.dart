import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/components/card/card_badge.dart';
import 'package:duel_room3/field/components/card/card_component.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('CardComponent.chainFailure 区分发动无效/效果无效并可清除', () {
    final card = CardComponent(code: 14558127, faceDown: false);
    expect(card.chainFailure, isNull);
    card.chainFailure = ChainFailure.negated;
    expect(card.chainFailure, ChainFailure.negated);
    card.chainFailure = ChainFailure.disabled;
    expect(card.chainFailure, ChainFailure.disabled);
    card.chainFailure = null;
    expect(card.chainFailure, isNull);
    // 旧调用兼容：chainNegated=true 视作发动被无效。
    card.chainNegated = true;
    expect(card.chainFailure, ChainFailure.negated);
    card.chainNegated = false;
    expect(card.chainFailure, isNull);
  });

  test('CardBadge.ban 能烘出两种失败贴图', () async {
    final negated = await CardBadge.ban(ChainFailure.negated);
    final disabled = await CardBadge.ban(ChainFailure.disabled);
    expect(negated, isNotNull);
    expect(disabled, isNotNull);
    expect(identical(negated, disabled), isFalse);
  });
}