from __future__ import annotations

import socket
import threading
import time
from pathlib import Path

import pytest

from github_app_token_broker.client import TokenClientError, main, read_token


def serve_response(socket_path: Path, *response_parts: bytes) -> threading.Thread:
    listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    listener.bind(str(socket_path))
    listener.listen(1)

    def serve() -> None:
        with listener:
            connection, _ = listener.accept()
            with connection:
                assert connection.recv(16) == b"GET\n"
                for part in response_parts:
                    connection.sendall(part)
                    if len(response_parts) > 1:
                        time.sleep(0.02)

    thread = threading.Thread(target=serve)
    thread.start()
    return thread


def test_client_returns_the_single_token_line_from_a_local_socket(tmp_path: Path) -> None:
    socket_path = tmp_path / "token.sock"
    server = serve_response(socket_path, b"installation-token\n")

    assert read_token(socket_path, timeout=1) == "installation-token"

    server.join(timeout=1)


def test_client_reads_a_fragmented_response(tmp_path: Path) -> None:
    socket_path = tmp_path / "token.sock"
    server = serve_response(socket_path, b"installation-", b"token", b"\n")

    assert read_token(socket_path, timeout=1) == "installation-token"

    server.join(timeout=1)


def test_cli_exits_without_emitting_the_error_sentinel(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    socket_path = tmp_path / "token.sock"
    server = serve_response(socket_path, b"ERROR\n")

    assert main(socket_path) == 1
    captured = capsys.readouterr()
    assert captured.out == ""
    assert captured.err == "cannot load GitHub App token\n"

    server.join(timeout=1)


@pytest.mark.parametrize("response", [b"\n", b"first\nsecond\n", b" token\n"])
def test_client_rejects_a_malformed_socket_response(tmp_path: Path, response: bytes) -> None:
    socket_path = tmp_path / "token.sock"
    server = serve_response(socket_path, response)

    with pytest.raises(TokenClientError, match="cannot load GitHub App token"):
        read_token(socket_path, timeout=1)

    server.join(timeout=1)


def test_cli_writes_only_the_socket_token_to_standard_output(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    socket_path = tmp_path / "token.sock"
    server = serve_response(socket_path, b"test-installation-token\n")

    assert main(socket_path) == 0
    assert capsys.readouterr().out == "test-installation-token\n"

    server.join(timeout=1)
