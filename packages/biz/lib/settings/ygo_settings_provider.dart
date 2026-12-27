import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../duel/states/chain_response_mode.dart';
import '../ygo_sound_service.dart';
import 'ai_settings.dart';
import 'duel_room_renderer.dart';
import 'duel_server.dart';
import 'ygo_settings_state.dart';

export '../duel/states/chain_response_mode.dart';
export 'ai_settings.dart';
export 'duel_room_renderer.dart';
export 'duel_server.dart';
export 'ygo_settings_state.dart';

part 'ygo_settings_provider.g.dart';

const _kChainResponseMode = 'duel_settings.chain_response_mode';
const _kChainMultiSelect = 'duel_settings.chain_multi_select';
const _kMonster = 'duel_settings.auto_monster_position';
const _kSpellTrap = 'duel_settings.auto_spell_trap_position';
const _kSpectateJump = 'duel_settings.spectate_jump_to_current';
const _kReplaySpeed = 'duel_settings.replay_speed_factor';
const _kAutoHand = 'duel.auto_hand_enabled';
const _kAutoTurnOrder = 'duel.auto_turn_order_enabled';
const _kSound = 'home_settings.sound_enabled';
const _kRecordDuels = 'duel_settings.record_duels';
const _kAiServer233 = 'home_settings.ai_server_233';
const _kAiModel = 'home_settings.ai_model';
const _kRenderer = 'duel_room_renderer';
const _kServer = 'duel_settings.server';

/// 全局设置状态，带 SharedPreferences 持久化。
///
/// build() 先返回内存默认值，随后异步读盘并覆盖 state；
/// 读盘落定前的用户改动通过 copyWith 保留。
///
/// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。
@Riverpod(keepAlive: true)
class YgoSettingsNotifier extends _$YgoSettingsNotifier {
  Future<void>? _loadFuture;

  @override
  YgoSettingsState build() {
    _loadFuture ??= _load();
    return YgoSettingsState.defaults;
  }

  /// 等待磁盘设置加载完成（启动恢复设置时使用）。
  Future<void> ensureLoaded() => _loadFuture ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    state = state.copyWith(
      chainResponseMode:
          ChainResponseMode.values.asNameMap()[prefs.getString(
            _kChainResponseMode,
          )] ??
          state.chainResponseMode,
      chainMultiSelect:
          prefs.getBool(_kChainMultiSelect) ?? state.chainMultiSelect,
      autoMonsterPosition:
          prefs.getBool(_kMonster) ?? state.autoMonsterPosition,
      autoSpellTrapPosition:
          prefs.getBool(_kSpellTrap) ?? state.autoSpellTrapPosition,
      spectateJumpToCurrent:
          prefs.getBool(_kSpectateJump) ?? state.spectateJumpToCurrent,
      replaySpeedFactor:
          prefs.getDouble(_kReplaySpeed) ?? state.replaySpeedFactor,
      autoHand: prefs.getBool(_kAutoHand) ?? state.autoHand,
      autoTurnOrder: prefs.getBool(_kAutoTurnOrder) ?? state.autoTurnOrder,
      soundEnabled: prefs.getBool(_kSound) ?? state.soundEnabled,
      recordDuels: prefs.getBool(_kRecordDuels) ?? state.recordDuels,
      symmetricDuelLayout: prefs.getBool('duel.symmetric_layout') ?? false,
      aiServer233: prefs.getBool(_kAiServer233) ?? state.aiServer233,
      aiModel:
          AiModel.values[(prefs.getInt(_kAiModel) ?? state.aiModel.index).clamp(
            0,
            AiModel.values.length - 1,
          )],
      duelRoomRenderer:
          DuelRoomRenderer.values.asNameMap()[prefs.getString(_kRenderer)] ??
          state.duelRoomRenderer,
      duelServer:
          DuelServerPreference.values.asNameMap()[prefs.getString(_kServer)] ??
          state.duelServer,
    );
  }

  void setChainResponseMode(ChainResponseMode value) {
    state = state.copyWith(chainResponseMode: value);
    _persistString(_kChainResponseMode, value.name);
  }

  void setChainMultiSelect(bool value) {
    state = state.copyWith(chainMultiSelect: value);
    _persistBool(_kChainMultiSelect, value);
  }

  void setAutoMonsterPosition(bool value) {
    state = state.copyWith(autoMonsterPosition: value);
    _persistBool(_kMonster, value);
  }

  void setAutoSpellTrapPosition(bool value) {
    state = state.copyWith(autoSpellTrapPosition: value);
    _persistBool(_kSpellTrap, value);
  }

  void setSpectateJumpToCurrent(bool value) {
    state = state.copyWith(spectateJumpToCurrent: value);
    _persistBool(_kSpectateJump, value);
  }

  void setReplaySpeedFactor(double value) {
    state = state.copyWith(replaySpeedFactor: value);
    _persistDouble(_kReplaySpeed, value);
  }

  void setAutoHand(bool value) {
    state = state.copyWith(autoHand: value);
    _persistBool(_kAutoHand, value);
  }

  void setAutoTurnOrder(bool value) {
    state = state.copyWith(autoTurnOrder: value);
    _persistBool(_kAutoTurnOrder, value);
  }

  void setSoundEnabled(bool value) {
    state = state.copyWith(soundEnabled: value);
    YgoSoundService.enabled = value;
    _persistBool(_kSound, value);
  }

  void setSymmetricDuelLayout(bool value) {
    state = state.copyWith(symmetricDuelLayout: value);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool('duel.symmetric_layout', value),
    );
  }

  void setRecordDuels(bool value) {
    state = state.copyWith(recordDuels: value);
    _persistBool(_kRecordDuels, value);
  }

  void setAiServer233(bool value) {
    state = state.copyWith(aiServer233: value);
    _persistBool(_kAiServer233, value);
  }

  void setAiModel(AiModel value) {
    state = state.copyWith(aiModel: value);
    _persistInt(_kAiModel, value.index);
  }

  void setDuelRoomRenderer(DuelRoomRenderer value) {
    state = state.copyWith(duelRoomRenderer: value);
    _persistString(_kRenderer, value.name);
  }

  void setDuelServer(DuelServerPreference value) {
    if (kIsWeb) return;
    state = state.copyWith(duelServer: value);
    _persistString(_kServer, value.name);
  }

  Future<void> _persistBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _persistDouble(String key, double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(key, value);
  }

  Future<void> _persistInt(String key, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, value);
  }

  Future<void> _persistString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}
