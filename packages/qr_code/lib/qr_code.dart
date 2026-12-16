/// 二维码与扫码基础能力包。
///
/// 只提供编码矩阵、扫描会话与平台默认实现（接口化），不包含弹窗、页面、
/// 样式等业务 UI；具体展示与交互由调用模块自行实现。
library;

export 'src/mobile_qr_scanner.dart';
export 'src/qr_code_encoder.dart';
export 'src/qr_code_matrix.dart';
export 'src/qr_scanner.dart';
