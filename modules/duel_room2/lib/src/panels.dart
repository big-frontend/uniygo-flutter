import 'package:flutter/material.dart';

import 'kit.dart';
import 'scenario.dart';

class RideDialog extends StatelessWidget {
  const RideDialog({
    super.key,
    required this.switchGame,
    required this.game,
    required this.motion,
    required this.close,
    required this.restart,
    required this.toggleMotion,
    required this.sound,
    required this.toggleSound,
  });

  final VoidCallback switchGame;
  final RidingScenario game;
  final bool motion;
  final VoidCallback close;
  final VoidCallback restart;
  final VoidCallback toggleMotion;
  final bool sound;
  final VoidCallback? toggleSound;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ModalBarrier(
          color: const Color(0xa1030914),
          onDismiss: close,
          semanticsLabel: '关闭',
        ),
        Center(
          child: SizedBox(
            width: 656,
            child: Plate(
              cut: 22,
              edge: ice,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 18, 24, 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.menu_rounded, color: ice, size: 30),
                        const SizedBox(width: 12),
                        Text('菜单', style: type(27, tracking: 2)),
                        const Spacer(),
                        IconButton(
                          onPressed: close,
                          icon: const Icon(Icons.close, size: 32),
                          color: white,
                          constraints: const BoxConstraints.tightFor(
                            width: 64,
                            height: 64,
                          ),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 24),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              game.full ? '骑行决斗  /  满场挑战' : '骑行决斗  /  单回合挑战',
                              style: type(23, color: ice),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              game.full
                                  ? '点击我方盖卡可发动超速回路。进入战斗后，选择我方攻击怪兽和对方目标，争取在本回合内击破 2800 LP。拖动赛道可以操控红车。'
                                  : '在本回合内把对手的 LP 降至 0。可先发动高速魔法或召唤怪兽，再进入战斗阶段。速度只影响骑行演出。',
                              style: type(20, height: 1.6),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              children: [
                                Expanded(
                                  child: RideButton(
                                    motion ? '关闭动效' : '开启动效',
                                    icon: Icons.animation,
                                    onTap: toggleMotion,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: RideButton(
                                    toggleSound == null
                                        ? '全局音效已关'
                                        : sound
                                        ? '关闭音效'
                                        : '开启音效',
                                    icon: sound
                                        ? Icons.volume_up
                                        : Icons.volume_off,
                                    onTap: toggleSound,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            RideButton(
                              '重新挑战',
                              icon: Icons.restart_alt,
                              onTap: restart,
                            ),
                            const SizedBox(height: 12),
                            RideButton(
                              game.full ? '切换到同调挑战' : '切换到满场挑战',
                              icon: Icons.swap_horiz_rounded,
                              onTap: switchGame,
                            ),
                            if (Navigator.canPop(context)) ...[
                              const SizedBox(height: 12),
                              RideButton(
                                '退出预览',
                                icon: Icons.logout,
                                onTap: () {
                                  close();
                                  Navigator.of(context).pop();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
