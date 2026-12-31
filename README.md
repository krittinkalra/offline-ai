# Offline AI

Chat with large language models on your own phone, tablet or computer.
Models run on the device with [llama.cpp](https://github.com/ggml-org/llama.cpp),
so your chats never leave it and the app works with no internet connection.

Offline AI is free and open source. It's on the
[App Store](https://apps.apple.com/app/id6748595214) and
[Google Play](https://play.google.com/store/apps/details?id=com.writecream.offlineai),
and from version 3.2 the Windows app is on
[GitHub Releases](https://github.com/krittinkalra/offline-ai/releases).

## Windows

Download `OfflineAI-<version>-windows-x64.zip` from
[Releases](https://github.com/krittinkalra/offline-ai/releases), unzip the
whole folder and run `OfflineAI.exe`. Keep the DLLs and the `data` folder next
to it. It needs 64-bit Windows 10 or 11 on a PC with AVX2 (most PCs from 2013
on), and nothing else to install.

The app isn't code-signed, so the first time you open it Windows may show
"Windows protected your PC". Click **More info**, then **Run anyway**. If you
would rather not, you can build it yourself from this repository (see
[Building](#building)).

Tips and the Supporter subscription aren't on Windows yet.

## Features

- **Runs offline.** Download a GGUF model once from Hugging Face inside the
  app, or pick one from your files, then chat without a connection.
- **Multiple devices.** Run a model that is too big for one device by splitting
  it across your phones, tablets and computers on the same Wi-Fi. See
  [Multiple devices](#multiple-devices) below.
- **Chat history.** The chat is kept on the device, and the model remembers
  earlier messages in it.
- **Cloud models, if you want them.** Bring your own key for OpenAI, Anthropic,
  OpenRouter or AI4Chat. Keys are stored on the device and sent only to that
  provider.
- **Free.** Every feature is free. Tips and an optional Supporter subscription
  fund development and add a badge; they don't unlock anything.

## Multiple devices

One device runs the chat (the *main* device). Other devices lend it their
memory and processor (the *helpers*). Each device holds part of the model's
layers, split by how much memory each has free.

1. On each helper, open **Settings → Multiple devices** and turn on
   **Share this device**. It shows a 6-digit pairing code.
2. On the main device, open the same screen. Helpers on the same Wi-Fi appear
   under **Use other devices**; tap **Pair** and type the code. You can also
   use **Add by address** with the address shown on the helper.
3. Send a message. The chat shows how many devices the model is running on.
   If a helper goes away mid-chat, the main device carries on alone if the
   model fits, or tells you if it doesn't.

How it works: each helper runs llama.cpp's
[RPC server](https://github.com/ggml-org/llama.cpp/tree/master/tools/rpc) on
`127.0.0.1` only, behind a proxy on port 50052 that the app opens on the
network. Every connection starts with a handshake in which both sides prove
they know the pairing code without sending it (HMAC-SHA256 over random nonces;
see `lib/features/multi_device/data/pairing.dart`). Helpers advertise
themselves over Bonjour as `_offlineai._tcp`.

After the handshake the traffic is not encrypted, so only share on a network
you trust. Sharing stops when you turn it off or close the app.

## Building

You need a recent stable Flutter (the app is built with 3.50), CMake, and for each platform its usual
toolchain (Xcode for iOS and macOS, the Android SDK and NDK for Android, Visual
Studio for Windows).

The app talks to llama.cpp through FFI. `lib/features/chat/data/services/llama_ffi_bindings.dart`
mirrors the `llama.h` of release **b7358**, so build that release, not a newer one.

```sh
flutter pub get

# macOS: builds llama.cpp (Metal, RPC) into macos/Frameworks/
./scripts/build_llama_framework.sh
flutter run -d macos

# iOS: builds the framework into ios/Frameworks/ (devices only; the
# simulator isn't supported)
./scripts/build_llama_ios_framework_appstore.sh
flutter run -d <your iPhone>

# Android: CMake builds llama.cpp from ./llama.cpp during the Gradle build
git clone --branch b7358 --depth 1 https://github.com/ggml-org/llama.cpp.git
flutter run -d <your Android device>
```

On Windows you need Git, Flutter, Visual Studio 2022 with "Desktop
development with C++", and Developer Mode on (Settings > System > For
developers), which Flutter needs to link its plugins. CMake builds llama.cpp (CPU, RPC) with the app and puts
`llama.dll`, the ggml DLLs and Microsoft's C++ runtime DLLs next to
`OfflineAI.exe`, so it runs without the Visual C++ Redistributable:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
```

It leaves the app in `build\windows\x64\runner\Release` and a zip of it in the
repo folder. Tips and Supporter are hidden on Windows, which has no store yet.

Release builds for the stores are signed with the publisher's own keys, which
are not in this repository. Android release builds made from a clone are
unsigned unless you add your own signing config.

## Tests

The tests load a real model, so they run on macOS with a small GGUF file and
skip without one:

```sh
ln -sfn macos/Frameworks/llama.framework llama.framework
LLAMA_TEST_MODEL=/path/to/small-model.gguf flutter test test/llama_engine_test.dart test/multi_device_test.dart
```

`integration_test/` drives the app end to end, including a two-device chat
against a helper started with `HELPER_PROCESS=1 flutter test test/helper_process_test.dart`.
Read the comments at the top of each file for the settings it needs.

## Project layout

```
lib/
  core/              theme, dependency injection, shared constants
  features/
    chat/            chat screen, history, the llama.cpp engine (FFI, background isolate)
    download_manager/ browsing and downloading GGUF models from Hugging Face
    multi_device/    pairing, sharing a device, splitting a model across devices
    settings/        settings, cloud providers, tips and Supporter subscription
scripts/             llama.cpp build scripts for macOS and iOS
android/app/src/main/cpp/  CMake build of llama.cpp for Android
```

## Contributing

Issues and pull requests are welcome. Please run `flutter analyze` and
the tests before opening a pull request, and keep changes to the FFI
bindings in step with the pinned llama.cpp release.

## Licence

[MIT](LICENSE). llama.cpp is also MIT licensed. Models you download have their
own licences; check each model's page on Hugging Face.

Using the app from the App Store or Google Play is covered by the
[Terms of Service](TERMS.md).
