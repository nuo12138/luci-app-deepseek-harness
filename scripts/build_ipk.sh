#!/bin/sh
# ============================================================================
# 本地构建 .ipk 安装包 (无需 OpenWrt SDK)
# 用法: sh scripts/build_ipk.sh [output_dir]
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
PKG_RELEASE="1"

STAGING=$(mktemp -d)
trap "rm -rf '$STAGING'" EXIT

DATA_DIR="$STAGING/data"
mkdir -p \
	"$DATA_DIR/etc/config" \
	"$DATA_DIR/etc/uci-defaults" \
	"$DATA_DIR/etc/init.d" \
	"$DATA_DIR/etc/profile.d" \
	"$DATA_DIR/usr/bin" \
	"$DATA_DIR/usr/libexec" \
	"$DATA_DIR/usr/lib/lua/luci/controller" \
	"$DATA_DIR/usr/lib/lua/deepseek_harness" \
	"$DATA_DIR/usr/lib/lua/luci/model/cbi/deepseek-harness" \
	"$DATA_DIR/usr/lib/lua/luci/view/deepseek-harness" \
	"$DATA_DIR/usr/share/rpcd/acl.d" \
	"$DATA_DIR/usr/share/deepseek-harness"

cp "$PKG_DIR/root/etc/config/deepseek-harness" "$DATA_DIR/etc/config/"
cp "$PKG_DIR/root/etc/uci-defaults/99-deepseek-harness" "$DATA_DIR/etc/uci-defaults/"
cp "$PKG_DIR/root/etc/init.d/deepseek-harness" "$DATA_DIR/etc/init.d/"
cp "$PKG_DIR/root/etc/profile.d/deepseek-harness.sh" "$DATA_DIR/etc/profile.d/"
cp "$PKG_DIR/root/usr/bin/dsh-env" "$DATA_DIR/usr/bin/"
cp "$PKG_DIR/root/usr/libexec/"*.sh "$DATA_DIR/usr/libexec/"
cp "$PKG_DIR/luasrc/controller/deepseek-harness.lua" "$DATA_DIR/usr/lib/lua/luci/controller/"
cp "$PKG_DIR/luasrc/deepseek_harness/"*.lua "$DATA_DIR/usr/lib/lua/deepseek_harness/"
cp "$PKG_DIR/luasrc/model/cbi/deepseek-harness/"*.lua "$DATA_DIR/usr/lib/lua/luci/model/cbi/deepseek-harness/"
cp "$PKG_DIR/luasrc/view/deepseek-harness/"*.htm "$DATA_DIR/usr/lib/lua/luci/view/deepseek-harness/"
cp "$PKG_DIR/root/usr/share/rpcd/acl.d/luci-app-deepseek-harness.json" "$DATA_DIR/usr/share/rpcd/acl.d/"
cp "$PKG_DIR/VERSION" "$DATA_DIR/usr/share/deepseek-harness/VERSION"

chmod 755 \
	"$DATA_DIR/etc/uci-defaults/99-deepseek-harness" \
	"$DATA_DIR/etc/init.d/deepseek-harness" \
	"$DATA_DIR/usr/bin/dsh-env" \
	"$DATA_DIR/usr/libexec/"*.sh

INSTALLED_SIZE=$(du -sk "$DATA_DIR" | awk '{print $1}')
(cd "$DATA_DIR" && tar --owner=0 --group=0 --numeric-owner -czf "$STAGING/data.tar.gz" .)

CTRL_DIR="$STAGING/control"
mkdir -p "$CTRL_DIR"

cat > "$CTRL_DIR/control" << EOF
Package: ${PKG_NAME}
Version: ${PKG_VERSION}-${PKG_RELEASE}
Depends: luci-compat, luci-base, curl, openssl-util, tar, libstdcpp6
License: GPL-3.0
Section: luci
SourceDateEpoch: $(date +%s)
Architecture: all
Installed-Size: ${INSTALLED_SIZE}
Description: DeepSeek Harness (dsh) AI Agent LuCI 管理插件 (支持 R4S ARMv8 /opt 部署)
EOF

cat > "$CTRL_DIR/conffiles" << 'EOF'
/etc/config/deepseek-harness
EOF

cat > "$CTRL_DIR/postinst" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	if [ -f /etc/uci-defaults/99-deepseek-harness ]; then
		( . /etc/uci-defaults/99-deepseek-harness ) && rm -f /etc/uci-defaults/99-deepseek-harness
	fi
	if [ "$(uci -q get deepseek-harness.main.enabled 2>/dev/null || echo 0)" = "1" ] && [ -x /etc/init.d/deepseek-harness ]; then
		/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true
		/etc/init.d/deepseek-harness restart >/dev/null 2>&1 || true
	fi
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
	exit 0
}
EOF
chmod 755 "$CTRL_DIR/postinst"

cat > "$CTRL_DIR/prerm" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	if [ -x /etc/init.d/deepseek-harness ]; then
		/etc/init.d/deepseek-harness stop >/dev/null 2>&1 || true
	fi
	exit 0
}
EOF
chmod 755 "$CTRL_DIR/prerm"

cat > "$CTRL_DIR/postrm" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
	exit 0
}
EOF
chmod 755 "$CTRL_DIR/postrm"

(cd "$CTRL_DIR" && tar --owner=0 --group=0 --numeric-owner -czf "$STAGING/control.tar.gz" .)

echo "2.0" > "$STAGING/debian-binary"
IPK_FILE="$OUT_DIR/${PKG_NAME}_${PKG_VERSION}-${PKG_RELEASE}_all.ipk"
rm -f "$IPK_FILE"
(cd "$STAGING" && tar --owner=0 --group=0 --numeric-owner -czf "$IPK_FILE" debian-binary control.tar.gz data.tar.gz)

echo "构建完成: $IPK_FILE"
