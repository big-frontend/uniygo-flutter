import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';

/// 是否/效果确认对话框：是与否按钮恒显（对照 room2 yes_no_dialog）。
class DuelYesNoDialog extends StatelessWidget {
  const DuelYesNoDialog({
    super.key,
    required this.title,
    required this.onYes,
    required this.onNo,
  });

  final String title;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
      padding: const EdgeInsets.all(20),
      decoration: HudTheme.glowPanel(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              child: Text(
                title,
                style: HudTheme.title,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: HudTheme.cyanDim,
                ),
                onPressed: onYes,
                child: const Text('是'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: HudTheme.textPrimary,
                  side: const BorderSide(color: HudTheme.panelBorder),
                ),
                onPressed: onNo,
                child: const Text('否'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
