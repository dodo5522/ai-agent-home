#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
INSTALLER="$REPO_ROOT/install.sh"
MISE_CONFIG="$REPO_ROOT/.config/mise/config.toml"
CODEX_CONFIG="$REPO_ROOT/.codex/config.toml"
failures=0
test_directory=$(mktemp -d)
trap 'rm -rf "$test_directory"' EXIT
mkdir -p "$test_directory/path" "$test_directory/.local/bin"
ln -s "$(command -v dirname)" "$test_directory/path/dirname"

dry_run() {
    PATH="$test_directory/path" HOME="$test_directory" "$BASH" "$INSTALLER" --dry-run
}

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

    if ! output=$(dry_run 2>&1); then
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
    assert_contains "$output" "+ gh --version" "dry-run verifies GitHub CLI"
}

test_dry_run_lists_upgrades_for_installed_tools() {
    local output
    # The fixtures must be detected but never executed during a dry run.
    printf '#!/bin/sh\nexit 99\n' >"$test_directory/path/tailscale"
    cp "$test_directory/path/tailscale" "$test_directory/.local/bin/mise"
    cat >"$test_directory/path/dpkg-query" <<'EOF'
#!/bin/sh
[ "$3" = tailscale ] && printf installed
EOF
    chmod +x "$test_directory/path/"{tailscale,dpkg-query} "$test_directory/.local/bin/mise"

    if ! output=$(dry_run 2>&1); then
        fail "dry-run with installed tools exits successfully"
        return
    fi

    assert_contains "$output" "apt-get install -y --only-upgrade tailscale" "dry-run upgrades Tailscale"
    assert_contains "$output" "mise self-update --yes --no-plugins" "dry-run upgrades mise outside PATH"
    assert_contains "${output#*"mise self-update --yes --no-plugins"}" "mise install" \
        "dry-run installs the configured versions after mise updates"
    assert_contains "$output" "https://pkgs.superlogical.com/rex/install.sh" "dry-run includes Rex update"
    assert_contains "$output" "--locked --no-dev --no-emit-project" \
        "dry-run refreshes the broker from locked Python dependencies"
    if [[ $output == *tailscale.com/install.sh* || $output == *https://mise.run* ]]; then
        fail "dry-run with installed tools omits the first-time installers"
    else
        pass "dry-run with installed tools omits the first-time installers"
    fi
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
    local shebang

    shebang=$(head -n 1 "$REPO_ROOT/bin/get-github-app-token.py")

    if [[ $shebang == '#!/usr/bin/python3' ]]; then
        pass "GitHub token helper uses the system Python interpreter"
    else
        fail "GitHub token helper uses the system Python interpreter"
    fi

}

test_github_app_token_broker_is_installed_as_a_system_service() {
    local output service

    output=$(dry_run 2>&1) || {
        fail "token broker dry-run succeeds"
        return
    }

    assert_contains "$output" "install python" "dry-run stages the configured Python with mise"
    assert_contains "$output" "--locked --no-dev --no-emit-project" "dry-run exports locked runtime dependencies"
    assert_contains "$output" "--require-hashes --only-binary" "dry-run verifies hashes and installs wheels"
    assert_contains "$output" "chmod 0700 /usr/local/lib/ai-agent-home/broker-runtime." "dry-run makes the runtime root-only"
    assert_contains "$output" "import\\ github_app_token_broker.server" "dry-run checks the isolated import"
    assert_contains "$output" "github-app-token.socket" "dry-run enables token socket"
    assert_contains "$output" "/etc/ai-agent-home/github-app" "dry-run creates root-only App directory"

    service=$(<"$REPO_ROOT/systemd/github-app-token.service")
    assert_contains "$service" $'\nStandardInput=null\n' "service preserves native activation descriptors"
    assert_contains "$service" $'\nStartLimitIntervalSec=0\n' "per-request service starts are not rate limited"
}


test_dry_run_lists_every_install_phase
test_blender_batch_installation
test_help_documents_non_mutating_mode
test_unknown_option_fails
test_runtime_paths_use_mise_shims
test_github_app_token_broker_is_installed_as_a_system_service
test_dry_run_lists_upgrades_for_installed_tools

if ((failures > 0)); then
    printf '%d test(s) failed\n' "$failures" >&2
    exit 1
fi
