import 'package:biz/service_singleton.dart';
import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/deck_info.dart';

import 'card_search_filter.dart';
import 'editor_controller.dart';
import 'editor_rules.dart';
import '../deck_theme.dart';
import '../widgets/banlist_badge.dart';
import '../widgets/deck_zone_grid.dart';

/// 怪兽属性筛选选项（值 = attribute 位掩码）。
const List<(String, int)> _attributeOptions = [
  ('地', 0x01),
  ('水', 0x02),
  ('炎', 0x04),
  ('风', 0x08),
  ('光', 0x10),
  ('暗', 0x20),
  ('神', 0x40),
];

/// 怪兽种族筛选选项（值 = race 位掩码）。
const List<(String, int)> _raceOptions = [
  ('战士', 0x1),
  ('魔法师', 0x2),
  ('天使', 0x4),
  ('恶魔', 0x8),
  ('不死', 0x10),
  ('机械', 0x20),
  ('水族', 0x40),
  ('炎族', 0x80),
  ('岩石', 0x100),
  ('鸟兽', 0x200),
  ('植物', 0x400),
  ('昆虫', 0x800),
  ('雷族', 0x1000),
  ('龙', 0x2000),
  ('兽', 0x4000),
  ('兽战士', 0x8000),
  ('恐龙', 0x10000),
  ('鱼', 0x20000),
  ('海龙', 0x40000),
  ('爬虫类', 0x80000),
  ('念动力', 0x100000),
  ('幻神', 0x200000),
  ('创造神', 0x400000),
  ('幻龙', 0x800000),
  ('电子界', 0x1000000),
  ('幻兽神', 0x2000000),
];

/// 额外卡种类（值 = type 标志位）。
const List<(String, int)> _extraTypeOptions = [
  ('融合', 0x40),
  ('同调', 0x2000),
  ('超量', 0x800000),
  ('连接', 0x4000000),
];

/// 魔法子类（值 0 = 通常魔法，其余为 type 标志位）。
const List<(String, int)> _spellTypeOptions = [
  ('通常', 0),
  ('速攻', 0x10000),
  ('永续', 0x20000),
  ('装备', 0x40000),
  ('场地', 0x80000),
  ('仪式', 0x80),
];

/// 陷阱子类（值 0 = 通常陷阱，其余为 type 标志位）。
const List<(String, int)> _trapTypeOptions = [
  ('通常', 0),
  ('永续', 0x20000),
  ('反击', 0x100000),
  ('陷阱怪兽', 0x100),
];

/// Pure 844×390 editor scaffold used by the page and layout tests.
class DeckEditorCanvasLayout extends StatelessWidget {
  const DeckEditorCanvasLayout({
    super.key,
    required this.header,
    required this.pool,
    required this.deck,
    required this.detail,
  });

  final Widget header;
  final Widget pool;
  final Widget deck;
  final Widget detail;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        child: ColoredBox(color: DeckCenterTheme.background),
      ),
      Positioned(
        key: const Key('deck-editor-header'),
        left: 0,
        top: 0,
        width: 844,
        height: 45,
        child: header,
      ),
      _panel(const Key('deck-editor-pool'), 16, 300, pool),
      _panel(const Key('deck-editor-deck'), 328, 306, deck),
      _panel(const Key('deck-editor-detail'), 646, 182, detail),
    ],
  );

  static Widget _panel(Key key, double left, double width, Widget child) {
    return Positioned(
      key: key,
      left: left,
      top: 56,
      width: width,
      height: 318,
      child: DecoratedBox(
        decoration: DeckCenterTheme.panelDecoration(),
        child: ClipRect(child: child),
      ),
    );
  }
}

/// 全新组卡编辑器：三栏布局（卡池 | 卡组 | 详情），MDPro3 风格暗色科技风。
///
/// - 左栏卡池：搜索框 + 禁限环境/卡表选择 + 结果网格（右上「+」加卡，单击看详情）
/// - 中栏卡组：主/额外/副三区网格（右上「×」减卡，单击看详情），计数与校验实时显示
/// - 右栏详情：当前选中卡大图 + 禁限状态 + 效果文本（点任意卡更新）
class DeckEditorPage extends ConsumerStatefulWidget {
  const DeckEditorPage({super.key, this.args});

  /// 路由会话参数（通用 Map，键与旧 deck_hub2 的 DeckEditorPage 对齐）：
  /// - `initialDeckName`：进入时载入的卡组名；
  /// - `noCheckDeck` + `lfTableHash`：等待室校验会话；
  /// - `lockDeckSelection`：锁定卡组切换；
  /// - `lockDeckName`：锁定卡组重命名。
  final Map<String, Object?>? args;

  @override
  ConsumerState<DeckEditorPage> createState() => _DeckEditorPageState();
}

class _DeckEditorPageState extends ConsumerState<DeckEditorPage> {
  final _searchController = TextEditingController();
  Map<String, Object?>? _args;
  Map<String, Object?>? _lastSaveResult;
  bool _lockDeckName = false;
  CardInfo? _focusedCard;

  /// 详情焦点是否来自卡组（true = 卡组 → 显示「×」移出；false = 卡池 → 显示「+」加入）。
  bool _focusedFromDeck = false;

  /// 焦点卡来自卡组时所在的分区（用于「×」移出）。
  DeckZone? _focusedZone;

  /// 详情异步取卡的请求序号，用于丢弃过期结果（快速连点时避免旧结果覆盖新卡）。
  int _detailRequestSeq = 0;

  /// 详情是否正在异步取卡（缓存未命中时）。
  bool _detailLoading = false;

  /// 当前卡组页签。
  DeckZone _activeZone = DeckZone.main;

  @override
  void initState() {
    super.initState();
    _args = widget.args;
    _lockDeckName = _args?['lockDeckName'] == true;
    // 编辑器自带独立 ProviderScope；路由参数在首帧后异步加载卡组/卡表。
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    final controller = ref.read(editorControllerProvider.notifier);
    final data = ServiceSingleton.instance.dataService;
    final initialName = _args?['initialDeckName'];
    if (initialName is String && initialName.isNotEmpty) {
      DeckInfo? deck;
      try {
        deck = await data.loadDeck(initialName);
      } catch (_) {
        deck = null;
      }
      if (!mounted) return;
      if (deck != null) {
        controller.loadDeck(deck);
      } else {
        controller.newDeck();
        if (!_lockDeckName) controller.rename(initialName);
      }
    } else {
      // 路由会话没有指定初始卡组：每次进入从空白卡组开始，不沿用上次编辑状态
      // （editorControllerProvider 是 keepAlive，可能跨页面保留）。
      controller.newDeck();
    }
    // 加载禁限卡表（默认 OCG 环境，可在左栏切换 408）。
    await controller.loadBanlists();
    if (!mounted) return;
    final noCheck = _args?['noCheckDeck'];
    final lfHash = _args?['lfTableHash'];
    if (noCheck != null && lfHash is int) {
      controller.selectBanlist(lfHash);
    }
    // 默认选中「怪兽」大类，初始即展示怪兽卡池。
    await controller.search('');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);
    final canPop = Navigator.of(context).canPop();
    return PopScope<Object?>(
      canPop: !canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !canPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: DeckCenterTheme.background,
        body: SafeArea(
          child: DeckDesignCanvas(
            child: DeckEditorCanvasLayout(
              header: _buildHeader(state, controller),
              pool: _buildPool(state, controller),
              deck: _buildDeck(state, controller),
              detail: _buildDetail(controller),
            ),
          ),
        ),
      ),
    );
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      context.pop(_lastSaveResult);
      return;
    }
    context.go('/');
  }

  Widget _buildHeader(EditorState state, EditorController controller) {
    final warningCount =
        state.structuralErrors.length + state.banlistErrors.length;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: DeckCenterTheme.border)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('deck-editor-back'),
            padding: const EdgeInsets.only(left: 13),
            onPressed: _handleBack,
            icon: const Icon(
              Icons.arrow_back,
              size: 14,
              color: DeckCenterTheme.muted,
            ),
          ),
          SizedBox(
            width: 320,
            child: _DeckNameField(
              name: state.deck.name,
              readOnly: _lockDeckName,
              onSubmitted: _lockDeckName ? (_) {} : controller.rename,
            ),
          ),
          const Spacer(),
          Text(
            warningCount == 0 ? '卡组校验通过' : '可保存草稿 · $warningCount 项规则提示',
            style: DeckCenterTheme.textStyle(
              7,
              color: warningCount == 0
                  ? DeckCenterTheme.green
                  : DeckCenterTheme.gold,
            ),
          ),
          const SizedBox(width: 80),
          SizedBox(
            width: 102,
            height: 28,
            child: FilledButton(
              key: const Key('deck-editor-save'),
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: DeckCenterTheme.cyan,
                foregroundColor: DeckCenterTheme.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              onPressed: () => _save(context, controller),
              child: const Text('保存', style: TextStyle(fontSize: 9)),
            ),
          ),
          const SizedBox(width: 18),
        ],
      ),
    );
  }

  Widget _buildPool(EditorState state, EditorController controller) {
    return Column(
      children: [
        SizedBox(
          height: 30,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 11),
              child: Text('卡池', style: DeckCenterTheme.textStyle(10)),
            ),
          ),
        ),
        _buildSearchAndBanlistBar(state, controller),
        _buildFilterBar(state, controller),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: state.searching
                ? const Text(
                    '搜索中…',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  )
                : Text(
                    '共 ${state.searchResults.length} 张卡',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
          ),
        ),
        Expanded(
          child: state.searching
              ? const Center(child: CircularProgressIndicator())
              : state.searchResults.isEmpty
              ? const Center(
                  child: Text(
                    '搜索卡名开始组卡',
                    style: TextStyle(color: Colors.white38),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(10),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 76,
                    childAspectRatio: 59 / 86,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: state.searchResults.length,
                  itemBuilder: (context, index) {
                    final info = state.searchResults[index];
                    return _PoolCard(
                      info: info,
                      inDeckCount: state.deck.countOf(info.code),
                      banlistStatus: controller.banlistStatusOf(info.code),
                      onAdd: () => _addCard(controller, info),
                      onTap: () => setState(() {
                        _focusedCard = info;
                        _focusedFromDeck = false;
                        _focusedZone = null;
                        _detailLoading = false;
                      }),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _addCard(EditorController controller, CardInfo info) {
    final result = controller.addCard(info);
    if (result != AddCardResult.ok) {
      final message = switch (result) {
        AddCardResult.copyLimitExceeded => '同名卡最多 3 张',
        AddCardResult.zoneFull => '目标区域已满',
        AddCardResult.wrongZone => '该卡不能加入此区域',
        AddCardResult.ok => '',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 900),
        ),
      );
    }
  }

  Future<void> _showCardInfo(int code, {DeckZone? zone}) async {
    final seq = ++_detailRequestSeq;
    final cached = ServiceSingleton.instance.dataService.getCardCached(code);
    setState(() {
      _focusedCard = cached;
      _focusedFromDeck = zone != null;
      _focusedZone = zone;
      _detailLoading = cached == null;
    });
    if (cached != null) return;
    // 缓存未命中（例如从卡池刚加进卡组的卡）：异步取卡并写缓存，下次点击即秒开。
    try {
      final info = await ServiceSingleton.instance.dataService.getCard(code);
      if (!mounted || seq != _detailRequestSeq) return;
      setState(() {
        _focusedCard = info;
        _detailLoading = false;
      });
    } catch (_) {
      if (mounted && seq == _detailRequestSeq) {
        setState(() => _detailLoading = false);
      }
    }
  }

  /// 搜索框 + 禁限卡环境（OCG/408）+ 禁限卡表选择 + 禁限卡表入口，同一行。
  Widget _buildSearchAndBanlistBar(
    EditorState state,
    EditorController controller,
  ) {
    final selectedHash =
        state.availableBanlists.any((t) => t.hash == state.selectedBanlistHash)
        ? state.selectedBanlistHash
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 172,
                height: 28,
                child: TextField(
                  key: const Key('deck-editor-search'),
                  controller: _searchController,
                  style: DeckCenterTheme.textStyle(8),
                  decoration: InputDecoration(
                    hintText: '搜索卡名…',
                    hintStyle: DeckCenterTheme.textStyle(
                      8,
                      color: DeckCenterTheme.faint,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    filled: true,
                    fillColor: DeckCenterTheme.panelAlt,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                      borderSide: BorderSide(color: DeckCenterTheme.border),
                    ),
                  ),
                  onChanged: controller.search,
                ),
              ),
              const SizedBox(width: 8),
              _envButton('OCG', 0, state, controller),
              const SizedBox(width: 6),
              _envButton('408', 1, state, controller),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 26,
            padding: const EdgeInsets.only(left: 8),
            decoration: DeckCenterTheme.panelDecoration(
              color: DeckCenterTheme.panelAlt,
            ),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: selectedHash,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: DeckCenterTheme.panelAlt,
                      style: DeckCenterTheme.textStyle(7),
                      hint: Text(
                        state.loadingBanlists ? '加载禁限卡表中…' : '选择禁限卡表',
                        style: DeckCenterTheme.textStyle(
                          7,
                          color: DeckCenterTheme.muted,
                        ),
                      ),
                      items: state.availableBanlists
                          .map(
                            (t) => DropdownMenuItem<int>(
                              value: t.hash,
                              child: Text(
                                t.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: state.loadingBanlists
                          ? null
                          : controller.selectBanlist,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(52, 26),
                    textStyle: DeckCenterTheme.textStyle(7),
                  ),
                  onPressed: state.selectedBanlistHash == null
                      ? null
                      : () {
                          final table = controller.selectedBanlist;
                          if (table == null) return;
                          BanlistDetailDialog.show(
                            context,
                            lfTable: table,
                            cardLoader:
                                ServiceSingleton.instance.dataService.getCard,
                          );
                        },
                  child: const Text('查看 ›'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _envButton(
    String label,
    int value,
    EditorState state,
    EditorController controller,
  ) {
    final selected = state.environment == value;
    return SizedBox(
      width: 42,
      height: 28,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: selected
              ? DeckCenterTheme.panelActive
              : DeckCenterTheme.panelAlt,
          foregroundColor: selected
              ? DeckCenterTheme.cyan
              : DeckCenterTheme.muted,
          side: BorderSide(
            color: selected ? DeckCenterTheme.cyan : DeckCenterTheme.border,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
          textStyle: DeckCenterTheme.textStyle(8),
        ),
        onPressed: () => controller.setEnvironment(value),
        child: Text(label),
      ),
    );
  }

  /// 搜索筛选：四大类（怪兽/额外卡/魔法/陷阱）外露，各大类带子筛选项。
  Widget _buildFilterBar(EditorState state, EditorController controller) {
    final filter = state.filter;
    return SizedBox(
      height: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11),
        child: Row(
          children: [
            _filterText(
              '怪兽',
              filter.monster,
              () => controller.toggleCategory(CardCategory.monster),
            ),
            _filterText(
              '额外卡',
              filter.extra,
              () => controller.toggleCategory(CardCategory.extra),
            ),
            _filterText(
              '魔法',
              filter.spell,
              () => controller.toggleCategory(CardCategory.spell),
            ),
            _filterText(
              '陷阱',
              filter.trap,
              () => controller.toggleCategory(CardCategory.trap),
            ),
            const Spacer(),
            TextButton(
              key: const Key('deck-editor-advanced-filter'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 20),
                textStyle: DeckCenterTheme.textStyle(7),
                foregroundColor: DeckCenterTheme.muted,
              ),
              onPressed: () => _showAdvancedFilters(state, controller),
              child: Text(filter.isDefault ? '筛选 ›' : '筛选中 ›'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterText(String text, bool selected, VoidCallback onTap) =>
      SizedBox(
        width: text.length > 2 ? 52 : 45,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            foregroundColor: selected
                ? DeckCenterTheme.cyan
                : DeckCenterTheme.muted,
            textStyle: DeckCenterTheme.textStyle(8),
          ),
          onPressed: onTap,
          child: Text(text),
        ),
      );

  Future<void> _showAdvancedFilters(
    EditorState state,
    EditorController controller,
  ) => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: DeckCenterTheme.panel,
      title: const Text('卡池筛选'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            children: [
              _subGroup(
                '属性',
                _attributeOptions,
                state.filter.attributes,
                controller.toggleMonsterAttribute,
              ),
              _subGroup(
                '种族',
                _raceOptions,
                state.filter.races,
                controller.toggleMonsterRace,
              ),
              _subGroup(
                '额外种类',
                _extraTypeOptions,
                state.filter.extraTypes,
                controller.toggleExtraType,
              ),
              _subGroup(
                '魔法种类',
                _spellTypeOptions,
                state.filter.spellTypes,
                controller.toggleSpellType,
              ),
              _subGroup(
                '陷阱种类',
                _trapTypeOptions,
                state.filter.trapTypes,
                controller.toggleTrapType,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: controller.clearFilters, child: const Text('重置')),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('完成'),
        ),
      ],
    ),
  );

  /// 大类/子类通用 chip。
  Widget _chip(String label, bool selected, Color accent, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.25)
              : const Color(0xFF344555),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : const Color(0xFF455A64),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? accent : Colors.white70,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _subGroup(
    String title,
    List<(String, int)> options,
    Set<int> selected,
    Future<void> Function(int) onToggle,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 11,
                height: 1.9,
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: options
                  .map(
                    (o) => _chip(
                      o.$1,
                      selected.contains(o.$2),
                      const Color(0xFF1B7FA8),
                      () => onToggle(o.$2),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeck(EditorState state, EditorController controller) {
    final deck = state.deck;
    final cards = deck.zoneOf(_activeZone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 36,
          child: Padding(
            padding: const EdgeInsets.only(left: 11, top: 9),
            child: Text('卡组构成', style: DeckCenterTheme.textStyle(10)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          child: Row(
            children: [
              _zoneTab(deck, DeckZone.main, '主卡组', 84),
              const SizedBox(width: 6),
              _zoneTab(deck, DeckZone.extra, '额外', 86),
              const SizedBox(width: 6),
              _zoneTab(deck, DeckZone.side, '副卡组', 96),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: DeckZoneGrid(
              title: '',
              cards: cards,
              cardWidth: 48,
              cardHeight: 48,
              onCardTap: (code) => _showCardInfo(code, zone: _activeZone),
              onRemove: (code) => controller.removeCard(code, _activeZone),
              banlistStatusOf: controller.banlistStatusOf,
            ),
          ),
        ),
        _validationBar(state),
        const SizedBox(height: 11),
      ],
    );
  }

  Widget _zoneTab(
    DeckEditState deck,
    DeckZone zone,
    String label,
    double width,
  ) {
    final count = deck
        .zoneOf(zone)
        .fold<int>(0, (sum, card) => sum + card.count);
    final active = zone == _activeZone;
    return SizedBox(
      width: width,
      height: 28,
      child: OutlinedButton(
        key: Key('deck-editor-zone-${zone.name}'),
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: active
              ? DeckCenterTheme.panelActive
              : DeckCenterTheme.panelAlt,
          foregroundColor: active
              ? DeckCenterTheme.cyan
              : DeckCenterTheme.muted,
          side: BorderSide(
            color: active ? DeckCenterTheme.cyan : DeckCenterTheme.border,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
          textStyle: DeckCenterTheme.textStyle(8),
        ),
        onPressed: () => setState(() => _activeZone = zone),
        child: Text('$label $count/${zone == DeckZone.main ? 60 : 15}'),
      ),
    );
  }

  Widget _validationBar(EditorState state) {
    final errors = [...state.structuralErrors, ...state.banlistErrors];
    return Container(
      key: const Key('deck-editor-validation'),
      width: 278,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 11),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      alignment: Alignment.centerLeft,
      decoration: DeckCenterTheme.panelDecoration(
        color: const Color(0xFF17180C),
        stroke: errors.isEmpty ? DeckCenterTheme.green : DeckCenterTheme.gold,
      ),
      child: Text(
        errors.isEmpty ? '卡组校验通过' : '可保存草稿 · ${errors.take(2).join(' · ')}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DeckCenterTheme.textStyle(
          7,
          color: errors.isEmpty ? DeckCenterTheme.green : DeckCenterTheme.gold,
        ),
      ),
    );
  }

  Future<void> _copyCardCode(int code) async {
    await Clipboard.setData(ClipboardData(text: code.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('卡密已复制')));
  }

  /// 详情栏「×」：从焦点卡所在分区移出一张。
  void _removeFocused(EditorController controller) {
    final card = _focusedCard;
    final zone = _focusedZone;
    if (card == null || zone == null) return;
    final removed = controller.removeCard(card.code, zone);
    // 全部移出后，焦点转为「卡池」语义，按钮切换为「+」。
    if (removed &&
        ref.read(editorControllerProvider).deck.countOf(card.code) == 0) {
      setState(() {
        _focusedFromDeck = false;
        _focusedZone = null;
      });
    }
  }

  static const _detailInspectorStyle = CardDetailInspectorStyle(
    accent: DeckCenterTheme.cyan,
    gold: DeckCenterTheme.gold,
    textPrimary: DeckCenterTheme.text,
    textSecondary: DeckCenterTheme.muted,
    attackColor: DeckCenterTheme.gold,
    danger: DeckCenterTheme.danger,
    panel: DeckCenterTheme.panelAlt,
    panelBorder: DeckCenterTheme.border,
    radius: 2,
    glow: false,
    headerPadding: EdgeInsets.fromLTRB(11, 9, 8, 9),
    bodyPadding: EdgeInsets.fromLTRB(8, 6, 8, 8),
    sectionGap: 5,
    chipGap: 3,
    headerFontSize: 10,
    nameFontSize: 10,
    bodyFontSize: 7,
    chipFontSize: 6.5,
    statFontSize: 8,
  );

  Widget _buildDetail(EditorController controller) {
    final card = _focusedCard;
    final header = SizedBox(
      height: 36,
      child: Padding(
        padding: const EdgeInsets.only(left: 11, top: 9),
        child: Text('卡片详情', style: DeckCenterTheme.textStyle(10)),
      ),
    );
    if (card == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          Expanded(
            child: Center(
              child: _detailLoading
                  ? const CircularProgressIndicator()
                  : Text(
                      '单击卡片查看详情',
                      style: DeckCenterTheme.textStyle(
                        8,
                        color: DeckCenterTheme.faint,
                      ),
                    ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CardDetailInspector(
            code: card.code,
            info: card,
            banlistStatus: controller.banlistStatusOf(card.code),
            style: _detailInspectorStyle,
            maxCardWidth: 78,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 4, 11, 12),
          child: Row(
            children: [
              SizedBox(
                width: 96,
                height: 30,
                child: FilledButton(
                  key: const Key('deck-editor-detail-action'),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: _focusedFromDeck
                        ? DeckCenterTheme.danger
                        : DeckCenterTheme.cyan,
                    foregroundColor: DeckCenterTheme.background,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2),
                    ),
                    textStyle: DeckCenterTheme.textStyle(
                      8,
                      color: DeckCenterTheme.background,
                    ),
                  ),
                  onPressed: _focusedFromDeck
                      ? () => _removeFocused(controller)
                      : () => _addCard(controller, card),
                  child: Text(_focusedFromDeck ? '－ 移出卡组' : '＋ 加入卡组'),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 54,
                height: 30,
                child: OutlinedButton(
                  key: const Key('deck-editor-copy-code'),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: DeckCenterTheme.muted,
                    side: const BorderSide(color: DeckCenterTheme.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2),
                    ),
                    textStyle: DeckCenterTheme.textStyle(7),
                  ),
                  onPressed: () => _copyCardCode(card.code),
                  child: const Text('复制卡密'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _save(BuildContext context, EditorController controller) async {
    final ok = await controller.save();
    if (!context.mounted) return;
    List<String>? validationErrors;
    if (ok) {
      if (_args?['noCheckDeck'] != true && controller.selectedBanlist != null) {
        final state = ref.read(editorControllerProvider);
        validationErrors = [...state.structuralErrors, ...state.banlistErrors];
      }
    }
    _lastSaveResult = buildDeckEditorSaveResult(
      saved: ok,
      validationErrors: validationErrors,
    );
    final errors = validationErrors;
    final message = !ok
        ? '保存失败'
        : errors == null
        ? '卡组已保存'
        : errors.isEmpty
        ? '卡组已保存，当前卡组合规'
        : '卡组已保存，但仍不合规：${errors.first}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: !ok
            ? Colors.red
            : errors != null && errors.isNotEmpty
            ? Colors.orange.shade800
            : null,
      ),
    );
  }
}

/// 路由出参：`{'saved': bool, 'validationErrors': List<String>?}`。
///
/// 与 deck_hub2（原 deck_editor1）的 DeckEditorPage 保持同一通用 Map 契约，
/// 调用方（等待室 / 卡组中心）不需要依赖编辑器内部类型。
Map<String, Object?> buildDeckEditorSaveResult({
  required bool saved,
  List<String>? validationErrors,
}) => <String, Object?>{'saved': saved, 'validationErrors': validationErrors};

class _DeckNameField extends StatefulWidget {
  const _DeckNameField({
    required this.name,
    required this.onSubmitted,
    this.readOnly = false,
  });

  final String name;
  final ValueChanged<String> onSubmitted;
  final bool readOnly;

  @override
  State<_DeckNameField> createState() => _DeckNameFieldState();
}

class _DeckNameFieldState extends State<_DeckNameField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.name);
  }

  @override
  void didUpdateWidget(covariant _DeckNameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name && _controller.text != widget.name) {
      _controller.text = widget.name;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      child: TextField(
        controller: _controller,
        readOnly: widget.readOnly,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: const InputDecoration(
          isDense: true,
          border: InputBorder.none,
        ),
        onSubmitted: widget.onSubmitted,
      ),
    );
  }
}

class _PoolCard extends StatelessWidget {
  const _PoolCard({
    required this.info,
    required this.inDeckCount,
    this.banlistStatus,
    required this.onAdd,
    required this.onTap,
  });

  final CardInfo info;
  final int inDeckCount;
  final String? banlistStatus;
  final VoidCallback onAdd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CardImage(code: info.code, width: 76, height: 110),
          ),
          // 禁限角标（左上）
          if (banlistStatus != null)
            Positioned(
              top: 2,
              left: 2,
              child: BanlistCornerBadge(status: banlistStatus!),
            ),
          // 已入组数量（右下）
          if (inDeckCount > 0)
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B7FA8),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$inDeckCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          // 加卡按钮（右上）
          Positioned(right: 2, top: 2, child: _AddButton(onTap: onAdd)),
        ],
      ),
    );
  }
}

/// 右上角圆形「+」加卡按钮。
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 18,
        height: 18,
        decoration: const BoxDecoration(
          color: Color(0xFF1B7FA8),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.add, size: 12, color: Colors.white),
      ),
    );
  }
}
