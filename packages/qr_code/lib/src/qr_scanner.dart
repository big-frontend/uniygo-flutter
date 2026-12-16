import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 扫描失败描述（只包含基础错误码/消息，不绑定具体 UI）。
@immutable
class QrScanFailure {
  const QrScanFailure({required this.code, this.message});

  final String code;
  final String? message;
}

/// 扫描会话状态。
@immutable
class QrScanState {
  const QrScanState({this.isRunning = false, this.failure});

  final bool isRunning;
  final QrScanFailure? failure;
}

/// 二维码扫描能力接口。
abstract interface class QrCodeScanner {
  /// 当前平台是否支持实时相机取景扫码。
  bool get isCameraSupported;

  /// 创建一次扫描会话（由调用方负责 dispose）。
  QrScanSession createSession();
}

/// 一次扫描会话：提供原始扫码结果流、状态与原始取景视图。
///
/// 只提供相机取景能力，不包含对话框/按钮/样式等业务 UI。
abstract interface class QrScanSession {
  /// 扫到的二维码原始文本流。
  Stream<String> get payloads;

  /// 相机运行状态与失败信息。
  ValueListenable<QrScanState> get state;

  /// 构建原始相机取景视图；业务 UI 负责外层布局与交互。
  Widget buildPreview({
    BoxFit fit = BoxFit.cover,
    WidgetBuilder? placeholderBuilder,
    Widget Function(BuildContext context, QrScanFailure failure)? errorBuilder,
  });

  /// 释放相机与会话资源。
  Future<void> dispose();
}
