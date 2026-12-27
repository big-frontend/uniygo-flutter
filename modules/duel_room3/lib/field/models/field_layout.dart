/// 3D 决斗场布局数学（纯 Dart，不依赖 flame_3d / GPU，可单测）。
///
/// 世界坐标约定：Y 轴向上，场地在 XZ 平面（y=0 为地砖上表面）；
/// 己方在 +Z（近相机端），对方在 -Z。长度单位：卡宽 = 1.0。
///
/// 5 行 × 7 列紧凑网格：横向列距 0.90，纵向行深 1.18。
/// 较高俯视机位保留透视，同时让场地呈纵向细长轮廓。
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

import '../components/hand_fan/hand_fan_geometry.dart';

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
      (center.x / Field3DLayout.cellW + (Field3DLayout.cols - 1) / 2)
          .round()
          .clamp(0, Field3DLayout.cols - 1);

  /// 行号 0..4（0 = 对方魔陷，4 = 我方魔陷）。
  int get row => (center.z / Field3DLayout.cellD + (Field3DLayout.rows - 1) / 2)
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
  static bool symmetricOpponent = false;

  /// 卡宽（世界单位）。卡高 = cardW * 86 / 59（卡面 59×86）。
  static const double cardW = 0.60;
  static const double cardH = cardW * 86 / 59;

  /// 7 列 × 5 行：横向列距 0.90，纵向行深 1.18。
  static const int cols = 7;
  static const int rows = 5;
  static const double cellW = 0.90;
  static const double cellD = 1.18;

  /// 场地总尺寸（XZ）：宽 6.30、纵深 5.90。
  static const double fieldW = cols * cellW;
  static const double fieldD = rows * cellD;

  /// 设计稿画幅下的换算比例：1 世界单位 = 多少设计像素。
  ///
  /// 设计稿 F14 实测场地前缘 1180px 跨 7 个世界单位。特效类规格常以
  /// 「px」给出（例如送墓抛物线弧高 120px），靠它换成世界单位。
  static const double designPxPerUnit = 1180 / fieldW;

  /// 格内卡位：62% × 90%（设计稿 F14 实测：前排列宽 168.6、卡位宽 104.5；
  /// 行深 159.3、卡位高 143.4）。
  static const double slotW = 0.62;
  static const double slotD = 0.90 * cellD;

  /// 侧区（卡组/额外/墓地/除外/场地卡）宽度：84% × 90%。
  ///
  /// 设计稿 F00 实测（y=600 剖面）：侧区面板 x 255~389 = 134px，同一行
  /// 格宽 159.5px → 0.84；深度与卡位一致（0.90）。**侧区比卡位宽**
  /// ——之前按 F14 的示意线误当成与卡位共线（0.62），实机比设计稿窄
  /// 一大截，面板里的标签也因此挤在一起。
  static const double sideW = 0.75;

  /// 行中心 Z：对方魔陷 -2、对方怪兽 -1、EMZ 0、我方怪兽 +1、我方魔陷 +2。
  static const double monsterRowZ = cellD;
  static const double spellTrapRowZ = 2 * cellD;
  static const double emzX = 0.90;

  /// 卡面离地高度（平铺在格子上方，避开地砖面板 y=0.0068 的 z-fighting）。
  ///
  /// 卡牌是**平躺**在格子里的一张薄卡，不是立起来的立牌：根节点就在卡面
  /// 平面上，边框薄板再往下 0.008，所以卡面取 0.03 就有 2 层台阶。
  static const double cardBaseY = 0.03;

  /// 卡牌厚度（边框薄板的 Y 向尺寸）。
  static const double cardThickness = 0.012;

  /// 固定最初的透视机位；场地比例由网格控制，不通过抬高相机调整。
  static final Vector3 defaultCameraPosition = Vector3(0, 4.697, 3.194);
  static final Vector3 defaultCameraTarget = Vector3(0, 0, .875);

  /// 各档共享取景角，放大场地并允许屏幕手牌覆盖场地前后缘。
  static const double defaultFovY = 61.14;

  // ── 画幅自适应（F00 是 1600×900 的 16:9 画幅，手机是 20:9）──────────

  /// 默认相机下 6.30 × 5.90 场地的投影高度占比，宽屏只增加水平视野。
  static const double designFieldHeightFraction = 0.78342;

  static double fieldHeightFraction(double aspect) => designFieldHeightFraction;

  /// 各宽高比使用相同纵向取景角，两侧背景自然延伸。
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

  // 近端整手牌落在相机下沿与平台之间，远端留出卡背上沿与平台的间隙。
  static const handUnit = .0068;
  static const handY = .1;
  static const handStagger = .012;
  static Vector3 handFanBase({required bool self}) =>
      Vector3(0, handY, self ? 3.02 : -3.12);

  static Vector3 handFanTarget(int index, int count, {required bool self}) {
    final base = handFanBase(self: self);
    if (count <= 1) return base;
    final i = index.clamp(0, count - 1);
    final fan = HandFanProfile.table(count, self: self);
    final pose = fan.poseAt(i, count, mirrored: !self);
    return base +
        Vector3(
          (pose.centerX - fan.boxW / 2) * handUnit,
          handStagger * i / (count - 1),
          (pose.top + pose.height / 2 - fan.boxH / 2) * handUnit,
        );
  }
}
