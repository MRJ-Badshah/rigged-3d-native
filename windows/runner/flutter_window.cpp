#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {
  SetCursorLock(false);
}

void FlutterWindow::CenterAndClipCursor() {
  HWND hwnd = GetHandle();
  if (!hwnd || !IsWindow(hwnd)) {
    return;
  }
  RECT rc{};
  if (!GetClientRect(hwnd, &rc)) {
    return;
  }
  POINT tl{rc.left, rc.top};
  POINT br{rc.right, rc.bottom};
  ClientToScreen(hwnd, &tl);
  ClientToScreen(hwnd, &br);
  RECT clip_rc{tl.x, tl.y, br.x, br.y};
  ClipCursor(&clip_rc);
  const int cx = (tl.x + br.x) / 2;
  const int cy = (tl.y + br.y) / 2;
  SetCursorPos(cx, cy);
}

void FlutterWindow::SetCursorLock(bool locked) {
  if (locked == cursor_locked_) {
    return;
  }
  if (locked) {
    HWND hwnd = GetHandle();
    if (!hwnd || GetForegroundWindow() != hwnd) {
      return;
    }
    if (!raw_input_registered_) {
      RAWINPUTDEVICE rid{};
      rid.usUsagePage = 0x01;  // HID_USAGE_PAGE_GENERIC
      rid.usUsage = 0x02;      // HID_USAGE_GENERIC_MOUSE
      rid.dwFlags = 0;
      rid.hwndTarget = hwnd;
      if (RegisterRawInputDevices(&rid, 1, sizeof(rid))) {
        raw_input_registered_ = true;
      }
    }
    cursor_locked_ = true;
    CenterAndClipCursor();
    while (ShowCursor(FALSE) >= 0) {
    }
  } else {
    cursor_locked_ = false;
    ClipCursor(nullptr);
    while (ShowCursor(TRUE) < 0) {
    }
  }
}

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

  cursor_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rigged3d/cursor_lock",
          &flutter::StandardMethodCodec::GetInstance());
  cursor_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setLock") {
          bool want_lock = false;
          if (const auto* val = std::get_if<bool>(call.arguments())) {
            want_lock = *val;
          }
          SetCursorLock(want_lock);
          result->Success(flutter::EncodableValue(cursor_locked_));
          return;
        }
        if (call.method_name() == "isLocked") {
          result->Success(flutter::EncodableValue(cursor_locked_));
          return;
        }
        result->NotImplemented();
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

void FlutterWindow::OnDestroy() {
  SetCursorLock(false);
  if (cursor_channel_) {
    cursor_channel_->SetMethodCallHandler(nullptr);
    cursor_channel_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_INPUT && cursor_locked_ && cursor_channel_) {
    UINT size = 0;
    GetRawInputData(reinterpret_cast<HRAWINPUT>(lparam), RID_INPUT, nullptr,
                    &size, sizeof(RAWINPUTHEADER));
    if (size > 0 && size <= 1024) {
      std::vector<BYTE> buffer(size);
      if (GetRawInputData(reinterpret_cast<HRAWINPUT>(lparam), RID_INPUT,
                          buffer.data(), &size,
                          sizeof(RAWINPUTHEADER)) == size) {
        const auto* raw = reinterpret_cast<const RAWINPUT*>(buffer.data());
        if (raw->header.dwType == RIM_TYPEMOUSE &&
            (raw->data.mouse.usFlags & MOUSE_MOVE_ABSOLUTE) == 0) {
          const double dx =
              std::clamp(static_cast<double>(raw->data.mouse.lLastX), -180.0,
                         180.0);
          const double dy =
              std::clamp(static_cast<double>(raw->data.mouse.lLastY), -180.0,
                         180.0);
          if (dx != 0.0 || dy != 0.0) {
            CenterAndClipCursor();
            flutter::EncodableMap payload;
            payload[flutter::EncodableValue("dx")] =
                flutter::EncodableValue(dx);
            payload[flutter::EncodableValue("dy")] =
                flutter::EncodableValue(dy);
            cursor_channel_->InvokeMethod(
                "onMouseDelta",
                std::make_unique<flutter::EncodableValue>(payload));
          }
        }
      }
    }
  } else if (message == WM_KILLFOCUS ||
             (message == WM_ACTIVATE && LOWORD(wparam) == WA_INACTIVE)) {
    if (cursor_locked_) {
      SetCursorLock(false);
      if (cursor_channel_) {
        cursor_channel_->InvokeMethod(
            "onLockChanged",
            std::make_unique<flutter::EncodableValue>(false));
      }
    }
  }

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
