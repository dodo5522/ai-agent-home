"""Framing for the one-request Unix stream socket protocol."""

import socket
import time

GET_REQUEST = b"GET\n"
ERROR_RESPONSE = b"ERROR\n"
MAX_RESPONSE_SIZE = 4096


def read_line(connection: socket.socket, max_size: int, deadline: float) -> bytes:
    """Read one newline-terminated frame within a size limit and deadline."""
    response = bytearray()
    while len(response) < max_size:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("broker socket deadline exceeded")
        connection.settimeout(remaining)
        chunk = connection.recv(max_size + 1 - len(response))
        if not chunk:
            break
        response.extend(chunk)
        if b"\n" in chunk:
            if (
                len(response) <= max_size
                and response.count(b"\n") == 1
                and response.endswith(b"\n")
            ):
                return bytes(response)
            break
    raise ValueError("invalid broker socket frame")
