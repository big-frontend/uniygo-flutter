import 'package:duelink/duelink.dart';

import '../../config/servers.dart';
import '../models/room_rule_config.dart';

/// Koishi 卡表目录独立于 233，公开参数仅选择服务器默认或无禁限。
const koishiBanlistLabels = ['服务器默认', '无禁限'];

String communityRoomPassword(
  DuelEnvironment environment,
  RoomRuleConfig config, {
  required String roomName,
  int lfTableIndex = -1,
  bool ai = false,
}) {
  if (environment == DuelEnvironment.koishi) {
    if (ai) {
      return KoishiRoomPassword.encodeAiHostPassword(
        mode: config.mode,
        duelRule: config.duelRuleValue,
        rule: config.rule,
        timeLimit: config.timeLimitValue,
        startLp: config.startLpValue,
        startHand: config.startHandValue,
        drawCount: config.drawCountValue,
        noCheckDeck: config.noCheck,
        noShuffleDeck: config.noShuffle,
        noBanlist: config.koishiNoBanlist,
      );
    }
    return KoishiRoomPassword.encodeRoomPassword(
      roomName: roomName,
      mode: config.mode,
      duelRule: config.duelRuleValue,
      rule: config.rule,
      timeLimit: config.timeLimitValue,
      startLp: config.startLpValue,
      startHand: config.startHandValue,
      drawCount: config.drawCountValue,
      noCheckDeck: config.noCheck,
      noShuffleDeck: config.noShuffle,
      noBanlist: config.koishiNoBanlist,
      autoDeath: config.autoDeath,
    );
  }
  if (environment != DuelEnvironment.mercury233) {
    throw ArgumentError.value(environment, 'environment');
  }
  if (ai) {
    return Room233Password.encodeAiHostPassword(
      lfTableIndex: lfTableIndex,
      mode: config.mode,
      duelRule: config.duelRuleValue,
      rule: config.rule,
      timeLimit: config.timeLimitValue,
      startLp: config.startLpValue,
      startHand: config.startHandValue,
      drawCount: config.drawCountValue,
      noCheckDeck: config.noCheck,
      noShuffleDeck: config.noShuffle,
    );
  }
  return Room233Password.encodeRoomPassword(
    roomName: roomName,
    lfTableIndex: lfTableIndex,
    mode: config.mode,
    duelRule: config.duelRuleValue,
    rule: config.rule,
    timeLimit: config.timeLimitValue,
    startLp: config.startLpValue,
    startHand: config.startHandValue,
    drawCount: config.drawCountValue,
    noCheckDeck: config.noCheck,
    noShuffleDeck: config.noShuffle,
  );
}
