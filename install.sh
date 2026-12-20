#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MISE_CONFIG_FILE="$REPO_ROOT/.config/mise/config.toml"
DRY_RUN=false

usage() {
    cat <<'EOF'
Usage: ./install.sh [--dry-run] [--help]

Install or update the Ubuntu packages, Tailscale, Rex, mise, mise-managed
tools, and Python packages required by this home-directory template.

Options:
  --dry-run  Print the installation and update steps without changing the system.
  --help     Show this help message.
EOF
}

log() {
    printf 'install: %s\n' "$*"
}

show_command() {
    printf '+ '
    printf '%q ' "$@"
    printf '\n'
}

run() {
    if [[ $DRY_RUN == true ]]; then
        show_command "$@"
    else
        "$@"
    fi
}

run_as_root() {
    if ((EUID == 0)); then
        run "$@"
    else
        run sudo "$@"
    fi
}

run_mise() {
    if [[ $DRY_RUN == true ]]; then
        printf '+ MISE_GLOBAL_CONFIG_FILE=%q %q ' "$MISE_CONFIG_FILE" "$mise_bin"
        printf '%q ' "$@"
        printf '\n'
    else
        MISE_GLOBAL_CONFIG_FILE="$MISE_CONFIG_FILE" "$mise_bin" "$@"
    fi
}

apt_package_installed() {
    [[ $(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) == installed ]]
}

download_and_run() {
    local url=$1
    local destination=$2
    shift 2

    run curl -fsSL "$url" -o "$destination"
    run "$@" "$destination"
}

for argument in "$@"; do
    case "$argument" in
        --dry-run)
            DRY_RUN=true
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            printf 'install: unknown option: %s\n' "$argument" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [[ ! -f $MISE_CONFIG_FILE ]]; then
    printf 'install: mise config not found: %s\n' "$MISE_CONFIG_FILE" >&2
    exit 1
fi

if [[ $DRY_RUN != true ]]; then
    if [[ ! -r /etc/os-release ]]; then
        printf 'install: cannot identify the operating system\n' >&2
        exit 1
    fi

    if ((EUID == 0)); then
        printf 'install: run this installer as the login user, not as root\n' >&2
        exit 1
    fi

    if [[ $HOME != /home/takashi || $REPO_ROOT != /home/takashi ]]; then
        printf '%s\n' \
            'install: this template must be installed as takashi at /home/takashi' \
            >&2
        exit 1
    fi

    # shellcheck disable=SC1091
    source /etc/os-release
    if [[ ${ID:-} != ubuntu ]]; then
        printf 'install: unsupported operating system: %s (Ubuntu required)\n' \
            "${ID:-unknown}" >&2
        exit 1
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        printf 'install: sudo is required\n' >&2
        exit 1
    fi
fi

temporary_directory="${TMPDIR:-/tmp}/ai-agent-home-install.$$"
if [[ $DRY_RUN != true ]]; then
    temporary_directory=$(mktemp -d)
    trap 'rm -rf "$temporary_directory"' EXIT
fi

log "installing or updating Ubuntu packages"
run_as_root apt-get update
run_as_root apt-get install -y --no-install-recommends \
    build-essential ca-certificates curl git jq gh util-linux \
    libegl1 libgl1 libsm6 libx11-6 libxext6 libxfixes3 libxi6 \
    libxinerama1 libxrandr2 libxrender1 libxxf86vm1

if ! command -v tailscale >/dev/null 2>&1; then
    log "installing Tailscale"
    download_and_run \
        https://tailscale.com/install.sh \
        "$temporary_directory/install-tailscale.sh" \
        sh
else
    log "updating Tailscale"
    if apt_package_installed tailscale; then
        run_as_root apt-get install -y --only-upgrade tailscale
    else
        run_as_root tailscale update --yes
    fi
fi

log "installing or updating Rex"
download_and_run \
    https://pkgs.superlogical.com/rex/install.sh \
    "$temporary_directory/install-rex.sh" \
    sh
run rex version
run rex server install

mise_bin=$(command -v mise 2>/dev/null || true)
if [[ -z $mise_bin && -x $HOME/.local/bin/mise ]]; then
    mise_bin="$HOME/.local/bin/mise"
fi

if [[ -z $mise_bin ]]; then
    log "installing mise"
    download_and_run \
        https://mise.run \
        "$temporary_directory/install-mise.sh" \
        sh
    mise_bin="$HOME/.local/bin/mise"
else
    log "updating mise"
    if [[ $mise_bin -ef /usr/bin/mise ]] && apt_package_installed mise; then
        run_as_root apt-get install -y --only-upgrade mise
    else
        run_mise self-update --yes --no-plugins
    fi
fi

if [[ $DRY_RUN != true && ! -x $mise_bin ]]; then
    printf 'install: mise executable not found after installation: %s\n' \
        "$mise_bin" >&2
    exit 1
fi

log "installing tools from $MISE_CONFIG_FILE"
run_mise install

log "updating Blender certificate bundles"
run "$REPO_ROOT/bin/update-blender-certificates"

log "verifying installed dependencies"
run jq --version
run gh --version
run flock --version
run tailscale version
run_mise exec blender -- blender --version
run_mise exec blender -- blender --background --factory-startup \
    --python-expr 'print("BLENDER_HEADLESS_OK")'
run_mise exec uv -- uv --version
run_mise current

log "installing GitHub App token broker"
broker_project="$REPO_ROOT/tools/github_app_token_broker"
broker_source="$broker_project/src/github_app_token_broker"
broker_install_dir=/usr/local/lib/ai-agent-home
broker_mise_data="$temporary_directory/broker-mise"
broker_requirements="$temporary_directory/broker-requirements.txt"

# Stage a fresh standalone copy of the configured Python, separate from the
# login user's installed packages. Only the reviewed project and locked wheels
# will be added to this copy before deploying it under a root-owned directory.
run env MISE_GLOBAL_CONFIG_FILE="$MISE_CONFIG_FILE" MISE_DATA_DIR="$broker_mise_data" \
    MISE_PYTHON_COMPILE=false "$mise_bin" install python
if [[ $DRY_RUN == true ]]; then
    broker_python_dir="$broker_mise_data/installs/python/<configured-version>"
    broker_site_packages="$broker_python_dir/lib/<python-version>/site-packages"
    broker_release="$broker_install_dir/broker-runtime.<release>"
else
    broker_python_dir=$(MISE_GLOBAL_CONFIG_FILE="$MISE_CONFIG_FILE" \
        MISE_DATA_DIR="$broker_mise_data" "$mise_bin" where python)
    broker_site_packages=$("$broker_python_dir/bin/python3" -I -c \
        'import sysconfig; print(sysconfig.get_path("purelib"))')
fi

run_mise exec uv -- uv export --project "$broker_project" --locked --no-dev --no-emit-project \
    --output-file "$broker_requirements" --quiet
run_mise exec uv -- uv pip install --python "$broker_python_dir/bin/python3" \
    --target "$broker_site_packages" --require-hashes --only-binary :all: \
    --link-mode copy -r "$broker_requirements"
run install -d "$broker_site_packages/github_app_token_broker"
run install -m 0644 "$broker_source/"*.py "$broker_site_packages/github_app_token_broker/"
run "$broker_python_dir/bin/python3" -IB -c 'import github_app_token_broker.server'

run_as_root groupadd --system --force github-app-token
run_as_root usermod --append --groups github-app-token takashi
run_as_root install -d -o root -g root -m 0700 /etc/ai-agent-home/github-app
run_as_root install -d -o root -g root -m 0755 "$broker_install_dir/github_app_token_broker"

# Publish only a complete runtime. A live broker can finish using the previous
# release across a reinstall, and failed preparation cannot replace it.
if [[ $DRY_RUN == true ]]; then
    run_as_root mktemp -d "$broker_install_dir/broker-runtime.XXXXXXXX"
else
    broker_release=$(run_as_root mktemp -d "$broker_install_dir/broker-runtime.XXXXXXXX")
fi
run_as_root cp -a --no-preserve=ownership "$broker_python_dir/." "$broker_release/"
run_as_root chmod -R go-w "$broker_release"
run_as_root chmod 0700 "$broker_release"
run_as_root ln -s "$broker_release" "$broker_release/current"
run_as_root mv -Tf "$broker_release/current" "$broker_install_dir/broker-runtime"

run_as_root install -o root -g root -m 0644 \
    "$broker_source/client.py" "$broker_source/protocol.py" \
    "$broker_install_dir/github_app_token_broker/"
run_as_root install -o root -g root -m 0644 \
    "$REPO_ROOT/systemd/github-app-token.service" \
    "$REPO_ROOT/systemd/github-app-token.socket" \
    /etc/systemd/system/
run_as_root systemctl daemon-reload
run_as_root systemctl enable --now github-app-token.socket

log "dependency installation and update completed"
