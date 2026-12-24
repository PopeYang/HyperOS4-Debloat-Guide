#!/usr/bin/env bash
# 小米 HyperOS 4.0（Android 17）一键还原脚本（macOS / Linux / Git Bash）

set -euo pipefail

SERIAL=""
DRY_RUN=0
REINSTALL_REMOVED=0

usage() {
  cat <<'EOF'
用法:
  ./scripts/restore-hyperos4.sh [选项]

选项:
  -s, --serial <SERIAL>   指定目标 ADB 设备
  --dry-run               仅预览将要执行的命令，不实际修改手机
  --reinstall-removed     额外尝试恢复第一层仍在预装分区的应用
  -h, --help              显示此帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--serial) SERIAL="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --reinstall-removed) REINSTALL_REMOVED=1; shift ;;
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
  echo "错误：未检测到可用 ADB 设备（当前状态：$STATE）。" >&2
  exit 1
fi

DISABLE_PKGS=(
  com.mfashiongallery.emag
  com.miui.newhome
  com.xiaomi.gamecenter
  com.miui.video
  com.duokan.reader
)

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

UNINSTALL_PKGS=(
  com.taobao.taobao com.xunmeng.pinduoduo com.eg.android.AlipayGphone
  com.dianping.v1 com.sdu.didi.psnger ctrip.android.view com.Qunar
  com.ss.android.ugc.aweme com.smile.gifmaker tv.danmaku.bili
  com.qiyi.video com.youku.phone com.ximalaya.ting.android com.dragon.read
  com.xingin.xhs com.sina.weibo com.ss.android.article.news
  com.ss.android.auto com.baidu.searchbox com.UCMobile
  cn.wps.moffice_eng
  com.xiaomi.shop com.xiaomi.youpin com.xiaomi.vipaccount
  com.xiaomi.tinygame com.miui.player
)

echo "=== 恢复第二层已停用组件 ==="
for p in "${DISABLE_PKGS[@]}"; do
  res="$(adb_shell pm enable --user 0 "$p" | tr -d '\r')"
  printf "[ENABLE]    %-38s -> %s\n" "$p" "$res"
done

echo ""
echo "=== 重置第三层 appops 权限限制 ==="
for p in "${LOCK_PKGS[@]}"; do
  adb_shell cmd appops reset "$p" >/dev/null
  printf "[RESET]     %-38s -> appops 已重置\n" "$p"
done

echo ""
echo "=== 恢复第四层 settings 开关 ==="
adb_shell settings put global passport_ad_status ON >/dev/null
adb_shell settings put system com.android.browser.enable_app_chooser_recommend 1 >/dev/null
echo "[SETTINGS]  passport_ad_status=ON, browser_recommend=1"

if [[ "$REINSTALL_REMOVED" -eq 1 ]]; then
  echo ""
  echo "=== 尝试恢复第一层已卸载的预装应用 ==="
  for p in "${UNINSTALL_PKGS[@]}"; do
    res="$(adb_shell cmd package install-existing --user 0 "$p" | tr -d '\r')"
    printf "[REINSTALL] %-38s -> %s\n" "$p" "$res"
  done
fi

echo ""
echo "还原完成！"
