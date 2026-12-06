"""Preview or remove the Herdr entry points and user units."""

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

FILES = (
    "bin/herdr-task",
    "bin/herdr-task-state",
    "bin/herdr-agents",
    "bin/start-herdr-agents.sh",
    ".codex/skills/herdr/SKILL.md",
    ".codex/skills/herdr/UPSTREAM.md",
    ".config/herdr/config.toml",
    ".config/ai-agent-home/agents.toml",
    ".config/ai-agent-home/agents.toml.example",
    ".config/systemd/user/herdr.service",
    ".config/systemd/user/herdr-agents.service",
)
UNITS = ("herdr-agents.service", "herdr.service")


def inventory(home: Path) -> list[Path]:
    paths = []
    for relative in FILES:
        path = home / relative
        for parent in (path, *path.parents):
            if parent == home:
                break
            if parent.is_symlink():
                raise ValueError(f"refusing symlink: {parent}")
        if path.exists():
            if not path.is_file():
                raise ValueError(f"expected regular file: {path}")
            paths.append(path)
    return paths


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--execute", action="store_true", help="execute the displayed cleanup")
    parser.add_argument("--skip-systemd", action="store_true", help="do not change user services")
    args = parser.parse_args()
    home = Path(os.environ["HOME"]).resolve()
    try:
        paths = inventory(home)
        versions = []
        mise = shutil.which("mise")
        if mise:
            result = subprocess.run(
                [mise, "ls", "--installed", "--json", "herdr"],
                check=True,
                capture_output=True,
                text=True,
            )
            versions = [f"herdr@{entry['version']}" for entry in json.loads(result.stdout)]
        for path in paths:
            print(f"remove {path}")
        for version in versions:
            print(f"mise uninstall {version}")
        if not args.skip_systemd:
            print("systemctl --user disable --now " + " ".join(UNITS))
            print("systemctl --user daemon-reload")
        if not args.execute:
            print("Preview only; pass --execute to apply.")
            return 0
        if not args.skip_systemd:
            for unit in UNITS:
                result = subprocess.run(
                    ["systemctl", "--user", "show", "--property=LoadState", "--value", unit],
                    check=True,
                    capture_output=True,
                    text=True,
                )
                if result.stdout.strip() != "not-found":
                    subprocess.run(["systemctl", "--user", "disable", "--now", unit], check=True)
        for path in paths:
            path.unlink()
        if versions:
            subprocess.run([mise, "uninstall", "--yes", *versions], check=True)
        if not args.skip_systemd:
            subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
        return 0
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"herdr-uninstall: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
