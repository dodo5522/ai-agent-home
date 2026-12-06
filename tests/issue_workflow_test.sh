#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
rg -q 'non-primary Git worktree' .codex/AGENTS.md
rg -q 'explicit human approval' .codex/AGENTS.md
rg -q 'git status --short' .codex/AGENTS.md
! rg -q 'herdr-task (start|cleanup)' .codex/AGENTS.md
! rg -q 'herdr-task start' README.md
test ! -e docs/HERDR-TASK-LIFECYCLE.md
test ! -e docs/HERDR-TASK-STATE.md
test ! -e docs/HERDR-SKILL.md
test ! -e docs/HERDR-SYSTEMD-SETUP.md
