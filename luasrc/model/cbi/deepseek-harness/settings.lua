-- luci-app-deepseek-harness — 服务与模型配置 CBI
local sys = require "luci.sys"
local dsh_paths = require "deepseek_harness.paths"

m = Map("deepseek-harness", "服务与模型配置",
	"配置 DeepSeek Harness 的监听地址、端口、/opt 安装目录、DeepSeek API Key、代理与反向代理选项。保存并应用后将自动重载服务。")

-- 移动端响应式样式修复 (解决 Argon 主题下密码框错位与说明文字溢出)
m:section(SimpleSection).template = "deepseek-harness/settings_style"

s = m:section(NamedSection, "main", "deepseek_harness", "基本设置")
s.anonymous = false
s.addremove = false

o = s:option(Flag, "enabled", "启用服务", "勾选后将随路由器开机自启并托管 DeepSeek Harness Web 服务。")
o.rmempty = false

o = s:option(Value, "install_path", "安装基础目录",
	"默认 /opt，程序、Node.js 运行时和数据会安装在 <目录>/deepseek-harness 下。")
o.default = "/opt"
o.placeholder = "/opt"
o.validate = function(self, value)
	local norm = dsh_paths.normalize_install_path(value)
	if not norm then
		return nil, "请输入合法绝对路径（如 /opt 或 /mnt/data），禁止使用系统目录或包含空格"
	end
	return norm
end

o = s:option(Value, "workspace_dir", "默认工作区目录",
	"留空则默认使用 <安装目录>/deepseek-harness/workspace。")
o.placeholder = "/opt/deepseek-harness/workspace"

o = s:option(ListValue, "bind_mode", "监听模式",
	"注意：DeepSeek Harness 禁止绑定 0.0.0.0/:: 通配地址。局域网访问请选「自动绑定 LAN 口 IP」。")
o:value("lan", "自动绑定 LAN 口 IP（推荐，局域网可访问）")
o:value("loopback", "仅本地回环 127.0.0.1（搭配反向代理或 SSH 隧道）")
o:value("custom", "指定具体 IP 地址")
o.default = "lan"

o = s:option(Value, "bind_host", "自定义监听 IP",
	"必须是路由器某个网卡的具体 IPv4 或 IPv6 地址，不可填写 0.0.0.0 或 ::。")
o:depends("bind_mode", "custom")
o.placeholder = "192.168.1.1"
o.validate = function(self, value)
	local v = tostring(value or ""):gsub("%s+", ""):lower()
	if v == "" then return "" end
	if v == "0.0.0.0" or v == "::" or v == "[::]" or v == "::ffff:0.0.0.0" or v == "*" then
		return nil, "dsh web 安全策略禁止绑定通配地址 (0.0.0.0 / ::)，请填写具体网卡 IP"
	end
	return value
end

o = s:option(Value, "port", "Web UI 端口")
o.datatype = "port"
o.default = "3080"
o.placeholder = "3080"

-- 模型与网络代理
s2 = m:section(NamedSection, "main", "deepseek_harness", "模型与网络代理")
s2.anonymous = false
s2.addremove = false

o = s2:option(Value, "api_key", "DeepSeek API Key（可选）",
	"填写后通过受控环境变量 DEEPSEEK_API_KEY 注入服务；也可留空，直接在 Web UI「Settings → Models」中配置 DeepSeek 或第三方/自定义模型。")
o.password = true
o.placeholder = "sk-..."

o = s2:option(Value, "http_proxy", "HTTP 代理（可选）",
	"同时作用于 dsh-env 安装过程与 DeepSeek Harness 出站请求。")
o.placeholder = "http://127.0.0.1:7890"

o = s2:option(Value, "https_proxy", "HTTPS 代理（可选）")
o.placeholder = "http://127.0.0.1:7890"

o = s2:option(Value, "no_proxy", "跳过代理列表 (NO_PROXY)")
o.default = "localhost,127.0.0.1,::1"
o.placeholder = "localhost,127.0.0.1,::1"

-- 反向代理与 HTTPS
s3 = m:section(NamedSection, "main", "deepseek_harness", "反向代理与 HTTPS（高级）")
s3.anonymous = false
s3.addremove = false

o = s3:option(Value, "public_url", "对外访问地址 (--public-url)",
	"通过 Nginx/Caddy 等反向代理发布时填写，例如 https://dsh.example.com/。")
o.placeholder = "https://dsh.example.com/"

o = s3:option(Value, "trusted_hosts", "受信任 Host 列表 (--trusted-host)",
	"多个域名/IP 用逗号或空格分隔（如 router.lan,dsh.example.com），用于通过 /api 浏览器信任护栏。")
o.placeholder = "router.lan,dsh.example.com"

o = s3:option(Value, "tls_cert", "HTTPS 证书链路径 (--tls-cert)",
	"如需由 dsh 直接提供 HTTPS，请同时填写 PEM 证书链与私钥路径。")
o.placeholder = "/etc/ssl/dsh-fullchain.pem"

o = s3:option(Value, "tls_key", "HTTPS 私钥路径 (--tls-key)")
o.placeholder = "/etc/ssl/dsh-privkey.pem"

-- 运行时与版本管理
s4 = m:section(NamedSection, "main", "deepseek_harness", "运行时与 R4S 资源调优")
s4.anonymous = false
s4.addremove = false

o = s4:option(ListValue, "channel", "发布通道")
o:value("latest", "latest（默认推荐）")
o:value("next", "next（预览版）")
o:value("alpha", "alpha（前沿测试版）")
o.default = "latest"

o = s4:option(Value, "pin_version", "锁定版本（可选）", "留空跟随发布通道，填写如 0.2.2-rc.5 则锁定安装。")
o.placeholder = "留空自动跟随通道"

o = s4:option(Value, "node_version", "Node.js 版本", "DeepSeek Harness 0.3.0+ 要求 Node.js >= 24.22.3。")
o.default = "24.22.3"
o.placeholder = "24.22.3"

o = s4:option(Value, "npm_registry", "npm 镜像源")
o.default = "https://registry.npmmirror.com"
o.placeholder = "https://registry.npmmirror.com"

o = s4:option(Value, "max_old_space_mb", "Node.js V8 堆内存上限 (MB)",
	"NanoPi R4S 1GB 版建议 384~512（并开启 Swap）；R4S 4GB 版建议 768~1536；填 0 表示不限制。")
o.datatype = "uinteger"
o.default = "768"

o = s4:option(Flag, "telemetry_disabled", "禁用遥测上传 (DSH_TELEMETRY_MODE=DISABLED)",
	"推荐开启，关闭 OTel 遥测数据上报。")
o.default = "1"
o.rmempty = false

o = s4:option(ListValue, "run_user", "服务运行用户",
	"默认使用低权限 dsh 用户以保障路由器安全；若需要 Agent 直接管理路由器系统文件可切换为 root。")
o:value("dsh", "dsh（低权限用户，推荐）")
o:value("root", "root（完全系统权限，请谨慎启用）")
o.default = "dsh"

m.on_after_commit = function(self)
	local enabled = self.uci:get("deepseek-harness", "main", "enabled")
	if enabled == "1" then
		sys.exec("/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true")
		sys.exec("/etc/init.d/deepseek-harness restart >/dev/null 2>&1 &")
	else
		sys.exec("/etc/init.d/deepseek-harness stop >/dev/null 2>&1 || true")
		sys.exec("/etc/init.d/deepseek-harness disable >/dev/null 2>&1 || true")
	end
end

return m
