"""Minimal portable JSON-RPC client for LuaLS's stdio transport."""
from __future__ import annotations

import json
import os
from pathlib import Path
import queue
import subprocess
import threading
import time
from urllib.parse import urlsplit
from urllib.request import url2pathname

LEVELS = {"Error": 1, "Warning": 2, "Information": 3, "Hint": 4}
SEVERITIES = {value: key.lower() for key, value in LEVELS.items()}


def uri_key(uri: str) -> str:
    parsed = urlsplit(uri)
    if parsed.scheme != "file":
        return uri
    path = url2pathname(parsed.path)
    if parsed.netloc and parsed.netloc != "localhost":
        path = "//" + parsed.netloc + path
    return os.path.normcase(os.path.normpath(path))


class LanguageServer:
    def __init__(self, binary: Path, root: Path, log_dir: Path):
        self.binary, self.root, self.log_dir = binary, root, log_dir
        self.incoming = queue.Queue()
        self.responses = {}
        self.published = {}
        self.next_id = 0
        self.loading_token = self.diagnosing_token = None
        self.workspace_diagnosed = False
        self.process = None
        self.stderr = None

    def __enter__(self):
        args = [
            str(self.binary), f"--logpath={self.log_dir}",
            "--loglevel=error", "--preview=true",
        ]
        config = self.root / ".luarc.json"
        if config.is_file():
            args.append(f"--configpath={config}")
        self.stderr = (self.log_dir / "stderr.log").open("wb")
        try:
            self.process = subprocess.Popen(
                args, cwd=self.root, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                stderr=self.stderr,
            )
            self.reader = threading.Thread(target=self.read_messages, daemon=True)
            self.reader.start()
            self.initialize()
            return self
        except BaseException:
            self.close()
            raise

    def __exit__(self, *_):
        self.close()

    def read_messages(self):
        try:
            stream = self.process.stdout
            while True:
                headers = {}
                while True:
                    line = stream.readline()
                    if not line:
                        raise EOFError("LuaLS closed its output")
                    if line in (b"\r\n", b"\n"):
                        break
                    key, value = line.decode("ascii").split(":", 1)
                    headers[key.lower()] = value.strip()
                length = int(headers["content-length"])
                body = stream.read(length)
                if len(body) != length:
                    raise EOFError("Incomplete LuaLS message")
                self.incoming.put(json.loads(body))
        except Exception as error:
            self.incoming.put(error)

    def send(self, message):
        body = json.dumps({"jsonrpc": "2.0", **message}, ensure_ascii=True).encode("utf-8")
        self.process.stdin.write(f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body)
        self.process.stdin.flush()

    def notify(self, method, params=None):
        self.send({"method": method, "params": params or {}})

    def request(self, method, params=None, timeout=60):
        self.next_id += 1
        identifier = self.next_id
        message = {"id": identifier, "method": method}
        if params is not None:
            message["params"] = params
        self.send(message)
        deadline = time.monotonic() + timeout
        while identifier not in self.responses:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError(f"Timed out waiting for LuaLS {method}")
            self.pump(min(remaining, 0.25))
        response = self.responses.pop(identifier)
        if "error" in response:
            raise RuntimeError(f"LuaLS {method}: {response['error']}")
        return response.get("result")

    def pump(self, timeout):
        try:
            message = self.incoming.get(timeout=timeout)
        except queue.Empty:
            return
        if isinstance(message, Exception):
            self.stderr.flush()
            tail = (self.log_dir / "stderr.log").read_bytes()[-2000:].decode("utf-8", errors="replace")
            raise RuntimeError(f"LuaLS protocol failed: {message}\n{tail}")
        method = message.get("method")
        params = message.get("params") or {}
        if method and "id" in message:
            result = None
            if method == "workspace/configuration":
                result = [{} for _ in params.get("items", [])]
            elif method == "workspace/workspaceFolders":
                result = [{"uri": self.root.as_uri(), "name": self.root.name}]
            self.send({"id": message["id"], "result": result})
        elif method == "textDocument/publishDiagnostics":
            self.published[uri_key(params["uri"])] = params["diagnostics"]
        elif method == "$/progress":
            value, token = params.get("value", {}), params.get("token")
            if value.get("kind") == "begin":
                if value.get("title") == "Loading workspace":
                    self.loading_token = token
                elif value.get("title") == "Diagnosing workspace":
                    self.diagnosing_token = token
            elif value.get("kind") == "end" and self.diagnosing_token is not None and token == self.diagnosing_token:
                self.workspace_diagnosed = True
        elif "id" in message:
            self.responses[message["id"]] = message

    def initialize(self):
        root_uri = self.root.as_uri()
        self.request("initialize", {
            "processId": os.getpid(), "locale": "en-us", "rootUri": root_uri,
            "workspaceFolders": [{"uri": root_uri, "name": self.root.name}],
            "capabilities": {
                "workspace": {"configuration": True, "workspaceFolders": True},
                "textDocument": {"publishDiagnostics": {"relatedInformation": True}},
            },
        })
        self.notify("initialized")
        # This request waits for the workspace to finish loading; no file is created.
        self.request("textDocument/foldingRange", {
            "textDocument": {"uri": (self.root / ".luals-ready.lua").as_uri()},
        }, timeout=300)
        self.ready_at = time.monotonic()

    def settle(self):
        deadline = time.monotonic() + 300
        while not self.workspace_diagnosed:
            now = time.monotonic()
            # LuaLS delays workspace diagnostics, and small workspaces may send
            # no progress notification at all. Retain the original skill's heuristic.
            if self.diagnosing_token is None and now - self.ready_at > 5:
                return
            if now > deadline:
                raise RuntimeError("Timed out waiting for LuaLS workspace diagnostics")
            self.pump(0.2)

    def diagnostics(self, path: Path, level: str):
        uri = path.as_uri()
        key = uri_key(uri)
        text = path.read_text(encoding="utf-8-sig")
        self.notify("textDocument/didOpen", {
            "textDocument": {"uri": uri, "languageId": "lua", "version": 1, "text": text},
        })
        try:
            response = self.request("textDocument/diagnostic", {"textDocument": {"uri": uri}}, timeout=60)
            # LuaLS 3.19.4 publishes diagnostics before its 'unchanged' response.
            # Also accept a standard full pull response if supplied.
            items = response["items"] if isinstance(response, dict) and "items" in response else self.published.get(key, [])
            result = []
            for item in items:
                severity = item.get("severity", 2)
                if severity > LEVELS[level]:
                    continue
                start = item.get("range", {}).get("start", {})
                end = item.get("range", {}).get("end", {})
                result.append({
                    "severity": SEVERITIES.get(severity, "unknown"),
                    "line": start.get("line", 0) + 1,
                    "column": start.get("character", 0) + 1,
                    "endLine": end.get("line", 0) + 1,
                    "endColumn": end.get("character", 0) + 1,
                    "code": item.get("code"), "source": item.get("source"),
                    "message": item.get("message", ""),
                })
            return sorted(result, key=lambda x: (x["line"], x["column"], x["severity"], str(x["code"]), x["message"]))
        finally:
            self.notify("textDocument/didClose", {"textDocument": {"uri": uri}})

    def close(self):
        if self.process is not None:
            if self.process.poll() is None:
                try:
                    self.request("shutdown", timeout=5)
                    self.notify("exit")
                    self.process.wait(timeout=5)
                except (OSError, RuntimeError, subprocess.SubprocessError):
                    self.process.kill()
                    self.process.wait(timeout=5)
            self.process.stdin.close()
            self.process.stdout.close()
            self.reader.join(timeout=2)
        if self.stderr is not None:
            self.stderr.close()
