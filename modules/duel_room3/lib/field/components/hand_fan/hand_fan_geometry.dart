import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

/// 手牌扇形的设计规格 + 位姿计算（纯 Dart，可单测）。
///
/// 设计稿里**两侧扇形是两个不同尺寸的组件**（对手在远端、卡背更小）：
///
/// | | 己方 `601:1324` C/HandFan/Front | 对方 `597:4462` C/HandFan/Back |
/// |---|---|---|
/// | 实例盒 | 360 × 240 @ (590.56, 695.18) | 300 × 176.47 @ (650, −33.5) |
/// | 卡面 | 88 × 118 | 62.21 × 78.09 |
/// | 卡心间距 | 52 | 37.059 |
/// | 中心卡顶（距盒顶） | 40 | 34.941 |
/// | 每偏离 1 张下沉 | 15.4 | 5.735 |
///
/// 两侧共同的规律：5 张总张角 **36°**（步进 9°）、卡心随 |偏离中心| **线性
/// 下沉**（凸弧：中间最高、两端最低）、**左压右**（下标小的画在上面）。
///
/// 早期实现把对方卡背的 62×78 / 300 盒同时用给了己方，导致己方手牌只有
/// 设计稿的 70% 大；己方的正确规格是 88×118 / 360×240。
class HandFanProfile {
  const HandFanProfile({
    required this.cardW,
    required this.cardH,
    required this.stepAngleDeg,
    required this.centerGap,
    required this.minGap,
    required this.dropPerStep,
    required this.boxW,
    required this.boxH,
    required this.arcTop,
    required this.boxOverhang,
    this.designedHalfCount = 2,
    this.dropExp = 1,
    this.radial = false,
  });

  /// 牌桌、投影模式和飞牌落点共用。固定扇面外包宽度，牌多时只收间距。
  static HandFanProfile table(int count, {required bool self}) {
    final half = (count - 1) / 2;
    final bend = half > 0 ? (self ? 8.0 : -8.0) : 0.0;
    return HandFanProfile(
      cardW: 125 * 59 / 86,
      cardH: 125,
      stepAngleDeg: half > 0 ? (self ? -6 : 10) / half : 0,
      centerGap: self ? 87 : 58,
      minGap: 0,
      dropPerStep: half > 0 ? bend / (half * half) : 0,
      designedHalfCount: math.max(1, half),
      dropExp: 2,
      boxW: self
          ? math.min(900, math.max(470, count * 68 + 20)).toDouble()
          : 420,
      boxH: 125,
      arcTop: -bend,
      boxOverhang: 0,
    );
  }

  /// 己方正面手牌的**统一基准**（设计稿 `648:253`「C/HandFan/Front · 6 张」）。
  ///
  /// 卡面 89×125、卡心间距 54.4、实例盒 396.47×160.14、二次弧下沉
  /// （最外张总下沉 20.6，中间两张几乎不动）；6 张时步进 7.5°、
  /// 总张角 37.5°，与设计稿一致。
  ///
  /// 设计稿另有一版 5 张的 `601:1324`（88×118、每步线性下沉 15.4），
  /// 弧度比这版深得多。两版并存会让 5 张和 6 张看起来是两把不同的扇子，
  /// 所以**所有张数统一用这一套基准**，只按张数换步进/间距/下沉系数。
  static const HandFanProfile selfBase = HandFanProfile(
    cardW: 89,
    cardH: 125,
    stepAngleDeg: 7.5,
    centerGap: 54.4,
    minGap: 26,
    dropPerStep: 3.3,
    boxW: 396.47,
    boxH: 160.14,
    arcTop: 2.4,
    boxOverhang: -4,
    designedHalfCount: 2.5,
    dropExp: 2,
  );

  /// 对方卡背手牌（设计稿 `597:4462`）。
  ///
  /// 盒顶比画布顶边高 33.5：卡背顶端 y≈1.4，几乎贴住画面上沿。
  static const HandFanProfile oppSide = HandFanProfile(
    cardW: 62.21,
    cardH: 78.09,
    stepAngleDeg: 9,
    centerGap: 37.059,
    minGap: 26,
    dropPerStep: 5.735,
    boxW: 300,
    boxH: 176.47,
    arcTop: 34.941,
    boxOverhang: 33.5,
  );

  /// 己方扇形的恒定总张角（设计稿 `648:253`：6 张 × 5 步 × 7.5° = 37.5°）。
  static const double selfSpanAngleDeg = 37.5;

  /// 对方扇形的恒定总张角（设计稿 `597:4462`：5 张 × 4 步 × 9° = 36°）。
  static const double oppSpanAngleDeg = 36;

  /// 卡面尺寸（设计 px）。
  final double cardW;
  final double cardH;

  /// 相邻卡夹角（度）。
  final double stepAngleDeg;

  /// 相邻卡心的水平间距（设计 px）。
  final double centerGap;

  /// 卡数过多时允许压缩到的最小卡心间距。
  final double minGap;

  /// 每偏离中心 1 张，卡顶下沉的设计 px（凸弧）。
  final double dropPerStep;

  /// 实例盒尺寸（设计 px）。
  final double boxW;
  final double boxH;

  /// 中心卡顶到盒顶的距离（设计 px）。
  ///
  /// 对应 `poseAt(...).top` 的基线：偏离中心的卡在这个值上继续下沉。
  final double arcTop;

  /// 盒超出画布对应边（己方=底、对方=顶）的距离（设计 px）。
  ///
  /// 可以为负：6 张那版的盒底其实落在画布内（-4.66），因为盒子是紧的。
  final double boxOverhang;

  /// 下沉曲线的指数：1 = 线性（5 张版实测 15.4/步），2 = 二次弧（6 张版
  /// 实测 3.2 → 9.1 → 23.8，中间张只下沉一点点，两侧才明显下沉）。
  final double dropExp;

  /// 放射扇形：卡心落在半径 R 的圆弧上、绕扇心（卡下方）旋转，
  /// 而不是「横排 + 各自小角度」。实机观感即一手牌真正被摊开的样子。
  final bool radial;

  /// 本规格是按多少张画的「半张数」（5 张 → 2，6 张 → 2.5）。
  ///
  /// 决定 [dropPerStep] 适用的最大偏离步数：牌再多时按比例收小每步下沉，
  /// 否则最外侧卡会掉出画布。
  final double designedHalfCount;

  /// 卡面高宽比（贴图烘焙用）。
  double get aspect => cardH / cardW;

  /// 给定张数的总张角（度）：5 张 → 36°。
  double spanAngleDeg(int count) => count <= 1 ? 0 : stepAngleDeg * (count - 1);

  /// 选中 / 勾选卡的额外上浮（设计 px）。
  static const double activeLift = 18;

  /// 展开规格：卡心间距 = 卡宽 + 6（相邻卡留 6 设计 px 缝，互不遮挡内容）。
  ///
  /// 设计稿 648:253 的间距只有 54.4（卡宽 89），5 张时相邻卡叠掉 34px——
  /// 叠出来像扇子，但每张卡的效果文字会被右边那张盖住。这里给一份「展开」
  /// 规格：卡面尺寸、弧线、下沉量都不变，只把间距放宽到不遮字。
  static HandFanProfile selfSpread(int count) {
    final n = count < 1 ? 1 : count;
    final half = (n - 1) / 2;
    final coeff = half <= 0 ? 0.0 : 20.6 / (half * half);
    return HandFanProfile(
      cardW: selfBase.cardW,
      cardH: selfBase.cardH,
      // 张角 12°/张：5 张总张角 48°，圆弧下沉明显，和设计稿的扇形轮廓一致。
      stepAngleDeg: 12,
      centerGap: selfBase.cardW + 6,
      minGap: 72,
      dropPerStep: coeff,
      // 盒宽放宽到约一屏（1600 设计 px）：十几张以内都能按自然间距铺开。
      boxW: 1600,
      boxH: selfBase.boxH,
      arcTop: selfBase.arcTop,
      boxOverhang: selfBase.boxOverhang,
      designedHalfCount: half <= 0 ? 1 : half,
      dropExp: 2,
      radial: true,
    );
  }

  /// 放射扇形最外张允许的下沉量（设计 px）：牌多时按它收紧半径。
  static const double maxRadialDrop = 60;

  /// 扇形重排时长（设计稿《03 动效时间轴》第 09 行）。
  static const Duration rearrangeDuration = Duration(milliseconds: 320);

  /// [count] 张牌时的实际卡心间距：宽裕时按 [centerGap] 自然铺开，
  /// 超出盒宽后压缩到 [minGap]，保证整排居中且不横向弹动。
  double gapFor(int count) {
    if (count <= 1) return centerGap;
    final fit = (boxW - cardW) / (count - 1);
    return fit.clamp(minGap, centerGap).toDouble();
  }

  /// 每偏离 1 张的下沉量。
  ///
  /// 设计稿只画了 5 张（下沉 ±2 步）。真实手牌可能 6~10 张，若继续按
  /// [dropPerStep] 线性下沉，最外侧卡会掉出画布。这里把总下沉量**锁在
  /// 5 张时的幅度**（2 步），牌越多每步越小——扇形始终落在实例盒里。
  double _dropStepFor(int count) {
    final maxOff = (count - 1) / 2;
    if (maxOff <= designedHalfCount) return dropPerStep;
    final ratio = designedHalfCount / maxOff;
    return dropPerStep * math.pow(ratio, dropExp).toDouble();
  }

  /// 按**张数**给出扇形规格：任意张数都是同一把扇子。
  ///
  /// 设计稿只有 5 张（36°、间距 52、盒 360）与 6 张（37.5°、间距 54.4、
  /// 盒 396.47）两版，共同规律是**总张角恒定**，张数只决定把这几度怎么分：
  ///
  /// - 步进 = 总张角 / (n − 1)（己方 37.5°、对方 36°），1 张不转、
  ///   2 张开满、10 张仍是同一把扇形，不会「牌一多就摊平或炸开」；
  /// - 卡心间距按各自盒宽压缩，牌越多叠得越紧（下限 [minGap]）；
  /// - 己方最外张总下沉恒定 20.6（648:253 实测），走二次曲线；
  ///   对方沿用 597:4462 的线性下沉，总幅度锁在 5 张时不变。
  static HandFanProfile forCount(int count, {bool self = true}) {
    final base = self ? selfBase : oppSide;
    final n = count < 1 ? 1 : count;
    final maxOff = (n - 1) / 2;
    final span = self ? selfSpanAngleDeg : oppSpanAngleDeg;
    final step = n <= 1 ? 0.0 : span / (n - 1);
    final gap = n <= 1
        ? base.centerGap
        : ((base.boxW - base.cardW) / (n - 1))
              .clamp(base.minGap, base.centerGap)
              .toDouble();
    if (!self) {
      // 对方只露卡背：卡面/盒/线性下沉规格恒用 597:4462，只换角度与间距。
      return HandFanProfile(
        cardW: base.cardW,
        cardH: base.cardH,
        stepAngleDeg: step,
        centerGap: gap,
        minGap: base.minGap,
        dropPerStep: base.dropPerStep,
        boxW: base.boxW,
        boxH: base.boxH,
        arcTop: base.arcTop,
        boxOverhang: base.boxOverhang,
        designedHalfCount: base.designedHalfCount,
        dropExp: base.dropExp,
      );
    }
    // 648:253 的二次弧：最外张恒定下沉 20.6，中间两张几乎不动。
    const dropOuter = 20.6;
    final coeff = maxOff <= 0 ? 0.0 : dropOuter / (maxOff * maxOff);
    return HandFanProfile(
      cardW: base.cardW,
      cardH: base.cardH,
      stepAngleDeg: step,
      centerGap: gap,
      minGap: base.minGap,
      dropPerStep: coeff,
      boxW: base.boxW,
      boxH: base.boxH,
      arcTop: base.arcTop,
      boxOverhang: base.boxOverhang,
      designedHalfCount: maxOff <= 0 ? 1 : maxOff,
      dropExp: 2,
    );
  }

  /// 单张卡位姿（设计 px，相对实例盒）。
  ///
  /// [mirrored] 为对方手牌栏：下标 0 落在最右，与己方互为镜像。
  HandFanPose poseAt(
    int index,
    int count, {
    bool lifted = false,
    bool mirrored = false,
  }) {
    final half = (count - 1) / 2;
    final off = (index - half) * (mirrored ? -1 : 1);
    final gap = gapFor(count);
    if (radial) {
      // 放射扇形：卡心落在半径 R 的圆弧上，卡绕扇心（卡下方的圆心）旋转。
      // 相邻卡心沿弧长 ≈ gap，所以「不遮字」和「成扇」可以同时成立。
      final stepRad = stepAngleDeg * math.pi / 180;
      final thetaMax = half * stepRad;
      var radius = stepRad.abs() < 1e-9 ? 0.0 : gap / stepRad;
      // 外侧下沉量封顶：牌多时收紧半径，最外张不会掉出画面。
      if (thetaMax > 1e-6) {
        radius = math.min(
          radius,
          HandFanProfile.maxRadialDrop / (1 - math.cos(thetaMax)),
        );
      }
      final theta = off * stepRad;
      return HandFanPose(
        centerX: boxW / 2 + radius * math.sin(theta),
        top:
            arcTop + radius * (1 - math.cos(theta)) - (lifted ? activeLift : 0),
        // 卡面法向要指向扇心：扇心在卡下方，左端（off<0）的卡必须**逆时针**
        // 转、右端顺时针，看起来才是「向两边摊开」。绕 Z 的正角在屏幕上
        // 是逆时针，所以这里取 -theta。
        angle: -theta,
        width: cardW,
        height: cardH,
      );
    }
    // 圆弧**向上**：中间那张顶边最高（drop = 0），越往两侧 drop 越大、
    // 顶边越低，卡心沿一条以盒底为圆心的凸弧排开。
    final drop = math.pow(off.abs(), dropExp).toDouble() * _dropStepFor(count);
    return HandFanPose(
      centerX: boxW / 2 + off * gap,
      top: arcTop + drop - (lifted ? activeLift : 0),
      angle: off * stepAngleDeg * math.pi / 180,
      width: cardW,
      height: cardH,
    );
  }

  /// 绘制顺序：由右往左（下标大的先画），左端 card1 最后画、压在最上层。
  ///
  /// 镜像侧（对方）反过来：下标 0 在最右，也压在最上层。
  List<int> stackOrder(int n, {bool mirrored = false}) => mirrored
      ? List<int>.generate(n, (i) => i)
      : List<int>.generate(n, (i) => n - 1 - i);
}

/// 单张卡的位姿（设计 px，相对实例盒的左上角）。
class HandFanPose {
  const HandFanPose({
    required this.centerX,
    required this.top,
    required this.angle,
    required this.width,
    required this.height,
  });

  /// 卡心 x（相对盒左边）。
  final double centerX;

  /// 卡顶边 y（相对盒顶边）。
  final double top;

  /// 旋转角（弧度，绕卡心）。
  final double angle;

  final double width;
  final double height;

  /// 卡心相对盒中心的偏移（世界换算前）。
  Vector2 get centerOffsetFromBox => Vector2(centerX, top + height / 2);

  static HandFanPose lerp(HandFanPose a, HandFanPose b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    return HandFanPose(
      centerX: a.centerX + (b.centerX - a.centerX) * t,
      top: a.top + (b.top - a.top) * t,
      angle: a.angle + (b.angle - a.angle) * t,
      width: a.width + (b.width - a.width) * t,
      height: a.height + (b.height - a.height) * t,
    );
  }
}

/// 3D 手牌扇形的「深度错层 + 透视补偿」纯几何（无 Flutter 依赖，可单测）。
///
/// flame_3d 把所有待绘制对象按到相机的距离从远到近排序，priority 与加入
/// 顺序都不参与——扇形天然中间最高、中间那张永远最近，结果总是「中间压
/// 两边」，与设计稿的「右压左」相反。
///
/// 卡面局部 +Z 指向相机，所以让第 i 张卡沿 +Z 错开深度：下标越大越近。
/// 前移 [at]：下标越大越近、越晚绘制，层序就是右压左。
///
/// 透视下更近的卡会变大、位置外扩：屏幕尺寸 ∝ 世界尺寸 / (d − dz)。
/// 把位置与尺寸同时乘 [scale] = (d − dz) / d 后，
/// `scale / (d − dz) = 1 / d`，与 dz = 0 时完全一致——屏幕上只改层序，
/// 位姿一点不变。
///
/// 早期实现把卡放到 `z = −dz`（变远）却仍按「变近」补偿，于是下标越大
/// 屏幕尺寸越小、卡心越往中间收，扇形被压成斜向堆叠（5 张时最后一张
/// 只剩约 6 成大小）。[at] 与 [scale] 必须同向使用。
///
/// 还有一层容易漏：组件（整个手牌盒）本身也位于 HUD 平面的 `(fx, fy)`，
/// 屏幕位置 ∝ `(fx + dx) / (d − dz)`。只把「卡相对扇心的偏移」dx 乘 k、
/// 父位置 fx/fy 却留在原深度，透视就会把后面的卡越推越偏离画面中心——
/// 手牌盒在画面底部（fy 为大负值）时，实机表现为整排向右下阶梯下沉、
/// 末几张被裁出屏幕。[localOffset] 把父位置一并补偿进去。
abstract final class HandFanDepth {
  /// HUD 平面到相机的距离（世界单位，与 `HudSpace.hudDistance` 同值）。
  static const double hudDistance = 2.2;

  /// 整排卡沿视线的总深度跨度（世界单位）。
  ///
  /// 固定总跨度、按张数均分，而不是「每张累加固定值」：牌多到十几张也
  /// 不会把最后一张推到相机附近（补偿系数趋近 0、透视剧烈甚至穿裁剪面）。
  static const double span = 0.6;

  /// 第 [index] 张卡沿 +Z（朝相机）的位移，下标越大越靠近相机。
  static double at(int index, int count) {
    if (count <= 1 || index <= 0) return 0;
    final last = count - 1;
    final i = index > last ? last : index;
    return span * i / last;
  }

  /// 该卡的位置 / 尺寸透视补偿系数。
  static double scale(int index, int count) =>
      (hudDistance - at(index, count)) / hudDistance;

  /// 该卡在屏幕上的尺寸系数（不含设计尺寸与 wpp）。
  ///
  /// 对所有下标恒等于 `1 / hudDistance`，即深度错层不改变屏幕位姿；
  /// 单测用它锁住「z 与补偿必须同向」这个约定。
  static double screenFactor(int index, int count) =>
      scale(index, count) / (hudDistance - at(index, count));

  /// 卡在组件局部空间里的坐标（含父组件位置的透视补偿）。
  ///
  /// [designOffset] 是卡心相对扇心的设计偏移（世界单位），[parentOffset]
  /// 是组件自身在 HUD 平面上的位置。要让卡在 z = [at] 处仍落在
  /// `(parentOffset + designOffset) / d` 的屏幕位置，整条视线都要按 k
  /// 缩放：世界坐标应为 `(parentOffset + designOffset) * k`，减去父位置
  /// 后即本函数的结果。
  static double localOffset(
    double designOffset,
    int index,
    int count, {
    required double parentOffset,
  }) {
    final k = scale(index, count);
    return designOffset * k + parentOffset * (k - 1);
  }

  /// 该卡最终的屏幕位置系数，应恒等于 `(parentOffset + designOffset) / d`。
  static double screenPositionFactor(
    int index,
    int count, {
    required double parentOffset,
    required double designOffset,
  }) {
    final world =
        parentOffset +
        localOffset(designOffset, index, count, parentOffset: parentOffset);
    return world / (hudDistance - at(index, count));
  }
}
