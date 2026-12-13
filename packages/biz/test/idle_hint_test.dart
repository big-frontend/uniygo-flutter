/// idle 窗口「现在能做什么」提示的取数口径。
library;

import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/util/idle_hint.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';

IdleAction idleAction(IdleCmdType type) => IdleAction(
  type: type,
  sequence: 0,
  code: 1142880,
  controller: 0,
  location: CARD_ZONE_HAND,
  locationSequence: 0,
  position: 0,
);

void main() {
  test('非 idle 窗口不提示', () {
    expect(idleActionHint(const SelectState()), isNull);
  });

  test('按动作类型计数并拼成一句话', () {
    final select = SelectState(
      currentSelect: const IdleCmdPrompt(),
      enableBp: true,
      selectedIdleActions: [
        idleAction(IdleCmdType.summon),
        idleAction(IdleCmdType.mset),
        idleAction(IdleCmdType.activate),
        idleAction(IdleCmdType.activate),
      ],
    );
    final counts = idleActionCounts(select)!;
    expect(counts.summon, 1);
    expect(counts.set, 1);
    expect(counts.activate, 2);
    expect(counts.enableBp, isTrue);

    final hint = idleActionHint(select)!;
    expect(hint, contains('召唤 1'));
    expect(hint, contains('盖放 1'));
    expect(hint, contains('发动 2'));
    expect(hint, contains('点击卡片或阶段按钮操作'));
  });

  test('没有任何可执行动作时提示可结束回合 / 进战斗阶段', () {
    final noBp = SelectState(currentSelect: const IdleCmdPrompt());
    expect(idleActionHint(noBp), contains('可结束回合'));

    final withBp = SelectState(
      currentSelect: const IdleCmdPrompt(),
      enableBp: true,
    );
    expect(idleActionHint(withBp), contains('进入战斗阶段'));
  });
}
