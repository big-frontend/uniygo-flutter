import 'package:flutter/material.dart';

import 'kit.dart';
import 'scenario.dart';

class RiderHud extends StatelessWidget {
  const RiderHud({
    super.key,
    required this.life,
    this.counters,
    this.player,
    this.time,
    this.startLife = 4000,
    required this.hand,
    required this.grave,
    required this.deck,
    this.rival = false,
  });

  final int life;
  final int? counters, time;
  final String? player;
  final int startLife;
  final int hand;
  final int grave, deck;
  final bool rival;

  @override
  Widget build(BuildContext context) {
    final accent = rival ? amber : ice;
    final direction = rival ? TextDirection.rtl : TextDirection.ltr;
    return SizedBox(
      width: 405,
      height: 122,
      child: Stack(
        textDirection: direction,
        children: [
          Positioned.directional(
            textDirection: direction,
            start: 58,
            end: 0,
            top: 3,
            height: 92,
            child: Plate(
              edge: accent,
              gradient: LinearGradient(
                begin: rival ? Alignment.centerRight : Alignment.centerLeft,
                end: rival ? Alignment.centerLeft : Alignment.centerRight,
                colors: [
                  rival ? const Color(0xff502d2e) : const Color(0xff0b3956),
                  const Color(0xf3091021),
                ],
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: 57,
                  end: 22,
                  top: 6,
                ).resolve(direction),
                child: Column(
                  children: [
                    Row(
                      textDirection: direction,
                      children: [
                        SizedBox(
                          width: player == null ? 51 : 104,
                          child: Text(
                            player ?? (rival ? '白夜' : '凌川'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(player == null ? 23 : 19, tracking: 1),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          rival ? '对手' : '我方',
                          style: type(16, color: accent),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: rival
                                ? Alignment.centerLeft
                                : Alignment.centerRight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text('LP  ', style: number(17, accent)),
                                Text('$life', style: number(34)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: (life / (startLife > 0 ? startLife : 8000)).clamp(
                        0.0,
                        1.0,
                      ),
                      color: accent,
                      backgroundColor: Colors.white24,
                      minHeight: 5,
                      borderRadius: BorderRadius.zero,
                    ),
                    const SizedBox(height: 8),
                    if (time case final seconds?)
                      Row(
                        textDirection: direction,
                        children: [
                          Icon(Icons.timer_outlined, color: accent, size: 19),
                          const SizedBox(width: 6),
                          Text(
                            '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}',
                            style: number(
                              20,
                              seconds > 0 && seconds <= 15 ? amber : white,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        textDirection: direction,
                        children: [
                          Text('SPC', style: number(15, accent)),
                          const SizedBox(width: 7),
                          Text('$counters', style: number(21)),
                          const SizedBox(width: 13),
                          Expanded(
                            child: _Meter(
                              total: 12,
                              count: counters ?? 0,
                              color: accent,
                              height: 12,
                              reverse: rival,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.directional(
            textDirection: direction,
            start: 0,
            top: 0,
            width: 104,
            height: 98,
            child: Plate(
              edge: accent,
              cut: 19,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: ClipPath(
                  clipper: const CutCorners(16),
                  child: ArtTile(rival ? 1 : 0, portrait: true),
                ),
              ),
            ),
          ),
          Positioned.directional(
            textDirection: direction,
            start: 110,
            end: 20,
            bottom: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              textDirection: direction,
              children: [
                for (final item in ['手牌  $hand', '卡组  $deck', '墓地  $grave'])
                  Text(
                    item,
                    style: type(16).copyWith(
                      shadows: const [
                        Shadow(blurRadius: 4, color: Colors.black),
                        Shadow(blurRadius: 12, color: Colors.black),
                      ],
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

class PhaseHud extends StatelessWidget {
  const PhaseHud(this.phase, {super.key});
  final RidePhase phase;

  @override
  Widget build(BuildContext context) {
    final title = switch (phase) {
      RidePhase.main => '主要阶段 1',
      RidePhase.battle => '战斗阶段',
      RidePhase.result => '挑战结算',
    };
    return SizedBox(
      width: 316,
      height: 100,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          ClipPath(
            clipper: _PhaseClip(),
            child: Container(
              width: 316,
              height: 90,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xc8030b1c), Color(0xf50a1932)],
                ),
                border: Border(bottom: BorderSide(color: ice, width: 3)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '高速世界 Ⅱ   /   TURN 05',
                    style: type(16, color: ice, tracking: 1.6),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    title,
                    style: type(29, weight: FontWeight.w900, tracking: 2),
                  ),
                ],
              ),
            ),
          ),
          const Positioned(
            bottom: -7,
            child: Icon(Icons.arrow_drop_down, size: 35, color: ice),
          ),
        ],
      ),
    );
  }
}

class _PhaseClip extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width - 43, size.height)
    ..lineTo(43, size.height)
    ..close();

  @override
  bool shouldReclip(_PhaseClip oldClipper) => false;
}

class SpeedHud extends StatelessWidget {
  const SpeedHud(this.speed, {super.key});
  final int speed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 221,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$speed',
                style: number(74).copyWith(
                  letterSpacing: -3.2,
                  shadows: const [
                    Shadow(blurRadius: 16, color: Colors.black54),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Text('KM/H', style: number(21, ice)),
            ],
          ),
        ),
        const SizedBox(height: 7),
        _Meter(total: 24, count: speed ~/ 9, color: ice, height: 11),
      ],
    ),
  );
}

class _Meter extends StatelessWidget {
  const _Meter({
    required this.total,
    required this.count,
    required this.color,
    required this.height,
    this.reverse = false,
  });
  final int total;
  final int count;
  final Color color;
  final double height;
  final bool reverse;

  @override
  Widget build(BuildContext context) => Transform(
    transform: Matrix4.skewX(-.32),
    alignment: Alignment.center,
    child: Row(
      textDirection: reverse ? TextDirection.rtl : TextDirection.ltr,
      children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: Container(
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 1.25),
              color: i < count ? color : const Color(0xff475367),
            ),
          ),
      ],
    ),
  );
}
