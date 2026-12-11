-- luci-app-deepseek-harness — 配置与数据备份恢复模块
local nixio = require "nixio"
local fs = require "nixio.fs"
local sys = require "luci.sys"
local paths = require "deepseek_harness.paths"

local M = {}

local function safe_backup_name(name)
	local s = tostring(name or "")
	if not s:match("^[%w%._%-]+%-dsh%-backup%.tar%.gz$") then
		return nil
	end
	if s:find("%.%.") or s:find("/") then
		return nil
	end
	return s
end

function M.list_backups(backup_dir)
	local list = {}
	if not fs.access(backup_dir) then return list end
	local entries = fs.dir(backup_dir)
	if not entries then return list end
	for name in entries do
		if safe_backup_name(name) then
			local full = backup_dir .. "/" .. name
			local st = fs.stat(full)
			if st and st.type == "reg" then
				list[#list + 1] = {
					name = name,
					size = st.size or 0,
					mtime = st.mtime or 0
				}
			end
		end
	end
	table.sort(list, function(a, b) return (a.mtime or 0) > (b.mtime or 0) end)
	return list
end

function M.create_backup(p, include_sessions)
	if not fs.access(p.dsh_home) then
		return nil, "数据目录不存在: " .. p.dsh_home
	end
	sys.exec("mkdir -p " .. paths.shellquote(p.backup_dir))

	local ts = os.date("%Y%m%d-%H%M%S")
	local kind = include_sessions and "full" or "config"
	local filename = ts .. "-" .. kind .. "-dsh-backup.tar.gz"
	local dest = p.backup_dir .. "/" .. filename

	local cmd
	if include_sessions then
		-- 完整备份：包含配置、凭据、插件配置与会话记录，排除可重建缓存
		cmd = "tar -czf " .. paths.shellquote(dest)
			.. " --exclude='.dsh/cache'"
			.. " -C " .. paths.shellquote(p.dsh_data) .. " .dsh 2>&1"
	else
		-- 仅配置与凭据：排除缓存、大体积会话日志和 node_modules
		cmd = "tar -czf " .. paths.shellquote(dest)
			.. " --exclude='.dsh/cache' --exclude='.dsh/sessions' --exclude='node_modules'"
			.. " -C " .. paths.shellquote(p.dsh_data) .. " .dsh 2>&1"
	end

	local out = sys.exec(cmd)
	local st = fs.stat(dest)
	if not st or (st.size or 0) == 0 then
		fs.unlink(dest)
		return nil, "创建备份失败: " .. tostring(out)
	end

	return {
		name = filename,
		size = st.size,
		mtime = st.mtime
	}, nil
end

function M.validate_archive(archive_path)
	local listing = sys.exec("tar -tzf " .. paths.shellquote(archive_path) .. " 2>/dev/null")
	if not listing or listing == "" then
		return false, "压缩包为空或格式损坏"
	end
	local count = 0
	for line in listing:gmatch("[^\r\n]+") do
		count = count + 1
		local clean = line:gsub("^%./", "")
		if clean:sub(1, 1) == "/" or clean:find("%.%.") then
			return false, "压缩包包含非法路径: " .. line
		end
		if clean ~= ".dsh" and clean ~= ".dsh/" and not clean:match("^%.dsh/") then
			return false, "压缩包包含 .dsh 目录之外的文件: " .. line
		end
	end
	if count == 0 then
		return false, "压缩包无有效条目"
	end
	return true, nil
end

function M.restore_backup(p, filename)
	local safe = safe_backup_name(filename)
	if not safe then
		return false, "无效的备份文件名"
	end
	local src = p.backup_dir .. "/" .. safe
	if not fs.access(src) then
		return false, "备份文件不存在"
	end

	local ok, err = M.validate_archive(src)
	if not ok then
		return false, err
	end

	-- 恢复前自动对当前配置留存一份 pre-restore 备份
	if fs.access(p.dsh_home) then
		local pre = p.backup_dir .. "/" .. os.date("%Y%m%d-%H%M%S") .. "-pre-restore-dsh-backup.tar.gz"
		sys.exec("tar -czf " .. paths.shellquote(pre)
			.. " --exclude='.dsh/cache' --exclude='node_modules'"
			.. " -C " .. paths.shellquote(p.dsh_data) .. " .dsh 2>/dev/null || true")
	end

	sys.exec("/etc/init.d/deepseek-harness stop >/dev/null 2>&1 || true")
	sys.exec("mkdir -p " .. paths.shellquote(p.dsh_data))
	local rc = sys.call("tar -xzf " .. paths.shellquote(src) .. " -C " .. paths.shellquote(p.dsh_data) .. " >/dev/null 2>&1")
	if rc ~= 0 then
		return false, "解压备份失败"
	end

	local uci = require "luci.model.uci".cursor()
	local run_user = uci:get("deepseek-harness", "main", "run_user") or "dsh"
	if run_user ~= "root" then
		sys.exec("chown -R " .. paths.shellquote(run_user .. ":" .. run_user) .. " " .. paths.shellquote(p.dsh_data) .. " 2>/dev/null || true")
	end
	if uci:get("deepseek-harness", "main", "enabled") == "1" then
		sys.exec("/etc/init.d/deepseek-harness start >/dev/null 2>&1 || true")
	end
	return true, nil
end

function M.delete_backup(p, filename)
	local safe = safe_backup_name(filename)
	if not safe then
		return false, "无效的备份文件名"
	end
	local target = p.backup_dir .. "/" .. safe
	if not fs.access(target) then
		return false, "备份文件不存在"
	end
	fs.unlink(target)
	return true, nil
end

M.safe_backup_name = safe_backup_name
return M
