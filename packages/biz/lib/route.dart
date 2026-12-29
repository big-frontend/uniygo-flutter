abstract final class Routes {
  /// 开屏（启动入口）。
  static const splash = '/splash';

  /// 登录（MyCard 账号密码 / 游客分流）。
  static const login = '/login';

  /// 主页（登录后的主入口）。
  static const home = '/home';

  /// 建房（匹配 / 好友对战 / 练习 / 自由房间）。
  static const createRoom = '/create-room';
  static const duelRoom = '/duel-room';
  static const duelRoomPreview = '/duel-room-preview';
  static const duelRoom2Preview = '/duel-room2-preview';
  static const duelRoom3Preview = '/duel-room3-preview';
  static const cardLive = '/card-live';
  static const deckHub = '/deck-hub';
  static const deckEditor = '/deck-editor';

  /// 卡池（全卡检索/筛选/详情，只读）。
  static const cardPool = '/card-pool';

  /// 卡包（YGOPRODeck 卡包浏览与卡包内卡片，只读）。
  static const cardPack = '/card-pack';
  static const settings = '/settings';
  static const replays = '/replays';
  static const replay = '/replays/play';
}
