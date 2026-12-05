#ifndef RUNNER_SMTC_BRIDGE_H_
#define RUNNER_SMTC_BRIDGE_H_

#include <windows.h>

#include <memory>

namespace flutter {
class FlutterEngine;
}

// Bridges the Dart deck to the Windows System Media Transport Controls so the
// media flyout, hardware media keys and the lock-screen style overlay can see
// and control playback.
//
// The window owns this object for its whole lifetime. The implementation is
// hidden so the WinRT headers stay out of the rest of the runner.
class SmtcBridge {
 public:
  SmtcBridge(HWND window, flutter::FlutterEngine* engine);
  ~SmtcBridge();

  SmtcBridge(const SmtcBridge&) = delete;
  SmtcBridge& operator=(const SmtcBridge&) = delete;

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_SMTC_BRIDGE_H_
