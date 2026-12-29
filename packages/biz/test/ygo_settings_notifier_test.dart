import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/duel/states/chain_response_mode.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('未保存偏好时默认自动选位、智能响应、观战跳到当前局面', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(ygoSettingsProvider.notifier).ensureLoaded();
    final settings = container.read(ygoSettingsProvider);
    expect(settings.autoMonsterPosition, isTrue);
    expect(settings.autoSpellTrapPosition, isTrue);
    expect(settings.chainResponseMode, ChainResponseMode.smart);
    expect(settings.spectateJumpToCurrent, isTrue);
  });

  test('YgoSettingsNotifier 从 SharedPreferences 加载并在 setter 中持久化', () async {
    SharedPreferences.setMockInitialValues({
      'duel_settings.chain_response_mode': 'smart',
      'duel_settings.chain_multi_select': true,
      'duel_settings.auto_monster_position': true,
      'duel_settings.auto_spell_trap_position': true,
      'duel_settings.spectate_jump_to_current': true,
      'duel_settings.replay_speed_factor': 2.0,
      'duel.auto_hand_enabled': true,
      'duel.auto_turn_order_enabled': true,
      'home_settings.sound_enabled': false,
      'home_settings.ai_server_233': true,
      'home_settings.ai_model': 2,
      'duel_room_renderer': 'room3d',
    });
    addTearDown(() => YgoSoundService.enabled = true);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(ygoSettingsProvider), YgoSettingsState.defaults);
    await pumpEventQueue();
    expect(
      container.read(ygoSettingsProvider),
      const YgoSettingsState(
        chainResponseMode: ChainResponseMode.smart,
        chainMultiSelect: true,
        autoMonsterPosition: true,
        autoSpellTrapPosition: true,
        spectateJumpToCurrent: true,
        replaySpeedFactor: 2.0,
        autoHand: true,
        autoTurnOrder: true,
        soundEnabled: false,
        aiServer233: true,
        aiModel: AiModel.remote,
        duelRoomRenderer: DuelRoomRenderer.room3d,
      ),
    );

    final notifier = container.read(ygoSettingsProvider.notifier);
    notifier
      ..setChainResponseMode(ChainResponseMode.off)
      ..setChainMultiSelect(false)
      ..setAutoMonsterPosition(false)
      ..setAutoSpellTrapPosition(false)
      ..setSpectateJumpToCurrent(false)
      ..setReplaySpeedFactor(0.5)
      ..setAutoHand(false)
      ..setAutoTurnOrder(false)
      ..setSoundEnabled(true)
      ..setAiServer233(false)
      ..setAiModel(AiModel.onDevice)
      ..setDuelRoomRenderer(DuelRoomRenderer.room2d);
    await pumpEventQueue();

    expect(
      container.read(ygoSettingsProvider),
      const YgoSettingsState(
        chainResponseMode: ChainResponseMode.off,
        autoMonsterPosition: false,
        autoSpellTrapPosition: false,
        spectateJumpToCurrent: false,
        replaySpeedFactor: 0.5,
        aiServer233: false,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('duel_settings.chain_response_mode'), 'off');
    expect(prefs.getBool('duel_settings.chain_multi_select'), isFalse);
    expect(prefs.getBool('duel_settings.auto_monster_position'), isFalse);
    expect(prefs.getBool('duel_settings.auto_spell_trap_position'), isFalse);
    expect(prefs.getBool('duel_settings.spectate_jump_to_current'), isFalse);
    expect(prefs.getDouble('duel_settings.replay_speed_factor'), 0.5);
    expect(prefs.getBool('duel.auto_hand_enabled'), isFalse);
    expect(prefs.getBool('duel.auto_turn_order_enabled'), isFalse);
    expect(prefs.getBool('home_settings.sound_enabled'), isTrue);
    expect(prefs.getBool('home_settings.ai_server_233'), isFalse);
    expect(prefs.getInt('home_settings.ai_model'), 0);
    expect(prefs.getString('duel_room_renderer'), 'room2d');
    expect(YgoSoundService.enabled, isTrue);
  });
}
