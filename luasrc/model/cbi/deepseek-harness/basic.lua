-- luci-app-deepseek-harness — 概览与控制页
m = Map("deepseek-harness", "DeepSeek Harness (dsh)",
	"DeepSeek 官方开源 AI Agent 运行时（Everything is a Plugin）。已针对 NanoPi R4S (ARMv8 / aarch64 musl) 与 OpenWrt /opt 目录进行完整移植与适配。")
m.pageaction = false

-- 1. 实时状态卡片
m:section(SimpleSection).template = "deepseek-harness/status"

-- 2. 快捷操作卡片 (与状态卡片同级渲染，左右宽度与边距完全对齐)
m:section(SimpleSection).template = "deepseek-harness/actions"

return m
