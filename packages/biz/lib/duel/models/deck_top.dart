/// 卡组顶信息（MSG_DECK_TOP）。
///
/// isReversed 表示这张顶卡处于翻转/公开状态；卡组通常里侧，只有
/// 被效果公开/翻转时才会有可见顶卡。
class DeckTopInfo {
  const DeckTopInfo({required this.code, this.isReversed = false});

  final int code;
  final bool isReversed;

  @override
  String toString() => 'DeckTopInfo(code:$code reversed:$isReversed)';
}
