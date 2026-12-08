part of 'select_prompt.dart';

/// MSG_SELECT_YES_NO：一般的是/否确认。
///
/// 无自有字段：提示文案 / 序号 / 可取消性是作答槽位元数据，在
/// [SelectState] 上。
final class YesNoPrompt extends SelectPrompt {
  const YesNoPrompt();
}
