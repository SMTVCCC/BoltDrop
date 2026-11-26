<p align="center">
  <img src="docs/icon.png" width="128" alt="BoltDrop 图标">
</p>

<h1 align="center">BoltDrop</h1>

<p align="center">
  一个极简的 macOS 菜单栏小工具：<b>一键低电量模式</b> + <b>拖文件即隔空投送</b>。<br>
  <a href="#english">English</a>
</p>

<p align="center">
  <img src="docs/menubar.png" width="520" alt="菜单栏图标：关闭 / 低电量模式 / 拖动文件">
  <br>
  <img src="docs/morph.gif" width="260" alt="拖动文件时，图标从电池变形成隔空投送标志">
</p>

## 功能

- **一键切换低电量模式**：单击菜单栏图标即可开启或关闭。开启时图标里的电量变成黄色。
- **按电量自动切换**：电量降到设定值以下自动开启，充到设定值以上自动关闭（默认 25% / 80%，可调）。
- **拖文件即隔空投送**：在任何地方一开始拖动文件，菜单栏图标就会平滑变形成蓝色的隔空投送标志，提醒你可以投送；把文件放到图标上即弹出隔空投送面板，松手后图标变回电池。检测拖动不需要任何额外权限。
- **开机自动启动**：首次运行时自动注册登录项，也可以在设置里关掉。
- **非常省电**：没有常驻轮询。只在电量或电源状态变化时由系统唤醒；只有按住鼠标时才会短暂检查是否在拖文件。空闲时 CPU 占用为 0。

## 使用

| 操作 | 效果 |
| --- | --- |
| 单击菜单栏图标 | 开启 / 关闭低电量模式 |
| 右键（或按住 Control 单击）图标 | 菜单：电量信息、切换、设置、退出 |
| 在任何地方拖动文件 | 图标变成隔空投送标志，松手变回 |
| 把文件放到图标上 | 打开隔空投送 |
| 在「应用程序」里再次打开 BoltDrop | 打开设置窗口 |

自动切换只在电量**跨过**阈值的那一刻触发，不会覆盖你刚刚的手动操作。

## 安装

### 下载

在 [Releases](../../releases) 下载 `BoltDrop.zip`，解压后把 `BoltDrop.app` 拖进「应用程序」。

应用没有经过 Apple 公证，第一次打开时 macOS 可能会拦截。这时在 Finder 里右键 BoltDrop，选择「打开」；或者到「系统设置 → 隐私与安全性」点「仍要打开」。

### 从源码构建

需要 macOS 13 或更高版本，以及 Xcode 或 Command Line Tools（`xcode-select --install`）。

```bash
git clone <本仓库地址>
cd BoltDrop
./build.sh --install
```

| 命令 | 作用 |
| --- | --- |
| `./build.sh` | 构建到 `build/BoltDrop.app` |
| `./build.sh --install` | 构建、安装到 `/Applications` 并启动 |
| `./build.sh --zip` | 构建并打包 `build/BoltDrop.zip`，用于发布 |
| `./build.sh --docs` | 重新生成 `docs/` 里的示意图和动画 |
| `UNIVERSAL=1 ./build.sh --zip` | 同时编译 Apple 芯片和 Intel 版本 |

项目没有任何第三方依赖，也不需要 Xcode 工程，`swiftc` 直接编译。

## 关于管理员授权

macOS 只允许 root 修改低电量模式（`pmset -a lowpowermode`）。第一次切换时，BoltDrop 会请求一次管理员密码，并写入下面这一条 sudoers 规则：

```
/etc/sudoers.d/boltdrop-lowpowermode
<你的用户名> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1
```

这条规则**只允许**无密码执行这两条命令，不能做别的事。写入前会先用 `visudo -c` 校验格式。之后手动切换和自动切换都不再需要密码。

## 卸载

1. 右键菜单栏图标 → 退出。
2. 删除 `/Applications/BoltDrop.app`。
3. 删除授权规则：

```bash
sudo rm /etc/sudoers.d/boltdrop-lowpowermode
```

4. （可选）删除设置：

```bash
defaults delete app.boltdrop.BoltDrop
```

## 项目结构

```
Sources/main.swift          应用：菜单栏、电池监听、低电量模式切换、隔空投送、设置窗口
Sources/Glyph.swift         标志图形（菜单栏图标和应用图标共用）
Tools/IconTool/main.swift   构建时生成应用图标
Tools/DocsTool/main.swift   生成 README 里的示意图和动画（./build.sh --docs）
Tools/MacErrors.h           个别 Command Line Tools 缺失头文件时的补丁（build.sh 自动使用）
build.sh                    构建脚本
```

## 许可证

[MIT](LICENSE)

---

<a id="english"></a>

## English

**BoltDrop** is a tiny, dependency-free macOS menu bar app.

- **Click** the icon to toggle Low Power Mode. The battery fill turns yellow when it's on.
- **Auto switching**: turns Low Power Mode on below a battery level and off above another (defaults 25% / 80%).
- **Drag files** anywhere and the icon smoothly morphs into a blue AirDrop symbol; drop them on the icon to send with AirDrop. It morphs back when you let go. No extra permissions needed.
- Launches at login. No background polling: it wakes only on battery and power-state change events, and briefly checks for file drags only while the mouse button is held, so it uses 0% CPU when idle.

Build with `./build.sh --install` (macOS 13+, Xcode or Command Line Tools).

Changing Low Power Mode requires root. On first use BoltDrop asks for your admin password once and installs a sudoers rule that allows only `pmset -a lowpowermode 0|1` without a password. To remove it, run `sudo rm /etc/sudoers.d/boltdrop-lowpowermode`.

Licensed under the [MIT License](LICENSE).
