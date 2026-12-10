# KiroCrew aidlc-edition（非官方）

这是 [kirodotdev/KiroCrew](https://github.com/kirodotdev/KiroCrew) 的一个非官方分支，由 yuzp-work 维护，不是 Kiro 官方发布的版本，也没有经过官方审核。它在官方代码的基础上只加了两处修改，目的是让 AWS AI-DLC 的工作流能在 KiroCrew 看板的会话里完整运行。

源代码以 Apache License 2.0 发布，原始版权和许可证见 `LICENSE` 与 `NOTICE`。

## 改了什么

| 修改 | 对应官方问题 | 作用 |
|---|---|---|
| 支持用正则表达式写的工具匹配规则 | Issue [#46900](https://github.com/kirodotdev/KiroCrew/issues/46900)，修复 PR [#49372](https://github.com/kirodotdev/KiroCrew/pull/49372)（官方尚未合并） | AI-DLC 的 `aidlc-guard-tool-call`（记录文件写入、守住审批）和 `aidlc-log-subagent` 两个钩子不再被丢弃 |
| KAS 的宿主提示以通知形式发送 | 无 | 宿主提示不会被 AI-DLC 当成真人的回复 |

运行项目文件夹自带的 `.kiro/hooks/*.json`（PR [#46918](https://github.com/kirodotdev/KiroCrew/pull/46918)）已合入官方 `main`，本分支直接包含它。

正则规则只对钩子文件里的钩子生效，Hooks 页面保存的钩子仍按通配符匹配。匹配复用 Crew 现有的限时正则检查，在独立子进程里执行，2 秒超时；规则无效、过长或超时，该钩子不执行。匹配结果按（规则，工具名）缓存，每个组合只启动一次子进程。`web` 这类工具类别标签不参与正则匹配。带正则 PreToolUse 规则的文件夹里，所有工具调用都不再自动批准，而是先交给 Crew 的审批逻辑决定。

官方合并 PR #49372 后，本分支会合回官方 `main`，届时会提示切回官方版本。

## 安装要求

- macOS 或 Linux（Windows 不支持）
- git
- Python 3.12（安装脚本会尝试自动安装）
- Node.js 22.12 或更高版本，用于构建看板界面（推荐 24 LTS）
- Kiro 账号；如果使用 Kiro CLI 作为引擎，需要先安装并登录 Kiro CLI

## 安装

```bash
git clone --branch aidlc-edition https://github.com/yuzp-work/KiroCrew.git ~/kirocrew
cd ~/kirocrew
bash install.sh
```

安装脚本会把 `kirocrew` 命令链接到 `~/.local/bin/kirocrew`。如果之后提示找不到命令，请重新打开终端，或把 `~/.local/bin` 加入 `PATH`。

### 作为后台服务运行（推荐）

```bash
kirocrew service install
```

macOS 会注册 launchd 服务，Linux 会注册 systemd 服务（需要 sudo）。服务开机自启，崩溃后自动重启。查看状态用 `kirocrew service status`，查看日志用 `kirocrew logs`。

不想注册服务时，也可以在前台运行 `kirocrew gateway`，关闭终端即停止。两者不要同时运行，它们占用同一个端口。

### 打开看板

```bash
kirocrew token
```

它会打印一个带访问令牌的地址（默认 `http://localhost:5476`，只监听本机），在浏览器中打开即可。

在 macOS 的 Safari 中，可以通过“文件 → 添加到程序坞”把看板变成程序坞里的一个独立窗口应用。

## 安装 AI-DLC Studio（用于 AI-DLC workshop）

[AI-DLC Studio](https://github.com/warren830/kirocrew-app-aidlc)（作者 ychchen，Apache-2.0）是第三方 KiroCrew 应用，提供 AI-DLC 的审批中心、工作流地图，并能把 AI-DLC 安装到代码仓库。本分支不内置它的代码，而是提供一个脚本，按固定版本（当前为 `v2.0.1`）从它的官方仓库安装：

```bash
cd ~/kirocrew
bash scripts/install-aidlc-studio.sh
```

脚本会：

1. 检查 Bun。AI-DLC 的引擎和会话钩子依赖 Bun；未安装时，脚本会询问是否用 Bun 官方安装程序安装。
2. 执行 `kirocrew app install https://github.com/warren830/kirocrew-app-aidlc.git --ref v2.0.1`。已安装时不做任何修改。

之后须在看板中完成：

1. **Library → AI-DLC Studio → Enable**，按提示授予信任。授予之前，KiroCrew 不会运行该应用的任何代码。
2. **AI-DLC Studio → Settings → About → Bun executable**，确认显示 Bun 的路径和 “AI-DLC conversations can run Bun”；否则点击 “Make Bun available to conversations”。
3. 在代码仓库中运行预检、安装 AI-DLC，然后创建第一个 intent。

使用 Studio 运行 AI-DLC 还需要已登录的 `kiro-cli` 和付费的 Kiro 订阅。

## 在 AI-DLC 项目中使用

1. 项目里需要已经装好 AI-DLC 的 Kiro 发行版（项目根目录下有 `.kiro/hooks/aidlc-*.json`）。
2. 在看板中打开该项目文件夹下的会话。看板会显示一张卡片，列出 `.kiro/hooks` 中的钩子，点击 **Turn on**。如果这个文件夹已经在 Kiro CLI 中被信任（启动 `kiro-cli` 时选过 “Trust, continue”），钩子会直接运行，不再显示该卡片。
3. 在会话里输入 `/aidlc` 开始或继续工作流。

钩子文件被修改、新增或改名后，开关会自动关闭，需要重新点击 **Turn on**。

## 更新

```bash
kirocrew update
kirocrew restart
```

`kirocrew update` 会跟踪当前分支，从本仓库的 `aidlc-edition` 拉取更新。

如果提示本地和远端“已分叉”，说明你在本地提交过修改。`kirocrew update --force` 会丢弃这些本地提交，执行前请先确认。

## 切回官方版本

```bash
git -C ~/kirocrew remote set-url origin https://github.com/kirodotdev/KiroCrew.git
git -C ~/kirocrew fetch origin main
git -C ~/kirocrew switch -C main origin/main
cd ~/kirocrew
bash install.sh
kirocrew restart
```

切回后，项目文件夹自带的钩子仍会运行，但用正则表达式写的工具匹配规则会被丢弃，AI-DLC 在看板会话中会停在需要文件写入记录的 review 步骤之前。

## 卸载

```bash
kirocrew service uninstall
rm -rf ~/kirocrew ~/.local/bin/kirocrew
```

`~/.kiro/crew` 中保存着配置、会话和记忆数据。卸载代码不会删除它；确认不再需要后再手动删除。

## 已知限制

- 钩子收到的工具名使用 KiroCrew 的命名（例如写文件报告为 `write`、执行命令报告为 `shell`），与 Kiro IDE 不完全一致；AI-DLC 的适配器能识别这些名字。
- 不支持 Windows 路径。
- 本分支未提供签名的 macOS 桌面应用。安装脚本里构建桌面应用的步骤目前会被跳过。
