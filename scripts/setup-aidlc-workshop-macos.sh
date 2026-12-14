#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# aidlc-edition: one-step AI-DLC Workshop setup for macOS.
#
# Installs, or skips when already present, everything the workshop needs:
#   Xcode Command Line Tools (git), Bun, Kiro CLI (and its sign-in),
#   Kiro Crew aidlc-edition (Python 3.12 and Node.js come with it when missing),
#   the Kiro Crew background service, and AI-DLC Studio.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/yuzp-work/KiroCrew/aidlc-edition-next/scripts/setup-aidlc-workshop-macos.sh -o setup-aidlc-workshop.sh
#   bash setup-aidlc-workshop.sh
#
# Safe to run again: each step checks first and only does what is missing.
# Written for the bash 3.2 that macOS ships.
#
# Env:
#   KIROCREW_DIR     where Kiro Crew is cloned (default: ~/kirocrew)
#   KIROCREW_REPO    clone URL (default: the aidlc-edition fork)
#   KIROCREW_BRANCH  branch (default: aidlc-edition-next)
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

KIROCREW_DIR="${KIROCREW_DIR:-$HOME/kirocrew}"
KIROCREW_REPO="${KIROCREW_REPO:-https://github.com/yuzp-work/KiroCrew.git}"
KIROCREW_BRANCH="${KIROCREW_BRANCH:-aidlc-edition-next}"
BUN_MIN="1.4.4"
NODE_MIN="22.12.0"
KIRO_CLI_MIN="2.24.1"
DASHBOARD_HEALTH="http://127.0.0.1:5476/api/health"
LOG_DIR="$HOME/Library/Logs/aidlc-workshop-setup"
LOG="$LOG_DIR/setup-$(date +%Y%m%d-%H%M%S).log"

if [ -t 1 ]; then
    G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; B=$'\033[1m'; D=$'\033[2m'; N=$'\033[0m'
else
    G=""; Y=""; R=""; B=""; D=""; N=""
fi
STEP=0
step() { STEP=$((STEP + 1)); printf '\n%s[%d/8] %s%s\n' "$B" "$STEP" "$*" "$N"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
skip() { printf '  %s✓ %s（已安装，跳过）%s\n' "$G" "$*" "$N"; }
info() { printf '  %s\n' "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*" >&2; }
die()  { printf '\n  %s✗ %s%s\n  安装日志：%s\n' "$R" "$*" "$N" "$LOG" >&2; exit 1; }

# 1 when version $1 >= version $2 (dotted numbers; anything after them is ignored).
version_ge() {
    awk -v a="$1" -v b="$2" 'BEGIN {
        sub(/^[^0-9]*/, "", a); sub(/^[^0-9]*/, "", b)
        n = split(a, x, /[^0-9]+/); m = split(b, y, /[^0-9]+/)
        for (i = 1; i <= 3; i++) {
            xi = (i <= n && x[i] != "") ? x[i] + 0 : 0
            yi = (i <= m && y[i] != "") ? y[i] + 0 : 0
            if (xi > yi) { print 1; exit }
            if (xi < yi) { print 0; exit }
        }
        print 1
    }'
}

# First dotted version number in a command's output, or empty.
version_of() { "$@" 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1 || true; }

# Append one line to ~/.zshrc and ~/.bash_profile unless it is already there.
add_to_profiles() {
    local line="$1" rc
    for rc in "$HOME/.zshrc" "$HOME/.bash_profile"; do
        [ -f "$rc" ] || touch "$rc"
        grep -qxF "$line" "$rc" || printf '\n# added by the AI-DLC workshop setup\n%s\n' "$line" >>"$rc"
    done
}

[ "$(uname -s)" = "Darwin" ] || die "本脚本只适用于 macOS。"
[ "$(id -u)" -ne 0 ] || die "请不要用 sudo 运行本脚本，用普通用户直接执行 bash $0。"
mkdir -p "$LOG_DIR"
: >"$LOG"
export PATH="$HOME/.local/bin:$HOME/.bun/bin:$PATH"

printf '%sAI-DLC Workshop 环境一键安装（macOS）%s\n' "$B" "$N"
printf '%s安装日志：%s%s\n' "$D" "$LOG" "$N"

# ── 1. Xcode Command Line Tools (git, compilers) ──
step "命令行开发者工具（git）"
if xcode-select -p >/dev/null 2>&1 && git --version >/dev/null 2>&1; then
    skip "$(git --version)"
else
    info "正在请求安装命令行开发者工具，请在弹出的窗口中点击“安装”……"
    xcode-select --install >/dev/null 2>&1 || true
    waited=0
    until xcode-select -p >/dev/null 2>&1 && git --version >/dev/null 2>&1; do
        [ "$waited" -lt 3600 ] || die "等待命令行开发者工具超时。安装完成后请重新运行本脚本。"
        sleep 10
        waited=$((waited + 10))
    done
    ok "$(git --version)"
fi

# ── 2. Bun ──
step "Bun（AI-DLC 的运行环境）"
bun_ver="$(version_of bun --version)"
if [ -n "$bun_ver" ] && [ "$(version_ge "$bun_ver" "$BUN_MIN")" = 1 ]; then
    skip "Bun $bun_ver"
elif [ -n "$bun_ver" ]; then
    info "Bun $bun_ver 低于 ${BUN_MIN}，正在升级……"
    bun upgrade >>"$LOG" 2>&1 || die "Bun 升级失败。"
    ok "Bun $(version_of bun --version)"
else
    info "正在安装 Bun……"
    curl -fsSL https://bun.com/install | bash >>"$LOG" 2>&1 || die "Bun 安装失败。"
    [ -x "$HOME/.bun/bin/bun" ] || die "Bun 安装程序已结束，但没有找到 ~/.bun/bin/bun。"
    ok "Bun $(version_of "$HOME/.bun/bin/bun" --version)"
fi
add_to_profiles 'export PATH="$HOME/.bun/bin:$PATH"'
# A launchd-started Kiro Crew only has ~/.local/bin, not ~/.bun/bin, on its PATH;
# this is the same link AI-DLC Studio's "Make Bun available to conversations" makes.
mkdir -p "$HOME/.local/bin"
bun_bin="$(command -v bun)"
if [ "$bun_bin" != "$HOME/.local/bin/bun" ] && [ ! -e "$HOME/.local/bin/bun" ]; then
    ln -s "$bun_bin" "$HOME/.local/bin/bun"
    ok "已让 Kiro Crew 的会话能找到 Bun（~/.local/bin/bun）"
fi

# ── 3. Kiro CLI ──
step "Kiro CLI"
kiro_ver="$(version_of kiro-cli --version)"
if [ -n "$kiro_ver" ] && [ "$(version_ge "$kiro_ver" "$KIRO_CLI_MIN")" = 1 ]; then
    skip "Kiro CLI $kiro_ver"
else
    [ -z "$kiro_ver" ] || info "Kiro CLI $kiro_ver 低于 ${KIRO_CLI_MIN}，正在重新安装……"
    info "正在安装 Kiro CLI……"
    curl -fsSL https://cli.kiro.dev/install | bash >>"$LOG" 2>&1 || die "Kiro CLI 安装失败。"
    hash -r
    command -v kiro-cli >/dev/null 2>&1 || die "Kiro CLI 安装程序已结束，但找不到 kiro-cli 命令。"
    ok "Kiro CLI $(version_of kiro-cli --version)"
fi
add_to_profiles 'export PATH="$HOME/.local/bin:$PATH"'

# ── 4. Kiro sign-in ──
step "登录 Kiro 账号"
if kiro-cli whoami >/dev/null 2>&1; then
    skip "已登录 Kiro"
else
    info "即将打开浏览器登录 Kiro。所用账号须开通付费订阅。"
    kiro-cli login </dev/tty || die "Kiro 登录未完成。请执行 kiro-cli login 登录后重新运行本脚本。"
    kiro-cli whoami >/dev/null 2>&1 || die "仍未检测到 Kiro 登录。请执行 kiro-cli login 后重新运行本脚本。"
    ok "已登录 Kiro"
fi

# ── 5. Kiro Crew (aidlc-edition) ──
step "Kiro Crew（aidlc-edition，含 Python 和 Node.js）"
need_build=0
if [ -d "$KIROCREW_DIR/.git" ]; then
    origin="$(git -C "$KIROCREW_DIR" remote get-url origin 2>/dev/null || true)"
    branch="$(git -C "$KIROCREW_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    case "$origin" in
        "$KIROCREW_REPO" | "${KIROCREW_REPO%.git}") ;;
        *) die "$KIROCREW_DIR 已存在，但不是 aidlc-edition 的代码（origin=${origin}）。请先改名或移走该目录，再重新运行本脚本。" ;;
    esac
    [ "$branch" = "$KIROCREW_BRANCH" ] \
        || die "$KIROCREW_DIR 当前在 $branch 分支，不是 ${KIROCREW_BRANCH}。请先处理该目录，再重新运行本脚本。"
    [ -z "$(git -C "$KIROCREW_DIR" status --porcelain --untracked-files=no)" ] \
        || die "$KIROCREW_DIR 有未提交的修改，脚本不会覆盖。请先处理这些修改，再重新运行本脚本。"
    before="$(git -C "$KIROCREW_DIR" rev-parse HEAD)"
    git -C "$KIROCREW_DIR" pull --ff-only --quiet >>"$LOG" 2>&1 \
        || die "更新 $KIROCREW_DIR 失败（本地与远端已分叉）。"
    after="$(git -C "$KIROCREW_DIR" rev-parse HEAD)"
    if [ "$before" != "$after" ]; then
        info "代码已更新到 ${after:0:9}，需要重新构建。"
        need_build=1
    fi
else
    [ ! -e "$KIROCREW_DIR" ] || die "$KIROCREW_DIR 已存在且不是 git 仓库。请先改名或移走该目录，再重新运行本脚本。"
    info "正在下载 Kiro Crew……"
    git clone --quiet --branch "$KIROCREW_BRANCH" "$KIROCREW_REPO" "$KIROCREW_DIR" >>"$LOG" 2>&1 \
        || die "下载 Kiro Crew 失败。"
    need_build=1
fi
[ -x "$KIROCREW_DIR/.venv/bin/kirocrew" ] && [ -x "$HOME/.local/bin/kirocrew" ] || need_build=1
if [ "$need_build" = 1 ]; then
    py_ok=0
    for py in python3.12 python3.13 python3.14 python3; do
        if command -v "$py" >/dev/null 2>&1 \
            && "$py" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 12) else 1)' 2>/dev/null; then
            py_ok=1
            break
        fi
    done
    node_ver="$(version_of node --version)"
    node_ok=0
    if [ -n "$node_ver" ] && [ "$(version_ge "$node_ver" "$NODE_MIN")" = 1 ]; then node_ok=1; fi
    install_args="--no-kas"
    if [ "$py_ok" = 1 ] && [ "$node_ok" = 1 ]; then
        info "使用本机已有的 Python 和 Node.js ${node_ver}。"
    else
        info "本机缺少 Python 3.12+ 或 Node.js $NODE_MIN+，由安装程序自动下载（不需要管理员权限）。"
        install_args="$install_args --mise"
    fi
    info "正在安装 Kiro Crew，约需 5 至 15 分钟……"
    (cd "$KIROCREW_DIR" && KIROCREW_SKIP_DESKTOP_APP=1 bash install.sh $install_args) >>"$LOG" 2>&1 \
        || die "Kiro Crew 安装失败，详见安装日志末尾。"
    [ -x "$HOME/.local/bin/kirocrew" ] || die "Kiro Crew 安装已结束，但找不到 ~/.local/bin/kirocrew。"
    ok "Kiro Crew $(git -C "$KIROCREW_DIR" rev-parse --short=9 HEAD) 已安装"
else
    skip "Kiro Crew $(git -C "$KIROCREW_DIR" rev-parse --short=9 HEAD)"
fi

# ── 6. Background service ──
step "Kiro Crew 后台服务"
healthy() { curl -fsS -o /dev/null --max-time 3 "$DASHBOARD_HEALTH" 2>/dev/null; }
wait_healthy() {
    local waited=0
    until healthy; do
        [ "$waited" -lt 180 ] || return 1
        sleep 3
        waited=$((waited + 3))
    done
}
if [ -f "$HOME/Library/LaunchAgents/dev.kirocrew.gateway.plist" ]; then
    if [ "$need_build" = 1 ]; then
        info "正在重启服务以加载新版本……"
        kirocrew restart >>"$LOG" 2>&1 || die "重启 Kiro Crew 服务失败。"
        wait_healthy || die "Kiro Crew 服务重启后 3 分钟内未就绪。可执行 kirocrew logs 查看原因。"
        ok "服务已重启"
    elif healthy; then
        skip "服务运行中"
    else
        info "服务已注册但未响应，正在重启……"
        kirocrew restart >>"$LOG" 2>&1 || true
        wait_healthy || die "Kiro Crew 服务 3 分钟内未就绪。可执行 kirocrew logs 查看原因。"
        ok "服务已启动"
    fi
else
    if healthy; then
        die "端口 5476 已有 Kiro Crew 在前台运行。请先在其终端按 Ctrl+C 停止，再重新运行本脚本。"
    fi
    kirocrew service install >>"$LOG" 2>&1 || die "注册 Kiro Crew 服务失败。"
    wait_healthy || die "Kiro Crew 服务 3 分钟内未就绪。可执行 kirocrew logs 查看原因。"
    ok "服务已注册并启动（开机自动运行）"
fi

# ── 7. AI-DLC Studio ──
step "AI-DLC Studio"
if kirocrew app info aidlc-studio >/dev/null 2>&1; then
    skip "AI-DLC Studio"
else
    (cd "$KIROCREW_DIR" && bash scripts/install-aidlc-studio.sh </dev/null) >>"$LOG" 2>&1 \
        || die "安装 AI-DLC Studio 失败，详见安装日志末尾。"
    kirocrew app info aidlc-studio >/dev/null 2>&1 || die "AI-DLC Studio 安装已结束，但 Kiro Crew 中没有找到它。"
    ok "AI-DLC Studio 已安装"
fi
studio_enabled="$(kirocrew app info aidlc-studio 2>/dev/null | grep -Eo '"enabled": (true|false)' | head -n 1 || true)"

# ── 8. Summary ──
step "完成"
url="$(kirocrew token 2>/dev/null | grep -Eo 'https?://[^[:space:]]+' | head -n 1 || true)"
printf '\n  %s所有组件均已就绪。%s\n\n' "$G$B" "$N"
printf '  %s看板地址：%s%s\n' "$B" "$N" "${url:-请执行 kirocrew token 获取}"
if [ -n "$url" ]; then
    open "$url" >/dev/null 2>&1 || true
    info "已在浏览器中打开看板。"
fi
printf '\n  %s接下来请在看板中完成：%s\n' "$B" "$N"
if [ "$studio_enabled" = '"enabled": true' ]; then
    info "AI-DLC Studio 已启用，可直接进行环境验证（准备指南第四章）。"
else
    info "1. 打开 Library → AI-DLC Studio，点击 Enable，在提示中授予信任。"
    info "2. 打开 AI-DLC Studio → Settings → About，确认显示 AI-DLC conversations can run Bun。"
    info "3. 按准备指南第四章进行环境验证。"
fi
printf '\n  %s新打开的终端才会带上 PATH 的修改。看板地址失效时，执行 kirocrew token 重新获取。%s\n' "$D" "$N"
