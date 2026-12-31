#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <optional>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter::MethodChannel<flutter::EncodableValue> riding(
      flutter_controller_->engine()->messenger(), "uniygo/riding-window",
      &flutter::StandardMethodCodec::GetInstance());
  riding.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "setActive") {
      const auto* active = std::get_if<bool>(call.arguments());
      if (active) SetRidingActive(*active);
      result->Success();
    } else if (call.method_name() == "isFullScreen") {
      HWND window = GetHandle();
      RECT bounds{};
      MONITORINFO monitor{};
      monitor.cbSize = sizeof(monitor);
      const bool full =
          !(GetWindowLongPtr(window, GWL_STYLE) & WS_OVERLAPPEDWINDOW) &&
          GetWindowRect(window, &bounds) &&
          GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                         &monitor) &&
          EqualRect(&bounds, &monitor.rcMonitor);
      result->Success(flutter::EncodableValue(full));
    } else {
      result->NotImplemented();
    }
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetRidingActive(bool active) {
  if (active == riding_active_) return;
  HWND window = GetHandle();
  constexpr UINT flags = SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED;
  if (active) {
    MONITORINFO monitor{};
    monitor.cbSize = sizeof(monitor);
    riding_placement_.length = sizeof(riding_placement_);
    if (!GetWindowPlacement(window, &riding_placement_) ||
        !GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                        &monitor)) {
      return;
    }
    riding_style_ = GetWindowLongPtr(window, GWL_STYLE);
    const RECT& rect = monitor.rcMonitor;
    const LONG_PTR decorations = WS_OVERLAPPEDWINDOW;
    SetWindowLongPtr(window, GWL_STYLE, riding_style_ & ~decorations);
    if (!SetWindowPos(window, nullptr, rect.left, rect.top,
                      rect.right - rect.left, rect.bottom - rect.top, flags)) {
      SetWindowLongPtr(window, GWL_STYLE, riding_style_);
      return;
    }
  } else {
    SetWindowLongPtr(window, GWL_STYLE, riding_style_);
    SetWindowPlacement(window, &riding_placement_);
    SetWindowPos(window, nullptr, 0, 0, 0, 0, flags | SWP_NOMOVE | SWP_NOSIZE);
  }
  riding_active_ = active;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
