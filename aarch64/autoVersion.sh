#!/bin/bash
#=============================================================================
# autoVersion.sh —— 把 LEDE 源码里的版本号写进 openwrt_packit 打包用的 whoami
#
# 2026-10-16 改造：原来把仓库绝对路径写死成
#   /home/runner/work/Actions-OpenWrt/Actions-OpenWrt/scripts/whoami
# 仓库改名或换 runner 路径就会失效，现在改为优先使用 GITHUB_WORKSPACE。
#=============================================================================

WS="${GITHUB_WORKSPACE:-}"
if [ -z "$WS" ]; then
    # 不在 Actions 里跑时，用本脚本往上两级推算仓库根
    WS="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fi

# 2026-12-10 改造：
#   原来在打包工作流里完整克隆 LEDE 源码并读 zzz-default-settings，但该文件只存模板
#   占位符（R@BUILD_DATE@），脚本遇到 '@' 就会跳过，导致 whoami 长期停留在旧版本号。
#   现在改为三级读取真实版本号，打包阶段无需克隆源码树：
#     1) 优先读取 Build2512-* 编译产物携带的 version.info（OPENWRT_VER=）；
#     2) 若为尚未包含 version.info 的旧版 rootfs 产物，直接从 *rootfs.tar.gz 内流式
#        读取 etc/openwrt_release 的 DISTRIB_REVISION；
#     3) 最后兜底才尝试读取本地 openwrt/ 源码树。
OpVersion=""
PACKIT_DIR="/opt/openwrt_packit"
[ -f "./version.info" ] && PACKIT_DIR="."

if [ -f "$PACKIT_DIR/version.info" ]; then
    OpVersion="$(grep -m1 '^OPENWRT_VER=' "$PACKIT_DIR/version.info" 2>/dev/null | cut -d= -f2- | tr -d '\r')"
    [ -n "$OpVersion" ] && echo "版本号来源: $PACKIT_DIR/version.info"
fi

if [ -z "$OpVersion" ]; then
    ROOTFS_TGZ="$(ls "$PACKIT_DIR"/*rootfs.tar.gz 2>/dev/null | head -n 1)"
    if [ -n "$ROOTFS_TGZ" ] && [ -f "$ROOTFS_TGZ" ]; then
        REL_TXT=""
        REL_TXT="$(tar -xOzf "$ROOTFS_TGZ" ./etc/openwrt_release 2>/dev/null || tar -xOzf "$ROOTFS_TGZ" etc/openwrt_release 2>/dev/null || true)"
        if [ -n "$REL_TXT" ]; then
            OpVersion="$(printf '%s\n' "$REL_TXT" | grep -Po "DISTRIB_REVISION='\K[^']*" 2>/dev/null | head -n 1)"
            [ -n "$OpVersion" ] && echo "版本号来源: $ROOTFS_TGZ (etc/openwrt_release)"
        fi
    fi
fi

if [ -z "$OpVersion" ]; then
    SRC_CONFIG="$WS/openwrt/package/lean/default-settings/files/zzz-default-settings"
    [ -f "$SRC_CONFIG" ] || SRC_CONFIG="/workdir/openwrt/package/lean/default-settings/files/zzz-default-settings"
    if [ -f "$SRC_CONFIG" ]; then
        OpVersion=$(grep -Po "DISTRIB_REVISION=\'\K[^\']*" "$SRC_CONFIG" 2>/dev/null)
        [ -n "$OpVersion" ] && echo "版本号来源: $SRC_CONFIG"
    fi
fi

echo "版本号: $OpVersion"
echo "仓库根: $WS"

if [ -z "$OpVersion" ]; then
    echo "!! 未能读取到有效版本号，保留 whoami 原值"
    exit 0
fi

# 源码里的 zzz-default-settings 保存的是模板值（R@BUILD_DATE@ 这类占位符），
# 真实版本号由构建过程替换后写进 /etc/openwrt_release。
# 读到占位符时保持 whoami 原值，避免镜像里出现 R@BUILD_DATE@。
case "$OpVersion" in
    *@*)
        echo "!! 读到的是模板占位符（$OpVersion），不是真实版本号，保留 whoami 原值"
        exit 0
        ;;
esac

if [ -f "$WS/scripts/whoami" ]; then
    sed -i "s/OPENWRT_VER=.*/OPENWRT_VER=\"$OpVersion\"/" "$WS/scripts/whoami"
    echo "已更新 $WS/scripts/whoami"
else
    echo "!! 找不到 $WS/scripts/whoami"
fi
