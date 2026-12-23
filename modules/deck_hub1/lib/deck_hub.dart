/// deck_hub1 —— 卡组中心模块：卡组市场（MDPro3 卡组广场）+
/// 我的卡组 + 全新组卡编辑器。库模块，由宿主路由挂载。
library;

import 'src/deck_hub_page.dart' show DeckHubPage;
import 'src/editor/deck_editor_page.dart' show DeckEditorPage;

export 'src/deck_hub_page.dart';
export 'src/editor/deck_editor_page.dart';

DeckEditorPage createDeckEditorPage(Map<String, Object?>? extra) {
  return DeckEditorPage(args: extra);
}

DeckHubPage createDeckHubPage(Map<String, Object?>? extra) {
  return const DeckHubPage();
}
