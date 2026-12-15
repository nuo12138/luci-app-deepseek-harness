-- luci-app-deepseek-harness — LuCI Controller
module("luci.controller.deepseek-harness", package.seeall)

local fs = require "nixio.fs"
local sys = require "luci.sys"
local http = require "luci.http"
local jsonc = require "luci.jsonc"
local uci_mod = require "luci.model.uci"
local dsh_paths = require "deepseek_harness.paths"
local dsh_backup = require "deepseek_harness.backup"

local shellquote = dsh_paths.shellquote

local function get_paths(override_base)
	local uci = uci_mod.cursor()
	local base = override_base or uci:get("deepseek-harness", "main", "install_path") or "/opt"
	return dsh_paths.derive_paths(base)
end

local function read_file(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local content = f:read("*a")
	f:close()
	return content
end

local function find_dsh_entry(p)
	local cands = {
		p.dsh_global .. "/lib/node_modules/@deepseek-ai/dsh/lib/bin.js",
		p.dsh_global .. "/node_modules/@deepseek-ai/dsh/lib/bin.js",
		p.node_base .. "/lib/node_modules/@deepseek-ai/dsh/lib/bin.js"
	}
	for _, c in ipairs(cands) do
		if fs.access(c) then return c end
	end
	return nil
end

local function get_dsh_pid()
	-- 直接遍历 /proc/<pid>/cmdline，只匹配真实运行的 node 进程，避免 pgrep -f 误匹配自身 sh -c 子进程
	local entries = fs.dir("/proc")
	if entries then
		for name in entries do
			if name:match("^%d+$") then
				local cmdline = read_file("/proc/" .. name .. "/cmdline")
				if cmdline and cmdline:find("@deepseek-ai/dsh/lib/bin.js", 1, true) then
					local argv0 = cmdline:match("^([^%z]+)") or ""
					if argv0:match("node$") then
						local stat = read_file("/proc/" .. name .. "/stat") or ""
						local state = stat:match("%)%s+(%S)")
						if state ~= "Z" then
							return name
						end
					end
				end
			end
		end
	end
	return nil
end

local function check_port_listening(port)
	local p = tonumber(port) or 3080
	local cmd = string.format(
		"(ss -tuln 2>/dev/null || netstat -tuln 2>/dev/null) | grep -qE '(:%d[[:space:]]|:%d$)' && echo 1 || echo 0",
		p, p
	)
	return (sys.exec(cmd) or ""):match("1") ~= nil
end

local function get_process_memory_kb(pid)
	if not pid then return 0 end
	local status = read_file("/proc/" .. pid .. "/status")
	if not status then return 0 end
	local rss = status:match("VmRSS:%s*(%d+)%s*kB")
	return tonumber(rss) or 0
end

local function get_process_uptime(pid)
	if not pid then return nil end
	local stat = read_file("/proc/" .. pid .. "/stat")
	local uptime_raw = read_file("/proc/uptime")
	if not stat or not uptime_raw then return nil end
	local sys_up = tonumber(uptime_raw:match("^([%d%.]+)"))
	local rest = stat:match("%)%s+(.*)$")
	if not sys_up or not rest then return nil end
	local fields = {}
	for tok in rest:gmatch("%S+") do
		fields[#fields + 1] = tok
	end
	-- field 20 after ')' is starttime (22nd overall)
	local start_ticks = tonumber(fields[20])
	if not start_ticks then return nil end
	local secs = math.floor(sys_up - (start_ticks / 100))
	if secs < 0 then secs = 0 end
	local d = math.floor(secs / 86400)
	local h = math.floor((secs % 86400) / 3600)
	local m = math.floor((secs % 3600) / 60)
	local s = secs % 60
	if d > 0 then
		return string.format("%d天 %d小时 %d分", d, h, m)
	elseif h > 0 then
		return string.format("%d小时 %d分 %d秒", h, m, s)
	elseif m > 0 then
		return string.format("%d分 %d秒", m, s)
	else
		return string.format("%d秒", s)
	end
end

local function get_launch_url()
	local raw = read_file("/tmp/deepseek-harness.log")
	if not raw then return nil end
	local last_url = nil
	for url in raw:gmatch("https?://[^%s\"'<>]+") do
		if url:find("token=") or url:find(":%d+/") then
			last_url = url
		end
	end
	return last_url
end

local function get_disk_free(path)
	local existing = path
	while existing and existing ~= "/" and not fs.access(existing) do
		existing = existing:match("^(.*)/[^/]+$") or "/"
	end
	local out = sys.exec("df -Ph " .. shellquote(existing or "/") .. " 2>/dev/null | awk 'NR==2 {print $4}'")
	local avail_kb = sys.exec("df -Pk " .. shellquote(existing or "/") .. " 2>/dev/null | awk 'NR==2 {print $4}'")
	return (out or ""):gsub("%s+", ""), tonumber((avail_kb or ""):match("(%d+)")) or 0
end

local function is_setup_running()
	local pid = (read_file("/tmp/dsh-setup.pid") or ""):match("^(%d+)")
	if not pid then return false end
	return fs.access("/proc/" .. pid) == true
end

function index()
	if not fs.access("/etc/config/deepseek-harness") then
		return
	end

	local page = entry({"admin", "services", "deepseek-harness"}, alias("admin", "services", "deepseek-harness", "basic"), _("DeepSeek Harness"), 60)
	page.dependent = false
	page.acl_depends = { "luci-app-deepseek-harness" }

	entry({"admin", "services", "deepseek-harness", "basic"}, cbi("deepseek-harness/basic"), _("概览与控制"), 10).leaf = true
	entry({"admin", "services", "deepseek-harness", "settings"}, cbi("deepseek-harness/settings"), _("服务与模型配置"), 20).leaf = true
	entry({"admin", "services", "deepseek-harness", "console"}, template("deepseek-harness/console"), _("Web 控制台"), 30).leaf = true
	entry({"admin", "services", "deepseek-harness", "logs"}, template("deepseek-harness/logs"), _("运行日志"), 40).leaf = true

	-- 只读 API
	entry({"admin", "services", "deepseek-harness", "status_api"}, call("action_status")).leaf = true
	entry({"admin", "services", "deepseek-harness", "setup_log"}, call("action_setup_log")).leaf = true
	entry({"admin", "services", "deepseek-harness", "service_log"}, call("action_service_log")).leaf = true
	entry({"admin", "services", "deepseek-harness", "check_system"}, call("action_check_system")).leaf = true
	entry({"admin", "services", "deepseek-harness", "check_update"}, call("action_check_update")).leaf = true
	entry({"admin", "services", "deepseek-harness", "backup_list"}, call("action_backup_list")).leaf = true

	-- 状态变更 / 敏感凭据 API (POST + CSRF)
	entry({"admin", "services", "deepseek-harness", "service_ctl"}, post("action_service_ctl")).leaf = true
	entry({"admin", "services", "deepseek-harness", "launch_url"}, post("action_launch_url")).leaf = true
	entry({"admin", "services", "deepseek-harness", "clear_log"}, post("action_clear_log")).leaf = true
	entry({"admin", "services", "deepseek-harness", "uninstall"}, post("action_uninstall")).leaf = true
	entry({"admin", "services", "deepseek-harness", "backup_create"}, post("action_backup_create")).leaf = true
	entry({"admin", "services", "deepseek-harness", "backup_restore"}, post("action_backup_restore")).leaf = true
	entry({"admin", "services", "deepseek-harness", "backup_delete"}, post("action_backup_delete")).leaf = true
	entry({"admin", "services", "deepseek-harness", "backup_download"}, post("action_backup_download")).leaf = true
	-- multipart 上传需在解析表单前注册 setfilehandler，函数内部显式校验 POST 与 CSRF token
	entry({"admin", "services", "deepseek-harness", "backup_upload"}, call("action_backup_upload")).leaf = true
end

function action_status()
	local uci = uci_mod.cursor()
	local p = get_paths()
	local enabled = uci:get("deepseek-harness", "main", "enabled") or "0"
	local port = tonumber(uci:get("deepseek-harness", "main", "port") or "3080") or 3080
	local bind_mode = uci:get("deepseek-harness", "main", "bind_mode") or "lan"
	local api_key = uci:get("deepseek-harness", "main", "api_key") or ""

	local pid = get_dsh_pid()
	local listening = check_port_listening(port)
	local running = (pid ~= nil and listening)
	local starting = (pid ~= nil and not listening)

	local meta = {}
	local meta_raw = read_file("/var/run/deepseek-harness/runtime.json")
	if meta_raw then
		meta = jsonc.parse(meta_raw) or {}
	end

	local node_ver = ""
	if fs.access(p.node_bin) then
		node_ver = (sys.exec(shellquote(p.node_bin) .. " --version 2>/dev/null") or ""):gsub("%s+", "")
	end

	local dsh_entry = find_dsh_entry(p)
	local dsh_ver = ""
	if dsh_entry then
		local pkg_json = dsh_entry:gsub("/lib/bin%.js$", "/package.json")
		local pkg_raw = read_file(pkg_json)
		if pkg_raw then
			local pkg = jsonc.parse(pkg_raw)
			if type(pkg) == "table" and pkg.version then
				dsh_ver = tostring(pkg.version)
			end
		end
	end

	local plugin_ver = (read_file("/usr/share/deepseek-harness/VERSION") or "1.0.0"):gsub("%s+", "")
	local disk_free, disk_kb = get_disk_free(p.install_path)
	local has_cred_file = fs.access(p.dsh_home .. "/.credentials.yaml") == true
	local launch_url = get_launch_url()

	local arch = (sys.exec("uname -m 2>/dev/null") or ""):gsub("%s+", "")

	http.prepare_content("application/json")
	http.write_json({
		enabled = enabled,
		running = running,
		starting = starting,
		pid = pid or "",
		port = port,
		bind_mode = bind_mode,
		bind_host = meta.bind_host or "",
		public_url = meta.public_url or (uci:get("deepseek-harness", "main", "public_url") or ""),
		tls = meta.tls == true,
		workspace = meta.workspace or (uci:get("deepseek-harness", "main", "workspace_dir") ~= "" and uci:get("deepseek-harness", "main", "workspace_dir") or p.workspace),
		run_user = meta.run_user or (uci:get("deepseek-harness", "main", "run_user") or "dsh"),
		memory_kb = get_process_memory_kb(pid),
		uptime = get_process_uptime(pid) or "",
		node_version = node_ver,
		dsh_version = dsh_ver,
		dsh_installed = (dsh_entry ~= nil and node_ver ~= ""),
		plugin_version = plugin_ver,
		install_path = p.dsh_root,
		install_base = p.install_path,
		disk_free = disk_free,
		disk_free_mb = math.floor(disk_kb / 1024),
		has_api_key = (api_key ~= "" or has_cred_file),
		has_launch_url = (launch_url ~= nil and launch_url ~= ""),
		setup_running = is_setup_running(),
		arch = arch
	})
end

function action_launch_url()
	local url = get_launch_url()
	local pid = get_dsh_pid()
	http.prepare_content("application/json")
	if url and url ~= "" then
		http.write_json({ status = "ok", running = (pid ~= nil), url = url })
	else
		http.write_json({ status = "error", running = (pid ~= nil), message = "尚未捕获到登录链接，请先启动服务并等待 10~30 秒初始化完成。" })
	end
end

function action_service_ctl()
	local action = http.formvalue("action") or ""
	local uci = uci_mod.cursor()

	if action == "start" then
		uci:set("deepseek-harness", "main", "enabled", "1")
		uci:commit("deepseek-harness")
		sys.exec("/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true")
		sys.exec("/etc/init.d/deepseek-harness start >/dev/null 2>&1 &")
		http.prepare_content("application/json")
		http.write_json({ status = "ok", message = "正在启动 DeepSeek Harness 服务..." })
		return
	elseif action == "stop" then
		sys.exec("/etc/init.d/deepseek-harness stop >/dev/null 2>&1")
		-- 等待 node 进程响应 SIGTERM 优雅退出（最多约 3 秒），避免状态短暂误显为初始化中
		for _ = 1, 10 do
			if not get_dsh_pid() then break end
			sys.exec("usleep 300000 2>/dev/null || sleep 1")
		end
		http.prepare_content("application/json")
		http.write_json({ status = "ok", message = "已停止 DeepSeek Harness 服务" })
		return
	elseif action == "restart" then
		uci:set("deepseek-harness", "main", "enabled", "1")
		uci:commit("deepseek-harness")
		sys.exec("/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true")
		sys.exec("/etc/init.d/deepseek-harness restart >/dev/null 2>&1 &")
		http.prepare_content("application/json")
		http.write_json({ status = "ok", message = "正在重启 DeepSeek Harness 服务..." })
		return
	elseif action == "setup" or action == "upgrade" or action == "node" then
		if is_setup_running() then
			http.prepare_content("application/json")
			http.write_json({ status = "error", message = "已有安装/升级任务正在后台运行，请等待完成。" })
			return
		end

		local req_path = http.formvalue("install_path")
		local req_channel = http.formvalue("channel")
		local req_pin = http.formvalue("pin_version")
		local req_registry = http.formvalue("npm_registry")

		if req_path and req_path ~= "" then
			local norm = dsh_paths.normalize_install_path(req_path)
			if not norm then
				http.prepare_content("application/json")
				http.write_json({ status = "error", message = "安装路径不合法，请填写如 /opt 或 /mnt/data 的绝对路径。" })
				return
			end
			uci:set("deepseek-harness", "main", "install_path", norm)
		end

		if req_channel and (req_channel == "latest" or req_channel == "next" or req_channel == "alpha") then
			uci:set("deepseek-harness", "main", "channel", req_channel)
		end

		if req_pin ~= nil then
			local clean_pin = tostring(req_pin):gsub("%s+", ""):gsub("^v", "")
			if clean_pin ~= "" and not clean_pin:match("^[%w%.%-]+$") then
				http.prepare_content("application/json")
				http.write_json({ status = "error", message = "版本号格式不合法" })
				return
			end
			uci:set("deepseek-harness", "main", "pin_version", clean_pin)
		end

		if req_registry and req_registry ~= "" then
			if not req_registry:match("^https?://[^%s'\"`]+$") then
				http.prepare_content("application/json")
				http.write_json({ status = "error", message = "npm 镜像地址格式不合法" })
				return
			end
			uci:set("deepseek-harness", "main", "npm_registry", req_registry)
		end
		uci:commit("deepseek-harness")

		local cmd = string.format(
			"sh -c 'echo $$ > /tmp/dsh-setup.pid; rm -f /tmp/dsh-setup.exit; /usr/bin/dsh-env %s > /tmp/dsh-setup.log 2>&1; echo $? > /tmp/dsh-setup.exit; rm -f /tmp/dsh-setup.pid' >/dev/null 2>&1 &",
			action
		)
		sys.exec(cmd)
		http.prepare_content("application/json")
		http.write_json({ status = "ok", message = "后台任务已启动 (" .. action .. ")" })
		return
	end

	http.prepare_content("application/json")
	http.write_json({ status = "error", message = "未知操作: " .. tostring(action) })
end

function action_setup_log()
	local running = is_setup_running()
	local log = read_file("/tmp/dsh-setup.log") or ""
	local exit_code = (read_file("/tmp/dsh-setup.exit") or ""):gsub("%s+", "")
	http.prepare_content("application/json")
	http.write_json({
		running = running,
		exit_code = exit_code,
		log = log
	})
end

function action_service_log()
	local lines = tonumber(http.formvalue("lines") or "200") or 200
	if lines < 20 then lines = 20 end
	if lines > 1000 then lines = 1000 end
	local raw = sys.exec("tail -n " .. tostring(lines) .. " /tmp/deepseek-harness.log 2>/dev/null") or ""
	-- 脱敏日志中的一次性 token 参数，防止误截屏泄露
	local masked = raw:gsub("([?&]token=)[^%s&\"']+", "%1***REDACTED***")
	http.prepare_content("application/json")
	http.write_json({ log = masked })
end

function action_clear_log()
	local target = http.formvalue("target") or "service"
	if target == "setup" then
		sys.exec(": > /tmp/dsh-setup.log 2>/dev/null || true")
	else
		sys.exec(": > /tmp/deepseek-harness.log 2>/dev/null || true")
	end
	http.prepare_content("application/json")
	http.write_json({ status = "ok", message = "日志已清空" })
end

function action_check_system()
	local req = http.formvalue("install_path")
	local norm = dsh_paths.normalize_install_path(req)
	http.prepare_content("application/json")
	if not norm then
		http.write_json({ ok = false, message = "路径不合法，请填写如 /opt 或 /mnt/data" })
		return
	end
	local disk_free, disk_kb = get_disk_free(norm)
	local free_mb = math.floor(disk_kb / 1024)
	local arch = (sys.exec("uname -m 2>/dev/null") or ""):gsub("%s+", "")
	local mem_mb = tonumber((sys.exec("awk '/MemTotal:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null") or ""):match("(%d+)")) or 0
	local arch_ok = (arch == "aarch64" or arch == "x86_64" or arch == "arm64")
	http.write_json({
		ok = arch_ok and (free_mb >= 450),
		normalized_path = norm,
		dsh_root = norm .. "/deepseek-harness",
		disk_free = disk_free,
		disk_free_mb = free_mb,
		arch = arch,
		arch_ok = arch_ok,
		mem_mb = mem_mb
	})
end

function action_check_update()
	local raw = sys.exec("/usr/bin/dsh-env versions 2>/dev/null") or ""
	local parsed = jsonc.parse(raw)
	http.prepare_content("application/json")
	if type(parsed) == "table" then
		http.write_json(parsed)
	else
		http.write_json({ upstreamOk = false, message = "版本查询失败" })
	end
end

function action_uninstall()
	if is_setup_running() then
		http.prepare_content("application/json")
		http.write_json({ status = "error", message = "安装/升级任务正在运行，请稍后再卸载。" })
		return
	end
	local p = get_paths()
	if not dsh_paths.is_safe_root(p.dsh_root) then
		http.prepare_content("application/json")
		http.write_json({ status = "error", message = "安全保护：拒绝卸载非白名单路径 " .. p.dsh_root })
		return
	end
	local rc = sys.call("/usr/bin/dsh-env uninstall >/tmp/dsh-setup.log 2>&1")
	http.prepare_content("application/json")
	if rc == 0 then
		http.write_json({ status = "ok", message = "已卸载运行环境: " .. p.dsh_root })
	else
		http.write_json({ status = "error", message = "卸载失败，请查看安装日志" })
	end
end

function action_backup_list()
	local p = get_paths()
	http.prepare_content("application/json")
	http.write_json({ status = "ok", backups = dsh_backup.list_backups(p.backup_dir) })
end

function action_backup_create()
	local p = get_paths()
	local include_sessions = (http.formvalue("include_sessions") == "1")
	local item, err = dsh_backup.create_backup(p, include_sessions)
	http.prepare_content("application/json")
	if item then
		http.write_json({ status = "ok", backup = item, message = "备份创建成功: " .. item.name })
	else
		http.write_json({ status = "error", message = err or "备份失败" })
	end
end

function action_backup_restore()
	local p = get_paths()
	local name = http.formvalue("name") or ""
	local ok, err = dsh_backup.restore_backup(p, name)
	http.prepare_content("application/json")
	if ok then
		http.write_json({ status = "ok", message = "已恢复备份: " .. name })
	else
		http.write_json({ status = "error", message = err or "恢复失败" })
	end
end

function action_backup_delete()
	local p = get_paths()
	local name = http.formvalue("name") or ""
	local ok, err = dsh_backup.delete_backup(p, name)
	http.prepare_content("application/json")
	if ok then
		http.write_json({ status = "ok", message = "已删除备份: " .. name })
	else
		http.write_json({ status = "error", message = err or "删除失败" })
	end
end

function action_backup_download()
	local p = get_paths()
	local name = dsh_backup.safe_backup_name(http.formvalue("name") or "")
	if not name then
		http.status(400, "Bad Request")
		http.write("Invalid backup filename")
		return
	end
	local path = p.backup_dir .. "/" .. name
	if not fs.access(path) then
		http.status(404, "Not Found")
		http.write("Backup not found")
		return
	end
	local st = fs.stat(path)
	local f = io.open(path, "rb")
	if not f then
		http.status(404, "Not Found")
		http.write("Backup not found")
		return
	end
	http.header("Content-Disposition", 'attachment; filename="' .. name .. '"')
	http.header("Cache-Control", "no-store")
	if st and st.size then
		http.header("Content-Length", tostring(st.size))
	end
	http.prepare_content("application/gzip")
	-- OpenWrt 23.05+ (ucode LuCI) 下 luci.http.write() 会整包缓冲在内存，优先流式写出避免大备份 OOM/超时
	local use_ucode_stream = (_G.L and _G.L.http and _G.L.http.write ~= nil)
	while true do
		local chunk = f:read(65536)
		if not chunk then break end
		if use_ucode_stream then
			_G.L.http:write(chunk)
		else
			http.write(chunk)
		end
	end
	f:close()
end

function action_backup_upload()
	local dispatcher = require "luci.dispatcher"
	if http.getenv("REQUEST_METHOD") ~= "POST" then
		http.status(405, "Method Not Allowed")
		http.prepare_content("application/json")
		http.write_json({ status = "error", message = "仅允许 POST 请求" })
		return
	end

	local p = get_paths()
	sys.exec("mkdir -p " .. shellquote(p.backup_dir))
	local tmp_file = "/tmp/dsh-upload-" .. tostring(os.time()) .. ".tar.gz"
	local fp = nil
	local total = 0
	local max_size = 200 * 1024 * 1024 -- 200MB

	http.setfilehandler(function(meta, chunk, eof)
		if not fp and meta and meta.name == "backup_file" then
			fp = io.open(tmp_file, "wb")
		end
		if fp and chunk then
			total = total + #chunk
			if total <= max_size then
				fp:write(chunk)
			end
		end
		if eof and fp then
			fp:close()
			fp = nil
		end
	end)

	-- 触发表单解析并校验 CSRF token
	local req_token = http.formvalue("token") or ""
	local expected_token = (dispatcher.context and dispatcher.context.authtoken) or ""
	if expected_token ~= "" and req_token ~= expected_token then
		fs.unlink(tmp_file)
		http.status(403, "Forbidden")
		http.prepare_content("application/json")
		http.write_json({ status = "error", message = "CSRF 校验失败，请刷新页面后重试" })
		return
	end

	local _ = http.formvalue("backup_file")

	http.prepare_content("application/json")
	if total == 0 or not fs.access(tmp_file) then
		fs.unlink(tmp_file)
		http.write_json({ status = "error", message = "未收到上传文件" })
		return
	end
	if total > max_size then
		fs.unlink(tmp_file)
		http.write_json({ status = "error", message = "备份文件超过 200MB 限制" })
		return
	end

	local ok, err = dsh_backup.validate_archive(tmp_file)
	if not ok then
		fs.unlink(tmp_file)
		http.write_json({ status = "error", message = "备份校验失败: " .. tostring(err) })
		return
	end

	local dest_name = os.date("%Y%m%d-%H%M%S") .. "-uploaded-dsh-backup.tar.gz"
	local dest = p.backup_dir .. "/" .. dest_name
	sys.exec("mv " .. shellquote(tmp_file) .. " " .. shellquote(dest))
	http.write_json({ status = "ok", name = dest_name, message = "上传成功: " .. dest_name })
end
