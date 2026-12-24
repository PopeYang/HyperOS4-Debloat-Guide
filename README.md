# 小米 HyperOS 4.0（Android 17）非 Root ADB 精简、去广告与遥测限制指南

> **实测环境**：Xiaomi 15 Pro（`haotian`） / HyperOS 4.0（`OS4.0.5.0.XOBCNXM`，Android 17，国行正式版，未解锁 Bootloader / 未 Root）  
> **参考与致谢**：本文的目录结构、红线禁区与部分包名整理参考自 [mcxiaoke/HyperOS3_Debloat_Guide.md](https://gist.github.com/mcxiaoke/8edaecd4177af9ce27fe5f01f3c5d092)，并基于 **HyperOS 4.0（Android 17）** 的实机权限边界做了全面验证、纠偏与适配。

---

## 目录

1. [HyperOS 4.0 核心机制变化（必读）](#1-hyperos-40-核心机制变化必读)
2. [准备工作与万能后悔药（恢复命令）](#2-准备工作与万能后悔药恢复命令)
3. [【红线禁区】绝对不能动的组件与操作](#3-红线禁区绝对不能动的组件与操作)
4. [第一层：第三方预装与商业推广（直接卸载）](#4-第一层第三方预装与商业推广直接卸载)
5. [第二层：受保护的小米自带娱乐/推广组件（停用隐藏）](#5-第二层受保护的小米自带娱乐推广组件停用隐藏)
6. [第三层：系统分区广告与遥测（`appops` 权限禁闭）](#6-第三层系统分区广告与遥测appops-权限禁闭)
7. [第四层：`settings` 开关与手机端 30 秒收尾](#7-第四层settings-开关与手机端-30-秒收尾)
8. [旧清单实测核对：已移除包名与易误伤避坑](#8-旧清单实测核对已移除包名与易误伤避坑)
9. [一键执行与一键还原脚本（PowerShell / Bash）](#9-一键执行与一键还原脚本powershell--bash)

---

## 1. HyperOS 4.0 核心机制变化（必读）

在 HyperOS 1.0 / 2.0 / 3.0（Android 14~16）时代，精简系统应用的核心命令是 `pm uninstall -k --user 0`。

但在 **HyperOS 4.0（Android 17）未 Root 环境下**，小米进一步收紧了 `PackageManager` 的 Shell 权限策略，不同分区的应用实际呈现**三层权限边界**：

| 层级 | 典型所在分区 | `pm uninstall` | `pm disable-user` | `cmd appops` | 推荐处理方式 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **第一层** | `/cust/app/customized/*`<br>`/product/data-app/*`（部分） | **可用** | 可用 | 可用 | 直接 `pm uninstall` 彻底卸载 |
| **第二层** | `/cust/data-app/*`<br>`/product/data-app/*`（受保护自带应用） | 失败 `Failure [-1000]` | **可用** | 可用 | 使用 `pm disable-user --user 0` 停用隐藏 |
| **第三层** | `/system/*`<br>`/product/app/*`<br>`/product/priv-app/*` | 失败 `only root can delete system app` | 失败 `Cannot disable system packages` | **可用** | 使用 `cmd appops` 6 项禁闭 + `am force-stop` |

> **核心结论**：在 HyperOS 4.0 未 Root 下，网上流传的大量对系统分区执行 `pm uninstall -k --user 0` 的旧脚本会直接报错；改用**分层策略（卸载 + 停用 + `appops` 禁闭 + `settings` 开关 + 官方开关）**，既能达到近似彻底精简的效果，又具备 **零卡米风险、零系统崩溃、随时秒还原** 的优点。

---

## 2. 准备工作与万能后悔药（恢复命令）

### 2.1 连接 ADB（USB 或无线调试）

1. 手机进入 `设置 → 我的设备 → 全部参数与信息`，连续点击 **OS 版本** 7 次开启开发者选项。
2. 进入 `设置 → 更多设置 → 开发者选项`，开启 **USB 调试** 或 **无线调试**。
3. **无线调试避坑**：
   - 首次配对使用「使用配对码配对设备」弹窗里的临时配对端口和 6 位码：`adb pair <IP>:<配对端口> <6位码>`（弹窗切走或息屏会立刻失效）；
   - 配对成功后，退回「无线调试」主页面，连接最上方「IP 地址和端口」显示的主端口：`adb connect <IP>:<主端口>`；
   - 如果 Wi-Fi 开启了「随机 MAC」，重连后 IP 会变化；若遇到 `SSLV3_ALERT_CERTIFICATE_UNKNOWN`，在手机「无线调试 → 已配对的设备」中取消配对，开关一次无线调试后重新配对即可；
   - 建议验完/调教完日常使用前**关闭无线调试与 USB 调试**。

### 2.2 万能后悔药（按层级无损恢复）

```bash
# 恢复第一层已卸载的预装应用（若仍保留在预装分区）
adb shell cmd package install-existing --user 0 <包名>

# 恢复第二层已停用的小米自带应用
adb shell pm enable --user 0 <包名>

# 恢复第三层被 appops 限制的系统组件
adb shell cmd appops reset <包名>

# 恢复系统广告 settings 开关（如需）
adb shell settings put global passport_ad_status ON
adb shell settings put system com.android.browser.enable_app_chooser_recommend 1
```

---

## 3. 【红线禁区】绝对不能动的组件与操作

> [!CAUTION]
> 以下组件任何情况下都不建议卸载、停用或大范围限制权限，否则可能导致开机卡米（Bootloop）、权限弹窗失灵、无法安装 APK、刷新率异常或触发账号风控：

| 包名 / 操作 | 名称 | 禁止原因 |
| :--- | :--- | :--- |
| `com.miui.securitycenter` | 手机管家核心 | 权限、后台调度、电池与 SystemUI 强耦合，动了极易卡米 |
| `com.lbe.security.miui` | AuthManager 权限核心 | 权限弹窗与设置崩溃 |
| `com.miui.guardprovider` | 安全组件 | 与手机管家绑定，缺失会导致管家持续报错 |
| `com.miui.securityadd` | 手机管家附加组件 | 安装扫描与安全模块依赖 |
| `com.miui.cleanmaster` | 垃圾清理 | 与手机管家清理引擎绑定 |
| `com.miui.packageinstaller` | 应用包安装程序 | 缺失后本地 APK 无法安装 |
| `com.miui.powerkeeper` | 电量与性能 | 缺失会导致 120Hz 高刷、温控与快充调度异常 |
| `com.xiaomi.xmsf` | 小米移动服务框架 | MiPush 系统推送底层，影响大量应用通知 |
| `com.xiaomi.finddevice` | 查找设备 | 已登录小米账号状态下动它可能触发防盗锁风控 |
| `com.miui.home` / `com.android.settings` | 系统桌面 / 系统设置 | 系统核心骨架，不可动 |
| **`cmd appops set --uid` 对 `uid=1000` 执行** | **共享系统 UID 操作** | **高危操作！** 部分系统包共享 `uid=1000`（`android`），使用 `--uid` 级别限制会波及整个系统进程的通知与后台。**务必仅使用包名级别的 `cmd appops set <包名> <OP> ignore`！** |

---

## 4. 第一层：第三方预装与商业推广（直接卸载）

### 4.1 鉴别：哪些是「真·小米定制版」，哪些只是「渠道预装旧版」？

实机排查 `/cust` 与 `/product` 分区后发现：

- **真正独立包名的小米专属定制版（共 4 个，建议按需保留）**：
  - `cn.wps.moffice_eng.xiaomi.lite` — **WPS 文档查看器（小米定制精简版）**（位于 `/product/data-app/wps-lite`，轻量、广告极少，供系统文件管理/邮件预览文档，**推荐保留**）
  - `com.baidu.input_mi` — 百度输入法小米定制版（`/product/data-app/BaiduIME`）
  - `com.iflytek.inputmethod.miui` — 讯飞输入法小米定制版（`/product/data-app/iFlytekIME`）
  - `com.sohu.inputmethod.sogou.xiaomi` — 搜狗输入法小米定制版（`/product/app/SogouIME`，系统分区自带）
- **其余商业推广预装（高德地图、完整版 WPS、淘宝、抖音、B 站等）**：
  - 全部位于 `/cust/app/customized/partner-*`，本质是**官方通用包名的厂商预装渠道旧版**，并非功能魔改定制版；需要用的留着去应用商店更新即可，不用的全部可以直接 `pm uninstall` 彻底卸载。

### 4.2 可直接彻底卸载的商业预装与小米推广清单（实测均返回 `Success`）

```bash
# --- 购物 / 支付 / 出行（按需保留自己常用的，例如高德地图 com.autonavi.minimap）---
adb shell pm uninstall com.taobao.taobao             # 淘宝
adb shell pm uninstall com.xunmeng.pinduoduo         # 拼多多
adb shell pm uninstall com.eg.android.AlipayGphone   # 支付宝
adb shell pm uninstall com.dianping.v1               # 大众点评
adb shell pm uninstall com.sdu.didi.psnger           # 滴滴出行
adb shell pm uninstall ctrip.android.view            # 携程旅行
adb shell pm uninstall com.Qunar                     # 去哪儿旅行
# adb shell pm uninstall com.autonavi.minimap        # 高德地图（按需）

# --- 视频 / 音频 / 阅读 ---
adb shell pm uninstall com.ss.android.ugc.aweme      # 抖音
adb shell pm uninstall com.smile.gifmaker            # 快手
adb shell pm uninstall tv.danmaku.bili               # 哔哩哔哩
adb shell pm uninstall com.qiyi.video                # 爱奇艺
adb shell pm uninstall com.youku.phone               # 优酷视频
adb shell pm uninstall com.ximalaya.ting.android     # 喜马拉雅
adb shell pm uninstall com.dragon.read               # 番茄免费小说

# --- 社交 / 资讯 / 浏览器 ---
adb shell pm uninstall com.xingin.xhs                # 小红书
adb shell pm uninstall com.sina.weibo                # 微博
adb shell pm uninstall com.ss.android.article.news   # 今日头条
adb shell pm uninstall com.ss.android.auto           # 懂车帝
adb shell pm uninstall com.baidu.searchbox           # 百度
adb shell pm uninstall com.UCMobile                  # UC 浏览器

# --- 办公（卸载完整版 WPS，保留小米定制精简版 cn.wps.moffice_eng.xiaomi.lite）---
adb shell pm uninstall cn.wps.moffice_eng            # 完整版 WPS Office

# --- 小米自家推广 / 商城 / 娱乐（实测可直接完全卸载）---
adb shell pm uninstall com.xiaomi.shop               # 小米商城
adb shell pm uninstall com.xiaomi.youpin             # 小米有品
adb shell pm uninstall com.xiaomi.vipaccount         # 小米社区
adb shell pm uninstall com.xiaomi.tinygame           # 小米小游戏
adb shell pm uninstall com.miui.player               # 小米音乐（注意：HyperOS 4 包名不是 com.android.music）
```

> **提示**：小米生态/实用类应用（米家 `com.xiaomi.smarthome`、万能遥控 `com.duokan.phone.remotecontroller`、小米运动健康 `com.mi.health`、小米云盘 `com.miui.newmidrive`、小米换机 `com.miui.huanji`、全球上网 `com.miui.virtualsim`、小米钱包 `com.mipay.wallet` 等）可根据个人实际使用习惯决定留删；**使用 NFC 门禁/公交卡务必保留 `com.mipay.wallet`**。

---

## 5. 第二层：受保护的小米自带娱乐/推广组件（停用隐藏）

以下 5 个应用位于 `/cust/data-app` 与 `/product/data-app`，在 HyperOS 4.0 上执行 `pm uninstall`（含 `--user 0`）均会报 **`Failure [-1000]`**，但实测使用 **`pm disable-user --user 0`** 全部生效。

停用后桌面图标直接消失、不自启、不推广告，随时可用 `pm enable --user 0 <包名>` 一键还原：

```bash
adb shell pm disable-user --user 0 com.mfashiongallery.emag   # 小米画报（锁屏轮播广告重灾区）
adb shell pm disable-user --user 0 com.miui.newhome           # 内容中心（负一屏短视频与信息流推广）
adb shell pm disable-user --user 0 com.xiaomi.gamecenter      # 游戏中心
adb shell pm disable-user --user 0 com.miui.video             # 小米视频
adb shell pm disable-user --user 0 com.duokan.reader          # 多看阅读
```

---

## 6. 第三层：系统分区广告与遥测（`appops` 权限禁闭）

在 HyperOS 4.0 上，系统分区（`/system/*`、`/product/app/*`、`/product/priv-app/*`）的包执行 `pm uninstall --user 0` 和 `pm disable-user` 都会被系统拦截，但通过 **`cmd appops set <包名> <OP> ignore`** 可以对其施加 6 项核心权限禁闭：

- `RUN_IN_BACKGROUND` — 禁止后台运行
- `RUN_ANY_IN_BACKGROUND` — 禁止任意后台活动
- `START_FOREGROUND` — 禁止拉起前台服务
- `WAKE_LOCK` — 禁止申请唤醒锁（减少待机耗电）
- `SYSTEM_ALERT_WINDOW` — 禁止弹出悬浮窗广告
- `POST_NOTIFICATION` — 禁止发送推送通知

### 6.1 模块 A：纯广告与轻应用推广（5 个，推荐全部限制）

| 包名 | 说明 |
| :--- | :--- |
| `com.miui.systemAdSolution` | **MSA 系统广告核心通道**（开屏与系统工具广告总控） |
| `com.miui.hybrid` | **快应用框架**（网页跳转弹窗与轻应用推广重灾区） |
| `com.xiaomi.minigame` | 小米快游戏微端框架 |
| `com.xiaomi.gamecenter.sdk.service` | 游戏中心后台 SDK 唤醒与推送服务 |
| `com.xiaomi.payment` | 米币支付服务（不玩小米渠道服游戏/不买付费主题可限制） |

### 6.2 模块 B：纯遥测 / 埋点 / 日志上报（10 个，推荐全部限制）

| 包名 | 说明 |
| :--- | :--- |
| `com.miui.analytics` | 小米核心广告归因与数据分析服务 |
| `com.xiaomi.ugd` | User Growth Data 用户增长与行为埋点 |
| `com.xiaomi.aireco` | 本地用户偏好与广告推荐计算引擎 |
| `com.miui.misightservice` | MiSight 异常捕获与性能日志回传 |
| `com.miui.uireporter` | UI 界面事件与崩溃上报器 |
| `com.bsp.catchlog` | 底层与高通常驻抓 Log 服务 |
| `com.miui.bugreport` | 用户反馈与错误日志打包上报 |
| `com.android.devicediagnostics` | 系统设备后台诊断采集 |
| `com.xiaomi.mis` | 小米信息推广与拉取服务 |
| `com.miui.greenguard` | 绿色守护 / 儿童防沉迷与风控拦截（成人自用可限制） |

> **说明**：实测施加上述 6 项限制并执行 `am force-stop` 后，15 个包的后台运行与唤醒锁均立即生效为 `ignore`；系统共享 `uid=1000` 未受任何波及。其中 `com.miui.analytics` 偶会被系统框架按需唤起一个休眠进程，但其后台、唤醒锁、前台服务与通知均已被锁死。

---

## 7. 第四层：`settings` 开关与手机端 30 秒收尾

### 7.1 ADB 直接生效的系统级广告开关

实测以下 3 条 `settings put` 在 HyperOS 4.0 上无需额外权限即可直接生效：

```bash
# 关闭小米账号全局个性化广告开关（默认 ON -> OFF）
adb shell settings put global passport_ad_status OFF

# 关闭小米浏览器打开应用推荐（默认 1 -> 0）
adb shell settings put system com.android.browser.enable_app_chooser_recommend 0

# 确保诊断日志上传处于关闭状态
adb shell settings put secure upload_log_pref 0
```

### 7.2 手机端必须手点的官方开关（约 30 秒）

由于 HyperOS 4.0 将系统工具广告开关保护在 `com.miui.systemAdSolution.adSwitch` 签名级 Provider 内，ADB 无法直接改写；且 **HyperOS 4.0 的 `Settings` 已移除旧版 MIUI 的「授权与撤销（`msa`）」独立页面**，目前只需在手机上关闭以下两处官方广告开关即可：

1. **系统工具广告总开关（最重要）**
   - 快捷方法：直接对 **小爱同学** 说 **「关闭系统广告」**，点击弹出的卡片关闭总开关；
   - 手动路径：`设置 → 顶部小米账号 → 关于小米账号 → 系统广告`（`com.xiaomi.account/.settings.SystemAdActivity`）→ 关闭 **「系统工具广告」**。
2. **个性化广告服务（支持 ADB 一键直达）**
   - 直接用 ADB 唤起页面：
     ```bash
     adb shell am start -n com.android.settings/.ad.AdServiceSettings
     ```
   - 或手动进入：`设置` 顶部搜索 **「广告服务」** → 关闭 **「个性化广告推荐」**。
3. **高频自带 App 内部推荐开关（按需顺手关）**
   - **桌面文件夹**：打开文件夹 → 点顶部名称 → 关闭「猜你喜欢」；
   - **应用商店 / 手机管家 / 文件管理 / 天气 / 日历 / 主题壁纸 / 下载管理**：进入各自右上角「设置」→ 关闭「内容推荐 / 个性化服务 / 热榜推送」。

---

## 8. 旧清单实测核对：已移除包名与易误伤避坑

### 8.1 HyperOS 4.0 实机已不存在 / 已改名的旧包名

对照早期 HyperOS 1~3 清单，以下包在 Xiaomi 15 Pro（`OS4.0.5.0`）上**已不存在或已更名**，无需再写进脚本：

- `com.miui.hybrid.accessory`（已合并/移除）
- `com.android.music`（HyperOS 4 小米音乐包名为 `com.miui.player`）
- `cn.kuwo.player`（本机无预装）
- `com.miui.daemon`（HyperOS 4 已移除该包名）
- `com.xiaomi.security.onetrack`（HyperOS 4 已移除该包名）
- `com.xiaomi.xaee`（HyperOS 4 已移除该包名）

### 8.2 不建议盲目照搬的“易误伤组件”

| 包名 | 风险与保留理由 |
| :--- | :--- |
| `com.xiaomi.metoknlp` | **Wi-Fi / 基站网络辅助定位**，禁用后会导致高德/百度地图室内冷启动定位显著变慢或漂移 |
| `com.xiaomi.joyose` | 负责温控、游戏与系统调度云控，日常使用不建议动，免得出现异常发热或调度紊乱 |
| `com.miui.yellowpage` | 负责来电骚扰识别、快递/银行等企业号码标记，实用性大于干扰 |
| `com.android.adservices.api` | Android 原生 APEX 核心组件，不建议强行干预 |
| `com.miui.cloudservice` 等云服务四件套 | 使用小米云相册、联系人同步、查找设备时**切勿动** |
| `com.miui.personalassistant`（负一屏）与小爱全套 | 属于强个人习惯功能，平时使用负一屏卡片或小爱语音时请直接保留 |
| `com.android.browser` / 预装输入法 | **替换后再动！** 确认已安装第三方浏览器（如 Chrome/Edge）或第三方输入法并设为默认之前，不要提前卸掉 |

---

## 9. 一键执行与一键还原脚本（PowerShell / Bash）

以下脚本为**安全推荐方案**（保留高德地图、WPS 精简版、输入法、小米钱包、小爱同学与负一屏；仅清理推广、停用 5 个受保护自带娱乐包、用 `appops` 锁死 15 个纯广告与纯遥测系统组件，并关闭 3 个系统广告 `settings` 项）。

### 9.0 直接运行本仓库 `scripts/` 独立脚本（推荐）

本仓库已将完整脚本拆分为独立可执行文件，支持**预览模式**（`-DryRun` / `--dry-run`）、**多设备指定**（`-Serial` / `-s`）与**自动弹出「广告服务」页面**（`-OpenAdSettings` / `--open-ad-settings`）：

- **Windows（PowerShell 7+）**
  ```powershell
  # 先预览将要执行的命令（不实际修改手机）
  .\scripts\debloat-hyperos4.ps1 -DryRun

  # 正式执行并在手机上自动弹出「广告服务」设置页
  .\scripts\debloat-hyperos4.ps1 -OpenAdSettings

  # 一键还原（可额外加 -ReinstallRemoved 尝试恢复预装分区应用）
  .\scripts\restore-hyperos4.ps1
  ```
- **macOS / Linux / Git Bash**
  ```bash
  chmod +x scripts/*.sh

  # 先预览
  ./scripts/debloat-hyperos4.sh --dry-run

  # 正式执行并在手机上自动弹出「广告服务」设置页
  ./scripts/debloat-hyperos4.sh --open-ad-settings

  # 一键还原（可额外加 --reinstall-removed）
  ./scripts/restore-hyperos4.sh
  ```

如只需快速复制命令而不克隆仓库，也可直接参考下方内联脚本。

### 9.1 Windows PowerShell 7 一键执行脚本（内联版）

```powershell
# 若连接了多台设备，可设置 $dev = @("-s", "10.x.x.x:xxxxx")；单台设备留空即可
$dev = @()

# 1. 第一层：直接卸载商业推广预装（保留高德地图与 WPS 精简版）
$uninstallPkgs = @(
    "com.taobao.taobao", "com.xunmeng.pinduoduo", "com.eg.android.AlipayGphone",
    "com.dianping.v1", "com.sdu.didi.psnger", "ctrip.android.view", "com.Qunar",
    "com.ss.android.ugc.aweme", "com.smile.gifmaker", "tv.danmaku.bili",
    "com.qiyi.video", "com.youku.phone", "com.ximalaya.ting.android", "com.dragon.read",
    "com.xingin.xhs", "com.sina.weibo", "com.ss.android.article.news",
    "com.ss.android.auto", "com.baidu.searchbox", "com.UCMobile",
    "cn.wps.moffice_eng",
    "com.xiaomi.shop", "com.xiaomi.youpin", "com.xiaomi.vipaccount",
    "com.xiaomi.tinygame", "com.miui.player"
)
foreach ($p in $uninstallPkgs) {
    $r = & adb @dev shell pm uninstall $p 2>&1
    Write-Output "[UNINSTALL] $p -> $r"
}

# 2. 第二层：停用受保护的小米自带娱乐/推广组件
$disablePkgs = @(
    "com.mfashiongallery.emag", "com.miui.newhome", "com.xiaomi.gamecenter",
    "com.miui.video", "com.duokan.reader"
)
foreach ($p in $disablePkgs) {
    $r = & adb @dev shell pm disable-user --user 0 $p 2>&1
    Write-Output "[DISABLE]   $p -> $r"
}

# 3. 第三层：通过 appops 锁死 15 个系统分区纯广告与纯遥测组件
$lockPkgs = @(
    "com.miui.systemAdSolution", "com.miui.hybrid", "com.xiaomi.minigame",
    "com.xiaomi.gamecenter.sdk.service", "com.xiaomi.payment",
    "com.miui.analytics", "com.xiaomi.ugd", "com.xiaomi.aireco",
    "com.miui.misightservice", "com.miui.uireporter", "com.bsp.catchlog",
    "com.miui.bugreport", "com.android.devicediagnostics", "com.xiaomi.mis",
    "com.miui.greenguard"
)
$ops = @(
    "RUN_IN_BACKGROUND", "RUN_ANY_IN_BACKGROUND", "START_FOREGROUND",
    "WAKE_LOCK", "SYSTEM_ALERT_WINDOW", "POST_NOTIFICATION"
)
foreach ($p in $lockPkgs) {
    foreach ($op in $ops) {
        & adb @dev shell cmd appops set $p $op ignore | Out-Null
    }
    & adb @dev shell am force-stop $p | Out-Null
    Write-Output "[APPOPS]    $p -> locked (6 ops ignored + force-stopped)"
}

# 4. 第四层：关闭系统级广告 settings 开关
& adb @dev shell settings put global passport_ad_status OFF
& adb @dev shell settings put system com.android.browser.enable_app_chooser_recommend 0
& adb @dev shell settings put secure upload_log_pref 0
Write-Output "[SETTINGS]  passport_ad_status=OFF, browser_recommend=0, upload_log_pref=0"
```

### 9.2 macOS / Linux / Git Bash 一键执行脚本

```bash
#!/usr/bin/env bash
set -u

# 1. 第一层：直接卸载商业推广预装
for p in \
  com.taobao.taobao com.xunmeng.pinduoduo com.eg.android.AlipayGphone \
  com.dianping.v1 com.sdu.didi.psnger ctrip.android.view com.Qunar \
  com.ss.android.ugc.aweme com.smile.gifmaker tv.danmaku.bili \
  com.qiyi.video com.youku.phone com.ximalaya.ting.android com.dragon.read \
  com.xingin.xhs com.sina.weibo com.ss.android.article.news \
  com.ss.android.auto com.baidu.searchbox com.UCMobile \
  cn.wps.moffice_eng \
  com.xiaomi.shop com.xiaomi.youpin com.xiaomi.vipaccount \
  com.xiaomi.tinygame com.miui.player
do
  echo "[UNINSTALL] $p -> $(adb shell pm uninstall "$p" 2>&1)"
done

# 2. 第二层：停用受保护的小米自带娱乐/推广组件
for p in \
  com.mfashiongallery.emag com.miui.newhome com.xiaomi.gamecenter \
  com.miui.video com.duokan.reader
do
  echo "[DISABLE]   $p -> $(adb shell pm disable-user --user 0 "$p" 2>&1)"
done

# 3. 第三层：通过 appops 锁死 15 个系统分区纯广告与纯遥测组件
for p in \
  com.miui.systemAdSolution com.miui.hybrid com.xiaomi.minigame \
  com.xiaomi.gamecenter.sdk.service com.xiaomi.payment \
  com.miui.analytics com.xiaomi.ugd com.xiaomi.aireco \
  com.miui.misightservice com.miui.uireporter com.bsp.catchlog \
  com.miui.bugreport com.android.devicediagnostics com.xiaomi.mis \
  com.miui.greenguard
do
  for op in RUN_IN_BACKGROUND RUN_ANY_IN_BACKGROUND START_FOREGROUND WAKE_LOCK SYSTEM_ALERT_WINDOW POST_NOTIFICATION; do
    adb shell cmd appops set "$p" "$op" ignore
  done
  adb shell am force-stop "$p"
  echo "[APPOPS]    $p -> locked"
done

# 4. 第四层：关闭系统级广告 settings 开关
adb shell settings put global passport_ad_status OFF
adb shell settings put system com.android.browser.enable_app_chooser_recommend 0
adb shell settings put secure upload_log_pref 0
echo "[SETTINGS]  done"
```

### 9.3 一键还原脚本（恢复停用项 + 重置 `appops` + 还原开关）

```bash
#!/usr/bin/env bash
# 恢复第二层停用组件
for p in \
  com.mfashiongallery.emag com.miui.newhome com.xiaomi.gamecenter \
  com.miui.video com.duokan.reader
do
  adb shell pm enable --user 0 "$p"
done

# 恢复第三层 appops 权限限制
for p in \
  com.miui.systemAdSolution com.miui.hybrid com.xiaomi.minigame \
  com.xiaomi.gamecenter.sdk.service com.xiaomi.payment \
  com.miui.analytics com.xiaomi.ugd com.xiaomi.aireco \
  com.miui.misightservice com.miui.uireporter com.bsp.catchlog \
  com.miui.bugreport com.android.devicediagnostics com.xiaomi.mis \
  com.miui.greenguard
do
  adb shell cmd appops reset "$p"
done

# 恢复 settings 开关
adb shell settings put global passport_ad_status ON
adb shell settings put system com.android.browser.enable_app_chooser_recommend 1
```
