import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../components/hand_fan/hand_fan_geometry.dart';
import '../components/slot/slot_label.dart';
import '../components/zone/zone_paint.dart';
import '../field_interaction.dart';
import '../models/field_layout.dart';
import '../models/table_projection.dart';
import '../util/hud.dart';
import 'arena_table_painter.dart';
import 'card/card_widget.dart';

/// 无 GPU 后端时沿用默认机位、世界几何、牌位键和指令入口。
class FlatField extends ConsumerStatefulWidget {
  const FlatField({super.key, required this.input});
  final FieldInteraction input;

  @override
  ConsumerState<FlatField> createState() => _FlatFieldState();
}

class _FlatFieldState extends ConsumerState<FlatField> {
  FieldInteraction get input => widget.input;
  int? _hover;
  static const _u = TableProjection.unit;
  static const _origin = TableProjection.extent / 2;

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(duelBoardProvider);
    final confirm = ref.watch(cardConfirmProvider);
    final side = board.myController;
    final slots = Field3DLayout.buildSlots(side);
    final places = ref.watch(placeTargetFieldKeysProvider);
    final selectable = ref.watch(inlineSelectableFieldKeysProvider);
    final selected = ref.watch(inlineSelectedFieldKeysProvider);
    final hands = ref.watch(inlineSelectableHandSequencesProvider);
    final picked = ref.watch(inlineSelectedHandSequencesProvider);
    final alerts = ref.watch(activatableZoneKeysProvider);
    final fieldMenu = ref.watch(selectedFieldCardProvider);
    final handMenu = ref.watch(selectedHandSequenceProvider);
    final generation = ref.watch(selectProvider.select((s) => s.generation));
    final hud = ref.watch(duelStatusProvider);
    final mine = side == hud.currentPlayer;

    Widget target(
      String key,
      Widget child, {
      bool active = false,
      bool checked = false,
      bool readOnly = false,
    }) => Material(
      key: ValueKey('pick-$key'),
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey(generation),
        onTap: () =>
            input.pick(key, inspectOnly: readOnly, started: generation),
        onSecondaryTap: () =>
            input.pick(key, inspectOnly: true, started: generation),
        onLongPress: () =>
            input.pick(key, inspectOnly: true, started: generation),
        onHover: (hovering) {
          final loc = key.split('_');
          if (!readOnly &&
              loc.length == 3 &&
              int.tryParse(loc[1]) == CARD_ZONE_HAND) {
            final next = hovering ? int.tryParse(loc[2]) : null;
            if (next != _hover) setState(() => _hover = next);
          }
        },
        hoverColor: Colors.white12,
        child: IgnorePointer(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            foregroundDecoration: active || checked
                ? BoxDecoration(
                    color: (checked ? ArenaArt.gold : ArenaArt.ice).withValues(
                      alpha: .13,
                    ),
                    border: Border.all(
                      color: checked ? ArenaArt.gold : ArenaArt.ice,
                      width: 6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (checked ? ArenaArt.gold : ArenaArt.ice)
                            .withValues(alpha: .42),
                        blurRadius: 16,
                        blurStyle: BlurStyle.outer,
                      ),
                    ],
                  )
                : selectable.isNotEmpty ||
                      hands.isNotEmpty ||
                      selected.isNotEmpty
                ? const BoxDecoration(color: Color(0x99000000))
                : null,
            child: child,
          ),
        ),
      ),
    );

    Widget cell(ZoneSlot3D slot) {
      final keys = slot.slotKeys;
      final key =
          keys.where(places.contains).firstOrNull ??
          keys.where(board.fieldCards.containsKey).firstOrNull ??
          slot.id;
      final active =
          alerts.contains(slot.label) ||
          places.contains(key) ||
          selectable.contains(key) ||
          confirm.confirmedFieldSlotKeys.contains(key);
      final checked = selected.contains(key) || fieldMenu?.zoneKey == key;
      final card = board.fieldCards[key];
      final count = _count(board, slot);
      final hidden =
          card == null ||
          card.code <= 0 ||
          Field3DLayout.isFacedown(card.position);
      final deck = slot.role == ZoneRole.deck || slot.role == ZoneRole.extra;
      final filled =
          card != null && count == null || (deck && (count ?? 0) > 0);
      final footprint = Field3DLayout.slotFootprint(slot);
      return Positioned(
        left: _origin + (slot.center.x - .5) * _u,
        top: _origin + (slot.center.z - .5) * _u,
        width: _u,
        height: _u,
        child: target(
          key,
          Stack(
            alignment: Alignment.center,
            children: [
              if (filled)
                RotatedBox(
                  quarterTurns: card == null
                      ? 0
                      : (card.controller == side ? 0 : 2) +
                            (Field3DLayout.isRotatedOnTable(
                                  card.position,
                                  slot.role,
                                )
                                ? 1
                                : 0),
                  child: CardWidget(
                    code:
                        slot.role == ZoneRole.extra &&
                            slot.side == FieldSide.self
                        ? board.selfExtraCodes
                                  .where((c) => c > 0)
                                  .firstOrNull ??
                              0
                        : hidden || deck
                        ? 0
                        : card.code,
                    faceDown:
                        slot.role == ZoneRole.extra &&
                            slot.side == FieldSide.self &&
                            board.selfExtraCodes.any((c) => c > 0)
                        ? false
                        : hidden || deck,
                    width: _u * Field3DLayout.cardW,
                    radius: 6,
                  ),
                )
              else
                SizedBox(
                  width: _u * footprint.x * .85,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      slotLabelOf(slot).code,
                      style: TextStyle(
                        color: ArenaArt.accent(slot).withValues(alpha: .85),
                        fontSize: 26,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (count != null ||
                  (!hidden && (card.attack != null || card.level != null)))
                Positioned(
                  bottom: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xec050c1a),
                      border: Border.all(
                        color: ArenaArt.accent(slot),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: SizedBox(
                        width: count != null ? 56 : 162,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            count != null
                                ? '$count'
                                : '${card!.level == null ? "" : "★${card.level}  "}${card.attack ?? "?"}/${card.defense ?? "?"}',
                            style: const TextStyle(
                              fontSize: 36,
                              height: 1.1,
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          active: active,
          checked: checked,
        ),
      );
    }

    Iterable<Widget> fan(bool self) sync* {
      final codes = self ? board.selfHand : board.opponentHand;
      final owner = self ? side : 1 - side;
      final profile = HandFanProfile.table(codes.length, self: self);
      const k = _u * Field3DLayout.handUnit;
      final indices = [
        for (var i = 0; i < codes.length; i++)
          if (!self || i != _hover) i,
        if (self && _hover != null && _hover! < codes.length) _hover!,
      ];
      for (final i in indices) {
        final hovered = self && i == _hover;
        final checked = self && (picked.contains(i) || handMenu == i);
        final pose = profile.poseAt(i, codes.length, mirrored: !self);
        final at = Field3DLayout.handFanTarget(i, codes.length, self: self);
        final faceDown = !self || codes[i] <= 0;
        yield AnimatedPositioned(
          key: ValueKey((owner, i)),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: _origin + at.x * _u - pose.width * k * (hovered ? 1.32 : 1) / 2,
          top:
              _origin +
              at.z * _u -
              (pose.height / 2 +
                      (checked ? HandFanProfile.activeLift : 0) +
                      (hovered ? 70 : 0)) *
                  k,
          width: pose.width * k * (hovered ? 1.32 : 1),
          height: pose.height * k * (hovered ? 1.32 : 1),
          child: Transform.rotate(
            angle: -pose.angle,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black87,
                    blurRadius: 10,
                    offset: Offset(-4, 6),
                  ),
                ],
              ),
              child: target(
                zoneKeyOf(owner, CARD_ZONE_HAND, i),
                CardWidget(
                  code: faceDown ? 0 : codes[i],
                  faceDown: faceDown,
                  width: pose.width * k,
                ),
                active:
                    self && hands.contains(i) ||
                    (confirm.confirmedHandOwner == owner &&
                        confirm.confirmedHandSequences.contains(i)),
                checked: checked,
                readOnly: !self,
              ),
            ),
          ),
        );
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: input.blank,
      child: LayoutBuilder(
        builder: (_, box) {
          Widget plane(double y, List<Widget> parts) => Transform(
            alignment: Alignment.center,
            transform: TableProjection.plane(box.biggest, y),
            child: Stack(fit: StackFit.expand, children: parts),
          );
          return OverflowBox(
            minWidth: TableProjection.extent,
            maxWidth: TableProjection.extent,
            minHeight: TableProjection.extent,
            maxHeight: TableProjection.extent,
            child: Stack(
              fit: StackFit.expand,
              children: [
                plane(0, [
                  const RepaintBoundary(
                    child: CustomPaint(painter: ArenaTablePainter()),
                  ),
                  for (final slot in slots) cell(slot),
                  Positioned(
                    left: _origin - 102,
                    top: _origin - 36,
                    width: 204,
                    height: 72,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatDuelTimer(
                          mine ? hud.selfTimeLeft : hud.opponentTimeLeft,
                        ),
                        style: TextStyle(
                          fontSize: 46,
                          color: mine ? ArenaArt.ice : ArenaArt.rose,
                          fontWeight: FontWeight.w900,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ]),
                plane(Field3DLayout.handY, [...fan(false), ...fan(true)]),
              ],
            ),
          );
        },
      ),
    );
  }

  int? _count(DuelBoardState board, ZoneSlot3D slot) {
    final self = slot.side == FieldSide.self;
    return switch (slot.role) {
      ZoneRole.deck => self ? board.selfDeck : board.oppDeck,
      ZoneRole.grave => self ? board.selfGrave : board.oppGrave,
      ZoneRole.extra => self ? board.selfExtra : board.oppExtra,
      ZoneRole.banish => self ? board.selfRemoved : board.oppRemoved,
      _ => null,
    };
  }
}
