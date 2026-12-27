/// deck_hub1 —— 卡组中心模块：卡组市场（MDPro3 卡组广场）+
/// 我的卡组 + 全新组卡编辑器。库模块，由宿主路由挂载。
library;

import 'src/card_pack/card_pack_page.dart' show CardPackPage;
import 'src/card_pool/card_pool_page.dart' show CardPoolPage;
import 'src/deck_hub_page.dart' show DeckHubPage;
import 'src/editor/deck_editor_page.dart' show DeckEditorPage;

export 'src/card_pack/card_pack_page.dart';
export 'src/card_pool/card_pool_page.dart';
export 'src/deck_hub_page.dart';
export 'src/editor/deck_editor_page.dart';

DeckEditorPage createDeckEditorPage(Map<String, Object?>? extra) {
  return DeckEditorPage(args: extra);
}

DeckHubPage createDeckHubPage(Map<String, Object?>? extra) {
  return const DeckHubPage();
}

CardPoolPage createCardPoolPage() {
  return const CardPoolPage();
}

CardPackPage createCardPackPage() {
  return const CardPackPage();
}
