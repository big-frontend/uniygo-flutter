import 'package:biz/service_singleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:biz/util/deck_display_order.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/deck_info.dart';

import '../deck_theme.dart';
import '../widgets/deck_navigation.dart';
import '../widgets/deck_detail_page.dart';
import '../widgets/deck_tile.dart';
import '../widgets/deck_toolbar.dart';
import 'my_decks_controller.dart';
import '../editor/deck_editor_page.dart';

/// 我的卡组页：本地卡组 CRUD + 云卡组（MDPro3）管理 + YDK 导入导出。
class MyDecksPage extends ConsumerWidget {
  const MyDecksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decksAsync = ref.watch(myDecksControllerProvider);
    return decksAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          color: DeckCenterTheme.cyan,
          strokeWidth: 2,
        ),
      ),
      error: (error, _) => Center(
        child: Text(
          '加载失败：$error',
          style: DeckCenterTheme.textStyle(14, color: DeckCenterTheme.muted),
        ),
      ),
      data: (data) => MyDecksContent(
        decks: data.decks,
        cloudDecks: data.cloudDecks,
        cloudError: data.cloudError,
        loggedIn: data.loggedIn,
        onImport: () => importYdk(context, ref),
      ),
    );
  }

  static Future<void> createDeck(BuildContext context, WidgetRef ref) async {
    final name = await _askText(context, '新建卡组', '卡组名');
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    await _openEditor(context, ref, DeckInfo(deckName: name.trim()));
  }

  static Future<void> importYdk(BuildContext context, WidgetRef ref) async {
    final content = await _askText(
      context,
      '导入 YDK',
      '粘贴 YDK 文本…',
      multiline: true,
    );
    if (content == null || content.trim().isEmpty) return;
    if (!context.mounted) return;
    final name = await _askText(context, '导入为', '卡组名');
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final deck = await ref
        .read(myDecksControllerProvider.notifier)
        .importYdk(content, name.trim());
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deck != null ? '导入成功' : '导入失败：格式错误')),
      );
    }
  }

  static Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    DeckInfo deck,
  ) async {
    final notifier = ref.read(myDecksControllerProvider.notifier);
    await DeckNavigation.push(
      context,
      ProviderScope(
        child: DeckEditorPage(
          args: {
            'initialDeckName': deck.deckName,
            if (deck.isCloud) 'cloudDeckId': deck.cloudDeckId,
          },
        ),
      ),
    );
    // 编辑器可能保存/改名了卡组，返回后刷新列表以显示最新。
    if (context.mounted) await notifier.refresh();
  }

  static Future<String?> _askText(
    BuildContext context,
    String title,
    String hint, {
    bool multiline = false,
    String? initialValue,
  }) {
    var value = initialValue ?? '';
    return showDialog<String>(
      useSafeArea: false,
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: DeckCenterTheme.panel,
        title: Text(title, style: const TextStyle(color: DeckCenterTheme.text)),
        content: TextFormField(
          autofocus: true,
          initialValue: initialValue,
          maxLines: multiline ? 8 : 1,
          onChanged: (text) => value = text,
          onFieldSubmitted: multiline
              ? null
              : (text) => Navigator.pop(ctx, text),
          style: const TextStyle(color: DeckCenterTheme.text),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: DeckCenterTheme.muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(value),
            child: Text(multiline ? '导入' : '确定'),
          ),
        ],
      ),
    );
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String content,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      useSafeArea: false,
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DeckCenterTheme.panel,
        title: Text(title, style: const TextStyle(color: DeckCenterTheme.text)),
        content: Text(
          content,
          style: const TextStyle(color: DeckCenterTheme.body),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DeckCenterTheme.danger,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  static void _toast(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DeckListTile extends ConsumerWidget {
  const _DeckListTile({required this.deck});
  final DeckInfo deck;

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final name = await MyDecksPage._askText(context, '复制为自建卡组', '卡组名');
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    await ref
        .read(myDecksControllerProvider.notifier)
        .copyToLocal(deck, rename: name.trim());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final builtin = deck.isBuiltin;
    final codes = [
      ...deck.mainDeck,
      ...deck.extraDeck,
      ...deck.sideDeck,
    ].map((c) => c.code).where((c) => c > 0).toSet().take(3).toList();
    return DeckTile(
      key: ValueKey(builtin ? 'builtin-deck-card' : 'user-deck-row'),
      name: deck.deckName,
      codes: codes,
      onTap: () {
        if (!builtin) {
          MyDecksPage._openEditor(context, ref, deck);
          return;
        }
        final container = ProviderScope.containerOf(context, listen: false);
        DeckNavigation.push(
          context,
          UncontrolledProviderScope(
            container: container,
            child: DeckDetailDialog.local(deck: deck),
          ),
        );
      },
      badge: Text(
        builtin ? '内置' : '本地',
        style: DeckCenterTheme.textStyle(
          11,
          weight: FontWeight.w600,
          color: builtin ? DeckCenterTheme.gold : DeckCenterTheme.cyan,
        ),
      ),
      subtitle: Text(
        '主 ${deck.mainCount}  ·  额外 ${deck.extraCount}  ·  副 ${deck.sideCount}',
      ),
      action: Material(
        color: Colors.transparent,
        child: builtin
            ? IconButton(
                tooltip: '复制为自建卡组',
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () => _copy(context, ref),
              )
            : PopupMenuButton<String>(
                key: ValueKey('deck-menu-${deck.deckName}'),
                tooltip: '更多操作',
                icon: const Icon(Icons.more_horiz_rounded),
                color: DeckCenterTheme.panelAlt,
                constraints: const BoxConstraints(minWidth: 132),
                onSelected: (action) => _onAction(context, ref, action),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: _MenuText('重命名')),
                  PopupMenuItem(value: 'export', child: _MenuText('复制 YDK')),
                  PopupMenuItem(value: 'upload', child: _MenuText('上传到云端')),
                  PopupMenuItem(
                    value: 'delete',
                    child: _MenuText('删除', danger: true),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final decks = ref.read(myDecksControllerProvider.notifier);
    switch (action) {
      case 'rename':
        final name = await MyDecksPage._askText(context, '重命名', '新卡组名');
        if (name == null || name.trim().isEmpty || !context.mounted) return;
        await decks.saveDeck(deck.toDeckInfoCopy(rename: name.trim()));
      case 'export':
        final ydk = ServiceSingleton.instance.dataService.exportToYdk(deck);
        await Clipboard.setData(ClipboardData(text: ydk));
        if (!context.mounted) return;
        MyDecksPage._toast(context, 'YDK 已复制到剪贴板');
      case 'upload':
        final result = await decks.uploadToCloud(deck);
        if (!context.mounted) return;
        MyDecksPage._toast(
          context,
          result.error == null ? '已上传到云端' : '上传失败：${result.error}',
        );
      case 'delete':
        final confirmed = await MyDecksPage._confirm(
          context,
          title: '删除卡组',
          content: '确定删除「${deck.deckName}」吗？',
          action: '删除',
        );
        if (confirmed) await decks.deleteDeck(deck.deckName);
    }
  }
}

/// 云卡组卡片（MDPro3 服务端）：编辑上传回云端、公开/私密切换、复制到本地、删除。
class _CloudDeckListTile extends ConsumerWidget {
  const _CloudDeckListTile({required this.deck});
  final MdPro3DeckInfo deck;

  DeckInfo get _asCloud => DeckInfo(
    deckName: deck.name,
    mainDeck: deck.mainDeck,
    extraDeck: deck.extraDeck,
    sideDeck: deck.sideDeck,
    cloudDeckId: deck.deckId,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codes = [
      ...deck.mainDeck,
      ...deck.extraDeck,
      ...deck.sideDeck,
    ].map((c) => c.code).where((c) => c > 0).toSet().take(3).toList();
    return DeckTile(
      key: const ValueKey('cloud-deck-row'),
      name: deck.name,
      codes: codes,
      onTap: () => MyDecksPage._openEditor(context, ref, _asCloud),
      badge: Text(
        deck.isPublic ? '云' : '云 · 私密',
        style: DeckCenterTheme.textStyle(
          11,
          weight: FontWeight.w600,
          color: DeckCenterTheme.green,
        ),
      ),
      subtitle: Text(
        '主 ${deck.mainCount}  ·  额外 ${deck.extraCount}  ·  副 ${deck.sideCount}',
      ),
      action: Material(
        color: Colors.transparent,
        child: PopupMenuButton<String>(
          key: ValueKey('cloud-deck-menu-${deck.deckId}'),
          tooltip: '更多操作',
          icon: const Icon(Icons.more_horiz_rounded),
          color: DeckCenterTheme.panelAlt,
          constraints: const BoxConstraints(minWidth: 148),
          onSelected: (action) => _onAction(context, ref, action),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: _MenuText('编辑')),
            PopupMenuItem(
              value: 'visibility',
              child: _MenuText(deck.isPublic ? '设为私密' : '设为公开'),
            ),
            const PopupMenuItem(value: 'copy', child: _MenuText('复制到本地')),
            const PopupMenuItem(
              value: 'delete',
              child: _MenuText('删除云端卡组', danger: true),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final controller = ref.read(myDecksControllerProvider.notifier);
    switch (action) {
      case 'edit':
        await MyDecksPage._openEditor(context, ref, _asCloud);
      case 'visibility':
        final next = !deck.isPublic;
        final result = await controller.setCloudDeckPublic(deck, next);
        if (!context.mounted) return;
        MyDecksPage._toast(
          context,
          result.ok ? (next ? '已设为公开' : '已设为私密') : '操作失败：${result.error}',
        );
      case 'copy':
        final name = await MyDecksPage._askText(
          context,
          '复制到本地',
          '卡组名',
          initialValue: deck.name,
        );
        if (name == null || name.trim().isEmpty || !context.mounted) return;
        final ok = await controller.copyCloudToLocal(deck, rename: name.trim());
        if (!context.mounted) return;
        MyDecksPage._toast(context, ok ? '已复制到本地' : '复制失败');
      case 'delete':
        final confirmed = await MyDecksPage._confirm(
          context,
          title: '删除云端卡组',
          content: '确定删除云端卡组「${deck.name}」吗？删除后不可恢复。',
          action: '删除',
        );
        if (!confirmed || !context.mounted) return;
        final result = await controller.deleteCloudDeck(deck);
        if (!context.mounted) return;
        MyDecksPage._toast(
          context,
          result.ok ? '已删除云端卡组' : '删除失败：${result.error}',
        );
    }
  }
}

enum _Group { all, local, cloud, builtin }

class MyDecksContent extends StatefulWidget {
  const MyDecksContent({
    super.key,
    required this.decks,
    this.cloudDecks = const [],
    this.cloudError,
    this.loggedIn = false,
    this.onImport,
  });
  final List<DeckInfo> decks;
  final List<MdPro3DeckInfo> cloudDecks;
  final String? cloudError;
  final bool loggedIn;
  final VoidCallback? onImport;

  @override
  State<MyDecksContent> createState() => _MyDecksContentState();
}

class _MyDecksContentState extends State<MyDecksContent> {
  List<String> _order = [];
  Future<void> _save = Future.value();

  @override
  void initState() {
    super.initState();
    _restoreOrder();
  }

  Future<void> _restoreOrder() async {
    final order = await DeckDisplayOrder.load();
    if (mounted) setState(() => _order = order);
  }

  void _moveDeck(String source, String target) {
    final names = [
      ...widget.decks.where((d) => !d.isBuiltin).map((d) => d.deckName),
      ...widget.cloudDecks.map((d) => 'cloud:${d.deckId}'),
    ];
    names.sort((a, b) => _rank(a).compareTo(_rank(b)));
    final from = names.indexOf(source), to = names.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    names.removeAt(from);
    names.insert(to, source);
    setState(() => _order = names);
    _save = _save.then((_) async {
      await DeckDisplayOrder.save(names);
    });
  }

  int _rank(String name) {
    final index = _order.indexOf(name);
    return index < 0 ? _order.length : index;
  }

  Widget _sortable(String id, Widget tile) => DragTarget<String>(
    onWillAcceptWithDetails: (details) => details.data != id,
    onAcceptWithDetails: (details) => _moveDeck(details.data, id),
    builder: (context, candidates, rejected) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.zero,
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: candidates.isEmpty ? Colors.transparent : DeckCenterTheme.cyan,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => LongPressDraggable<String>(
          data: id,
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: bounds.maxWidth,
              height: bounds.maxHeight,
              child: Opacity(opacity: .85, child: tile),
            ),
          ),
          childWhenDragging: Opacity(opacity: .25, child: tile),
          child: tile,
        ),
      ),
    ),
  );

  final _search = TextEditingController();
  _Group _group = _Group.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    bool matches(String name) => name.toLowerCase().contains(query);
    final localAll = widget.decks.where((d) => !d.isBuiltin).toList()
      ..sort((a, b) => _rank(a.deckName).compareTo(_rank(b.deckName)));
    final builtinAll = widget.decks.where((d) => d.isBuiltin).toList();
    final local = localAll.where((d) => matches(d.deckName)).toList();
    final builtin = builtinAll.where((d) => matches(d.deckName)).toList();
    final cloud = DeckDisplayOrder.sort(
      widget.cloudDecks.where((d) => matches(d.name)),
      _order,
      (d) => 'cloud:${d.deckId}',
    );
    final visible = DeckDisplayOrder.sort<_Entry>(
      <_Entry>[
        if (_group != _Group.cloud && _group != _Group.builtin)
          for (final d in local) _Entry.local(d),
        if (_group != _Group.local && _group != _Group.builtin)
          for (final d in cloud) _Entry.cloud(d),
        if (_group != _Group.local && _group != _Group.cloud)
          for (final d in builtin) _Entry.local(d),
      ],
      _order,
      (e) => e.cloud != null
          ? 'cloud:${e.cloud!.deckId}'
          : e.local!.isBuiltin
          ? 'builtin:${e.local!.deckName}'
          : e.local!.deckName,
    );
    final total = widget.decks.length + widget.cloudDecks.length;
    final empty = total == 0;
    Widget filter(_Group group, String label, int count) => DeckFilter(
      key: Key('deck-filter-${group.name}'),
      label: '$label  $count',
      selected: _group == group,
      onPressed: () => setState(() => _group = group),
    );
    final emptyHint = empty
        ? '暂无卡组'
        : _group == _Group.cloud && widget.cloudDecks.isEmpty && query.isEmpty
        ? (widget.cloudError != null
              ? '云卡组加载失败：${widget.cloudError}'
              : widget.loggedIn
              ? '暂无云卡组'
              : '登录 MyCard 账号后同步云卡组')
        : query.isEmpty
        ? '该分类暂无卡组'
        : '未找到匹配的卡组';
    return LayoutBuilder(
      builder: (context, bounds) {
        final layout = DeckLayout(bounds);
        return CustomScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            if (!empty)
              SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: layout.inset,
                  vertical: layout.short ? 8 : 16,
                ),
                sliver: SliverToBoxAdapter(
                  child: DeckToolbar(
                    search: TextField(
                      key: const Key('local-deck-search'),
                      controller: _search,
                      style: DeckCenterTheme.textStyle(14),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: '搜索我的卡组',
                        prefixIcon: const Icon(Icons.search, size: 21),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清空',
                                onPressed: () => setState(_search.clear),
                                icon: const Icon(Icons.close, size: 18),
                              ),
                      ),
                    ),
                    action: widget.onImport == null
                        ? null
                        : OutlinedButton.icon(
                            key: const ValueKey('import-ydk-button'),
                            onPressed: widget.onImport,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              minimumSize: const Size(44, 44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(
                              Icons.file_download_outlined,
                              size: 19,
                            ),
                            label: const Text('导入 YDK'),
                          ),
                    filters: Row(
                      children: [
                        filter(_Group.all, '全部', total),
                        filter(_Group.local, '本地卡组', localAll.length),
                        filter(_Group.cloud, '云卡组', widget.cloudDecks.length),
                        filter(_Group.builtin, '内置', builtinAll.length),
                      ],
                    ),
                  ),
                ),
              ),
            if (visible.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  key: const ValueKey('empty-decks'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.style_outlined,
                        size: 42,
                        color: DeckCenterTheme.faint,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        emptyHint,
                        style: DeckCenterTheme.textStyle(
                          16,
                          color: DeckCenterTheme.body,
                        ),
                      ),
                      if (empty && widget.onImport != null)
                        TextButton(
                          key: const ValueKey('empty-import-ydk'),
                          onPressed: widget.onImport,
                          child: const Text('导入 YDK'),
                        ),
                      if (!empty)
                        TextButton(
                          onPressed: () => setState(() {
                            _search.clear();
                            _group = _Group.all;
                          }),
                          child: const Text('查看全部'),
                        ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  layout.inset,
                  0,
                  layout.inset,
                  layout.inset,
                ),
                sliver: SliverGrid.builder(
                  gridDelegate: layout.grid(context),
                  itemCount: visible.length,
                  itemBuilder: (_, i) {
                    final entry = visible[i];
                    final cloud = entry.cloud;
                    if (cloud != null) {
                      return _sortable(
                        'cloud:${cloud.deckId}',
                        _CloudDeckListTile(deck: cloud),
                      );
                    }
                    return entry.local!.isBuiltin
                        ? _DeckListTile(deck: entry.local!)
                        : _sortable(
                            entry.local!.deckName,
                            _DeckListTile(deck: entry.local!),
                          );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Entry {
  const _Entry.local(DeckInfo deck) : local = deck, cloud = null;
  const _Entry.cloud(MdPro3DeckInfo deck) : local = null, cloud = deck;
  final DeckInfo? local;
  final MdPro3DeckInfo? cloud;
}

class _MenuText extends StatelessWidget {
  const _MenuText(this.text, {this.danger = false});
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: DeckCenterTheme.textStyle(
      14,
      color: danger ? DeckCenterTheme.danger : DeckCenterTheme.text,
    ),
  );
}
