/// cardlive —— 游戏王召唤动画库 + 鉴赏应用。
///
/// 全仓库召唤动画的单一来源（阶段 1：架构迁移）：
/// - 权威分类 [SummonCategory]（12 类）与推断函数；
/// - 按类别的视觉主题 [SummonTheme]（鉴赏/场地双色板）；
/// - 通用 FIFO 队列驱动器 [SummonQueueDriver] + 类别动画注册表；
/// - 场地 2D 播放器 [FieldSummonPlayer]（决斗内小特效）；
/// - 全屏鉴赏动效（[SummonGame] + [SummonOverlay]/[SummonInline]）；
/// - flame_3d 3D 演出（[SummonGame3D]/[SummonOverlay3D]，不支持 Web）；
/// - 多怪兽共享舞台 [CardLivePage]（flutter_scene）。
library;

// 核心
export 'src/category.dart';
export 'src/spec.dart';
export 'src/registry.dart';
export 'src/summon_manager.dart';
export 'src/summon_queue_driver.dart';

// 2D
export 'src/themes/summon_theme.dart';
export 'src/themes/theme_provider.dart';
export 'src/components/field_summon_player.dart';
export 'src/summon_game.dart';
export 'src/twod/stage_sequence.dart';
export 'src/components/beam_component.dart';
export 'src/components/card_sprite.dart';
export 'src/components/particle_system.dart';
export 'src/components/ring_component.dart';

// 3D
export 'src/summon_game_3d.dart';
export 'src/widgets/summon_overlay_3d.dart';

// 入口与鉴赏
export 'src/widgets/summon_overlay.dart';
export 'src/widgets/summon_inline.dart';
export 'src/card_live_page.dart';
export 'src/stage/stage_controller.dart';
