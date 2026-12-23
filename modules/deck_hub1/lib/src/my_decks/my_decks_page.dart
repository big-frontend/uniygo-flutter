import 'package:biz/widgets/card_image.dart';
import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/service_singleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import '../deck_theme.dart';
import '../widgets/deck_detail_page.dart';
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
          style: DeckCenterTheme.textStyle(10, color: DeckCenterTheme.muted),
        ),
      ),
      data: (decks) =>
          MyDecksContent(decks: decks, onImport: () => importYdk(context, ref)),
    );
  }

  static Future<void> createDeck(BuildContext context, WidgetRef ref) async {
    final name = await _askText(context, '新建卡组', '卡组名');
    if (name == null || name.trim().isEmpty) return;
    if (context.mounted) {
      await _openEditor(context, ref, DeckInfo(deckName: name.trim()));
    }
  }

  static Future<void> importYdk(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final content = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14203A),
        title: const Text('导入 YDK', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          maxLines: 10,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: const InputDecoration(
            hintText: '粘贴 YDK 文本…',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (content == null || content.trim().isEmpty) return;
    if (!context.mounted) return;
    final name = await _askText(context, '导入为', '卡组名');
    if (name == null || name.trim().isEmpty) return;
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
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProviderScope(
          child: DeckEditorPage(args: {'initialDeckName': deck.deckName}),
        ),
      ),
    );
    // 编辑器可能保存/改名了卡组，返回后刷新列表以显示最新。
    await notifier.refresh();
  }

  static Future<String?> _askText(
    BuildContext context,
    String title,
    String hint,
  ) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14203A),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}

class _DeckListTile extends ConsumerWidget {
  const _DeckListTile({required this.deck});
  final DeckInfo deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: DeckCenterTheme.panelAlt,
    child: InkWell(
      onTap: () => MyDecksPage._openEditor(context, ref, deck),
      child: Container(
        key: const ValueKey('user-deck-row'),
        width: 796,
        height: 44,
        decoration: DeckCenterTheme.panelDecoration(
          color: DeckCenterTheme.panelAlt,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            _DeckCover(
              code: deck.mainDeck.firstOrNull?.code,
              width: 22,
              height: 32,
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 360,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deck.deckName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DeckCenterTheme.textStyle(10),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _counts(deck),
                    style: DeckCenterTheme.textStyle(
                      7,
                      color: DeckCenterTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
            const _CardPreviewStrip(count: 6, width: 20, height: 30, gap: 6),
            const Spacer(),
            TextButton(
              onPressed: () => MyDecksPage._openEditor(context, ref, deck),
              style: TextButton.styleFrom(
                foregroundColor: DeckCenterTheme.cyan,
                minimumSize: const Size(42, 44),
                padding: EdgeInsets.zero,
                textStyle: DeckCenterTheme.textStyle(
                  8,
                  color: DeckCenterTheme.cyan,
                ),
              ),
              child: const Text('编辑'),
            ),
            PopupMenuButton<String>(
              key: ValueKey('deck-menu-${deck.deckName}'),
              tooltip: '更多操作',
              icon: const Text(
                '⋯',
                style: TextStyle(color: DeckCenterTheme.muted, fontSize: 14),
              ),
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
          ],
        ),
      ),
    ),
  );

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final decks = ref.read(myDecksControllerProvider.notifier);
    switch (action) {
      case 'rename':
        final name = await MyDecksPage._askText(context, '重命名', '新卡组名');
        if (name == null || name.trim().isEmpty) return;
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
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF14203A),
            title: const Text('删除卡组', style: TextStyle(color: Colors.white)),
            content: Text(
              '确定删除「${deck.deckName}」吗？',
              style: const TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.redAccent,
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

/// 固定画板中的分组内容，也用于 widget 测试验证布局。
class MyDecksContent extends StatelessWidget {
  const MyDecksContent({super.key, required this.decks, this.onImport});
  final List<DeckInfo> decks;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    final user = decks.where((deck) => !deck.isBuiltin).toList();
    final builtin = decks.where((deck) => deck.isBuiltin).toList();
    if (decks.isEmpty) {
      return Center(
        key: const ValueKey('empty-decks'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.style_outlined,
              size: 30,
              color: DeckCenterTheme.faint,
            ),
            const SizedBox(height: 8),
            Text(
              '暂无卡组',
              style: DeckCenterTheme.textStyle(11, color: DeckCenterTheme.body),
            ),
            const SizedBox(height: 4),
            Text(
              '点击右下角新建卡组，或导入 YDK',
              style: DeckCenterTheme.textStyle(8, color: DeckCenterTheme.muted),
            ),
            if (onImport != null)
              TextButton(
                key: const ValueKey('empty-import-ydk'),
                onPressed: onImport,
                child: const Text('导入 YDK'),
              ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 13, 24, 0),
      children: [
        if (user.isNotEmpty) ...[
          _SectionHeader(
            title: '自建卡组',
            count: user.length,
            description: '点击进入编辑 · 更多操作：复制 YDK / 发布 / 删除',
            color: DeckCenterTheme.cyan,
            onImport: onImport,
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < user.length; i++) ...[
            _DeckListTile(deck: user[i]),
            if (i != user.length - 1) const SizedBox(height: 8),
          ],
        ],
        if (builtin.isNotEmpty) ...[
          const SizedBox(height: 13),
          _SectionHeader(
            title: '内置示例',
            count: builtin.length,
            description: '点击查看详情 · 可复制为自建卡组',
            color: DeckCenterTheme.green,
          ),
          const SizedBox(height: 5),
          SizedBox(height: 80, child: _BuiltinDecksScroller(decks: builtin)),
        ],
      ],
    );
  }
}

/// 内置卡组横向列表：Web/桌面支持竖向滚轮横向滚动、鼠标拖动与可拖滚动条。
class _BuiltinDecksScroller extends StatefulWidget {
  const _BuiltinDecksScroller({required this.decks});

  final List<DeckInfo> decks;

  @override
  State<_BuiltinDecksScroller> createState() => _BuiltinDecksScrollerState();
}

class _BuiltinDecksScrollerState extends State<_BuiltinDecksScroller> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_controller.hasClients) return;
    final delta = event.scrollDelta.dx != 0
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    if (delta == 0) return;
    final position = _controller.position;
    if (position.maxScrollExtent <= 0) return;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!_controller.hasClients) return;
      final current = _controller.position;
      _controller.jumpTo(
        (_controller.offset + delta).clamp(
          current.minScrollExtent,
          current.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(
      scrollbars: false,
      dragDevices: {
        ...ScrollConfiguration.of(context).dragDevices,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
      },
    ),
    child: Listener(
      onPointerSignal: _onPointerSignal,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        thickness: 3,
        radius: const Radius.circular(2),
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: ListView.separated(
          key: const ValueKey('builtin-decks-list'),
          controller: _controller,
          primary: false,
          physics: const ClampingScrollPhysics(),
          scrollDirection: Axis.horizontal,
          itemCount: widget.decks.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (context, index) =>
              _BuiltinDeckCard(deck: widget.decks[index]),
        ),
      ),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.description,
    required this.color,
    this.onImport,
  });
  final String title;
  final int count;
  final String description;
  final Color color;
  final VoidCallback? onImport;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 16,
    child: Row(
      children: [
        Text(
          '$title  $count',
          style: DeckCenterTheme.textStyle(10, color: color),
        ),
        const SizedBox(width: 40),
        Text(
          description,
          style: DeckCenterTheme.textStyle(7, color: DeckCenterTheme.faint),
        ),
        const Spacer(),
        if (onImport != null)
          InkWell(
            key: const ValueKey('import-ydk-button'),
            onTap: onImport,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                '导入 YDK',
                style: DeckCenterTheme.textStyle(
                  7,
                  color: DeckCenterTheme.cyan,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _BuiltinDeckCard extends ConsumerWidget {
  const _BuiltinDeckCard({required this.deck});
  final DeckInfo deck;
  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final name = await MyDecksPage._askText(context, '复制为自建卡组', '卡组名');
    if (name == null || name.trim().isEmpty) return;
    await ref
        .read(myDecksControllerProvider.notifier)
        .copyToLocal(deck, rename: name.trim());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DeckDetailDialog.local(deck: deck),
        ),
      ),
      child: Container(
        key: const ValueKey('builtin-deck-card'),
        width: 252,
        height: 80,
        padding: const EdgeInsets.all(10),
        decoration: DeckCenterTheme.panelDecoration(
          color: DeckCenterTheme.panelAlt,
        ),
        child: Row(
          children: [
            _DeckCover(
              code: deck.mainDeck.firstOrNull?.code,
              width: 28,
              height: 40,
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          deck.deckName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DeckCenterTheme.textStyle(9),
                        ),
                      ),
                      Text(
                        '内置',
                        style: DeckCenterTheme.textStyle(
                          7,
                          color: DeckCenterTheme.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _counts(deck),
                    style: DeckCenterTheme.textStyle(
                      7,
                      color: DeckCenterTheme.muted,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => _copy(context, ref),
                    child: Text(
                      '复制为自建卡组',
                      style: DeckCenterTheme.textStyle(
                        7.5,
                        color: DeckCenterTheme.cyan,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DeckCover extends StatelessWidget {
  const _DeckCover({this.code, required this.width, required this.height});
  final int? code;
  final double width;
  final double height;
  @override
  Widget build(BuildContext context) => code != null
      ? CardImage(
          key: ValueKey(code),
          code: code!,
          width: width,
          height: height,
        )
      : Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: const Color(0xFF17364B),
            borderRadius: BorderRadius.circular(2),
          ),
        );
}

class _CardPreviewStrip extends StatelessWidget {
  const _CardPreviewStrip({
    required this.count,
    required this.width,
    required this.height,
    required this.gap,
  });
  final int count;
  final double width;
  final double height;
  final double gap;
  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xFF17364B),
      Color(0xFF254A5F),
      Color(0xFF31566B),
      Color(0xFF1F3B52),
      Color(0xFF284A62),
      Color(0xFF345C73),
    ];
    return SizedBox(
      width: width + (count - 1) * (width + gap),
      height: height,
      child: Stack(
        children: [
          for (var i = 0; i < count; i++)
            Positioned(
              left: i * (width + gap),
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: colors[i % colors.length],
                  border: Border.all(color: DeckCenterTheme.border),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
        ],
      ),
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
      10,
      color: danger ? DeckCenterTheme.danger : DeckCenterTheme.text,
    ),
  );
}

String _counts(DeckInfo deck) =>
    '主 ${deck.mainCount} · 额外 ${deck.extraCount} · 副 ${deck.sideCount}';
