#!/bin/sh
# luci-app-deepseek-harness — procd 托管启动器
# 通过 exec 直接拉起 Node.js 进程，保证 procd 精确追踪 PID 与信号。

set -e

ENV_FILE="/var/run/deepseek-harness/runtime.env"
LOG_FILE="/tmp/deepseek-harness.log"

if [ ! -r "$ENV_FILE" ]; then
	echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] 运行时环境文件不存在: $ENV_FILE" >> "$LOG_FILE" 2>&1
	exit 1
fi

# 加载由 init.d 生成的受控运行时环境变量
. "$ENV_FILE"

[ -x "$DSH_NODE_BIN" ] || {
	echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] 未找到可执行 Node.js: $DSH_NODE_BIN" >> "$LOG_FILE" 2>&1
	exit 1
}
[ -f "$DSH_ENTRY" ] || {
	echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] 未找到 DeepSeek Harness 入口: $DSH_ENTRY" >> "$LOG_FILE" 2>&1
	exit 1
}

# 日志轮转 (超过 2MB 保留上一份)
if [ -f "$LOG_FILE" ]; then
	_log_size=$(wc -c < "$LOG_FILE" 2>/dev/null || echo 0)
	if [ "${_log_size:-0}" -gt 2097152 ]; then
		mv -f "$LOG_FILE" "${LOG_FILE}.prev" 2>/dev/null || : > "$LOG_FILE"
	fi
fi

# 组装启动参数 (严禁将 API Key 放进命令行参数)
set -- "$DSH_ENTRY" --profile web --no-open --host "$DSH_BIND_HOST" --port "$DSH_PORT"

if [ -n "${DSH_PUBLIC_URL:-}" ]; then
	set -- "$@" --public-url "$DSH_PUBLIC_URL"
fi

if [ -n "${DSH_TRUSTED_HOSTS:-}" ]; then
	_old_ifs="$IFS"
	IFS=', 	'
	for _th in $DSH_TRUSTED_HOSTS; do
		[ -n "$_th" ] && set -- "$@" --trusted-host "$_th"
	done
	IFS="$_old_ifs"
fi

if [ -n "${DSH_TLS_CERT:-}" ] && [ -n "${DSH_TLS_KEY:-}" ]; then
	set -- "$@" --tls-cert "$DSH_TLS_CERT" --tls-key "$DSH_TLS_KEY"
fi

mkdir -p "$DSH_WORKSPACE" "$DSH_HOME" "$DSH_AGENTS_HOME" "$TMPDIR" "$NPM_CONFIG_CACHE" 2>/dev/null || true
cd "$DSH_WORKSPACE" 2>/dev/null || cd "$DSH_DATA" 2>/dev/null || true

{
	echo "================================================================"
	echo "[$(date '+%Y-%m-%d %H:%M:%S')] 启动 DeepSeek Harness Web 服务"
	echo "  Node:      $DSH_NODE_BIN ($($DSH_NODE_BIN --version 2>/dev/null || echo unknown))"
	echo "  Entry:     $DSH_ENTRY"
	echo "  Listen:    ${DSH_BIND_HOST}:${DSH_PORT}"
	echo "  DSH_HOME:  $DSH_HOME"
	echo "  Workspace: $DSH_WORKSPACE"
	echo "================================================================"
} >> "$LOG_FILE" 2>&1

ulimit -n 65535 2>/dev/null || true

exec "$DSH_NODE_BIN" "$@" >> "$LOG_FILE" 2>&1
