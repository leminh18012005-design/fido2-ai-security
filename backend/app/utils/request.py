from fastapi import Request


def client_ip(request: Request) -> str:
    address = request.client.host if request.client else "127.0.0.1"
    return "127.0.0.1" if address == "::1" else address
