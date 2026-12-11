# luci-app-deepseek-harness — OpenWrt package Makefile
# 兼容两种集成方式:
#   1. 作为 feeds 源加入 feeds.conf.default
#   2. 直接放入 package/luci-app-deepseek-harness 目录编译

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-deepseek-harness
PKG_VERSION:=$(strip $(shell cat $(CURDIR)/VERSION 2>/dev/null || echo "1.0.0"))
PKG_RELEASE:=1

PKG_LICENSE:=GPL-3.0
PKG_MAINTAINER:=nuo12138 <41539650+nuo12138@users.noreply.github.com>

LUCI_TITLE:=DeepSeek Harness (dsh) AI Agent LuCI 管理插件
LUCI_DEPENDS:=+luci-compat +luci-base +curl +openssl-util +tar +libstdcpp6
LUCI_PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/$(PKG_NAME)
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=$(LUCI_TITLE)
  DEPENDS:=$(LUCI_DEPENDS)
  PKGARCH:=all
endef

define Package/$(PKG_NAME)/description
  DeepSeek Harness (dsh) 的 OpenWrt LuCI 管理插件。
  支持在 /opt/deepseek-harness 下自动部署 Node.js v24 (musl) 与 @deepseek-ai/dsh，
  提供服务管理、局域网/反代配置、一键打开带 Token 的 Web UI、日志查看与备份恢复。
endef

define Package/$(PKG_NAME)/conffiles
/etc/config/deepseek-harness
endef

define Build/Compile
endef

define Package/$(PKG_NAME)/install
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./root/etc/config/deepseek-harness $(1)/etc/config/deepseek-harness
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./root/etc/uci-defaults/99-deepseek-harness $(1)/etc/uci-defaults/99-deepseek-harness
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./root/etc/init.d/deepseek-harness $(1)/etc/init.d/deepseek-harness
	$(INSTALL_DIR) $(1)/etc/profile.d
	$(INSTALL_DATA) ./root/etc/profile.d/deepseek-harness.sh $(1)/etc/profile.d/deepseek-harness.sh
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./root/usr/bin/dsh-env $(1)/usr/bin/dsh-env
	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) ./root/usr/libexec/dsh-paths.sh $(1)/usr/libexec/dsh-paths.sh
	$(INSTALL_BIN) ./root/usr/libexec/dsh-node.sh $(1)/usr/libexec/dsh-node.sh
	$(INSTALL_BIN) ./root/usr/libexec/dsh-runner.sh $(1)/usr/libexec/dsh-runner.sh
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DATA) ./luasrc/controller/deepseek-harness.lua $(1)/usr/lib/lua/luci/controller/deepseek-harness.lua
	$(INSTALL_DIR) $(1)/usr/lib/lua/deepseek_harness
	$(INSTALL_DATA) ./luasrc/deepseek_harness/paths.lua $(1)/usr/lib/lua/deepseek_harness/paths.lua
	$(INSTALL_DATA) ./luasrc/deepseek_harness/backup.lua $(1)/usr/lib/lua/deepseek_harness/backup.lua
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/model/cbi/deepseek-harness
	$(INSTALL_DATA) ./luasrc/model/cbi/deepseek-harness/basic.lua $(1)/usr/lib/lua/luci/model/cbi/deepseek-harness/basic.lua
	$(INSTALL_DATA) ./luasrc/model/cbi/deepseek-harness/settings.lua $(1)/usr/lib/lua/luci/model/cbi/deepseek-harness/settings.lua
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/view/deepseek-harness
	$(INSTALL_DATA) ./luasrc/view/deepseek-harness/status.htm $(1)/usr/lib/lua/luci/view/deepseek-harness/status.htm
	$(INSTALL_DATA) ./luasrc/view/deepseek-harness/actions.htm $(1)/usr/lib/lua/luci/view/deepseek-harness/actions.htm
	$(INSTALL_DATA) ./luasrc/view/deepseek-harness/settings_style.htm $(1)/usr/lib/lua/luci/view/deepseek-harness/settings_style.htm
	$(INSTALL_DATA) ./luasrc/view/deepseek-harness/console.htm $(1)/usr/lib/lua/luci/view/deepseek-harness/console.htm
	$(INSTALL_DATA) ./luasrc/view/deepseek-harness/logs.htm $(1)/usr/lib/lua/luci/view/deepseek-harness/logs.htm
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./root/usr/share/rpcd/acl.d/luci-app-deepseek-harness.json $(1)/usr/share/rpcd/acl.d/luci-app-deepseek-harness.json
	$(INSTALL_DIR) $(1)/usr/share/deepseek-harness
	$(INSTALL_DATA) ./VERSION $(1)/usr/share/deepseek-harness/VERSION
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	if [ -f /etc/uci-defaults/99-deepseek-harness ]; then
		( . /etc/uci-defaults/99-deepseek-harness ) && rm -f /etc/uci-defaults/99-deepseek-harness
	fi
	if [ "$$(uci -q get deepseek-harness.main.enabled 2>/dev/null || echo 0)" = "1" ] && [ -x /etc/init.d/deepseek-harness ]; then
		/etc/init.d/deepseek-harness enable >/dev/null 2>&1 || true
		/etc/init.d/deepseek-harness restart >/dev/null 2>&1 || true
	fi
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
	exit 0
}
endef

define Package/$(PKG_NAME)/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	if [ -x /etc/init.d/deepseek-harness ]; then
		/etc/init.d/deepseek-harness stop >/dev/null 2>&1 || true
	fi
	exit 0
}
endef

define Package/$(PKG_NAME)/postrm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
	exit 0
}
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
