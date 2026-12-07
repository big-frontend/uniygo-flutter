import 'dart:math' as math;

/// 手牌扇形（凸弧）排布的纯几何计算。
///
/// 设计稿《03 动效时间轴》第 09 行「手牌扇形重排 320ms」的几何来源：
/// 手牌数量变化（抽牌 / 出牌 / 弃牌 / 切洗）时，卡片按本文件的几何
/// 目标位置滑动 320ms，因此这里只描述「最终排布」，不含时间维度。
///
/// 排布规则：
/// - 卡片绕各自卡心旋转，呈放射状扇形；中心卡略微升起（凸弧）；
/// - 手牌数不超出可用宽度时按自然间距 [baseSpacing] 铺开；
/// - 超出后压缩卡心间距（不低于 [minSpacing]），不再横向滚动。
///
/// [mirrored] 为对方手牌栏：下标 0 落在最右、递增向左，与己方互为镜像。
///
/// 刻意只依赖 `dart:math`：不引入 `dart:ui`（[Offset] / [Size]），
/// 这样本文件可在纯 Dart VM 上单测，也方便被非 Flutter 层复用。
class HandFanLayout {
  /// 卡尺寸（与场上卡槽同规格）。
  static const double cardWidth = 64;
  static const double cardHeight = 90;

  /// 自然卡心间距（卡宽 64 + 间隙 8）。
  static const double baseSpacing = 72;

  /// 压缩后的最小卡心间距。
  static const double minSpacing = 24;

  /// 凸弧中心升起的最大高度。
  static const double arcLift = 10;

  /// 每张卡的放射旋转步长（弧度）。
  static const double rotationStep = 0.10;

  /// 手牌数量。
  final int count;

  /// 排布可用的最大宽度（设计稿按 620 的固定宽度取）。
  final double maxWidth;

  /// 是否镜像（对方手牌栏）：下标 0 落在最右，递增向左。
  final bool mirrored;

  const HandFanLayout({
    required this.count,
    required this.maxWidth,
    this.mirrored = false,
  });

  /// 镜像方向系数：我方 +1（左→右），对方 -1（右→左）。
  double get _direction => mirrored ? -1.0 : 1.0;

  /// 中心卡下标（偶数张时落在偏左的半张上）。
  double get centerIndex => (count - 1) / 2;

  /// 卡心间距：自然铺开或按可用宽度压缩（不低于 [minSpacing]）。
  double get spacing {
    if (count <= 1) return baseSpacing;
    final compressed = (maxWidth - cardWidth) / (count - 1);
    return compressed.clamp(minSpacing, baseSpacing).toDouble();
  }

  /// 第 [index] 张卡的卡心相对扇形中心的水平偏移。
  double centerDx(int index) => _direction * (index - centerIndex) * spacing;

  /// 凸弧升起高度：中心最高（[arcLift]），向两侧递减至 0。
  double arcLiftAt(int index) {
    final rel = (index - centerIndex).abs();
    final maxAbs = math.max(centerIndex, 1.0);
    final factor = (1.0 - rel / maxAbs).clamp(0.0, 1.0);
    return factor * arcLift;
  }

  /// 放射旋转角：左侧负（逆时针）、右侧正（顺时针）；镜像时取反。
  double angleAt(int index) =>
      _direction * (index - centerIndex) * rotationStep;

  /// 扇形整体宽度（首张到末张卡心的距离 + 一张卡宽）。
  double get totalWidth => count <= 0 ? 0 : (count - 1) * spacing + cardWidth;

  /// 以「可用宽度中心」为原点的卡片左边距。
  ///
  /// 调用方把它喂给 `Positioned(left: ...)`；因为外层容器宽度固定为
  /// [maxWidth]，卡数变化时整排不会横向弹动，只有卡自身滑动。
  double leftOf(int index) => maxWidth / 2 + centerDx(index) - cardWidth / 2;

  /// 第 [index] 张卡的卡心相对扇形锚点的偏移（凸弧向屏上方，y 为负）。
  FanOffset centerAt(int index) =>
      FanOffset(centerDx(index), -arcLiftAt(index));
}

/// 极简二维偏移量，替代 `dart:ui` 的 `Offset`，保持本文件纯 Dart。
class FanOffset {
  const FanOffset(this.dx, this.dy);

  final double dx;
  final double dy;

  FanOffset operator +(FanOffset other) =>
      FanOffset(dx + other.dx, dy + other.dy);

  FanOffset operator -(FanOffset other) =>
      FanOffset(dx - other.dx, dy - other.dy);

  @override
  String toString() => 'FanOffset($dx, $dy)';
}
