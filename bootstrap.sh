#!/usr/bin/env bash
# bootstrap.sh — Set up the gated development workflow on a new machine
#
# Usage:
#   git clone <this-repo> ~/universal-agent-bootstrap
#   cd ~/universal-agent-bootstrap
#   ./bootstrap.sh --project /path/to/your-project
#   ./bootstrap.sh --project /path/to/your-project --with-claude
#
# What this does:
#   1. Installs user-level tools via pipx when available
#   2. Creates <project>/.cursor/rules/ and installs Cursor project rules
#   3. Optionally copies a Claude Code reference template
#
# After running this script, open the target project in Cursor and it will have
# Worker Gate, Test First, Red Team, Code Reviewer, and Debugger rules active for that repo.

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WITH_CLAUDE=false
PROJECT_DIR=""
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_ok()   { echo -e "${GREEN}[OK]${NC}    $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC}  $1"; }
log_info() { echo -e "[INFO]  $1"; }
log_err()  { echo -e "${RED}[ERROR]${NC} $1"; }

usage() {
    cat <<'EOF'
Usage: ./bootstrap.sh --project PATH [--with-claude] [--help]

Options:
  --project PATH  Target project where .cursor/rules/ should be installed.
  --with-claude  Also copy the optional Claude Code settings template.
  --help         Show this help text.

Default behavior is model-agnostic: install project-local Cursor rules and
code-quality tools only. OpenAI GPT/Codex Cursor users do not need --with-claude.
EOF
}

while [ "$#" -gt 0 ]; do
    arg="$1"
    case "$arg" in
        --project)
            if [ "$#" -lt 2 ]; then
                log_err "--project requires a path"
                usage
                exit 1
            fi
            PROJECT_DIR="$2"
            shift 2
            ;;
        --with-claude)
            WITH_CLAUDE=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            log_err "Unknown option: $arg"
            usage
            exit 1
            ;;
    esac
done

if [ -z "$PROJECT_DIR" ]; then
    log_err "Missing required --project PATH"
    usage
    exit 1
fi

if [ ! -d "$PROJECT_DIR" ]; then
    log_err "Project directory does not exist: $PROJECT_DIR"
    log_err "Create the project first, then rerun with --project /path/to/project"
    exit 1
fi

PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"

install_python_tool() {
    local tool="$1"
    local package="$2"

    if command -v "$tool" &>/dev/null; then
        log_ok "$tool already installed"
        return
    fi

    if command -v pipx &>/dev/null; then
        log_info "Installing $tool with pipx..."
        if pipx install "$package" --quiet; then
            log_ok "$tool installed"
        else
            log_warn "pipx could not install $tool. Continuing without it."
        fi
        return
    fi

    log_warn "$tool not found and pipx is not installed; skipping automatic install."
    log_warn "Install pipx and rerun, or install manually:"
    log_warn "  brew install pipx   # macOS/Homebrew"
    log_warn "  pipx install $package"
    log_warn "Continuing without $tool; Cursor rules will still be installed."
}

echo ""
echo "================================================"
echo "  Gated Development Workflow Bootstrap"
echo "================================================"
echo ""

# ── Step 1: Required tools ────────────────────────────────────────────────────
log_info "Step 1: Installing required tools..."

if command -v python3 &>/dev/null; then
    log_ok "python3 found: $(python3 --version)"
else
    log_err "python3 not found. Install Python 3.11+ first."
    exit 1
fi

if python3 - <<'PY'
import sys
raise SystemExit(0 if sys.version_info >= (3, 11) else 1)
PY
then
    log_ok "python3 is 3.11+"
else
    log_err "Python 3.11+ is required."
    exit 1
fi

if command -v pipx &>/dev/null; then
    log_ok "pipx found"
else
    log_warn "pipx not found. Tool installs will be skipped unless tools already exist."
    log_warn "  Recommended: brew install pipx"
fi

# Install code quality tools for user-level CLI use when pipx is available.
install_python_tool pre-commit pre-commit
install_python_tool black black
install_python_tool ruff ruff
install_python_tool bandit bandit

# ── Step 2: Project Cursor rules ──────────────────────────────────────────────
log_info ""
log_info "Step 2: Installing Cursor project rules..."

CURSOR_RULES_DIR="$PROJECT_DIR/.cursor/rules"
mkdir -p "$CURSOR_RULES_DIR"

RULES_SOURCE="$DOTFILES_DIR/.cursor/rules"
if [ -d "$RULES_SOURCE" ]; then
    for rule_file in "$RULES_SOURCE"/*.mdc; do
        [ -f "$rule_file" ] || continue
        rule_name="$(basename "$rule_file")"
        dest="$CURSOR_RULES_DIR/$rule_name"
        if [ -f "$dest" ]; then
            log_warn "$rule_name already exists at $dest — skipping (delete manually to update)"
        else
            cp "$rule_file" "$dest"
            log_ok "Installed rule: $rule_name"
        fi
    done
    log_ok "Cursor project rules installed at: $CURSOR_RULES_DIR"
    log_info "  These rules apply when Cursor works in this project:"
    for f in "$CURSOR_RULES_DIR"/*.mdc; do
        log_info "    - $(basename "$f")"
    done
else
    log_warn "No .cursor/rules/ directory found in bootstrap repo. Skipping."
fi

# ── Step 3: Optional Claude Code settings ────────────────────────────────────
log_info ""
log_info "Step 3: Optional Claude Code settings..."

CLAUDE_SETTINGS="$HOME/.claude/settings.bootstrap-template.json"
CLAUDE_TEMPLATE="$DOTFILES_DIR/.claude/settings-template.json"

if [ "$WITH_CLAUDE" = true ]; then
    mkdir -p "$HOME/.claude"
    if [ -f "$CLAUDE_SETTINGS" ]; then
        log_ok "~/.claude/settings.bootstrap-template.json already exists — leaving it unchanged."
        log_info "  Review $CLAUDE_TEMPLATE for reference configuration patterns."
    else
        cp "$CLAUDE_TEMPLATE" "$CLAUDE_SETTINGS"
        log_warn "Copied optional Claude Code reference template to ~/.claude/settings.bootstrap-template.json"
        log_warn "This does NOT activate Claude Code settings."
        log_warn "If you use Claude Code, review it before copying values into ~/.claude/settings.json."
    fi
else
    log_ok "Skipped Claude Code settings. Use --with-claude to opt in."
    log_info "  OpenAI GPT/Codex Cursor users can ignore the Claude settings template."
fi

# ── Step 4: Summary ───────────────────────────────────────────────────────────
echo ""
echo "================================================"
echo "  Bootstrap Complete"
echo "================================================"
echo ""
echo "What was installed:"
echo "  - pre-commit, black, ruff, bandit when already present or installable through pipx"
echo "  - $CURSOR_RULES_DIR — 7 Cursor project rules"
if [ "$WITH_CLAUDE" = true ]; then
    echo "  - ~/.claude/settings.bootstrap-template.json — optional Claude Code reference template"
else
    echo "  - Claude Code settings skipped (opt in with --with-claude)"
fi
echo ""
echo "Next steps:"
echo "  1. If you use Cursor with OpenAI GPT/Codex or another model, continue normally"
echo "  2. If you opted into Claude Code, review ~/.claude/settings.bootstrap-template.json"
echo "  3. For another new project, bootstrap from the template:"
echo "     gh repo create myproject --template KangaKode/universal-agent-workflow-template --clone"
echo "     cd myproject && make install"
echo "     ~/universal-agent-bootstrap/bootstrap.sh --project ."
echo "  4. Open the project in Cursor — Worker Gate, Test First, and Red Team rules are active"
echo ""
echo "The gated workflow is now active for: $PROJECT_DIR"
