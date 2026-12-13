/// idle 窗口里「哪些场上卡现在能发动效果」→ 卡槽 key 集合。
///
/// 表现层（3D 立牌）靠它在卡右上角点红点。手牌不再参与：常驻操作提示条
/// 已经写明「发动 N」，手卡再挂一排红点被反馈为多余，已移除。
library;

import 'package:duelink/duelink.dart'
    show CARD_ZONE_MZONE, CARD_ZONE_SZONE, IdleCmdType;

import '../duel/states/select_state.dart';
import 'field_zone_key.dart';

/// 可发动效果的场上卡槽 key（怪兽区 / 魔陷区；额外怪兽区是 MZONE 5/6）。
Set<String> activatableFieldKeys(SelectState select) => {
  for (final action in select.selectedIdleActions)
    if (action.type == IdleCmdType.activate &&
        (action.location == CARD_ZONE_MZONE ||
            action.location == CARD_ZONE_SZONE))
      zoneKeyOf(action.controller, action.location, action.locationSequence),
};
