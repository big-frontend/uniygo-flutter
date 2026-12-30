import 'package:dart_frog/dart_frog.dart';

import 'package:ygo_voice_server/services/voice_hub.dart';

/// 进程内唯一的语音信令房间中心（单实例部署；多实例需改为共享存储广播）。
final _hub = VoiceHub();

Handler middleware(Handler handler) =>
    handler.use(provider<VoiceHub>((_) => _hub));
