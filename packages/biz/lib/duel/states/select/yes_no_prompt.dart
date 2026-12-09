part of 'select_prompt.dart';

/// MSG_SELECT_YES_NO：一般的是/否确认。
///
/// 无自有字段：提示文案 / 序号 / 可取消性是作答槽位元数据，在
/// [SelectState] 上。
final class YesNoPrompt extends SelectPrompt {
  const YesNoPrompt();

  /// 交互不在手牌/场上（由弹窗或阶段菜单承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';
}
