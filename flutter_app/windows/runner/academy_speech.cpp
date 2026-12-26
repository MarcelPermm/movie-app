#include "academy_speech.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <sapi.h>
#include <wrl/client.h>

#include <memory>
#include <string>

namespace {
using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;

// Only local SAPI voices. A wrong-language voice would teach bad pronunciation.
class Narrator {
 public:
  void Stop() {
    if (voice_) {
      voice_->Speak(nullptr, SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
    }
  }

  bool Speak(const std::string& code, const std::string& text) {
    if (text.empty() || text.size() > 2048 || (code != "en" && code != "es")) {
      return false;
    }
    Stop();
    const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
        text.c_str(), -1, nullptr, 0);
    if (length <= 1) return false;
    std::wstring phrase(length, 0);
    MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, phrase.data(), length);
    if (language_ != code && !Select(code)) return false;
    return SUCCEEDED(voice_->Speak(phrase.c_str(),
        SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML, nullptr));
  }

 private:
  bool Select(const std::string& code) {
    if (!voice_ && FAILED(CoCreateInstance(CLSID_SpVoice, nullptr,
        CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&voice_)))) return false;
    ComPtr<ISpObjectTokenCategory> voices;
    if (FAILED(CoCreateInstance(CLSID_SpObjectTokenCategory, nullptr,
        CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&voices))) ||
        FAILED(voices->SetId(SPCAT_VOICES, FALSE))) return false;
    ComPtr<IEnumSpObjectTokens> list;
    if (FAILED(voices->EnumTokens(nullptr, nullptr, &list))) return false;
    const int wanted = code == "es" ? LANG_SPANISH : LANG_ENGLISH;
    ComPtr<ISpObjectToken> token;
    while (list->Next(1, token.ReleaseAndGetAddressOf(), nullptr) == S_OK) {
      ComPtr<ISpDataKey> attributes;
      if (FAILED(token->OpenKey(L"Attributes", &attributes))) continue;
      WCHAR* id = nullptr;
      if (FAILED(attributes->GetStringValue(L"Language", &id))) continue;
      const int language = PRIMARYLANGID(wcstoul(id, nullptr, 16));
      CoTaskMemFree(id);
      if (language == wanted && SUCCEEDED(voice_->SetVoice(token.Get()))) {
        language_ = code;
        return true;
      }
    }
    return false;
  }
  ComPtr<ISpVoice> voice_;
  std::string language_;
};
}  // namespace

void RegisterAcademySpeech(flutter::BinaryMessenger* messenger) {
  flutter::MethodChannel<Value> channel(messenger, "monkey/academy/speech",
      &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler(
      [narrator = std::make_shared<Narrator>()](const auto& call, auto result) {
        if (call.method_name() == "stop") {
          narrator->Stop();
          result->Success();
        } else if (call.method_name() == "speak") {
          const auto* args = std::get_if<flutter::EncodableList>(call.arguments());
          const auto* language = args && args->size() == 2
              ? std::get_if<std::string>(&args->at(0)) : nullptr;
          const auto* text = language ? std::get_if<std::string>(&args->at(1)) : nullptr;
          result->Success(Value(text && narrator->Speak(*language, *text)));
        } else {
          result->NotImplemented();
        }
      });
}
