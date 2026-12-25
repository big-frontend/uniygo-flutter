import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';

/// 题面由服务端提供。给长文本单独的滚动区，保留候选卡和答题按钮的空间。
class DialogHint extends StatelessWidget {
  const DialogHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: (MediaQuery.sizeOf(context).height * .16).clamp(36.0, 104.0),
    ),
    child: SingleChildScrollView(
      primary: false,
      child: Text(text, style: HudTheme.title, textAlign: TextAlign.center),
    ),
  );
}
