part of 'select_prompt.dart';

/// MSG_ANNOUNCE_CARD：宣言一个卡名（输入检索后选定，如「禁止令」）。
/// 候选卡码不在题面上，由 SelectState.announceCardDeclarableCodes 承载。
///
/// 无自有字段：提示文案 / 序号 / 可取消性是作答槽位元数据，在
/// [SelectState] 上。
final class AnnounceCardPrompt extends SelectPrompt {
  const AnnounceCardPrompt();

  /// 交互不在手牌/场上（由弹窗或阶段菜单承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';
}
