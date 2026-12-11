# luci-app-deepseek-harness 全局环境变量
if [ -r /usr/libexec/dsh-paths.sh ]; then
	. /usr/libexec/dsh-paths.sh
	_dsh_base="$(uci -q get deepseek-harness.main.install_path 2>/dev/null || echo '/opt')"
	if dsh_load_paths "$_dsh_base" 2>/dev/null; then
		[ -d "${DSH_NODE_BASE}/bin" ] && case ":$PATH:" in
			*":${DSH_NODE_BASE}/bin:"*) ;;
			*) export PATH="${DSH_NODE_BASE}/bin:$PATH" ;;
		esac
		[ -d "${DSH_GLOBAL}/bin" ] && case ":$PATH:" in
			*":${DSH_GLOBAL}/bin:"*) ;;
			*) export PATH="${DSH_GLOBAL}/bin:$PATH" ;;
		esac
		[ -d "${DSH_NODE_BASE}/share/icu" ] && export NODE_ICU_DATA="${DSH_NODE_BASE}/share/icu"
		[ -n "${DSH_HOME:-}" ] || export DSH_HOME="${DSH_HOME_DIR}"
		[ -n "${DSH_AGENTS_HOME:-}" ] || export DSH_AGENTS_HOME="${DSH_AGENTS_DIR}"
	fi
	unset _dsh_base
fi
