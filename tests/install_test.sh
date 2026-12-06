#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
INSTALLER="$REPO_ROOT/install.sh"
MISE_CONFIG="$REPO_ROOT/.config/mise/config.toml"
CODEX_CONFIG="$REPO_ROOT/.codex/config.toml"
HERDR_SKILL="$REPO_ROOT/.codex/skills/herdr/SKILL.md"
HERDR_SKILL_PROVENANCE="$REPO_ROOT/.codex/skills/herdr/UPSTREAM.md"
HERDR_SKILL_DOC="$REPO_ROOT/docs/HERDR-SKILL.md"
HERDR_TASK_STATE_CLI="$REPO_ROOT/bin/herdr-task-state"
HERDR_TASK_STATE_PROJECT="$REPO_ROOT/tools/herdr_task_state/pyproject.toml"
HERDR_TASK_STATE_DOC="$REPO_ROOT/docs/HERDR-TASK-STATE.md"
HERDR_TASK_CLI="$REPO_ROOT/bin/herdr-task"
HERDR_TASK_PROJECT="$REPO_ROOT/tools/herdr_task_lifecycle/pyproject.toml"
HERDR_TASK_DOC="$REPO_ROOT/docs/HERDR-TASK-LIFECYCLE.md"
HERDR_AGENTS_CLI="$REPO_ROOT/bin/herdr-agents"
HERDR_AGENTS_PROJECT="$REPO_ROOT/tools/herdr_agents/pyproject.toml"
HERDR_RUNTIME_PROJECT="$REPO_ROOT/tools/herdr_runtime/pyproject.toml"
failures=0

fail() {
    printf 'not ok - %s\n' "$1"
    failures=$((failures + 1))
}

pass() {
    printf 'ok - %s\n' "$1"
}

assert_contains() {
    local haystack=$1
    local needle=$2
    local description=$3

    if [[ $haystack == *"$needle"* ]]; then
        pass "$description"
    else
        fail "$description (missing: $needle)"
    fi
}

test_dry_run_lists_every_install_phase() {
    local output

    if ! output=$(bash "$INSTALLER" --dry-run 2>&1); then
        fail "dry-run exits successfully"
        return
    fi
    pass "dry-run exits successfully"

    assert_contains "$output" "apt-get install" "dry-run includes Ubuntu packages"
    assert_contains "$output" "util-linux" "dry-run includes flock provider"
    assert_contains "$output" "git jq gh util-linux" "dry-run installs GitHub CLI"
    assert_contains "$output" "tailscale.com/install.sh" "dry-run includes Tailscale"
    assert_contains "$output" "mise.run" "dry-run includes mise"
    assert_contains "$output" "https://pkgs.superlogical.com/rex/install.sh" "dry-run includes Rex installer"
    assert_contains "$output" "rex server install" "dry-run installs Rex personal server"
    assert_contains "$output" "rex version" "dry-run verifies Rex"
    assert_contains "$output" "mise install" "dry-run includes configured tools"
    assert_contains "$output" "PyJWT[crypto]" "dry-run includes Python dependencies"
    assert_contains "$output" "+ gh --version" "dry-run verifies GitHub CLI"
}

test_blender_batch_installation() {
    local output config
    output=$(bash "$INSTALLER" --dry-run 2>&1) || {
        fail "Blender batch dry-run succeeds"
        return
    }
    assert_contains "$output" "libgl1 libsm6" "Blender runtime libraries remain installed"
    assert_contains "$output" "blender --background --factory-startup" "Blender headless startup is verified"
    config=$(<"$MISE_CONFIG")
    assert_contains "$config" 'blender = "5.2.2"' "Blender remains pinned"
    assert_contains "$config" 'codex = "0.160.1"' "Codex remains pinned"
    config=$(<"$CODEX_CONFIG")
    if [[ $output == *mcp-for-blender* || $output == *tools/blender_mcp* ||
          $config == *'[mcp_servers.blender]'* ||
          -f "$REPO_ROOT/tools/blender_mcp/pyproject.toml" ||
          -f "$REPO_ROOT/tools/blender_mcp/uv.lock" ]]; then
        fail "Batch installation no longer installs or registers Blender MCP"
    else
        pass "Batch installation no longer installs or registers Blender MCP"
    fi
}

test_help_documents_non_mutating_mode() {
    local output

    output=$(bash "$INSTALLER" --help 2>&1) || {
        fail "help exits successfully"
        return
    }
    pass "help exits successfully"
    assert_contains "$output" "--dry-run" "help documents dry-run"
}

test_unknown_option_fails() {
    local output

    if output=$(bash "$INSTALLER" --unknown 2>&1); then
        fail "unknown option returns non-zero"
        return
    fi
    pass "unknown option returns non-zero"
    assert_contains "$output" "unknown option" "unknown option explains the error"
}

test_runtime_paths_use_mise_shims() {
    local service
    local shebang
    local bootstrap

    shebang=$(head -n 1 "$REPO_ROOT/bin/get-github-app-token.py")
    bootstrap=$(cat "$REPO_ROOT/bin/start-herdr-agents.sh")

    if [[ $shebang == '#!/home/takashi/.local/share/mise/shims/python3' ]]; then
        pass "GitHub token helper uses the mise Python shim"
    else
        fail "GitHub token helper uses the mise Python shim"
    fi
    assert_contains \
        "$bootstrap" \
        '/home/takashi/.local/share/mise/shims/herdr' \
        "Herdr bootstrap uses the mise shim"
}

test_herdr_agent_bootstrap_reconciles_named_agents() {
    local bootstrap agent_wrapper
    bootstrap=$(cat "$REPO_ROOT/bin/start-herdr-agents.sh")
    agent_wrapper=$(cat "$HERDR_AGENTS_CLI")

    assert_contains "$bootstrap" 'herdr-agents" reconcile' \
        "Herdr bootstrap delegates to named-Agent reconciliation"
    assert_contains "$bootstrap" 'HERDR_AGENT_CONFIG' \
        "Herdr bootstrap passes the Agent configuration path"
    assert_contains "$bootstrap" 'XDG_CONFIG_HOME' \
        "Herdr bootstrap uses the XDG configuration home"
    assert_contains "$bootstrap" 'ai-agent-home/agents.toml' \
        "Herdr bootstrap uses the ai-agent-home Agent configuration namespace"
    assert_contains "$agent_wrapper" 'tools/herdr_agents' \
        "Herdr Agent wrapper uses the independent Agent project"
    if [[ -x $HERDR_AGENTS_CLI && -f $HERDR_AGENTS_PROJECT && -f $HERDR_RUNTIME_PROJECT ]]; then
        pass "Herdr Agent and runtime package boundaries are installed"
    else
        fail "Herdr Agent and runtime package boundaries are installed"
    fi
    if [[ $bootstrap == *'select(.agent == "codex")'* ]]; then
        fail "Herdr bootstrap does not use the global bare-codex guard"
    else
        pass "Herdr bootstrap does not use the global bare-codex guard"
    fi
}

test_herdr_skill_is_installed_with_safety_contract() {
    local skill

    if [[ ! -f $HERDR_SKILL ]]; then
        fail "Herdr Skill is installed for Codex"
        return
    fi
    pass "Herdr Skill is installed for Codex"

    skill=$(<"$HERDR_SKILL")
    assert_contains "$skill" 'Requires HERDR_ENV=1.' "Skill requires a Herdr-managed pane"
    assert_contains "$skill" 'herdr agent list' "Skill documents agent discovery"
    assert_contains "$skill" 'herdr agent start' "Skill documents agent startup"
    assert_contains "$skill" 'herdr agent prompt' "Skill documents agent prompting"
    assert_contains "$skill" 'herdr agent wait' "Skill documents agent waiting"
    assert_contains "$skill" 'herdr agent get' "Skill documents agent state inspection"
    assert_contains "$skill" 'herdr agent read' "Skill documents agent output retrieval"
    assert_contains "$skill" '.result.pane.pane_id' "Skill parses pane IDs from JSON"
    assert_contains "$skill" '--current' "Skill supports caller-relative pane targeting"
    assert_contains "$skill" '--no-focus' "Skill preserves focus for background work"
    assert_contains "$skill" 'unique live agent name' "Skill requires unique Agent names"
    assert_contains "$skill" '`idle`' "Skill defines idle state"
    assert_contains "$skill" '`working`' "Skill defines working state"
    assert_contains "$skill" '`blocked`' "Skill defines blocked state"
    assert_contains "$skill" '`done`' "Skill defines done state"
    assert_contains "$skill" '`unknown`' "Skill defines unknown state"
    assert_contains "$skill" 'Do not rely on another client' "Skill avoids focused-pane targeting"
    assert_contains "$skill" 'ask the user before answering it' "Skill leaves blocked decisions to the user"
}

test_herdr_skill_records_reproducible_upstream() {
    local actual_checksum
    local pinned_commit
    local provenance
    local recorded_checksum

    if [[ ! -f $HERDR_SKILL_PROVENANCE ]]; then
        fail "Herdr Skill records upstream provenance"
        return
    fi
    pass "Herdr Skill records upstream provenance"

    provenance=$(<"$HERDR_SKILL_PROVENANCE")
    pinned_commit=$(sed -n 's/^- Commit: `\([0-9a-f]\{40\}\)`$/\1/p' \
        "$HERDR_SKILL_PROVENANCE")
    if [[ -n $pinned_commit ]]; then
        pass "provenance pins an immutable upstream revision"
    else
        fail "provenance pins an immutable upstream revision"
    fi

    recorded_checksum=$(sed -n 's/^- SHA-256: `\([0-9a-f]\{64\}\)`$/\1/p' \
        "$HERDR_SKILL_PROVENANCE")
    actual_checksum=$(sha256sum "$HERDR_SKILL")
    actual_checksum=${actual_checksum%% *}
    if [[ -n $recorded_checksum && $recorded_checksum == "$actual_checksum" ]]; then
        pass "provenance checksum matches the vendored Skill"
    else
        fail "provenance checksum matches the vendored Skill"
    fi
}

test_herdr_skill_setup_and_update_are_documented() {
    local documentation

    if [[ ! -f $HERDR_SKILL_DOC ]]; then
        fail "Herdr Skill setup document exists"
        return
    fi
    pass "Herdr Skill setup document exists"

    documentation=$(<"$HERDR_SKILL_DOC")
    assert_contains "$documentation" '.codex/skills/herdr/SKILL.md' "setup documents Skill placement"
    assert_contains "$documentation" 'HERDR_ENV=1' "setup documents the runtime requirement"
    assert_contains "$documentation" 'upstream' "setup documents upstream updates"
    assert_contains "$documentation" 'mktemp' "setup uses a unique update-check path"
    assert_contains "$documentation" 'trap' "setup cleans up the update-check file"
    assert_contains "$documentation" 'commit' "setup documents immutable upstream revisions"
    assert_contains "$documentation" '固有の Agent 名' "setup documents unique Agent targeting"
    assert_contains "$documentation" 'JSON 応答' "setup documents JSON-derived IDs"
    assert_contains "$documentation" '`--current`' "setup documents current-pane targeting"
    assert_contains "$documentation" '`--no-focus`' "setup documents background focus preservation"
    assert_contains "$documentation" '承認や回答を自動送信しない' \
        "setup prohibits automatic blocked-state answers"
    assert_contains "$documentation" '`idle`' "setup documents idle handling"
    assert_contains "$documentation" '`working`' "setup documents working handling"
    assert_contains "$documentation" '`blocked`' "setup documents blocked handling"
    assert_contains "$documentation" '`done`' "setup documents done handling"
    assert_contains "$documentation" '`unknown`' "setup documents unknown handling"
    assert_contains "$documentation" '#9' "setup documents related Agent management work"
    assert_contains "$documentation" '#11' "setup documents related worktree work"
    assert_contains "$documentation" '#12' "setup documents related reviewer work"
    assert_contains "$documentation" '#17' "setup documents related notification work"
}

test_herdr_task_state_contract_is_installed_and_documented() {
    local documentation readme

    if [[ -x $HERDR_TASK_STATE_CLI ]]; then
        pass "Herdr task-state CLI exists and is executable"
    else
        fail "Herdr task-state CLI exists and is executable"
    fi

    if [[ -f $HERDR_TASK_STATE_PROJECT ]] && \
        output=$(uvx --from "$REPO_ROOT/tools/herdr_task_state" herdr-task-state --help 2>&1) && \
        [[ $output == *"usage: herdr-task-state"* ]]; then
        pass "Herdr task-state package starts through uvx"
    else
        fail "Herdr task-state package starts through uvx"
    fi

    if [[ -f $HERDR_TASK_STATE_PROJECT ]] && grep -Fq 'herdr-task-state = "herdr_task_state.cli:main"' "$HERDR_TASK_STATE_PROJECT"; then
        pass "Herdr task-state uvx project metadata exists"
    else
        fail "Herdr task-state uvx project metadata exists"
    fi

    if [[ -f $HERDR_TASK_STATE_PROJECT ]] && \
        ! grep -Fq 'herdr-task = "herdr_task_lifecycle.cli:main"' "$HERDR_TASK_STATE_PROJECT"; then
        pass "Herdr task-state project excludes lifecycle commands"
    else
        fail "Herdr task-state project excludes lifecycle commands"
    fi

    readme=$(<"$REPO_ROOT/README.md")
    assert_contains "$readme" 'docs/HERDR-TASK-STATE.md' \
        "README links to the Herdr task-state operator reference"

    if [[ ! -f $HERDR_TASK_STATE_DOC ]]; then
        fail "Herdr task-state operator reference exists"
        return
    fi
    pass "Herdr task-state operator reference exists"
    documentation=$(<"$HERDR_TASK_STATE_DOC")

    assert_contains "$documentation" '${XDG_STATE_HOME:-$HOME/.local/state}/ai-agent-home/herdr-tasks.json' \
        "task-state reference documents the default state path"
    assert_contains "$documentation" 'version' "task-state reference documents the version field"
    assert_contains "$documentation" '`init` succeeds silently' \
        "task-state reference documents silent init"
    assert_contains "$documentation" '`validate`' "task-state reference documents validate"
    assert_contains "$documentation" '`get`' "task-state reference documents get"
    assert_contains "$documentation" '`put`' "task-state reference documents put"
    assert_contains "$documentation" '`remove`' "task-state reference documents remove"
    assert_contains "$documentation" 'Exit status' "task-state reference documents exit statuses"
    assert_contains "$documentation" 'Secrets' "task-state reference prohibits secrets"
}

test_herdr_task_lifecycle_contract_is_installed_and_documented() {
    local documentation
    local readme
    local output

    if [[ -x $HERDR_TASK_CLI ]]; then
        pass "Herdr task lifecycle CLI exists and is executable"
    else
        fail "Herdr task lifecycle CLI exists and is executable"
    fi

    if [[ -f $HERDR_TASK_PROJECT ]] && \
        output=$(uvx --from "$REPO_ROOT/tools/herdr_task_lifecycle" herdr-task --help 2>&1) && \
        [[ $output == *"usage: herdr-task"* ]]; then
        pass "Herdr task lifecycle package starts through uvx"
    else
        fail "Herdr task lifecycle package starts through uvx"
    fi

    if [[ -f $HERDR_TASK_PROJECT ]] && \
        grep -Fq 'herdr-task = "herdr_task_lifecycle.cli:main"' "$HERDR_TASK_PROJECT"; then
        pass "Herdr task lifecycle uvx project metadata exists"
    else
        fail "Herdr task lifecycle uvx project metadata exists"
    fi

    if [[ -f $HERDR_TASK_PROJECT ]] && \
        grep -Fq 'herdr-task-state' "$HERDR_TASK_PROJECT" && \
        grep -Fq 'path = "../herdr_task_state"' "$HERDR_TASK_PROJECT"; then
        pass "Herdr task lifecycle project uses the task-state package"
    else
        fail "Herdr task lifecycle project uses the task-state package"
    fi

    readme=$(<"$REPO_ROOT/README.md")
    assert_contains "$readme" 'bin/herdr-task start 32' \
        "README documents the Herdr task start command"

    if [[ -f $HERDR_TASK_DOC ]]; then
        pass "Herdr task lifecycle operator reference exists"
    else
        fail "Herdr task lifecycle operator reference exists"
        return
    fi
    documentation=$(<"$HERDR_TASK_DOC")
    assert_contains "$documentation" 'HERDR_ENV=1' \
        "task lifecycle reference documents the start environment"
    assert_contains "$documentation" '--no-focus' \
        "task lifecycle reference documents background resource creation"
    assert_contains "$documentation" 'owner/name#issue-number' \
        "task lifecycle reference documents the task identity"
    assert_contains "$documentation" 'unmanaged' \
        "task lifecycle reference documents unmanaged resource safety"
    assert_contains "$documentation" '--plan' \
        "task lifecycle reference documents cleanup planning"
    assert_contains "$documentation" '--execute' \
        "task lifecycle reference documents cleanup execution"
    assert_contains "$documentation" '--confirm-task-root' \
        "task lifecycle reference documents exact root confirmation"
    assert_contains "$documentation" '--remove-untracked' \
        "task lifecycle reference documents required untracked cleanup planning"
}

test_dry_run_lists_every_install_phase
test_blender_batch_installation
test_help_documents_non_mutating_mode
test_unknown_option_fails
test_runtime_paths_use_mise_shims
test_herdr_agent_bootstrap_reconciles_named_agents
test_herdr_skill_is_installed_with_safety_contract
test_herdr_skill_records_reproducible_upstream
test_herdr_skill_setup_and_update_are_documented
test_herdr_task_state_contract_is_installed_and_documented
test_herdr_task_lifecycle_contract_is_installed_and_documented

if ((failures > 0)); then
    printf '%d test(s) failed\n' "$failures" >&2
    exit 1
fi
