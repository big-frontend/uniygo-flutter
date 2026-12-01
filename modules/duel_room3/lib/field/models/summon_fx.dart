/// 召唤特效的种类（场景层自有枚举，biz 的 `SummonEffectType` 由桥接层映射）。
///
/// 每种对应一套颜色 + 一道门型：普通/特殊/反转/盖放是「召唤门」，
/// 仪式/融合/同调/超量/连接各有自己的光柱与色板（色板在
/// `fx/effects_manager.dart`，属于渲染细节，不进模型层）。
library;

enum SummonFx { normal, special, flip, set, ritual, fusion, synchro, xyz, link }
