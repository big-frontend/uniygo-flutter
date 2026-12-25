import 'package:duelink/duelink.dart';

import '../../config/servers.dart';
import '../models/room_rule_config.dart';
import 'banlist_util.dart';


/// 规则面板当前环境的禁限卡表选项。
List<String> communityBanlistLabels(DuelEnvironment environment) => BanlistUtil.getMercury233Labels();

/// 规则面板当前环境的「无禁限」选项下标。
int communityNoBanlistIndex(DuelEnvironment environment) => BanlistUtil.noBanlistIndex;

/// 规则面板禁限选项下标 → 房间串禁限序号。
///
/// >0 → LFn，0 → NF，-1 → 不写禁限 token（走服务器默认）。
int communityLfTableIndex(DuelEnvironment environment, int banlist) {
  return BanlistUtil.mercury233IndexAt(banlist);
}

/// 统一生成 Koishi / 233 共用的 SRVPro 房间密码或 AI 主机密码。
String communityRoomPassword(
  DuelEnvironment environment,
  RoomRuleConfig config, {
  required String roomName,
  int? lfTableIndex,
  bool ai = false,
}) {
  final lfIndex =
      lfTableIndex ?? communityLfTableIndex(environment, config.banlist);
  if (ai) {
    return Room233Password.encodeAiHostPassword(
      lfTableIndex: lfIndex,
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
    lfTableIndex: lfIndex,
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
