import 'package:duelink/src/model/room_koishi.dart';
import 'package:test/test.dart';

void main() {
  test('Koishi 正确编码秒数，60 秒使用 TM1', () {
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', timeLimit: 60),
      'MR5,TM1#abc',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', timeLimit: 120),
      'MR5,TM2#abc',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', timeLimit: 0),
      'MR5,TM0#abc',
    );
    expect(
      () => KoishiRoomPassword.encodeRoomPassword(timeLimit: 30),
      throwsArgumentError,
    );
  });
  test('Koishi 不接受 233 卡表序号，支持默认与无禁限', () {
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc'),
      'MR5,TM3#abc',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', noBanlist: true),
      'MR5,TM3,NF#abc',
    );
  });
  test('双打显式发送初始 LP，保留自动超时与 DIY 参数', () {
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', mode: 2),
      'T,MR5,TM3,LP8000#abc',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', autoDeath: true),
      'MR5,TM3,DH40#abc',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(roomName: 'abc', rule: 3),
      'MR5,TM3,DIY#abc',
    );
  });
  test('完整规则与 AI 串不丢规则，超过协议长度返回空串', () {
    final value = KoishiRoomPassword.encodeRoomPassword(
      roomName: 'test1234',
      noCheckDeck: true,
      noShuffleDeck: true,
    );
    expect(value, startsWith('MR5,TM3,NC,NS#'));
    expect(value.length, lessThanOrEqualTo(20));
    expect(
      KoishiRoomPassword.encodeAiHostPassword(mode: 1, timeLimit: 60),
      'AI,M,MR5,TM1',
    );
    expect(
      KoishiRoomPassword.encodeRoomPassword(
        roomName: 'abc',
        mode: 2,
        timeLimit: 120,
        startLp: 4000,
        startHand: 6,
        drawCount: 2,
        noCheckDeck: true,
        noShuffleDeck: true,
      ),
      isEmpty,
    );
  });
}
