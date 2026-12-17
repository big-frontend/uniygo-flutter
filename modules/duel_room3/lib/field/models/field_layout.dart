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

import 'dart:math' as math;

// 卡面表示形式位直接用 duelink 协议的 POS_*，不在这里重复定义。
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_GRAVE,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE,
        POS_FACEUP_DEFENSE,
        POS_FACEDOWN_DEFENSE,
        POS_FACEDOWN;
import 'package:vector_math/vector_math.dart';

import '../components/hand_fan/hand_fan_layout.dart';

/// 场地魔法区。biz 的 `_normalizeFieldZone` 把它归一到魔陷区 5 号位，
/// 这里保留原值只为在 `CardMoveEvent.fromLocation` 上做同样的归一。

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

  /// 地砖中心（y=0）。立牌摆放在 center + [cardBaseOffset]。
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
  static const double cardBaseY = 0.03;

  /// 卡牌厚度（边框薄板的 Y 向尺寸）。
  static const double cardThickness = 0.012;

  /// 默认相机：设计稿 F00/F14 的梯形比例反推机位（四条约束联立求解，
  /// 残差 <0.001px）：前缘 x 210~1390、y=695.6、后缘 x 404~1196、
  /// 五行行深 84.7/97.4/113.3/133.4/159.3。俯角 63.7°。
  /// 默认机位：按设计稿 F14 的四条硬约束反解出来的值。
  ///
  /// 设计画幅（1600×900）下场地前缘占屏宽 73.75%、竖向占 65.3%。
  /// 曾经为了「填满屏幕」把它沿视线拉近到 86%，结果实机上场地顶到画面
  /// 四边、手牌被裁——设计稿的留白本来就是构图的一部分，这里还原。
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
        slotKeys: [key(opp, CARD_ZONE_DECK, 0)],
        role: ZoneRole.deck,
        side: FieldSide.opponent,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'opp_st_${4 - i}',
          center: Vector3(colX(1 + i), 0, -spellTrapRowZ),
          slotKeys: [key(opp, CARD_ZONE_SZONE, 4 - i)],
          role: ZoneRole.spellTrap,
          side: FieldSide.opponent,
        ),
      ZoneSlot3D(
        label: 'opp_extra',
        center: Vector3(colX(6), 0, -spellTrapRowZ),
        slotKeys: [key(opp, CARD_ZONE_EXTRA, 0)],
        role: ZoneRole.extra,
        side: FieldSide.opponent,
      ),
      // ── 对方怪兽行（z = -monsterRowZ）：Grave | M5..1 | Field ──
      ZoneSlot3D(
        label: 'opp_grave',
        center: Vector3(colX(0), 0, -monsterRowZ),
        slotKeys: [key(opp, CARD_ZONE_GRAVE, 0)],
        role: ZoneRole.grave,
        side: FieldSide.opponent,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'opp_m_${4 - i}',
          center: Vector3(colX(1 + i), 0, -monsterRowZ),
          slotKeys: [key(opp, CARD_ZONE_MZONE, 4 - i)],
          role: ZoneRole.monster,
          side: FieldSide.opponent,
        ),
      ZoneSlot3D(
        label: 'opp_field',
        center: Vector3(colX(6), 0, -monsterRowZ),
        slotKeys: [key(opp, CARD_ZONE_SZONE, 5)],
        role: ZoneRole.fieldSpell,
        side: FieldSide.opponent,
      ),
      // ── EMZ + 除外行（z = 0）：对方除外 | EMZ1 | EMZ2 | 己方除外 ──
      ZoneSlot3D(
        label: 'opp_banish',
        center: Vector3(colX(0), 0, 0),
        slotKeys: [key(opp, CARD_ZONE_REMOVED, 0)],
        role: ZoneRole.banish,
        side: FieldSide.opponent,
      ),
      ZoneSlot3D(
        label: 'emz_1',
        center: Vector3(-emzX, 0, 0),
        slotKeys: [key(self, CARD_ZONE_MZONE, 5), key(opp, CARD_ZONE_MZONE, 6)],
        role: ZoneRole.extraMonster,
        side: FieldSide.self,
      ),
      ZoneSlot3D(
        label: 'emz_2',
        center: Vector3(emzX, 0, 0),
        slotKeys: [key(self, CARD_ZONE_MZONE, 6), key(opp, CARD_ZONE_MZONE, 5)],
        role: ZoneRole.extraMonster,
        side: FieldSide.self,
      ),
      ZoneSlot3D(
        label: 'self_banish',
        center: Vector3(colX(6), 0, 0),
        slotKeys: [key(self, CARD_ZONE_REMOVED, 0)],
        role: ZoneRole.banish,
        side: FieldSide.self,
      ),
      // ── 己方怪兽行（z = +monsterRowZ）：Field | M1..5 | Grave ──
      ZoneSlot3D(
        label: 'self_field',
        center: Vector3(colX(0), 0, monsterRowZ),
        slotKeys: [key(self, CARD_ZONE_SZONE, 5)],
        role: ZoneRole.fieldSpell,
        side: FieldSide.self,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'self_m_$i',
          center: Vector3(colX(1 + i), 0, monsterRowZ),
          slotKeys: [key(self, CARD_ZONE_MZONE, i)],
          role: ZoneRole.monster,
          side: FieldSide.self,
        ),
      ZoneSlot3D(
        label: 'self_grave',
        center: Vector3(colX(6), 0, monsterRowZ),
        slotKeys: [key(self, CARD_ZONE_GRAVE, 0)],
        role: ZoneRole.grave,
        side: FieldSide.self,
      ),
      // ── 己方 S/T 行（z = +spellTrapRowZ）：EXTRA | S/T1..5 | DECK ──
      ZoneSlot3D(
        label: 'self_extra',
        center: Vector3(colX(0), 0, spellTrapRowZ),
        slotKeys: [key(self, CARD_ZONE_EXTRA, 0)],
        role: ZoneRole.extra,
        side: FieldSide.self,
      ),
      for (var i = 0; i < 5; i++)
        ZoneSlot3D(
          label: 'self_st_$i',
          center: Vector3(colX(1 + i), 0, spellTrapRowZ),
          slotKeys: [key(self, CARD_ZONE_SZONE, i)],
          role: ZoneRole.spellTrap,
          side: FieldSide.self,
        ),
      ZoneSlot3D(
        label: 'self_deck',
        center: Vector3(colX(6), 0, spellTrapRowZ),
        slotKeys: [key(self, CARD_ZONE_DECK, 0)],
        role: ZoneRole.deck,
        side: FieldSide.self,
      ),
    ];
  }

  /// 卡牌中心点（地砖中心 + 卡面离地高度）。
  static Vector3 cardCenter(ZoneSlot3D slot) =>
      Vector3(slot.center.x, cardBaseY, slot.center.z);

  /// 守备表示的在桌面内旋转角（绕 Y 轴 yaw）。守备表示横置 90°——
  /// 卡牌是平铺的，所以横置就是**在桌面里转 90°**（不是绕卡面法线
  /// roll：平铺卡的法线朝上，roll 只会让它在桌面上继续转，语义重复）。
  ///
  /// **只有怪兽区会横置**：魔陷区/场地魔法区即使是里侧盖放也始终竖放
  /// （实卡规则如此：守备表示只属于怪兽，盖放的魔法/陷阱是正面朝下的
  /// 竖卡）。`isMonsterZone` 由卡槽 role 给出，见 [isMonsterRole]。
  static double cardYaw(int position, {required bool isMonsterZone}) {
    if (!isMonsterZone) return 0.0;
    final isDefense =
        position & (POS_FACEUP_DEFENSE | POS_FACEDOWN_DEFENSE) != 0;
    return isDefense ? -1.5707963 : 0.0;
  }

  /// 立牌最终 yaw：先叠对方朝向翻转（0 / π），再叠守备横置。
  ///
  /// 场地是「对方 = 我方绕中心旋转 180°」的点对称：位置由 [buildSlots]
  /// 镜像，朝向也要跟着转。即对方同姿态的 yaw = 我方 yaw + π，横置卡的
  /// 横置方向也随之镜像（我方守备 −π/2 → 对方守备 +π/2），从俯视图看是
  /// 一张完整的点对称卡。
  static double orientedCardYaw(
    int position, {
    required bool isMonsterZone,
    required bool faceOpponent,
  }) {
    return (faceOpponent ? math.pi : 0.0) +
        cardYaw(position, isMonsterZone: isMonsterZone);
  }

  /// 该卡槽是否属于「会横置」的怪兽区（含额外怪兽区 EMZ）。
  ///
  /// 魔陷区、场地魔法区、卡组/额外/墓地/除外都恒为竖放。
  static bool isMonsterRole(ZoneRole role) =>
      role == ZoneRole.monster || role == ZoneRole.extraMonster;

  /// 是否守备表示（表侧守备或里侧守备）。
  ///
  /// 拾取包围盒要判断「横置」时**必须用这个**，不能看最终 yaw：对方侧的
  /// 卡还会叠加 180° 朝向翻转（见 `CardComponent.faceOpponent`），攻击表示
  /// 的对方卡 yaw 也是 π，用 yaw 判断会把竖放的卡误判成横置。
  static bool isDefensePosition(int position) =>
      position & (POS_FACEUP_DEFENSE | POS_FACEDOWN_DEFENSE) != 0;

  /// 卡牌在桌面上是否真的横置（守备 90°）。
  ///
  /// 「守备表示」只在怪兽区（含 EMZ）才横置：盖放的魔陷同样是
  /// [POS_FACEDOWN_DEFENSE]，但必须保持竖放（见 [cardYaw]）。拾取包围盒
  /// 判断宽深是否互换时用这个，而不是只看表示形式或最终 yaw。
  static bool isRotatedOnTable(int position, ZoneRole role) =>
      isMonsterRole(role) && isDefensePosition(position);

  static bool isFacedown(int position) => position & POS_FACEDOWN != 0;

  // ── 手牌扇形落点（设计稿 08 行「开场 5 张飞入」）───────────────────

  /// 手牌 HUD 的可用宽度（设计稿按 620 取，与
  /// `components/hand_fan/hand_fan_geometry.dart` 的 `maxWidth` 一致）。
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
  static Vector3 handFanBase({required bool self}) => self
      ? Vector3(0, _handY, fieldD / 2 + 0.25)
      : Vector3(0, _handY, -fieldD / 2 - 0.25);

  /// 手牌平铺后的高度（世界 Y）：与 Duel3DGame 里的 handY 保持一致。
  static const double _handY = 0.10;

  /// 第 [index] / 共 [count] 张牌的手牌槽位落点。
  ///
  /// 几何直接复用 [HandFanLayout]（纯 Dart、与 3D 手牌扇形同一份参数）：
  /// 横向 `centerDx` 按 [designPxPerUnit] 换成世界 X，凸弧 `arcLift`
  /// 换成世界 Y（屏上方向 = +Y）。这样 5 张牌会落成一排扇形，而不是
  /// 全叠在同一个点上；对方侧传 `mirrored: true`，下标 0 落最右。
  static Vector3 handFanTarget(int index, int count, {required bool self}) {
    final base = handFanBase(self: self);
    if (count <= 1) return base;
    final fan = HandFanLayout(
      count: count,
      maxWidth: handFanWidth,
      mirrored: !self,
    );
    final offset = fan.centerAt(index.clamp(0, count - 1));
    // 手牌是平铺的：扇形的"上"方向对应世界 -Z（远离相机），所以纵向凸弧
    // 要落到 Z 上，而不是 Y（Y 只剩统一的抬高量）。
    return base +
        Vector3(offset.dx / designPxPerUnit, 0, offset.dy / designPxPerUnit);
  }
}
