import 'package:flutter/material.dart';

/// 选择提示条：放置选择的纯文案横幅、就地选择的操作栏共用同一个面板。
///
/// 只负责「面板 + 文案 + 可选按钮」，摆放位置由调用方用 Positioned 决定。
/// 没有按钮时不拦截点击（放置模式的槽位高亮与点击都在场地组件上）。
class HintBar extends StatelessWidget {
  const HintBar({
    super.key,
    required this.hint,
    this.cancelLabel,
    this.onCancel,
    this.primaryLabel,
    this.onPrimary,
    this.canPrimary = false,
    this.scale = 1.0,
  });

  /// 局部缩放（提示文案/按钮/内边距随视口档位缩放，默认 1.0）。
  final double scale;

  /// 提示文案（就地选择的进度、放置可选处数等已在业务侧拼好）。
  final String hint;

  /// 取消按钮文案；null 表示不可取消（不渲染按钮）。
  final String? cancelLabel;
  final VoidCallback? onCancel;

  /// 主按钮文案（『确认』或『完成』）；null 表示不渲染主按钮。
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  /// 主按钮是否可点（张数下限 / 引擎校验未过时置灰）。
  final bool canPrimary;

  /// 提示条面板：半透明深色底 + 细描边 + 圆角 + 投影。
  /// 之前 room1 / room2 各有一份完全相同的副本，统一收在这里。
  static final BoxDecoration decoration = BoxDecoration(
    color: const Color(0xE6111722),
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    boxShadow: const [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 20,
        offset: Offset(0, 10),
      ),
    ],
  );

  bool get _hasActions => cancelLabel != null || primaryLabel != null;

  @override
  Widget build(BuildContext context) {
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final tap = 44 * s;
    final text = Text(
      hint,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white,
        fontSize: 13 * s,
        fontWeight: FontWeight.w700,
      ),
    );
    final bar = Container(
      padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 12 * s),
      decoration: decoration,
      child: _hasActions
          ? Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 420 * s),
                  child: text,
                ),
                if (cancelLabel != null) ...[
                  SizedBox(width: 4 * s),
                  _cancelButton(cancelLabel!, s, tap),
                ],
                if (primaryLabel != null) ...[
                  SizedBox(width: 4 * s),
                  _primaryButton(primaryLabel!, s, tap),
                ],
              ],
            )
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 420 * s),
              child: text,
            ),
    );
    // 无按钮时不拦截点击，避免挡住场地槽位。
    if (!_hasActions) return IgnorePointer(child: bar);
    return bar;
  }

  Widget _cancelButton(String label, double s, double tap) {
    return TextButton(
      onPressed: onCancel,
      style: TextButton.styleFrom(
        foregroundColor: Colors.redAccent,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: Size(0, tap),
        padding: EdgeInsets.symmetric(horizontal: 10 * s),
        textStyle: TextStyle(fontSize: 14 * s),
      ),
      child: Text(label),
    );
  }

  Widget _primaryButton(String label, double s, double tap) {
    return ElevatedButton(
      onPressed: canPrimary ? onPrimary : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00F0FF),
        foregroundColor: Colors.black,
        disabledBackgroundColor: Colors.grey.shade800,
        disabledForegroundColor: Colors.grey.shade500,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: Size(44 * s, tap),
        padding: EdgeInsets.symmetric(horizontal: 14 * s),
        textStyle: TextStyle(fontSize: 14 * s, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}
