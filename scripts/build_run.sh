#!/bin/sh
# ============================================================================
# 构建 OpenWrt / iStoreOS 自解压 .run 安装包
# 用法: sh scripts/build_run.sh [output_dir]
# ============================================================================
set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PKG_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
OUT_DIR="${1:-$PKG_DIR/dist}"
case "$OUT_DIR" in
	/*) ;;
	*) OUT_DIR="$PKG_DIR/$OUT_DIR" ;;
esac
mkdir -p "$OUT_DIR"

PKG_NAME="luci-app-deepseek-harness"
PKG_VERSION=$(tr -d '[:space:]' < "$PKG_DIR/VERSION" 2>/dev/null || echo "1.0.0")

STAGING=$(mktemp -d)
trap "rm -rf '$STAGING'" EXIT

PAYLOAD="$STAGING/payload"
mkdir -p \
	"$PAYLOAD/etc/config" \
	"$PAYLOAD/etc/uci-defaults" \
	"$PAYLOAD/etc/init.d" \
	"$PAYLOAD/etc/profile.d" \
	"$PAYLOAD/usr/bin" \
	"$PAYLOAD/usr/libexec" \
	"$PAYLOAD/usr/lib/lua/luci/controller" \
	"$PAYLOAD/usr/lib/lua/deepseek_harness" \
	"$PAYLOAD/usr/lib/lua/luci/model/cbi/deepseek-harness" \
	"$PAYLOAD/usr/lib/lua/luci/view/deepseek-harness" \
	"$PAYLOAD/usr/share/rpcd/acl.d" \
	"$PAYLOAD/usr/share/deepseek-harness"

cp "$PKG_DIR/root/etc/config/deepseek-harness" "$PAYLOAD/etc/config/deepseek-harness.default"
cp "$PKG_DIR/root/etc/uci-defaults/99-deepseek-harness" "$PAYLOAD/etc/uci-defaults/"
cp "$PKG_DIR/root/etc/init.d/deepseek-harness" "$PAYLOAD/etc/init.d/"
cp "$PKG_DIR/root/etc/profile.d/deepseek-harness.sh" "$PAYLOAD/etc/profile.d/"
cp "$PKG_DIR/root/usr/bin/dsh-env" "$PAYLOAD/usr/bin/"
cp "$PKG_DIR/root/usr/libexec/"*.sh "$PAYLOAD/usr/libexec/"
cp "$PKG_DIR/luasrc/controller/deepseek-harness.lua" "$PAYLOAD/usr/lib/lua/luci/controller/"
cp "$PKG_DIR/luasrc/deepseek_harness/"*.lua "$PAYLOAD/usr/lib/lua/deepseek_harness/"
cp "$PKG_DIR/luasrc/model/cbi/deepseek-harness/"*.lua "$PAYLOAD/usr/lib/lua/luci/model/cbi/deepseek-harness/"
cp "$PKG_DIR/luasrc/view/deepseek-harness/"*.htm "$PAYLOAD/usr/lib/lua/luci/view/deepseek-harness/"
cp "$PKG_DIR/root/usr/share/rpcd/acl.d/luci-app-deepseek-harness.json" "$PAYLOAD/usr/share/rpcd/acl.d/"
cp "$PKG_DIR/VERSION" "$PAYLOAD/usr/share/deepseek-harness/VERSION"

chmod 755 \
	"$PAYLOAD/etc/uci-defaults/99-deepseek-harness" \
	"$PAYLOAD/etc/init.d/deepseek-harness" \
	"$PAYLOAD/usr/bin/dsh-env" \
	"$PAYLOAD/usr/libexec/"*.sh

(cd "$PAYLOAD" && tar --owner=0 --group=0 --numeric-owner -czf "$STAGING/payload.tar.gz" .)

FILE_LIST=$(cd "$PAYLOAD" && find . -type f | sed 's|^\.|/|; s|\.default$||' | sort)

RUN_FILE="$OUT_DIR/${PKG_NAME}_${PKG_VERSION}.run"
cat > "$RUN_FILE" << 'INSTALLER_EOF'
#!/bin/sh
# luci-app-deepseek-harness OpenWrt / iStoreOS 自解压安装器
set -e

echo "================================================================"
echo "  luci-app-deepseek-harness — DeepSeek Harness LuCI 插件安装器"
echo "================================================================"

if [ ! -f /etc/openwrt_release ]; then
	echo "错误: 此安装包仅适用于 OpenWrt / iStoreOS / ImmortalWrt 系统"
	exit 1
fi

ARCH=$(uname -m)
case "$ARCH" in
	aarch64|arm64|x86_64|amd64) ;;
	*) echo "错误: 不支持的架构 $ARCH (仅支持 aarch64/x86_64)"; exit 1 ;;
esac

if command -v opkg >/dev/null 2>&1; then
	for dep in luci-compat luci-base curl openssl-util tar libstdcpp6; do
		if ! opkg list-installed 2>/dev/null | grep -q "^${dep} "; then
			echo "缺少依赖 ${dep}，尝试自动安装..."
			opkg update >/dev/null 2>&1 || true
			opkg install "$dep" 2>/dev/null || echo "  [!] 安装 ${dep} 失败，请稍后手动安装"
		fi
	done
fi

echo "正在解压安装插件文件..."
ARCHIVE_LINE=$(awk '/^__ARCHIVE_BELOW__$/ {print NR + 1; exit 0;}' "$0")
tail -n +"$ARCHIVE_LINE" "$0" | tar -xzf - -C /

if [ -f /etc/config/deepseek-harness ] && [ -f /etc/config/deepseek-harness.default ]; then
	rm -f /etc/config/deepseek-harness.default
elif [ -f /etc/config/deepseek-harness.default ]; then
	mv /etc/config/deepseek-harness.default /etc/config/deepseek-harness
fi

if [ -f /etc/uci-defaults/99-deepseek-harness ]; then
	( . /etc/uci-defaults/99-deepseek-harness ) && rm -f /etc/uci-defaults/99-deepseek-harness
fi

if [ -d /usr/lib/opkg/info ] && [ -f /usr/lib/opkg/status ]; then
	PKG="luci-app-deepseek-harness"
	PKG_VER="__PKG_VERSION__-1"
	INSTALL_TIME=$(date +%s)
	cat > "/usr/lib/opkg/info/${PKG}.control" << CTLEOF
Package: ${PKG}
Version: ${PKG_VER}
Depends: luci-compat, luci-base, curl, openssl-util, tar, libstdcpp6
Section: luci
Architecture: all
Description: DeepSeek Harness (dsh) AI Agent LuCI 管理插件
CTLEOF
	cat > "/usr/lib/opkg/info/${PKG}.list" << 'LISTEOF'
__FILE_LIST__
LISTEOF
	awk -v pkg="$PKG" '
		BEGIN { skip=0 }
		/^Package:/ { skip=($2==pkg) }
		/^$/ { if (skip) { skip=0; next } }
		!skip { print }
	' /usr/lib/opkg/status > /usr/lib/opkg/status.tmp
	mv /usr/lib/opkg/status.tmp /usr/lib/opkg/status
	cat >> /usr/lib/opkg/status << STEOF

Package: ${PKG}
Version: ${PKG_VER}
Depends: luci-compat, luci-base, curl, openssl-util, tar, libstdcpp6
Status: install user installed
Architecture: all
Conffiles:
 /etc/config/deepseek-harness 0
Installed-Time: ${INSTALL_TIME}
STEOF
fi

rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true

echo ""
echo "✅ luci-app-deepseek-harness 安装完成！"
echo "后续步骤:"
echo "  1. 打开 LuCI → 服务 → DeepSeek Harness，点击「📦 安装运行环境」（默认安装到 /opt/deepseek-harness）"
echo "  2. 或在 SSH 直接执行: dsh-env setup"
exit 0
__ARCHIVE_BELOW__
INSTALLER_EOF

# 替换占位符并追加 payload
python3 - "$RUN_FILE" "$PKG_VERSION" "$FILE_LIST" "$STAGING/payload.tar.gz" << 'PYEOF'
import sys
run_file, ver, flist, payload_tgz = sys.argv[1:5]
with open(run_file, "rb") as f:
    text = f.read().decode("utf-8")
text = text.replace("__PKG_VERSION__", ver).replace("__FILE_LIST__", flist)
with open(payload_tgz, "rb") as f:
    payload = f.read()
with open(run_file, "wb") as f:
    f.write(text.encode("utf-8") + payload)
PYEOF

chmod 755 "$RUN_FILE"
echo "构建完成: $RUN_FILE"
