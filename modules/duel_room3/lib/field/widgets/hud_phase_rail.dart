import 'package:flutter/material.dart';
import '../models/hud_phase.dart';
import '../models/phase_rail_geometry.dart';

// ───────────────────────── 右侧阶段导轨 ─────────────────────────

/// 右侧竖排阶段导轨（设计稿 F00 的 `597:4461` 实例）。
///
/// 设计稿是一块**有 3D 厚度**的梯形面板：正面梯形，左缘一条亮青竖条
/// （受光面），右缘一条近黑竖条（背光面），底边再压一道黑色投影。
/// 早期实现只有正面 + 一条发亮的左线，实机上像一张纸片。
///
/// 阶段切换时高亮带**滑移**到新行（不是瞬切）：行高本身是透视递增的
/// （54.42/58.86/63.84/69.51/75.95/83.33），所以上下边分别按行边界插值，
/// 过渡中带子始终贴合当前所在行的实际高度。时长 320ms，与 F03 阶段横幅的
/// `in 300ms` 同档，两者一起看像同一次转场。
class HudPhaseRail extends StatefulWidget {
  const HudPhaseRail({
    super.key,
    required this.s,
    required this.turn,
    required this.turnSide,
    required this.phase,
  });

  final double s;
  final int turn;
  final String turnSide;
  final HudPhase phase;

  /// 高亮带滑移时长。320ms 与 F03 阶段横幅的 `in 300ms` 同档，
  /// 两处一起动看起来是同一次转场，而不是两个独立动画。
  static const Duration slideDuration = Duration(milliseconds: 320);

  @override
  State<HudPhaseRail> createState() => HudPhaseRailState();
}

class HudPhaseRailState extends State<HudPhaseRail>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  /// 高亮带上下边（设计稿单位，未乘 `s`）。行高是透视递增的，所以上下边
  /// 必须各自插值——只插值索引的话，带子经过 70/80 高那几行时会突然变高。
  late double _fromTop, _fromBottom, _toTop, _toBottom;

  @override
  void initState() {
    super.initState();
    final i = widget.phase.index;
    _fromTop = _toTop = PhaseRailGeometry.bounds[i];
    _fromBottom = _toBottom = PhaseRailGeometry.bounds[i + 1];
    _ctrl = AnimationController(
      vsync: this,
      duration: HudPhaseRail.slideDuration,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant HudPhaseRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase == widget.phase) return;
    // 从「当前渲染位置」起滑：连点切阶段时不会先跳回上一行再出发。
    final t = Curves.easeInOutCubic.transform(_ctrl.value);
    _fromTop = _fromTop + (_toTop - _fromTop) * t;
    _fromBottom = _fromBottom + (_toBottom - _fromBottom) * t;
    final i = widget.phase.index;
    _toTop = PhaseRailGeometry.bounds[i];
    _toBottom = PhaseRailGeometry.bounds[i + 1];
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final phase = widget.phase;
    final turn = widget.turn;
    final turnSide = widget.turnSide;
    final phases = HudPhase.values;
    final bounds = PhaseRailGeometry.bounds;
    // 缩放后的行边界只依赖 s，在 build 里算一次；下面 AnimatedBuilder 的
    // 闭包会逐帧重跑，白搭 60 次/秒的列表分配。
    final rowBounds = [for (final b in bounds) b * s];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final t = Curves.easeInOutCubic.transform(_ctrl.value);
              return CustomPaint(
                painter: HudRailPainter(
                  s: s,
                  totalH: PhaseRailGeometry.panelH * s,
                  topL: PhaseRailGeometry.topL * s,
                  topR: PhaseRailGeometry.topR * s,
                  botL: PhaseRailGeometry.botL * s,
                  botR: PhaseRailGeometry.botR * s,
                  bandTop: _fromTop + (_toTop - _fromTop) * t,
                  bandBottom: _fromBottom + (_toBottom - _fromBottom) * t,
                  rowBounds: rowBounds,
                ),
              );
            },
          ),
        ),
        // 表头：设计稿 `597:3958` / `597:3959` 都是 100 宽的居中文本框 @ x=50。
        Positioned(
          left: 50 * s,
          top: 22 * s,
          width: 100 * s,
          child: Text(
            'TURN ${turn.toString().padLeft(2, '0')}',
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11 * s,
              height: 1.2,
              // 设计稿实测 (34,230,255)，与调色板主强调同色。
              color: const Color(0xFF22E6FF),
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              letterSpacing: 1 * s,
            ),
          ),
        ),
        Positioned(
          left: 50 * s,
          top: 37 * s,
          width: 100 * s,
          child: Text(
            '$turnSide · ${phase.fullLabel}',
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(
              fontSize: 9 * s,
              height: 1.2,
              color: const Color(0xFF8FB3C4),
            ),
          ),
        ),
        // 6 行阶段字：跟着斜边走，居中在梯形里。
        for (var i = 0; i < phases.length; i++)
          _rowLabel(
            s: s,
            top: bounds[i],
            height: PhaseRailGeometry.rowHeights[i],
            code: phases[i].code,
            label: phases[i].label,
            active: i == phase.index,
            passed: i < phase.index,
          ),
      ],
    );
  }

  Widget _rowLabel({
    required double s,
    required double top,
    required double height,
    required String code,
    required String label,
    required bool active,
    required bool passed,
  }) {
    final cy = top + height / 2;
    final cx =
        (PhaseRailGeometry.leftAt(cy) + PhaseRailGeometry.rightAt(cy)) / 2;
    // 文字块整体比行中心低 12px：设计稿里 code 盒上边 = 行顶 + 行高/2 - 5.5，
    // 6 行实测都是这个关系。整块居中会让字贴住上方的分隔线，看起来偏上。
    final codeTop = top + height / 2 - 5.5;
    // 三档语义色（设计稿 `597:3960`~`597:3971`）：已走过 / 当前 / 未到。
    final codeColor = active
        ? const Color(0xFFBFF9E6)
        : (passed ? const Color(0xFF5C7C91) : const Color(0xFF44627B));
    final cnColor = active
        ? const Color(0xFF22E6FF)
        : (passed ? const Color(0xFF3C5566) : const Color(0xFF3A5164));
    return Positioned(
      left: cx * s - 55 * s,
      top: codeTop * s,
      width: 110 * s,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            code,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5 * s,
              height: 1.2,
              color: codeColor,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              letterSpacing: 1 * s,
            ),
          ),
          // code 盒高 15 + 间距 6 = 21，正是设计稿里 code→cn 的盒距。
          SizedBox(height: 6 * s),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 9 * s, height: 1.2, color: cnColor),
          ),
        ],
      ),
    );
  }
}

class HudRailPainter extends CustomPainter {
  HudRailPainter({
    required this.s,
    required this.totalH,
    required this.topL,
    required this.topR,
    required this.botL,
    required this.botR,
    required this.bandTop,
    required this.bandBottom,
    required this.rowBounds,
  });

  final double s;
  final double totalH;
  final double topL;
  final double topR;
  final double botL;
  final double botR;

  /// 高亮带上下边（**设计稿单位**，这里再乘 `s`）。
  /// 动画期间由外部逐帧插值传入，画的时候不做任何行索引取整。
  final double bandTop;
  final double bandBottom;
  final List<double> rowBounds;

  double _leftAt(double y) => topL + (botL - topL) * (y / totalH);
  double _rightAt(double y) => topR + (botR - topR) * (y / totalH);

  Path _quad() => Path()
    ..moveTo(topL, 0)
    ..lineTo(topR, 0)
    ..lineTo(botR, totalH)
    ..lineTo(botL, totalH)
    ..close();

  /// 沿梯形一条斜边向内 3px 的实心带（左缘受光 / 右缘背光）。
  Path _edgeBand({required bool left, required double width}) {
    if (left) {
      return Path()
        ..moveTo(_leftAt(0), 0)
        ..lineTo(_leftAt(0) + width, 0)
        ..lineTo(_leftAt(totalH) + width, totalH)
        ..lineTo(_leftAt(totalH), totalH)
        ..close();
    }
    return Path()
      ..moveTo(_rightAt(0) - width, 0)
      ..lineTo(_rightAt(0), 0)
      ..lineTo(_rightAt(totalH), totalH)
      ..lineTo(_rightAt(totalH) - width, totalH)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (totalH <= 0 || topR - topL <= 0) return;
    final path = _quad();

    // 底部投影（`597:3972`）：底边向右下压出去的一道黑影，
    // 是「面板浮在地面之上」的唯一线索。
    canvas.drawRect(
      Rect.fromLTWH(botL + 7 * s, totalH + 1 * s, 148 * s, 11 * s),
      Paint()..color = const Color(0x80000000),
    );

    // 正面（`597:3973`）：比场地底色还深一档。
    canvas.drawPath(path, Paint()..color = const Color(0xFF07171C));

    canvas.save();
    canvas.clipPath(path);

    // 当前阶段高亮带（`597:3974`，位置由动画传入，不按行取整）
    final top = bandTop * s;
    final bottom = bandBottom * s;
    canvas.drawRect(
      Rect.fromLTWH(0, top, botR, bottom - top),
      Paint()..color = const Color(0xFF0A2B3A),
    );

    // 行分隔线（与上下边平行）。表头那一条比其余几条亮一档。
    for (var i = 0; i < rowBounds.length; i++) {
      final y = rowBounds[i];
      canvas.drawLine(
        Offset(_leftAt(y), y),
        Offset(_rightAt(y), y),
        Paint()
          ..strokeWidth = 1 * s
          ..color = i == 0 ? const Color(0xFF0B3343) : const Color(0xFF0E2C3C),
      );
    }
    canvas.restore();

    // 左缘受光带（`597:3981` #16889C，满高）
    final leftBand = _edgeBand(left: true, width: 3 * s);
    canvas.drawPath(leftBand, Paint()..color = const Color(0xFF16889C));

    // 当前阶段那一段再提亮到主强调色（`597:3982`）
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, top, botR, bottom - top));
    canvas.drawPath(leftBand, Paint()..color = const Color(0xFF22E6FF));
    canvas.restore();

    // 右缘背光带（`597:3983`）：比正面还黑，负责「厚度」的暗面。
    canvas.drawPath(
      _edgeBand(left: false, width: 3 * s),
      Paint()..color = const Color(0xFF04101A),
    );

    // 表头顶边线（`597:3984` #1E6B80）
    canvas.drawLine(
      Offset(topL + 0.3 * s, 0.75 * s),
      Offset(topR - 0.8 * s, 0.75 * s),
      Paint()
        ..strokeWidth = 1 * s
        ..color = const Color(0xFF1E6B80),
    );

    // 外描边（`597:3985` #0C3B4B）
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 * s
        ..color = const Color(0xFF0C3B4B),
    );
  }

  @override
  bool shouldRepaint(covariant HudRailPainter old) =>
      old.bandTop != bandTop ||
      old.bandBottom != bandBottom ||
      old.s != s ||
      old.rowBounds != rowBounds;
}
