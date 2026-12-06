"""Preview or remove the Herdr entry points and user units."""

import argparse
import os
import subprocess
import sys
from pathlib import Path

from herdr_uninstaller.operations import UNITS, execute, inventory


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--execute", action="store_true", help="execute the displayed cleanup")
    parser.add_argument("--skip-systemd", action="store_true", help="do not change user services")
    args = parser.parse_args()
    home = Path(os.environ["HOME"]).resolve()
    try:
        plan = inventory(home, systemd=not args.skip_systemd)
        for path in plan.paths:
            print(f"remove {path}")
        for version in plan.versions:
            print(f"mise uninstall {version}")
        if plan.systemd:
            print("systemctl --user disable --now " + " ".join(UNITS))
            print("systemctl --user daemon-reload")
        if args.execute:
            execute(plan)
        else:
            print("Preview only; pass --execute to apply.")
        return 0
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"herdr-uninstall: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
