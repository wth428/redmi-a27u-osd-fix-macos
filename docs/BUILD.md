# 校验、编译和离线测试 · Verify, build and test

[中文使用说明](../README.md) · [English guide](../README.en.md) · [协议与验证范围 · Case notes](CASE.md)

## 校验下载 · Verify a release

在 [v1.0.0 发布页](https://github.com/wth428/redmi-a27u-osd-fix-macos/releases/tag/v1.0.0) 下载同名的 ZIP 和 `.sha256` 文件。进入两者所在的文件夹，执行第一条命令。结果须为 `OK`。用访达解压 ZIP 后，执行第二条。任一步报错都请停止。

Download the ZIP and matching checksum from the same release. Run the first command in their directory. Expect `OK`. Unzip the app in Finder, then run the second command. Stop if either check fails.

```sh
shasum -a 256 -c A27U-OSD-Recovery-1.0.0-arm64.zip.sha256
codesign --verify --deep --strict 'A27U OSD Recovery.app'
```

签名为本地临时签名，未经 Apple 公证。校验可以发现下载损坏，无法证明发布者身份。若系统拦截，请保留安全设置。可审阅源码后自行编译。

The bundle is ad-hoc signed and has no Apple notarization. These integrity checks cannot authenticate the publisher. If macOS blocks the app, keep its protections enabled. You can review and build the source locally.

## 从源码构建 · Build from source

使用 Apple 芯片 Mac、macOS 14 或更新版本及带 Swift 编译器的 Xcode 命令行工具。发布构建使用 Apple Swift 6.2.3 的 Swift 5 语言模式，无需第三方软件包。

Use an Apple Silicon Mac with macOS 14 or later and Xcode Command Line Tools including Swift. The release was built with Apple Swift 6.2.3 in Swift 5 language mode. No third-party packages are needed.

```sh
git clone --branch v1.0.0 --depth 1 https://github.com/wth428/redmi-a27u-osd-fix-macos.git
cd redmi-a27u-osd-fix-macos
zsh Scripts/build.zsh
```

产物为 `build/A27U OSD Recovery.app`。脚本会先运行 C 协议和 Swift 状态测试，再构建应用并临时签名。构建过程不会启动应用，也不会向显示器发指令。

The script runs the C protocol and Swift state tests, then builds and signs `build/A27U OSD Recovery.app`. It does not launch the app or communicate with a display.

## 离线测试 · Offline tests

在仓库根目录执行。最后一个测试需要登录图形桌面。所有测试都使用 [模拟传输](../Tests/Mock.c)，不链接 [实机传输](../Sources/MacBus.c)。界面示例和临时测试记录只写在 `build/`。

Run these from the repository root. The window test needs a logged-in graphical session. All tests use synthetic data and a mock transport. UI captures and temporary test records stay under `build/`.

```sh
build/testReader
build/testModel
build/testWindow
```

| 测试 · Test | 覆盖内容 · Coverage |
| --- | --- |
| [testReader](../Tests/TestReader.c) | 机型、异常回复、设备切换、请求顺序及次数 · Model checks, malformed replies, device changes and packet order |
| [testModel](../Tests/TestModel.swift) | 并发、记录损坏、断线和结果未知 · Concurrent attempts, damaged records, disconnects and uncertain outcomes |
| [testWindow](../Tests/TestWindow.swift) | 中英文界面、默认取消、确认和防重复 · Both languages, default cancellation, opt-in and repeat prevention |

只测试 C 协议层时，可以在装有 C11 编译器的环境中单独执行以下命令。无需连接显示器。

For just the protocol tests, a C11 compiler is enough. No monitor is required.

```sh
mkdir -p build
cc -std=c11 -Wall -Wextra -Werror Sources/Reader.c Tests/Mock.c Tests/TestReader.c -o build/testReader
build/testReader
```

## 只读检查 · Read-only inspection

`--help` 只显示用法。`--read-only` 会查询实际连接的显示器并打印读数，不会复位。没有命令行复位选项。请勿公开原始输出，也不要为了测试而复位能正常使用的显示器。

`--help` prints usage only. **The second command queries the connected hardware.** It cannot reset the monitor. There is no command-line reset option. Keep the output private. Never reset a working monitor to test a build.

```sh
'build/A27U OSD Recovery.app/Contents/MacOS/A27Recovery' --help
'build/A27U OSD Recovery.app/Contents/MacOS/A27Recovery' --read-only
```

## 打包 · Packaging

在干净的源码目录完成上述构建后执行 `zsh Scripts/package.zsh`。它会核对签名并在 `dist/` 生成应用 ZIP 和 SHA-256 校验文件。各次本机构建的 ZIP 哈希可能不同。

After building in a clean checkout, run `zsh Scripts/package.zsh` to verify the signature and create the ZIP and SHA-256 file under `dist/`. Separate builds may yield different archive hashes.
