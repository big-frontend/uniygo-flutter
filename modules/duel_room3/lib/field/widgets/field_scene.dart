import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';

import '../duel_3d_game.dart';
import '../field_interaction.dart';
import 'field_relation_overlay_3d.dart';

/// 输入层与 GameWidget 平级，坐标完全局部化。GestureDetector 仲裁点按、
/// 长按与拖动，按压只是视觉反馈；鼠标副键与长按共用只读通路。
class FieldScene extends StatefulWidget {
  const FieldScene({
    super.key,
    required this.game,
    required this.hoverEnabled,
    required this.input,
    required this.onError,
  });
  final Duel3DGame game;
  final bool hoverEnabled;
  final FieldInteraction input;
  final ValueChanged<Object> onError;

  @override
  State<FieldScene> createState() => _FieldSceneState();
}

class _FieldSceneState extends State<FieldScene> {
  final _gameKey = GlobalKey<RiverpodAwareGameWidgetState<Duel3DGame>>();
  Duel3DGame get game => widget.game;
  int _started = -1;
  bool _inspectOnly = false;

  @override
  void initState() {
    super.initState();
    game.onSlotTap = _pick;
    game.onFieldCardTap = _pick;
    game.onHandCardTap = (i, _) =>
        _pick(zoneKeyOf(game.myController, CARD_ZONE_HAND, i));
    game.onOpponentHandTap = (i, _) => _pick(
      zoneKeyOf(1 - game.myController, CARD_ZONE_HAND, i),
      inspect: true,
    );
    game.onPhaseTap = (i) {
      if (!_inspectOnly) widget.input.phase(i, _started);
    };
    game.onBlankTap = widget.input.blank;
  }

  void _pick(String key, {bool inspect = false}) {
    widget.input.pick(
      key,
      started: _started,
      inspectOnly: inspect || _inspectOnly,
    );
  }

  void _resolve(Offset at, Size size, {bool inspect = false}) {
    if (_started != widget.input.generation || widget.input.blocked) return;
    _inspectOnly = inspect;
    game.handleTap(at, size);
    _started = -1;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final size = constraints.biggest;
      return Stack(
        fit: StackFit.expand,
        children: [
          RiverpodAwareGameWidget<Duel3DGame>(
            key: _gameKey,
            game: game,
            errorBuilder: (_, error) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) widget.onError(error);
              });
              return const SizedBox.shrink();
            },
          ),
          FieldRelationOverlay3D(game: game),
          ValueListenableBuilder<bool>(
            valueListenable: game.hoverInteractive,
            builder: (_, interactive, child) => MouseRegion(
              cursor: interactive
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onHover: widget.hoverEnabled
                  ? (event) => game.handleHover(event.localPosition, size)
                  : null,
              onExit: (_) => game.clearHover(),
              child: child,
            ),
            child: Listener(
              onPointerDown: (event) {
                _started = widget.input.generation;
                game.pressAt(event.localPosition, size);
              },
              onPointerCancel: (_) => _started = -1,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _resolve(details.localPosition, size),
                onSecondaryTapUp: (details) =>
                    _resolve(details.localPosition, size, inspect: true),
                onLongPressStart: (details) =>
                    _resolve(details.localPosition, size, inspect: true),
              ),
            ),
          ),
        ],
      );
    },
  );
}
