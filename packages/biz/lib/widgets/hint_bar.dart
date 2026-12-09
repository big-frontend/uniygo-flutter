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
  });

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
    final text = Text(
      hint,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
    final bar = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: decoration,
      child: _hasActions
          ? Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: text,
                ),
                if (cancelLabel != null) ...[
                  const SizedBox(width: 4),
                  _cancelButton(cancelLabel!),
                ],
                if (primaryLabel != null) ...[
                  const SizedBox(width: 4),
                  _primaryButton(primaryLabel!),
                ],
              ],
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: text,
            ),
    );
    // 无按钮时不拦截点击，避免挡住场地槽位。
    if (!_hasActions) return IgnorePointer(child: bar);
    return bar;
  }

  Widget _cancelButton(String label) {
    return TextButton(
      onPressed: onCancel,
      style: TextButton.styleFrom(
        foregroundColor: Colors.redAccent,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Text(label),
    );
  }

  Widget _primaryButton(String label) {
    return ElevatedButton(
      onPressed: canPrimary ? onPrimary : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00F0FF),
        foregroundColor: Colors.black,
        disabledBackgroundColor: Colors.grey.shade800,
        disabledForegroundColor: Colors.grey.shade500,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      child: Text(label),
    );
  }
}
