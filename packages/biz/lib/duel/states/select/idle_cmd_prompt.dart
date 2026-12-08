part of 'select_prompt.dart';

/// MSG_SELECT_IDLECMD：主要阶段空闲指令题面
/// （发动/召唤/盖放/转阶段等），由阶段菜单与手牌/场上操作承载。
///
/// 无自有字段：提示文案 / 序号 / 可取消性是作答槽位元数据，在
/// [SelectState] 上。
final class IdleCmdPrompt extends SelectPrompt {
  const IdleCmdPrompt();
}
