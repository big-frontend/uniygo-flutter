/// QR 编码纠错等级。
enum QrErrorCorrection { low, medium, quartile, high }

/// 二维码模块矩阵（纯数据，不包含绘制逻辑）。
class QrCodeMatrix {
  QrCodeMatrix({required this.moduleCount, required this.modules})
    : assert(modules.length == moduleCount),
      assert(modules.every((row) => row.length == moduleCount));

  /// 行/列模块数（不含静区）。
  final int moduleCount;

  /// [modules[row][col] ] true 表示深色模块。
  final List<List<bool>> modules;

  bool isDark(int row, int col) => modules[row][col];
}
