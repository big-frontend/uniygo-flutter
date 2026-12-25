import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/field/widgets/inspector/card_detail_layout.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/field/widgets/phase_banner.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'package:flutter_test/flutter_test.dart';

class _LayoutDependent extends StatefulWidget {
  const _LayoutDependent({required this.dependencies});

  final ValueNotifier<int> dependencies;

  @override
  State<_LayoutDependent> createState() => _LayoutDependentState();
}

class _LayoutDependentState extends State<_LayoutDependent> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    DuelRoomLayout.of(context);
    widget.dependencies.value++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('阶段横幅停留时对齐场地中心，不受单侧刘海影响', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in const [
      Size(900, 390),
      Size(1180, 820),
      Size(1920, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: size,
                padding: const EdgeInsets.only(left: 44),
              ),
              child: Stack(
                children: [
                  PhaseBanner(key: ValueKey(size), phase: DuelPhase.m1),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.getCenter(
          find.descendant(
            of: find.byType(PhaseBanner),
            matching: find.byType(Opacity),
          ),
        ),
        size.center(Offset.zero),
      );
    }
  });

  testWidgets('横屏安全区与桌面、Web 窗口变化时重新计算布局', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    late DuelRoomLayoutSpec spec;
    final viewport = DuelRoomViewport(
      child: Builder(
        builder: (context) {
          spec = DuelRoomLayout.of(context);
          return const SizedBox();
        },
      ),
    );
    Future<void> resize(
      Size size, [
      EdgeInsets padding = EdgeInsets.zero,
    ]) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size, padding: padding),
          child: viewport,
        ),
      );
      expect(spec.viewport, size);
    }

    await resize(
      const Size(844, 390),
      const EdgeInsets.fromLTRB(36, 0, 36, 16),
    );
    expect(spec.safeRect, const Rect.fromLTRB(36, 0, 808, 374));
    expect(spec.scale, closeTo(374 / 1080, 1e-9));
    await resize(const Size(1920, 1080));
    expect(spec.scale, 1.0);
    expect(spec.handCardHeight, closeTo(151.2, 1e-9));
  });

  testWidgets('沉浸式挖孔屏：padding 被消费为 0 时仍按 viewPadding 让开挖孔', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    const size = Size(844, 390);
    tester.view.physicalSize = size;
    late DuelRoomLayoutSpec spec;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: size,
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.fromLTRB(44, 0, 44, 20),
        ),
        child: DuelRoomViewport(
          child: Builder(
            builder: (context) {
              spec = DuelRoomLayout.of(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(spec.safeRect, const Rect.fromLTRB(44, 0, 800, 370));
    expect(spec.safePadding.left, 44);
    expect(spec.safePadding.right, 44);
    expect(spec.safePadding.bottom, 20);
    // 卡详情抽屉整体左移一个安全区左内边距：到物理屏幕左缘的距离与桌面一致
    // （即 panelGap），宽度不变。
    final drawer = cardDetailDrawerRect(spec);
    expect(drawer.left, closeTo(spec.panelGap, 1e-9));
    expect(
      drawer.width,
      closeTo(cardDetailDrawerWidth(spec).clamp(0.0, spec.safeRect.width), 1e-9),
    );
  });

  testWidgets('padding 与 viewPadding 逐侧取大：系统栏保留、挖孔额外让开', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    const size = Size(844, 390);
    tester.view.physicalSize = size;
    late DuelRoomLayoutSpec spec;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: size,
          padding: EdgeInsets.fromLTRB(36, 10, 20, 16),
          viewPadding: EdgeInsets.fromLTRB(44, 0, 44, 20),
        ),
        child: DuelRoomViewport(
          child: Builder(
            builder: (context) {
              spec = DuelRoomLayout.of(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    // 左 44（viewPadding 大）、顶 10（padding 大）、右 44、底 20。
    expect(spec.safeRect, const Rect.fromLTRB(44, 10, 800, 370));
  });

  group('DuelRoomLayoutSpec.fixed', () {
    test('桌面基准几何（1920×1080，scale=1）', () {
      const spec = DuelRoomLayoutSpec.fixed;
      expect(spec.viewport, const Size(1920, 1080));
      expect(spec.safePadding, EdgeInsets.zero);
      expect(spec.safeRect, const Rect.fromLTWH(0, 0, 1920, 1080));
      expect(spec.scale, 1.0);
      expect(spec.pagePadding, 18);
      expect(spec.dialogMaxSize, const Size(860, 764));
      expect(spec.dockedPanelWidth, 520);
      expect(spec.gridColumns, 5);
      expect(spec.minimumTapExtent, 44);
      expect(spec.topHudHeight, 52);
      expect(spec.handBarHeight, closeTo(151.2 * .82, 1e-9));
      expect(spec.panelGap, 18);
      expect(spec.handCardHeight, closeTo(151.2, 1e-9));
      expect(spec.statusScale, 1.3);
      expect(spec.uiScale, 1.32);
      expect(spec.dockedGridColumns, 4);
    });

    test('常量实例恒等', () {
      expect(
        identical(DuelRoomLayoutSpec.fixed, DuelRoomLayoutSpec.fixed),
        isTrue,
      );
      expect(
        DuelRoomLayoutSpec.fixed.hashCode,
        DuelRoomLayoutSpec.fixed.hashCode,
      );
    });
  });

  testWidgets('DuelRoomLayout exposes spec', (tester) async {
    await tester.pumpWidget(
      DuelRoomLayout(spec: DuelRoomLayoutSpec.fixed, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    expect(DuelRoomLayout.of(context), DuelRoomLayoutSpec.fixed);
    expect(DuelRoomLayout.maybeOf(context), DuelRoomLayoutSpec.fixed);
  });

  testWidgets('无 DuelRoomLayout 祖先时回退到 fixed', (tester) async {
    late DuelRoomLayoutSpec spec;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          spec = DuelRoomLayout.of(context);
          return const SizedBox();
        },
      ),
    );
    expect(spec, DuelRoomLayoutSpec.fixed);
  });

  testWidgets('同一常量 spec 不触发重复依赖通知', (tester) async {
    final dependencies = ValueNotifier(0);
    final dependent = _LayoutDependent(dependencies: dependencies);
    await tester.pumpWidget(
      DuelRoomLayout(spec: DuelRoomLayoutSpec.fixed, child: dependent),
    );
    await tester.pumpWidget(
      DuelRoomLayout(spec: DuelRoomLayoutSpec.fixed, child: dependent),
    );
    expect(dependencies.value, 1);
  });

  group('单基准等比缩放（min 双轴 fit + 密度下限）', () {
    DuelRoomLayoutSpec resolve(
      Size size, [
      EdgeInsets padding = EdgeInsets.zero,
    ]) => DuelRoomLayoutSpec.resolve(size, padding);

    test('scale = min(宽比, 高比)：16:9 及更宽由屏高决定，更窄由屏宽决定', () {
      final norm = resolve(const Size(1920, 1080));
      final wide = resolve(const Size(2560, 1080));
      final phone = resolve(
        const Size(844, 390),
        const EdgeInsets.fromLTRB(36, 0, 36, 16),
      );
      // 667×390 比 16:9 更窄（1.71:1），必须由屏宽决定，否则横向溢出。
      final narrowPhone = resolve(const Size(667, 390));
      final laptop = resolve(const Size(1920, 1200));
      final surface = resolve(const Size(1504, 1000));
      final tablet = resolve(const Size(1366, 1024));

      expect(norm.scale, 1.0);
      expect(wide.scale, 1.0);
      expect(phone.scale, closeTo(374 / 1080, 1e-9));
      expect(narrowPhone.scale, closeTo(667 / 1920, 1e-9));
      expect(laptop.scale, 1.0);
      expect(surface.scale, closeTo(1504 / 1920, 1e-9));
      expect(tablet.scale, closeTo(1366 / 1920, 1e-9));

      // 任何屏幕，1920×1080 设计坐标都不会溢出安全区。
      for (final spec in [
        norm,
        wide,
        phone,
        narrowPhone,
        laptop,
        surface,
        tablet,
      ]) {
        expect(
          1920 * spec.scale,
          lessThanOrEqualTo(spec.safeRect.width + 1e-6),
        );
        expect(
          1080 * spec.scale,
          lessThanOrEqualTo(spec.safeRect.height + 1e-6),
        );
        expect(spec.slackX, greaterThanOrEqualTo(0));
        expect(spec.slackY, greaterThanOrEqualTo(0));
      }

      // 宽屏富余在横向，窄高比屏富余在纵向。
      expect(phone.slackX, closeTo(772 - 1920 * phone.scale, 1e-6));
      expect(phone.slackY, closeTo(0, 1e-6));
      expect(laptop.slackX, closeTo(0, 1e-6));
      expect(laptop.slackY, closeTo(120, 1e-6));
      expect(tablet.slackX, closeTo(0, 1e-6));
      expect(tablet.slackY, closeTo(1024 - 1080 * tablet.scale, 1e-6));

      // 世界 / 舞台几何严格随 scale 等比：手牌、名牌、HUD 带、停靠面板。
      for (final spec in [phone, narrowPhone, surface, tablet]) {
        expect(
          spec.handCardHeight,
          closeTo(norm.handCardHeight * spec.scale, 1e-9),
        );
        expect(
          spec.fieldHudInset,
          closeTo(norm.fieldHudInset * spec.scale, 1e-9),
        );
        expect(spec.statusScale, closeTo(norm.statusScale * spec.scale, 1e-9));
        expect(
          spec.dockedPanelWidth,
          closeTo(spec.profile.panelWidth * spec.profileScale, 1e-9),
        );
        expect(spec.pagePadding, closeTo(norm.pagePadding * spec.scale, 1e-9));
        expect(
          spec.dialogMaxSize.width,
          closeTo(norm.dialogMaxSize.width * spec.scale, 1e-9),
        );
      }
    });

    test('手机横屏铺满宽屏：核心舞台/边缘锚点贴安全区左右边缘，不留黑边', () {
      final phone = resolve(
        const Size(844, 390),
        const EdgeInsets.fromLTRB(36, 0, 36, 16),
      );
      final stage = phone.stageRect;
      expect(stage.left, phone.safeRect.left);
      expect(stage.right, phone.safeRect.right);
      expect(
        stage.top,
        closeTo(phone.safeRect.top + phone.fieldHudInset, 1e-9),
      );
      expect(
        stage.bottom,
        closeTo(phone.safeRect.bottom - phone.fieldHudInset, 1e-9),
      );

      // 边缘 HUD 锚点贴实际屏幕左右边缘（非等比留边）。
      final left = phone.leftEdgeAnchor(80);
      expect(left.left, closeTo(phone.safeRect.left + phone.panelGap, 1e-9));
      final right = phone.rightEdgeAnchor;
      expect(right.right, closeTo(phone.safeRect.right - phone.panelGap, 1e-9));
      expect(right.width, closeTo(phone.dockedPanelWidth, 1e-9));

      // 固定比例核心内容居中且保持比例。
      const design = Size(588, 516);
      final core = phone.coreContentRect(design);
      expect(core.center.dx, closeTo(stage.center.dx, 1e-9));
      expect(
        core.width / core.height,
        closeTo(design.width / design.height, 1e-9),
      );
    });

    test('纵向富余并入上下 HUD 带：4:3 上棋盘与 HUD 仍按桌面比例', () {
      final desktop = resolve(const Size(1920, 1080));
      final tablet = resolve(const Size(1366, 1024));
      // 舞台高度 = 安全高 - 2×(HUD 带 + 纵向富余/2) = 1080×scale，
      // 即棋盘可用高度与桌面 1080p 的舞台高度严格同比例。
      final tabletStage = tablet.stageRect;
      expect(
        tabletStage.height,
        closeTo(
          (desktop.stageRect.height + desktop.slackY / 2 * 2) * tablet.scale,
          1e-6,
        ),
      );
      expect(
        tablet.safeRect.height - tabletStage.height,
        closeTo(2 * (tablet.fieldHudInset + tablet.slackY / 2), 1e-6),
      );
      // 非 4:3 的 1080p 仍保持 slackY=0，舞台几何不变。
      expect(desktop.slackY, 0);
      expect(
        desktop.stageRect.height,
        closeTo(1080 - 2 * desktop.fieldHudInset, 1e-9),
      );
    });

    test('上下 HUD 预留同时容得下手牌与名牌', () {
      for (final spec in [
        resolve(const Size(1920, 1080)),
        resolve(const Size(844, 390)),
        resolve(const Size(667, 320)),
        resolve(const Size(1366, 1024)),
      ]) {
        expect(
          spec.fieldHudInset,
          greaterThanOrEqualTo(spec.statusScale * 72 * .8),
        );
        expect(
          spec.fieldHudInset,
          greaterThanOrEqualTo(spec.handCardHeight * .8),
        );
      }
    });

    test('可读性密度下限：小屏 HUD 字号/舞台/工具栏不再线性缩小', () {
      final desktop = resolve(const Size(1920, 1080));
      final phone = resolve(const Size(844, 390));
      final tablet = resolve(const Size(1366, 1024));

      // 桌面基准密度不变。
      expect(desktop.uiScale, closeTo(1.32, 1e-9));
      expect(desktop.stageScale, 1.0);
      expect(desktop.toolbarScale, 1.0);

      // 手机：scale 仍严格等比（390/1080），界面使用手机基准。
      expect(phone.scale, closeTo(390 / 1080, 1e-9));
      expect(phone.uiScale, .62);
      expect(phone.stageScale, DuelRoomLayoutSpec.minDensityScale);
      expect(phone.scaledFont(16), closeTo(16 * .62, 1e-9));
      expect(phone.scaledFont(10, min: 11), 11);
      expect(phone.dockedGridColumns, 3);
      // 工具栏和菜单与棋盘等比，龙纹与边缘的距离也等比。
      expect(phone.toolbarScale, .75);
      expect(
        phone.actionScale,
        closeTo(desktop.actionScale * phone.scale, 1e-9),
      );
      for (final spec in [phone, desktop, tablet]) {
        expect(
          spec.crestCenter(right: false).dx,
          closeTo(240 * spec.scale, 1e-9),
        );
        expect(
          spec.viewport.width - spec.crestCenter(right: true).dx,
          closeTo(240 * spec.scale, 1e-9),
        );
      }
      // 舞台标题不再缩到 16.6pt。
      expect(phone.stageTitleSize, closeTo(48 * .7, 1e-9));

      // 平板密度仍按比例（不是所有非桌面都落到下限）。
      expect(tablet.uiScale, closeTo(.94 * tablet.profileScale, 1e-9));
      expect(tablet.toolbarScale, .75);
    });

    test('卡详情抽屉：卡图随 scale 等比，内边距跟随设备基准', () {
      final desktop = resolve(const Size(1920, 1080));
      final phone = resolve(const Size(844, 390));
      expect(
        cardDetailDrawerWidth(desktop),
        closeTo(300 + 14 * desktop.uiScale * 2 + 3.2, 1e-9),
      );
      expect(phone.uiScale, .62);
      expect(
        cardDetailDrawerWidth(phone),
        closeTo(
          146.0 * phone.profileScale +
              14 * phone.uiScale * 2 +
              1.6 * phone.scale * 2,
          1e-9,
        ),
      );
      expect(
        cardDetailDrawerWidth(phone),
        greaterThan(cardDetailDrawerWidth(desktop) * phone.scale),
      );
      expect(cardDetailMaxCardWidth(desktop), inInclusiveRange(270, 300));
      expect(
        cardDetailMaxCardWidth(phone) * 86 / 59,
        closeTo(cardDetailDrawerRect(phone).height * .4, 1e-6),
      );
      expect(desktop.gridColumns, 5);
    });

    test('停靠面板网格列数按可用宽度退化，缩略图不被压扁', () {
      expect(resolve(const Size(1920, 1080)).dockedGridColumns, 4);
      expect(resolve(const Size(2560, 1440)).dockedGridColumns, 4);
      expect(resolve(const Size(1366, 1024)).dockedGridColumns, 4);
      expect(resolve(const Size(844, 390)).dockedGridColumns, 3);
    });
  });
}
