"""Root-only GitHub App installation-token broker protocol."""

from __future__ import annotations

import base64
import json
import socket
import time
import urllib.request
from abc import ABC, abstractmethod
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

from .protocol import ERROR_RESPONSE, GET_REQUEST, MAX_RESPONSE_SIZE, read_line

_CONNECTION_TIMEOUT_SECONDS = 2.0
_TOKEN_TIMEOUT_SECONDS = 10.0
_MAX_HTTP_RESPONSE_SIZE = 4096


class BrokerError(Exception):
    """The configured broker could not safely issue a token."""


@dataclass(frozen=True)
class BrokerConfig:
    """Root-only paths for one fixed GitHub App installation."""

    config_path: Path
    private_key_path: Path


class HttpTransport(Protocol):
    """Bounded HTTP exchange boundary for GitHub token issuance."""

    def __call__(self, request: urllib.request.Request, timeout: float) -> bytes: ...


class TokenBroker(ABC):
    """Issues one installation access token for the configured GitHub App."""

    @abstractmethod
    def issue_token(self) -> str:
        """Return one short-lived installation token."""


class ConfiguredTokenBroker(TokenBroker):
    """Issues tokens using a fixed root-owned GitHub App configuration."""

    def __init__(self, config: BrokerConfig) -> None:
        self._config = config

    def issue_token(self) -> str:
        return request_installation_token(self._config, _exchange_with_github)


def request_installation_token(config: BrokerConfig, transport: HttpTransport) -> str:
    """Exchange a fixed App JWT for one installation token."""
    try:
        values = _load_config(config.config_path)
        client_id = values["GITHUB_APP_CLIENT_ID"]
        installation_id = values["GITHUB_APP_INSTALLATION_ID"]
        app_jwt = _create_app_jwt(client_id, config.private_key_path.read_bytes())
        request = urllib.request.Request(
            f"https://api.github.com/app/installations/{installation_id}/access_tokens",
            data=b"{}",
            method="POST",
            headers={
                "Accept": "application/vnd.github+json",
                "Authorization": f"Bearer {app_jwt}",
                "X-GitHub-Api-Version": "2022-11-28",
                "User-Agent": "ai-agent-home-token-broker",
            },
        )
        response = transport(request, _TOKEN_TIMEOUT_SECONDS)
        document = json.loads(response.decode("utf-8"))
        token = document["token"]
        if not isinstance(token, str) or not token or any(char.isspace() for char in token):
            raise ValueError("invalid token")
        return token
    except (KeyError, OSError, UnicodeDecodeError, ValueError, json.JSONDecodeError) as error:
        raise BrokerError("cannot load GitHub App token") from error


def _load_config(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        key, separator, value = raw_line.partition("=")
        key = key.strip()
        if separator and key in {"GITHUB_APP_CLIENT_ID", "GITHUB_APP_INSTALLATION_ID"}:
            values[key] = value.strip().strip("'\"")
    if not values.get("GITHUB_APP_CLIENT_ID") or not values.get("GITHUB_APP_INSTALLATION_ID"):
        raise ValueError("missing configuration")
    return values


def _base64url(value: bytes) -> bytes:
    return base64.urlsafe_b64encode(value).rstrip(b"=")


def _create_app_jwt(client_id: str, private_key: bytes) -> str:
    now = int(time.time())
    header = _base64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode("ascii"))
    claims = _base64url(
        json.dumps({"iat": now - 60, "exp": now + 600, "iss": client_id}).encode("ascii")
    )
    signed = header + b"." + claims
    key = serialization.load_pem_private_key(private_key, password=None)
    signature = key.sign(signed, padding.PKCS1v15(), hashes.SHA256())
    return (signed + b"." + _base64url(signature)).decode("ascii")


def _exchange_with_github(request: urllib.request.Request, timeout: float) -> bytes:
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read(_MAX_HTTP_RESPONSE_SIZE + 1)


def serve_connection(connection: socket.socket, broker: TokenBroker) -> None:
    """Serve one fixed token request without reflecting caller input."""
    try:
        try:
            request = read_line(
                connection, len(GET_REQUEST), time.monotonic() + _CONNECTION_TIMEOUT_SECONDS
            )
        except ValueError:
            request = None
        response = ERROR_RESPONSE
        if request == GET_REQUEST:
            try:
                token = broker.issue_token().encode("ascii")
                if (
                    token
                    and len(token) < MAX_RESPONSE_SIZE
                    and all(33 <= byte <= 126 for byte in token)
                    and token + b"\n" != ERROR_RESPONSE
                ):
                    response = token + b"\n"
            except Exception:
                pass
        connection.settimeout(_CONNECTION_TIMEOUT_SECONDS)
        connection.sendall(response)
    except OSError:
        # A caller that times out or disconnects cannot hold the service open.
        return
