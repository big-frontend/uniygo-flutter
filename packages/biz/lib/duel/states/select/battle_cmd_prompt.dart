part of 'select_prompt.dart';

/// MSG_SELECT_BATTLE_CMD：战斗阶段指令题面
/// （攻击宣言/进入 M2/EP 等），由阶段菜单与场上操作承载。
///
/// 无自有字段：提示文案 / 序号 / 可取消性是作答槽位元数据，在
/// [SelectState] 上。
final class BattleCmdPrompt extends SelectPrompt {
  const BattleCmdPrompt();

  /// 交互不在手牌/场上（由弹窗或阶段菜单承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';
}
