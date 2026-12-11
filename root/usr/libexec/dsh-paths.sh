#!/bin/sh
# luci-app-deepseek-harness 统一路径解析与 OverlayFS 修复工具

dsh_normalize_install_path() {
	local raw="${1:-}"
	[ -n "$raw" ] || raw="/opt"

	raw=$(printf '%s' "$raw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//;s:/*$::')
	[ -n "$raw" ] || raw="/"

	case "$raw" in
		/*) ;;
		*) return 1 ;;
	esac

	case "$raw" in
		*[\ \	]*|*\'*|*\"*|*\`*|*\$*|*\;*|*\&*|*\|*|*\<*|*\>*|*\(*|*\)*)
			return 1
			;;
	esac

	case "$raw" in
		/|/proc|/proc/*|/sys|/sys/*|/dev|/dev/*|/tmp|/tmp/*|/var|/var/*|/etc|/etc/*|/usr|/usr/*|/bin|/bin/*|/sbin|/sbin/*|/lib|/lib/*|/rom|/rom/*|/overlay|/overlay/*)
			return 1
			;;
	esac

	# 兼容用户误填 /opt/deepseek-harness，避免拼出双层目录
	case "$raw" in
		*/deepseek-harness)
			raw=${raw%/deepseek-harness}
			[ -n "$raw" ] || raw="/"
			;;
	esac

	printf '%s\n' "$raw"
}

dsh_quote() {
	printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

dsh_load_paths() {
	local input="${1:-}"
	local normalized

	normalized=$(dsh_normalize_install_path "$input") || return 1

	DSH_INSTALL_PATH="$normalized"
	if [ "$DSH_INSTALL_PATH" = "/" ]; then
		DSH_ROOT="/deepseek-harness"
	else
		DSH_ROOT="${DSH_INSTALL_PATH}/deepseek-harness"
	fi
	DSH_NODE_BASE="${DSH_ROOT}/node"
	DSH_GLOBAL="${DSH_ROOT}/global"
	DSH_DATA="${DSH_ROOT}/data"
	DSH_HOME_DIR="${DSH_DATA}/.dsh"
	DSH_AGENTS_DIR="${DSH_DATA}/.agents"
	DSH_DEFAULT_WORKSPACE="${DSH_ROOT}/workspace"
	DSH_NODE_BIN="${DSH_NODE_BASE}/bin/node"
	DSH_NPM_BIN="${DSH_NODE_BASE}/bin/npm"

	export DSH_INSTALL_PATH DSH_ROOT DSH_NODE_BASE DSH_GLOBAL DSH_DATA \
		DSH_HOME_DIR DSH_AGENTS_DIR DSH_DEFAULT_WORKSPACE DSH_NODE_BIN DSH_NPM_BIN
}

dsh_find_existing_path() {
	local path="$1"
	while [ -n "$path" ] && [ "$path" != "/" ]; do
		[ -e "$path" ] && { printf '%s\n' "$path"; return 0; }
		path=${path%/*}
	done
	printf '/\n'
}

dsh_probe_writable_root() {
	local base="$1"
	local probe_parent probe_dir

	probe_parent=$(dsh_find_existing_path "$base")
	[ -d "$probe_parent" ] || return 1
	[ -w "$probe_parent" ] || return 1

	probe_dir="${probe_parent}/.dsh-write-test-$$"
	if mkdir "$probe_dir" 2>/dev/null; then
		rmdir "$probe_dir" 2>/dev/null || true
		return 0
	fi
	return 1
}

dsh_safe_root() {
	local root="${1:-}"
	case "$root" in
		*/deepseek-harness) ;;
		*) return 1 ;;
	esac
	case "$root" in
		/deepseek-harness|/opt/deepseek-harness|/mnt/*/deepseek-harness|/media/*/deepseek-harness|/srv/*/deepseek-harness|/overlay/upper/opt/deepseek-harness)
			return 0
			;;
	esac
	return 1
}

# iStoreOS/OpenWrt Docker bind mount (/overlay/upper/opt/docker) 可能导致 /opt 不可写
dsh_fix_opt_overlay() {
	[ "${DSH_INSTALL_PATH:-/opt}" != "/opt" ] && return 0
	if mkdir -p /opt/deepseek-harness/.probe 2>/dev/null; then
		rmdir /opt/deepseek-harness/.probe 2>/dev/null || true
		return 0
	fi
	if [ -d /overlay/upper/opt ]; then
		mkdir -p /overlay/upper/opt/deepseek-harness 2>/dev/null || true
		mount --bind /overlay/upper/opt /opt 2>/dev/null && return 0
	fi
	return 1
}

dsh_find_entry() {
	local base_global="${1:-$DSH_GLOBAL}"
	local cand
	for cand in \
		"${base_global}/lib/node_modules/@deepseek-ai/dsh/lib/bin.js" \
		"${base_global}/node_modules/@deepseek-ai/dsh/lib/bin.js" \
		"${DSH_NODE_BASE}/lib/node_modules/@deepseek-ai/dsh/lib/bin.js"
	do
		if [ -f "$cand" ]; then
			printf '%s\n' "$cand"
			return 0
		fi
	done
	return 1
}

dsh_resolve_lan_ip() {
	local ip=""
	if command -v ubus >/dev/null 2>&1; then
		ip=$(ubus call network.interface.lan status 2>/dev/null | \
			awk -F'"' '/"address"/ { for (i=1; i<=NF; i++) if ($i=="address") { print $(i+2); exit } }')
	fi
	if [ -z "$ip" ] && command -v ip >/dev/null 2>&1; then
		ip=$(ip -4 addr show br-lan 2>/dev/null | awk '/inet / { sub(/\/.*/, "", $2); print $2; exit }')
	fi
	if [ -z "$ip" ] && command -v uci >/dev/null 2>&1; then
		ip=$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}')
	fi
	[ -n "$ip" ] || ip="127.0.0.1"
	printf '%s\n' "$ip"
}

dsh_is_wildcard_host() {
	local h
	h=$(printf '%s' "${1:-}" | tr 'A-Z' 'a-z')
	case "$h" in
		""|"0.0.0.0"|"::"|"[::]"|"0:0:0:0:0:0:0:0"|"::ffff:0.0.0.0"|"::ffff:0:0"|"*")
			return 0
			;;
	esac
	return 1
}
