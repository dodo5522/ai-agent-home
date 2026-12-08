"""Unprivileged client for the local GitHub App token broker."""

from __future__ import annotations

import socket
import sys
from pathlib import Path

_REQUEST = b"GET\n"
_MAX_RESPONSE_SIZE = 4096
DEFAULT_SOCKET_PATH = Path("/run/github-app-token/token.sock")


class TokenClientError(Exception):
    """The broker did not provide a safe installation token."""


def read_token(socket_path: Path, timeout: float) -> str:
    """Request and validate one installation token from a local Unix socket."""
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
            connection.settimeout(timeout)
            connection.connect(str(socket_path))
            connection.sendall(_REQUEST)
            response = connection.recv(_MAX_RESPONSE_SIZE + 1)
    except OSError as error:
        raise TokenClientError("cannot load GitHub App token") from error

    if len(response) > _MAX_RESPONSE_SIZE or not response.endswith(b"\n"):
        raise TokenClientError("cannot load GitHub App token")
    try:
        token = response[:-1].decode("ascii")
    except UnicodeDecodeError as error:
        raise TokenClientError("cannot load GitHub App token") from error
    if not token or any(character.isspace() or not character.isprintable() for character in token):
        raise TokenClientError("cannot load GitHub App token")
    return token


def main(socket_path: Path = DEFAULT_SOCKET_PATH) -> int:
    """Write one broker token to stdout, or a generic error to stderr."""
    try:
        token = read_token(socket_path, timeout=10)
    except TokenClientError:
        print("cannot load GitHub App token", file=sys.stderr)
        return 1
    print(token)
    return 0
