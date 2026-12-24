#!/usr/bin/env bash
# 小米 HyperOS 4.0（Android 17）非 Root ADB 分层精简、去广告与遥测限制脚本
# 适用环境：macOS / Linux / Git Bash
# 保留：高德地图、WPS 小米定制精简版、输入法、小米钱包、小爱同学与负一屏

set -euo pipefail

SERIAL=""
DRY_RUN=0
SKIP_UNINSTALL=0
SKIP_DISABLE=0
SKIP_APPOPS=0
SKIP_SETTINGS=0
OPEN_AD_SETTINGS=0

usage() {
  cat <<'EOF'
用法:
  ./scripts/debloat-hyperos4.sh [选项]

选项:
  -s, --serial <SERIAL>   指定目标 ADB 设备（多设备连接时使用，如 10.33.69.105:37845）
  --dry-run               仅预览将要执行的命令，不实际修改手机
  --skip-uninstall        跳过第一层（第三方商业预装卸载）
  --skip-disable          跳过第二层（受保护小米自带娱乐组件停用）
  --skip-appops           跳过第三层（系统分区广告/遥测 appops 禁闭）
  --skip-settings         跳过第四层（settings 广告开关）
  --open-ad-settings      执行完成后在手机上自动弹出「广告服务」设置页
  -h, --help              显示此帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--serial) SERIAL="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --skip-uninstall) SKIP_UNINSTALL=1; shift ;;
    --skip-disable) SKIP_DISABLE=1; shift ;;
    --skip-appops) SKIP_APPOPS=1; shift ;;
    --skip-settings) SKIP_SETTINGS=1; shift ;;
    --open-ad-settings) OPEN_AD_SETTINGS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1" >&2; usage; exit 1 ;;
  esac
done

if ! command -v adb >/dev/null 2>&1; then
  echo "错误：未找到 adb 命令，请先安装 Android Platform-Tools 并加入 PATH。" >&2
  exit 1
fi

ADB_ARGS=()
[[ -n "$SERIAL" ]] && ADB_ARGS=(-s "$SERIAL")

adb_shell() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] adb ${ADB_ARGS[*]:-} shell $*"
    return 0
  fi
  adb "${ADB_ARGS[@]}" shell "$@" 2>&1 || true
}

STATE="$(adb "${ADB_ARGS[@]}" get-state 2>&1 || true)"
if [[ "$STATE" != "device" ]]; then
  echo "错误：未检测到可用 ADB 设备（当前状态：$STATE）。请确认调试已连接或用 -s 指定设备。" >&2
  exit 1
fi

MODEL="$(adb "${ADB_ARGS[@]}" shell getprop ro.product.marketname 2>/dev/null | tr -d '\r')"
OS_VER="$(adb "${ADB_ARGS[@]}" shell getprop ro.build.version.incremental 2>/dev/null | tr -d '\r')"
echo "已连接设备: ${MODEL} (${OS_VER})$([[ "$DRY_RUN" -eq 1 ]] && echo ' [预览模式]')"

# 第一层：可直接卸载的商业预装与小米推广（保留高德地图与 WPS 精简版）
UNINSTALL_PKGS=(
  com.taobao.taobao
  com.xunmeng.pinduoduo
  com.eg.android.AlipayGphone
  com.dianping.v1
  com.sdu.didi.psnger
  ctrip.android.view
  com.Qunar
  com.ss.android.ugc.aweme
  com.smile.gifmaker
  tv.danmaku.bili
  com.qiyi.video
  com.youku.phone
  com.ximalaya.ting.android
  com.dragon.read
  com.xingin.xhs
  com.sina.weibo
  com.ss.android.article.news
  com.ss.android.auto
  com.baidu.searchbox
  com.UCMobile
  cn.wps.moffice_eng
  com.xiaomi.shop
  com.xiaomi.youpin
  com.xiaomi.vipaccount
  com.xiaomi.tinygame
  com.miui.player
)

# 第二层：受保护的小米自带娱乐/推广组件
DISABLE_PKGS=(
  com.mfashiongallery.emag
  com.miui.newhome
  com.xiaomi.gamecenter
  com.miui.video
  com.duokan.reader
)

# 第三层：系统分区纯广告与纯遥测组件（仅使用包级别 appops，严禁对 uid=1000 使用 --uid）
LOCK_PKGS=(
  com.miui.systemAdSolution
  com.miui.hybrid
  com.xiaomi.minigame
  com.xiaomi.gamecenter.sdk.service
  com.xiaomi.payment
  com.miui.analytics
  com.xiaomi.ugd
  com.xiaomi.aireco
  com.miui.misightservice
  com.miui.uireporter
  com.bsp.catchlog
  com.miui.bugreport
  com.android.devicediagnostics
  com.xiaomi.mis
  com.miui.greenguard
)

APP_OPS=(
  RUN_IN_BACKGROUND
  RUN_ANY_IN_BACKGROUND
  START_FOREGROUND
  WAKE_LOCK
  SYSTEM_ALERT_WINDOW
  POST_NOTIFICATION
)

if [[ "$SKIP_UNINSTALL" -eq 0 ]]; then
  echo ""
  echo "=== 第一层：卸载商业推广与预装应用 ==="
  for p in "${UNINSTALL_PKGS[@]}"; do
    res="$(adb_shell pm uninstall "$p" | tr -d '\r')"
    printf "[UNINSTALL] %-38s -> %s\n" "$p" "$res"
  done
fi

if [[ "$SKIP_DISABLE" -eq 0 ]]; then
  echo ""
  echo "=== 第二层：停用受保护的小米自带娱乐/画报组件 ==="
  for p in "${DISABLE_PKGS[@]}"; do
    res="$(adb_shell pm disable-user --user 0 "$p" | tr -d '\r')"
    printf "[DISABLE]   %-38s -> %s\n" "$p" "$res"
  done
fi

if [[ "$SKIP_APPOPS" -eq 0 ]]; then
  echo ""
  echo "=== 第三层：通过 appops 锁死系统分区广告与遥测组件 ==="
  for p in "${LOCK_PKGS[@]}"; do
    for op in "${APP_OPS[@]}"; do
      adb_shell cmd appops set "$p" "$op" ignore >/dev/null
    done
    adb_shell am force-stop "$p" >/dev/null
    printf "[APPOPS]    %-38s -> 6 项权限已设 ignore 并强停\n" "$p"
  done
fi

if [[ "$SKIP_SETTINGS" -eq 0 ]]; then
  echo ""
  echo "=== 第四层：关闭系统级广告 settings 开关 ==="
  adb_shell settings put global passport_ad_status OFF >/dev/null
  adb_shell settings put system com.android.browser.enable_app_chooser_recommend 0 >/dev/null
  adb_shell settings put secure upload_log_pref 0 >/dev/null
  echo "[SETTINGS]  passport_ad_status=OFF, browser_recommend=0, upload_log_pref=0"
fi

if [[ "$OPEN_AD_SETTINGS" -eq 1 ]]; then
  echo ""
  echo "=== 在手机上弹出「广告服务」设置页 ==="
  adb_shell am start -n com.android.settings/.ad.AdServiceSettings >/dev/null
fi

echo ""
echo "全部完成！最后别忘了在手机端补关 2 处官方开关："
echo "  1. 对小爱同学说「关闭系统广告」→ 关闭「系统工具广告」"
echo "  2. 设置搜「广告服务」→ 关闭「个性化广告推荐」（或加 --open-ad-settings 自动弹出）"
echo "  3. 日常使用前记得在开发者选项中关闭无线调试 / USB 调试"
