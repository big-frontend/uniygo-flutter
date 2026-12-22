import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'stage/monster_library.dart';
import 'stage/monster_scene_stage.dart';
import 'stage/stage_controller.dart';
import 'stage/stage_roster.dart';
import 'themes/stage_style.dart';
import 'widgets/stage_audio.dart';
import 'widgets/stage_music_controls.dart';
import 'stage/stage_venue_layout.dart';

typedef CardLiveStageBuilder =
    Widget Function(BuildContext context, StageController controller);

/// 一个持续存在的舞台：卡片预览与添加分开，每张卡只登台一次。
class CardLivePage extends StatefulWidget {
  const CardLivePage({super.key, this.stageBuilder});

  /// 允许测试和宿主预览在没有 GPU 的环境中替换场景。
  final CardLiveStageBuilder? stageBuilder;

  @override
  State<CardLivePage> createState() => _CardLivePageState();
}

class _CardLivePageState extends State<CardLivePage> {
  final StageController _stage = StageController();
  StageAudio? _audio;
  @override
  void initState() {
    super.initState();
    if (widget.stageBuilder == null) {
      _audio = StageAudio();
      unawaited(_audio!.start());
    }
  }

  @override
  void dispose() {
    _audio?.dispose();
    _stage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: StageStyle.gold,
        brightness: Brightness.dark,
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 400),
      ),
    ),
    child: Scaffold(
      backgroundColor: StageStyle.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _stage,
          builder: (context, _) => Column(
            children: [
              _header(context),
              const Divider(height: 1, color: StageStyle.line),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow =
                        constraints.maxWidth < 760 ||
                        (constraints.maxWidth < 900 &&
                            constraints.maxHeight > 500);
                    final stage = Column(
                      children: [
                        Expanded(child: _stageFloor(context)),
                        if (_stage.actors.isNotEmpty)
                          StageRoster(controller: _stage)
                        else
                          const SizedBox(
                            height: 98,
                            child: Center(
                              child: Text(
                                '舞台共 ${StageVenueLayout.capacity} 席 · 点击卡片预览或添加登台',
                                style: TextStyle(
                                  color: StageStyle.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                    // 切换方向时保留舞台的 Element，避免销毁已加载的 GPU 场景。
                    return Flex(
                      direction: narrow ? Axis.vertical : Axis.horizontal,
                      children: [
                        Expanded(child: stage),
                        if (narrow)
                          const Divider(height: 1, color: StageStyle.line)
                        else
                          const VerticalDivider(
                            width: 1,
                            color: StageStyle.line,
                          ),
                        SizedBox(
                          width: narrow ? null : 288,
                          height: narrow ? 154 : null,
                          child: MonsterLibrary(
                            key: ValueKey(narrow),
                            controller: _stage,
                            horizontal: narrow,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 20, 12),
    child: Row(
      children: [
        IconButton(
          tooltip: '返回',
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back, color: StageStyle.muted, size: 20),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MONSTER STAGE',
                style: TextStyle(
                  color: StageStyle.gold,
                  fontSize: 10,
                  letterSpacing: 3,
                ),
              ),
              SizedBox(height: 5),
              Text(
                '怪兽舞台',
                style: TextStyle(
                  color: StageStyle.text,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        if (_audio case final audio?) StageMusicControls(audio: audio),
        Text(
          '${_stage.actors.length} 位在场',
          key: const ValueKey('cardlive-count'),
          style: const TextStyle(color: StageStyle.muted, fontSize: 12),
        ),
        const SizedBox(width: 12),
        IconButton(
          key: const ValueKey('cardlive-clear'),
          tooltip: '全部退场',
          onPressed: _stage.actors.isEmpty ? null : _stage.clear,
          icon: Icon(
            Icons.layers_clear_outlined,
            size: 20,
            color: _stage.actors.isEmpty ? StageStyle.line : StageStyle.gold,
          ),
        ),
      ],
    ),
  );

  Widget _stageFloor(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0, 0.1),
        radius: 0.9,
        colors: [Color(0xFF182638), StageStyle.background],
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child:
              widget.stageBuilder?.call(context, _stage) ??
              MonsterSceneStage(
                key: const ValueKey('cardlive-scene'),
                controller: _stage,
                onCue: (cue) => unawaited(_audio?.onCue(cue)),
                onRoar: () => unawaited(_audio?.onRoar()),
                onSummon: (id) {
                  final audio = _audio;
                  if (audio != null) unawaited(audio.onSummon(id));
                },
              ),
        ),
        const Positioned(
          top: 20,
          left: 24,
          child: IgnorePointer(
            child: Row(
              children: [
                Icon(Icons.circle, size: 6, color: StageStyle.gold),
                SizedBox(width: 8),
                Text(
                  'LIVE FLOOR',
                  style: TextStyle(
                    color: StageStyle.muted,
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_stage.actors.isEmpty && widget.stageBuilder != null)
          const Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 42,
                      color: StageStyle.gold,
                    ),
                    SizedBox(height: 20),
                    Text(
                      '舞台，等你开场',
                      style: TextStyle(
                        color: StageStyle.text,
                        fontSize: 23,
                        letterSpacing: 2,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      '从卡库邀请第一位怪兽',
                      style: TextStyle(color: StageStyle.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const Positioned(
          left: 24,
          bottom: 22,
          child: IgnorePointer(
            child: Text(
              '点模型特写 · 上下拖动垂直环绕 · 滚轮缩放',
              style: TextStyle(color: StageStyle.muted, fontSize: 10),
            ),
          ),
        ),
      ],
    ),
  );
}
