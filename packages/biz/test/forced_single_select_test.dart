/// 「单一必选项自动代答」判定逻辑测试。
///
/// 背景：发动卡片效果后若选择窗口只有一个必选项（没得选、也不能取消），
/// 弹窗让玩家点是毫无意义的操作。isForcedSingleSelect 判定命中后由
/// SelectNotifier._tryAutoAnswer 直接代为应答、不弹窗。
///
/// 此处只测纯判定函数；发回包的副作用（selectMulti([0])）由
/// _tryAutoAnswer 承担，依赖 IDuelService，不在本单测范围。
/// 窗口归属（对手窗口）由消息入口丢弃，见 duel_message_router_test。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

/// 按变体构造题面：判定只读变体自有字段（选项、min）；
/// 可取消性已上移到作答槽位（SelectState.cancelable），单独传入。
typedef _WindowBuilder = SelectPrompt Function(List<SelectOption> options, int min);

SelectPrompt _cardWindow(List<SelectOption> options, int min) =>
    CardPrompt(min: min, max: 1, options: options);

SelectPrompt _tributeWindow(List<SelectOption> options, int min) =>
    TributePrompt(min: min, max: 1, options: options);

SelectPrompt _chainWindow(List<SelectOption> options, int min) =>
    ChainPrompt(min: min, options: options);

SelectPrompt _optionWindow(List<SelectOption> options, int min) =>
    OptionPrompt(options: options);

SelectPrompt _positionWindow(List<SelectOption> options, int min) =>
    PositionPrompt(options: options);

SelectPrompt _unselectWindow(List<SelectOption> options, int min) =>
    UnselectPrompt(min: min, options: options);

SelectPrompt _window({
  _WindowBuilder build = _cardWindow,
  int optionCount = 1,
  int min = 1,
}) {
  final options = [
    for (int i = 0; i < optionCount; i++)
      SelectOption(code: 89631139 + i, controller: 0, zone: 0x10, sequence: i),
  ];
  return build(options, min);
}

/// 按变体 + 选项数 + min + 槽位可取消性做判定（与生产调用口径一致）。
bool _forced({
  _WindowBuilder build = _cardWindow,
  int optionCount = 1,
  int min = 1,
  bool cancelable = false,
}) => isForcedSingleSelect(
  _window(build: build, optionCount: optionCount, min: min),
  cancelable: cancelable,
);

void main() {
  group('isForcedSingleSelect 单一必选项判定', () {
    test('恰好 1 个选项 + 必选 + 不可取消 → 命中', () {
      expect(_forced(), isTrue);
    });

    test('tribute 窗口同样命中', () {
      expect(_forced(build: _tributeWindow), isTrue);
    });

    test('多个选项（有的选）→ 不命中', () {
      expect(_forced(optionCount: 2), isFalse);
    });

    test('没有选项 → 不命中', () {
      expect(_forced(optionCount: 0), isFalse);
    });

    test('可取消（玩家可不选）→ 不命中', () {
      expect(_forced(cancelable: true), isFalse);
    });

    test('min=0（非必选）→ 不命中', () {
      expect(_forced(min: 0), isFalse);
    });

    test('非 card/tribute 类型（option）→ 不命中', () {
      expect(_forced(build: _optionWindow), isFalse);
    });

    test('非 card/tribute 类型（position）→ 不命中', () {
      expect(_forced(build: _positionWindow), isFalse);
    });

    test('非 card/tribute 类型（chain）→ 不命中', () {
      expect(_forced(build: _chainWindow), isFalse);
    });

    test('非 card/tribute 类型（unselect）→ 不命中', () {
      expect(_forced(build: _unselectWindow), isFalse);
    });
  });
}
