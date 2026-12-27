import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/components/card/card_component.dart';
import 'package:duel_room3/field/components/card/card_foreground.dart';
import 'package:duel_room3/field/components/card/card_badge.dart';
import 'package:biz/components/card_image3d.dart';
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

  test('CardForeground.chainBan 能烘出两种失败贴图', () async {
    final negated = await CardForeground.chainBan(ChainFailure.negated);
    final disabled = await CardForeground.chainBan(ChainFailure.disabled);
    expect(negated, isNotNull);
    expect(disabled, isNotNull);
    expect(identical(negated, disabled), isFalse);
  });

  test('CardForeground.chainDestroy 能烘出独立的破坏覆盖层贴图', () async {
    final destroy = await CardForeground.chainDestroy();
    final ban = await CardForeground.chainBan(ChainFailure.disabled);
    expect(destroy, isNotNull);
    expect(identical(destroy, ban), isFalse);
  });

  test('CardComponent.chainDestroyed 标记被无效后破坏的离场样式', () {
    final card = CardComponent(code: 14558127, faceDown: false);
    card.chainFailure = ChainFailure.disabled;
    card.chainDestroyed = true;
    expect(card.chainDestroyed, isTrue);
    expect(card.chainFailure, ChainFailure.disabled);
    card.chainFailure = null;
    expect(card.chainDestroyed, isFalse);
  });

  test('没有连锁失败时也能单独标记破坏离场样式', () {
    final card = CardComponent(code: 14558127, faceDown: false);
    card.chainDestroyed = true;
    expect(card.chainDestroyed, isTrue);
    expect(card.chainFailure, isNull);
  });

  test('CardForeground 提供外发光与整卡描边高亮遮罩贴图', () async {
    final glow = await CardForeground.glowTexture();
    final highlight = await CardForeground.highlightTexture();
    expect(glow, isNotNull);
    expect(highlight, isNotNull);
  });

  test('相同角标/前景贴图跨卡共享同一纹理实例', () async {
    final glowA = await CardForeground.glowTexture();
    final glowB = await CardForeground.glowTexture();
    expect(identical(glowA, glowB), isTrue);
    final badgeA = await CardBadge.count(3);
    final badgeB = await CardBadge.count(3);
    expect(identical(badgeA, badgeB), isTrue);
  });

  test('可见卡加载中提供 code 值占位贴图', () async {
    final a = await CardTextureCache.instance.placeholderTexture(89631139);
    final b = await CardTextureCache.instance.placeholderTexture(89631139);
    expect(identical(a, b), isTrue);
  });

  test('CardComponent 连锁徽标 240ms easeOutBack 弹入并随卡显隐', () {
    final card = CardComponent(code: 14558127, faceDown: false);
    card.chainSequence = 1;
    expect(card.chainBadgeVisible, isTrue);
    expect(card.chainBadgeScale, closeTo(0.01, 1e-6));
    card.update(0.12);
    expect(card.chainBadgeScale, greaterThan(1.0));
    card.update(0.12);
    expect(card.chainBadgeScale, closeTo(1.0, 1e-6));
    card.chainSequence = null;
    expect(card.chainBadgeVisible, isFalse);
  });

  test('表侧怪兽 ATK/DEF 角标贴图与可见性状态', () async {
    final atkA = await CardBadge.stats(
      attack: 1800,
      defense: 1200,
      defensePosition: false,
    );
    final atkB = await CardBadge.stats(
      attack: 1800,
      defense: 1200,
      defensePosition: false,
    );
    final def = await CardBadge.stats(
      attack: 1800,
      defense: 1200,
      defensePosition: true,
    );
    expect(identical(atkA, atkB), isTrue);
    expect(identical(atkA, def), isFalse);
    final card = CardComponent(code: 14558127, faceDown: false);
    card.setStats(
      visible: true,
      defense: false,
      attack: 1800,
      defenseValue: 1200,
    );
    expect(card.statsVisible, isTrue);
    card.setFace(code: 14558127, faceDown: true);
    expect(card.statsVisible, isFalse);
    card.setFace(code: 14558127, faceDown: false);
    expect(card.statsVisible, isTrue);
  });
}
