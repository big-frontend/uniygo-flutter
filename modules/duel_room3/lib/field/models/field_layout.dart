/// 3D 决斗场布局数学（纯 Dart，不依赖 flame_3d / GPU，可单测）。
///
/// 世界坐标约定：Y 轴向上，场地在 XZ 平面（y=0 为地砖上表面）；
/// 己方在 +Z（近相机端），对方在 -Z。长度单位：卡宽 = 1.0。
///
/// 几何对齐设计稿 F14「场地透视规范」：5 行 × 7 列世界等宽，
/// 侧区占第 1、7 列，卡位为格内 62% × 90%。相机默认机位由 F14 的
/// 四条硬约束反解（1600×900 画幅、前缘 y=695.6 宽 1180、后缘宽 794，
/// 行深 84.7/97.4/113.3/133.4/159.3 亦即总高 588）：
/// 俯角 63.7°、fovY 61.14°、相机高度 4.697、z=3.194。
///
/// 槽位语义与 duel_room1 的 buildZoneSlotSpecs 逐项一致（32 槽）：
/// 对方 S/T 行（DECK | S/T×5 逆序 | EXTRA）、对方怪兽行（Grave | M×5 逆序
/// | Field）、EMZ+除外行（对方除外 | EMZ1 | EMZ2 | 己方除外）、
/// 己方怪兽行（Field | M×5 | Grave）、己方 S/T 行（EXTRA | S/T×5 | DECK）。
library;

import 'package:vector_math/vector_math.dart';

import 'hand_fan_layout.dart';

/// 卡面表示形式位（与 ocgcore / duelink 的 POS_* 一致，
/// 本地重定义以保持本模块纯 Dart 无 duelink 依赖）。
const int posFaceupAttack = 0x1;
const int posFacedownAttack = 0x2;
const int posFaceupDefense = 0x4;
const int posFacedownDefense = 0x8;
const int posFacedown = 0x2 | 0x8; // duelink POS_FACEDOWN = 攻里|守里 的组合判定

/// 卡区域位（与 ocgcore LOCATION_* 一致）。
const int zoneDeck = 0x01;
const int zoneHand = 0x02;
const int zoneMonster = 0x04;
const int zoneSpellTrap = 0x08;
const int zoneGrave = 0x10;
const int zoneRemoved = 0x20;
const int zoneExtra = 0x40;
const int zoneOverlay = 0x80;

/// 场地魔法区。biz 的 `_normalizeFieldZone` 把它归一到魔陷区 5 号位，
/// 这里保留原值只为在 `CardMoveEvent.fromLocation` 上做同样的归一。
const int zoneField = 0x100;

/// 卡槽角色（决定地砖配色/图标与交互行为）。
enum ZoneRole {
  deck,
  extra,
  grave,
  banish,
  fieldSpell,
  monster,
  spellTrap,
  extraMonster,
}

enum FieldSide { self, opponent }

/// 槽位高亮态（对齐 duel_room1 的 `CardSlotHighlight` 语义）。
enum SlotHighlight { none, selectable, checked, placeTarget }

/// 3D 卡槽静态规格：世界坐标 + 槽位 key + 角色。
class ZoneSlot3D {
  const ZoneSlot3D({
    required this.label,
    required this.center,
    required this.slotKeys,
    required this.role,
    required this.side,
  });

  final String label;

  /// 地砖中心（y=0）。立牌摆放在 center + [standeeBaseOffset]。
  final Vector3 center;

  /// 参与高亮/放置判定的槽位 key（`controller_zone_sequence`；
  /// EMZ 携带双方 controller 两个，见 duel_room1 同名语义）。
  final List<String> slotKeys;
  final ZoneRole role;
  final FieldSide side;

  /// 稳定 id（用于组件查找/高亮映射）：首个 slotKey 或 label。
  String get id => slotKeys.isNotEmpty ? slotKeys.first : label;

  /// 列号 0..6（0/6 为侧区）。
  int get column =>
      ((center.x + (Field3DLayout.cols - 1) / 2) / Field3DLayout.cellW)
          .round()
          .clamp(0, Field3DLayout.cols - 1);

  /// 行号 0..4（0 = 对方魔陷，4 = 我方魔陷）。
  int get row =>
      ((center.z + (Field3DLayout.rows - 1) / 2) / Field3DLayout.cellD)
          .round()
          .clamp(0, Field3DLayout.rows - 1);

  /// 侧区（卡组/额外/墓地/除外/场地卡）：0.84×0.90 格，不走卡位比例。
  bool get isSideZone => switch (role) {
    ZoneRole.deck ||
    ZoneRole.extra ||
    ZoneRole.grave ||
    ZoneRole.banish ||
    ZoneRole.fieldSpell => true,
    ZoneRole.monster || ZoneRole.spellTrap || ZoneRole.extraMonster => false,
  };
}

/// 3D 场地布局常量与槽位构建。
abstract final class Field3DLayout {
  /// 卡宽（世界单位）。卡高 = cardW * 86 / 59（卡面 59×86）。
  static const double cardW = 0.66;
  static const double cardH = cardW * 86 / 59;

  /// 世界等宽网格：7 列 × 5 行，行深/列宽都为 1.0。
  static const int cols = 7;
  static const int rows = 5;
  static const double cellW = 1.0;
  static const double cellD = 1.0;

  /// 场地总尺寸（XZ），与设计稿 1180×588 @1600×900 同比例。
  static const double fieldW = cols * cellW;
  static const double fieldD = rows * cellD;

  /// 设计稿画幅下的换算比例：1 世界单位 = 多少设计像素。
  ///
  /// 设计稿 F14 实测场地前缘 1180px 跨 7 个世界单位。特效类规格常以
  /// 「px」给出（例如送墓抛物线弧高 120px），靠它换成世界单位。
  static const double designPxPerUnit = 1180 / fieldW;

  /// 格内卡位：62% × 90%（设计稿 F14 实测：前排列宽 168.6、卡位宽 104.5；
  /// 行深 159.3、卡位高 143.4）。
  static const double slotW = 0.62 * cellW;
  static const double slotD = 0.90 * cellD;

  /// 侧区（卡组/额外/墓地/除外/场地卡）宽度：84% × 90%。
  ///
  /// 设计稿 F00 实测（y=600 剖面）：侧区面板 x 255~389 = 134px，同一行
  /// 格宽 159.5px → 0.84；深度与卡位一致（0.90）。**侧区比卡位宽**
  /// ——之前按 F14 的示意线误当成与卡位共线（0.62），实机比设计稿窄
  /// 一大截，面板里的标签也因此挤在一起。
  static const double sideW = 0.84 * cellW;

  /// 行中心 Z：对方魔陷 -2、对方怪兽 -1、EMZ 0、我方怪兽 +1、我方魔陷 +2。
  static const double monsterRowZ = 1.0;
  static const double spellTrapRowZ = 2.0;
  static const double emzX = 1.0;

  /// 卡面离地高度（平铺在格子上方，避开地砖面板 y=0.0068 的 z-fighting）。
  ///
  /// 卡牌是**平躺**在格子里的一张薄卡，不是立起来的立牌：根节点就在卡面
  /// 平面上，边框薄板再往下 0.008，所以卡面取 0.03 就有 2 层台阶。
  static const double standeeBaseY = 0.03;

  /// 卡牌厚度（边框薄板的 Y 向尺寸）。
  static const double standeeThickness = 0.012;

  /// 默认相机：设计稿 F00/F14 的梯形比例反推机位（四条约束联立求解，
  /// 残差 <0.001px）：前缘 x 210~1390、y=695.6、后缘 x 404~1196、
  /// 五行行深 84.7/97.4/113.3/133.4/159.3。俯角 63.7°。
  static final Vector3 defaultCameraPosition = Vector3(0, 4.697, 3.194);
  static final Vector3 defaultCameraTarget = Vector3(0, 0, 0.875);

  /// 设计画幅下（1600×900）的透视 fovY。16.5:9 及更窄的画幅直接用这个值，
  /// 更宽的画幅由 [fovYForAspect] 放大场地（见该函数说明）。
  static const double defaultFovY = 61.14;

  // ── 画幅自适应（F00 是 1600×900 的 16:9 画幅，手机是 20:9）──────────

  /// 场地在设计画幅里的竖直占比：前后缘 y=107.5→695.6 @900。
  static const double designFieldHeightFraction = 588.1 / 900;

  /// 设计画幅 16:9 的宽高比（F00 主视觉 / F14 透视规范都按 1600×900 导出）。
  static const double designAspect = 16 / 9;

  /// 视口 aspect（宽/高）→ 场地目标竖直占比。
  ///
  /// **恒等于设计稿的 65.3%，不随画幅变化。** F00/F14 是 1600×900 的
  /// 16:9 画幅，机位、俯角、场地占比都是从这个画幅反解的。更宽的手机
  /// 画幅（20:9 ≈ 2.22）只要保持同一个**竖直**取景，场地在屏幕上的
  /// 上下位置与竖直占比就与设计稿逐像素一致，多出来的宽度只是让两侧
  /// 露出更多竞技场背景（水平视野变大）——这是「每一屏都对上设计稿」
  /// 唯一自洽的做法。
  ///
  /// aspect 参数只为签名稳定保留，返回值与它无关。
  static double fieldHeightFraction(double aspect) => designFieldHeightFraction;

  /// 视口 aspect → 透视 fovY（度）。
  ///
  /// **恒等于 [defaultFovY]。** 曾经按 `(aspect / 16:9)` 把场地等比放大
  /// 到竖直 72% 占地，理由是「按 16:9 装订后真机上场地只占屏宽 43%，
  /// 又小又平」。但真机实测代价是**场地比设计稿高约 8%**，且随 fov 变化
  /// 整体还会轻微漂移——这本身就是「实机与设计稿的差异」。满屏感和忠于
  /// 构图不可兼得，这里选择后者：竖向取景锁定在设计画幅上，宽度交给
  /// 竞技场背景去扩。
  static double fovYForAspect(double aspect) => defaultFovY;

  static double colX(int col) => (col - (cols - 1) / 2) * cellW;

  /// 槽位贴片尺寸。侧区比卡位宽（0.84 vs 0.62 格宽，F00 实测），深度相同。
  static Vector2 slotFootprint(ZoneSlot3D slot) =>
      slot.isSideZone ? Vector2(sideW, slotD) : Vector2(slotW, slotD);

  /// 构建全部 32 个卡槽（[myController] 为己方 controller，0 或 1）。
  static List<ZoneSlot3D> buildSlots(int myController) {
    final self = myController;
    final opp = 1 - self;
    String key(int c, int z, int s) => '${c}_${z}_$s';

    return [
      // ── 对方 S/T 行（z = -spellTrapRowZ）：DECK | S/T5..1 | EXTRA ──
      ZoneSlot3D(
        label: 'opp_deck',
        center: Vector3(colX(0), 0, -spellTrapRowZ),
        slotKeys: const [],
        role: ZoneRole.deck,
        side: FieldSide.opponent,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'opp_st_${4 - i}',
          center: Vector3(colX(1 + i), 0, -spellTrapRowZ),
          slotKeys: [key(opp, zoneSpellTrap, 4 - i)],
          role: ZoneRole.spellTrap,
          side: FieldSide.opponent,
        ),
      ZoneSlot3D(
        label: 'opp_extra',
        center: Vector3(colX(6), 0, -spellTrapRowZ),
        slotKeys: const [],
        role: ZoneRole.extra,
        side: FieldSide.opponent,
      ),
      // ── 对方怪兽行（z = -monsterRowZ）：Grave | M5..1 | Field ──
      ZoneSlot3D(
        label: 'opp_grave',
        center: Vector3(colX(0), 0, -monsterRowZ),
        slotKeys: const [],
        role: ZoneRole.grave,
        side: FieldSide.opponent,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'opp_m_${4 - i}',
          center: Vector3(colX(1 + i), 0, -monsterRowZ),
          slotKeys: [key(opp, zoneMonster, 4 - i)],
          role: ZoneRole.monster,
          side: FieldSide.opponent,
        ),
      ZoneSlot3D(
        label: 'opp_field',
        center: Vector3(colX(6), 0, -monsterRowZ),
        slotKeys: [key(opp, zoneSpellTrap, 5)],
        role: ZoneRole.fieldSpell,
        side: FieldSide.opponent,
      ),
      // ── EMZ + 除外行（z = 0）：对方除外 | EMZ1 | EMZ2 | 己方除外 ──
      ZoneSlot3D(
        label: 'opp_banish',
        center: Vector3(colX(0), 0, 0),
        slotKeys: const [],
        role: ZoneRole.banish,
        side: FieldSide.opponent,
      ),
      ZoneSlot3D(
        label: 'emz_1',
        center: Vector3(-emzX, 0, 0),
        slotKeys: [key(self, zoneMonster, 5), key(opp, zoneMonster, 6)],
        role: ZoneRole.extraMonster,
        side: FieldSide.self,
      ),
      ZoneSlot3D(
        label: 'emz_2',
        center: Vector3(emzX, 0, 0),
        slotKeys: [key(self, zoneMonster, 6), key(opp, zoneMonster, 5)],
        role: ZoneRole.extraMonster,
        side: FieldSide.self,
      ),
      ZoneSlot3D(
        label: 'self_banish',
        center: Vector3(colX(6), 0, 0),
        slotKeys: const [],
        role: ZoneRole.banish,
        side: FieldSide.self,
      ),
      // ── 己方怪兽行（z = +monsterRowZ）：Field | M1..5 | Grave ──
      ZoneSlot3D(
        label: 'self_field',
        center: Vector3(colX(0), 0, monsterRowZ),
        slotKeys: [key(self, zoneSpellTrap, 5)],
        role: ZoneRole.fieldSpell,
        side: FieldSide.self,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'self_m_$i',
          center: Vector3(colX(1 + i), 0, monsterRowZ),
          slotKeys: [key(self, zoneMonster, i)],
          role: ZoneRole.monster,
          side: FieldSide.self,
        ),
      ZoneSlot3D(
        label: 'self_grave',
        center: Vector3(colX(6), 0, monsterRowZ),
        slotKeys: const [],
        role: ZoneRole.grave,
        side: FieldSide.self,
      ),
      // ── 己方 S/T 行（z = +spellTrapRowZ）：EXTRA | S/T1..5 | DECK ──
      ZoneSlot3D(
        label: 'self_extra',
        center: Vector3(colX(0), 0, spellTrapRowZ),
        slotKeys: const [],
        role: ZoneRole.extra,
        side: FieldSide.self,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'self_st_$i',
          center: Vector3(colX(1 + i), 0, spellTrapRowZ),
          slotKeys: [key(self, zoneSpellTrap, i)],
          role: ZoneRole.spellTrap,
          side: FieldSide.self,
        ),
      ZoneSlot3D(
        label: 'self_deck',
        center: Vector3(colX(6), 0, spellTrapRowZ),
        slotKeys: const [],
        role: ZoneRole.deck,
        side: FieldSide.self,
      ),
    ];
  }

  /// 卡牌中心点（地砖中心 + 卡面离地高度）。
  static Vector3 standeeCenter(ZoneSlot3D slot) =>
      Vector3(slot.center.x, standeeBaseY, slot.center.z);

  /// 守备表示的在桌面内旋转角（绕 Y 轴 yaw）。守备表示横置 90°——
  /// 卡牌是平铺的，所以横置就是**在桌面里转 90°**（不是绕卡面法线
  /// roll：平铺卡的法线朝上，roll 只会让它在桌面上继续转，语义重复）。
  ///
  /// **只有怪兽区会横置**：魔陷区/场地魔法区即使是里侧盖放也始终竖放
  /// （实卡规则如此：守备表示只属于怪兽，盖放的魔法/陷阱是正面朝下的
  /// 竖卡）。`isMonsterZone` 由卡槽 role 给出，见 [isMonsterRole]。
  static double standeeYaw(int position, {required bool isMonsterZone}) {
    if (!isMonsterZone) return 0.0;
    final isDefense = position & (posFaceupDefense | posFacedownDefense) != 0;
    return isDefense ? -1.5707963 : 0.0;
  }

  /// 该卡槽是否属于「会横置」的怪兽区（含额外怪兽区 EMZ）。
  ///
  /// 魔陷区、场地魔法区、卡组/额外/墓地/除外都恒为竖放。
  static bool isMonsterRole(ZoneRole role) =>
      role == ZoneRole.monster || role == ZoneRole.extraMonster;

  static bool isFacedown(int position) => position & posFacedown != 0;

  // ── 手牌扇形落点（设计稿 08 行「开场 5 张飞入」）───────────────────

  /// 手牌 HUD 的可用宽度（设计稿按 620 取，与 `hand_bar.dart` 一致）。
  static const double handFanWidth = 620;

  /// 抽牌飞行的基准落点：己方落进底部手牌扇形，对方落进顶部手牌扇形。
  ///
  /// 坐标由默认机位反投影得到（fovY 61.14°、2400×1080 视口）：
  /// - `(0, 0.6, 2.85)` → 屏幕 `(1200, 900)`，正是己方手牌扇形的中心；
  /// - `(0, 0.3, -3.0)` → 屏幕 `(1200, 47)`，对方手牌扇形的中心。
  ///
  /// 早前用的是 `(0, 1.0, 3.4)` / `(0, 1.4, -3.4)`，分别投影到 y=1056 与
  /// y=-153——两端都在画幅外，5 张牌是「飞出屏幕」而不是落进扇形，
  /// 08 行要看的就是扇形被填满的过程，因此贴回手牌区。
  static Vector3 handFanBase({required bool self}) =>
      self ? Vector3(0, 0.6, 2.85) : Vector3(0, 0.3, -3.0);

  /// 第 [index] / 共 [count] 张牌的手牌槽位落点。
  ///
  /// 几何直接复用 [HandFanLayout]（纯 Dart、与 `hand_bar.dart` 同一份）：
  /// 横向 `centerDx` 按 [designPxPerUnit] 换成世界 X，凸弧 `arcLift`
  /// 换成世界 Y（屏上方向 = +Y）。这样 5 张牌会落成一排扇形，
  /// 而不是全叠在同一个点上。
  static Vector3 handFanTarget(int index, int count, {required bool self}) {
    final base = handFanBase(self: self);
    if (count <= 1) return base;
    final fan = HandFanLayout(count: count, maxWidth: handFanWidth);
    final offset = fan.centerAt(index.clamp(0, count - 1));
    return base +
        Vector3(offset.dx / designPxPerUnit, -offset.dy / designPxPerUnit, 0);
  }
}
