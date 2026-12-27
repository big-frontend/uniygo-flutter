import 'dart:async';

import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:biz/duel/states/random_event_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'components/phase_rail/phase_rail_geometry.dart';
import 'models/field_layout.dart';

enum FieldPanel { automatic, closed, log, chat }

/// 3D 场地和手牌共用的输入边界。这里只持有房间内的视图偏好，
/// 所有候选、选中、取消权限和回包均交给 biz；从不从动画推断对局状态。
class FieldInteraction extends ChangeNotifier {
  FieldInteraction(this.ref);
  final WidgetRef ref;

  FieldPanel _panel = FieldPanel.automatic;
  int _unread = 0;
  int get unread => _unread;
  FieldPanel panel(bool wide) => _panel == FieldPanel.automatic
      ? (wide ? FieldPanel.log : FieldPanel.closed)
      : _panel;
  bool get _duelist => ref.read(duelRoomProvider).selfType.isDuelist;
  InspectorNotifier get _inspect => ref.read(inspectorProvider.notifier);
  ActionMenuNotifier get _menu => ref.read(actionMenuProvider.notifier);
  SelectNotifier get _select => ref.read(selectProvider.notifier);
  int get generation => ref.read(selectProvider).generation;
  bool get _modal =>
      ref.read(randomEventProvider).event is RpsChallenge ||
      ref.read(selectPromptModeProvider) == SelectPromptMode.modal;
  bool get blocked =>
      _modal || ref.read(cardConfirmProvider).confirmPanel != null;

  void messageArrived() {
    if (_panel == FieldPanel.chat) return;
    _unread++;
    notifyListeners();
  }

  void showPanel(FieldPanel next) {
    if (next == FieldPanel.chat) _unread = 0;
    if (next == FieldPanel.chat || next == FieldPanel.log) {
      closeCards();
    }
    if (_panel == next) return;
    _panel = next;
    notifyListeners();
  }

  void closeCards() {
    _menu.close();
    _inspect.dismissInspector();
    _inspect.closeMultiCardInspector();
  }

  void promptChanged() {
    closeCards();
    if (_panel == FieldPanel.chat || _panel == FieldPanel.log) {
      showPanel(FieldPanel.automatic);
    }
  }

  /// 弹窗有自己的 PopScope，不能在同一次返回中再取消第二次。
  bool handleBack() {
    if (_modal) return true;
    if (ref.read(cardConfirmProvider).confirmPanel != null) {
      ref.read(cardConfirmProvider.notifier).dismissConfirmPanel();
    } else if (ref.read(inspectorProvider).showInspector) {
      _menu.close();
      _inspect.dismissInspector();
    } else if (ref.read(anyOverlayOpenProvider)) {
      closeCards();
    } else if (_panel == FieldPanel.chat || _panel == FieldPanel.log) {
      showPanel(FieldPanel.closed);
    } else if (ref.read(selectPromptModeProvider) == SelectPromptMode.inline) {
      if (ref.read(selectProvider).cancelable && _duelist) {
        _select.cancelSelect();
      }
    } else {
      return false;
    }
    return true;
  }

  void blank() {
    closeCards();
    if (_panel == FieldPanel.log || _panel == FieldPanel.chat) {
      showPanel(FieldPanel.closed);
    }
  }

  void _inspectCode(int code, {int? sequence}) {
    if (code <= 0) return;
    final info = ref.read(duelCardInfoProvider.notifier);
    unawaited(info.ensureCardInfo(code));
    if (sequence == null) {
      unawaited(ref.read(ygoSoundServiceProvider).playDialogOpen());
      _inspect.applyInspect(code, info.getCardInfo(code));
    } else {
      _inspect.applyMultiCardCardInspect(
        sequence,
        code,
        info.getCardInfo(code),
      );
    }
  }

  void inspectEntry(MultiCardEntry entry) =>
      _inspectCode(entry.code, sequence: entry.sequence);

  /// 手势开始时记录 generation。跨题面松手、右键或长按都不能误答新题。
  void pick(String key, {required int started, bool inspectOnly = false}) {
    if (started != generation || blocked) return;
    final loc = parseZoneKey(key);
    if (loc == null) return;
    final board = ref.read(duelBoardProvider);
    final self = loc.controller == board.myController;
    final mode = ref.read(selectPromptModeProvider);
    final canRespond = !inspectOnly && _duelist;
    closeCards();
    if (_panel == FieldPanel.chat || _panel == FieldPanel.log) {
      showPanel(FieldPanel.automatic);
    }
    if (canRespond && mode == SelectPromptMode.place) {
      final places = ref.read(placeTargetFieldKeysProvider);
      // 两侧共享的额外怪兽区在射线中只有一个物理槽。
      final mirror =
          loc.zone == CARD_ZONE_MZONE &&
              (loc.sequence == 5 || loc.sequence == 6)
          ? zoneKeyOf(1 - loc.controller, loc.zone, 11 - loc.sequence)
          : null;
      final target = places.contains(key)
          ? key
          : places.contains(mirror)
          ? mirror
          : null;
      if (target != null) {
        _select.respondSelectPlaceKey(target, generation: started);
        return;
      }
    }
    if (canRespond &&
        mode == SelectPromptMode.inline &&
        _select.respondSelect(key)) {
      return;
    }
    final pile = switch (loc.zone) {
      CARD_ZONE_GRAVE => 'grave',
      CARD_ZONE_REMOVED => 'removed',
      CARD_ZONE_EXTRA => 'extra',
      _ => null,
    };
    if (pile != null) {
      _inspect.openMultiCardInspector('${self ? "self" : "opp"}_$pile');
      return;
    }
    final canOpen = canRespond && mode == SelectPromptMode.none;
    if (loc.zone == CARD_ZONE_HAND) {
      final code = (self ? board.selfHand : board.opponentHand).elementAtOrNull(
        loc.sequence,
      );
      if (code == null) return;
      _inspectCode(code);
      if (self && canOpen) {
        _menu.openHand(loc.sequence);
        if (ref.read(handActionMenuProvider).isEmpty) _menu.close();
      }
      return;
    }
    final card = board.fieldCards[key];
    if (card == null || loc.zone == CARD_ZONE_DECK) return;
    if ((self && _duelist) || !Field3DLayout.isFacedown(card.position)) {
      _inspectCode(card.code);
    }
    if (canOpen) {
      _menu.openField(card);
      if (ref.read(fieldActionMenuProvider).isEmpty) _menu.close();
    }
  }

  static PlaymatResolvedActionKind? phaseKind(int index) =>
      switch (PhaseRailGeometry.phases.elementAtOrNull(index)) {
        DuelPhase.bp => PlaymatResolvedActionKind.toBattlePhase,
        DuelPhase.m2 => PlaymatResolvedActionKind.toMainPhase2,
        DuelPhase.ep => PlaymatResolvedActionKind.toEndPhase,
        _ => null,
      };

  void phase(int index, int started) {
    final hud = ref.read(duelStatusProvider);
    if (hud.currentPlayer != ref.read(duelBoardProvider).myController ||
        index <= PhaseRailGeometry.indexOf(hud.phase)) {
      return;
    }
    final kind = phaseKind(index);
    if (!_duelist || started != generation || blocked || kind == null) return;
    final actions = ref.read(phaseActionsProvider);
    final action = actions.where((a) => a.kind == kind).firstOrNull;
    if (action == null) return;
    closeCards();
    _select.respondCurrentCommand(action.response);
  }

  void execute(ActionMenuEntry entry, int started, OpenMenu? owner) {
    if (!_duelist ||
        started != generation ||
        blocked ||
        !identical(owner, ref.read(actionMenuProvider))) {
      return;
    }
    entry.onTap();
    closeCards();
  }

  void answer(int started, {bool cancel = false}) {
    if (!_duelist || started != generation || blocked) return;
    final state = ref.read(selectProvider);
    if (cancel && state.cancelable) {
      _select.cancelSelect();
    } else if (!cancel && state.inlineSelectCanConfirm) {
      if (state.currentSelect?.needsFinishAction == true) {
        _select.finishUnselect();
      } else {
        _select.confirmSelect();
      }
    }
  }
}
