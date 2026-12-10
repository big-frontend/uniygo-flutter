/// 题面派生：就地选择按钮与取消文案的判定。
///
/// 这些判定原本在本模块的 select_window_dispatch.dart 里做（返回枚举），
/// 现已下沉到 SelectPrompt 变体自身；本文件只断言派生结果。
///
/// 覆盖要点：
/// - 多选（min/max 不为 1）才需要确认按钮，单选点卡即提交；
/// - unselect 的「完成」由服务端 finishable 决定，绝不走确认多选；
/// - chain 点卡即答，无确认按钮；取消语义是「不连锁」。
library;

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
  group('题面派生：就地选择的按钮与取消文案', () {
    test('unselect：finishable 才显示「完成」，且不走确认分支', () {
      expect(_unselect(finishable: true).needsFinishAction, isTrue);
      expect(_unselect().needsFinishAction, isFalse);
      expect(_unselect().needsConfirmAction, isFalse);
    });

    test('chain 点卡即答，没有确认按钮', () {
      expect(_chain().needsConfirmAction, isFalse);
    });

    test('多选题面才需要确认；单选点卡即提交', () {
      // 张数上下限来自题面变体：min/max 都为 1 时视为单选。
      expect(_tribute(max: 2).needsConfirmAction, isTrue);
      expect(_tribute().needsConfirmAction, isFalse);
      expect(_sum(max: 0).needsConfirmAction, isTrue);
      expect(_card(max: 2).needsConfirmAction, isTrue);
      expect(_card().needsConfirmAction, isFalse);
    });

    test('counter 不需要确认按钮', () {
      expect(_counter().needsConfirmAction, isFalse);
    });

    test('可取消 chain → 「不连锁」；其余 → 「取消」', () {
      expect(_chain().cancelLabel(cancelable: true), '不连锁');
      expect(_card().cancelLabel(cancelable: true), '取消');
    });

    test('不可取消 → null（不显示按钮）', () {
      expect(_chain().cancelLabel(cancelable: false), isNull);
      expect(_card().cancelLabel(cancelable: false), isNull);
    });
  });
}
