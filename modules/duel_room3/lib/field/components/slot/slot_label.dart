import '../../models/field_layout.dart';

/// 卡槽中心印在场地垫上的简短标识（玩家向，正式版常驻）。
///
/// 只保留最省空间的短码：`M1..M5`（怪兽区）、`ST1..ST5`（魔陷区）、
/// `DECK` / `EXTRA` / `GRAVE` / `BANISH` / `FIELD`、`EMZ1` / `EMZ2`。
/// 标识是**贴地**的，远低于卡牌底面，放卡后会被卡图自然盖住。
class SlotLabel {
  const SlotLabel({required this.code, required this.accentArgb});

  /// 短码，如 `M1`、`ST2`、`DECK`。
  final String code;

  /// 强调色（ARGB int）：我方青、对方绯红、EMZ 金色。
  final int accentArgb;
}

/// 我方强调色（与 `CyberPalette.cyan` 同值，此处用 int 保持纯 Dart）。
const int _selfAccent = 0xFF64EAFF;

/// 对方强调色（与 `CyberPalette.fieldRowOppSt` 同值）。
const int _oppAccent = 0xFFFF6688;

/// 额外怪兽区强调色（与 `CyberPalette.fieldRowEmz` 同值）。
const int _emzAccent = 0xFFFFD78D;

/// 卡槽 → 场地垫标识。
///
/// 编号语义与场地一致：我方从屏幕左到右 `M1..M5`，对方是点对称的
/// `M5..M1`（见 [Field3DLayout.buildSlots]）。EMZ 双方共用，只按左右编号。
SlotLabel slotLabelOf(ZoneSlot3D slot) {
  final self = slot.side == FieldSide.self;
  final accent = self ? _selfAccent : _oppAccent;

  return switch (slot.role) {
    ZoneRole.monster => SlotLabel(
      code: 'M${_zoneNumber(slot.label)}',
      accentArgb: accent,
    ),
    ZoneRole.spellTrap => SlotLabel(
      code: 'ST${_zoneNumber(slot.label)}',
      accentArgb: accent,
    ),
    ZoneRole.extraMonster => SlotLabel(
      // EMZ 的 label 是 `emz_1` / `emz_2`，后缀直接就是槽号。
      code: 'EMZ${slot.label.endsWith('_2') ? 2 : 1}',
      accentArgb: _emzAccent,
    ),
    ZoneRole.deck => SlotLabel(code: 'DECK', accentArgb: accent),
    ZoneRole.extra => SlotLabel(code: 'EXTRA', accentArgb: accent),
    ZoneRole.grave => SlotLabel(code: 'GRAVE', accentArgb: accent),
    ZoneRole.banish => SlotLabel(code: 'BANISH', accentArgb: accent),
    ZoneRole.fieldSpell => SlotLabel(code: 'FIELD', accentArgb: accent),
  };
}

/// 从槽位 label 末段解析卡槽号（`self_m_0` → 1、`opp_st_4` → 5）。
///
/// `buildSlots` 里对方行的编号本身就是逆序的（`opp_m_4` 在最左），
/// 所以这里只需要「后缀 + 1」，不要再按 side 翻转。
int _zoneNumber(String label) {
  final i = label.lastIndexOf('_');
  if (i < 0) return 0;
  final n = int.tryParse(label.substring(i + 1)) ?? 0;
  return n + 1;
}
