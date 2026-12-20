"""Systemd socket-activated entry point for the root-only token broker."""

from __future__ import annotations

import socket
from pathlib import Path

from .broker import BrokerConfig, ConfiguredTokenBroker, serve_connection


def main() -> int:
    listener = socket.fromfd(3, socket.AF_UNIX, socket.SOCK_STREAM)
    connection, _ = listener.accept()
    with connection:
        serve_connection(
            connection,
            ConfiguredTokenBroker(
                BrokerConfig(
                    config_path=Path("/etc/ai-agent-home/github-app/config"),
                    private_key_path=Path("/etc/ai-agent-home/github-app/private-key.pem"),
                )
            ),
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
