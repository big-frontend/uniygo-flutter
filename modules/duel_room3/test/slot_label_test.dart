import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/components/slot/slot_component.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final slots = Field3DLayout.buildSlots(0);
  ZoneSlot3D slot(String label) => slots.firstWhere((s) => s.label == label);

  group('场地垫卡槽标识', () {
    test('32 个槽位全部有短码', () {
      final labels = slots.map(slotLabelOf).toList();
      expect(labels, hasLength(32));
      expect(labels.every((l) => l.code.isNotEmpty), isTrue);
    });

    test('我方 M1..M5；对方点对称反向 M5..M1', () {
      expect(slotLabelOf(slot('self_m_0')).code, 'M1');
      expect(slotLabelOf(slot('self_m_4')).code, 'M5');
      expect(slotLabelOf(slot('opp_m_0')).code, 'M1');
      expect(slotLabelOf(slot('opp_m_4')).code, 'M5');

      // 同一列（最左）上，对方是 M5、我方是 M1。
      expect(slot('opp_m_4').column, slot('self_m_0').column);
    });

    test('魔陷区与侧区短码', () {
      expect(slotLabelOf(slot('self_st_0')).code, 'ST1');
      expect(slotLabelOf(slot('opp_st_4')).code, 'ST5');

      expect(slotLabelOf(slot('self_deck')).code, 'DECK');
      expect(slotLabelOf(slot('opp_deck')).code, 'DECK');
      expect(slotLabelOf(slot('self_extra')).code, 'EXTRA');
      expect(slotLabelOf(slot('opp_extra')).code, 'EXTRA');
      expect(slotLabelOf(slot('self_grave')).code, 'GRAVE');
      expect(slotLabelOf(slot('opp_grave')).code, 'GRAVE');
      expect(slotLabelOf(slot('self_banish')).code, 'BANISH');
      expect(slotLabelOf(slot('opp_banish')).code, 'BANISH');
      expect(slotLabelOf(slot('self_field')).code, 'FIELD');
      expect(slotLabelOf(slot('opp_field')).code, 'FIELD');
    });

    test('EMZ 两个槽位各自编号', () {
      expect(slotLabelOf(slot('emz_1')).code, 'EMZ1');
      expect(slotLabelOf(slot('emz_2')).code, 'EMZ2');
    });

    test('配色：我方青、对方品红、EMZ 酸绿', () {
      expect(slotLabelOf(slot('self_m_0')).accentArgb, 0xFF22E6FF);
      expect(slotLabelOf(slot('opp_m_0')).accentArgb, 0xFFFF2E88);
      expect(slotLabelOf(slot('emz_1')).accentArgb, 0xFFD7FF3E);
    });
  });
}
