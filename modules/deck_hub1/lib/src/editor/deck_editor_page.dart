import 'dart:math' as math;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/service_singleton.dart';
import 'package:biz/theme/duel_theme.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import '../widgets/card_filter_dialog.dart';
import '../widgets/card_search_filter.dart';
import 'editor_controller.dart';
import 'editor_rules.dart';
import 'editor_board.dart';
import 'deck_overview.dart';
import 'editor_rules_dialog.dart';
import '../deck_theme.dart';
import '../widgets/deck_toolbar.dart';

class _EditorMode extends InheritedWidget {
  const _EditorMode({
    required this.triple,
    required this.tight,
    required this.dual,
    required super.child,
  });
  final bool triple;
  final bool tight;
  final bool dual;
  static _EditorMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EditorMode>()!;
  @override
  bool updateShouldNotify(_EditorMode oldWidget) =>
      triple != oldWidget.triple ||
      tight != oldWidget.tight ||
      dual != oldWidget.dual;
}

/// 窄屏切换工作区，中等宽度固定卡池，宽屏同时展示三栏。
class DeckEditorCanvasLayout extends StatelessWidget {
  const DeckEditorCanvasLayout({
    super.key,
    required this.header,
    required this.pool,
    required this.deck,
    required this.detail,
    required this.pane,
    required this.onSelect,
    this.expandDeck = false,
  });

  final Widget header;
  final Widget pool;
  final Widget deck;
  final Widget detail;
  final int pane;
  final bool expandDeck;
  final ValueChanged<int> onSelect;

  Widget _panel(String id, Widget child) => Container(
    key: Key('deck-editor-$id'),
    decoration: DeckCenterTheme.panelDecoration(),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  Widget _switcher(List<Widget> panels) {
    const labels = ['卡池', '卡组', '详情'];

    Widget tab(int i) {
      final button = DeckFilter(
        key: Key('editor-pane-$i'),
        label: labels[i],
        selected: i == pane,
        onPressed: () => onSelect(i),
      );
      return i == 2 ? button : EditorDropArea(pool: i == 0, child: button);
    }

    return Column(
      children: [
        Row(
          children: [
            for (int i = 0; i < labels.length; i++) Expanded(child: tab(i)),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: IndexedStack(
            sizing: StackFit.expand,
            index: pane,
            children: panels,
          ),
        ),
      ],
    );
  }

  Widget _rightPane(List<Widget> panels) {
    return IndexedStack(
      sizing: StackFit.expand,
      index: pane == 2 ? 1 : 0,
      children: [
        panels[1],
        Column(
          children: [
            SizedBox(
              height: 38,
              child: Row(
                children: [
                  TextButton.icon(
                    key: const Key('editor-pane-1'),
                    onPressed: () => onSelect(1),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 14,
                    ),
                    label: const Text('返回卡组'),
                  ),
                  const Spacer(),
                  Text(
                    '卡片详情',
                    style: DeckCenterTheme.textStyle(
                      13,
                      color: DuelColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
            Expanded(child: panels[2]),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // 手机横屏优先同时显示卡池和卡组，窄网页窗口仍可切换面板。
      final layout = DeckLayout(bounds);
      final short = layout.short;
      final single = bounds.maxWidth < (short ? 560 : 680);
      final triple = layout.showInspector;
      final gap = single || short
          ? 8.0
          : bounds.maxWidth < 1280
          ? 10.0
          : 14.0;
      // 平板双栏增加卡组占比。桌面把额外宽度给卡池和卡组，限制说明文字的行长。
      final innerWidth = bounds.maxWidth - 4 * gap;
      final detailWidth = (innerWidth * .23).clamp(242.0, 460.0);
      final poolShare = triple
          ? 37
          : short
          ? 45
          : 41;
      final panels = [
        EditorDropArea(pool: true, child: _panel('pool', pool)),
        _panel('deck', deck),
        _panel('detail', detail),
      ];
      final workspace = single
          ? _switcher(panels)
          : !triple && expandDeck && pane != 2
          ? panels[1]
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: poolShare, child: panels.first),
                SizedBox(width: gap),
                Expanded(
                  flex: 100 - poolShare,
                  child: triple ? panels[1] : _rightPane(panels),
                ),
                if (triple) ...[
                  SizedBox(width: gap),
                  SizedBox(width: detailWidth, child: panels.last),
                ],
              ],
            );
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const Key('deck-editor-header'),
            height: short
                ? 48
                : bounds.maxHeight < 700
                ? 56
                : 64,
            child: header,
          ),
          Expanded(
            child: Padding(padding: EdgeInsets.all(gap), child: workspace),
          ),
        ],
      );
      // 横屏软键盘弹出时仍可滚到搜索和保存区域。
      return SingleChildScrollView(
        primary: false,
        child: SizedBox(
          height: bounds.maxHeight.clamp(314.0, double.infinity),
          child: _EditorMode(
            triple: triple,
            dual: !triple && !single,
            tight: bounds.maxWidth < 540,
            child: content,
          ),
        ),
      );
    },
  );
}

/// 卡池、分区编辑和卡片检视共用同一个组卡会话。
class DeckEditorPage extends ConsumerStatefulWidget {
  const DeckEditorPage({super.key, this.args});

  /// 路由会话参数（通用 Map）：
  /// - `initialDeckName`：进入时载入的卡组名；
  /// - `cloudDeckId`：云卡组会话（从 MDPro3 拉取、保存时上传回云端）；
  /// - `noCheckDeck` + `lfTableHash`：等待室校验会话；
  /// - `lockDeckSelection`：锁定卡组切换；
  /// - `lockDeckName`：锁定卡组重命名。
  final Map<String, Object?>? args;

  @override
  ConsumerState<DeckEditorPage> createState() => _DeckEditorPageState();
}

class _DeckEditorPageState extends ConsumerState<DeckEditorPage> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final _poolScroll = ScrollController();
  final _poolKey = GlobalKey();
  Map<String, Object?>? _args;
  Map<String, Object?>? _lastSaveResult;
  bool _lockDeckName = false;

  /// 云卡组详情加载失败：禁止保存，避免用空卡组覆盖云端数据。
  bool _cloudLoadFailed = false;

  /// 云卡组原始名称（等待房可能为同名卡组追加展示后缀，上传时保留原名）。
  String? _cloudOriginalName;
  CardInfo? _focusedCard;
  int _pane = 0;
  bool _expandDeck = false;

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
    final initialName = _args?['initialDeckName'];
    final cloudDeckId = _args?['cloudDeckId'];
    if (cloudDeckId is String && cloudDeckId.isNotEmpty) {
      MdPro3DeckInfo? remote;
      try {
        final api = DeckApiClient();
        try {
          remote = await api.fetchDeckDetail(cloudDeckId);
        } finally {
          api.dispose();
        }
      } catch (_) {
        remote = null;
      }
      if (!mounted) return;
      if (remote != null) {
        _cloudOriginalName = remote.name;
        controller.loadDeck(
          remote.toDeckInfo(
            deckName: initialName is String && initialName.isNotEmpty
                ? initialName
                : remote.name,
            cloudDeckId: cloudDeckId,
          ),
        );
      } else {
        _cloudLoadFailed = true;
        controller.newDeck();
        if (!_lockDeckName && initialName is String && initialName.isNotEmpty) {
          controller.rename(initialName);
        }
      }
    } else if (initialName is String && initialName.isNotEmpty) {
      DeckInfo? deck;
      try {
        deck = await ServiceSingleton.instance.dataService.loadDeck(
          initialName,
        );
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
    // 加载禁限卡表（默认 OCG，可切换 TCG 或 408）。
    // 卡表在启动 splash 阶段已预加载，这里直接读取缓存。
    await controller.loadBanlists();
    if (!mounted) return;
    final lfHash = _args?['lfTableHash'];
    if (lfHash is int) {
      await controller.loadRoomBanlist(lfHash);
      if (!mounted) return;
    }
    // 默认选中「怪兽」大类，初始即展示怪兽卡池。
    await controller.search(_searchController.text);
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _poolScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);
    final canPop = Navigator.of(context).canPop();
    ref.listen(editorControllerProvider.select((s) => (s.query, s.filter)), (
      _,
      _,
    ) {
      if (_poolScroll.hasClients) _poolScroll.jumpTo(0);
    });
    return PopScope<Object?>(
      canPop: !canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !canPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: DeckCenterTheme.background,
        body: CallbackShortcuts(
          bindings: {
            for (final meta in [false, true]) ...{
              SingleActivator(
                LogicalKeyboardKey.keyS,
                control: !meta,
                meta: meta,
              ): () =>
                  _save(context, controller),
              SingleActivator(
                LogicalKeyboardKey.keyF,
                control: !meta,
                meta: meta,
              ): () {
                setState(() {
                  _expandDeck = false;
                  _pane = 0;
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _searchFocus.requestFocus();
                });
              },
            },
          },
          child: Focus(
            autofocus: true,
            child: DeckDesignCanvas(
              child: DeckEditorCanvasLayout(
                pane: _pane,
                expandDeck: _expandDeck,
                onSelect: (index) {
                  FocusScope.of(context).unfocus();
                  setState(() => _pane = index);
                },
                header: _buildHeader(state, controller),
                pool: _buildPool(state, controller),
                deck: _buildDeck(state, controller),
                detail: _buildDetail(state, controller),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(_lastSaveResult);
      return;
    }
    GoRouter.maybeOf(context)?.go('/');
  }

  Widget _buildHeader(EditorState state, EditorController controller) {
    final table = controller.resolveBanlist();
    final env = state.environment.label;
    return LayoutBuilder(
      builder: (context, bounds) {
        final tight = bounds.maxWidth < 540;
        final wide = bounds.maxWidth >= 760;
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: DuelColors.panel,
            border: Border(bottom: BorderSide(color: DuelColors.borderSoft)),
          ),
          child: Row(
            children: [
              IconButton(
                key: const Key('deck-editor-back'),
                tooltip: '返回',
                onPressed: _handleBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              if (!tight) ...[
                const VerticalDivider(
                  indent: 14,
                  endIndent: 14,
                  width: 12,
                  color: DuelColors.borderSoft,
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Row(
                  children: [
                    if (state.dirty)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Tooltip(
                          message: '有未保存的修改',
                          child: Icon(
                            Icons.circle,
                            size: 7,
                            color: DuelColors.gold,
                          ),
                        ),
                      ),
                    Flexible(
                      child: _DeckNameField(
                        name: state.deck.name,
                        readOnly: _lockDeckName,
                        onChanged: _lockDeckName ? (_) {} : controller.rename,
                      ),
                    ),
                  ],
                ),
              ),
              if (!tight) ...[
                _historyButton(controller, false),
                _historyButton(controller, true),
                const VerticalDivider(
                  indent: 14,
                  endIndent: 14,
                  width: 22,
                  color: DuelColors.borderSoft,
                ),
              ],
              TextButton(
                key: const Key('deck-editor-rules'),
                style: TextButton.styleFrom(
                  foregroundColor: DuelColors.textSecondary,
                  padding: EdgeInsets.symmetric(horizontal: tight ? 4 : 10),
                ),
                onPressed: () => EditorRulesDialog.show(context),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      color: DuelColors.accent,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      env,
                      style: DeckCenterTheme.textStyle(
                        13,
                        weight: FontWeight.w700,
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: bounds.maxWidth * .21,
                        ),
                        child: Text(
                          state.loadingBanlists
                              ? '加载中…'
                              : table?.name ?? '禁限卡表',
                          style: DeckCenterTheme.textStyle(
                            13,
                            color: DuelColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  ],
                ),
              ),
              SizedBox(width: wide ? 18 : 6),
              FilledButton(
                key: const Key('deck-editor-save'),
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: tight ? 10 : 18),
                  minimumSize: Size(tight ? 48 : 78, 38),
                ),
                onPressed: () => _save(context, controller),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!tight) ...[
                      const Icon(Icons.save_outlined, size: 18),
                      const SizedBox(width: 6),
                    ],
                    const Text('保存'),
                  ],
                ),
              ),
              SizedBox(width: wide ? 16 : 8),
            ],
          ),
        );
      },
    );
  }

  Widget _historyButton(EditorController controller, bool redo) => IconButton(
    key: Key(redo ? 'deck-editor-redo' : 'deck-editor-undo'),
    tooltip: redo ? '重做' : '撤销',
    icon: Icon(redo ? Icons.redo_rounded : Icons.undo_rounded, size: 21),
    onPressed: controller.hasHistory(redo: redo)
        ? () {
            final zone = redo ? controller.redo() : controller.undo();
            if (zone != null) {
              setState(() {
                _activeZone = zone;
                _pane = 1;
              });
            }
          }
        : null,
  );

  Widget _section(IconData icon, String title, Widget trailing) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Row(
      children: [
        Icon(icon, color: DuelColors.accent, size: 19),
        const SizedBox(width: 8),
        Text(
          title,
          style: DeckCenterTheme.textStyle(16, weight: FontWeight.bold),
        ),
        const Spacer(),
        trailing,
      ],
    ),
  );

  Widget _buildPool(EditorState state, EditorController controller) {
    final results = state.searchResults;
    final count = state.searching ? '搜索中…' : '${results.length} 张';
    return LayoutBuilder(
      key: _poolKey,
      builder: (context, bounds) {
        final compact = bounds.maxHeight < 420;
        final gap = compact ? 6.0 : 9.0;
        final inset = compact ? 9.0 : 14.0;
        final columns = math.max(
          3,
          ((bounds.maxWidth - 2 * inset + gap) / (compact ? 74 : 90)).round(),
        );
        return Column(
          children: [
            if (!compact)
              _section(
                Icons.grid_view_rounded,
                '卡池',
                Text(
                  count,
                  style: DeckCenterTheme.textStyle(
                    13,
                    color: DuelColors.textSecondary,
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, compact ? 8 : 0, inset, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('deck-editor-search'),
                      controller: _searchController,
                      focusNode: _searchFocus,
                      style: DeckCenterTheme.textStyle(14),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: '搜索卡名',
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: DuelColors.textMuted,
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 34,
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 36,
                          maxHeight: 36,
                        ),
                        suffixIcon: ValueListenableBuilder(
                          valueListenable: _searchController,
                          builder: (_, value, _) => value.text.isNotEmpty
                              ? IconButton(
                                  tooltip: '清空搜索',
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.close, size: 17),
                                  onPressed: () {
                                    _searchController.clear();
                                    controller.search('');
                                  },
                                )
                              : compact && bounds.maxWidth >= 300
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Text(
                                    count,
                                    style: DeckCenterTheme.textStyle(
                                      11,
                                      color: DuelColors.textMuted,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: DuelColors.borderSoft,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: DuelColors.accent,
                          ),
                        ),
                      ),
                      onChanged: controller.search,
                    ),
                  ),
                  const SizedBox(width: 7),
                  _filterButton(
                    state.filter,
                    controller,
                    bounds.maxWidth >= 345,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: inset),
              child: Row(
                children: [
                  for (final category in CardCategory.values)
                    Expanded(
                      child: _Tab(
                        label: category.label,
                        active: state.filter.includes(category),
                        onTap: () => controller.toggleCategory(category),
                        height: compact ? 36 : 44,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: state.searching
                  ? const Center(child: CircularProgressIndicator())
                  : results.isEmpty
                  ? Center(
                      child: state.searchFailed
                          ? TextButton.icon(
                              onPressed: () =>
                                  controller.search(_searchController.text),
                              icon: const Icon(Icons.refresh),
                              label: const Text('卡池加载失败，点击重试'),
                            )
                          : Text(
                              state.filter.isEmpty && state.query.isEmpty
                                  ? '请选择卡片类型或输入卡名'
                                  : '暂无匹配卡片',
                              style: DeckCenterTheme.textStyle(
                                13,
                                color: DuelColors.textMuted,
                              ),
                            ),
                    )
                  : GridView.builder(
                      key: const PageStorageKey('editor-pool-scroll'),
                      primary: false,
                      controller: _poolScroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        inset,
                        gap + 2,
                        inset,
                        inset,
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        childAspectRatio: 59 / 86,
                        mainAxisSpacing: gap,
                        crossAxisSpacing: gap,
                      ),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final info = results[index];
                        return EditorCardTile(
                          code: info.code,
                          name: info.name,
                          selected:
                              _focusedZone == null &&
                              (_focusedCard?.code == info.code ||
                                  (_focusedCard == null &&
                                      !_detailLoading &&
                                      index == 0 &&
                                      _EditorMode.of(context).triple)),
                          count: state.deck.countOf(info.code),
                          status: controller.banlistStatusOf(info.code),
                          onChange: () => _addCard(controller, info),
                          addTo: (zone) => _addCard(controller, info, zone),
                          onInspect: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _detailRequestSeq++;
                              _pane = 2;
                              _focusedCard = info;
                              _focusedZone = null;
                              _detailLoading = false;
                            });
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _filterButton(
    CardSearchFilter filter,
    EditorController controller,
    bool showLabel,
  ) {
    final count = filter.conditionCount;
    return TextButton(
      key: const Key('deck-editor-advanced-filter'),
      style: TextButton.styleFrom(
        backgroundColor: DuelColors.surfaceSelected,
        padding: EdgeInsets.symmetric(horizontal: showLabel ? 12 : 6),
        minimumSize: const Size(40, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: () async {
        FocusScope.of(context).unfocus();
        final next = await showDialog<CardSearchFilter>(
          useSafeArea: false,
          context: context,
          barrierColor: const Color(0xB8040810),
          builder: (_) => CardFilterDialog(initial: filter),
        );
        if (next != null && mounted && next != filter) {
          await controller.applyFilter(next);
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Badge.count(
            offset: const Offset(9, -7),
            count: count,
            isLabelVisible: count > 0,
            backgroundColor: DuelColors.accent,
            textColor: DuelColors.inkOnAccent,
            child: const Icon(
              Icons.tune_rounded,
              size: 20,
              semanticLabel: '卡池筛选',
            ),
          ),
          if (showLabel) ...[
            SizedBox(width: count > 0 ? 12 : 6),
            const Text('筛选'),
          ],
        ],
      ),
    );
  }

  void _addCard(
    EditorController controller,
    CardInfo info, [
    DeckZone? destination,
  ]) {
    final target =
        destination ??
        (_activeZone == DeckZone.side
            ? DeckZone.side
            : allowedZones(info).first);
    final result = controller.addCardTo(info, target);
    if (result == AddCardResult.ok) {
      setState(() {
        _activeZone = target;
        _pane = 1;
      });
    } else {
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
    final cached =
        ref
            .read(editorControllerProvider)
            .searchResults
            .where((card) => card.code == code)
            .firstOrNull ??
        ServiceSingleton.instance.dataService.getCardCached(code);
    setState(() {
      _pane = 2;
      _focusedCard = cached;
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

  Widget _buildDeck(EditorState state, EditorController controller) {
    final deck = state.deck;
    final zone = _activeZone;
    Widget cardTile(DeckZone source, int index, {bool small = false}) {
      final card = deck.zoneOf(source)[index];
      return EditorCardTile(
        code: card.code,
        count: card.count,

        small: small,
        status: controller.banlistStatusOf(card.code),
        selected: _focusedZone == source && _focusedCard?.code == card.code,
        onInspect: () => _showCardInfo(card.code, zone: source),
        onChange: () => controller.removeCard(card.code, source),
      );
    }

    void selectZone(DeckZone value) => setState(() => _activeZone = value);
    return LayoutBuilder(
      builder: (context, bounds) {
        // 三栏工作区始终展示全部分区。双栏按卡组面板的可用面积切换。
        final mode = _EditorMode.of(context);
        final overview =
            mode.triple ||
            (mode.dual && _expandDeck) ||
            bounds.maxHeight >= 440 ||
            (bounds.maxWidth >= 420 && bounds.maxHeight >= 304);
        if (overview) {
          return Column(
            children: [
              Expanded(
                child: DeckOverview(
                  deck: deck,
                  zone: zone,
                  onSelect: selectZone,
                  cardBuilder: (z, i, width) =>
                      cardTile(z, i, small: width < 68),
                ),
              ),
              _validationBar(context, state, controller),
            ],
          );
        }
        final tight =
            bounds.maxWidth < 365 ||
            MediaQuery.textScalerOf(context).scale(14) > 17;
        return Column(
          children: [
            Row(
              children: [
                for (final z in DeckZone.values)
                  Expanded(
                    child: EditorDropArea(
                      zone: z,
                      child: _Tab(
                        key: Key('deck-editor-zone-${z.name}'),
                        label: tight ? ['主', '额外', '副'][z.index] : z.label,
                        counter: '${deck.zoneCount(z)}/${z.capacity}',
                        active: z == zone,
                        onTap: () => selectZone(z),
                        height: 44,
                      ),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: EditorDropArea(
                zone: zone,
                child: DeckBoard(
                  zone: zone,
                  deck: deck,
                  cardBuilder: (_, index) => cardTile(zone, index),
                ),
              ),
            ),
            _validationBar(context, state, controller),
          ],
        );
      },
    );
  }

  Widget _validationBar(
    BuildContext panelContext,
    EditorState state,
    EditorController controller,
  ) {
    final errors = state.validationErrors;
    final count = state.deck.zoneCount(DeckZone.main);
    final color = errors.isEmpty ? DeckCenterTheme.green : DuelColors.gold;
    final mode = _EditorMode.of(panelContext);
    final undoInFooter = mode.tight;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            key: const Key('deck-editor-validation'),
            onTap: () => EditorRulesDialog.show(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    errors.isEmpty
                        ? Icons.check_circle_outline_rounded
                        : Icons.info_outline_rounded,
                    color: color,
                    size: 17,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      errors.isEmpty
                          ? '卡组校验通过'
                          : count < 40
                          ? '主卡组还差 ${40 - count} 张'
                          : errors.first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(12, color: color),
                    ),
                  ),
                  if (!undoInFooter && !mode.dual && count < 40) ...[
                    Text(
                      '可保存草稿',
                      style: DeckCenterTheme.textStyle(
                        12,
                        color: DuelColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: DuelColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (mode.dual)
          TextButton.icon(
            key: const Key('deck-editor-expand'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              minimumSize: const Size(40, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () {
              FocusScope.of(context).unfocus();
              setState(() => _expandDeck = !_expandDeck);
            },
            icon: Icon(
              _expandDeck
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              size: 19,
            ),
            label: Text(
              _expandDeck ? '恢复双栏' : '展开卡组',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        if (undoInFooter) ...[
          _historyButton(controller, false),
          _historyButton(controller, true),
        ],
      ],
    );
  }

  Future<void> _copyCardCode(int code) async {
    await Clipboard.setData(ClipboardData(text: code.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('卡密已复制')));
  }

  static const _detailInspectorStyle = CardDetailInspectorStyle(
    accent: DeckCenterTheme.cyan,
    gold: DeckCenterTheme.gold,
    textPrimary: DeckCenterTheme.text,
    textSecondary: DuelColors.textSecondary,
    attackColor: DeckCenterTheme.gold,
    danger: DeckCenterTheme.danger,
    panel: DeckCenterTheme.panel,
    panelBorder: Colors.transparent,
    radius: 10,
    glow: false,
    headerPadding: EdgeInsets.fromLTRB(11, 9, 8, 9),
    bodyPadding: EdgeInsets.fromLTRB(12, 8, 12, 10),
    sectionGap: 9,
    chipGap: 3,
    headerFontSize: 14,
    nameFontSize: 16,
    bodyFontSize: 13,
    chipFontSize: 11,
    statFontSize: 13,
  );

  Widget _buildDetail(EditorState state, EditorController controller) {
    final card =
        _focusedCard ??
        (_detailLoading || _focusedZone != null
            ? null
            : state.searchResults.firstOrNull);
    if (card == null) {
      return Center(
        child: _detailLoading
            ? const CircularProgressIndicator()
            : Text(
                _focusedZone == null ? '选择卡片查看详情' : '卡片详情加载失败，请重新选择',
                style: DeckCenterTheme.textStyle(
                  14,
                  color: DuelColors.textMuted,
                ),
              ),
      );
    }
    final zone = _focusedZone;
    final remove =
        zone != null && state.deck.zoneOf(zone).any((c) => c.code == card.code);
    final destination = _activeZone == DeckZone.side
        ? DeckZone.side
        : allowedZones(card).first;
    return LayoutBuilder(
      builder: (context, bounds) {
        final horizontal = bounds.maxHeight < 420 && bounds.maxWidth >= 300;
        final inspector = CardDetailInspector(
          key: ValueKey(card.code),
          code: card.code,
          info: card,
          showHeader: false,
          showCardImage: !horizontal,
          banlistStatus: controller.banlistStatusOf(card.code),
          style: _detailInspectorStyle,
          maxCardWidth: (bounds.maxHeight * .32).clamp(100.0, 218.0),
        );
        return Column(
          children: [
            if (!horizontal &&
                bounds.maxHeight > 420 &&
                _EditorMode.of(context).triple)
              _section(
                Icons.style_outlined,
                '卡片详情',
                Text(
                  '#${card.code}',
                  style: DeckCenterTheme.textStyle(
                    12,
                    color: DuelColors.textMuted,
                  ),
                ),
              ),
            Expanded(
              child: horizontal
                  ? Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 0, 8),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: bounds.maxWidth * .33,
                            ),
                            child: AspectRatio(
                              aspectRatio: 59 / 86,
                              child: CardImage(
                                code: card.code,
                                width: 145,
                                height: 211,
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: inspector),
                      ],
                    )
                  : inspector,
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('deck-editor-detail-action'),
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: remove
                            ? DeckCenterTheme.danger
                            : DeckCenterTheme.cyan,
                      ),
                      onPressed: remove
                          ? () => controller.removeCard(card.code, zone)
                          : () => _addCard(controller, card),
                      icon: Icon(remove ? Icons.remove : Icons.add, size: 18),
                      label: Text(
                        remove ? '移出${zone.label}' : '加入${destination.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    key: const Key('deck-editor-copy-code'),
                    tooltip: '复制卡密',
                    onPressed: () => _copyCardCode(card.code),
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 19,
                      color: DuelColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _save(BuildContext context, EditorController controller) async {
    final cloudDeckId = _args?['cloudDeckId'];
    final isCloud = cloudDeckId is String && cloudDeckId.isNotEmpty;
    String? failure;
    bool ok;
    if (isCloud) {
      failure = _cloudLoadFailed
          ? '云卡组加载失败，无法保存'
          : await _saveToCloud(controller, cloudDeckId);
      ok = failure == null;
    } else {
      ok = await controller.save();
    }
    if (!context.mounted) return;
    List<String>? validationErrors;
    if (ok) {
      if (_args?['noCheckDeck'] != true &&
          controller.resolveBanlist() != null) {
        final state = ref.read(editorControllerProvider);
        validationErrors = state.validationErrors;
      }
    }
    _lastSaveResult = buildDeckEditorSaveResult(
      saved: ok,
      validationErrors: validationErrors,
    );
    final errors = validationErrors;
    final message = !ok
        ? (failure == null ? '保存失败' : '保存失败：$failure')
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

  /// 把当前编辑内容上传回云端卡组；成功返回 null，失败返回原因。
  Future<String?> _saveToCloud(
    EditorController controller,
    String cloudDeckId,
  ) async {
    try {
      await ref.read(myCardAccountProvider.notifier).ensureLoaded();
      final account = ref.read(myCardAccountProvider);
      if (account == null || account.token.isEmpty) {
        return '请先登录 MyCard 账号';
      }
      final deck = ref.read(editorControllerProvider).deck.toDeckInfo();
      final coverCode = deck.mainDeck.isNotEmpty
          ? deck.mainDeck.first.code
          : deck.extraDeck.isNotEmpty
          ? deck.extraDeck.first.code
          : null;
      final api = DeckApiClient();
      try {
        await api.uploadDeck(
          deck: MdPro3DeckInfo(
            deckId: cloudDeckId,
            name: _lockDeckName
                ? (_cloudOriginalName ?? deck.deckName)
                : deck.deckName,
            contributor: account.username,
            userId: account.id,
            mainDeck: deck.mainDeck,
            extraDeck: deck.extraDeck,
            sideDeck: deck.sideDeck,
            coverCode: coverCode,
          ),
          userId: account.id,
          contributor: account.username,
          token: account.token,
        );
      } finally {
        api.dispose();
      }
      controller.markSaved();
      return null;
    } catch (e) {
      return '$e';
    }
  }
}

/// 路由出参：`{'saved': bool, 'validationErrors': List<String>?}`。
///
/// 调用方（等待室 / 卡组中心）不需要依赖编辑器内部类型。
Map<String, Object?> buildDeckEditorSaveResult({
  required bool saved,
  List<String>? validationErrors,
}) => <String, Object?>{'saved': saved, 'validationErrors': validationErrors};

class _DeckNameField extends StatefulWidget {
  const _DeckNameField({
    required this.name,
    required this.onChanged,
    this.readOnly = false,
  });

  final String name;
  final ValueChanged<String> onChanged;
  final bool readOnly;

  @override
  State<_DeckNameField> createState() => _DeckNameFieldState();
}

class _DeckNameFieldState extends State<_DeckNameField> {
  late final TextEditingController _controller;
  final _focus = FocusNode();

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
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          // Web 首帧中文回退字体可能尚未就绪，按字数预留编辑宽度。
          child: SizedBox(
            width:
                MediaQuery.textScalerOf(context).scale(17) *
                    math.max(3, widget.name.characters.length) +
                10,
            child: TextField(
              focusNode: _focus,
              controller: _controller,
              readOnly: widget.readOnly,
              style: DeckCenterTheme.textStyle(17, weight: FontWeight.w700),
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                hintText: '卡组名称',
                contentPadding: EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 2,
                ),
                enabledBorder: InputBorder.none,
                border: InputBorder.none,
              ),
              onChanged: widget.onChanged,
            ),
          ),
        ),
        IconButton(
          tooltip: widget.readOnly ? '名称已锁定' : '修改卡组名称',
          onPressed: widget.readOnly
              ? null
              : () {
                  _focus.requestFocus();
                  _controller.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: _controller.text.length,
                  );
                },
          icon: Icon(
            widget.readOnly ? Icons.lock_outline_rounded : Icons.edit_outlined,
            size: 16,
            color: DuelColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    required this.height,
    this.counter,
  });
  final String label;
  final String? counter;
  final bool active;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = active ? DuelColors.accent : DuelColors.textSecondary;
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      DuelColors.surfaceSelected.withValues(alpha: 0),
                      DuelColors.accent.withValues(alpha: .11),
                    ],
                  )
                : null,
            border: Border(
              bottom: BorderSide(
                color: active ? DuelColors.accent : DuelColors.borderSoft,
                width: active ? 2 : 1,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: DeckCenterTheme.textStyle(
                    14,
                    color: color,
                    weight: active ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
                if (counter != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    counter!,
                    style: DeckCenterTheme.textStyle(
                      12,
                      color: active ? color : DuelColors.textMuted,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
