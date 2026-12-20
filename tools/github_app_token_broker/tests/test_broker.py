from __future__ import annotations

import base64
import json
import socket
import threading
import time
from pathlib import Path
from urllib.request import Request

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa

from github_app_token_broker import broker as broker_module
from github_app_token_broker.broker import (
    BrokerConfig,
    BrokerError,
    TokenBroker,
    request_installation_token,
    serve_connection,
)


class StaticTokenBroker(TokenBroker):
    def issue_token(self) -> str:
        return "installation-token"


def exchange(request: bytes) -> bytes:
    server, client = socket.socketpair()
    try:
        client.sendall(request)
        serve_connection(server, StaticTokenBroker())
        return client.recv(1024)
    finally:
        server.close()
        client.close()


def test_broker_returns_one_installation_token_for_get_request() -> None:
    assert exchange(b"GET\n") == b"installation-token\n"


def test_broker_rejects_a_non_get_request_without_echoing_it() -> None:
    assert b"secret-input" not in exchange(b"secret-input\n")


def test_broker_reads_a_fragmented_request() -> None:
    server, client = socket.socketpair()
    with server, client:
        client.settimeout(1)
        worker = threading.Thread(target=serve_connection, args=(server, StaticTokenBroker()))
        worker.start()

        client.sendall(b"G")
        time.sleep(0.02)
        client.sendall(b"ET\n")
        assert client.recv(1024) == b"installation-token\n"

        worker.join(timeout=1)
        assert not worker.is_alive()


def test_broker_returns_after_the_connection_deadline(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(broker_module, "_CONNECTION_TIMEOUT_SECONDS", 0.05)
    server, client = socket.socketpair()
    with server, client:
        worker = threading.Thread(target=serve_connection, args=(server, StaticTokenBroker()))
        worker.start()
        worker.join(timeout=1)
        assert not worker.is_alive()


def write_config(
    tmp_path: Path,
    contents: str = "GITHUB_APP_CLIENT_ID=client-id\nGITHUB_APP_INSTALLATION_ID=42\n",
) -> BrokerConfig:
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    key_path = tmp_path / "private-key.pem"
    key_path.write_bytes(
        key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        )
    )
    config_path = tmp_path / "config"
    config_path.write_text(contents, encoding="utf-8")
    return BrokerConfig(config_path=config_path, private_key_path=key_path)


@pytest.mark.parametrize(
    "config_contents",
    [
        "GITHUB_APP_CLIENT_ID=client-id\nGITHUB_APP_INSTALLATION_ID=42\n",
        "GITHUB_APP_CLIENT_ID='client-id'\nGITHUB_APP_INSTALLATION_ID=\"42\"\n",
        "  # Legacy configuration\n\n  GITHUB_APP_CLIENT_ID \t= client-id  \n"
        "GITHUB_APP_INSTALLATION_ID = 42\n",
    ],
)
def test_broker_returns_installation_token_from_fixed_exchange(
    tmp_path: Path, config_contents: str
) -> None:
    def exchange(request: Request, timeout: float) -> bytes:
        assert request.full_url == "https://api.github.com/app/installations/42/access_tokens"
        _, claims, _ = request.headers["Authorization"].removeprefix("Bearer ").split(".")
        padded_claims = claims + "=" * (-len(claims) % 4)
        assert json.loads(base64.urlsafe_b64decode(padded_claims))["iss"] == "client-id"
        assert timeout == 10
        return b'{"token":"installation-token"}'

    config = write_config(tmp_path, config_contents)
    assert request_installation_token(config, exchange) == "installation-token"


def test_broker_hides_sensitive_exchange_failures(tmp_path: Path) -> None:
    def exchange(request: Request, timeout: float) -> bytes:
        raise OSError("sensitive-response-body")

    with pytest.raises(BrokerError, match="cannot load GitHub App token") as error:
        request_installation_token(write_config(tmp_path), exchange)

    assert "sensitive-response-body" not in str(error.value)
