import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/widgets/responsive_panel.dart';
import 'package:duel_room1/theme/duel_theme.dart';

class YesNoDialog extends StatelessWidget {
  final String message;
  final int? cardCode;
  final void Function(int code)? onInspectCard;
  final VoidCallback onYes;
  final VoidCallback onNo;
  const YesNoDialog({
    super.key,
    required this.message,
    this.cardCode,
    this.onInspectCard,
    required this.onYes,
    required this.onNo,
  });

  @override
  Widget build(BuildContext context) {
    final code = cardCode;
    final spec = DuelRoomLayout.of(context);
    final s = spec.uiScale;
    final tap = spec.selectorButtonHeight;
    return ResponsivePanel(
      maxWidth: (320 * s).clamp(200.0, double.infinity),
      maxHeight: 480 * s,
      wrapWidth: true,
      header: Text(
        '确认',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 16 * s,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            if (code != null && code > 0) ...[
              Center(
                child: InkWell(
                  onTap: onInspectCard == null
                      ? null
                      : () => onInspectCard!(code),
                  borderRadius: BorderRadius.circular(4),
                  // 卡图预览固定 118×172（保持 59:86 卡图比例），避免
                  // LayoutBuilder 让 IntrinsicWidth 无法测量固有宽度。
                  child: CardWidget(
                    code: code,
                    width: 118 * s,
                    height: 172 * s,
                    radius: 4,
                    showCodeFallback: false,
                  ),
                ),
              ),
              SizedBox(height: 12 * s),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 14 * s),
            ),
          ],
        ),
      ),
      actions: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: onNo,
            style: TextButton.styleFrom(
              minimumSize: Size(spec.selectorButtonWidth, tap),
              textStyle: TextStyle(fontSize: 14 * s),
            ),
            child: const Text('否', style: TextStyle(color: Colors.red)),
          ),
          SizedBox(width: 12 * s),
          ElevatedButton(
            onPressed: onYes,
            style: ElevatedButton.styleFrom(
              backgroundColor: DuelTheme.accent,
              foregroundColor: Colors.black,
              minimumSize: Size(spec.selectorButtonWidth, tap),
              textStyle: TextStyle(fontSize: 14 * s),
            ),
            child: const Text('是'),
          ),
        ],
      ),
    );
  }
}

@Preview(name: 'YesNoDialog', size: Size(360, 280))
Widget yesNoDialogPreview() => const YesNoDialog(
  message: '是否发动效果？',
  cardCode: 46986414,
  onYes: _noop,
  onNo: _noop,
);

void _noop() {}
