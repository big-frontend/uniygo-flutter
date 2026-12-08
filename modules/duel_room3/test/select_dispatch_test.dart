/// 选择窗口分发纯函数测试（实现在 widgets/selector/select_window_dispatch.dart）。
///
/// 覆盖 code review 发现的三处分发缺陷：
/// - modal 分发：card/tribute/chain/unselect/sum 必须回退卡网格弹窗
///   （否则选项在墓地/卡组等区域时无任何入口 → 软锁）；counter/sort
///   也必须有 UI；
/// - 就地图标：unselect 是「完成」语义（回 -1），绝不能走确认多选；
/// - 取消按钮：chain 显示「不连锁」，其余可取消窗口显示「取消」。
library;

import 'package:duel_room3/field/models/select_modal.dart';
import 'package:duel_room3/field/widgets/selector/select_window_dispatch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

const _options = [SelectOption(code: 89631139)];

// 题面只构造「这道题的内容」；可取消性（作答槽位元数据）已上移到
// SelectState.cancelable，由各用例单独传入 inlineCancelLabel。
SelectPrompt _card({int min = 1, int max = 1}) =>
    CardPrompt(min: min, max: max, options: _options);

SelectPrompt _tribute({int min = 1, int max = 1}) =>
    TributePrompt(min: min, max: max, options: _options);

SelectPrompt _chain({int min = 1}) =>
    ChainPrompt(min: min, options: _options);

SelectPrompt _unselect({int min = 1, int max = 1, bool finishable = false}) =>
    UnselectPrompt(
      min: min,
      max: max,
      finishable: finishable,
      options: _options,
    );

SelectPrompt _sum({int min = 1, int max = 1}) =>
    SumPrompt(min: min, max: max, options: _options);

SelectPrompt _counter() => CounterPrompt(options: _options);

void main() {
  group('selectModalKind', () {
    test('是否/效果确认 → yesNo', () {
      expect(selectModalKind(const YesNoPrompt()), SelectModalKind.yesNo);
      expect(selectModalKind(const EffectYnPrompt()), SelectModalKind.yesNo);
    });

    test('选项与数值/属性/种族宣言 → option', () {
      expect(selectModalKind(const OptionPrompt()), SelectModalKind.option);
      expect(
        selectModalKind(const AnnounceNumberPrompt()),
        SelectModalKind.option,
      );
      expect(
        selectModalKind(const AnnounceAttribPrompt()),
        SelectModalKind.option,
      );
      expect(
        selectModalKind(const AnnounceRacePrompt()),
        SelectModalKind.option,
      );
    });

    test('position / announceCard', () {
      expect(selectModalKind(const PositionPrompt()), SelectModalKind.position);
      expect(
        selectModalKind(const AnnounceCardPrompt()),
        SelectModalKind.announceCard,
      );
    });

    test('就地类型必须有 modal 卡网格回退（墓地取对象等场景）', () {
      for (final window in [
        _card(),
        _tribute(),
        _chain(),
        _unselect(),
        _sum(),
      ]) {
        expect(
          selectModalKind(window),
          SelectModalKind.cardGrid,
          reason: '${window.runtimeType}',
        );
      }
    });

    test('counter / sort 有专门弹窗，不再落入 shrink 死锁', () {
      expect(selectModalKind(const CounterPrompt()), SelectModalKind.counter);
      expect(selectModalKind(const SortPrompt()), SelectModalKind.sort);
    });

    test('阶段指令/放置等不出 modal', () {
      expect(selectModalKind(const IdleCmdPrompt()), SelectModalKind.none);
      expect(selectModalKind(const BattleCmdPrompt()), SelectModalKind.none);
      expect(selectModalKind(const PlacePrompt()), SelectModalKind.none);
    });
  });

  group('inlineSelectAction', () {
    test('unselect 是「完成」语义（finishable 时），不走确认', () {
      expect(
        inlineSelectAction(_unselect(finishable: true)),
        InlineSelectAction.finish,
      );
      expect(inlineSelectAction(_unselect()), InlineSelectAction.none);
    });

    test('chain 点卡即答，无确认按钮', () {
      expect(
        inlineSelectAction(_chain()),
        InlineSelectAction.none,
      );
    });

    test('tribute/sum 恒需确认；card 仅多选需确认', () {
      expect(inlineSelectAction(_tribute()), InlineSelectAction.confirm);
      expect(
        inlineSelectAction(_sum(max: 0)),
        InlineSelectAction.confirm,
      );
      expect(inlineSelectAction(_card(max: 2)), InlineSelectAction.confirm);
      expect(inlineSelectAction(_card()), InlineSelectAction.none);
    });

    test('counter 不是确认分支（死分支已移除）', () {
      expect(inlineSelectAction(_counter()), InlineSelectAction.none);
    });
  });

  group('inlineCancelLabel', () {
    test('可取消 chain → 「不连锁」；其余 → 「取消」', () {
      expect(
        inlineCancelLabel(_chain(), true),
        '不连锁',
      );
      expect(inlineCancelLabel(_card(), true), '取消');
    });

    test('不可取消 → null（不显示按钮）', () {
      expect(inlineCancelLabel(_chain(), false), isNull);
      expect(inlineCancelLabel(_card(), false), isNull);
    });
  });
}
