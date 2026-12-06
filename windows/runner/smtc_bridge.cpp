#include "smtc_bridge.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <memory>
#include <string>
#include <utility>

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

// The interop header is plain COM and emits warnings under /W4; keep them out
// of the build while still using its declaration.
#pragma warning(push, 0)
#include <systemmediatransportcontrolsinterop.h>
#pragma warning(pop)

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using flutter::MethodCall;
using flutter::MethodResult;

using winrt::Windows::Foundation::TimeSpan;
using winrt::Windows::Foundation::Uri;
using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::MediaPlaybackType;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties;
using winrt::Windows::Storage::Streams::RandomAccessStreamReference;

constexpr char kChannelName[] = "mediabrah/smtc";

std::string StringValue(const EncodableMap& args, const char* key) {
  const auto found = args.find(EncodableValue(key));
  if (found == args.end()) return std::string();
  if (const auto* value = std::get_if<std::string>(&found->second)) {
    return *value;
  }
  return std::string();
}

int64_t IntValue(const EncodableMap& args, const char* key) {
  const auto found = args.find(EncodableValue(key));
  if (found == args.end()) return 0;
  if (const auto* value = std::get_if<int32_t>(&found->second)) return *value;
  if (const auto* value = std::get_if<int64_t>(&found->second)) return *value;
  if (const auto* value = std::get_if<double>(&found->second)) {
    return static_cast<int64_t>(*value);
  }
  return 0;
}

bool BoolValue(const EncodableMap& args, const char* key) {
  const auto found = args.find(EncodableValue(key));
  if (found == args.end()) return false;
  if (const auto* value = std::get_if<bool>(&found->second)) return *value;
  return false;
}

const char* ButtonName(
    winrt::Windows::Media::SystemMediaTransportControlsButton button) {
  using Button = winrt::Windows::Media::SystemMediaTransportControlsButton;
  switch (button) {
    case Button::Play:
      return "play";
    case Button::Pause:
      return "pause";
    case Button::Stop:
      return "stop";
    case Button::Next:
      return "next";
    case Button::Previous:
      return "previous";
    case Button::FastForward:
      return "fastForward";
    case Button::Rewind:
      return "rewind";
    default:
      return nullptr;
  }
}

// Media timestamps are expressed in 100-nanosecond ticks.
TimeSpan Ticks(int64_t milliseconds) {
  return TimeSpan{milliseconds * 10000};
}

}  // namespace

struct SmtcBridge::Impl {
  Impl(HWND window, flutter::FlutterEngine* engine)
      : window_(window),
        engine_(engine),
        channel_(std::make_shared<flutter::MethodChannel<EncodableValue>>(
            engine->messenger(),
            kChannelName,
            &flutter::StandardMethodCodec::GetInstance())) {
    channel_->SetMethodCallHandler(
        [this](const MethodCall<EncodableValue>& call,
               std::unique_ptr<MethodResult<EncodableValue>> result) {
          HandleMethodCall(call, std::move(result));
        });
  }

  ~Impl() {
    channel_->SetMethodCallHandler(nullptr);
    if (!controls_) return;
    try {
      if (button_token_) {
        controls_.ButtonPressed(button_token_);
      }
      if (position_token_) {
        controls_.PlaybackPositionChangeRequested(position_token_);
      }
      controls_.IsEnabled(false);
      controls_.PlaybackStatus(MediaPlaybackStatus::Closed);
      controls_.DisplayUpdater().ClearAll();
    } catch (...) {
      // The controls may already have gone away during shutdown.
    }
    controls_ = nullptr;
  }

  void HandleMethodCall(const MethodCall<EncodableValue>& call,
                        std::unique_ptr<MethodResult<EncodableValue>> result) {
    if (call.method_name() == "update") {
      const auto* args = std::get_if<EncodableMap>(call.arguments());
      if (args == nullptr) {
        result->Error("bad_args", "Expected a map of media properties.");
        return;
      }
      Update(*args);
      result->Success();
      return;
    }
    if (call.method_name() == "clear") {
      Clear();
      result->Success();
      return;
    }
    result->NotImplemented();
  }

  void EnsureControls() {
    if (controls_) return;
    try {
      const auto interop = winrt::get_activation_factory<
          SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
      SystemMediaTransportControls controls{nullptr};
      winrt::check_hresult(interop->GetForWindow(
          window_, winrt::guid_of<SystemMediaTransportControls>(),
          winrt::put_abi(controls)));
      controls_ = controls;
      button_token_ = controls_.ButtonPressed(
          [this](auto const&, auto const& args) {
            const char* name = ButtonName(args.Button());
            if (name == nullptr) return;
            const std::string button(name);
            auto channel = channel_;
            engine_->PostPlatformThreadTask([channel, button]() {
              channel->InvokeMethod(
                  "button", std::make_unique<EncodableValue>(button));
            });
          });
      position_token_ = controls_.PlaybackPositionChangeRequested(
          [this](auto const&, auto const& args) {
            const auto milliseconds =
                std::chrono::duration_cast<std::chrono::milliseconds>(
                    args.RequestedPlaybackPosition())
                    .count();
            auto channel = channel_;
            engine_->PostPlatformThreadTask([channel, milliseconds]() {
              channel->InvokeMethod(
                  "seek",
                  std::make_unique<EncodableValue>(
                      static_cast<int64_t>(milliseconds)));
            });
          });
    } catch (...) {
      // Keep controls_ when GetForWindow succeeded; only a missing event
      // subscription is skipped.
    }
  }

  void Update(const EncodableMap& args) {
    EnsureControls();
    if (!controls_) return;

    const std::string title = StringValue(args, "title");
    const std::string artist = StringValue(args, "artist");
    const std::string album = StringValue(args, "album");
    const std::string thumbnail = StringValue(args, "thumbnail");
    const int64_t duration_ms =
        std::max<int64_t>(0, IntValue(args, "durationMs"));
    const int64_t position_ms = std::clamp<int64_t>(
        IntValue(args, "positionMs"), 0, duration_ms);
    const bool playing = BoolValue(args, "playing");
    const bool can_next = BoolValue(args, "canNext");
    const bool can_previous = BoolValue(args, "canPrevious");

    try {
      controls_.IsEnabled(true);
      controls_.IsPlayEnabled(true);
      controls_.IsPauseEnabled(true);
      controls_.IsStopEnabled(true);
      controls_.IsNextEnabled(can_next);
      controls_.IsPreviousEnabled(can_previous);
      controls_.IsFastForwardEnabled(true);
      controls_.IsRewindEnabled(true);
      controls_.PlaybackStatus(playing ? MediaPlaybackStatus::Playing
                                       : MediaPlaybackStatus::Paused);

      auto updater = controls_.DisplayUpdater();
      const bool metadata_changed =
          !display_initialized_ || title != last_title_ ||
          artist != last_artist_ || album != last_album_ ||
          thumbnail != last_thumbnail_;
      if (metadata_changed) {
        updater.Type(MediaPlaybackType::Music);
        auto music = updater.MusicProperties();
        music.Title(winrt::to_hstring(title));
        music.Artist(winrt::to_hstring(artist));
        music.AlbumTitle(winrt::to_hstring(album));
        if (!thumbnail.empty()) {
          try {
            updater.Thumbnail(RandomAccessStreamReference::CreateFromUri(
                Uri(winrt::to_hstring(thumbnail))));
          } catch (...) {
            updater.Thumbnail(nullptr);
          }
        } else {
          updater.Thumbnail(nullptr);
        }
        updater.Update();
        last_title_ = title;
        last_artist_ = artist;
        last_album_ = album;
        last_thumbnail_ = thumbnail;
        display_initialized_ = true;
      }

      SystemMediaTransportControlsTimelineProperties timeline;
      timeline.StartTime(Ticks(0));
      timeline.MinSeekTime(Ticks(0));
      timeline.MaxSeekTime(Ticks(duration_ms));
      timeline.EndTime(Ticks(duration_ms));
      timeline.Position(Ticks(position_ms));
      try {
        auto controls2 = controls_.try_as<
            winrt::Windows::Media::ISystemMediaTransportControls2>();
        if (!controls2) {
#ifndef NDEBUG
          fprintf(stderr, "SMTC: timeline interface unavailable\n");
#endif
        } else {
          controls2.UpdateTimelineProperties(timeline);
        }
      } catch (const winrt::hresult_error& error) {
        (void)error;
#ifndef NDEBUG
        fprintf(stderr, "SMTC: timeline update failed 0x%08X\n",
                static_cast<unsigned int>(error.code().value));
#endif
      }
    } catch (...) {
      // A failed update must never interrupt playback.
    }
  }

  void Clear() {
    if (!controls_) return;
    try {
      controls_.IsEnabled(false);
      controls_.PlaybackStatus(MediaPlaybackStatus::Closed);
      controls_.DisplayUpdater().ClearAll();
      display_initialized_ = false;
      last_title_.clear();
      last_artist_.clear();
      last_album_.clear();
      last_thumbnail_.clear();
    } catch (...) {
      // Ignore teardown races.
    }
  }

  HWND window_;
  flutter::FlutterEngine* engine_;
  std::shared_ptr<flutter::MethodChannel<EncodableValue>> channel_;
  SystemMediaTransportControls controls_{nullptr};
  winrt::event_token button_token_{};
  winrt::event_token position_token_{};
  bool display_initialized_ = false;
  std::string last_title_;
  std::string last_artist_;
  std::string last_album_;
  std::string last_thumbnail_;
};

SmtcBridge::SmtcBridge(HWND window, flutter::FlutterEngine* engine)
    : impl_(std::make_unique<Impl>(window, engine)) {}

SmtcBridge::~SmtcBridge() = default;
