import 'package:flutter_test/flutter_test.dart';
import 'package:biz/util/action_resolve.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:resource_data/card_info.dart';

void main() {
  const code = 58069384;
  final card = CardInfo(
    code: code,
    type: 1,
    name: '新星',
    desc: '',
    strings: ['苏生电子龙', '攻击力提升2100'],
  );
  test('多效果按摘要区分，重复或缺失只显示菜单顺序', () {
    PlaymatResolvedAction effect(int slot) => PlaymatResolvedAction(
      label: '发动效果',
      response: 5,
      kind: PlaymatResolvedActionKind.activate,
      code: code,
      effectDescription: (code << 4) | slot,
    );
    expect(resolvedActionLabels([effect(1), effect(0)], card), [
      '攻击力提升2100',
      '苏生电子龙',
    ]);
    expect(resolvedActionLabels([effect(0), effect(0), effect(2)], card), [
      '苏生电子龙（选项1）',
      '苏生电子龙（选项2）',
      '发动（选项3）',
    ]);
  });
  for (final shift in [4, 20]) {
    test('次代星 $shift 位描述槽只用于读取摘要', () {
      const id = 1142880;
      final nachster = CardInfo(
        code: id,
        type: 1,
        name: '电子龙·次代星',
        desc: '',
        strings: ['手牌特召', '墓地复活'],
      );
      for (final slot in [0, 1]) {
        final action = PlaymatResolvedAction(
          label: '发动效果',
          response: 5,
          kind: PlaymatResolvedActionKind.activate,
          code: id,
          effectDescription: (id << shift) | slot,
        );
        expect(resolvedActionLabel(action, nachster), '发动效果');
        expect(resolvedEffectSummary(action, nachster), nachster.strings[slot]);
      }
    });
    test('核心 $shift 位编码保留真实效果索引与摘要', () {
      final action = PlaymatResolvedAction(
        label: '发动效果',
        response: 65541,
        kind: PlaymatResolvedActionKind.activate,
        code: code,
        effectDescription: (code << shift) | 1,
      );
      expect(resolvedActionLabel(action, card), '发动效果');
      expect(resolvedEffectSummary(action, card), '攻击力提升2100');
      expect(action.response, 65541);
    });
  }
  test('缺少描述或卡码不匹配时不猜编号', () {
    const action = PlaymatResolvedAction(
      label: '发动效果',
      response: 5,
      kind: PlaymatResolvedActionKind.activate,
      code: code,
      effectDescription: 123,
    );
    expect(resolvedActionLabel(action, card), '发动效果');
    expect(resolvedEffectSummary(action, card), isNull);
  });
}
