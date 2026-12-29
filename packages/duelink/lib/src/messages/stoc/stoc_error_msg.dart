import 'dart:typed_data';
import '../../constants.dart';
import '../../protocol/buffer_io.dart';

/// STOC_ERROR_MSG (2)
///
/// 服务端错误消息。
///
/// 协议格式:
/// - errorType:  uint8   — 错误大类，取值见 [StocErrorType]
/// - (padding):  3 bytes
/// - errorCode:  uint32  — 具体错误码，含义由 [errorTypeValue] 决定：
///   - join: [StocJoinError]
///   - deck: 高 4 位为 [StocDeckError] 类别，低 28 位为卡号或数量
///   - side: 通常为 0
///   - version: 服务端 PRO_VERSION（`major = code >> 12` 等）
///
/// 参考 ygopro `gframe/network.h` / `gframe/duelclient.cpp` 与 neos-ts 的
/// `errorMsg.ts` 定义。
class StocErrorMsg {
  final int errorType;
  final int errorCode;
  const StocErrorMsg({required this.errorType, required this.errorCode});

  StocErrorType get errorTypeValue => StocErrorType.fromValue(errorType);

  /// 加入房间失败的具体错误；仅当 `errorType == 1` 时有值。
  StocJoinError? get joinError => errorTypeValue == StocErrorType.join
      ? StocJoinError.fromCode(errorCode)
      : null;

  /// 卡组错误的具体类型；仅当 `errorType == 2` 时有值。
  StocDeckError? get deckError => errorTypeValue == StocErrorType.deck
      ? StocDeckError.fromFlag(deckErrorFlag)
      : null;

  /// 卡组错误码高 4 位的错误类别（1..9）。
  int get deckErrorFlag => ((errorCode & 0xffffffff) >> 28) & 0x0f;

  /// 卡组错误码低 28 位的附加信息：卡号或数量。
  int get deckErrorPayload => errorCode & 0x0fffffff;

  /// 面向 UI 的错误描述。
  ///
  /// [cardName] 可选：按卡号解析卡名，未提供时使用卡号代替卡名。
  String describe({String? Function(int cardCode)? cardName}) {
    switch (errorTypeValue) {
      case StocErrorType.join:
        return joinError?.description ?? '加入房间失败（错误码: $errorCode）';
      case StocErrorType.deck:
        return _describeDeckError(cardName);
      case StocErrorType.side:
        return '更换副卡组失败';
      case StocErrorType.version:
        return '版本不匹配（服务端版本: ${_formatVersionCode(errorCode)}）';
      case StocErrorType.unknown:
        return '未知服务器错误（类型: $errorType，错误码: $errorCode）';
    }
  }

  /// 不带卡名解析的默认错误描述。
  String get description => describe();

  String _describeDeckError(String? Function(int cardCode)? cardName) {
    final error = deckError;
    final payload = deckErrorPayload;

    String cardLabel() {
      final name = cardName?.call(payload);
      if (name != null && name.isNotEmpty) return '「$name」';
      return '「$payload」';
    }

    switch (error) {
      case StocDeckError.lflist:
        return '${cardLabel()}的数量不符合当前禁限卡表设定';
      case StocDeckError.ocgOnly:
        return '${cardLabel()}为 OCG 独有卡，不允许在当前设定下使用';
      case StocDeckError.tcgOnly:
        return '${cardLabel()}为 TCG 独有卡，不允许在当前设定下使用';
      case StocDeckError.unknownCard:
        return '卡组中的${cardLabel()}无法被主机识别';
      case StocDeckError.cardCount:
        return '卡组中${cardLabel()}的总数量超过 3 张';
      case StocDeckError.mainCount:
        return '主卡组数量应为 40-60 张，当前为 $payload 张';
      case StocDeckError.extraCount:
        return payload == 0
            ? '有额外卡组卡片存在于主卡组，可能是额外卡组数量超过 15 张'
            : '额外卡组数量应不超过 15 张，当前为 $payload 张';
      case StocDeckError.sideCount:
        return '副卡组数量应不超过 15 张，当前为 $payload 张';
      case StocDeckError.notAvailable:
        return '${cardLabel()}不允许在当前设定下使用';
      case null:
        return errorCode == 0 ? '卡组无效' : '卡组无效（错误码: $errorCode）';
    }
  }

  static String _formatVersionCode(int code) {
    final major = (code >> 12).toRadixString(16).toUpperCase();
    final minor = ((code >> 4) & 0xff).toRadixString(16).toUpperCase();
    final patch = (code & 0xf).toRadixString(16).toUpperCase();
    return '$major.0$minor.$patch';
  }

  int get protoId => STOC_ERROR_MSG;

  Uint8List encode() {
    final w = BufferWriter();
    w.writeUint8(errorType);
    w.writeUint8(0); // padding byte 1
    w.writeUint8(0); // padding byte 2
    w.writeUint8(0); // padding byte 3
    w.writeUint32(errorCode);
    return w.toBytes();
  }

  static StocErrorMsg decode(Uint8List data) {
    final r = BufferReader(data);
    final errorType = r.readUint8();
    r.skip(3); // padding
    final errorCode = r.readUint32();
    return StocErrorMsg(errorType: errorType, errorCode: errorCode);
  }

  @override
  String toString() => 'StocErrorMsg(type:$errorType code:$errorCode)';
}

/// `STOC_ERROR_MSG.errorType` 错误大类。
enum StocErrorType {
  unknown(0, '未知错误'),
  join(1, '加入房间失败'),
  deck(2, '卡组错误'),
  side(3, '副卡组错误'),
  version(4, '版本不匹配');

  const StocErrorType(this.value, this.description);

  /// 线协议中的原始 `errorType` 值。
  final int value;

  /// 错误大类的描述。
  final String description;

  static StocErrorType fromValue(int value) => switch (value) {
    1 => join,
    2 => deck,
    3 => side,
    4 => version,
    _ => unknown,
  };
}

/// `ERRMSG_JOINERROR` 的 `errorCode` 取值。
enum StocJoinError {
  cannotJoin(0, '无法加入主机'),
  wrongPassword(1, '密码错误'),
  hostRejected(2, '主机拒绝了连接'),
  serverTerminated(9, '服务器已终止连接');

  const StocJoinError(this.code, this.description);

  /// 线协议中的原始 `errorCode` 值。
  final int code;

  /// 错误描述。
  final String description;

  static StocJoinError? fromCode(int code) => switch (code) {
    0 => cannotJoin,
    1 => wrongPassword,
    2 => hostRejected,
    9 => serverTerminated,
    _ => null,
  };
}

/// `ERRMSG_DECKERROR` 中 `errorCode` 高 4 位的错误类别。
enum StocDeckError {
  lflist(1, '卡片数量不符合当前禁限卡表设定'),
  ocgOnly(2, 'OCG 独有卡，不允许在当前设定下使用'),
  tcgOnly(3, 'TCG 独有卡，不允许在当前设定下使用'),
  unknownCard(4, '卡组中存在主机无法识别的卡'),
  cardCount(5, '同名卡总数量超过 3 张'),
  mainCount(6, '主卡组数量应为 40-60 张'),
  extraCount(7, '额外卡组数量应不超过 15 张'),
  sideCount(8, '副卡组数量应不超过 15 张'),
  notAvailable(9, '该卡不允许在当前设定下使用');

  const StocDeckError(this.flag, this.description);

  /// 线协议中 `errorCode >>> 28` 的原始值。
  final int flag;

  /// 错误描述。
  final String description;

  static StocDeckError? fromFlag(int flag) => switch (flag) {
    1 => lflist,
    2 => ocgOnly,
    3 => tcgOnly,
    4 => unknownCard,
    5 => cardCount,
    6 => mainCount,
    7 => extraCount,
    8 => sideCount,
    9 => notAvailable,
    _ => null,
  };
}
