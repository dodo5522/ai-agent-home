import os
import subprocess
import sys
from pathlib import Path


def run(home: Path, *args: str) -> subprocess.CompletedProcess[str]:
    env = os.environ | {
        "HOME": str(home),
        "PATH": str(home),
        "PYTHONPATH": str(Path(__file__).parents[1] / "src"),
    }
    return subprocess.run(
        [sys.executable, "-m", "herdr_uninstaller.cli", *args],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )


def test_preview_preserves_files(tmp_path: Path) -> None:
    target = tmp_path / "bin/herdr-task"
    target.parent.mkdir()
    target.write_text("test")
    result = run(tmp_path)
    assert result.returncode == 0
    assert str(target) in result.stdout
    assert target.exists()


def test_execute_removes_known_files_and_preserves_state(tmp_path: Path) -> None:
    target = tmp_path / "bin/herdr-task"
    target.parent.mkdir()
    target.write_text("test")
    state = tmp_path / ".local/state/ai-agent-home/herdr-tasks.json"
    state.parent.mkdir(parents=True)
    state.write_text("state")
    result = run(tmp_path, "--execute", "--skip-systemd")
    assert result.returncode == 0, result.stderr
    assert not target.exists()
    assert state.read_text() == "state"
    assert run(tmp_path, "--execute", "--skip-systemd").returncode == 0


def test_symlinked_parent_is_rejected_before_any_deletion(tmp_path: Path) -> None:
    outside = tmp_path / "outside"
    outside.mkdir()
    (outside / "herdr-task").write_text("keep")
    (tmp_path / "bin").symlink_to(outside, target_is_directory=True)
    result = run(tmp_path, "--execute", "--skip-systemd")
    assert result.returncode != 0
    assert (outside / "herdr-task").exists()


def test_systemd_failure_preserves_files(tmp_path: Path) -> None:
    target = tmp_path / "bin/herdr-task"
    target.parent.mkdir()
    target.write_text("keep")
    fake = tmp_path / "systemctl"
    fake.write_text("#!/bin/sh\nexit 1\n")
    fake.chmod(0o755)
    env = os.environ | {
        "HOME": str(tmp_path),
        "PATH": str(tmp_path),
        "PYTHONPATH": str(Path(__file__).parents[1] / "src"),
    }
    result = subprocess.run(
        [sys.executable, "-m", "herdr_uninstaller.cli", "--execute"],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode != 0
    assert target.read_text() == "keep"


def test_missing_systemd_units_are_idempotent(tmp_path: Path) -> None:
    fake = tmp_path / "systemctl"
    fake.write_text(
        '#!/bin/sh\nif [ "$2" = show ]; then echo not-found; exit 0; fi\n'
        'if [ "$2" = disable ]; then exit 1; fi\nexit 0\n'
    )
    fake.chmod(0o755)
    env = os.environ | {
        "HOME": str(tmp_path),
        "PATH": str(tmp_path),
        "PYTHONPATH": str(Path(__file__).parents[1] / "src"),
    }
    result = subprocess.run(
        [sys.executable, "-m", "herdr_uninstaller.cli", "--execute"],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr


def test_uninstalls_mise_versions_only_on_execute(tmp_path: Path) -> None:
    fake = tmp_path / "mise"
    fake.write_text(
        '#!/bin/sh\nif [ "$1" = ls ]; then echo \'[{"version":"0.8.2"}]\'; '
        'else printf "%s\\n" "$*" > "$HOME/mise-removed"; fi\n'
    )
    fake.chmod(0o755)
    env = os.environ | {
        "HOME": str(tmp_path),
        "PATH": str(tmp_path),
        "PYTHONPATH": str(Path(__file__).parents[1] / "src"),
    }
    command = [sys.executable, "-m", "herdr_uninstaller.cli", "--skip-systemd"]
    preview = subprocess.run(command, env=env, capture_output=True, text=True, check=False)
    assert preview.returncode == 0
    assert "herdr@0.8.2" in preview.stdout
    assert not (tmp_path / "mise-removed").exists()
    execute = subprocess.run(
        [*command, "--execute"], env=env, capture_output=True, text=True, check=False
    )
    assert execute.returncode == 0, execute.stderr
    assert "herdr@0.8.2" in (tmp_path / "mise-removed").read_text()
