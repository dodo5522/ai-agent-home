"""Inventory and remove the specifically named Herdr resources."""

import json
import shutil
import subprocess
from dataclasses import dataclass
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


@dataclass(frozen=True)
class Plan:
    paths: list[Path]
    mise: str | None
    versions: list[str]
    systemd: bool


def inventory(home: Path, *, systemd: bool) -> Plan:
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
    return Plan(paths, mise, versions, systemd)


def execute(plan: Plan) -> None:
    if plan.systemd:
        for unit in UNITS:
            result = subprocess.run(
                ["systemctl", "--user", "show", "--property=LoadState", "--value", unit],
                check=True,
                capture_output=True,
                text=True,
            )
            if result.stdout.strip() != "not-found":
                subprocess.run(["systemctl", "--user", "disable", "--now", unit], check=True)
    for path in plan.paths:
        path.unlink()
    if plan.mise and plan.versions:
        subprocess.run([plan.mise, "uninstall", "--yes", *plan.versions], check=True)
    if plan.systemd:
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
