# luci-app-deepseek-harness

[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

[DeepSeek Harness (`dsh`)](https://github.com/deepseek-ai/deepseek-harness) 的 OpenWrt / iStoreOS / ImmortalWrt **LuCI 管理插件**。

专为 **NanoPi R4S（ARMv8 / `aarch64` musl）** 及 `x86_64` 软路由移植适配，全部运行环境与数据默认隔离安装在 **`/opt/deepseek-harness`** 下，已在 **NanoPi R4S 4GB（OpenWrt + ucode LuCI / `luci-compat`）** 上实机验证通过（含 Web UI、模型对话及 `dshmarket` 社区插件市场）。

---

## 系统要求与安装依赖

### 1. 硬件与固件要求

| 项目 | 要求 / 建议 |
|---|---|
| **CPU 架构** | `aarch64`（ARMv8，如 NanoPi R4S）或 `x86_64`（不支持 32 位 ARM） |
| **C 库** | `musl`（OpenWrt 标准环境）或 `glibc`，自动检测 |
| **OpenWrt 版本** | OpenWrt 23.05 / 24.10 / 25.12 / iStoreOS / ImmortalWrt（支持 `opkg` `.ipk` 与 `apk` `.apk`，需 `luci-compat`） |
| **磁盘空间** | `/opt` 所在分区建议保留 **≥ 1.5 ~ 2 GB** 可用空间（安装峰值约 1 GB；R4S 请先完成 TF 卡扩容或挂载外置 ext4） |
| **内存要求** | **R4S 4GB 版**：直接安装运行无压力（推荐 V8 堆上限 `768 ~ 1536 MB`）<br>**R4S 1GB 版**：安装阶段（`npm install`）峰值可达 `450 ~ 850 MB`，**必须先开启 1.5 GB Swap**，运行阶段建议 V8 堆上限设为 `384 ~ 512 MB` |

### 2. 必需的系统依赖包（`opkg` / `apk`）

本项目共声明 **6 个必需依赖**（在线安装 `.ipk` / `.apk` 时包管理器会自动拉齐；离线或精简固件请手动提前安装）：

| 依赖包 | 是否必需 | 用途说明 |
|---|---|---|
| `luci-compat` | 必需 | OpenWrt 23.05 / 24.10 / 25.12 的 ucode LuCI 运行 Lua CBI 面板必需 |
| `luci-base` | 必需 | LuCI Web 后台基础框架（带 LuCI 的固件通常已内置） |
| `curl` | 必需 | `dsh-env` 下载 Node.js 运行时与 `SHASUMS256.txt` 校验文件 |
| `openssl-util` | 必需 | 校验 Node.js 安装包的 SHA256 哈希（系统无 `sha256sum` 时兜底） |
| `tar` | 必需 | 解压 Node.js 运行时及配置备份/恢复（避免精简 BusyBox tar 参数不全） |
| `libstdcpp6` | 必需 | **关键 C++ 运行库**，ARM64 musl 版 Node.js v24 与 `koffi.node` 均动态链接 `libstdc++.so.6`，缺失会导致无法启动 |
| `xz` | 可选 | 安装后下载 Node.js 会优先使用体积更小的 `.tar.xz`；未安装时会自动回退到 `.tar.gz` |

手动补齐依赖命令：

```sh
# OpenWrt 23.05 / 24.10 / iStoreOS / ImmortalWrt (opkg)
opkg update
opkg install luci-compat luci-base curl openssl-util tar libstdcpp6

# OpenWrt 25.x (apk)
apk update
apk add luci-compat luci-base curl openssl-util tar libstdcpp6
```

> **1GB 内存设备开启 Swap 示例（4GB 版 R4S 可跳过）：**
> ```sh
> dd if=/dev/zero of=/opt/swapfile bs=1M count=1536
> chmod 600 /opt/swapfile
> mkswap /opt/swapfile
> swapon /opt/swapfile
> ```

---

## 核心特性与 OpenWrt 适配细节

- **`/opt` 路径隔离与 OverlayFS 自动修复**：
  - 默认目录结构：
    - `/opt/deepseek-harness/node` — 独立 Node.js v24.22.3（`linux-arm64-musl`）
    - `/opt/deepseek-harness/global` — `@deepseek-ai/dsh`、`pnpm@11.28.5` 与 CLI 包装器
    - `/opt/deepseek-harness/data/.dsh` — `DSH_HOME`（配置、profiles、`.credentials.yaml`、会话记录）
    - `/opt/deepseek-harness/workspace` — 默认 Agent 工作区
    - `/opt/deepseek-harness/backups` — 配置与数据备份目录
  - 自动检测并修复 iStoreOS / Docker 挂载 `/overlay/upper/opt/docker` 导致的 `/opt` OverlayFS 不可写问题。
- **ARMv8 musl 零编译部署**：
  - 自动从 `npmmirror`（国内镜像）或 `unofficial-builds.nodejs.org` 下载 Node.js v24 musl 构建，并强制核验 `SHASUMS256.txt`。
  - 安装 `@deepseek-ai/dsh` 时启用 `--ignore-scripts` 跳过 Windows 专用依赖 `koffi` 的 `cmake` 源码编译，同时保留 `optionalDependencies` 确保 `@deepseek-ai/node-addon-system-linux-arm64`（内置 musl `system.node` 与静态 `landlock-run`）正确就位；安装后及每次启动前会自动用 `@koromix/koffi-linux-*` 自带的 `musl_*/koffi.node` 替换 `linux_*/koffi.node`（glibc 版），彻底规避 musl 环境下发消息加载 `koffi` 触发 `SIGSEGV (139)` 崩溃重启的问题。
  - 锁定安装纯 JS 版 `pnpm@11.28.5`（规避 `pnpm@12` 在 `--ignore-scripts` 下占位脚本报 `ENOEXEC`），确保 Web UI 内置插件管理器和 `dshmarket` 开箱即用。
- **完整 LuCI 管理面板（服务 → DeepSeek Harness）**：
  - 实时状态面板（运行状态、监听地址、PID、RSS 内存、运行时间、Node/DSH/插件版本、磁盘剩余空间）
  - 一键安装 / 升级 / 卸载运行环境（带实时日志流与空间检测）
  - 自动绑定具体 LAN 口 IP 规避 `dsh web` 禁止 `0.0.0.0` 的安全限制，支持 `--public-url`、`--trusted-host`、`--tls-cert`/`--tls-key`、HTTP/HTTPS 代理、V8 内存限制与遥测关闭
  - 自动捕获服务启动生成的一次性 Token 登录链接（通过 POST + CSRF 保护提供一键跳转和复制）
  - 实时日志查看（自动脱敏 Token）与 `$DSH_HOME` 备份/下载/上传/恢复

---

## 安装方式

### 方式一：`.apk` 安装（OpenWrt 25.x / apk 固件推荐）

从 [Releases](https://github.com/nuo12138/luci-app-deepseek-harness/releases) 下载 `luci-app-deepseek-harness-*.apk` 上传到路由器 `/tmp` 目录：

```sh
apk update
apk add --allow-untrusted /tmp/luci-app-deepseek-harness-*.apk
```

### 方式二：`.ipk` 安装（OpenWrt 23.05 / 24.10 / ImmortalWrt 推荐）

从 [Releases](https://github.com/nuo12138/luci-app-deepseek-harness/releases) 下载最新的 `luci-app-deepseek-harness_*_all.ipk` 上传到路由器 `/tmp` 目录：

```sh
opkg update
opkg install /tmp/luci-app-deepseek-harness_1.0.7-1_all.ipk
```

### 方式三：`.run` 自解压安装（iStoreOS 推荐）

下载 `luci-app-deepseek-harness_*.run` 上传到 `/tmp` 目录后执行：

```sh
sh /tmp/luci-app-deepseek-harness_1.0.7.run
```

### 方式四：集成到 OpenWrt SDK / 固件源码编译

```sh
git clone https://github.com/nuo12138/luci-app-deepseek-harness.git package/luci-app-deepseek-harness
make defconfig
make package/luci-app-deepseek-harness/compile V=s
```

---

## 首次使用步骤

1. 安装插件后刷新路由器 LuCI 页面，进入 **服务 → DeepSeek Harness**。
2. 在 **概览与控制** 页点击 **「📦 安装运行环境」**（或 SSH 执行 `dsh-env setup`），等待约 2~5 分钟自动安装 Node.js v24 (musl)、`@deepseek-ai/dsh` 与 `pnpm@11.28.5` 到 `/opt/deepseek-harness`。
3. 安装完成后服务会自动启动（首次加载插件树约需 10~30 秒），状态变为 **「运行中」** 后点击 **「🚀 打开 Web UI」**（自动携带本次启动的一次性登录 Token）。
4. **选择工作区（必选）**：进入 DeepSeek Harness 界面后，先点击左上角 **「📁 选择工作区」**，添加并选中 `/opt/deepseek-harness/workspace`（或你指定的目录），**选中工作区后输入框与模型选择器才会解锁**。
5. **配置模型**：点击左侧 **设置 → 模型**，填入 DeepSeek API Key（或添加第三方 / OpenAI 兼容模型接口）并保存即可开始对话；也可以在 LuCI 的 **服务与模型配置** 页提前配置 `DEEPSEEK_API_KEY`。

---

## 安装插件市场（`dshmarket`）

DeepSeek Harness 社区插件市场的 npm 包名为 **`dshmarket`**（注意不带短横线）：

- **方式一（推荐，Web UI 内直接安装）**：
  进入 DeepSeek Harness Web UI → **设置 → 插件（Plugins）** → 点击 **添加插件** → 输入 `dshmarket` 点击安装即可（支持 HMR 热重载，无需重启）。
- **方式二（SSH 命令行安装）**：
  ```sh
  npm_config_registry=https://registry.npmmirror.com dsh plugin --profile web add dshmarket
  chown -R dsh:dsh /opt/deepseek-harness/data
  /etc/init.d/deepseek-harness restart
  ```

---

## 常见问题与注意事项（FAQ）

### 1. 在局域网 IP 页面点击「登录 DeepSeek 账号」提示「操作未完成，请重试」？
这是 DeepSeek Harness 上游 OAuth 安全策略限制（`loginOrigin` 仅允许 `http://localhost:<port>` 或 `http://127.0.0.1:<port>` 回调，拒绝局域网 IP 和域名）：
- **推荐方案**：直接点击弹窗中的 **「添加 API Key」**，在 **设置 → 模型** 中填写 API Key 使用，无需登录账号。
- **如需使用 DeepSeek 账号登录**：在电脑终端通过 SSH 本地端口转发登录**一次**即可（凭据会持久化保存在 `/opt/deepseek-harness/data/.dsh/.credentials.yaml`，之后回到局域网 IP 保持已登录）：
  ```sh
  # 在电脑终端执行（把 192.168.x.1 替换为你的 R4S IP）
  ssh -L 3080:192.168.x.1:3080 root@192.168.x.1
  ```
  保持 SSH 连接打开，将 LuCI 复制的登录链接中的 IP 改为 `http://127.0.0.1:3080/?token=...` 在电脑浏览器打开并完成登录，完成后关闭 SSH 隧道即可。

### 2. 为什么打开 Web UI 后看不到模型选择器、输入框是灰色的？
DeepSeek Harness 要求先选定工作区才会激活会话输入框和模型下拉菜单。点击左上角 **「📁 选择工作区」** 选中 `/opt/deepseek-harness/workspace` 后即可正常选择模型与对话。

### 3. 为什么不支持绑定 `0.0.0.0`？
上游 `dsh web` 出于安全策略会在启动时拒绝 `0.0.0.0`、`::` 等通配监听地址。本插件默认使用「自动绑定 LAN 口 IP」模式自动读取 `lan` 口具体 IP 启动；如需搭配 Nginx / Caddy 反代，可切换为「仅本地回环 `127.0.0.1`」，并在「服务与模型配置」中填写 **对外访问地址 (`--public-url`)** 与 **受信任 Host 列表 (`--trusted-host`)**，避免 `/api` 请求返回 403。

### 4. 重启服务后原浏览器提示重新登录？
`dsh web` 每次重启进程都会生成全新的一次性启动 Token，回到 **LuCI → 服务 → DeepSeek Harness** 点击 **「打开 Web UI」** 即可自动使用新 Token 登录。

### 5. 日志会损耗 TF 卡寿命吗？
不会。服务运行日志（`/tmp/deepseek-harness.log`）与安装日志（`/tmp/dsh-setup.log`）均写入 OpenWrt 内存盘（`/tmp` tmpfs），重启自动清空；只有会话记录、已装插件与配置持久化保存在 `/opt/deepseek-harness/data/.dsh/`。

### 6. 刷新网页回到首页 / 为什么自称 `lead` / 如何省 Token？
- **刷新回到首页**：上游前端将页面与面板状态保存在内存中（URL 保持根路径 `/`），刷新后回到初始页属正常行为，历史会话在左侧边栏点击即可恢复。
- **自称 `lead`**：DeepSeek Harness 多智能体架构中，主会话 Agent 的默认内部代号为 `lead`（Team Lead）。如需自定义人设可在 `/opt/deepseek-harness/data/.dsh/AGENTS.md` 或工作区编写 `AGENTS.md`。
- **节省 Token**：日常对话可在左上角切换为 **「极简模式」**、按需降低思考力度，长对话使用 `/compact` 压缩历史（系统提示词与工具前缀会自动命中 DeepSeek KV 缓存）。

---

## 命令行工具

```sh
dsh-env setup       # 安装 Node.js (musl)、@deepseek-ai/dsh 与 pnpm@11.28.5 到 /opt/deepseek-harness
dsh-env check       # 检查平台架构、Node.js、DSH 版本、原生模块与服务状态
dsh-env upgrade     # 升级 @deepseek-ai/dsh
dsh-env node        # 仅更新 Node.js 运行时
dsh-env launch-url  # 查看最近一次启动的带 Token 登录链接
dsh-env uninstall   # 停止服务并卸载 /opt/deepseek-harness
```

---

## 本地构建打包

- **Windows / Linux（Python 3，推荐）**：
  ```sh
  python scripts/build_dist.py
  ```
- **Linux / OpenWrt（POSIX Shell）**：
  ```sh
  sh scripts/build_ipk.sh
  sh scripts/build_run.sh
  ```

---

## 致谢与许可

- 上游项目：[deepseek-ai/deepseek-harness](https://github.com/deepseek-ai/deepseek-harness)（MIT License）
- OpenWrt LuCI 架构参考：[luci-app-openclaw](https://github.com/10000ge10000/luci-app-openclaw)
- 本项目采用 [GPL-3.0](LICENSE) 开源协议。
