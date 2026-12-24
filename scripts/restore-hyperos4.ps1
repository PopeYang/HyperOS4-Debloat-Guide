<#
.SYNOPSIS
    小米 HyperOS 4.0（Android 17）一键还原脚本（PowerShell 7+）

.DESCRIPTION
    无损还原 scripts/debloat-hyperos4.ps1 所做的全部操作：
      - 重新启用第二层已停用的小米自带应用（pm enable --user 0）
      - 重置第三层 15 个系统组件的 appops 权限（cmd appops reset）
      - 还原第四层 settings 广告开关
      - 可选传 -ReinstallRemoved 尝试恢复第一层仍在预装分区的应用

.EXAMPLE
    .\scripts\restore-hyperos4.ps1
    .\scripts\restore-hyperos4.ps1 -Serial 10.33.69.105:37845 -ReinstallRemoved
#>
[CmdletBinding()]
param(
    [string]$Serial = "",
    [switch]$DryRun,
    [switch]$ReinstallRemoved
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

$state = (& adb @adbArgs get-state 2>&1 | Out-String).Trim()
if ($state -ne "device") {
    Write-Error "未检测到可用 ADB 设备（当前状态：$state）。"
    exit 1
}

$disablePkgs = @(
    "com.mfashiongallery.emag"
    "com.miui.newhome"
    "com.xiaomi.gamecenter"
    "com.miui.video"
    "com.duokan.reader"
)

$lockPkgs = @(
    "com.miui.systemAdSolution"
    "com.miui.hybrid"
    "com.xiaomi.minigame"
    "com.xiaomi.gamecenter.sdk.service"
    "com.xiaomi.payment"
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

Write-Host "=== 恢复第二层已停用组件 ===" -ForegroundColor Yellow
foreach ($p in $disablePkgs) {
    $r = Invoke-AdbShell @("pm", "enable", "--user", "0", $p)
    Write-Host ("[ENABLE]    {0,-38} -> {1}" -f $p, $r)
}

Write-Host "`n=== 重置第三层 appops 权限限制 ===" -ForegroundColor Yellow
foreach ($p in $lockPkgs) {
    Invoke-AdbShell @("cmd", "appops", "reset", $p) | Out-Null
    Write-Host ("[RESET]     {0,-38} -> appops 已重置" -f $p)
}

Write-Host "`n=== 恢复第四层 settings 开关 ===" -ForegroundColor Yellow
Invoke-AdbShell @("settings", "put", "global", "passport_ad_status", "ON") | Out-Null
Invoke-AdbShell @("settings", "put", "system", "com.android.browser.enable_app_chooser_recommend", "1") | Out-Null
Write-Host "[SETTINGS]  passport_ad_status=ON, browser_recommend=1"

if ($ReinstallRemoved) {
    Write-Host "`n=== 尝试恢复第一层已卸载的预装应用 ===" -ForegroundColor Yellow
    foreach ($p in $uninstallPkgs) {
        $r = Invoke-AdbShell @("cmd", "package", "install-existing", "--user", "0", $p)
        Write-Host ("[REINSTALL] {0,-38} -> {1}" -f $p, $r)
    }
}

Write-Host "`n还原完成！" -ForegroundColor Green
