import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/create_room/models/mode_models.dart';
import 'package:uniygopro/create_room/models/room_rule_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('冷启动恢复当前模式和各模式规则，同一模式重复建房也会落盘', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = ModeSelection.forTesting();
    await first.restore(preferences: prefs);
    final single = DuelModes.friendEntries[0];
    final tag = DuelModes.friendEntries[2];
    first.rememberRoom(single, const RoomRuleConfig(time: 420, lp: 9000));
    first.rememberRoom(tag, const RoomRuleConfig(mode: 2, time: 600));
    first.rememberRoom(tag, const RoomRuleConfig(mode: 2, time: 500));
    await first.saved;
    final restarted = ModeSelection.forTesting();
    await restarted.restore(preferences: prefs);
    expect(restarted.current.id, tag.id);
    expect(restarted.configFor(single).time, 420);
    expect(restarted.configFor(single).lp, 9000);
    expect(restarted.configFor(tag).time, 500);
    expect(restarted.configFor(tag).lp, 16000);
    restarted.select(single);
    await restarted.saved;
    final again = ModeSelection.forTesting();
    await again.restore(preferences: prefs);
    expect(again.current.id, single.id);
  });
  test('损坏本地记录不阻断启动', () async {
    SharedPreferences.setMockInitialValues({ModeSelection.storageKey: '{bad'});
    final selection = ModeSelection.forTesting();
    await selection.restore();
    expect(selection.current, DuelModes.matchEntries.first);
  });

  test('好友默认单局，快捷建房保留各模式独立规则', () {
    expect(DuelModes.tabs[1].defaultEntry.id, 'friend-single');
    final selection = ModeSelection.instance;
    final single = DuelModes.friendEntries[0];
    final tag = DuelModes.friendEntries[2];
    selection.rememberRoom(single, const RoomRuleConfig(time: 420, lp: 9000));
    expect(selection.current, single);
    selection.rememberRoom(tag, const RoomRuleConfig(mode: 2, time: 600));
    expect(selection.current, tag);
    expect(selection.configFor(single).time, 420);
    expect(selection.configFor(single).lp, 9000);
    expect(selection.configFor(tag).lp, 16000);
    selection.select(single);
    expect(selection.configFor(selection.current).time, 420);
  });
}
