/// 场地顶部/中部的短提醒（不回包、不阻塞对局）。
///
/// 用于 MSG_MISSED_EFFECT / MSG_CHAIN_NEGATED / MSG_SHOW_HINT 等只展示的
/// 协议消息，区别于 [SelectPrompt] 的必答选择窗口。
enum DuelNoticeKind { info, success, warning, danger }

class DuelNotice {
  const DuelNotice({
    required this.id,
    required this.text,
    this.kind = DuelNoticeKind.info,
  });

  final int id;
  final String text;
  final DuelNoticeKind kind;

  @override
  String toString() => 'DuelNotice($id, $kind, $text)';
}
