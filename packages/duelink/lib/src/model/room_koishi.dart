import 'room_233.dart';

/// 复用客户端的房间串编码，单独映射 Koishi 时间和服务端卡表策略。
abstract final class KoishiRoomPassword {
  static int _timeToken(int seconds) {
    if (seconds < 0 || seconds > 999 || (seconds > 0 && seconds < 60)) {
      throw ArgumentError.value(seconds, 'timeLimit', 'Koishi 支持 0 或 60～999 秒');
    }
    // Koishi 将 1～60 按分钟解释；显式发送包括默认值在内的所有时限。
    // Koishi 公共服默认 240 秒，与本地规则面板默认 180 秒不同。
    return seconds > 0 && seconds % 60 == 0 ? seconds ~/ 60 : seconds;
  }

  static List<String> _additionalRules(
    int mode,
    int startLp,
    int rule,
    bool autoDeath,
  ) => [
    if (mode == 2 && startLp == 8000) 'LP8000',
    if (rule == 3) 'DIY',
    if (autoDeath) 'DH40',
  ];

  static String encodeRoomPassword({
    String roomName = '',
    int mode = 0,
    int duelRule = 5,
    int rule = 0,
    int timeLimit = 180,
    int startLp = 8000,
    int startHand = 5,
    int drawCount = 1,
    bool noCheckDeck = false,
    bool noShuffleDeck = false,
    bool noBanlist = false,
    bool autoDeath = false,
  }) => Room233Password.encodeRoomPassword(
    roomName: roomName,
    mode: mode,
    duelRule: duelRule,
    rule: rule == 5 ? 2 : rule,
    timeLimit: _timeToken(timeLimit),
    startLp: startLp,
    startHand: startHand,
    drawCount: drawCount,
    noCheckDeck: noCheckDeck,
    noShuffleDeck: noShuffleDeck,
    lfTableIndex: noBanlist ? 0 : -1,
    additionalRules: _additionalRules(mode, startLp, rule, autoDeath),
  );

  static String encodeAiHostPassword({
    int mode = 1,
    int duelRule = 5,
    int rule = 0,
    int timeLimit = 180,
    int startLp = 8000,
    int startHand = 5,
    int drawCount = 1,
    bool noCheckDeck = false,
    bool noShuffleDeck = false,
    bool noBanlist = false,
  }) {
    final value = Room233Password.encodeAiHostPassword(
      mode: mode,
      duelRule: duelRule,
      rule: rule == 5 ? 2 : rule,
      timeLimit: _timeToken(timeLimit),
      startLp: startLp,
      startHand: startHand,
      drawCount: drawCount,
      noCheckDeck: noCheckDeck,
      noShuffleDeck: noShuffleDeck,
      lfTableIndex: noBanlist ? 0 : -1,
      additionalRules: _additionalRules(mode, startLp, rule, false),
    );
    return value.length <= 20 ? value : '';
  }
}
