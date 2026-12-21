include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-sicnu-login
PKG_VERSION:=1.4.0
PKG_RELEASE:=1

PKG_LICENSE:=MIT

LUCI_TITLE:=LuCI support for SICNU Suining Campus Network Auto Login
LUCI_DESCRIPTION:=Auto login to SICNU Suining campus network ePortal
LUCI_DEPENDS:=+luci-base +curl
LUCI_PKGARCH:=all

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
