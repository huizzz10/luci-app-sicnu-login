# luci-app-sicnu-login

四川师范大学遂宁校区校园网 ePortal 自动登录的 OpenWrt LuCI 插件。

## 功能

- 在 LuCI 页面填写校园网账号、密码并启用
- 后台守护进程定时检测 WAN 口在线状态（HTTP 204 或 ping）
- 掉线时自动请求 ePortal 登录接口重新上线
- 支持同时检测和登录多个 WAN 口，可自动发现 mwan3 中已启用的接口
- 登录/掉线状态写入 `/var/log/luci-app-sicnu-login.log` 和系统日志
- 页面提供「立即登录」按钮，可手动测试
- 修改配置后无需重启路由器，守护进程每轮自动重读配置

## 全架构支持

插件完全由 shell 脚本和 LuCI JS 页面组成，不包含任何需要编译的二进制文件，
Makefile 中设置 `LUCI_PKGARCH:=all`，因此生成的软件包标记为 `Architecture: all`，
可直接安装到 **arm64 / aarch64、mips、mipsel、x86、x86_64** 等所有 OpenWrt 架构，
只要路由器上已安装 `curl`（依赖会自动拉取）。

## 目录结构

```
luci-app-sicnu-login/
├── Makefile
├── README.md
├── 思路.md
├── root/
│   ├── etc/
│   │   ├── config/luci-app-sicnu-login
│   │   └── init.d/luci-app-sicnu-login
│   └── usr/
│       ├── libexec/luci-app-sicnu-login.sh
│       └── share/
│           ├── luci/menu.d/luci-app-sicnu-login.json
│           └── rpcd/acl.d/luci-app-sicnu-login.json
└── htdocs/luci-static/resources/view/luci-app-sicnu-login/main2.js
```

## 编译安装包（ipk / apk）

### 方式一：GitHub Actions 云编译

仓库自带 `.github/workflows/build.yml`，会自动构建：

- OpenWrt 25.12.x → `luci-app-sicnu-login-*.apk`
- OpenWrt 24.10.x → `luci-app-sicnu-login_*.ipk`

触发方式：

- 在 GitHub 的 Actions 页面手动运行 `Build OpenWrt Package`
- 推送到 `main` 分支自动编译并上传 Artifacts
- 推送 `v*` 标签（如 `git tag v1.3.0 && git push origin v1.3.0`）自动创建 GitHub Release 并附带 apk / ipk

### 方式二：本地 SDK 编译

1. 准备对应路由器架构的 OpenWrt SDK（如 `ramips`、`mediatek/filogic`、`x86/64` 等）。
2. 把整个 `luci-app-sicnu-login` 目录放进 SDK 的 `package/` 下
   （或先 `./scripts/feeds update luci && ./scripts/feeds install -a`，再放到 `feeds/luci/applications/`）。
3. 执行：

   ```sh
   make "package/luci-app-sicnu-login/compile" V=s
   ```

   生成的软件包位于 `bin/packages/<架构>/base/` 或 `base/` 下。
4. 将软件包上传到路由器安装。

   **OpenWrt 25.12 及以后（apk，产物为 `.apk`）：**

   ```sh
   apk update
   apk add --allow-untrusted ./luci-app-sicnu-login-*.apk
   ```

   **OpenWrt 24.10 及以前（opkg，产物为 `.ipk`）：**

   ```sh
   opkg update
   opkg install "luci-app-sicnu-login_"*.ipk
   ```

## 手动安装（不打包）

路由器需已安装 `curl`、`luci-base`、`rpcd`。

```sh
scp -r root/* root@192.168.1.1:/
scp -r htdocs/* root@192.168.1.1:/www/
ssh root@192.168.1.1 '
  chmod +x /etc/init.d/luci-app-sicnu-login /usr/libexec/luci-app-sicnu-login.sh &&
  /etc/init.d/luci-app-sicnu-login enable &&
  /etc/init.d/luci-app-sicnu-login restart &&
  rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* &&
  /etc/init.d/rpcd restart
'
```

之后刷新 LuCI，在「系统 / 服务 → 校园网自动登录」中填写账号密码。

## UCI 配置

配置文件：`/etc/config/luci-app-sicnu-login`

```uci
config login 'main'
	option enabled '1'
	option interface 'wan'
	option interfaces ''
	option mwan3_auto '1'
	option account '你的学号'
	option password '你的密码'
	option carrier 'ct'
	option account_prefix ',0,'
	option account_suffix '@ct'
	option portal_url 'http://10.16.1.242:801/eportal/portal/login'
	option callback 'dr1003'
	option login_method '1'
	option terminal_type '1'
	option check_interval '60'
	option probe_url 'http://connect.rom.miui.com/generate_204'
	option probe_host '223.5.5.5'
```

注意：

- `interfaces` 可填写多个逻辑 WAN 接口（空格或逗号分隔，如 `wan wanb`，
  接口名与 `/etc/config/network`、`/etc/config/mwan3` 中一致）；填写后忽略单个
  `interface` 字段，留空时沿用 `interface`（默认 `wan`）以兼容旧配置。
- `mwan3_auto` 默认为 `1`：自动读取 `/etc/config/mwan3` 中 `enabled '1'` 且非 IPv6
  的接口并合并到检测/登录列表，mwan3 的每个 WAN 口都会单独检测并各自发起登录。
- `account` 只填学号即可，不需要手动加运营商后缀或 `,0,` 前缀。
- `carrier` 用于切换运营商：`ct`（中国电信 `@ct`）、`cmcc`（中国移动 `@cmcc`）、
  `cucc`（中国联通 `@cucc`）、`custom`（自定义后缀，此时使用 `account_suffix`）。
  默认 `ct` 时会拼成 `,0,<学号>@ct`，再 URL 编码为 `%2C0%2C<学号>%40ct`。
- 若账号中已包含 `@`，则不会重复追加后缀。
- 密码以明文保存在 UCI 中，请确保路由器管理密码和访问权限安全。
- `check_interval` 会被限制在 10 ~ 3600 秒。

## 命令行用法

```sh
'/usr/libexec/luci-app-sicnu-login.sh' check    # 仅检测，输出 online / offline
'/usr/libexec/luci-app-sicnu-login.sh' login    # 立即执行登录
'/usr/libexec/luci-app-sicnu-login.sh' once     # 检测，离线时才登录
'/usr/libexec/luci-app-sicnu-login.sh' daemon   # 守护循环（由 procd 启动）
'/etc/init.d/luci-app-sicnu-login' restart      # 修改配置后重启服务
```

配置了多个 WAN 接口时，`login` 会依次向每个接口发起登录，`once` 会对每个接口
分别检测并仅登录离线接口，`check` 会按行输出每个接口的状态（全部在线时退出码为 0）：

```
wan online
wanb online
```

日志文件：`/var/log/luci-app-sicnu-login.log`（超过 64KB 自动保留最近 200 行），
同时通过 `logger -t luci-app-sicnu-login` 写入系统日志。

## 排查

- 查看日志：`logread -e 'luci-app-sicnu-login'` 或 `cat '/var/log/luci-app-sicnu-login.log'`
- 确认接口设备：`ubus call network.interface.wan status | grep -E 'l3_device|device'`
- 确认 curl 存在：`which curl`
- 若登录失败，检查 `portal_url`、`account_prefix`、`callback` 等是否与校园网 ePortal 一致
- 修改 UCI 后执行 `'/etc/init.d/luci-app-sicnu-login' reload` 或在 LuCI 保存并应用
- 配合 mwan3 时，确认 `/etc/config/mwan3` 中待启用的接口为 `option enabled '1'`
  （IPv4），或在页面上手动填写“多 WAN 接口列表”

## 兼容性

- 适用于使用 JS LuCI 的 OpenWrt 21.02 及以上版本（含 22.03、23.05、24.10、25.12）。
- 已适配 OpenWrt 25.12：纯脚本 + JS 实现，沿用 `luci.mk` 打包（25.12 下自动生成 `.apk`），
  `rpcd` ACL、`procd` 服务以及 `form` / `fs.exec` 等 LuCI JS API 在 25.12 中保持兼容。
- 25.12 起系统默认使用 `apk` 包管理器，安装本地自编译包需加 `--allow-untrusted`。
- OpenWrt 19.07 及更早的 Lua LuCI 需要额外编写 Lua CBI 页面，未包含在本插件中。
