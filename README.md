# ATS-Mini 简体中文补丁

把 [esp32-si4732/ats-mini](https://github.com/esp32-si4732/ats-mini)（ATS-Mini 收音机固件）
的设备端界面汉化，并以**补丁**形式维护：上游升级后重新打补丁、重新编译即可出包。

```
patches/0001-ats-mini-zh-cn.patch   # 唯一需要维护的补丁
build-zh.sh                         # 拉上游 → 打补丁 → 编译 → dist/*.bin
upstream.ref                        # 补丁基于哪个上游提交（CI 也用它）
tools/check-ota-metadata.py         # 校验镜像里的 OTA 版本/变体
.github/workflows/build.yml         # CI：编译两种屏 + 打 tag 自动发 Release
dist/                               # 编译产物
work/                               # 上游源码与中间文件（可删）
```

## 用法

```bash
# 1) 依赖：git + arduino-cli + esp32 core 3.3.13 + sketch.yaml 里的库
#    DEPS=1 会自动安装（首次约 1.5 GB 工具链下载）。
DEPS=1 ./build-zh.sh                # 首次：装依赖并编译
./build-zh.sh                       # 之后：跟随上游 main
REF=v2.51 ./build-zh.sh             # 指定 tag
PROFILE=esp32s3-qspi ./build-zh.sh  # QSPI 屏版本（默认 OSPI）
OTA_BASE_URL=https://github.com/you/ats-mini-zh-cn-mirror ./build-zh.sh
                                    # 改固件里的更新源（见“固件更新”一节）
```

产物：`dist/ats-mini-zh-cn-<固件版本>-<ospi|qspi>.bin`（v3.01：OSPI 2,708,672 字节 /
QSPI 2,706,416 字节；app 分区 3 MiB，余量约 425 KB）。版本号取自镜像里的 OTA 元数据
（`VER_APP`），不是 `git describe`，这样文件名与设备比较的 Release tag 一致。

刷写（任选其一）：

```bash
# ① 推荐：arduino-cli 会写 bootloader/分区表/app，保留 NVS 设置与 LittleFS
arduino-cli upload -p /dev/ttyACM0 --fqbn "esp32:esp32:esp32s3:CDCOnBoot=cdc,FlashSize=8M,PSRAM=opi,CPUFreq=80,USBMode=hwcdc,FlashMode=qio,PartitionScheme=custom,DebugLevel=none" --input-dir work/build/out work/ats-mini/ats-mini

# ② 只写 app 分区（偏移 0x10000，不是 0x0！）
esptool.py --chip esp32s3 -p /dev/ttyACM0 -b 921600 write_flash 0x10000 dist/ats-mini-zh-cn-<版本>.bin

# ③ 整片 8 MB 镜像（arduino-cli 产出的 ats-mini.ino.merged.bin）才写 0x0
#    注意：会覆盖 NVS 设置与 LittleFS
esptool.py --chip esp32s3 -p /dev/ttyACM0 -b 921600 write_flash 0x0 ats-mini.ino.merged.bin
```

也可以把 app-only bin 交给 ATS-Mini 的 Web/USB 更新页（它按 OTA 分区写入）。

> 脚本用 `--fqbn` 而不是 `--profile` 编译：profile 每次都会重新解析官方平台索引并
> 下载用不到的工具链（rv32/gdb/openocd…），`--fqbn` 只依赖已安装的 core。

## 上游升级后的维护

```bash
# 改翻译：编辑 work/ats-mini/ats-mini/i18n/zh_CN.tsv，重新生成表
python3 work/ats-mini/ats-mini/i18n/gen_table.py
# 重新导出补丁（新建文件要先 git add -N 才会进 diff）
git -C work/ats-mini add -N ats-mini/Localization.h ats-mini/Localization.cpp \
    ats-mini/LocalizationTable.h ats-mini/i18n
git -C work/ats-mini diff --binary > patches/0001-ats-mini-zh-cn.patch
```

如果上游改了字符串，`git apply` 会报冲突；按提示改 `zh_CN.tsv` 的 key 或补丁上下文即可。
未翻译/未命中的字符串自动回退英文，不会出现空白。

上游发新版后同步基线：

```bash
echo <新的 tag 或 SHA> > upstream.ref      # 例如 v2.51
./build-zh.sh                              # 先确认补丁能打上、能编过
# 需要发版时再递增补丁里的 VER_APP（见下节），然后
git tag v3.02 && git push --tags           # 触发 CI 出 Release
```

## 固件更新（OTA）与版本号

汉化版**不会**去上游取更新（否则一点“更新”就被刷回英文）。设备端
「设置 → 更新固件」的行为改由 `ats-mini/Common.h` 的 `OTA_BASE_URL` 决定：

```c
#ifndef OTA_BASE_URL
#define OTA_BASE_URL   "https://github.com/hzykiss/ats-mini-zh-cn"   // 本仓库的 Release
#endif
```

- 检查更新：`HEAD <OTA_BASE_URL>/releases/latest` → 302 到 `/releases/tag/<tag>`，
  从地址里取 tag（必须是 `vM.mm`，且只有 `M*100+mm > VER_APP` 才会提示更新）；
- 下载：`<OTA_BASE_URL>/releases/download/<tag>/ats-mini-<tag>-<变体>-ota.bin`
  （变体取自镜像里的 OTA 元数据：`ospi` / `qspi` / `lilygo-t-embed`）。

所以发布时必须让资产名严格对上：`ats-mini-v3.01-ospi-ota.bin`、`-qspi-ota.bin`。
CI 已经按这个规则命名，并用 `tools/check-ota-metadata.py` 校验 tag 与镜像里的
`VER_APP`、变体是否一致（不一致直接失败，避免发出去没人能更新）。

**版本号方案**：汉化版用自己的版本线，补丁里 `#define VER_APP 301`（显示 `v3.01-zh`，
对应上游 v2.50 基线）。每次发版把 `VER_APP` 递增（302 → `v3.02`），保证大于已装版本；
不要退回上游的 2.xx，否则设备永远认为“已是最新”。

> **仓库已公开**（2026-12-13），所以设备可以匿名走完 OTA 全链，已实测：
> `HEAD /releases/latest` → 302 `/releases/tag/v3.01` → 资源
> `ats-mini-v3.01-ospi-ota.bin` 匿名下载 200（2,708,704 字节，元数据 v3.01/ospi）。
>
> 如果以后要重新私有化：私有仓库的 Release 匿名取不到（设备没有 token），
> “检查更新”只会报「找不到最新版本。」（不会误刷英文）。那时两条路：
> ① 仓库改回公开（`gh repo edit --visibility public`）；② 建一个**只放二进制**的公开仓库，
> 设 CI 变量 `RELEASE_REPO`（如 `hzykiss/ats-mini-zh-cn-releases`）+ 密钥 `RELEASE_TOKEN`
> （对该仓库有 contents:write），并用 `OTA_BASE_URL=https://github.com/<那个仓库>` 编译
> （或直接改 `Common.h` 里那一行）。换发布源时记得它就是编译进固件的那串地址。

## 自动构建（GitHub Actions）

`.github/workflows/build.yml`：

- `push main` / `pull_request` / 手动触发：拉 `upstream.ref` 指定的上游提交 → 打补丁 →
  校验翻译表 → 编译 **OSPI 和 QSPI 两个变体** → 校验 OTA 元数据 → 上传
  `ats-mini.ino.bin`（OTA 镜像）与 `bootloader/partitions/boot_app0/merged.bin`（USB 刷机件）；
- `push tag v*`：额外创建 Release，资产为
  `ats-mini-<tag>-ospi-ota.bin`、`ats-mini-<tag>-qspi-ota.bin` 以及两个 `*-flash.zip`。
  这就是设备端“检查更新”下载的东西。
- 手动触发时可填 `upstream_ref`（临时换基线）和 `ota_base_url`（临时换更新源）。

## Web 管理界面（设备热点 10.1.1.1）

`Page*.h` 里的静态 HTML 与 `Web.cpp` 的动态文案已全部汉化，包括：

- 顶部导航：状态 / 存储 / 配置 / Wi-Fi / 更新 / 补丁，页脚显示内部内存与 PSRAM 占用；
- 状态页：IP、MAC、固件版本、日期时间、波段/频率、信号强度、信噪比、电池电压；
- **Wi-Fi 页顶部新增「热点与连接详情」**（`/wifi`）：

  | 行 | 含义 | 来源 |
  | --- | --- | --- |
  | 热点名称 | 本机热点 SSID（= 接收机名称） | `WiFi.softAPSSID()`，空则 `receiverName` |
  | 热点地址 | 热点自身 IP（默认 `10.1.1.1`） | `WiFi.softAPIP()`，未开启显示 `-` |
  | 热点客户端 | 已连到热点的人数 | `WiFi.softAPgetStationNum()` |
  | 已连接 Wi-Fi | 作为客户端连上的路由器 SSID | `WiFi.SSID()`，未连显示 `-` |
  | 本机地址 | 从路由器 DHCP 拿到的地址 | `WiFi.localIP()` |
  | 信号强度 | 与路由器的 RSSI | `WiFi.RSSI()` |
  | MAC 地址 | 无线网卡 MAC | `getMACAddress()` |

  这样「热点叫什么、我拿到什么地址、连的是哪个 AP」在 AP+Connect / Connect 模式下都能直接看到；
- 配置 / 存储 / 更新 / 补丁页的所有表头、按钮、说明与错误提示均为中文，选项值复用设备端
  翻译表（`zh_CN.tsv`），所以下拉框里也是「关闭 / 仅热点 / 热点+连接 / 连接 / 仅同步」这类中文；
- 网页内的动态文案通过 `zhTextForce()` 强制查表，不受设备语言开关影响。

## 语言切换（设置 → 语言 / Language）

设置菜单第一项是 **语言 / Language**，可在 **English** 与 **简体中文** 之间切换，立即生效并
写入 NVS（prefs key `Language`，0=English，1=简体中文）。

- 默认语言是简体中文（汉化版）。想改成默认英文：把 `ats-mini/ats-mini.ino` 里的
  `uint8_t languageIdx = LANG_ZH;` 改成 `LANG_EN`。
- 切到 English 后 `zhText()` 直接返回原串，绘制也回到上游的 Font2/Font4，外观与官方固件一致。
- 选项本身固定显示 `English` / `简体中文`，所以两种语言下都能找到回退入口。

## 操作速查（按键时长很关键）

编码器旋钮只有四种手势，**时长决定动作**（`Button.h`：`SHORT_PRESS_INTERVAL 500 ms`、
`LONG_PRESS_INTERVAL 2000 ms`）：

| 手势 | 时长 | 作用 |
| --- | --- | --- |
| 点击 | < 0.5 s | 打开菜单 / 确认选择 / **退出当前选项页** |
| 短按 | 0.5 – 2 s | 该选项的“上下文动作”（见下表） |
| 长按 | > 2 s | 关屏 / 开屏（睡眠开关） |
| 按住 + 旋转 | — | 直接输入频率 / 在寻台模式里微调 |

各选项的短按（0.5–2 s）动作，**光看菜单文字看不出来**：

| 位置 | 短按 | 点击 |
| --- | --- | --- |
| 主界面 | 临时切换旋钮功能（频率 ⇄ 音量） | 打开菜单 |
| 音量 | 把主旋钮**固定**在频率/音量之间切换（记住） | 调节音量 |
| VFO A/B | 把当前槽位复制到另一个槽位（不切换） | 切换 A/B |
| 存储 Memory | 空槽位=**存储**当前频率；有内容=**删除**该槽位 | 退出存储页 |
| 静噪 Squelch | 关闭时：在 RSSI/SNR 之间切换；开启时：关掉静噪 | 退出 |
| AVC（LSB/USB） | 切换 Hold（冻结当前增益） | 退出 |
| 寻台 Seek | 在“寻台 / 时间表”之间切换 | 停止寻台 |
| 扫描 Scan | 重新扫描一遍 | 中止扫描 |
| 日期时间 | 设定时钟并退出 | 跳到下一个字段 |
| 关机定时 Off Timer | **立即进入深睡（危险！）** | 进入定时设置 |

其它容易踩的点：

- **保存延迟 10 秒**：设置/存储槽位先写 RAM，最后一次操作后 10 秒才写 flash（此时右上角
  出现保存图标）。别在这之前断电，否则看起来像“存不上”。
- **菜单会自动关闭**：几秒无操作就退回主界面。
- **直接输入频率**：按住旋钮旋转选位（含“半位”），松开后旋转调频，短按把频率对齐到当前步进，
  点击或静置退出。
- **睡眠/唤醒**：长按 2 秒关屏；睡眠中点击唤醒。睡眠模式为 `Locked` 时旋钮不响应。
- **RDS 校时只做一次**：想重新同步要关掉再打开 RDS CT（或重启）。
- **蓝牙 + Wi-Fi 同时开可能不稳定**（上游建议二选一）。
- **关机定时不是真断电**，仍耗电；重启要拨电源开关或按复位。

## 补丁做了什么（新增文件 + 少量接入点）

| 文件 | 作用 |
| --- | --- |
| `ats-mini/Localization.h` | `zhText()`、`zhHasCJK()`、`ZhSprite`（继承 `LGFX_Sprite`） |
| `ats-mini/Localization.cpp` | 查表（二分）+ 动态串规则 + 按字号选 CJK 字体 |
| `ats-mini/LocalizationTable.h` | 由 `i18n/gen_table.py` 从 TSV 生成，勿手改 |
| `ats-mini/i18n/zh_CN.tsv` | **翻译源文件**（英文<TAB>中文） |
| `ats-mini/Common.h` | `extern LGFX_Sprite spr;` → `extern ZhSprite spr;`；`LANG_EN/LANG_ZH`；`OTA_BASE_URL`；`VER_APP` 301 |
| `ats-mini/Ota.cpp` | 检查更新 / 取 tag / 下载地址改用 `OTA_BASE_URL`（不再连上游） |
| `ats-mini/Utils.cpp` | 版本串加 `-zh` 后缀（`v3.00-zh`），和上游固件一眼可分 |
| `ats-mini/ats-mini.ino` | sprite 实例类型；`languageIdx` 默认值；5 条启动早期错误文案 |
| `ats-mini/Menu.h` / `Menu.cpp` | 设置菜单第一项「语言」、`doLanguage()`/`drawLanguage()` |
| `ats-mini/Storage.cpp` | 语言设置的 NVS 读写（`Language`），加载后同步 `zhSetActive()` |
| `ats-mini/PageCommon.h` / `PageStatus.h` | Web 导航、状态页、页脚内存信息汉化 |
| `ats-mini/PageWiFi.h` | Wi-Fi 页汉化 + 新增「热点与连接详情」区块 |
| `ats-mini/PageConfig.h` / `PageMemory.h` | 配置页 / 存储页（含表格、按钮、JS 提示）汉化 |
| `ats-mini/PagePatches.h` / `PageUpdate.h` | 补丁页 / 更新页汉化 |
| `ats-mini/Web.cpp` | 网页里的动态文案（选项值、OTA 状态、各种错误提示）走 `zhTextForce()` |
| `ats-mini/Makefile` | 登记新增源文件 |

`ZhSprite` 只重写 `drawString`/`textWidth`：纯 ASCII 串走原来的 Font2/Font4（外观不变），
含中文的串改用 LovyanGFX 内置的 `efontCN_16` / `efontCN_24` 位图字体（16/24 px，1-bit）。
所以无需外挂字体文件，也不依赖 LittleFS。

字体体积：`efontCN_16` 318 KB + `efontCN_24` 551 KB，整个固件 2.71 MB
（上游 v2.50 为 1.83 MB），仍在 3 MiB app 分区内，余量约 430 KB。

长文案会自动缩到 16 px：`pickFont()` 估算像素宽度，超过 174 px（右侧消息框宽度）
就从 `efontCN_24` 退回 `efontCN_16`，避免溢出。

## 已汉化范围

- 主菜单 / 设置菜单 / 所有选项值（模式、波段、步进、带宽、AGC、RDS、睡眠、USB/TCP/蓝牙/Wi-Fi…）
- 侧栏状态信息（步进、带宽、衰减、音量、定时、静音…）
- 提示、错误、OTA 更新、EiBi 时间表、关于页、RDS 节目类型
- **AP 管理 Web 界面**（导航、状态、存储、配置、Wi-Fi、更新、补丁，以及各项错误提示）
- 启动早期的 5 条错误文案（PSRAM / Si4732 / QSPI-OSPI 版本提示等）

Web 界面固定中文，不跟随设备的「设置 → 语言」开关（页面是编译进固件的静态 HTML，
做双语会翻倍占空间）；按需在设备上切英文时，网页仍是中文。

技术单位与专有名词（MHz/kHz/dB/dBuV/AGC/AVC/PI/CAT TS-2000/UTC 偏移等）保留英文。

## 已知限制

- 侧栏宽度 86 px，菜单项最多约 5 个汉字；状态区 160 px，约 10 字。
  `zh_CN.tsv` 里已按此长度裁剪，新增翻译请自行控制宽度。
- 中文字形是 16/24 px 位图，在 320×170 屏上比 ASCII 字体略粗；字号由原字体高度决定
  （`Font4` 及以上用 24 px，其余 16 px）。
- 若上游把某个字符串改成运行时拼接（原先的固定串消失），该条会回退英文；
  动态串（`Memory 01`、`Failed: …`、OTA 进度等）在 `Localization.cpp` 里按前缀规则处理。
- 翻译表未命中的串一律显示英文，不会崩。
- 更新源已指向本仓库（公开），设备可直接 OTA；万一仓库变回私有，
  “检查更新”只会提示找不到最新版本，不会误刷成英文。
- 汉化版版本号是独立版本线（v3.01 起，显示 `v3.01-zh`），与上游 v2.xx 不同；这是为了让
  设备能区分“已装版本”和“我们的新发布”，并不是上游版本。

## 许可

补丁与原工程一致，MIT。`i18n/zh_CN.tsv` 与新增代码同样以 MIT 提供。
