import 'package:biz/duel/duel_end_reason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('超时和断线有独立原因', () {
    expect(duelEndReason(3), '操作超时');
    expect(duelEndReason(4), '连接中断');
  });

  test('按协议区分相邻卡片效果，未知原因保留编号', () {
    expect(duelEndReason(0x20), contains('真艾克佐迪亚'));
    expect(duelEndReason(0x21), contains('原数天灵'));
    expect(duelEndReason(0x22), contains('六双丸'));
    expect(duelEndReason(0x23), contains('火器的祝台'));
    expect(duelEndReason(255), '未识别的原因（代码 255）');
    expect(duelEndReason(null), '未提供结束原因');
  });
}
