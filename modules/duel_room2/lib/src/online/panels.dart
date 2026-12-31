import 'package:duelink/duelink.dart' show HandType;
import 'package:flutter/material.dart';

import '../kit.dart';

String handName(int value) => switch (value) {
  1 => '剪刀',
  2 => '石头',
  3 => '布',
  _ => '—',
};

Widget ridePanel(
  String kicker,
  String title,
  String detail,
  List<Widget> actions,
) => Center(
  child: SizedBox(
    width: 942,
    child: Plate(
      cut: 35,
      edge: ice,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 42),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(kicker, style: number(26, ice)),
            const SizedBox(height: 18),
            Text(title, style: type(62, italic: true, tracking: 4)),
            const SizedBox(height: 22),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: type(24, color: silver, height: 1.5),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 40),
              Wrap(
                spacing: 20,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    ),
  ),
);

Widget handPanel(String detail, ValueChanged<HandType>? choose) =>
    ridePanel('R2   /   GRID', '猜拳', detail, [
      for (final (hand, icon) in [
        (HandType.rock, Icons.sports_mma),
        (HandType.scissors, Icons.content_cut),
        (HandType.paper, Icons.pan_tool),
      ])
        RideButton(
          handName(hand.value),
          width: 219,
          height: 102,
          icon: icon,
          onTap: choose == null ? null : () => choose(hand),
        ),
    ]);
