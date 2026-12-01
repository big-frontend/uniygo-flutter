import 'package:duel_room1/layout/duel_room_layout.dart';
import 'package:duel_room1/platform/duel_immersive_mode.dart';
import 'package:duel_room1/platform/platform_adaptive.dart';
import 'package:flutter/material.dart';

bool shouldShowDuelRoomBackButton({
  required bool isInDuel,
  required bool hasResult,
}) => !isInDuel && !hasResult;

class DuelRoomScaffold extends StatelessWidget {
  const DuelRoomScaffold({super.key, required this.body});

  final Widget body;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('duel-room-page'),
    backgroundColor: Colors.brown.shade900,
    body: body,
  );
}

class DuelRoomShell extends StatelessWidget {
  const DuelRoomShell({
    super.key,
    required this.content,
    required this.isInDuel,
    required this.hasResult,
    required this.onBack,
    this.platform,
    this.controller,
  });

  final Widget content;
  final bool isInDuel;
  final bool hasResult;
  final VoidCallback onBack;
  final DuelPlatform? platform;
  final DuelSystemUiController? controller;

  @override
  Widget build(BuildContext context) => DuelImmersiveMode(
    platform: platform,
    controller: controller,
    child: DuelRoomScaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: content),
          if (shouldShowDuelRoomBackButton(
            isInDuel: isInDuel,
            hasResult: hasResult,
          ))
            DuelRoomBackButton(onPressed: onBack),
        ],
      ),
    ),
  );
}

class DuelRoomBackButton extends StatelessWidget {
  const DuelRoomBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = DuelRoomLayout.of(context);
    return Positioned(
      left: layout.safePadding.left + layout.panelGap,
      top: layout.safePadding.top + layout.panelGap,
      child: Semantics(
        button: true,
        label: '退出房间',
        child: Tooltip(
          message: '退出房间',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(22),
              child: SizedBox.square(
                key: const ValueKey('duel-room-back-button'),
                dimension: 44,
                child: Center(
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xE6080E18),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x4D00F0FF)),
                    ),
                    child: const Icon(
                      Icons.arrow_back,
                      color: Color(0xFF00F0FF),
                      size: 18,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
