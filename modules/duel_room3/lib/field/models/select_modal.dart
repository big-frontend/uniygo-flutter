/// 选择窗口的呈现模型：弹窗种类 + 就地选择栏的动作按钮。
///
/// 判定逻辑在 `util/select_dispatch.dart`（纯函数，可单测）；
/// 这里只放枚举，供 `widgets/selector/duel_select_overlay.dart` 消费。
library;

/// modal 弹窗的种类分发（仅当选择窗口不可就地选择时才出现 modal）。
enum SelectModalKind {
  none,
  yesNo,
  option,
  position,
  announceCard,
  cardGrid,
  counter,
  sort,
}

/// 就地选择栏的动作按钮种类。
enum InlineSelectAction { none, confirm, finish }
