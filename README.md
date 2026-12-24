# Lede 25.12 云编译说明（先看这里）

本仓库在 GitHub 上云编译 **Lede（coolsnowwolf/lede，master 分支）openwrt-25.12** 固件，  
目标是 **Phicomm N1 (s905d)** 与 **X96 Max+ (s905x3)** 两个电视盒子。

全程只改仓库里的文本文件 + 在 Actions 页面点几下，**不需要本地编译环境，也不需要 SSH / make menuconfig**。

> **AI Agent / 最新维护规范**：若本文历史章节与仓库现状有出入，一律以根目录 [AGENTS.md](./AGENTS.md) 和实际代码为准。

> **2026-10-17 变更**：  
> · 修正 `F打包_*` 的 `Invalid workflow file` 报错（`jobs.<id>.name` 不支持 `env` 上下文，已改为字面量）；  
> · 修正 Python 包 wheel 名补丁的误伤（`itsdangerous` 等包编译失败）；  
> · `gen_config.py` 新增**平台自动锁定**，换别人的 config 不再需要手改平台行（见 4.1）；  
> · 补齐网页上传漏掉的 7 个文件，并把碎片提交整理成 4 个有意义的提交。
>
> 2026-10-16 变更：旧版本号 `1806` 全部改名为 `2512`（目录、文件名、工作流名、标签名、脚本内容都已同步），  
> 并移除了老版 Docker 界面 `luci-app-docker`（继续使用 `luci-app-dockerman`）。  
> 改名前的老文件备份在仓库外的 `_旧版本备份/` 里。

---

## 一、六个工作流的分工

**主力四个**（编译 + 两个打包 + 重建清单）：

| 工作流（Actions 里的名字）  | 作用                                           | 产出标签                                 |
| ------------------ | -------------------------------------------- | ------------------------------------ |
| `编译Lede2512_FOL`   | 编译 rootfs（两个设备共用一套插件清单，只有编译参数不同）             | `Build2512-N1`、`Build2512-X96`（中间产物） |
| `F打包_Lede2512_N1`  | 用 openwrt_packit 把 N1 的 rootfs 打成 `.img.gz`  | `Lede2512-N1-日期时间`                   |
| `F打包_Lede2512_X96` | 用 openwrt_packit 把 X96 的 rootfs 打成 `.img.gz` | `Lede2512-X96-日期时间`                  |
| `重建插件清单`           | 按字典重新生成 `plugins.cfg`（改插件清单时才用）              | —                                    |

**辅助两个**（平时不用管）：

| 工作流                 | 作用                                                      |
| ------------------- | ------------------------------------------------------- |
| `删除旧工件和缓存`          | 删掉旧的 workflow run 和编译缓存，省存储配额，可手动跑                      |
| `提取Lede2512-config` | 备用：在线 SSH 进 Actions 提取 `.config`，**有封号风险，用不上别动**（见文末备忘） |

**运行顺序**：先跑 `编译Lede2512_FOL`（界面里选 `all` / `n1` / `x96`），成功后分别跑两个 `F打包_*`。

> `Build2512-N1` / `Build2512-X96` 是**编译中间产物**（只放 rootfs，供 Flippy 取用），  
> 名字固定、每次编译覆盖，不会在 Releases 页面累积；已标为预发布（Pre-release），  
> 会被折叠到页面的 Pre-releases 区，正式固件 `Lede2512-*-日期时间` 排在前面。

---

## 二、编译前自选插件 —— `aarch64/Lede2512/plugins.cfg`

在 GitHub 网页上直接编辑这个文件，改完提交，然后运行 `编译Lede2512_FOL` 即可。语法：

```
on    CONFIG_PACKAGE_luci-app-openclash      # 编译进固件
off   CONFIG_PACKAGE_luci-app-ramfree        # 不编译（自动写 "# CONFIG_xxx is not set"）
skip  CONFIG_PACKAGE_luci-app-cpe            # 脚本不干预，保持基线 config 原值
```

- 清单按分组排列（第一组「目前在用（必需）」→ Docker（dockerman）→  
  LuCI 应用插件 / 主题 / 协议 → Wifi 基础包 / 下载工具 …），每行末尾 `#` 后面是说明，随便改，不影响解析。  
  当前真实条目统计以 `plugins.cfg` 文件头部注释为准（截至 `2026-12-24` 为 **93 组 / 516 项，on 59 项 / off 457 项**）。
- **加插件**：在文件最末尾「自定义追加区」加一行；包名直接写（会自动补 `CONFIG_PACKAGE_` 前缀），  
  基线 config 里没有的条目脚本会自动补上代码。
- **同一个条目写多次时，以最后一行那一行为准**，所以追加区可以覆盖上面的分组开关。
- **依赖保护**：某个 `off` 的项如果被某个 `on` 的插件依赖（OpenWrt 的 `select` 依赖），  
  `make defconfig` 会自动把它重新打开，编译日志里会打印「已自动保留」，不会把固件搞坏。
- 文件末尾有「已排除」区，列出了不再参与清单的条目（目前是老版 `luci-app-docker` 那一组）。

### 关于 `skip` 和 `=m`

基线 config 里 `CONFIG_xxx=m` 的项意思是「只编成 ipk 包、不装进固件」。  
清单里这类项默认写成 `skip`（保持 `=m` 原样），想把它装进固件就把 `skip` 改成 `on`。  
当前属于这种情况的有：`luci-app-cpe`、`luci-i18n-cpe-zh-cn`  
（`kmod-fast-classifier`、`kmod` 是 turboacc 用的，本来就不该进固件）。

### 关于 Docker

**用的是 `luci-app-dockerman`（新版 LuCI 界面），不是 `luci-app-docker`。**  
这两个是两个不同的插件，容易搞混：

| 插件                   | 状态    | 说明                                                                                 |
| -------------------- | ----- | ---------------------------------------------------------------------------------- |
| `luci-app-dockerman` | **开** | 新版界面，在清单第 2 组「Docker（dockerman）」。需要配套引擎 `dockerd` / `docker` 和依赖 `luci-lib-docker` |
| `luci-lib-docker`    | **开** | 旧版 `dockerman` 依赖记录（注：`25.12` 新版 `dockerman` 已不再强依赖此旧包，当前已在 `verify-ignore.txt` 豁免） |
| `luci-app-docker`    | **关** | 老版 Python 界面（配套 `python3-docker`、`python3-dockerpty`），已从清单里排除                      |

插件字典里删掉了「Docker容器」这一整段（16 条），所以清单里的这套是靠  
`build_plugins_cfg.py` 的 `FORCE_GROUP` 强制归到一组、状态以基线 `.config` 为准。

将来想改回老版 `luci-app-docker`：编辑 `build_plugins_cfg.py` 里的 `EXCLUDE_SYMBOLS`，  
再跑一次「重建插件清单」。整个 Docker 不要了：把「Docker（dockerman）」组里 12 项全改成 `off` 即可。

---

## 三、重建 / 一键生成 plugins.cfg

`aarch64/scripts/build_plugins_cfg.py` 把两样东西合并成一份可读可改的清单：

1. 插件字典 `aarch64/Lede2512/插件字典.tsv`（每行 = 一个 CONFIG 项的写法 + 中文分组标签）
2. 基线 `Lede2512_FOL.config` 的真实 on/off 状态（并读取 config 里自带的 `#注解` 当分组标签）

**三种跑法，选一种就行：**

| 方式              | 怎么做                                                        | 需要什么          |
| --------------- | ---------------------------------------------------------- | ------------- |
| ① 网页一键（推荐）      | Actions →「重建插件清单」→ Run workflow                            | 什么都不需要        |
| ② 本地一键（Windows） | 双击 `aarch64/scripts/一键重建插件清单.bat`                          | 电脑上有 Python 3 |
| ③ 本地命令行         | `python3 aarch64/scripts/build_plugins_cfg.py`（**不带参数即可**） | 有 Python 3    |

方式①跑完会把新的 `plugins.cfg` 自动提交回仓库（运行界面里可以选「不提交」，只下载产物）。  
方式②③在本机更新 `aarch64/Lede2512/plugins.cfg`，自己提交/上传即可。

> 平时只是增删插件的话，**直接编辑 `plugins.cfg` 就够了**，不用跑这个脚本。  
> 只有「字典改了」或「换了新基线 config」时才需要重建。

### 重建的两个坑（很重要）

**坑 1：分组里的 on/off 每次重建都按基线 config 重算。**
你在分组里手改过的开关会被清掉（基线是 `=y` 就还原成 `on`）。
所以「固定不要某个插件」不要在分组里改，写到末尾的「自定义追加区」（见下一节）。

重建的顺序是：

```
先准备好基线 config / 字典  →  再重建  →  最后精调 plugins.cfg 的 on/off
```

反过来做（先精调分组、后重建）等于白改。

唯一的例外是**「自定义追加区」**：那里的手写条目重建时会自动带过来，还会回写到分组里。
想连它一起清掉，加 `--no-keep`。

**坑 2：只收基线 config 里出现过的条目。** 生成器里有一条 `if key in state` 判断：  
字典里有、**基线 config 里完全没有**的 CONFIG，跑多少次重建都不会出现在清单里。  
要加这种插件，只能在清单末尾的「自定义追加区」手写一行：

```
on   CONFIG_PACKAGE_luci-app-xxx
```

`gen_config.py` 会把它追加到最终 `.config` 末尾，`make defconfig` 能认。

这一区**不会被重建冲掉**——生成器重建时会回读旧 `plugins.cfg`，把这批手写行原样搬到新文件里，
并在标题块内标注「上次保留下来的手写条目有 N 行」。相关参数：

| 参数 | 作用 |
| --- | --- |
| 默认（不加参数） | 从 `--out` 指向的旧文件里继承追加区 |
| `--keep-from <文件>` | 从指定文件继承（例如想拿另一份清单的追加区） |
| `--no-keep` | 不继承，整份覆盖（旧行为） |

只认「注释行」和「合法的 `on` / `off` / `skip` 条目」，其它脏行会被丢弃并打印提示。

### 不想要某个插件：只在 `plugins.cfg` 写一行 `off`

**永远不需要改脚本。** 在 `plugins.cfg` 末尾的「自定义追加区」加一行：

```
off   luci-app-mosdns
```

这一行会同时做到两件事：

1. 最终 `.config` 里压掉基线的 `=y` → `# CONFIG_PACKAGE_luci-app-mosdns is not set`；
2. 重建清单时被原样保留，并**自动回写到上面的分组里**，分组那边也显示成 `off`。

原因是 `gen_config.py` 的规则是「后面的覆盖前面的」，而追加区在文件最末尾，所以它对分组里同名的 `on` 有最终裁决权。

| 写法 | 语义 | 基线是 `=y` 时 |
| --- | --- | --- |
| 分组里写 `off` | 本次生效 | **不编**，但重建后被基线还原成 `on` |
| 追加区写 `off` | 固定生效 | **不编**，重建后仍然是 `off` |

所以：**临时改一次 → 改分组；固定不要 → 写追加区。** 拿不准就写追加区，两种场景都不会出错。

另外要注意，**关插件要关两处**，它们管的是两件不同的事：

| 文件 | 管什么 | mosdns 当前取值 |
| --- | --- | --- |
| `aarch64/Lede2512/thirdparty.cfg` | 克不克隆第三方**源码** | `off  block mosdns`（跳过克隆） |
| `aarch64/Lede2512/plugins.cfg` | 编不编进**固件** | 追加区里 7 项全 `off` |

只关 `thirdparty.cfg` 的效果是「不克隆新源码」，但 feeds 自带的那份源码还在，
基线 `CONFIG_PACKAGE_mosdns=y` 会把它照编进固件 —— 体积和时间都白花。

> `EXCLUDE_SYMBOLS`（在 `build_plugins_cfg.py` 里）是另一套语义：**不进清单、保持基线原值**。
> 基线 `=y` 的话照样编进固件，等于没关。它只用于「不想在清单里看到这一行」，不是「关掉它」。

---

## 四、增加第三方插件 —— `aarch64/Lede2512/thirdparty.cfg`

```
# 关掉不用的内置克隆块（省编译时间、少踩坑）
off block openclash
off block ddns-go

# 新增第三方插件：一行一个仓库
on  repo https://github.com/xxx/luci-app-yyy.git master package/yyy luci-app-yyy:luci-app-yyy
```

- `block` 控制 `2512diy-part2.sh` 里已有的第三方克隆块（smartdns / kenzok8-small / helloworld /  
  passwall-packages / passwall / passwall2 / lua-maxminddb / amlogic / mosdns / ddns-go / openclash / vim）。
- `repo` 行会自动 `git clone`；`复制映射`（`源子目录:目标目录`）用于「包在仓库子目录里」的情况，  
  有映射时克隆目录会在复制完成后自动删除。
- 需要编译工具 / 打补丁 / 改文件的特殊插件，写进同目录的 `thirdparty.sh`。

### 4.1 换一份别人的 config —— 平台会自动锁定

拿别人的 `.config` 来改自己的插件，**不需要手工改平台相关的行**：

1. 备份现有 `aarch64/Lede2512/Lede2512_FOL.config`（改名成 `.bak-日期` 或移到 `_旧版本备份/`）；
2. 把别人的 config 复制进来，**文件名必须是 `Lede2512_FOL.config`**；
3. 双击 `aarch64/scripts/一键重建插件清单.bat` 重新生成 `plugins.cfg`；
4. 在 `plugins.cfg` 里把不想要的功能改成 `off`。

第 3 步是关键：`plugins.cfg` 的 on/off 是**按基线 config 的真实状态**生成的，  
所以换 config 后必须重建，否则清单还是旧的。**重建会覆盖你在 `plugins.cfg` 里的手动修改**，  
所以顺序一定是「先换 config → 再重建 → 最后精调」。

**平台不需要你管。** `gen_config.py` 在合成 `.config` 时会强制把平台身份写成固定值：

```
CONFIG_TARGET_armsr=y
CONFIG_TARGET_armsr_armv8=y
CONFIG_TARGET_BOARD="armsr"
CONFIG_TARGET_SUBTARGET="armv8"
CONFIG_TARGET_ARCH_PACKAGES="aarch64_generic"
```

即使别人的 config 原本是 `x86`、树莓派或别的板子，也会被自动改写，编译日志里会打印一条醒目提示：

```
!! 注意：基线 config 的目标平台检测到 x86，不是本项目固定的 armsr/armv8。
!! 已自动改写为 armsr/armv8（aarch64_generic），你不需要再手工改 config。
```

只锁「平台身份」；`CONFIG_TARGET_ROOTFS_PARTSIZE`（根分区大小）、内核选项等用户偏好  
仍然保持基线 config 的原值。

⚠️ 平台能自动纠正，但**包选择不能**。别人 config 里如果开了你没有源码的第三方插件，  
`make defconfig` 会把它们丢掉并打 warning（不影响编译）；想彻底干净就在 `plugins.cfg` 里 `off`。

### 4.2 编译报错的补丁代码放哪个脚本

先记住工作流的真实执行顺序，所有判断都基于它：

```
part1 → feeds update -a → feeds install -a → part2 → make defconfig → make download → make
```

（`part2` 内部只执行 `./scripts/feeds update -i` 离线重建索引和 `./scripts/feeds install -a`，不再重复联网全量 `update -a`，然后依次调用 `clone_thirdparty.sh`、`thirdparty.sh`。）

| 要改的东西                                                                 | 放哪个脚本                                                            | 为什么                                         |
| --------------------------------------------------------------------- | ---------------------------------------------------------------- | ------------------------------------------- |
| `package/lean/*`、`include/*`、`target/*`、`package/base-files`（lede 自带） | **`2512diy-part1.sh`**                                           | 克隆完 lede 就存在；跑在 feeds update 之前，最不会被覆盖      |
| `feeds/packages/*`、`feeds/luci/*`（feeds 里的包）                          | **`2512diy-part2.sh`**，且必须写在 `./scripts/feeds install -a` **之后** | feeds 目录那时才存在；写在其前面容易被 `feeds install -a` 覆盖 |
| 第三方克隆进来的包                                                             | **`aarch64/Lede2512/thirdparty.sh`**                             | 克隆完成后自动执行                                   |
| 装编译依赖、改全局环境                                                           | `2512diy-part2.sh` 开头                                            | 早执行                                         |

**三个坑：**

- **sed 少一个空格就静默失效。** 真实 Makefile 是 `include $(INCLUDE_DIR)/package.mk`，  
  `include` 后面**有空格**；写成 `include$(INCLUDE_DIR)` 匹配不到，你以为补丁打上了其实没有。
- **不要硬编码交叉编译器前缀。** 用 `$(TARGET_CROSS)gcc` / `$(TARGET_CROSS)g++`，换平台自动正确。
- **`make package/xxx/clean` 不要写进 diy 脚本。** 那时 `.config` 还没生成（`make defconfig` 在后面），  
  而且 `part2` 开头已经 `rm -rf staging_dir build_dir`，清理本就是多余的。

**通用骨架**（判存在 + 判幂等 + 打日志，三样缺一不可）：

```bash
MK=package/lean/xxx/Makefile          # 或 feeds/packages/.../Makefile
if [ ! -f "$MK" ]; then
    echo "[part1] 跳过：$MK 不存在"
elif grep -q '你的标记字符串' "$MK"; then
    echo "[part1] 已修补过，跳过"
else
    sed -i '你的替换' "$MK"
    echo "[part1] 已修补 $MK"
fi
```

---

## 补充 A、Syncthing：固件内置升级与磁盘挂载保护

以前的做法是每次刷完固件、SSH 上去手动跑 `syncthing-upgrade.sh`：把 `/usr/bin/syncthing`
换成官方 v2 二进制，再把 `/etc/init.d/syncthing` 换成带挂载保护的极简版。
现在这两步都在**编译期**做完，刷完就能用。

### A.1 为什么必须换掉 feed 里的版本

`feeds/packages/utils/syncthing` 停在 **1.24.0**，是 go1.27.1 编的，带 Go 1.26+ 的
`crypto/tls` 会话票据缺陷，运行中会持续 panic 重启。官方 v2 只发布 tar.gz、没有 ipk，
所以只能绕过 opkg 直接替换二进制。

### A.2 四个文件，覆盖到 feed 包内

| 本地文件（`aarch64/Lede2512/syncthing/`） | 覆盖到 | 作用 |
| --- | --- | --- |
| `syncthing-bin.mk` | `feeds/packages/utils/syncthing/Makefile` | 改为下载官方 linux-arm64 预编译包，不编 Go 源码 |
| `syncthing.init` | 同上包内 `files/syncthing.init` | 极简 procd 启动脚本，含挂载点校验 + 有限等待 |
| `syncthing.conf` | 同上包内 `files/syncthing.conf` | 默认 UCI：`enabled=1` / `home=/mnt/sda1/Syncthing` / GUI 8586 |
| `99-syncthing` | 同上包内 `files/99-syncthing`（新增，非覆盖） | Block 热插拔钩子，安装到 `/etc/hotplug.d/block/`，盘挂上后自动拉起 |

四个 `cp` 都在 `2512diy-part2.sh` 末尾（`feeds install -a` 之后）。原 Makefile 会先备份成
`Makefile.feed.bak`。`99-syncthing` 每次编译都无条件覆盖，因为它没有版本概念，改了就生效。

效果：**不再构建 `golang/host`**（省 8~15 分钟），opkg 里版本号是真实的 2.x，
LuCI「软件包」页不再显示 1.24.0，也就不用再 `opkg flag hold`。

### A.3 跳过逻辑

两种情况不会重复干预，可以放心反复编译：

- Makefile 里已有 `ST-OFFICIAL-BIN` 标记 → 不再覆盖；
- feed 的 `PKG_VERSION` 已 ≥ `ST_VER`（上游自己跟进了 2.x）→ 保留源码编译，
  **但仍会覆盖 init**，因为挂载保护必须留在固件里。

要升到更新的官方版本，只改 `2512diy-part2.sh` 里两行：

```bash
ST_VER=2.1.7                       # 改成新版本号（不带 v）
ST_SHA256=<该版本 linux-arm64 tar.gz 的 sha256>
```

SHA256 取自 GitHub release API 的 `digest` 字段。写错会在 `make download` 阶段直接报
hash 不匹配，不会带着坏文件往下走。

### A.4 磁盘挂载保护（重点）

`syncthing.init` 在 `start_service()` 里先校验 `home` 所在挂载点，**先等 20 秒再放弃**：

```sh
case "$home" in
/mnt/*)
	mp=$(echo "$home" | cut -d/ -f1-3)
	_waited=0
	while [ "$_waited" -lt 10 ]; do
		grep -q " $mp " /proc/mounts && break
		sleep 2
		_waited=$((_waited + 1))
	done
	if ! grep -q " $mp " /proc/mounts; then
		logger -t syncthing "等待 20 秒后 $mp 仍未挂载，拒绝启动（避免生成新 Device ID）"
		return 1
	fi
	;;
esac
```

（上面是节选，实际文件里还有首轮/就绪后的日志行。）

**为什么必须这么做**：`home` 指向外接盘上的目录，盘没挂上时那个路径只是个空目录。
Syncthing 会在 rootfs（eMMC）里凭空创建 home、生成一套全新证书，Device ID 随之漂移，
已配对设备全部失效，同步数据也写进 eMMC。本机历史上已因此漂移过三次。

**盘确实没挂上时会怎样**：等满 20 秒仍未挂载 → 拒绝启动，syslog 留一条记录。

这时不用管它：盘一旦挂上，`/etc/hotplug.d/block/99-syncthing` 会被触发，检测到
「挂载点已就绪 + 进程不存在」后自动执行 `/etc/init.d/syncthing start`。运行中拔插硬盘
同样适用，插回来就自动恢复。

手动 restart 只在钩子没生效时兜底（例如钩子文件被覆盖、或你手工改了 UCI）：

```sh
mount | grep sda1                      # 先确认 /mnt/sda1 已挂载
pidof syncthing                        # 空输出说明确实没在跑
/etc/init.d/syncthing restart
```

服务被拒绝启动时 syslog 里会有一条 `等待 20 秒后 /mnt/sda1 仍未挂载，拒绝启动`，
用 `logread | grep -i syncthing` 能看到。

### A.5 全新刷机与 sysupgrade 的差别

`/etc/config/syncthing` 是 conffile：

- **sysupgrade**（保留配置）：沿用设备上已有的 `home` / `gui_address` / `enabled`，
  A.2 里的默认值不生效；
- **全新刷机 / 恢复出厂**：用 A.2 的默认值，`enabled=1`，开机即尝试启动。
  若此时外接盘还没插或还没挂上，init 等 20 秒后放弃 —— 之后插盘或挂载完成时，
  A.2 的热插拔钩子会自动拉起，不需要手动 restart。

### A.6 和 `syncthing-upgrade.sh` 的关系

固件里的二进制已是 v2，**不需要再跑那个脚本**。它现在的用途只剩两个：
升级到比固件更新的版本（`sh syncthing-upgrade.sh v2.2.0`）、或者 `--check` 查状态。
注意它内部也会重写 init 文件，内容与固件里这份一致，重写无副作用。

---

## 补充 B、内核 6.18 的 `kmod-fs-nfs-common-rpcsec` 打包缺陷（上游已修复，临时补丁已删除）

2026-10-28 至 11-04 期间，Lede 的内核升到 6.18.58 后，`make` 会在 `package/kernel/linux` 阶段失败：

```
Package kmod-fs-nfs-common-rpcsec is missing dependencies for the following libraries:
krb5.ko
make[3]: *** [modules/fs.mk:534: .../kmod-fs-nfs-common-rpcsec_6.18.58-1_aarch64_generic.ipk] Error 1
```

**不是本地配置错。** 内核 6.18 把 Kerberos 加密库从 `rpcsec_gss_krb5` 里拆出来，单独生成
`crypto/krb5/krb5.ko`；而当时 `fs.mk` 里该包的 `FILES` 只有 `auth_rpcgss.ko` 和
`rpcsec_gss_krb5.ko`，没有任何 kmod 包认领 `krb5.ko` → 被 ipk 依赖校验（`.ko` 的 `depends` 字段）拦下。
`kmod-fs-nfsd` 依赖本包，会跟着一起失败。

当时在 `2512diy-part2.sh` 末尾加过一段临时补丁，给 `FILES` 补一行 `$(LINUX_DIR)/crypto/krb5/krb5.ko`。

**2026-11-05 确认上游已自行修好，该临时补丁已从 `2512diy-part2.sh` 删除。** 上游 `fs.mk` 现在的写法：

```make
  KCONFIG:= \
        CONFIG_RPCSEC_GSS_KRB5 \
        CONFIG_CRYPTO_KRB5@ge6.18 \
        CONFIG_CRYPTO_KRB5ENC@ge6.18
  FILES:= \
        $(LINUX_DIR)/net/sunrpc/auth_gss/auth_rpcgss.ko \
        $(LINUX_DIR)/net/sunrpc/auth_gss/rpcsec_gss_krb5.ko \
        $(LINUX_DIR)/crypto/krb5/krb5.ko@ge6.18 \
        $(LINUX_DIR)/crypto/krb5enc.ko@ge6.18
```

上游的修法比当初的临时补丁更完整：连 `krb5enc.ko` 一起打包，并用 `@ge6.18` 限定只在 6.18 及以后生效。

两点说明：

- **不需要关 `nfs-kernel-server`**，也不需要改内核 KCONFIG —— 内核由 `Files` 标签提供预编译件，
  改 KCONFIG 不会重新生成 `.ko`，只有补 `FILES` 才能让这个模块被打进 ipk。
- 若将来又出现同样的 `missing ... krb5.ko`，说明上游回退了这次修复。届时在
  `2512diy-part2.sh` 末尾重新加回「补 `FILES`」的那段即可，不要改 KCONFIG。

---

## 补充 C、FileBrowser 网页文件管理（第三方界面 + 官方预编译二进制）

> **2026-12-08 状态更新**：FileBrowser 已从当前固件移除（`feeds.conf.default` / `2512diy-part1.sh` 接线已删，`plugins.cfg` 设为 `off`），本节保留作为历史接入记录供日后恢复参考。

2026-11-05 接入。来源：`https://github.com/sxml/luci-app-filebrowser`（Lua/CBI 界面）。

### C.1 为什么不是「克隆下来就能用」

那个仓库**只有界面，没有可执行文件**。作者在 README 里写明了：官方二进制至少 32 MB，所以 ipk 不集成。
直接编译进固件的结果是：菜单能出现，但点开永远起不来，除非手工把 33 MB 下到设备上。

它自带的两个运行文件也都有问题：

| 文件 | 原样的问题 |
|---|---|
| `root/etc/config/filebrowser` | `executable_directory` 默认 `/tmp`。`/tmp` 是 tmpfs，重启清空 → 每次开机都要重新下载 33 MB |
| `root/etc/init.d/filebrowser` | 不是 procd：`&` 丢后台、`kill -9` 停机、无 respawn；也没有挂载点校验 |

### C.2 补齐的三处（现已位于独立 feed 仓库）

> 2026-11-05 二次调整：这部分代码**已整体迁出**到独立仓库
> `https://github.com/sxml2015/Actions-OpenWrt-FileBrowser`，
> 作为标准 feed 提供给本固件项目。下表是迁出后的落点（路径相对插件仓库根目录）。

| 落点 | 作用 |
|---|---|
| `filebrowser-bin/Makefile` | 下载官方 `linux-arm64-filebrowser.tar.gz`，只装 `/usr/bin/filebrowser`。不编源码、不跑 npm |
| `luci-app-filebrowser/root/etc/config/filebrowser` | 默认配置：`executable_directory` 为 `/usr/bin`，`enable` 保持 `0` |
| `luci-app-filebrowser/root/etc/init.d/filebrowser` | 启动脚本：procd 版，补可执行文件校验与 `/mnt` 挂载点校验 |

本仓库这边只剩一行接线，写在 `2512diy-part1.sh`：

```bash
echo 'src-git filebrowser https://github.com/sxml2015/Actions-OpenWrt-FileBrowser.git' \
    >> feeds.conf.default
```

它必须在 `feeds update` 之前执行 —— part1 正是那个时机。之后 `feeds update -a` /
`feeds install -a` 会自动把两个包装进源码树，`make defconfig` 就能识别那两个 `CONFIG_`。

### C.3 为什么不用 feeds 里的 `utils/filebrowser`

feeds 里确实有这个包，但它有两个硬伤：

1. `Build/Compile` 里有 `npm ci` + `npm run build`，需要 `node/host`。构建慢，且依赖 npm 网络。
2. 它会安装 `/etc/config/filebrowser` 与 `/etc/init.d/filebrowser`，与 `luci-app-filebrowser`
   自带的同名文件**冲突**。

所以本项目的做法是：`CONFIG_PACKAGE_filebrowser` 保持 `is not set`，只用第三方界面 + 自己的二进制包。

### C.4 体积代价

| 项目 | 数值 |
|---|---|
| 官方压缩包 | 14,809,727 字节（14.1 MB） |
| 解压后二进制 | 34,537,634 字节（32.9 MB） |
| 固件增量 | 约 20 MB（squashfs 压缩后，随内容不同有浮动） |

不需要时把 `plugins.cfg` 末尾那三行 `on` 改成 `off`，下次编译即不再包含。

### C.5 首次使用

1. 刷好固件，进 LuCI：**NAS → File Browser**。
2. 默认 `enable` 是关闭的。先改密码（默认 `admin`），再打开开关，保存并应用。
3. 默认根目录 `/root`，端口 `8088`。要改数据盘就把根目录写成 `/mnt/sda1`——
   启动脚本会先查 `/proc/mounts`，盘没挂上则拒绝启动，不会把文件写进 rootfs。
4. 日志在 `/var/log/filebrowser.log`，同时在 `logread` 里带 `filebrowser` 标签。

### C.6 版本升级

在**插件仓库**里改 `filebrowser-bin/Makefile` 两个字段：

```make
PKG_VERSION:=2.63.23
PKG_HASH:=c55b3450b6ac07ef73b5b49f0b2955a8e755100b71af1df73f9e5d25b12fd27a
```

`PKG_HASH` 取自 GitHub release API 对应 asset 的 `digest` 字段（去掉 `sha256:` 前缀）。
官方**不发布** `.tar.gz.sha256` 附件，不要去试。

两点实测记录：

- 压缩包内是**扁平结构**（`CHANGELOG.md` / `LICENSE` / `README.md` / `filebrowser`），
  解包**不能**加 `--strip-components=1`，否则二进制会被当成目录名剥掉、装出空包。
- 官方 v2 仍支持 `--username` / `--password`（哈希后传入），所以界面里「初始用户名/密码」有效。

### C.7 为什么拆成独立仓库

原先界面从 `thirdparty.cfg` 克隆、二进制包和配置由 `2512diy-part2.sh` 现场生成，改任何一处都要动固件项目。
现在整个插件（界面 + 二进制包 + 配置 + 启动脚本）都在插件仓库里，固件项目只有一行 `src-git`。

| 要改什么 | 改哪里 | 固件项目要不要动 |
|---|---|---|
| 升 FileBrowser 版本 | 插件仓库 `filebrowser-bin/Makefile` | 不用 |
| 改默认端口/根目录/密码 | 插件仓库 `luci-app-filebrowser/root/etc/config/filebrowser` | 不用 |
| 改启动逻辑 | 插件仓库 `luci-app-filebrowser/root/etc/init.d/filebrowser` | 不用 |
| 改界面 | 插件仓库 `luci-app-filebrowser/luasrc/**` | 不用 |
| 整个插件不要了 | 本仓库 `plugins.cfg` 末尾三个 `on` 改 `off` | 要（一行） |

推送插件仓库后，固件下次编译执行 `feeds update -a` 就会取到最新代码。注意
`/etc/config/filebrowser` 是 conffile，设备上用 sysupgrade 升级会**保留旧配置**，
新的默认值只在全新刷机时生效。

---

## 五、N1 / X96 分开编译

`编译Lede2512_FOL` 运行时可以在界面上选 `all` / `n1` / `x96`。  
两个设备唯一的差别是编译参数（唯一来源是 `aarch64/scripts/gen_config.py` 里的设备表）：

| 设备                 | CPU           | CONFIG_TARGET_OPTIMIZATION                           |
| ------------------ | ------------- | ---------------------------------------------------- |
| Phicomm N1 (s905d) | 4× Cortex-A53 | `-Os -pipe -march=armv8-a+crypto -mtune=cortex-a53`  |
| X96 Max+ (s905x3)  | 4× Cortex-A55 | `-Os -pipe -march=armv8-a+crypto -mtune=cortex-a55`  |

两个矩阵任务使用**独立编译缓存**（`Build2512-N1` / `Build2512-X96`），互不污染。

关于这两个参数的差别（**决定能不能刷到别的盒子上的是 `-march`，不是 `-mtune`**）：

- `-march=armv8-a+crypto`（N1 与 X96 均启用）会让编译器真的生成 AES / SHA 硬件指令，  
  加解密性能明显更好（OpenSSL、WireGuard、代理类插件受益），  
  **代价是只能跑在支持 crypto 扩展的 CPU 上**——N1 的 A53 与 X96 的 A55 均带 crypto 所以都能跑，  
  但放到不带 crypto 的老盒子会 illegal instruction 崩。
- `-mtune=cortex-a53` / `-mtune=cortex-a55` **不影响兼容性**，只告诉编译器分别按 A53 或 A55 的流水线做指令调度。  
  它和 `-march` 是独立的：两台设备的 `-march` 均为 `armv8-a+crypto`，差异仅在流水线调度调优。

## 六、Flippy 打包区分设备

- 每个 Flippy 工作流只跑自己设备的打包脚本：  
  N1 → `mk_s905d_n1_basic.sh` + `mk_s905d_n1_plus.sh`；  
  X96 → `mk_s905x3_multi_basic.sh` + `mk_s905x3_multi_plus.sh`。
- 内核文件从 `Files` 标签自动下载（`aarch64/getImgs.sh` + `aarch64/scripts/dl_release.sh`），  
  **不再需要手动去 API 页查 release 数字 ID**；换标签只改 `FILES_TAG`。
- 发布标签：`Lede2512-N1-<日期时间>` / `Lede2512-X96-<日期时间>`。
- 晶晨宝盒的 Releases 关键字会按设备自动写成 `Lede2512-N1` / `Lede2512-X96`，避免刷错固件。

---

## 七、相关文件一览

```
.gitattributes            换行符策略（仓库内强制 LF，防止在 Windows 上改出 CRLF）
.gitignore                忽略规则（Python 缓存、备份文件、临时产物）
.github/workflows/
  Lede2512_FOL.yml        编译（双设备矩阵，界面选 all/n1/x96）
  Flippy_Lede2512_N1.yml  N1 打包
  Flippy_Lede2512_X96.yml X96 打包
  Rebuild_Plugins.yml     重建插件清单（一键）
  remove-old-artifacts.yml 定期清理旧工件和缓存
  sshLede2512.yml         在线 SSH 提取 .config（备用，小心封号）
aarch64/Lede2512/
  Lede2512_FOL.config     基线 config（目标平台/系统/内核/基础包），一般不用改
  plugins.cfg             插件清单 ← 平时主要改这个
  插件字典.tsv            插件字典（重建清单的依据，来自「批处理字典」）
  thirdparty.cfg          第三方插件清单与开关 ← 需要时改这个
  thirdparty.sh           第三方插件特殊处理钩子
  feeds.conf.default      feeds 源（luci 用的是 openwrt-25.12 分支）
  2512diy-part1.sh        feeds 之前的自定义（git 克隆）
  2512diy-part2.sh        移除包 / 克隆第三方 / 编译修复
  syncthing/              Syncthing 补丁素材，编译期覆盖 feed 包（见「补充 A」）
    syncthing-bin.mk      替换 Makefile：改用官方预编译二进制，不编 Go 源码
    syncthing.init        替换 init：极简 procd 版 + home 挂载点校验
    syncthing.conf        替换默认 UCI：enabled=1 / home=/mnt/sda1/Syncthing
    99-syncthing          Block 热插拔钩子：盘挂上后自动拉起服务（见「补充 A」）
aarch64/scripts/          【GitHub 编译必须传】
  gen_config.py           .config 生成器（插件清单 + 设备参数 + 校验）
  build_plugins_cfg.py    plugins.cfg 生成器（不带参数 = 一键重建）
  clone_thirdparty.sh     按 thirdparty.cfg 克隆第三方插件
  tp_lib.sh               第三方开关读取函数
  dl_release.sh           按标签名下载 Release 全部资源
                          ---- 以下是「只在你本机用」的，可以不传 ----
  rebuild_plugins.sh      上面生成器的 Linux/macOS 版
  一键重建插件清单.bat      上面生成器的 Windows 双击版
aarch64/
  getImgs.sh              下载 Files 标签里的内核文件
  autoVersion.sh          把源码版本号写进打包用的 whoami
depends-ubuntu-2204       编译依赖清单（apt 包列表）
scripts/
  respawn_mks.sh          重新生成 openwrt_packit 打包脚本
  whoami                  打包用的版本标识模板
```


`aarch64/scripts/` 里那 2 个本地脚本**不传也不影响云端编译**——GitHub 是 Linux 环境，  
`rebuild_plugins.sh` / `.bat` 只在你自己电脑上双击用；真要重建清单，网页上点  
「重建插件清单」工作流即可。它们加起来才 2.7 KB，传上去也无害。

仓库里目前只剩一个「用不到」的目录：`general/`（P3TERX 模板遗留的第三方包源码 + 补丁，  
59 个文件 474 KB）。**2512 这条线全仓库 0 处引用它**，想精简仓库可以不传，不影响编译。  
（`aarch64/Lede2305/`、`aarch64/immortalwrt/` 两条老线和原作者的 `redo.sh` 已经移除。）

---

## 八、在新 GitHub 账号上部署这套项目

## 8.1 哪些文件要上传？

分三类，按需取舍。

### ① 必须传 —— 少一个云端就编译不起来

| 路径                                            | 说明                                       |
| --------------------------------------------- | ---------------------------------------- |
| `.github/workflows/Lede2512_FOL.yml`          | 编译主工作流                                   |
| `.github/workflows/Flippy_Lede2512_N1.yml`    | N1 打包                                    |
| `.github/workflows/Flippy_Lede2512_X96.yml`   | X96 打包                                   |
| `.github/workflows/Rebuild_Plugins.yml`       | 重建插件清单（网页一键）                             |
| `aarch64/Lede2512/` **整个目录**                  | 基线 config、插件清单、插件字典、第三方清单、diy 脚本、feeds 源 |
| `aarch64/scripts/gen_config.py`               | 编译时合成 `.config` —— **没它编译直接失败**          |
| `aarch64/scripts/build_plugins_cfg.py`        | 「重建插件清单」工作流要调用                           |
| `aarch64/scripts/clone_thirdparty.sh`         | 按 `thirdparty.cfg` 克隆第三方插件               |
| `aarch64/scripts/tp_lib.sh`                   | 第三方开关读取函数（被 `2512diy-part2.sh` 引用）       |
| `aarch64/scripts/dl_release.sh`               | 打包时按标签名下载 Release 资源                     |
| `aarch64/getImgs.sh`、`aarch64/autoVersion.sh` | Flippy 工作流会调用                            |
| `scripts/respawn_mks.sh`、`scripts/whoami`     | Flippy 打包用                               |
| `depends-ubuntu-2204`                         | 编译环境 apt 依赖清单                            |


### ② 建议留着 —— 不传不影响编译

| 路径                                           | 说明                           |
| -------------------------------------------- | ---------------------------- |
| `.gitignore`                                 | 挡掉 Python 缓存、备份文件、临时产物       |
| `.gitattributes`                             | 强制仓库内 LF，防止 Windows 改出 CRLF |
| `README.md`、`插件说明.md`                        | 说明书                          |
| `.github/workflows/sshLede2512.yml`          | 备用：在线 SSH 提取 `.config`（小心封号） |
| `.github/workflows/remove-old-artifacts.yml` | 定期清理旧工件和缓存，可单独跑              |
| `LICENSE`                                    | 原项目协议                        |

### ③ 可以不传 —— 本地用 / 已无引用

| 路径                                   | 原因                                            |
| ------------------------------------ | --------------------------------------------- |
| `aarch64/scripts/rebuild_plugins.sh` | 只在**你本机** Linux/macOS 上跑；云端用工作流重建即可           |
| `aarch64/scripts/一键重建插件清单.bat`       | 只在你本机 Windows 上双击用，云端执行不了 `.bat`              |
| `general/`（59 个文件 / 474 KB）          | P3TERX 模板遗留的第三方包源码与补丁，**全仓库 0 处引用**，2512 线用不到 |

> 一句话版：**只有 `general/` 和 `aarch64/scripts/` 里那两个本地脚本可以不传。**  
> 其余（`aarch64/Lede2512/`、`aarch64/scripts/` 的 5 个核心脚本、`aarch64/getImgs.sh`、  
> `aarch64/autoVersion.sh`、`scripts/`、`depends-ubuntu-2204`）缺一不可。
>
> 那两个本地脚本加起来才 2.7 KB，传上去也完全无害——只是云端永远用不到。  
> `general/` 占了仓库体积的大头，是最值得省掉的一项。

## 8.2 建仓库 + 传文件

1. 新账号 → 右上角 `+` → **New repository**。
2. 名称建议 `Actions-OpenWrt`，可见性选 **Public**  
   （Public 仓库的 Actions 分钟数免费且不限量；Private 每月只有 2000 分钟，编译很快就不够用）。
3. 传文件 —— **只用命令行，不要用网页上传**：

   ```bash
   cd <项目目录>
   git init
   git add -A
   git commit -m "init: Lede 25.12 云编译"
   git branch -M main
   git remote add origin https://github.com/<你的账号>/Actions-OpenWrt.git
   git push -u origin main
   ```

   > ⚠️ **为什么坚决不用网页 `Add file → Upload files`**：本项目实测踩过三个坑 ——  
   > ① **会漏文件**：一次上传漏了 7 个（`.gitattributes`、`.gitignore`、`README.md`、
   > `插件说明.md`、`2512SSHCONFIG.config`、`rebuild_plugins.sh`、`一键重建插件清单.bat`）；  
   > ② **绕过 `.gitattributes`**：把 Windows 的 CRLF 原样传上去，`插件字典.tsv` 就中过招；  
   > ③ **历史全是噪音**：每批文件一个 `Add files via upload` 提交，几十条压不下来。  
   > 另外**空仓库首页没有 `Add file` 按钮**（显示的是 Quick setup 引导页），
   > 入口是引导文字里的 `uploading an existing file` 链接，或直接访问 `/upload/main`。

   > **Windows 上 git 连不上 GitHub**（报 `CRYPT_E_REVOCATION_OFFLINE`）：
   > 执行 `git config --local http.sslBackend openssl` 换成 OpenSSL 后端即可，
   > Windows 自带的 schannel 后端拉不到证书吊销列表会直接失败。
4. 推送后到 **Settings → Actions → General**，这一页有两三个分组，按下表设即可：
   | 选项                                                         | 怎么设                                          | 说明                    |
   | ---------------------------------------------------------- | -------------------------------------------- | --------------------- |
   | **Actions permissions**                                    | 选 `Allow all actions and reusable workflows` | 公开仓库默认就是这个，一般不用动      |
   | **Workflow permissions**                                   | 选 `Read and write permissions`               | 建议开，但**不勾也能跑**。见下面的说明 |
   | `Require actions to be pinned to a full-length commit SHA` | **不要勾**                                      | 见下面的说明                |
   | `Allow GitHub Actions to create and approve pull requests` | **不要勾**                                      | 本项目不需要                |
   **为什么 `Workflow permissions` 不是必须的**：「重建插件清单」这个工作流自己就写了  
   `permissions: contents: write`，而工作流里显式声明的权限会**覆盖**这里的仓库默认值；  
   而且它的 checkout 用的是 `secrets.RELEASES_TOKEN || secrets.GITHUB_TOKEN`，  
   配了 PAT 就走 PAT，跟这个开关无关。开着只是为了以后新增工作流时省事。

   **为什么不要勾「Require actions to be pinned to a full-length commit SHA」**：  
   勾上之后，所有按版本号/分支引用的 action **会直接无法运行**，必须全部改成 40 位 commit SHA。  
   本项目 8 个 action、21 处引用全是 `@v4` / `@v1` / `@main` / `@master` 形式，勾了等于把整条流水线停掉。

   **为什么不要勾「Allow GitHub Actions to create and approve pull requests」**：  
   本项目所有工作流都是直接 `git push` 到 main（或发 Release），不创建 PR，勾上只会白白扩大权限面。

## 8.3 需要令牌吗？需要哪些？

需要 **1 个必加 + 2 个可选**，全部在  
**仓库 Settings → Secrets and variables → Actions → New repository secret** 里添加。

| Secret 名称            | 必需     | 用途                           |
| -------------------- | ------ | ---------------------------- |
| `RELEASES_TOKEN`     | **必需** | 发布 Releases、删除旧版本/旧工件、上传下载资源 |
| `TELEGRAM_BOT_TOKEN` | 可选     | 编译完成电报通知                     |
| `TELEGRAM_CHAT_ID`   | 可选     | 同上，两个一起才生效                   |

不配电报那一对也能跑：通知步骤加了 `continue-on-error`，失败了也不会把整个任务标红。

### 生成 `RELEASES_TOKEN`

1. 新账号右上角头像 → **Settings** → 左侧最下面 **Developer settings**  
   → **Personal access tokens** → **Tokens (classic)** → **Generate new token (classic)**。
2. Note 随便写（例如 `Actions-OpenWrt`），Expiration 建议选 90 天，或按自己需要选 No expiration。
3. 勾选权限（**只勾这两项，别的都不要勾**）：
   - `repo`（完整仓库权限，父项一勾，下面 5 个子项会自动跟着勾）— **必勾**；
   - `workflow`（独立一项，**不包含在 `repo` 里**，要单独勾）— 建议也勾上。

> **为什么不是只勾 `public_repo`？**  
> `public_repo` 只管公开仓库，功能上对本项目大多数操作够用，但有一处不稳：  
> 工作流里的「删除旧的工作流程运行」（`Mattraks/delete-workflow-runs`）和「删除旧版本」  
> 属于仓库管理类接口，官方只承诺 `repo` 作用域；一旦哪天仓库改成 Private（或你建个私有测试库），  
> `public_repo` 会立刻全部失效，得重做令牌、重配 Secret。  
> 这是你自己账号的专用令牌，不是授权给第三方应用，勾完整 `repo` 的风险面可控，省事得多。  
> **不需要勾**：`admin:org`、`delete_repo`、`gist`、`user`、`write:packages` 等。

1. Generate → **立刻复制** 生成的 `ghp_...` 字符串（页面刷新后就看不到了）。
2. 回到仓库 → Settings → Secrets and variables → Actions → **New repository secret**：
   - Name 填 `RELEASES_TOKEN`（大小写要和工作流里写的完全一致）；
   - Secret 粘贴刚才那串值 → Add secret。

> 令牌必须是**这个仓库所属账号**（或对该仓库有写权限的账号）生成的，用别的账号的令牌发布会 403。

## 8.4 第一次跑的顺序

**动手前先确认两件事**：① 8.2 第 4 步的 Actions 设置已点保存；② 8.3 的 `RELEASES_TOKEN` 已加。
缺令牌的话，发布 Release 那一步会 403。

1. **建 `Files` 标签的 Release**：Releases → Draft a new release → Tag 填 `Files` →  
   把 F 大（unifreq）的内核文件包（`boot-*.tar.gz`、`*_kernel.tar.gz` 等）上传 → Publish。  
   （打包固件时内核就是从这里取的。）
2. **Actions →「编译Lede2512_FOL」→ Run workflow**：先选 `n1` 试一次，成功后再选 `all`。  
   跑完在 Releases 里会看到 `Build2512-N1` / `Build2512-X96`。
3. **Actions →「F打包_Lede2512_N1」→ Run workflow**；再跑 **「F打包_Lede2512_X96」**。
4. 成品在 Releases 里，名字是 `Lede2512-N1-2026xxxx-xxxx` / `Lede2512-X96-2026xxxx-xxxx`。
5. 以后只改插件：编辑 `aarch64/Lede2512/plugins.cfg` → Commit → 重跑第 2 步。

> 首次编译建议只选一个设备，跑通再选 `all`。  
> `make defconfig` 阶段日志里会打印「已被依赖强制保留」的清单，可以据此确认没有被误禁。  
> 整轮编译约 4~5 小时（8 核 runner、`-j8`），中途没有提示是正常的。

---

小白搬运

1: <https://github.com/HoldOnBro/Actions-OpenWrt>

2: <https://github.com/281677160/build-actions>

3：<https://github.com/ophub>

云编译说明 <https://github.com/danshui-git/shuoming>

F大  <https://github.com/unifreq/openwrt_packit>

---
