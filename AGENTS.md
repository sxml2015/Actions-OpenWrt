# Actions-OpenWrt 项目维护与 Agent 交接规范

本文件用于指导任何新对话、不同模型或后续接入的 AI Agent，在无需重复追问背景的情况下，安全、准确地维护本仓库（`coolsnowwolf/lede` + LuCI `openwrt-25.12` 分支，使用 `unifreq/openwrt_packit` 打包）。

> 本仓库全部使用**相对路径**配置，无硬编码本机目录限制，打包备份或 `git clone` 到任意目录均可直接继续使用。
> 若 `README.md` 中的历史章节与本文件或仓库实际代码存在差异，一律以本文件（`AGENTS.md`）和仓库当前代码为准。

---

## 一、设备硬件拓扑与核心功能约束

1. **双设备架构（`armsr/armv8`，均严格禁用 Wi-Fi，不编译无线驱动与固件）**：
   - **X96 Max+ (`S905X3` / SM1)**：主路由，PPPoE 拨号上网。
     - **WAN 口**：USB 3.0 转千兆有线网卡，必选亚信 **`kmod-usb-net-asix-ax88179`**（同时保留 `kmod-usb-net-asix`、`kmod-usb-net-cdc-ncm`、`kmod-usb-net-cdc-ether` 兼容新版 AX88179A/B 协议，以及备用的 `kmod-usb-net-rtl8152` + `r8152-firmware`），桥接光猫。
     - **LAN 口**：板载网口有线接 AX3000T 路由器作纯 AP 提供无线。
   - **Phicomm N1 (`S905D` / GXL)**：旁路由，接 R3G 路由器，不使用 Wi-Fi。
2. **核心代理与必保插件/依赖**：
   - **Sing-Box（主力协议：Hysteria2 TLS、VLESS Reality Vision、TUIC TLS）**：必须保证 `sing-box` 启用，且保留 `CONFIG_SING_BOX_BUILD_QUIC=y`、`CONFIG_SING_BOX_BUILD_UTLS=y`、`CONFIG_SING_BOX_BUILD_CLASH_API=y`、`CONFIG_SING_BOX_BUILD_GVISOR=y`、`CONFIG_SING_BOX_BUILD_ACME=y`、`CONFIG_SING_BOX_BUILD_WIREGUARD=y`，以及 `xray-core`、`v2ray-geoip`、`v2ray-geosite`、`geoview`、`chinadns-ng`、`dns2socks`、`ca-bundle`、`kmod-tun`、`kmod-inet-diag`、`kmod-netlink-diag`。
   - **OpenClash**：必须保留内置 `mihomo`（OpenClash 备用内核）、`ruby`、`ruby-yaml` 及配套依赖。
   - **晶晨宝盒（`luci-app-amlogic`）与 DiskMan（`luci-app-diskman`）**：必须保留 `btrfs-progs`、`parted`、`e2fsprogs`、`resize2fs`、`dosfstools`、`blkid`、`lsblk`、`smartmontools`、`losetup`、`uuidgen`、`tar`、`pigz`、`gzip`、`unzip`、`pv`、`bash`、`jq`、`curl`。
   - **在用功能插件清单**：
     - 系统菜单：`WireGuard`（`luci-proto-wireguard`）、`Netdata`、`ttyd`、磁盘管理（`diskman`）、定时重启（`autoreboot`）、释放内存（`ramfree`）、`Design` 主题配置（`luci-theme-design`，上游 PR #437 已内建原 `luci-app-design-config` 设置页）。
     - 插件服务：晶晨宝盒（`amlogic`）、`PassWall`、`PassWall 2`、`OpenClash`、`DDNS-GO`、`Folder Backup`（`luci-app-folder-backup`）、`SmartDNS`、`Watchcat`、`Dockerman`（`luci-app-dockerman`，非老版 `luci-app-docker`）、`UPnP`（`luci-app-upnp`）、`Syncthing`（预编译二进制加速版）、挂载 SMB 网络共享（`cifs-mount`）、网络共享（`samba4`）、上网时间控制（`luci-app-netguard`）。
3. **防火墙与包管理器锁定**：
   - 固定使用 **`FW3`（`CONFIG_PACKAGE_firewall=y` + `iptables` + `miniupnpd-iptables`）与 `opkg`**，**严禁切换 `FW4`（`firewall4` / `nftables`）或 `apk`**。`luci-app-netguard`、`PassWall`（`Iptables_Transparent_Proxy`）、`OpenClash`、`xt_FULLCONENAT` 与下方 `/etc/firewall.user` 自定义绕过规则均强依赖 `FW3`。

---

## 二、不可违背的维护红线

1. **严禁直接修改底座文件**：`aarch64/Lede2512/Lede2512_FOL.config`（`arm64-r26.12.23-huge`）保持 100% 原封不动；任何包开关和顶层 `CONFIG_*` 调整，统一写入 `aarch64/Lede2512/plugins.cfg` 末尾的「自定义追加区」并运行 `build_plugins_cfg.py` 同步。
2. **保留双矩阵与双内核现状**：
   - `.github/workflows/Lede2512_FOL.yml` 保持 `N1`（`-mtune=cortex-a53`）与 `X96`（`-mtune=cortex-a55`）双矩阵并行编译。
   - 不擅自改动 Releases `Files` 标签中的内核文件，保留 `Flippy_Lede2512_X96.yml` / `Flippy_Lede2512_N1.yml` 中 `basic`（6.12 `+o`）+ `plus`（6.18 `+`）双内核打包配置。
3. **禁止引入 Rust 编译链与已知重包**：不要重新打开 `tuic-client`、`shadow-tls`、`dns2socks-rust`、`shadowsocks-rust-*`、`easytier`（纯 Rust 源码编译，且上游 `openwrt-25.12` 无 `luci-app-easytier`）、`easymesh`（无线 Mesh，禁 Wi-Fi 且上游无包）、新基线残留的 Qt6（`libQt6Core` / `libQt6Network` / `libQt6Sql` / `libQt6Xml`）与 `libdrm`，以及 `CONFIG_USE_LLVM_BUILD` / `CONFIG_BPF_TOOLCHAIN_BUILD_LLVM` / `CONFIG_GDB`（且须保持 `CONFIG_BPF_TOOLCHAIN_NONE=y`，防止 `make defconfig` 将互斥选项 `choice BPF_TOOLCHAIN` 弹回默认 `BUILD_LLVM`），否则会触发近 4 小时 LLVM + `rust/host` 源码编译，直接撞破 GitHub Actions 单任务 6 小时硬超时。
4. **中文注释与 Unix `LF` 换行规范**：
   - 所有新增/修改的脚本、配置和工作流必须附带清晰的中文注释（注明日期、修改原因与恢复方式）。
   - 所有脚本与配置文件必须保存为 Unix `LF`（`\n`）换行，**禁止写入 Windows `CRLF`（`\r\n`）**。
   - 根目录 `depends-ubuntu-2204` 是纯空格分隔的包名列表，会被直接传给 `apt-get install`，**严禁在该文件内部写 `#` 注释**。
5. **用户本地无 OpenWrt 编译环境**：每次改动必须在本地跑完配置生成、语法与格式校验后再汇报结果；未经用户确认，不擅自 `git push`。
6. **编译报错优先查上游 Issues**：遇到固件编译、依赖或插件打包报错时，优先前往源作者仓库 https://github.com/coolsnowwolf/lede/issues（以及对应的 `coolsnowwolf/luci`、`coolsnowwolf/packages` 或第三方插件仓库 Issues/PR）检索是否有相同问题与现成解决办法，再制定本地修改或临时补丁，避免盲目试错。

---

## 三、常见维护操作路由表

| 维护需求 | 修改目标文件 | 标准做法与注意事项 |
| :--- | :--- | :--- |
| **开启 / 关闭内置或已有包、顶层 `CONFIG_*`** | `aarch64/Lede2512/plugins.cfg` | 在末尾「自定义追加区」新增 `on` / `off` 行（`CONFIG_` 开头按原名改写，否则自动加 `CONFIG_PACKAGE_` 前缀），改完跑一遍 `python aarch64/scripts/build_plugins_cfg.py` 回写同步上方分组。注意子包反向 `select`（需连带子模块或依赖开关一并关掉）。 |
| **新增第三方插件源码** | `aarch64/Lede2512/thirdparty.cfg` 或 `aarch64/Lede2512/feeds.conf.default`；配套配置看 `plugins.cfg` | 第三方插件推荐在 `thirdparty.cfg` 的 `B-1` 区加 `on repo <url> <branch> <dest> [maps]`（特殊编译钩子写进 `aarch64/Lede2512/thirdparty.sh`），并在 `plugins.cfg` 追加区加 `on <pkg>`；若从 `thirdparty` 下线某包，需同步去 `plugins.cfg` 加 `off`。 |
| **调整默认配置 / LuCI 菜单顺序 / 权限** | `aarch64/Lede2512/2512diy-part1.sh` 或 `2512diy-part2.sh` | feed 更新前注入（如 `uci-defaults`、`feeds.conf` 调整）写 `part1`；feed 安装后（如 `sed` 改配置、补 `chmod 0755`）写 `part2`。禁止在 `part2` 再次执行全量联网 `./scripts/feeds update -a`（应保持 `./scripts/feeds update -i`）。 |
| **上游源码变动导致编译报错（临时补丁/回退）** | `part1` / `part2` + `aarch64/Lede2512/upstream-pins.conf` | 在 `part1` 或 `part2` 做最小绕过处理，并立即在 `upstream-pins.conf` 登记一行 `名字 | 监测路径 | 基准提交 | 修补位置 | 撤除步骤`。以后每次编译的「上游修补自检」步骤会自动追踪上游动态并提示何时可撤。 |
| **更新严格校验白名单** | `aarch64/Lede2512/verify-ignore.txt` | **禁止**把真需要但因依赖失败被隐藏的插件塞进白名单；只有确认上游已彻底删除或跨架构不可用的包才可豁免，且若已在 `plugins.cfg` 设为 `off`，应及时从白名单注释移除。 |
| **修改构建环境或打包流程** | `.github/workflows/Lede2512_FOL.yml`、`Flippy_Lede2512_*.yml`、`depends-ubuntu-2204`、`aarch64/autoVersion.sh` | 保持工作流只从 `Build2512-*` Release 产出的 `version.info`（或 `*rootfs.tar.gz` 内 `etc/openwrt_release`）读取版本号，避免打包工作流重装完整编译依赖或克隆 `lede` 树。 |

---

## 四、已知历史根因速查（防止走回头路）

1. **GitHub Actions 6 小时超时（如 Run `48304461061`）**：
   - 元凶是底座 `CONFIG_USE_LLVM_BUILD=y` 叠加 `tuic-client` / `shadow-tls` / `dns2socks-rust` / `shadowsocks-rust` 触发 `rust/host` 编译（耗时 ~4 小时），以及 Qt5 / `rblibtorrent` / `boost` / PHP8 / `modemmanager` / `bluez` / `wpad-openssl` 抢占 CPU；已在 `plugins.cfg` 追加区集中封堵。
2. **X96 Max+ (S905X3 / SM1) 打包 `6.12.120/121-flippy-95+o` 无法启动**：
   - **非** `unifreq/openwrt_packit` 问题，**也非** 主线 `6.12.120` 的 4 个 `mmc: meson-gx` 补丁问题（`6.18.67-flippy-95+` 同样包含该 4 个补丁且启动正常）。
   - **真正根因**：`unifreq/linux-6.12.y` 合入的 ZTE W152D 补丁（提交 `7ee09897b1`）在共享 `drivers/clk/meson/clk-regmap.c` 硬编码 `bypass_clk_disable = 1` 且无清理逻辑，导致 SM1（12nm G12A 时钟架构）调频重锁 `sys_pll` 时不断使能直接死锁（N1/GXL 因 Linux 侧 `sys_pll` 只读而未触发）。**解决**：X96 Max+ 使用 `+` 版（`6.18.x`）内核镜像即可正常启动。
3. **`luci-app-turboacc` 在 `openwrt-25.12` 中不存在**：
   - 上游 `coolsnowwolf/luci` `openwrt-25.12` 分支已移除 `luci-app-turboacc`；`plugins.cfg` 已全部设为 `off`，软件流量分载直接在 LuCI「网络 → 防火墙」启用即可。
4. **`luci-app-design-config` 已合并进 `luci-theme-design`**：
   - 2026-12-19 上游 `coolsnowwolf/luci` `openwrt-25.12` 分支合入 PR #437（提交 `6479f98f`），将原独立包的设置页、中文翻译与 UCI 默认配置并入 `themes/luci-theme-design` 并删除原目录；`plugins.cfg` 已设为 `off` 且锁定 `luci-theme-design=on`，无功能缺失。
5. **Linux `6.18.67` 下 X96 Max+ 经 WireGuard（`WG1`）转发访问远程 N1 极卡 / 报 `XHR request timed out`**：
   - **真正根因**：X96 本机直连 N1（12~14 ms）与 N1 本地均正常，唯独 X96 下级设备经 `FORWARD` 链访问 `WG1` 时，Linux `6.18` 下 `xt_FLOWOFFLOAD`（软件流量分载）转发三层无 MAC 隧道口存在丢包回归（N1 端 TCP 重传率 ~22%）。
   - **双机防火墙推荐设置**：
     - **X96 Max+（主路由）**：保持「软件流量卸载」+ `FULLCONENAT` + `bbr` + 不勾「丢弃无效数据包」，并在 LuCI「网络 → 防火墙 → 自定义规则」（`/etc/firewall.user`）添加下方 4 行绕过规则（保留日常 WAN/LAN 软分载加速，仅对 `WG1` 转发精准跳过 `FLOWOFFLOAD`）。
     - **Phicomm N1（旁路由）**：流量卸载类型选「无」+ FullCone NAT 选「禁用」+ `bbr` + 不勾「丢弃无效数据包」。
   ```sh
   # 绕过 Linux 6.18 下 xt_FLOWOFFLOAD 转发 WireGuard (WG1) 隧道导致的丢包与卡顿
   iptables -I forwarding_rule 1 -i WG1 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
   iptables -I forwarding_rule 1 -o WG1 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
   ip6tables -I forwarding_rule 1 -i WG1 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
   ip6tables -I forwarding_rule 1 -o WG1 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
   ```

---

## 五、本地交付前必跑校验命令（在仓库根目录执行）

```powershell
# 1. 确认底座 config 未被任何修改（必须无输出）
git diff aarch64/Lede2512/Lede2512_FOL.config

# 2. 同步 plugins.cfg 分组并验证幂等性
python aarch64/scripts/build_plugins_cfg.py

# 3. 分别生成 N1 与 X96 最终配置并用严格校验（无报错即说明除外部 feed 新增包外全部就位）
python aarch64/scripts/gen_config.py --base aarch64/Lede2512/Lede2512_FOL.config --plugins aarch64/Lede2512/plugins.cfg --device n1 --out /tmp/test-n1.config
python aarch64/scripts/gen_config.py --base aarch64/Lede2512/Lede2512_FOL.config --plugins aarch64/Lede2512/plugins.cfg --device x96 --out /tmp/test-x96.config
python aarch64/scripts/gen_config.py --plugins aarch64/Lede2512/plugins.cfg --verify /tmp/test-x96.config --verify-ignore aarch64/Lede2512/verify-ignore.txt

# 4. Shell 脚本语法检查（Windows 下可用 Git Bash）
bash -n aarch64/Lede2512/2512diy-part2.sh
bash -n aarch64/autoVersion.sh
```
