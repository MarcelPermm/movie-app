#pragma once

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

namespace flutter_inappwebview_plugin {
namespace monkey {
using Value = flutter::EncodableValue;
using Channel = flutter::MethodChannel<Value>;

// One channel per player, reachable only through the Flutter engine. Keep the
// original WebView2 operation (a provider may issue a single-use download).
// No URL, cookies, suggested path or request headers go to the page or Dart.
struct Transfer {
  Channel channel;
  wil::com_ptr<ICoreWebView2DownloadOperation> operation;
  INT64 last = 0;
  Transfer(flutter::BinaryMessenger* messenger, const std::string& id)
      : channel(messenger, "monkey/movie-download/" + id,
                &flutter::StandardMethodCodec::GetInstance()) {}
  ~Transfer() {
    channel.SetMethodCallHandler(nullptr);
    if (operation) operation->Cancel();
  }
  void finish(bool ok) {
    operation.reset();
    channel.InvokeMethod("done", std::make_unique<Value>(ok));
  }
};

inline void install(ICoreWebView2* view, flutter::BinaryMessenger* messenger, const std::string& id) {
  wil::com_ptr<ICoreWebView2_4> downloads;
  if (FAILED(view->QueryInterface(IID_PPV_ARGS(downloads.put())))) return;
  auto state = std::make_shared<Transfer>(messenger, id);
  std::weak_ptr<Transfer> weak = state;
  state->channel.SetMethodCallHandler([weak](const auto& call, auto result) {
    if (call.method_name() == "cancel") {
      if (auto current = weak.lock()) {
        if (auto op = current->operation) op->Cancel();
      }
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  downloads->add_DownloadStarting(Microsoft::WRL::Callback<ICoreWebView2DownloadStartingEventHandler>(
      [state, weak](ICoreWebView2*, ICoreWebView2DownloadStartingEventArgs* args) -> HRESULT {
        args->put_Handled(TRUE);
        wil::com_ptr<ICoreWebView2DownloadOperation> op;
        wil::com_ptr<ICoreWebView2Deferral> hold;
        wil::unique_cotaskmem_string mime, uri, name;
        if (state->operation || FAILED(args->get_DownloadOperation(op.put())) ||
            FAILED(op->get_Uri(uri.put())) || !uri ||
            (wcsncmp(uri.get(), L"https://", 8) && wcsncmp(uri.get(), L"blob:https://", 13)) ||
            FAILED(args->GetDeferral(hold.put()))) {
          args->put_Cancel(TRUE);
          return S_OK;
        }
        state->operation = op;
        state->last = 0;
        op->get_MimeType(mime.put());
        args->get_ResultFilePath(name.put());
        INT64 size = -1;
        op->get_TotalBytesToReceive(&size);
        const auto extension = name ? PathFindExtensionW(name.get()) : L"";
        const bool video = !_wcsicmp(extension, L".mp4") || !_wcsicmp(extension, L".m4v") ||
                           !_wcsicmp(extension, L".webm");
        const auto accept = [weak, hold, event = wil::com_ptr<ICoreWebView2DownloadStartingEventArgs>(args)]
            (const Value* result) {
          auto current = weak.lock();
          const auto path = result ? std::get_if<std::string>(result) : nullptr;
          bool ready = false;
          if (current && current->operation && path && !path->empty()) {
            auto active = current->operation;
            ready = SUCCEEDED(event->put_ResultFilePath(utf8_to_wide(*path).c_str())) &&
              SUCCEEDED(active->add_StateChanged(
                Microsoft::WRL::Callback<ICoreWebView2StateChangedEventHandler>(
                  [weak](ICoreWebView2DownloadOperation* sender, IUnknown*) -> HRESULT {
                    COREWEBVIEW2_DOWNLOAD_STATE value;
                    auto owner = weak.lock();
                    if (owner && owner->operation.get() == sender && SUCCEEDED(sender->get_State(&value)) &&
                        value != COREWEBVIEW2_DOWNLOAD_STATE_IN_PROGRESS) {
                      owner->finish(value == COREWEBVIEW2_DOWNLOAD_STATE_COMPLETED);
                    }
                    return S_OK;
                  }).Get(), nullptr));
            if (ready) {
              active->add_BytesReceivedChanged(Microsoft::WRL::Callback<ICoreWebView2BytesReceivedChangedEventHandler>(
                [weak](ICoreWebView2DownloadOperation* sender, IUnknown*) -> HRESULT {
                  auto owner = weak.lock();
                  INT64 n = 0;
                  if (owner && owner->operation.get() == sender && SUCCEEDED(sender->get_BytesReceived(&n)) &&
                      n - owner->last >= 512 * 1024) {
                    owner->last = n;
                    owner->channel.InvokeMethod("bytes", std::make_unique<Value>(n));
                  }
                  return S_OK;
                }).Get(), nullptr);
            }
          }
          if (!ready) {
            event->put_Cancel(TRUE);
            if (current) {
              if (path) current->finish(false);
              else current->operation.reset();
            }
          }
          hold->Complete();
        };
        state->channel.InvokeMethod("offer", std::make_unique<Value>(flutter::EncodableList{
            Value(mime ? wide_to_utf8(mime.get()) : std::string{}), Value(video), Value(size)}),
            std::make_unique<flutter::MethodResultFunctions<Value>>(accept,
                [accept](const auto&, const auto&, const auto*) { accept(nullptr); },
                [accept]() { accept(nullptr); }));
        return S_OK;
      }).Get(), nullptr);
}
}  // namespace monkey
}  // namespace flutter_inappwebview_plugin
