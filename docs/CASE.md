# 从摇杆失灵到菜单恢复 · Case notes

[中文使用说明](../README.md) · [English instructions](../README.en.md)

## 实机上发生了什么

一台 2025 款 REDMI A27U Type-C 接在 Apple 芯片 Mac 上。外屏能正常显示，软件能读到亮度和音量，但拨动摇杆会黑屏几秒，再回到桌面，调不出菜单。换输入设备后也出现过失灵。故障出现前曾测试 DDC 电源模式。这个时间顺序不能证明故障原因。

| 尝试 | 观察到的结果 |
| --- | --- |
| 此前单发一次标准复位 | 传输调用返回 0，可复查的设置没有变化，使用者仍打不开菜单 |
| 重新发送“启用菜单” | 开关本来就是 2。复查时依旧为 2，无法用这个值判断摇杆状态 |
| 对照测试亮度 | 初始值 6。单独设置为 7，两次读回都是 6。先发亮度查询，约 50 ms 后再设置为 7，两次读回都是 7。随后调回 6 并核对 |
| 复位前再取快照 | 当次亮度为 18，音量 80。前面测试时的 6 已经过时 |
| 查询亮度，约 50 ms 后单发标准复位 | 亮度从 18 变为 80，音量从 80 变为 50。其余九项读数相同，包含菜单开关 2 和显示模式 0。使用者亲自确认能打开屏幕菜单 |

亮度测试只有一次顺序对照。两次复位发生在不同时间，连接、时序和后台活动都可能有影响。**能确认的是这个操作之后菜单恢复了。** 不能断言第一条查询必不可少，不能由此推算成功率。公开版只保留复位流程，不重做亮度试验。

## 为什么没有移植 34 英寸的存储写入

[原始 34 英寸研究](https://gist.github.com/supermar1010/3e81e3f23ce16c826e383edbf9442351)描述了 XMI3444 的电源模式问题和特定存储位，并指出标准复位在那台机器上没有帮助。[34 英寸 macOS 项目](https://github.com/chid/xiaomi-curved-34-osd-fix-macos)与[另一款 27 英寸 2K 的研究](https://github.com/Batmaaaaan/Xiaomi-2K-27-Gaming-Monitor-XMI2701-OSD-Screen-Goes-Black-Fix-for-Windows)针对不同硬件，存储位置不通用。

在 A27U 上，先前排查时标准查询有正常回复，来自其他机型的维修读取请求只收到空包。没有依据定位 A27U 的故障位。公开版完全移除了这些请求。[BetterDisplay 社区的两位 G Pro 27i 使用者](https://github.com/waydabber/BetterDisplay/discussions/2190)报告标准恢复出厂设置后菜单恢复，这提供了尝试标准命令的思路。其他型号的成败都不计入 A27U 的实测数。

## 协议与保护 · Protocol and safeguards

The only confirmed unit used a pre-release local prototype. A previous standalone reset returned success at the transport layer but left readings and the physical symptom unchanged. A small brightness experiment gave **6 → 6** after a direct Set and **6 → 7** after a Get and delayed Set. Brightness was restored to 6. At the later reset attempt the actual starting value was 18. Brightness then changed **18 → 80**, volume **80 → 50**, and the owner opened the physical menu. Neither the root cause nor the necessity of this sequence has been established.

The public version omits vendor probes, HDMI support and level adjustments. Its profile matches model traits instead of one owner's serial. The following details support code review. No generic command sender is provided.

1. [MacBus.c](../Sources/MacBus.c) requires one external `DCPAVServiceProxy`, rejects the known HDMI bridge and checks the active registry entry. [Reader.c](../Sources/Reader.c) validates the physical EDID base block, checksum, XMI product `0x27A1`, digital interface byte `0xB5`, 60 × 34 cm, preferred 3840 × 2160 timing and the “Mi Monitor” name descriptor. Manufacturing dates and serials are not pinned. The full block is compared in memory to detect a changed display.
2. Require input `0x60 = 0x10`, controller `0xC8 = 0x5605`, `0xDF = 0x0201`, the tested capabilities string including firmware `V1.0.14`, and all eleven readings. The capabilities text reports `mccs_ver(2.2a)`. Both observed version fields are checked. OSD `0xCA = 2` is required for reset. It does not test the joystick.
3. [UI.swift](../Sources/UI.swift) defaults to Cancel. After explicit opt-in, [Model.swift](../Sources/Model.swift) opens a new session, requires the same target and compares the full snapshot. [History.swift](../Sources/History.swift) exclusively creates, syncs and reads back a local record. The settings digest checks accidental corruption. The record is a partial reference, not a configuration image.
4. Immediately before the reset, check the live target, input, OSD, brightness and volume again. After an 80 ms pause, send a single **Get VCP brightness**. Do not fetch its reply. Request a 50 ms delay, verify the external service is still the same, then send **one Set VCP Restore Factory Defaults**. The scheduler and final registry check can lengthen the gap.

| IOAV I²C address | Source subaddress | Payload including checksum | Purpose |
| --- | --- | --- | --- |
| `0x37` | `0x51` | `82 01 10 AC` | Query brightness |
| `0x37` | `0x51` | `84 03 04 00 01 BD` | Request factory defaults, VCP `0x04`, value 1 |

The [MCCS 2.2a specification, table 8-2, page 32](https://files.lunar.fyi/mccs.pdf#page=32) defines this restore operation. It can discard user preferences. No DDC power Set, input Set, vendor storage commands or firmware writes are present.

5. If the request may have left the Mac, retain the one-attempt record even on a transport error or unplug. Wait 3.5 seconds before trying a fresh snapshot. On failure, wait another 3 and then 4 seconds before further **reads only**. A changed service ID can prevent a post-reset comparison. Check the joystick directly even if readings are unchanged. No software readback can certify that the physical menu opens.

The record is local to a Mac user account, not a hardware lock. Keep it in place. Never repeat a reset to gather evidence or copy another monitor's EEPROM repair.

## 验证范围 · Validation

- **已实测**　原型在一台 A27U 上恢复了菜单。仅此一例。无需重复操作。
- **离线验证**　用既有设备回复在模拟传输上回放型号与设置检查，核对请求顺序。仓库测试使用合成数据，不含真实 EDID、序列号或设备日志。
- **尚未验证**　公开版在第二台实机上的效果、其他固件、长按关机、只连 PS5 的结果、长期是否复发。

The source tree ships synthetic tests. Private captures were used only for a local offline replay. The release has no second hardware confirmation. Persistence, isolated console use and long-press power behavior remain unknown.
