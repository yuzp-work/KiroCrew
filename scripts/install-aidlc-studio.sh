#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# aidlc-edition: install AI-DLC Studio v2 into this Kiro Crew.
#
# AI-DLC Studio (https://github.com/warren830/kirocrew-app-aidlc, Apache-2.0,
# by ychchen) is a third-party Kiro Crew app. This script does not vendor it:
# it installs the pinned release tag below with `kirocrew app install`, so the
# app keeps the normal third-party trust and permission prompts. Trusting and
# enabling it stays the owner's click in the dashboard.
#
# Usage (after `bash install.sh`):
#   bash scripts/install-aidlc-studio.sh            # install the pinned tag
#   AIDLC_STUDIO_REF=v2.0.2 bash scripts/install-aidlc-studio.sh
#
# Run it as the user that runs the Kiro Crew gateway, on that machine.
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

AIDLC_STUDIO_REPO="${AIDLC_STUDIO_REPO:-https://github.com/warren830/kirocrew-app-aidlc.git}"
AIDLC_STUDIO_REF="${AIDLC_STUDIO_REF:-v2.0.1}"
APP_NAME="aidlc-studio"

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

case "$(uname -s)" in
    Darwin|Linux) ;;
    *) die "AI-DLC Studio supports macOS and Linux only." ;;
esac

KIROCREW_BIN="$(command -v kirocrew || true)"
[ -z "$KIROCREW_BIN" ] && [ -x "$HOME/.local/bin/kirocrew" ] && KIROCREW_BIN="$HOME/.local/bin/kirocrew"
[ -n "$KIROCREW_BIN" ] || die "kirocrew not found. Run 'bash install.sh' first, then open a new terminal."
command -v git >/dev/null 2>&1 || die "git not found. Install git, then run this script again."

# ── 1. Bun: AI-DLC's engine and its conversation hooks run on it ──
BUN_BIN="$(command -v bun || true)"
[ -z "$BUN_BIN" ] && [ -x "$HOME/.bun/bin/bun" ] && BUN_BIN="$HOME/.bun/bin/bun"
if [ -n "$BUN_BIN" ]; then
    ok "Bun $("$BUN_BIN" --version 2>/dev/null || echo '?') at $BUN_BIN"
else
    warn "Bun is not installed. AI-DLC Studio cannot install AI-DLC or run a workflow without it."
    if [ -t 0 ] && [ -r /dev/tty ]; then
        printf '  Install Bun now with its official installer (curl -fsSL https://bun.com/install | bash)? [y/N] '
        read -r answer < /dev/tty
        case "${answer:-N}" in
            [Yy]*)
                command -v curl >/dev/null 2>&1 || die "curl not found; install curl (and unzip on Linux), then retry."
                if [ "$(uname -s)" = "Linux" ] && ! command -v unzip >/dev/null 2>&1; then
                    die "Bun's installer needs unzip on Linux (sudo apt install unzip, or sudo dnf install unzip)."
                fi
                curl -fsSL https://bun.com/install | bash
                BUN_BIN="$HOME/.bun/bin/bun"
                [ -x "$BUN_BIN" ] || die "Bun's installer finished but $BUN_BIN is missing."
                ok "Bun $("$BUN_BIN" --version) installed at $BUN_BIN"
                say "Add this line to ~/.zshrc or ~/.bashrc:  export PATH=\"\$HOME/.bun/bin:\$PATH\""
                ;;
            *) warn "Skipped. Install Bun before the first workflow: https://bun.com/docs/installation" ;;
        esac
    else
        warn "Install Bun before the first workflow: https://bun.com/docs/installation"
    fi
fi

# ── 2. AI-DLC Studio ──
if "$KIROCREW_BIN" app info "$APP_NAME" >/dev/null 2>&1; then
    installed="$("$KIROCREW_BIN" app info "$APP_NAME" 2>/dev/null | sed -n 's/^  "version": "\(.*\)",$/\1/p' | head -n 1)"
    ok "AI-DLC Studio ${installed:-?} is already installed; nothing changed."
    say "To move it to $AIDLC_STUDIO_REF: in the clone that 'kirocrew app info $APP_NAME' names as \"source\","
    say "  git -C <source> fetch --depth 1 origin tag $AIDLC_STUDIO_REF"
    say "  git -C <source> checkout $AIDLC_STUDIO_REF"
    say "  kirocrew app update $APP_NAME      (needs the gateway running)"
else
    say "Installing AI-DLC Studio $AIDLC_STUDIO_REF from $AIDLC_STUDIO_REPO …"
    GIT_TERMINAL_PROMPT=0 "$KIROCREW_BIN" app install "$AIDLC_STUDIO_REPO" --ref "$AIDLC_STUDIO_REF"
    ok "AI-DLC Studio installed (not enabled yet)."
fi

# ── 3. What only the owner can do ──
cat <<EOF

  Next steps, in the Kiro Crew dashboard (open it with: kirocrew token):
    1. Library → AI-DLC Studio → Enable. Grant trust to this app when asked.
       Kiro Crew runs no third-party app code until you do.
    2. AI-DLC Studio → Settings → About → Bun executable: it must show Bun's
       path and "AI-DLC conversations can run Bun". If not, click
       "Make Bun available to conversations".
    3. In a repository: run preflight, install AI-DLC, then create the first intent.

EOF
