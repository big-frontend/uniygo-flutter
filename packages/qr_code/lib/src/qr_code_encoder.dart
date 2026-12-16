import 'package:qr/qr.dart';

import 'qr_code_matrix.dart';

/// 二维码编码能力接口。
abstract interface class QrCodeEncoder {
  /// 把文本编码为二维码模块矩阵。
  QrCodeMatrix encode(
    String data, {
    QrErrorCorrection errorCorrection = QrErrorCorrection.low,
  });
}

/// 基于纯 Dart `qr` 包的默认编码实现。
class DefaultQrCodeEncoder implements QrCodeEncoder {
  const DefaultQrCodeEncoder();

  @override
  QrCodeMatrix encode(
    String data, {
    QrErrorCorrection errorCorrection = QrErrorCorrection.low,
  }) {
    if (data.isEmpty) {
      throw ArgumentError.value(data, 'data', 'QR 内容不能为空');
    }
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: switch (errorCorrection) {
        QrErrorCorrection.low => QrErrorCorrectLevel.L,
        QrErrorCorrection.medium => QrErrorCorrectLevel.M,
        QrErrorCorrection.quartile => QrErrorCorrectLevel.Q,
        QrErrorCorrection.high => QrErrorCorrectLevel.H,
      },
    );
    final image = QrImage(qrCode);
    final count = image.moduleCount;
    final modules = List<List<bool>>.generate(
      count,
      (row) => List<bool>.generate(
        count,
        (col) => image.isDark(row, col),
        growable: false,
      ),
      growable: false,
    );
    return QrCodeMatrix(moduleCount: count, modules: modules);
  }
}
