"""Minimal deterministic LSP fixture for picker integration tests."""

import json
import sys


def send(message):
    payload = json.dumps(message).encode()
    sys.stdout.buffer.write(f"Content-Length: {len(payload)}\r\n\r\n".encode() + payload)
    sys.stdout.buffer.flush()


while True:
    headers = {}
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            sys.exit(0)
        if line == b"\r\n":
            break
        key, value = line.decode().split(":", 1)
        headers[key.lower()] = value.strip()
    message = json.loads(sys.stdin.buffer.read(int(headers["content-length"])))
    method = message.get("method")
    if method == "exit":
        sys.exit(0)
    if "id" not in message:
        continue
    params = message.get("params", {})
    if len(sys.argv) > 2:
        with open(sys.argv[2], "a", encoding="utf-8") as log:
            log.write(method + "\n")
    uri = params.get("textDocument", {}).get("uri")
    location = {
        "uri": uri or sys.argv[1],
        "range": {
            "start": {"line": 3, "character": 2},
            "end": {"line": 3, "character": 8},
        },
    }
    if method == "initialize":
        result = {"capabilities": {
            "textDocumentSync": 1,
            "documentSymbolProvider": True,
            "workspaceSymbolProvider": True,
            "definitionProvider": True,
            "referencesProvider": True,
            "codeActionProvider": True,
            "typeHierarchyProvider": True,
            "callHierarchyProvider": True,
        }}
    elif method in ("textDocument/documentSymbol", "workspace/symbol"):
        result = [{"name": "FixtureSymbol", "kind": 12, "location": location}]
    elif method in ("textDocument/definition", "textDocument/references"):
        result = [location]
    elif method in (
        "textDocument/prepareTypeHierarchy", "typeHierarchy/supertypes",
        "typeHierarchy/subtypes", "textDocument/prepareCallHierarchy",
    ):
        result = [{
            "name": "FixtureHierarchy", "kind": 5,
            "uri": location["uri"], "range": location["range"],
            "selectionRange": location["range"],
        }]
    elif method == "callHierarchy/outgoingCalls":
        result = [{
            "to": {
                "name": "FixtureOutgoing", "kind": 6,
                "uri": location["uri"], "range": location["range"],
                "selectionRange": location["range"],
            },
            "fromRanges": [location["range"]],
        }]
    elif method == "textDocument/codeAction":
        result = [{"title": "FixtureAction", "kind": "quickfix", "edit": {"changes": {}}}]
    else:
        result = None
    send({"jsonrpc": "2.0", "id": message["id"], "result": result})
