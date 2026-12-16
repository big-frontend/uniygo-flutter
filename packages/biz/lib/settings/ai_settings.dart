/// 人机对决的 AI 偏好：来源（本地 / 233 服）与本地推理模型。
///
/// 设置页「AI 设置」写入，人机对决开局时读取。
library;

/// 本地推理模型：端侧 ygo-agent / 规则 AI / 远端 HTTP predict。
enum AiModel {
  onDevice('端侧模型'),
  rule('规则 AI'),
  remote('远端模型');

  const AiModel(this.label);

  final String label;
}

/// AI 偏好。
class AiSettings {
  const AiSettings({this.useServer233 = false, this.model = AiModel.onDevice});

  final bool useServer233;
  final AiModel model;

  /// 传给 [RoomOptions.agent]：-1 规则 AI / 0 端侧 / 1 远端。
  int get agent => switch (model) {
    AiModel.rule => -1,
    AiModel.remote => 1,
    AiModel.onDevice => 0,
  };

  AiSettings copyWith({bool? useServer233, AiModel? model}) => AiSettings(
    useServer233: useServer233 ?? this.useServer233,
    model: model ?? this.model,
  );
}
