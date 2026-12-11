-- luci-app-deepseek-harness — 统一路径规范化与安全白名单
local M = {}

function M.shellquote(value)
	return "'" .. tostring(value or ""):gsub("'", "'\\''") .. "'"
end

function M.normalize_install_path(value)
	local raw = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
	if raw == "" then raw = "/opt" end
	if raw:sub(1, 1) ~= "/" then return nil end
	if raw:match("[%s'\"`$;&|<>()]") then return nil end
	if raw == "/" then return nil end

	local unsafe = {
		"proc", "sys", "dev", "tmp", "var", "etc",
		"usr", "bin", "sbin", "lib", "rom", "overlay"
	}
	for _, name in ipairs(unsafe) do
		if raw == "/" .. name or raw:match("^/" .. name .. "/") then
			return nil
		end
	end

	if raw:match("/deepseek%-harness$") then
		raw = raw:gsub("/deepseek%-harness$", "")
	end
	if raw == "" or raw == "/" then return nil end
	return raw
end

function M.derive_paths(base_input)
	local base = M.normalize_install_path(base_input) or "/opt"
	local root = base .. "/deepseek-harness"
	return {
		install_path = base,
		dsh_root = root,
		node_base = root .. "/node",
		node_bin = root .. "/node/bin/node",
		npm_bin = root .. "/node/bin/npm",
		dsh_global = root .. "/global",
		dsh_data = root .. "/data",
		dsh_home = root .. "/data/.dsh",
		dsh_agents = root .. "/data/.agents",
		workspace = root .. "/workspace",
		backup_dir = root .. "/backups"
	}
end

function M.is_safe_root(value)
	local v = tostring(value or "")
	if v == "/deepseek-harness" or v == "/opt/deepseek-harness" or v == "/overlay/upper/opt/deepseek-harness" then
		return true
	end
	return v:match("^/mnt/[^/]+/deepseek%-harness$") ~= nil
		or v:match("^/media/[^/]+/deepseek%-harness$") ~= nil
		or v:match("^/srv/[^/]+/deepseek%-harness$") ~= nil
end

return M
