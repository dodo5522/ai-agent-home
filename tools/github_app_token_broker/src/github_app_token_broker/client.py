"""Unprivileged client for the local GitHub App token broker."""

from __future__ import annotations

import socket
import sys
import time
from pathlib import Path

from .protocol import ERROR_RESPONSE, GET_REQUEST, MAX_RESPONSE_SIZE, read_line

DEFAULT_SOCKET_PATH = Path("/run/github-app-token/token.sock")


class TokenClientError(Exception):
    """The broker did not provide a safe installation token."""


def read_token(socket_path: Path, timeout: float) -> str:
    """Request and validate one installation token from a local Unix socket."""
    deadline = time.monotonic() + timeout
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
            connection.settimeout(timeout)
            connection.connect(str(socket_path))
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("broker socket deadline exceeded")
            connection.settimeout(remaining)
            connection.sendall(GET_REQUEST)
            response = read_line(connection, MAX_RESPONSE_SIZE, deadline)
    except (OSError, ValueError) as error:
        raise TokenClientError("cannot load GitHub App token") from error

    if response == ERROR_RESPONSE:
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
        token = read_token(socket_path, timeout=15)
    except TokenClientError:
        print("cannot load GitHub App token", file=sys.stderr)
        return 1
    print(token)
    return 0
