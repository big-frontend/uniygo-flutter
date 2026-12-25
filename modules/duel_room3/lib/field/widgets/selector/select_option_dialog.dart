import 'package:flutter/material.dart';

import '../../../theme/cyber_palette.dart';
import '../../../theme/hud_theme.dart';
import 'dialog_hint.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

/// 选项/宣言数值/宣言属性种族的列表弹窗。
class DuelOptionDialog extends StatelessWidget {
  const DuelOptionDialog({
    super.key,
    required this.select,
    required this.hint,
    required this.onPick,
  });

  final SelectPrompt select;

  /// 引擎下发的选择提示（SelectState.hint）。
  final String? hint;

  /// 选中第 index 个候选项；具体回哪种响应由调用方按题面变体分发。
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    // 候选项：基类 options 已覆盖全部变体（非选项类题面为空表）。
    final options = select.options;
    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: HudTheme.glowPanel(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DialogHint(hint ?? '请选择一项'),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: CyberPalette.cyanDeep,
                        foregroundColor: HudTheme.textPrimary,
                      ),
                      onPressed: () => onPick(i),
                      child: Text(options[i].label ?? '选项 ${i + 1}'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
