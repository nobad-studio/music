#include "flutter_window.h"

#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <wincrypt.h>
#include <shellapi.h>
#include <SystemMediaTransportControlsInterop.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.Control.h>
#include <atomic>
#include <mutex>
#include <thread>
#pragma comment(lib, "windowsapp.lib")
#include "resource.h"
#pragma comment(lib, "shell32.lib")
#include <sapi.h>
#include <wrl/client.h>
#pragma comment(lib, "sapi.lib")
#pragma comment(lib, "crypt32.lib")

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 41;
constexpr UINT kMediaButton = WM_APP + 42;
constexpr UINT kTrayId = 1;
constexpr int kPlayKey = 101;
constexpr int kPreviousKey = 102;
constexpr int kNextKey = 103;
}

struct FlutterWindow::MediaControls {
  winrt::Windows::Media::SystemMediaTransportControls controls{nullptr};
  winrt::event_token buttons{};
  bool registered = false;

  explicit MediaControls(HWND window) {
    using namespace winrt::Windows::Media;
    auto factory = winrt::get_activation_factory<
        SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(factory->GetForWindow(
        window, winrt::guid_of<SystemMediaTransportControls>(),
        winrt::put_abi(controls)));
    controls.IsPlayEnabled(true);
    controls.IsPauseEnabled(true);
    controls.IsNextEnabled(true);
    controls.IsPreviousEnabled(true);
    controls.IsStopEnabled(true);
    buttons = controls.ButtonPressed([window](auto const&, auto const& args) {
      PostMessage(window, kMediaButton, static_cast<WPARAM>(args.Button()), 0);
    });
    registered = true;
  }

  ~MediaControls() noexcept {
    if (!controls) return;
    try {
      controls.IsEnabled(false);
      if (registered) controls.ButtonPressed(buttons);
    } catch (...) {}
  }

  void Update(const std::string& title, const std::string& artist, bool playing) {
    using namespace winrt::Windows::Media;
    auto display = controls.DisplayUpdater();
    display.Type(MediaPlaybackType::Music);
    auto music = display.MusicProperties();
    music.Title(winrt::to_hstring(title));
    music.Artist(winrt::to_hstring(artist));
    display.Update();
    controls.IsEnabled(true);
    controls.PlaybackStatus(playing ? MediaPlaybackStatus::Playing
                                    : MediaPlaybackStatus::Paused);
  }
};

void FlutterWindow::SendMediaCommand(const char* action) {
  if (!flutter_controller_) return;
  flutter::MethodChannel<flutter::EncodableValue> transport(
      flutter_controller_->engine()->messenger(), "aura/media",
      &flutter::StandardMethodCodec::GetInstance());
  transport.InvokeMethod(action, nullptr);
}

bool FlutterWindow::SetTrayIcon(bool visible) {
  if (visible == tray_visible_) return true;
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = GetHandle();
  icon.uID = kTrayId;
  if (visible) {
    icon.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    icon.uCallbackMessage = kTrayMessage;
    icon.hIcon = LoadIconW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
    wcscpy_s(icon.szTip, L"NOBAD Music");
  }
  if (!Shell_NotifyIconW(visible ? NIM_ADD : NIM_DELETE, &icon)) return false;
  tray_visible_ = visible;
  return true;
}

bool FlutterWindow::SetGlobalShortcuts(bool enabled) {
  if (enabled == global_shortcuts_) return true;
  const HWND hwnd = GetHandle();
  if (enabled) {
    constexpr UINT mods = MOD_CONTROL | MOD_ALT | MOD_NOREPEAT;
    if (RegisterHotKey(hwnd, kPlayKey, mods, VK_SPACE) &&
        RegisterHotKey(hwnd, kPreviousKey, mods, VK_LEFT) &&
        RegisterHotKey(hwnd, kNextKey, mods, VK_RIGHT)) {
      global_shortcuts_ = true;
      return true;
    }
  }
  UnregisterHotKey(hwnd, kPlayKey);
  UnregisterHotKey(hwnd, kPreviousKey);
  UnregisterHotKey(hwnd, kNextKey);
  global_shortcuts_ = false;
  return !enabled;
}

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
  flutter::MethodChannel<flutter::EncodableValue> vault(
      flutter_controller_->engine()->messenger(), "aura/vault",
      &flutter::StandardMethodCodec::GetInstance());
  vault.SetMethodCallHandler([](const auto& call, auto result) {
    const auto* bytes=std::get_if<std::vector<uint8_t>>(call.arguments());
    if (!bytes || bytes->size()>65536) { result->Error("invalid"); return; }
    DATA_BLOB input{static_cast<DWORD>(bytes->size()), const_cast<BYTE*>(bytes->data())}, output{};
    BOOL ok=FALSE;
    if(call.method_name()=="seal") {
      ok=CryptProtectData(&input,L"AURA",nullptr,nullptr,nullptr,CRYPTPROTECT_UI_FORBIDDEN,&output);
    } else if(call.method_name()=="open") {
      ok=CryptUnprotectData(&input,nullptr,nullptr,nullptr,nullptr,CRYPTPROTECT_UI_FORBIDDEN,&output);
    }
    if(!ok){result->Error("vault");return;}
    result->Success(flutter::EncodableValue(std::vector<uint8_t>(output.pbData,output.pbData+output.cbData)));
    SecureZeroMemory(output.pbData,output.cbData);
    LocalFree(output.pbData);
  });
  flutter::MethodChannel<flutter::EncodableValue> host(
      flutter_controller_->engine()->messenger(), "aura/host",
      &flutter::StandardMethodCodec::GetInstance());
  host.SetMethodCallHandler([](const auto& call, auto result) {
    static Microsoft::WRL::ComPtr<ISpVoice> voice;
    if(call.method_name()!="announce"){result->NotImplemented();return;}
    const auto* text=std::get_if<std::string>(call.arguments());
    if(!text || text->size()>2048){result->Error("invalid");return;}
    if (!voice && FAILED(CoCreateInstance(CLSID_SpVoice,nullptr,CLSCTX_INPROC_SERVER,
            IID_ISpVoice,reinterpret_cast<void**>(voice.GetAddressOf())))){
      result->Error("voice");return;
    }
    wchar_t words[2049]={};
    if(!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text->c_str(),-1,words,2049)){
      result->Error("invalid");return;
    }
    if(FAILED(voice->Speak(words,SPF_ASYNC|SPF_PURGEBEFORESPEAK|SPF_IS_NOT_XML,nullptr))){
      result->Error("voice");return;
    }
    result->Success();
  });
  // What other apps (browsers, music apps) are playing, from Windows media
  // sessions. Each call returns the last reading at once and starts a fresh
  // one on a worker thread, so the UI thread never waits on WinRT.
  flutter::MethodChannel<flutter::EncodableValue> sessions(
      flutter_controller_->engine()->messenger(), "aura/sessions",
      &flutter::StandardMethodCodec::GetInstance());
  sessions.SetMethodCallHandler([](const auto& call, auto result) {
    static std::mutex lock;
    static flutter::EncodableList last;
    static std::atomic<bool> busy{false};
    if(call.method_name()!="playing"){result->NotImplemented();return;}
    {
      std::lock_guard<std::mutex> guard(lock);
      result->Success(flutter::EncodableValue(last));
    }
    bool idle=false;
    if(!busy.compare_exchange_strong(idle,true)) return;
    std::thread([]{
      flutter::EncodableList found;
      try{
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        using namespace winrt::Windows::Media::Control;
        auto manager=GlobalSystemMediaTransportControlsSessionManager::RequestAsync().get();
        for(auto const& session: manager.GetSessions()){
          if(session.GetPlaybackInfo().PlaybackStatus()!=
             GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing) continue;
          auto props=session.TryGetMediaPropertiesAsync().get();
          flutter::EncodableMap item;
          item[flutter::EncodableValue("app")]=flutter::EncodableValue(winrt::to_string(session.SourceAppUserModelId()));
          item[flutter::EncodableValue("title")]=flutter::EncodableValue(winrt::to_string(props.Title()));
          item[flutter::EncodableValue("artist")]=flutter::EncodableValue(winrt::to_string(props.Artist()));
          item[flutter::EncodableValue("album")]=flutter::EncodableValue(winrt::to_string(props.AlbumTitle()));
          found.push_back(flutter::EncodableValue(item));
        }
      }catch(...){}
      {
        std::lock_guard<std::mutex> guard(lock);
        last=found;
      }
      busy=false;
    }).detach();
  });
  flutter::MethodChannel<flutter::EncodableValue> desktop(
      flutter_controller_->engine()->messenger(), "aura/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  desktop.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "clearMedia") {
      media_controls_.reset();
      result->Success();
      return;
    }
    if (call.method_name() == "updateMedia") {
      const auto* payload = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!payload) { result->Error("media", "Missing metadata."); return; }
      try {
        const auto& title = std::get<std::string>(payload->at(flutter::EncodableValue("title")));
        const auto& artist = std::get<std::string>(payload->at(flutter::EncodableValue("artist")));
        const auto playing = std::get<bool>(payload->at(flutter::EncodableValue("playing")));
        if (!media_controls_) media_controls_ = std::make_unique<MediaControls>(GetHandle());
        media_controls_->Update(title, artist, playing);
        result->Success();
      } catch (...) { result->Error("media", "Windows media controls are unavailable."); }
      return;
    }
    if (call.method_name() == "hideToTray") {
      if (!SetTrayIcon(true)) {
        result->Error("tray", "Windows could not add the tray icon.");
        return;
      }
      ShowWindow(GetHandle(), SW_HIDE);
      result->Success();
      return;
    }
    if (call.method_name() == "globalShortcuts") {
      const auto* enabled = std::get_if<bool>(call.arguments());
      if (!enabled || !SetGlobalShortcuts(*enabled)) {
        result->Error("hotkey", "A requested shortcut is unavailable.");
        return;
      }
      result->Success();
      return;
    }
    result->NotImplemented();
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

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
  media_controls_.reset();
  SetTrayIcon(false);
  SetGlobalShortcuts(false);
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kMediaButton) {
    using winrt::Windows::Media::SystemMediaTransportControlsButton;
    switch (static_cast<SystemMediaTransportControlsButton>(wparam)) {
      case SystemMediaTransportControlsButton::Play: SendMediaCommand("play"); break;
      case SystemMediaTransportControlsButton::Pause:
      case SystemMediaTransportControlsButton::Stop: SendMediaCommand("pause"); break;
      case SystemMediaTransportControlsButton::Next: SendMediaCommand("next"); break;
      case SystemMediaTransportControlsButton::Previous: SendMediaCommand("previous"); break;
      default: break;
    }
    return 0;
  }
  if (message == WM_HOTKEY) {
    switch (wparam) {
      case kPlayKey: SendMediaCommand("toggle"); return 0;
      case kPreviousKey: SendMediaCommand("previous"); return 0;
      case kNextKey: SendMediaCommand("next"); return 0;
    }
  }
  if (message == kTrayMessage) {
    if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK) {
      ShowWindow(hwnd, SW_RESTORE);
      SetForegroundWindow(hwnd);
      SetTrayIcon(false);
    } else if (lparam == WM_RBUTTONUP) {
      POINT point{};
      if (GetCursorPos(&point)) {
        HMENU menu = CreatePopupMenu();
        if (menu) {
          AppendMenuW(menu, MF_STRING, 1, L"Open NOBAD Music");
          AppendMenuW(menu, MF_STRING, 2, L"Play or pause");
          AppendMenuW(menu, MF_STRING, 3, L"Next track");
          AppendMenuW(menu, MF_STRING, 4, L"Quit NOBAD Music");
          SetForegroundWindow(hwnd);
          const UINT command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY,
                                              point.x, point.y, 0, hwnd, nullptr);
          DestroyMenu(menu);
          PostMessage(hwnd, WM_NULL, 0, 0);
          if (command == 1) {
            ShowWindow(hwnd, SW_RESTORE);
            SetTrayIcon(false);
          } else if (command == 2) {
            SendMediaCommand("toggle");
          } else if (command == 3) {
            SendMediaCommand("next");
          } else if (command == 4) {
            PostMessage(hwnd, WM_CLOSE, 0, 0);
          }
        }
      }
    }
    return 0;
  }
  if(message == WM_APPCOMMAND && flutter_controller_){
    const char* action=nullptr;
    switch(GET_APPCOMMAND_LPARAM(lparam)){
      case APPCOMMAND_MEDIA_PLAY_PAUSE: action="toggle"; break;
      case APPCOMMAND_MEDIA_PLAY: action="play"; break;
      case APPCOMMAND_MEDIA_STOP:
      case APPCOMMAND_MEDIA_PAUSE: action="pause"; break;
      case APPCOMMAND_MEDIA_PREVIOUSTRACK: action="previous"; break;
      case APPCOMMAND_MEDIA_NEXTTRACK: action="next"; break;
    }
    if(action){
      SendMediaCommand(action);
      return TRUE;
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

