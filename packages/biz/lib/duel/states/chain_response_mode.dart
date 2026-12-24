import 'package:duelink/duelink.dart';

/// 只决定是否放弃本机的可选 MSG_SELECT_CHAIN，不影响效果确认等其他题型。
enum ChainResponseMode {
  always,
  smart,
  off;

  bool shouldPass(MsgSelectChain msg, {required bool ownLastLink}) {
    if (msg.forced || msg.chains.any((option) => option.isForced)) return false;
    return switch (this) {
      always => false,
      smart => ownLastLink && msg.specialCount == 0,
      off => true,
    };
  }
}
