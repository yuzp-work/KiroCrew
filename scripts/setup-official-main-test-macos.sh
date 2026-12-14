#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# One-step macOS setup for testing OFFICIAL Kiro Crew main with AWS AI-DLC
# 2.11.5 (Kiro distribution) and AI-DLC Studio v2.0.1 as a status viewer.
#
# Companion to the "官方main-AIDLC2.11.5-Studio测试指南". It installs, or skips
# when already present:
#   Xcode Command Line Tools (git), Kiro CLI (and its sign-in), Bun,
#   AI-DLC 2.11.5, Kiro Crew from kirodotdev/KiroCrew main (Python 3.12 and
#   Node.js come with it when missing), the background service, AI-DLC Studio,
#   and a test project (~/aidlc-main-test) set up with `aidlc config --harness kiro`.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/yuzp-work/KiroCrew/aidlc-edition-next/scripts/setup-official-main-test-macos.sh -o setup-main-test.sh
#   bash setup-main-test.sh
#
# Safe to run again. Written for the bash 3.2 that macOS ships.
#
# Env:
#   KIROCREW_DIR   where official Kiro Crew is cloned (default: ~/kirocrew-main)
#   TEST_PROJECT   the AI-DLC test project (default: ~/aidlc-main-test)
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

KIROCREW_DIR="${KIROCREW_DIR:-$HOME/kirocrew-main}"
KIROCREW_REPO="https://github.com/kirodotdev/KiroCrew.git"
KIROCREW_BRANCH="main"
REQUIRED_COMMIT="a0927f1b5cb7"   # PR #52020: hook-file regex tool matchers
AIDLC_VERSION="2.11.5"
STUDIO_REPO="https://github.com/warren830/kirocrew-app-aidlc.git"
STUDIO_REF="v2.0.1"
TEST_PROJECT="${TEST_PROJECT:-$HOME/aidlc-main-test}"
BUN_MIN="1.4.4"
NODE_MIN="22.12.0"
KIRO_CLI_MIN="2.24.1"
PLIST="$HOME/Library/LaunchAgents/dev.kirocrew.gateway.plist"
LAUNCHER="$HOME/Library/Application Support/KiroCrew/live-gateway"
DASHBOARD_HEALTH="http://127.0.0.1:5476/api/health"
LOG_DIR="$HOME/Library/Logs/aidlc-main-test-setup"
LOG="$LOG_DIR/setup-$(date +%Y%m%d-%H%M%S).log"
VERSIONS_FILE="$HOME/Desktop/aidlc-main-test-versions.txt"
TOTAL=9

if [ -t 1 ]; then
    G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; B=$'\033[1m'; D=$'\033[2m'; N=$'\033[0m'
else
    G=""; Y=""; R=""; B=""; D=""; N=""
fi
STEP=0
step() { STEP=$((STEP + 1)); printf '\n%s[%d/%d] %s%s\n' "$B" "$STEP" "$TOTAL" "$*" "$N"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
skip() { printf '  %s✓ %s（已就绪，跳过）%s\n' "$G" "$*" "$N"; }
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
        grep -qxF "$line" "$rc" || printf '\n# added by the Kiro Crew main test setup\n%s\n' "$line" >>"$rc"
    done
}

healthy() { curl -fsS -o /dev/null --max-time 3 "$DASHBOARD_HEALTH" 2>/dev/null; }
wait_healthy() {
    local waited=0
    until healthy; do
        [ "$waited" -lt 180 ] || return 1
        sleep 3
        waited=$((waited + 3))
    done
}

[ "$(uname -s)" = "Darwin" ] || die "本脚本只适用于 macOS。"
[ "$(id -u)" -ne 0 ] || die "请不要用 sudo 运行本脚本，用普通用户直接执行 bash $0。"
mkdir -p "$LOG_DIR" "$HOME/.local/bin"
: >"$LOG"
export PATH="$HOME/.local/bin:$HOME/.bun/bin:$PATH"

printf '%s测试环境一键安装：官方 Kiro Crew main + AI-DLC %s + AI-DLC Studio（macOS）%s\n' "$B" "$AIDLC_VERSION" "$N"
printf '%s安装日志：%s%s\n' "$D" "$LOG" "$N"

# ── Refuse to mix with another Kiro Crew on this account ──
if [ -f "$PLIST" ] && ! grep -qF "$KIROCREW_DIR" "$PLIST" "$LAUNCHER" 2>/dev/null; then
    die "这台 Mac 上已注册了另一份 Kiro Crew 的后台服务（不是 ${KIROCREW_DIR}）。请先按上一版的卸载步骤移除它，再重新运行本脚本。"
fi
if [ -d "$HOME/kirocrew/.git" ]; then
    warn "发现 ~/kirocrew（上一版 aidlc-edition 的代码）。它不影响本次测试，但两份 Kiro Crew 共用 ~/.kiro/crew 数据目录，建议测试前先卸载。"
fi

# ── 1. Xcode Command Line Tools (git) ──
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

# ── 2. Kiro CLI and sign-in ──
step "Kiro CLI 与登录"
kiro_ver="$(version_of kiro-cli --version)"
if [ -n "$kiro_ver" ] && [ "$(version_ge "$kiro_ver" "$KIRO_CLI_MIN")" = 1 ]; then
    skip "Kiro CLI $kiro_ver"
else
    info "正在安装 Kiro CLI……"
    curl -fsSL https://cli.kiro.dev/install | bash >>"$LOG" 2>&1 || die "Kiro CLI 安装失败。"
    hash -r
    command -v kiro-cli >/dev/null 2>&1 || die "Kiro CLI 安装程序已结束，但找不到 kiro-cli 命令。"
    ok "Kiro CLI $(version_of kiro-cli --version)"
fi
add_to_profiles 'export PATH="$HOME/.local/bin:$PATH"'
if kiro-cli whoami >/dev/null 2>&1; then
    skip "已登录 Kiro"
else
    info "即将打开浏览器登录 Kiro。所用账号须开通付费订阅。"
    kiro-cli login </dev/tty || die "Kiro 登录未完成。请执行 kiro-cli login 后重新运行本脚本。"
    kiro-cli whoami >/dev/null 2>&1 || die "仍未检测到 Kiro 登录。请执行 kiro-cli login 后重新运行本脚本。"
    ok "已登录 Kiro"
fi

# ── 3. Bun (AI-DLC Studio needs it) ──
step "Bun（AI-DLC Studio 使用）"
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
bun_bin="$(command -v bun)"
if [ "$bun_bin" != "$HOME/.local/bin/bun" ] && [ ! -e "$HOME/.local/bin/bun" ]; then
    ln -s "$bun_bin" "$HOME/.local/bin/bun"
    ok "已让 Kiro Crew 的会话能找到 Bun（~/.local/bin/bun）"
fi

# ── 4. AI-DLC 2.11.5 ──
step "AI-DLC $AIDLC_VERSION"
aidlc_line="$(aidlc --version 2>/dev/null || true)"
case "$aidlc_line" in
    "aidlc $AIDLC_VERSION "*) skip "$aidlc_line" ;;
    *)
        [ -z "$aidlc_line" ] || info "当前为 ${aidlc_line}，正在切换到 ${AIDLC_VERSION}……"
        if [ -n "$aidlc_line" ] && aidlc use "$AIDLC_VERSION" >>"$LOG" 2>&1; then
            ok "已切换到已安装的 $AIDLC_VERSION"
        else
            installer="$(mktemp)"
            curl -fsSL https://github.com/awslabs/aidlc-workflows/releases/latest/download/install.sh -o "$installer" \
                || die "下载 AI-DLC 安装程序失败。"
            sh "$installer" --version "$AIDLC_VERSION" --yes >>"$LOG" 2>&1 || die "AI-DLC $AIDLC_VERSION 安装失败。"
            rm -f "$installer"
        fi
        hash -r
        aidlc_line="$(aidlc --version 2>/dev/null || true)"
        case "$aidlc_line" in
            "aidlc $AIDLC_VERSION "*) ok "$aidlc_line" ;;
            *) die "安装后 aidlc --version 输出为“${aidlc_line}”，不是 ${AIDLC_VERSION}。" ;;
        esac
        ;;
esac

# ── 5. Kiro Crew official main ──
step "Kiro Crew 官方 main（含 Python 和 Node.js）"
need_build=0
if [ -d "$KIROCREW_DIR/.git" ]; then
    origin="$(git -C "$KIROCREW_DIR" remote get-url origin 2>/dev/null || true)"
    branch="$(git -C "$KIROCREW_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    case "$origin" in
        "$KIROCREW_REPO" | "${KIROCREW_REPO%.git}") ;;
        *) die "$KIROCREW_DIR 已存在，但不是官方仓库（origin=${origin}）。请先改名或移走该目录。" ;;
    esac
    [ "$branch" = "$KIROCREW_BRANCH" ] || die "$KIROCREW_DIR 当前在 $branch 分支，不是 ${KIROCREW_BRANCH}。"
    [ -z "$(git -C "$KIROCREW_DIR" status --porcelain --untracked-files=no)" ] \
        || die "$KIROCREW_DIR 有未提交的修改，脚本不会覆盖。"
    before="$(git -C "$KIROCREW_DIR" rev-parse HEAD)"
    git -C "$KIROCREW_DIR" pull --ff-only --quiet >>"$LOG" 2>&1 || die "更新 $KIROCREW_DIR 失败。"
    after="$(git -C "$KIROCREW_DIR" rev-parse HEAD)"
    if [ "$before" != "$after" ]; then
        info "代码已更新到 ${after:0:12}，需要重新构建。"
        need_build=1
    fi
else
    [ ! -e "$KIROCREW_DIR" ] || die "$KIROCREW_DIR 已存在且不是 git 仓库。请先改名或移走该目录。"
    info "正在下载 Kiro Crew 官方 main……"
    git clone --quiet --branch "$KIROCREW_BRANCH" "$KIROCREW_REPO" "$KIROCREW_DIR" >>"$LOG" 2>&1 \
        || die "下载 Kiro Crew 失败。"
    need_build=1
fi
git -C "$KIROCREW_DIR" merge-base --is-ancestor "$REQUIRED_COMMIT" HEAD 2>/dev/null \
    || die "$KIROCREW_DIR 的 main 不包含 PR #52020（${REQUIRED_COMMIT}），无法进行本测试。"
ok "main 已包含 PR #52020"
if [ ! -x "$KIROCREW_DIR/.venv/bin/kirocrew" ] \
    || [ "$(readlink "$HOME/.local/bin/kirocrew" 2>/dev/null)" != "$KIROCREW_DIR/.venv/bin/kirocrew" ]; then
    need_build=1
fi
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
    (cd "$KIROCREW_DIR" && bash install.sh $install_args </dev/null) >>"$LOG" 2>&1 \
        || die "Kiro Crew 安装失败，详见安装日志末尾。"
    [ -x "$HOME/.local/bin/kirocrew" ] || die "Kiro Crew 安装已结束，但找不到 ~/.local/bin/kirocrew。"
    ok "Kiro Crew $(git -C "$KIROCREW_DIR" rev-parse --short=12 HEAD) 已安装"
else
    skip "Kiro Crew $(git -C "$KIROCREW_DIR" rev-parse --short=12 HEAD)"
fi

# ── 6. Background service ──
step "Kiro Crew 后台服务"
if [ -f "$PLIST" ]; then
    if [ "$need_build" = 1 ] || ! healthy; then
        info "正在重启服务……"
        kirocrew restart >>"$LOG" 2>&1 || die "重启 Kiro Crew 服务失败。"
        wait_healthy || die "Kiro Crew 服务 3 分钟内未就绪。可执行 kirocrew logs 查看原因。"
        ok "服务已重启"
    else
        skip "服务运行中"
    fi
else
    healthy && die "端口 5476 已有 Kiro Crew 在前台运行。请先在其终端按 Ctrl+C 停止，再重新运行本脚本。"
    kirocrew service install >>"$LOG" 2>&1 || die "注册 Kiro Crew 服务失败。"
    wait_healthy || die "Kiro Crew 服务 3 分钟内未就绪。可执行 kirocrew logs 查看原因。"
    ok "服务已注册并启动"
fi

# ── 7. AI-DLC Studio ──
step "AI-DLC Studio $STUDIO_REF"
if kirocrew app info aidlc-studio >/dev/null 2>&1; then
    skip "AI-DLC Studio"
else
    GIT_TERMINAL_PROMPT=0 kirocrew app install "$STUDIO_REPO" --ref "$STUDIO_REF" >>"$LOG" 2>&1 \
        || die "安装 AI-DLC Studio 失败，详见安装日志末尾。"
    kirocrew app info aidlc-studio >/dev/null 2>&1 || die "AI-DLC Studio 安装已结束，但 Kiro Crew 中没有找到它。"
    ok "AI-DLC Studio 已安装（尚未启用）"
fi
studio_enabled="$(kirocrew app info aidlc-studio 2>/dev/null | grep -Eo '"enabled": (true|false)' | head -n 1 || true)"

# ── 8. Test project ──
step "测试项目 $TEST_PROJECT"
if [ -f "$TEST_PROJECT/.kiro/hooks/aidlc-guard-tool-call.json" ]; then
    skip "测试项目已配置"
else
    mkdir -p "$TEST_PROJECT"
    [ -d "$TEST_PROJECT/.git" ] || git -C "$TEST_PROJECT" init --quiet
    (cd "$TEST_PROJECT" && aidlc config --harness kiro </dev/null) >>"$LOG" 2>&1 \
        || die "aidlc config --harness kiro 失败，详见安装日志末尾。"
    [ -f "$TEST_PROJECT/.kiro/hooks/aidlc-guard-tool-call.json" ] \
        || die "测试项目中没有生成 .kiro/hooks/aidlc-guard-tool-call.json。"
    ok "已用 AI-DLC $AIDLC_VERSION 配置测试项目"
fi

# ── 9. Versions and next steps ──
step "完成"
{
    echo "macOS: $(sw_vers -productVersion) $(uname -m)"
    echo "Kiro Crew: $(git -C "$KIROCREW_DIR" rev-parse --short=12 HEAD) ($KIROCREW_REPO $KIROCREW_BRANCH)"
    echo "AI-DLC: $(aidlc --version 2>/dev/null)"
    echo "Kiro CLI: $(kiro-cli --version 2>/dev/null)"
    echo "Bun: $(bun --version 2>/dev/null)"
    echo "AI-DLC Studio: $(kirocrew app info aidlc-studio 2>/dev/null | grep -Eo '"version": "[^"]+"' | head -n 1)"
    echo "Test project: $TEST_PROJECT"
} >"$VERSIONS_FILE"
ok "版本信息已保存到 $VERSIONS_FILE"
url="$(kirocrew token 2>/dev/null | grep -Eo 'https?://[^[:space:]]+' | head -n 1 || true)"
printf '\n  %s看板地址：%s%s\n' "$B" "$N" "${url:-请执行 kirocrew token 获取}"
[ -z "$url" ] || open "$url" >/dev/null 2>&1 || true
printf '\n  %s接下来：%s\n' "$B" "$N"
if [ "$studio_enabled" != '"enabled": true' ]; then
    info "1. 看板中打开 Library → AI-DLC Studio，点击 Enable 并授予信任。"
else
    info "1. AI-DLC Studio 已启用。"
fi
info "2. 按测试指南第五章操作：在 Studio 登记 ${TEST_PROJECT}，在看板会话中运行 /aidlc。"
printf '\n  %s新打开的终端才会带上 PATH 的修改。%s\n' "$D" "$N"
