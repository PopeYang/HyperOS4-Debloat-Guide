<#
.SYNOPSIS
    小米 HyperOS 4.0（Android 17）非 Root ADB 分层精简、去广告与遥测限制脚本（PowerShell 7+）

.DESCRIPTION
    采用 HyperOS 4.0 实测验证的四层安全策略（保留高德地图、WPS 小米定制精简版、输入法、小米钱包、小爱同学与负一屏）：
      1. 第一层：pm uninstall 彻底卸载商业推广与小米商城类预装（26 个）
      2. 第二层：pm disable-user --user 0 停用受保护的小米自带娱乐/画报组件（5 个）
      3. 第三层：cmd appops 6 项禁闭 + am force-stop 锁死系统分区纯广告与纯遥测组件（15 个）
      4. 第四层：settings put 关闭系统级广告与推荐开关（3 项）

.EXAMPLE
    .\scripts\debloat-hyperos4.ps1
    .\scripts\debloat-hyperos4.ps1 -Serial 10.33.69.105:37845 -DryRun
    .\scripts\debloat-hyperos4.ps1 -OpenAdSettings
#>
[CmdletBinding()]
param(
    [string]$Serial = "",
    [switch]$DryRun,
    [switch]$SkipUninstall,
    [switch]$SkipDisable,
    [switch]$SkipAppOps,
    [switch]$SkipSettings,
    [switch]$OpenAdSettings
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Error "未找到 adb 命令，请先安装 Android Platform-Tools 并加入 PATH。"
    exit 1
}

$adbArgs = @()
if ($Serial) {
    $adbArgs = @("-s", $Serial)
}

function Invoke-AdbShell {
    param([string[]]$Cmd)
    if ($DryRun) {
        Write-Host "[DRY-RUN] adb $($adbArgs -join ' ') shell $($Cmd -join ' ')" -ForegroundColor DarkGray
        return "DRY-RUN"
    }
    return (& adb @adbArgs shell @Cmd 2>&1 | Out-String).Trim()
}

# 检查设备连接
$state = (& adb @adbArgs get-state 2>&1 | Out-String).Trim()
if ($state -ne "device") {
    Write-Error "未检测到可用 ADB 设备（当前状态：$state）。请确认 USB/无线调试已连接，或在多设备时通过 -Serial 指定。"
    exit 1
}
$model = (& adb @adbArgs shell getprop ro.product.marketname 2>$null | Out-String).Trim()
$osVer = (& adb @adbArgs shell getprop ro.build.version.incremental 2>$null | Out-String).Trim()
Write-Host "已连接设备: $model ($osVer) $(if ($DryRun) { '[预览模式 DryRun]' })" -ForegroundColor Cyan

# 第一层：可直接卸载的商业预装与小米推广（保留高德地图 com.autonavi.minimap 与 WPS 精简版）
$uninstallPkgs = @(
    # 购物 / 支付 / 出行
    "com.taobao.taobao"
    "com.xunmeng.pinduoduo"
    "com.eg.android.AlipayGphone"
    "com.dianping.v1"
    "com.sdu.didi.psnger"
    "ctrip.android.view"
    "com.Qunar"
    # 视频 / 音频 / 阅读
    "com.ss.android.ugc.aweme"
    "com.smile.gifmaker"
    "tv.danmaku.bili"
    "com.qiyi.video"
    "com.youku.phone"
    "com.ximalaya.ting.android"
    "com.dragon.read"
    # 社交 / 资讯 / 浏览器
    "com.xingin.xhs"
    "com.sina.weibo"
    "com.ss.android.article.news"
    "com.ss.android.auto"
    "com.baidu.searchbox"
    "com.UCMobile"
    # 办公（卸载完整版 WPS，保留小米定制精简版 cn.wps.moffice_eng.xiaomi.lite）
    "cn.wps.moffice_eng"
    # 小米自家推广 / 商城 / 娱乐
    "com.xiaomi.shop"
    "com.xiaomi.youpin"
    "com.xiaomi.vipaccount"
    "com.xiaomi.tinygame"
    "com.miui.player"
)

# 第二层：受保护的小米自带娱乐/推广组件（pm uninstall 报 -1000，改用 disable-user）
$disablePkgs = @(
    "com.mfashiongallery.emag"
    "com.miui.newhome"
    "com.xiaomi.gamecenter"
    "com.miui.video"
    "com.duokan.reader"
)

# 第三层：系统分区纯广告与纯遥测组件（仅使用包级别 appops，严禁对 uid=1000 使用 --uid）
$lockPkgs = @(
    # 广告与轻应用推广（5 个）
    "com.miui.systemAdSolution"
    "com.miui.hybrid"
    "com.xiaomi.minigame"
    "com.xiaomi.gamecenter.sdk.service"
    "com.xiaomi.payment"
    # 纯遥测 / 埋点 / 日志上报（10 个）
    "com.miui.analytics"
    "com.xiaomi.ugd"
    "com.xiaomi.aireco"
    "com.miui.misightservice"
    "com.miui.uireporter"
    "com.bsp.catchlog"
    "com.miui.bugreport"
    "com.android.devicediagnostics"
    "com.xiaomi.mis"
    "com.miui.greenguard"
)

$appOps = @(
    "RUN_IN_BACKGROUND"
    "RUN_ANY_IN_BACKGROUND"
    "START_FOREGROUND"
    "WAKE_LOCK"
    "SYSTEM_ALERT_WINDOW"
    "POST_NOTIFICATION"
)

if (-not $SkipUninstall) {
    Write-Host "`n=== 第一层：卸载商业推广与预装应用 ===" -ForegroundColor Yellow
    foreach ($p in $uninstallPkgs) {
        $r = Invoke-AdbShell @("pm", "uninstall", $p)
        Write-Host ("[UNINSTALL] {0,-38} -> {1}" -f $p, $r)
    }
}

if (-not $SkipDisable) {
    Write-Host "`n=== 第二层：停用受保护的小米自带娱乐/画报组件 ===" -ForegroundColor Yellow
    foreach ($p in $disablePkgs) {
        $r = Invoke-AdbShell @("pm", "disable-user", "--user", "0", $p)
        Write-Host ("[DISABLE]   {0,-38} -> {1}" -f $p, $r)
    }
}

if (-not $SkipAppOps) {
    Write-Host "`n=== 第三层：通过 appops 锁死系统分区广告与遥测组件 ===" -ForegroundColor Yellow
    foreach ($p in $lockPkgs) {
        foreach ($op in $appOps) {
            Invoke-AdbShell @("cmd", "appops", "set", $p, $op, "ignore") | Out-Null
        }
        Invoke-AdbShell @("am", "force-stop", $p) | Out-Null
        Write-Host ("[APPOPS]    {0,-38} -> 6 项权限已设 ignore 并强停" -f $p)
    }
}

if (-not $SkipSettings) {
    Write-Host "`n=== 第四层：关闭系统级广告 settings 开关 ===" -ForegroundColor Yellow
    Invoke-AdbShell @("settings", "put", "global", "passport_ad_status", "OFF") | Out-Null
    Invoke-AdbShell @("settings", "put", "system", "com.android.browser.enable_app_chooser_recommend", "0") | Out-Null
    Invoke-AdbShell @("settings", "put", "secure", "upload_log_pref", "0") | Out-Null
    Write-Host "[SETTINGS]  passport_ad_status=OFF, browser_recommend=0, upload_log_pref=0"
}

if ($OpenAdSettings) {
    Write-Host "`n=== 在手机上弹出「广告服务」设置页 ===" -ForegroundColor Cyan
    Invoke-AdbShell @("am", "start", "-n", "com.android.settings/.ad.AdServiceSettings") | Out-Null
}

Write-Host "`n全部完成！最后别忘了在手机端补关 2 处官方开关：" -ForegroundColor Green
Write-Host "  1. 对小爱同学说「关闭系统广告」→ 关闭「系统工具广告」"
Write-Host "  2. 设置搜「广告服务」→ 关闭「个性化广告推荐」（或加 -OpenAdSettings 自动弹出）"
Write-Host "  3. 日常使用前记得在开发者选项中关闭无线调试 / USB 调试"
