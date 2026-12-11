#!/usr/bin/env python3
"""
跨平台构建 luci-app-deepseek-harness 的 .ipk 与 .run 安装包 (Windows / Linux 通用)
- 强制统一所有文本文件为 Unix LF 换行符
- 强制归档成员属主为 root:root (uid=0, gid=0) 与正确 POSIX 权限位
"""

import io
import os
import sys
import tarfile
import time
from pathlib import Path

PKG_NAME = "luci-app-deepseek-harness"
PKG_RELEASE = "1"
DEPENDS = "luci-compat, luci-base, curl, openssl-util, tar, libstdcpp6"

# (源相对路径, 目标绝对路径去前导斜杠, POSIX 权限)
MANIFEST = [
    ("root/etc/config/deepseek-harness", "etc/config/deepseek-harness", 0o600),
    ("root/etc/uci-defaults/99-deepseek-harness", "etc/uci-defaults/99-deepseek-harness", 0o755),
    ("root/etc/init.d/deepseek-harness", "etc/init.d/deepseek-harness", 0o755),
    ("root/etc/profile.d/deepseek-harness.sh", "etc/profile.d/deepseek-harness.sh", 0o644),
    ("root/usr/bin/dsh-env", "usr/bin/dsh-env", 0o755),
    ("root/usr/libexec/dsh-paths.sh", "usr/libexec/dsh-paths.sh", 0o755),
    ("root/usr/libexec/dsh-node.sh", "usr/libexec/dsh-node.sh", 0o755),
    ("root/usr/libexec/dsh-runner.sh", "usr/libexec/dsh-runner.sh", 0o755),
    ("luasrc/controller/deepseek-harness.lua", "usr/lib/lua/luci/controller/deepseek-harness.lua", 0o644),
    ("luasrc/deepseek_harness/paths.lua", "usr/lib/lua/deepseek_harness/paths.lua", 0o644),
    ("luasrc/deepseek_harness/backup.lua", "usr/lib/lua/deepseek_harness/backup.lua", 0o644),
    ("luasrc/model/cbi/deepseek-harness/basic.lua", "usr/lib/lua/luci/model/cbi/deepseek-harness/basic.lua", 0o644),
    ("luasrc/model/cbi/deepseek-harness/settings.lua", "usr/lib/lua/luci/model/cbi/deepseek-harness/settings.lua", 0o644),
    ("luasrc/view/deepseek-harness/status.htm", "usr/lib/lua/luci/view/deepseek-harness/status.htm", 0o644),
    ("luasrc/view/deepseek-harness/actions.htm", "usr/lib/lua/luci/view/deepseek-harness/actions.htm", 0o644),
    ("luasrc/view/deepseek-harness/settings_style.htm", "usr/lib/lua/luci/view/deepseek-harness/settings_style.htm", 0o644),
    ("luasrc/view/deepseek-harness/console.htm", "usr/lib/lua/luci/view/deepseek-harness/console.htm", 0o644),
    ("luasrc/view/deepseek-harness/logs.htm", "usr/lib/lua/luci/view/deepseek-harness/logs.htm", 0o644),
    ("root/usr/share/rpcd/acl.d/luci-app-deepseek-harness.json", "usr/share/rpcd/acl.d/luci-app-deepseek-harness.json", 0o644),
    ("VERSION", "usr/share/deepseek-harness/VERSION", 0o644),
]

POSTINST = """#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
\tif [ -f /etc/uci-defaults/99-deepseek-harness ]; then
\t\t( . /etc/uci-defaults/99-deepseek-harness ) && rm -f /etc/uci-defaults/99-deepseek-harness
\tfi
\tif [ "$(uci -q get deepseek-harness.main.enabled 2>/dev/null || echo 0)" = "1" ] && [ -x /etc/init.d/deepseek-harness ]; then
\t\t/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true
\t\t/etc/init.d/deepseek-harness restart >/dev/null 2>&1 || true
\tfi
\trm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
\texit 0
}
"""

PRERM = """#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
\tif [ -x /etc/init.d/deepseek-harness ]; then
\t\t/etc/init.d/deepseek-harness stop >/dev/null 2>&1 || true
\tfi
\texit 0
}
"""

POSTRM = """#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
\trm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
\texit 0
}
"""

RUN_HEADER = """#!/bin/sh
# luci-app-deepseek-harness OpenWrt / iStoreOS 自解压安装器
set -e

echo "================================================================"
echo "  luci-app-deepseek-harness — DeepSeek Harness LuCI 插件安装器"
echo "================================================================"

if [ ! -f /etc/openwrt_release ]; then
\techo "错误: 此安装包仅适用于 OpenWrt / iStoreOS / ImmortalWrt 系统"
\texit 1
fi

ARCH=$(uname -m)
case "$ARCH" in
\taarch64|arm64|x86_64|amd64) ;;
\t*) echo "错误: 不支持的架构 $ARCH (仅支持 aarch64/x86_64)"; exit 1 ;;
esac

if command -v opkg >/dev/null 2>&1; then
\tfor dep in luci-compat luci-base curl openssl-util tar libstdcpp6; do
\t\tif ! opkg list-installed 2>/dev/null | grep -q "^${dep} "; then
\t\t\techo "缺少依赖 ${dep}，尝试自动安装..."
\t\t\topkg update >/dev/null 2>&1 || true
\t\t\topkg install "$dep" 2>/dev/null || echo "  [!] 安装 ${dep} 失败，请稍后手动安装"
\t\tfi
\tdone
fi

echo "正在解压安装插件文件..."
ARCHIVE_LINE=$(awk '/^__ARCHIVE_BELOW__$/ {print NR + 1; exit 0;}' "$0")
tail -n +"$ARCHIVE_LINE" "$0" | tar -xzf - -C /

if [ -f /etc/config/deepseek-harness ] && [ -f /etc/config/deepseek-harness.default ]; then
\trm -f /etc/config/deepseek-harness.default
elif [ -f /etc/config/deepseek-harness.default ]; then
\tmv /etc/config/deepseek-harness.default /etc/config/deepseek-harness
fi
chmod 600 /etc/config/deepseek-harness 2>/dev/null || true

if [ -f /etc/uci-defaults/99-deepseek-harness ]; then
\t( . /etc/uci-defaults/99-deepseek-harness ) && rm -f /etc/uci-defaults/99-deepseek-harness
fi

if [ -d /usr/lib/opkg/info ] && [ -f /usr/lib/opkg/status ]; then
\tPKG="luci-app-deepseek-harness"
\tPKG_VER="__PKG_VERSION__-1"
\tINSTALL_TIME=$(date +%s)
\tcat > "/usr/lib/opkg/info/${PKG}.control" << CTLEOF
Package: ${PKG}
Version: ${PKG_VER}
Depends: __DEPENDS__
Section: luci
Architecture: all
Description: DeepSeek Harness (dsh) AI Agent LuCI 管理插件
CTLEOF
\tcat > "/usr/lib/opkg/info/${PKG}.list" << 'LISTEOF'
__FILE_LIST__
LISTEOF
\tawk -v pkg="$PKG" '
\t\tBEGIN { skip=0 }
\t\t/^Package:/ { skip=($2==pkg) }
\t\t/^$/ { if (skip) { skip=0; next } }
\t\t!skip { print }
\t' /usr/lib/opkg/status > /usr/lib/opkg/status.tmp
\tmv /usr/lib/opkg/status.tmp /usr/lib/opkg/status
\tcat >> /usr/lib/opkg/status << STEOF

Package: ${PKG}
Version: ${PKG_VER}
Depends: __DEPENDS__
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
"""


def read_lf_bytes(path: Path) -> bytes:
    raw = path.read_bytes()
    return raw.replace(b"\r\n", b"\n")


def add_bytes_to_tar(tf: tarfile.TarFile, arcname: str, data: bytes, mode: int, mtime: int):
    info = tarfile.TarInfo(name=arcname)
    info.size = len(data)
    info.mode = mode
    info.uid = 0
    info.gid = 0
    info.uname = "root"
    info.gname = "root"
    info.mtime = mtime
    tf.addfile(info, io.BytesIO(data))


def ensure_dirs_in_tar(tf: tarfile.TarFile, arcname: str, created: set, mtime: int):
    parts = arcname.split("/")[:-1]
    cur = ""
    for part in parts:
        if part == ".":
            cur = "."
            continue
        cur = f"{cur}/{part}" if cur else part
        if cur not in created:
            created.add(cur)
            info = tarfile.TarInfo(name=cur)
            info.type = tarfile.DIRTYPE
            info.mode = 0o755
            info.uid = 0
            info.gid = 0
            info.uname = "root"
            info.gname = "root"
            info.mtime = mtime
            tf.addfile(info)


def build_tar_gz(entries: list, mtime: int) -> bytes:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as tf:
        created = set()
        for arcname, data, mode in entries:
            ensure_dirs_in_tar(tf, arcname, created, mtime)
            add_bytes_to_tar(tf, arcname, data, mode, mtime)
    return buf.getvalue()


def main():
    root = Path(__file__).resolve().parent.parent
    out_dir = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else (root / "dist")
    out_dir.mkdir(parents=True, exist_ok=True)

    version = (root / "VERSION").read_text(encoding="utf-8").strip()
    now = int(time.time())

    # 同步确保源码本身使用 LF 换行符
    data_entries = []
    run_entries = []
    total_bytes = 0
    file_list = []

    for rel_src, rel_dst, mode in MANIFEST:
        src_path = root / rel_src
        if not src_path.is_file():
            raise FileNotFoundError(f"缺少打包源文件: {src_path}")
        content = read_lf_bytes(src_path)
        src_path.write_bytes(content)
        total_bytes += len(content)
        data_entries.append((f"./{rel_dst}", content, mode))
        if rel_dst == "etc/config/deepseek-harness":
            run_entries.append((f"./{rel_dst}.default", content, mode))
        else:
            run_entries.append((f"./{rel_dst}", content, mode))
        file_list.append(f"/{rel_dst}")

    installed_kb = max(1, (total_bytes + 1023) // 1024)
    data_tgz = build_tar_gz(data_entries, now)

    control_txt = (
        f"Package: {PKG_NAME}\n"
        f"Version: {version}-{PKG_RELEASE}\n"
        f"Depends: {DEPENDS}\n"
        f"Source: https://github.com/nuo12138/luci-app-deepseek-harness\n"
        f"SourceName: {PKG_NAME}\n"
        f"License: GPL-3.0\n"
        f"Section: luci\n"
        f"SourceDateEpoch: {now}\n"
        f"Maintainer: nuo12138 <41539650+nuo12138@users.noreply.github.com>\n"
        f"Architecture: all\n"
        f"Installed-Size: {installed_kb}\n"
        f"Description: DeepSeek Harness (dsh) AI Agent LuCI 管理插件 (支持 R4S ARMv8 /opt 部署)\n"
    ).encode("utf-8")

    conffiles_txt = b"/etc/config/deepseek-harness\n"

    control_tgz = build_tar_gz(
        [
            ("./control", control_txt, 0o644),
            ("./conffiles", conffiles_txt, 0o644),
            ("./postinst", POSTINST.encode("utf-8"), 0o755),
            ("./prerm", PRERM.encode("utf-8"), 0o755),
            ("./postrm", POSTRM.encode("utf-8"), 0o755),
        ],
        now,
    )

    ipk_bytes = build_tar_gz(
        [
            ("./debian-binary", b"2.0\n", 0o644),
            ("./control.tar.gz", control_tgz, 0o644),
            ("./data.tar.gz", data_tgz, 0o644),
        ],
        now,
    )

    ipk_path = out_dir / f"{PKG_NAME}_{version}-{PKG_RELEASE}_all.ipk"
    ipk_path.write_bytes(ipk_bytes)

    # 构建 .run 自解压安装包
    run_payload = build_tar_gz(run_entries, now)
    header = (
        RUN_HEADER.replace("__PKG_VERSION__", version)
        .replace("__DEPENDS__", DEPENDS)
        .replace("__FILE_LIST__", "\n".join(sorted(file_list)))
        .replace("\r\n", "\n")
        .encode("utf-8")
    )
    run_path = out_dir / f"{PKG_NAME}_{version}.run"
    run_path.write_bytes(header + run_payload)

    print(f"IPK 构建完成: {ipk_path} ({len(ipk_bytes)} bytes, Installed-Size: {installed_kb} KB)")
    print(f"RUN 构建完成: {run_path} ({len(header) + len(run_payload)} bytes)")


if __name__ == "__main__":
    main()
