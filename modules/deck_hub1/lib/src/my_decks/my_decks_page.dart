import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/service_singleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import '../deck_theme.dart';
import '../widgets/deck_navigation.dart';
import '../widgets/deck_detail_page.dart';
import '../widgets/deck_tile.dart';
import '../widgets/deck_toolbar.dart';
import 'my_decks_controller.dart';
import '../editor/deck_editor_page.dart';

/// 我的卡组页：本地卡组 CRUD + YDK 导入导出 + 发布到市场。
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
      data: (decks) =>
          MyDecksContent(decks: decks, onImport: () => importYdk(context, ref)),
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
        child: DeckEditorPage(args: {'initialDeckName': deck.deckName}),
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
  }) {
    var value = '';
    return showDialog<String>(
      useSafeArea: false,
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: DeckCenterTheme.panel,
        title: Text(title, style: const TextStyle(color: DeckCenterTheme.text)),
        content: TextField(
          autofocus: true,
          maxLines: multiline ? 8 : 1,
          onChanged: (text) => value = text,
          onSubmitted: multiline ? null : (text) => Navigator.pop(ctx, text),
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
        builtin ? '内置' : '自建',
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
                  PopupMenuItem(value: 'publish', child: _MenuText('发布到卡组市场')),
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
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('YDK 已复制到剪贴板')));
        }
      case 'publish':
        await _publish(context, ref);
      case 'delete':
        final confirmed = await showDialog<bool>(
          useSafeArea: false,
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: DeckCenterTheme.panel,
            title: const Text(
              '删除卡组',
              style: TextStyle(color: DeckCenterTheme.text),
            ),
            content: Text(
              '确定删除「${deck.deckName}」吗？',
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
                child: const Text('删除'),
              ),
            ],
          ),
        );
        if (confirmed == true) await decks.deleteDeck(deck.deckName);
    }
  }

  /// 发布到 MDPro3 卡组市场（二期）：需 MyCard 登录态。
  Future<void> _publish(BuildContext context, WidgetRef ref) async {
    final account = ref.read(myCardAccountProvider);
    if (account == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先在首页登录 MyCard 账号再发布')));
      return;
    }
    try {
      final api = DeckApiClient();
      final deckId = await api.generateDeckId();
      final coverCode = deck.mainDeck.isNotEmpty
          ? deck.mainDeck.first.code
          : deck.extraDeck.isNotEmpty
          ? deck.extraDeck.first.code
          : null;
      await api.uploadDeck(
        deck: MdPro3DeckInfo(
          deckId: deckId,
          name: deck.deckName,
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
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已发布到卡组市场')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('发布失败：$e')));
      }
    }
  }
}

enum _Group { all, user, builtin }

class MyDecksContent extends StatefulWidget {
  const MyDecksContent({super.key, required this.decks, this.onImport});
  final List<DeckInfo> decks;
  final VoidCallback? onImport;

  @override
  State<MyDecksContent> createState() => _MyDecksContentState();
}

class _MyDecksContentState extends State<MyDecksContent> {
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
    final matching = widget.decks.where(
      (d) => d.deckName.toLowerCase().contains(query),
    );
    final mine = matching.where((d) => !d.isBuiltin).toList();
    final samples = matching.where((d) => d.isBuiltin).toList();
    final visible = [
      if (_group != _Group.builtin) ...mine,
      if (_group != _Group.user) ...samples,
    ];
    final empty = widget.decks.isEmpty;
    Widget filter(_Group group, String label, int count) => DeckFilter(
      key: Key('deck-filter-${group.name}'),
      label: '$label  $count',
      selected: _group == group,
      onPressed: () => setState(() => _group = group),
    );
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
                        hintText: '搜索本地卡组',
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
                        filter(_Group.all, '全部', mine.length + samples.length),
                        filter(_Group.user, '自建', mine.length),
                        filter(_Group.builtin, '内置', samples.length),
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
                        empty
                            ? '暂无卡组'
                            : query.isEmpty
                            ? '该分类暂无卡组'
                            : '未找到匹配的卡组',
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
                  itemBuilder: (_, i) => _DeckListTile(deck: visible[i]),
                ),
              ),
          ],
        );
      },
    );
  }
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
