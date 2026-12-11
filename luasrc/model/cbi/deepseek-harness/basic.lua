-- luci-app-deepseek-harness — 概览与控制页
local uci = require "luci.model.uci".cursor()

m = Map("deepseek-harness", "DeepSeek Harness (dsh)",
	"DeepSeek 官方开源 AI Agent 运行时（Everything is a Plugin）。已针对 NanoPi R4S (ARMv8 / aarch64 musl) 与 OpenWrt /opt 目录进行完整移植与适配。")
m.pageaction = false

-- 1. 实时状态卡片
m:section(SimpleSection).template = "deepseek-harness/status"

-- 2. 快捷操作与安装/备份对话框
s = m:section(SimpleSection)
s.template = "cbi/nullsection"

act = s:option(DummyValue, "_actions")
act.rawhtml = true
act.cfgvalue = function(self, section)
	local ctl_url       = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "service_ctl")
	local setup_log_url = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "setup_log")
	local check_sys_url = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "check_system")
	local check_upd_url = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "check_update")
	local launch_url    = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "launch_url")
	local uninstall_url = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "uninstall")
	local bk_list_url   = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_list")
	local bk_create_url = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_create")
	local bk_rest_url   = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_restore")
	local bk_del_url    = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_delete")
	local bk_dl_url     = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_download")
	local bk_up_url     = luci.dispatcher.build_url("admin", "services", "deepseek-harness", "backup_upload")

	local cur_path     = uci:get("deepseek-harness", "main", "install_path") or "/opt"
	local cur_channel  = uci:get("deepseek-harness", "main", "channel") or "latest"
	local cur_pin      = uci:get("deepseek-harness", "main", "pin_version") or ""
	local cur_registry = uci:get("deepseek-harness", "main", "npm_registry") or "https://registry.npmmirror.com"
	local csrf_token   = (luci.dispatcher.context and luci.dispatcher.context.authtoken) or ""

	local function esc(v)
		return (tostring(v or ""):gsub("[&<>\"']", {
			["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;"
		}))
	end

	local h = {}
	h[#h+1] = '<style type="text/css">'
	h[#h+1] = '#dsh-actions-card{margin:0 0 18px 0;border:1px solid rgba(127,127,127,0.32);border-radius:10px;background:transparent;color:inherit;overflow:hidden;box-shadow:0 1px 4px rgba(0,0,0,0.06);}'
	h[#h+1] = '#dsh-actions-card .dsh-card-head{display:flex;align-items:center;justify-content:space-between;padding:10px 16px;background:rgba(127,127,127,0.08);border-bottom:1px solid rgba(127,127,127,0.18);}'
	h[#h+1] = '#dsh-actions-card .dsh-card-head-title{display:inline-flex;align-items:center;gap:8px;font-size:14px;font-weight:600;color:inherit;}'
	h[#h+1] = '#dsh-actions-card .dsh-card-head-sub{font-size:12px;opacity:0.7;}'
	h[#h+1] = '#dsh-actions-card .dsh-card-body{padding:16px;}'
	h[#h+1] = '.dsh-action-groups{display:flex;flex-wrap:wrap;align-items:stretch;gap:14px;}'
	h[#h+1] = '.dsh-group{display:flex;flex-direction:column;gap:8px;padding:12px 14px;border:1px solid rgba(127,127,127,0.2);border-radius:8px;background:rgba(127,127,127,0.04);}'
	h[#h+1] = '.dsh-group-grow{flex:1 1 auto;}'
	h[#h+1] = '.dsh-group-danger{margin-left:auto;border-color:rgba(220,38,38,0.25);background:rgba(220,38,38,0.04);}'
	h[#h+1] = '.dsh-group-label{font-size:11px;font-weight:600;letter-spacing:0.4px;text-transform:uppercase;opacity:0.65;}'
	h[#h+1] = '.dsh-btn-row{display:flex;flex-wrap:wrap;align-items:center;gap:8px;}'
	h[#h+1] = '.dsh-btn{display:inline-flex !important;align-items:center;justify-content:center;gap:6px;padding:8px 14px !important;height:auto !important;line-height:1.25 !important;font-size:13px !important;font-weight:500 !important;border-radius:7px !important;cursor:pointer;transition:all 0.16s ease;text-decoration:none;white-space:nowrap;box-shadow:none !important;background-image:none !important;}'
	h[#h+1] = '.dsh-btn svg{width:15px;height:15px;flex-shrink:0;}'
	h[#h+1] = '.dsh-btn:active{transform:translateY(1px);}'
	h[#h+1] = '.dsh-btn-primary{background:linear-gradient(135deg,#2563eb,#1d4ed8) !important;color:#fff !important;border:1px solid #1d4ed8 !important;padding:8px 18px !important;font-weight:600 !important;box-shadow:0 2px 8px rgba(37,99,235,0.28) !important;}'
	h[#h+1] = '.dsh-btn-primary:hover{filter:brightness(1.08);box-shadow:0 4px 12px rgba(37,99,235,0.36) !important;}'
	h[#h+1] = '.dsh-btn-success{background:rgba(22,163,74,0.12) !important;color:#15803d !important;border:1px solid rgba(22,163,74,0.38) !important;}'
	h[#h+1] = '.dsh-btn-success:hover{background:#16a34a !important;color:#fff !important;border-color:#16a34a !important;}'
	h[#h+1] = '.dsh-btn-info{background:rgba(37,99,235,0.10) !important;color:#1d4ed8 !important;border:1px solid rgba(37,99,235,0.34) !important;}'
	h[#h+1] = '.dsh-btn-info:hover{background:#2563eb !important;color:#fff !important;border-color:#2563eb !important;}'
	h[#h+1] = '.dsh-btn-warn{background:rgba(217,119,6,0.12) !important;color:#b45309 !important;border:1px solid rgba(217,119,6,0.36) !important;}'
	h[#h+1] = '.dsh-btn-warn:hover{background:#d97706 !important;color:#fff !important;border-color:#d97706 !important;}'
	h[#h+1] = '.dsh-btn-neutral{background:rgba(127,127,127,0.10) !important;color:inherit !important;border:1px solid rgba(127,127,127,0.32) !important;}'
	h[#h+1] = '.dsh-btn-neutral:hover{background:rgba(127,127,127,0.20) !important;border-color:rgba(127,127,127,0.5) !important;}'
	h[#h+1] = '.dsh-btn-danger{background:rgba(220,38,38,0.10) !important;color:#dc2626 !important;border:1px solid rgba(220,38,38,0.38) !important;}'
	h[#h+1] = '.dsh-btn-danger:hover{background:#dc2626 !important;color:#fff !important;border-color:#dc2626 !important;}'
	h[#h+1] = '@media (max-width:768px){.dsh-group{flex:1 1 100%;margin-left:0;}.dsh-btn{flex:1 1 auto;}}'
	h[#h+1] = '.dsh-modal-bg{display:none;position:fixed;top:0;left:0;right:0;bottom:0;background:rgba(15,23,42,0.55);backdrop-filter:blur(2px);z-index:10000;align-items:center;justify-content:center;padding:16px;}'
	h[#h+1] = '.dsh-modal{background:#fff;color:#1f2937;border-radius:12px;padding:22px 24px;max-width:560px;width:100%;max-height:88vh;overflow-y:auto;box-shadow:0 16px 40px rgba(0,0,0,0.28);}'
	h[#h+1] = '.dsh-modal h3{margin:0 0 14px 0;font-size:16px;color:#111827;}'
	h[#h+1] = '.dsh-field{margin-bottom:12px;}'
	h[#h+1] = '.dsh-field label{display:block;font-size:12px;font-weight:600;color:#374151;margin-bottom:4px;}'
	h[#h+1] = '.dsh-field input,.dsh-field select{width:100%;box-sizing:border-box;padding:7px 10px;border:1px solid #d1d5db;border-radius:6px;font-size:13px;color:#111827;background:#fff;}'
	h[#h+1] = '.dsh-tip{font-size:12px;color:#4b5563;margin-top:4px;line-height:1.5;}'
	h[#h+1] = '.dsh-log-box{background:#0f172a;color:#cbd5e1;padding:14px 16px;border-radius:8px;font-size:12px;line-height:1.55;max-height:380px;overflow-y:auto;white-space:pre-wrap;word-break:break-all;border:1px solid #334155;margin:0;font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;}'
	h[#h+1] = '.dsh-msg{margin-top:12px;padding:10px 14px;border-radius:8px;font-size:13px;display:none;}'
	h[#h+1] = '.dsh-msg-ok{background:#dcfce7;color:#166534;border:1px solid #86efac;}'
	h[#h+1] = '.dsh-msg-err{background:#fee2e2;color:#991b1b;border:1px solid #fca5a5;}'
	h[#h+1] = '.dsh-msg-info{background:#dbeafe;color:#1e40af;border:1px solid #93c5fd;}'
	h[#h+1] = '.dsh-bk-table{width:100%;border-collapse:collapse;margin-top:10px;font-size:12px;}'
	h[#h+1] = '.dsh-bk-table th,.dsh-bk-table td{padding:6px 8px;border-bottom:1px solid #e5e7eb;text-align:left;}'
	h[#h+1] = '</style>'

	-- 快捷操作卡片 (按主入口 / 服务控制 / 环境维护 / 危险操作 分组，视觉层次清晰)
	local ico_open  = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>'
	local ico_play  = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="6 4 20 12 6 20 6 4"/></svg>'
	local ico_re    = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>'
	local ico_stop  = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="6" width="12" height="12" rx="2"/></svg>'
	local ico_pkg   = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/><polyline points="3.27 6.96 12 12.01 20.73 6.96"/><line x1="12" y1="22.08" x2="12" y2="12"/></svg>'
	local ico_upd   = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>'
	local ico_bk    = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z"/><polyline points="17 21 17 13 7 13 7 21"/><polyline points="7 3 7 8 15 8"/></svg>'
	local ico_trash = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6"/><path d="M14 11v6"/><path d="M9 6V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2"/></svg>'

	h[#h+1] = '<div id="dsh-actions-card">'
	h[#h+1] = '<div class="dsh-card-head">'
	h[#h+1] = '<span class="dsh-card-head-title">⚡ 快捷操作</span>'
	h[#h+1] = '<span class="dsh-card-head-sub">常用入口 · 服务控制 · 环境维护</span>'
	h[#h+1] = '</div>'
	h[#h+1] = '<div class="dsh-card-body">'
	h[#h+1] = '<div class="dsh-action-groups">'

	-- 组 1: 控制台主入口
	h[#h+1] = '<div class="dsh-group">'
	h[#h+1] = '<div class="dsh-group-label">控制台</div>'
	h[#h+1] = '<div class="dsh-btn-row">'
	h[#h+1] = '<button class="dsh-btn dsh-btn-primary" type="button" id="btn-dsh-webui" onclick="dshOpenWebUI()">' .. ico_open .. '<span>打开 Web UI</span></button>'
	h[#h+1] = '</div></div>'

	-- 组 2: 服务控制
	h[#h+1] = '<div class="dsh-group">'
	h[#h+1] = '<div class="dsh-group-label">服务控制</div>'
	h[#h+1] = '<div class="dsh-btn-row">'
	h[#h+1] = '<button class="dsh-btn dsh-btn-success" type="button" onclick="dshServiceCtl(\'start\')">' .. ico_play .. '<span>启动</span></button>'
	h[#h+1] = '<button class="dsh-btn dsh-btn-info" type="button" onclick="dshServiceCtl(\'restart\')">' .. ico_re .. '<span>重启</span></button>'
	h[#h+1] = '<button class="dsh-btn dsh-btn-warn" type="button" onclick="dshServiceCtl(\'stop\')">' .. ico_stop .. '<span>停止</span></button>'
	h[#h+1] = '</div></div>'

	-- 组 3: 环境与数据维护
	h[#h+1] = '<div class="dsh-group dsh-group-grow">'
	h[#h+1] = '<div class="dsh-group-label">环境与备份</div>'
	h[#h+1] = '<div class="dsh-btn-row">'
	h[#h+1] = '<button class="dsh-btn dsh-btn-neutral" type="button" id="btn-dsh-setup" onclick="dshOpenSetupModal()">' .. ico_pkg .. '<span>安装 / 重装环境</span></button>'
	h[#h+1] = '<button class="dsh-btn dsh-btn-neutral" type="button" id="btn-dsh-update" onclick="dshCheckUpdate()">' .. ico_upd .. '<span>检测升级</span></button>'
	h[#h+1] = '<button class="dsh-btn dsh-btn-neutral" type="button" onclick="dshOpenBackupModal()">' .. ico_bk .. '<span>备份 / 恢复</span></button>'
	h[#h+1] = '</div></div>'

	-- 组 4: 危险操作 (右侧隔离)
	h[#h+1] = '<div class="dsh-group dsh-group-danger">'
	h[#h+1] = '<div class="dsh-group-label" style="color:#dc2626;opacity:0.85;">危险区</div>'
	h[#h+1] = '<div class="dsh-btn-row">'
	h[#h+1] = '<button class="dsh-btn dsh-btn-danger" type="button" onclick="dshUninstall()">' .. ico_trash .. '<span>卸载环境</span></button>'
	h[#h+1] = '</div></div>'

	h[#h+1] = '</div>' -- .dsh-action-groups
	h[#h+1] = '<div id="dsh-action-msg" class="dsh-msg"></div>'
	h[#h+1] = '<div id="dsh-update-box" style="margin-top:10px;display:none;"></div>'

	-- 安装 / 升级实时日志区
	h[#h+1] = '<div id="dsh-setup-panel" style="display:none;margin-top:14px;">'
	h[#h+1] = '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px;">'
	h[#h+1] = '<strong id="dsh-setup-title" style="font-size:13px;">📋 安装 / 升级实时日志</strong>'
	h[#h+1] = '<span id="dsh-setup-state" style="font-size:12px;opacity:0.8;"></span>'
	h[#h+1] = '</div>'
	h[#h+1] = '<pre id="dsh-setup-log" class="dsh-log-box"></pre>'
	h[#h+1] = '</div>'

	h[#h+1] = '</div></div>' -- .dsh-card-body & #dsh-actions-card

	-- 安装运行环境对话框
	h[#h+1] = '<div id="dsh-setup-modal" class="dsh-modal-bg"><div class="dsh-modal">'
	h[#h+1] = '<h3>📦 安装 DeepSeek Harness 运行环境</h3>'
	h[#h+1] = '<div class="dsh-field"><label>发布通道 (npm dist-tag)</label>'
	h[#h+1] = '<select id="dsh-inp-channel">'
	h[#h+1] = '<option value="latest"' .. (cur_channel == "latest" and " selected" or "") .. '>latest（默认推荐）</option>'
	h[#h+1] = '<option value="next"' .. (cur_channel == "next" and " selected" or "") .. '>next（预览通道）</option>'
	h[#h+1] = '<option value="alpha"' .. (cur_channel == "alpha" and " selected" or "") .. '>alpha（前沿测试版）</option>'
	h[#h+1] = '</select></div>'
	h[#h+1] = '<div class="dsh-field"><label>锁定指定版本（可选，留空则按上方通道安装）</label>'
	h[#h+1] = '<input type="text" id="dsh-inp-pin" value="' .. esc(cur_pin) .. '" placeholder="例如 0.2.2-rc.5，留空自动安装最新"></div>'
	h[#h+1] = '<div class="dsh-field"><label>安装基础目录（默认 /opt，将创建 /opt/deepseek-harness）</label>'
	h[#h+1] = '<div style="display:flex;gap:8px;">'
	h[#h+1] = '<input type="text" id="dsh-inp-path" value="' .. esc(cur_path) .. '" placeholder="/opt">'
	h[#h+1] = '<button class="btn cbi-button" type="button" onclick="dshCheckPath()" style="white-space:nowrap;">检测空间</button>'
	h[#h+1] = '</div><div id="dsh-path-hint" class="dsh-tip">将自动下载 ARM64/x64 musl 版 Node.js v24 及 @deepseek-ai/dsh（含 musl 原生模块），建议剩余空间 ≥ 1.5GB。</div></div>'
	h[#h+1] = '<div class="dsh-field"><label>npm 镜像源</label>'
	h[#h+1] = '<input type="text" id="dsh-inp-registry" value="' .. esc(cur_registry) .. '" placeholder="https://registry.npmmirror.com">'
	h[#h+1] = '<div class="dsh-tip">国内推荐使用 https://registry.npmmirror.com，失败时会自动回退到 https://registry.npmjs.org。</div></div>'
	h[#h+1] = '<div style="display:flex;justify-content:flex-end;gap:10px;margin-top:18px;">'
	h[#h+1] = '<button class="btn cbi-button" type="button" onclick="dshCloseSetupModal()">取消</button>'
	h[#h+1] = '<button class="btn cbi-button cbi-button-apply" type="button" onclick="dshStartInstall(\'setup\')">开始安装</button>'
	h[#h+1] = '</div></div></div>'

	-- 备份 / 恢复对话框
	h[#h+1] = '<div id="dsh-backup-modal" class="dsh-modal-bg"><div class="dsh-modal">'
	h[#h+1] = '<h3>💾 配置与数据备份 / 恢复</h3>'
	h[#h+1] = '<div class="dsh-tip" style="margin-bottom:12px;">备份范围：<code>$DSH_HOME</code>（包含 profiles、cordis.patch.yml、API 凭据与可选会话记录）。备份文件含 API Key，请妥善保管。</div>'
	h[#h+1] = '<div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:12px;">'
	h[#h+1] = '<button class="btn cbi-button cbi-button-apply" type="button" onclick="dshCreateBackup(0)">新建备份（仅配置与凭据）</button>'
	h[#h+1] = '<button class="btn cbi-button cbi-button-action" type="button" onclick="dshCreateBackup(1)">新建完整备份（含会话）</button>'
	h[#h+1] = '</div>'
	h[#h+1] = '<div style="margin-bottom:12px;padding:10px;background:#f9fafb;border:1px dashed #d1d5db;border-radius:6px;">'
	h[#h+1] = '<label style="font-size:12px;font-weight:600;display:block;margin-bottom:6px;">上传本地备份文件 (.tar.gz，最大 200MB)</label>'
	h[#h+1] = '<div style="display:flex;gap:8px;align-items:center;">'
	h[#h+1] = '<input type="file" id="dsh-bk-file" accept=".tar.gz,.tgz" style="font-size:12px;flex:1;">'
	h[#h+1] = '<button class="btn cbi-button" type="button" onclick="dshUploadBackup()">上传</button>'
	h[#h+1] = '</div></div>'
	h[#h+1] = '<div id="dsh-bk-msg" class="dsh-msg"></div>'
	h[#h+1] = '<div id="dsh-bk-list" style="margin-top:8px;">加载中...</div>'
	h[#h+1] = '<div style="display:flex;justify-content:flex-end;margin-top:16px;">'
	h[#h+1] = '<button class="btn cbi-button" type="button" onclick="dshCloseBackupModal()">关闭</button>'
	h[#h+1] = '</div></div></div>'

	-- JavaScript (动态在 document.body 创建下载表单，避免嵌套在 LuCI CBI <form> 内被浏览器丢弃)
	h[#h+1] = '<script type="text/javascript">//<![CDATA[\n'
	h[#h+1] = 'var dshCsrf=' .. string.format('%q', csrf_token) .. ';'
	h[#h+1] = 'var dshUrls={'
	h[#h+1] = 'ctl:' .. string.format('%q', ctl_url) .. ','
	h[#h+1] = 'setupLog:' .. string.format('%q', setup_log_url) .. ','
	h[#h+1] = 'checkSys:' .. string.format('%q', check_sys_url) .. ','
	h[#h+1] = 'checkUpd:' .. string.format('%q', check_upd_url) .. ','
	h[#h+1] = 'launchUrl:' .. string.format('%q', launch_url) .. ','
	h[#h+1] = 'uninstall:' .. string.format('%q', uninstall_url) .. ','
	h[#h+1] = 'bkList:' .. string.format('%q', bk_list_url) .. ','
	h[#h+1] = 'bkCreate:' .. string.format('%q', bk_create_url) .. ','
	h[#h+1] = 'bkRestore:' .. string.format('%q', bk_rest_url) .. ','
	h[#h+1] = 'bkDelete:' .. string.format('%q', bk_del_url) .. ','
	h[#h+1] = 'bkDownload:' .. string.format('%q', bk_dl_url) .. ','
	h[#h+1] = 'bkUpload:' .. string.format('%q', bk_up_url)
	h[#h+1] = '};'

	h[#h+1] = [=[
var _dshPollTimer = null;

function dshEsc(s) {
	return String(s == null ? '' : s).replace(/[&<>"']/g, function(c) {
		return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];
	});
}

function dshShowMsg(elId, type, text) {
	var el = document.getElementById(elId);
	if (!el) return;
	el.className = 'dsh-msg dsh-msg-' + type;
	el.textContent = text;
	el.style.display = 'block';
}

function dshPost(url, params, cb) {
	var data = params || {};
	data.token = dshCsrf;
	(new XHR()).post(url, data, function(x) {
		try {
			cb(null, JSON.parse(x.responseText));
		} catch (e) {
			cb('服务器返回无效响应 (HTTP ' + x.status + ')');
		}
	});
}

function dshServiceCtl(action) {
	dshShowMsg('dsh-action-msg', 'info', '正在执行操作: ' + action + ' ...');
	dshPost(dshUrls.ctl, { action: action }, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-action-msg', 'err', err || (r && r.message) || '操作失败');
		} else {
			dshShowMsg('dsh-action-msg', 'ok', r.message || '操作成功');
			if (window.dshRefreshStatus) setTimeout(window.dshRefreshStatus, 1200);
		}
	});
}

function dshOpenWebUI() {
	dshPost(dshUrls.launchUrl, {}, function(err, r) {
		if (err || !r || r.status !== 'ok' || !r.url) {
			dshShowMsg('dsh-action-msg', 'err', err || (r && r.message) || '尚未获取到登录链接，请确认服务已运行。');
			return;
		}
		window.open(r.url, '_blank', 'noopener');
	});
}

function dshOpenSetupModal() {
	document.getElementById('dsh-setup-modal').style.display = 'flex';
}
function dshCloseSetupModal() {
	document.getElementById('dsh-setup-modal').style.display = 'none';
}

function dshCheckPath() {
	var path = document.getElementById('dsh-inp-path').value.trim() || '/opt';
	var hint = document.getElementById('dsh-path-hint');
	hint.textContent = '⏳ 正在检测路径与空间...';
	(new XHR()).get(dshUrls.checkSys + '?install_path=' + encodeURIComponent(path), null, function(x) {
		try {
			var d = JSON.parse(x.responseText);
			if (!d.ok) {
				hint.style.color = '#dc2626';
				hint.textContent = '❌ ' + (d.message || ('空间不足或架构不支持 (架构: ' + d.arch + ', 剩余: ' + d.disk_free + ')'));
			} else {
				hint.style.color = '#166534';
				hint.textContent = '✅ 检测通过！安装目录: ' + d.dsh_root + ' | 架构: ' + d.arch + ' | 内存: ' + d.mem_mb + 'MB | 剩余空间: ' + d.disk_free;
			}
		} catch (e) {
			hint.style.color = '#dc2626';
			hint.textContent = '❌ 检测请求失败';
		}
	});
}

function dshPollSetupLog(title) {
	var panel = document.getElementById('dsh-setup-panel');
	var logEl = document.getElementById('dsh-setup-log');
	var stEl  = document.getElementById('dsh-setup-state');
	var tiEl  = document.getElementById('dsh-setup-title');
	if (title) tiEl.textContent = title;
	panel.style.display = 'block';
	if (_dshPollTimer) clearInterval(_dshPollTimer);

	function pollOnce() {
		(new XHR()).get(dshUrls.setupLog, null, function(x) {
			try {
				var d = JSON.parse(x.responseText);
				logEl.textContent = d.log || '等待输出...';
				logEl.scrollTop = logEl.scrollHeight;
				if (d.running) {
					stEl.textContent = '⏳ 正在执行中...';
					stEl.style.color = '#2563eb';
				} else {
					clearInterval(_dshPollTimer);
					_dshPollTimer = null;
					if (d.exit_code === '0') {
						stEl.textContent = '✅ 执行成功';
						stEl.style.color = '#16a34a';
						dshShowMsg('dsh-action-msg', 'ok', '运行环境安装/升级已完成！服务正在启动，稍后可点击「打开 Web UI」。');
					} else {
						stEl.textContent = '❌ 退出码: ' + (d.exit_code || '未知');
						stEl.style.color = '#dc2626';
						dshShowMsg('dsh-action-msg', 'err', '任务执行失败，请检查下方日志输出。');
					}
					if (window.dshRefreshStatus) window.dshRefreshStatus();
				}
			} catch (e) {}
		});
	}
	pollOnce();
	_dshPollTimer = setInterval(pollOnce, 2000);
}

function dshStartInstall(op) {
	var params = { action: op };
	if (op === 'setup') {
		params.channel = document.getElementById('dsh-inp-channel').value;
		params.pin_version = document.getElementById('dsh-inp-pin').value.trim();
		params.install_path = document.getElementById('dsh-inp-path').value.trim() || '/opt';
		params.npm_registry = document.getElementById('dsh-inp-registry').value.trim();
		dshCloseSetupModal();
	}
	dshShowMsg('dsh-action-msg', 'info', '正在启动后台任务 (' + op + ')...');
	dshPost(dshUrls.ctl, params, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-action-msg', 'err', err || (r && r.message) || '启动后台任务失败');
			return;
		}
		dshPollSetupLog(op === 'upgrade' ? '📋 DeepSeek Harness 升级日志' : '📋 DeepSeek Harness 安装日志');
	});
}

function dshCheckUpdate() {
	var box = document.getElementById('dsh-update-box');
	box.style.display = 'block';
	box.innerHTML = '<div class="dsh-msg dsh-msg-info" style="display:block;">⏳ 正在查询 npm 上游版本...</div>';
	(new XHR()).get(dshUrls.checkUpd, null, function(x) {
		try {
			var d = JSON.parse(x.responseText);
			if (!d.upstreamOk) {
				box.innerHTML = '<div class="dsh-msg dsh-msg-err" style="display:block;">❌ 无法连接 npm 源查询版本（请确认已安装 Node.js 且网络正常）。</div>';
				return;
			}
			var target = d[d.channel] || d.latest || '-';
			var cur = d.installed || '未安装';
			var html = '<div class="dsh-msg dsh-msg-info" style="display:block;">';
			html += '<strong>版本检查结果</strong>：当前已安装 <code>' + dshEsc(cur) + '</code>';
			html += ' | 通道 <code>' + dshEsc(d.channel || 'latest') + '</code> 最新: <code>' + dshEsc(target) + '</code>';
			html += ' (latest: ' + dshEsc(d.latest || '-') + ', alpha: ' + dshEsc(d.alpha || '-') + ')';
			if (cur !== target) {
				html += ' &nbsp;<button class="btn cbi-button cbi-button-apply" type="button" onclick="dshStartInstall(\'upgrade\')" style="margin-left:8px;">⬆️ 立即升级到 ' + dshEsc(target) + '</button>';
			} else {
				html += ' — 已是最新版本。';
			}
			html += '</div>';
			box.innerHTML = html;
		} catch (e) {
			box.innerHTML = '<div class="dsh-msg dsh-msg-err" style="display:block;">❌ 版本检查响应异常</div>';
		}
	});
}

function dshUninstall() {
	if (!confirm('确认卸载 DeepSeek Harness 运行环境吗？\n\n这会停止服务并删除 /opt/deepseek-harness 下的 Node.js、程序与数据目录（建议先备份）。')) {
		return;
	}
	dshShowMsg('dsh-action-msg', 'info', '正在卸载运行环境...');
	dshPost(dshUrls.uninstall, {}, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-action-msg', 'err', err || (r && r.message) || '卸载失败');
		} else {
			dshShowMsg('dsh-action-msg', 'ok', r.message || '卸载完成');
			if (window.dshRefreshStatus) window.dshRefreshStatus();
		}
	});
}

function dshOpenBackupModal() {
	document.getElementById('dsh-backup-modal').style.display = 'flex';
	dshLoadBackups();
}
function dshCloseBackupModal() {
	document.getElementById('dsh-backup-modal').style.display = 'none';
}

function dshFmtSize(bytes) {
	if (bytes < 1024) return bytes + ' B';
	if (bytes < 1048576) return (bytes / 1024).toFixed(1) + ' KB';
	return (bytes / 1048576).toFixed(2) + ' MB';
}

function dshLoadBackups() {
	var box = document.getElementById('dsh-bk-list');
	box.textContent = '加载中...';
	(new XHR()).get(dshUrls.bkList, null, function(x) {
		try {
			var d = JSON.parse(x.responseText);
			var list = (d && d.backups) || [];
			if (!list.length) {
				box.innerHTML = '<div class="dsh-tip">暂无备份记录。</div>';
				return;
			}
			var html = '<table class="dsh-bk-table"><thead><tr><th>文件名</th><th>大小</th><th>操作</th></tr></thead><tbody>';
			for (var i = 0; i < list.length; i++) {
				var it = list[i];
				html += '<tr><td><code>' + dshEsc(it.name) + '</code></td><td>' + dshFmtSize(it.size || 0) + '</td><td style="white-space:nowrap;">';
				html += '<button class="btn cbi-button" type="button" onclick="dshDownloadBackup(\'' + dshEsc(it.name) + '\')" style="margin-right:4px;">下载</button>';
				html += '<button class="btn cbi-button cbi-button-apply" type="button" onclick="dshRestoreBackup(\'' + dshEsc(it.name) + '\')" style="margin-right:4px;">恢复</button>';
				html += '<button class="btn cbi-button cbi-button-remove" type="button" onclick="dshDeleteBackup(\'' + dshEsc(it.name) + '\')">删除</button>';
				html += '</td></tr>';
			}
			html += '</tbody></table>';
			box.innerHTML = html;
		} catch (e) {
			box.textContent = '读取备份列表失败';
		}
	});
}

function dshCreateBackup(includeSessions) {
	dshShowMsg('dsh-bk-msg', 'info', '正在创建备份...');
	dshPost(dshUrls.bkCreate, { include_sessions: includeSessions ? '1' : '0' }, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-bk-msg', 'err', err || (r && r.message) || '创建备份失败');
		} else {
			dshShowMsg('dsh-bk-msg', 'ok', r.message);
			dshLoadBackups();
		}
	});
}

function dshDownloadBackup(name) {
	var form = document.createElement('form');
	form.method = 'POST';
	form.action = dshUrls.bkDownload;
	form.style.display = 'none';
	var t = document.createElement('input');
	t.type = 'hidden';
	t.name = 'token';
	t.value = dshCsrf;
	var n = document.createElement('input');
	n.type = 'hidden';
	n.name = 'name';
	n.value = name;
	form.appendChild(t);
	form.appendChild(n);
	document.body.appendChild(form);
	form.submit();
	setTimeout(function() {
		if (form.parentNode) form.parentNode.removeChild(form);
	}, 1500);
}

function dshRestoreBackup(name) {
	if (!confirm('确认从备份 ' + name + ' 恢复吗？当前配置会先自动留存 pre-restore 备份。')) return;
	dshShowMsg('dsh-bk-msg', 'info', '正在恢复备份并重启服务...');
	dshPost(dshUrls.bkRestore, { name: name }, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-bk-msg', 'err', err || (r && r.message) || '恢复失败');
		} else {
			dshShowMsg('dsh-bk-msg', 'ok', r.message);
			dshLoadBackups();
			if (window.dshRefreshStatus) setTimeout(window.dshRefreshStatus, 1500);
		}
	});
}

function dshDeleteBackup(name) {
	if (!confirm('确认删除备份 ' + name + ' 吗？')) return;
	dshPost(dshUrls.bkDelete, { name: name }, function(err, r) {
		if (err || !r || r.status !== 'ok') {
			dshShowMsg('dsh-bk-msg', 'err', err || (r && r.message) || '删除失败');
		} else {
			dshShowMsg('dsh-bk-msg', 'ok', r.message);
			dshLoadBackups();
		}
	});
}

function dshUploadBackup() {
	var fileEl = document.getElementById('dsh-bk-file');
	if (!fileEl.files || !fileEl.files.length) {
		dshShowMsg('dsh-bk-msg', 'err', '请先选择备份文件');
		return;
	}
	var fd = new FormData();
	fd.append('token', dshCsrf);
	fd.append('backup_file', fileEl.files[0]);
	var xhr = new XMLHttpRequest();
	xhr.open('POST', dshUrls.bkUpload, true);
	xhr.onload = function() {
		try {
			var r = JSON.parse(xhr.responseText);
			if (r.status === 'ok') {
				dshShowMsg('dsh-bk-msg', 'ok', r.message);
				fileEl.value = '';
				dshLoadBackups();
			} else {
				dshShowMsg('dsh-bk-msg', 'err', r.message || '上传失败');
			}
		} catch (e) {
			dshShowMsg('dsh-bk-msg', 'err', '上传响应异常');
		}
	};
	dshShowMsg('dsh-bk-msg', 'info', '正在上传并校验备份包...');
	xhr.send(fd);
}

// 如果刷新页面时后台仍在安装，自动展开实时日志
window.dshOnStatusUpdate = function(d) {
	if (d && d.setup_running && !_dshPollTimer) {
		dshPollSetupLog('📋 后台安装 / 升级正在进行');
	}
};
//]]></script>
]=]

	return table.concat(h, "\n")
end

return m
