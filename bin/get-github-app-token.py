#!/usr/bin/python3

"""Print one GitHub App installation token from the local broker."""

import sys

sys.path.insert(0, "/usr/local/lib/ai-agent-home")

from github_app_token_broker.client import main


if __name__ == "__main__":
    raise SystemExit(main())

