import 'package:vector_math/vector_math.dart' as vm;

import '../../nodes/effects/stage_effects_node.dart';

/// 入场音效提示，对应 `assets/sounds/<name>.wav`。
enum EntranceSound {
  /// 破墙/闯入声。
  breach,

  /// 冲击/爆破声。
  blast,

  /// 雷声。
  thunder,
}

/// 入场演出期间的镜头参数，由 [StageEntrance.shot] 每帧返回。
///
/// [target] 是相机的世界坐标注视点；[yaw]/[pitch] 是水平/垂直环绕角（弧度，
/// 与 `stageOrbitOffset` 一致：yaw=0 时相机在目标 +Z 侧，pitch 为正时相机在目标上方）；
/// [radius] 是相机到目标的世界单位距离。
typedef StageShot = ({
  vm.Vector3 target,
  double yaw,
  double pitch,
  double radius,
});

/// 单个怪兽演员的入场演出编排接口。
///
/// 每个演员实例独享一个 `StageEntrance`：由 `StageActorNode` 在模型就绪后创建，
/// 并由 `MonsterSceneStage` 按 [duration] 驱动整段时间轴。`t` 统一表示
/// “入场开始后经过的秒数”（`0 <= t < duration`）。
///
/// 编排层在每帧按以下约定调用：
/// 1. 到达 [arrivalTime] 时触发“落定”效果（召唤法阵、评委反应、`onSummon` 回调）；
/// 2. 跨过 [sounds] 和 [roarTime] 时触发音效回调；
/// 3. 每帧调用 [transform] 得到模型局部变换，并调用 [tickEffects] 更新 [effects] 子树；
/// 4. 每帧调用 [shot] 取得镜头参数，驱动入场特写；
/// 5. `t >= duration` 或演员提前退场时，编排层从场景移除 [effects] 并调用 [finish]。
///
/// 坐标约定：模型变换相对传入的站位 `slot`（演员节点已移动到该世界坐标），
/// 特效节点和镜头目标使用世界坐标。
abstract class StageEntrance {
  /// 本演员专属的演出特效根节点。
  ///
  /// 入场开始时由编排层加入场景（初始 `visible = false`，进入入场阶段后每帧置为 true），
  /// 演出结束时整体移除。子节点可在实现类构造时或首次 [tickEffects] 时挂入。
  final StageEffectsNode effects = StageEffectsNode();

  /// 整段入场演出的时长（秒）。
  ///
  /// 达到该时间后编排层会移除 [effects]、调用 [finish]，并让演员切回待机动作。
  double get duration;

  /// 返回当前时刻要驱动的骨骼动画片段；返回 `null` 表示本帧不覆盖模型动画。
  ///
  /// `name` 必须是演员模型已解析出的动画片段名（如 `Walk`、`Raise`、`Flight`、
  /// `Breach`）；`time` 是片段内播放时间（秒）。
  ({String name, double time})? motion(double t) => null;

  /// 触发咆哮回调的时间点（秒）；`null` 表示本次入场没有咆哮。
  double? get roarTime => null;

  /// 入场音效时间表：`(触发时间秒, 音效)`。
  ///
  /// 编排层检测到 `t` 跨过对应时间点时播放一次该音效；默认无音效。
  List<(double, EntranceSound)> get sounds => const [];

  /// 入场结束或演员提前退场时的清理钩子，默认无操作。
  ///
  /// 编排层已在调用前从场景移除 [effects]；实现类只需恢复自身状态
  /// （例如 `ClayRise` 会把被临时隐藏的原始模型重新显示）。
  void finish() {}

  /// 召唤“落定”事件的时间点（秒）。
  ///
  /// 到达该时刻时，编排层添加召唤法阵效果并触发评委反应与 `onSummon` 回调。
  double get arrivalTime;

  /// 计算当前时刻应用到演员模型的局部变换。
  ///
  /// 返回的矩阵直接赋给 `StageActorNode.model.localTransform`；`slot` 是演员当前
  /// 世界坐标（向目标站位缓动中的位置）。实现中通常把世界轨迹换算为相对 `slot`
  /// 的偏移，并包含 GLB 导入后的朝向修正（常见为 `rotationY(pi)`）。
  vm.Matrix4 transform(double t, vm.Vector3 slot);

  /// 每帧更新 [effects] 子树中的粒子、光束、枪口、电弧等动态节点。
  ///
  /// 只在入场进行中调用；`slot` 为演员当前世界坐标，供需要跟随站位的特效定位。
  void tickEffects(double t, vm.Vector3 slot);

  /// 返回当前时刻的镜头参数；编排层会在入场结束前一直平滑跟随该镜头。
  StageShot shot(double t, vm.Vector3 slot);
}

/// 入场缓动函数：把 [time] 在 `[from, to]` 区间内的进度映射为平滑的 `0..1`。
///
/// 使用 smoothstep 曲线 `u²(3−2u)`；区间外分别钳制为 0 和 1。
double entranceEase(double time, double from, double to) {
  final u = ((time - from) / (to - from)).clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}
