/// STOC_ERROR_MSG 枚举解析与错误描述测试。
library;

import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

void main() {
  group('errorType 枚举', () {
    test('按协议 1..4 映射到具体错误大类', () {
      expect(
        const StocErrorMsg(errorType: 1, errorCode: 0).errorTypeValue,
        StocErrorType.join,
      );
      expect(
        const StocErrorMsg(errorType: 2, errorCode: 0).errorTypeValue,
        StocErrorType.deck,
      );
      expect(
        const StocErrorMsg(errorType: 3, errorCode: 0).errorTypeValue,
        StocErrorType.side,
      );
      expect(
        const StocErrorMsg(errorType: 4, errorCode: 0).errorTypeValue,
        StocErrorType.version,
      );
      expect(
        const StocErrorMsg(errorType: 0, errorCode: 0).errorTypeValue,
        StocErrorType.unknown,
      );
      expect(
        const StocErrorMsg(errorType: 99, errorCode: 0).errorTypeValue,
        StocErrorType.unknown,
      );
      expect(StocErrorType.join.value, 1);
      expect(StocErrorType.deck.value, 2);
      expect(StocErrorType.side.value, 3);
      expect(StocErrorType.version.value, 4);
      expect(StocErrorType.join.description, '加入房间失败');
    });
  });

  group('JOINERROR', () {
    test('解析 0/1/2/9 并返回描述', () {
      const cannotJoin = StocErrorMsg(errorType: 1, errorCode: 0);
      expect(cannotJoin.joinError, StocJoinError.cannotJoin);
      expect(cannotJoin.description, '无法加入主机');

      const wrongPassword = StocErrorMsg(errorType: 1, errorCode: 1);
      expect(wrongPassword.joinError, StocJoinError.wrongPassword);
      expect(wrongPassword.description, '密码错误');

      const rejected = StocErrorMsg(errorType: 1, errorCode: 2);
      expect(rejected.joinError, StocJoinError.hostRejected);
      expect(rejected.describe(), '主机拒绝了连接');

      const terminated = StocErrorMsg(errorType: 1, errorCode: 9);
      expect(terminated.joinError, StocJoinError.serverTerminated);
      expect(terminated.description, '服务器已终止连接');
    });

    test('未知错误码返回 null 并使用兜底描述', () {
      const msg = StocErrorMsg(errorType: 1, errorCode: 7);
      expect(msg.joinError, isNull);
      expect(msg.description, contains('错误码: 7'));
    });
  });

  group('DECKERROR', () {
    test('解析高 4 位类别与低 28 位附加信息', () {
      const msg = StocErrorMsg(errorType: 2, errorCode: (5 << 28) | 12345);
      expect(msg.deckError, StocDeckError.cardCount);
      expect(msg.deckErrorFlag, 5);
      expect(msg.deckErrorPayload, 12345);
      expect(msg.description, contains('12345'));
    });

    test('卡号类错误支持按卡号解析卡名', () {
      const msg = StocErrorMsg(errorType: 2, errorCode: (1 << 28) | 14558127);
      expect(msg.deckError, StocDeckError.lflist);
      expect(
        msg.describe(cardName: (code) => code == 14558127 ? '灰流丽' : null),
        '「灰流丽」的数量不符合当前禁限卡表设定',
      );
    });

    test('数量类错误按 payload 输出数量', () {
      expect(
        const StocErrorMsg(errorType: 2, errorCode: (6 << 28) | 39).description,
        '主卡组数量应为 40-60 张，当前为 39 张',
      );
      expect(
        const StocErrorMsg(errorType: 2, errorCode: (7 << 28) | 16).description,
        '额外卡组数量应不超过 15 张，当前为 16 张',
      );
      expect(
        const StocErrorMsg(errorType: 2, errorCode: 7 << 28).description,
        '有额外卡组卡片存在于主卡组，可能是额外卡组数量超过 15 张',
      );
      expect(
        const StocErrorMsg(errorType: 2, errorCode: (8 << 28) | 16).description,
        '副卡组数量应不超过 15 张，当前为 16 张',
      );
    });

    test('9 号类别高位为 1 时解码仍为正数', () {
      final encoded = const StocErrorMsg(
        errorType: 2,
        errorCode: (9 << 28) | 100,
      ).encode();
      final decoded = StocErrorMsg.decode(encoded);
      expect(decoded.errorCode, greaterThan(0));
      expect(decoded.deckError, StocDeckError.notAvailable);
      expect(decoded.deckErrorPayload, 100);
      expect(decoded.description, '「100」不允许在当前设定下使用');
    });

    test('未知类别或 errorCode=0 返回卡组无效', () {
      expect(const StocErrorMsg(errorType: 2, errorCode: 0).deckError, isNull);
      expect(
        const StocErrorMsg(errorType: 2, errorCode: 0).description,
        '卡组无效',
      );
      expect(
        const StocErrorMsg(errorType: 2, errorCode: 3).description,
        '卡组无效（错误码: 3）',
      );
    });
  });

  group('SIDEERROR / VERERROR / 未知类型', () {
    test('SIDEERROR 固定为更换副卡组失败', () {
      const msg = StocErrorMsg(errorType: 3, errorCode: 0);
      expect(msg.description, '更换副卡组失败');
    });

    test('VERERROR 按协议版本格式展示', () {
      const msg = StocErrorMsg(errorType: 4, errorCode: 0x1362);
      expect(msg.description, '版本不匹配（服务端版本: 1.036.2）');
    });

    test('未知 errorType 输出兜底描述', () {
      const msg = StocErrorMsg(errorType: 99, errorCode: 42);
      expect(msg.description, contains('类型: 99'));
      expect(msg.description, contains('错误码: 42'));
    });
  });
}
