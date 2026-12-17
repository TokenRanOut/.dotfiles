"""Strict URI-aware JSON-RPC fixture for the gitsigns integration test."""

import json
import sys

opened = set()
log_path = sys.argv[1]


def record(**event):
    with open(log_path, "a", encoding="utf-8") as log:
        log.write(json.dumps({**event, "opened": sorted(opened)}) + "\n")


def send(message):
    body = json.dumps(message).encode()
    sys.stdout.buffer.write(f"Content-Length: {len(body)}\r\n\r\n".encode() + body)
    sys.stdout.buffer.flush()


while True:
    headers = {}
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            record(method="EOF")
            sys.exit(0)
        if line == b"\r\n":
            break
        key, value = line.decode().split(":", 1)
        headers[key.lower()] = value.strip()
    message = json.loads(sys.stdin.buffer.read(int(headers["content-length"])))
    method = message.get("method")
    params = message.get("params", {})
    uri = params.get("textDocument", {}).get("uri")
    violation = None
    if method == "textDocument/didOpen":
        if uri in opened:
            violation = "duplicate didOpen"
        opened.add(uri)
    elif method == "textDocument/didClose":
        if uri not in opened:
            violation = "didClose without didOpen"
        opened.discard(uri)
    elif method == "textDocument/definition" and uri not in opened:
        violation = "definition requested for unopened document"
    record(method=method, uri=uri, violation=violation, id=message.get("id"))
    if method == "exit":
        sys.exit(0)
    if "id" not in message:
        continue
    if violation:
        send({"jsonrpc": "2.0", "id": message["id"],
              "error": {"code": -32602, "message": violation}})
        continue
    if method == "initialize":
        result = {"capabilities": {
            "textDocumentSync": {"openClose": True, "change": 1},
            "definitionProvider": True,
        }}
    elif method == "textDocument/definition":
        result = [{"uri": uri, "range": {
            "start": {"line": 0, "character": 0},
            "end": {"line": 0, "character": 1},
        }}]
    else:
        result = None
    send({"jsonrpc": "2.0", "id": message["id"], "result": result})
