import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../kit.dart';
import 'riding_game.dart';

class TrackViewport extends StatefulWidget {
  const TrackViewport({
    super.key,
    required this.speed,
    required this.motion,
    required this.dragon,
    required this.knight,
  });
  final int speed;
  final bool motion;
  final bool dragon;
  final bool knight;

  @override
  State<TrackViewport> createState() => _TrackViewportState();
}

class _TrackViewportState extends State<TrackViewport> {
  late Future<RidingGame> _ready = _load();

  Future<RidingGame> _load() async {
    try {
      return await RidingGame.create();
    } catch (error) {
      debugPrint('R2 3D 初始化失败: $error');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) return _unavailable(snapshot.error!);
      final game = snapshot.data;
      if (game == null) {
        return const Center(child: CircularProgressIndicator(color: ice));
      }
      game
        ..speed = widget.speed
        ..motion = widget.motion
        ..dragon = widget.dragon
        ..knight = widget.knight;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (event) =>
            game.steer(event.delta.dx / context.size!.width),
        child: GameWidget(
          game: game,
          errorBuilder: (context, error) => _unavailable(error),
        ),
      );
    },
  );

  Widget _unavailable(Object error) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('无法启动 3D 赛道，请检查 Flutter GPU 或 WebGPU 支持。', style: type(18)),
          const SizedBox(height: 16),
          RideButton(
            '重新加载',
            width: 190,
            onTap: () => setState(() => _ready = _load()),
          ),
        ],
      ),
    );
  }
}
