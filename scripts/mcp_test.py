#!/usr/bin/env python3
"""Contract test for the stdio MCP server in scripts/cad_mcp.py.

Starts the server as a subprocess and round-trips JSON-RPC messages over
stdin/stdout:

* ``initialize`` and ``tools/list`` expose exactly the five documented tools
  with JSON input schemas, and ``inspect`` advertises the inspect@1 schema;
* a ``tools/call`` for ``inspect`` reads a build package's ``inspect.json`` and
  returns the same schema-tagged document as structured content;
* unknown methods are JSON-RPC errors;
* when SolidCraft and the MoonBit toolchain are absent from PATH, engine-backed
  tools return MCP tool errors and the server keeps serving.

Exit code 0 when everything holds, 1 otherwise. Run directly or from
``./test-all.sh``.
"""

from __future__ import annotations

import json
import os
import select
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SERVER = REPO / "scripts" / "cad_mcp.py"
INSPECT_SCHEMA = "gmlewis/cad/inspect@1"
EXPECTED_TOOLS = ["export_step", "inspect", "measure", "snapshot", "validate"]


class McpServer:
    """Minimal line-delimited JSON-RPC 2.0 client for the server."""

    def __init__(self, env: dict[str, str] | None = None) -> None:
        self.proc = subprocess.Popen(
            [sys.executable, str(SERVER)],
            cwd=str(REPO),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
            env=env,
        )
        self.next_id = 0

    def close(self) -> None:
        try:
            if self.proc.stdin:
                self.proc.stdin.close()
        except Exception:
            pass
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait(timeout=5)
        for stream in (self.proc.stdout, self.proc.stderr):
            try:
                if stream:
                    stream.close()
            except Exception:
                pass

    def _send(self, message: dict) -> None:
        assert self.proc.stdin is not None
        self.proc.stdin.write(json.dumps(message) + "\n")
        self.proc.stdin.flush()

    def _read_until(self, want_id: int, timeout: float = 30.0) -> dict:
        assert self.proc.stdout is not None
        while True:
            ready, _, _ = select.select([self.proc.stdout], [], [], timeout)
            if not ready:
                raise TimeoutError(f"MCP server did not answer request {want_id}")
            line = self.proc.stdout.readline()
            if not line:
                stderr = self.proc.stderr.read() if self.proc.stderr else ""
                raise RuntimeError(f"MCP server exited early: {stderr[:1000]}")
            try:
                message = json.loads(line)
            except json.JSONDecodeError:
                continue
            if message.get("id") == want_id:
                return message

    def request(self, method: str, params: dict | None = None) -> dict:
        self.next_id += 1
        want = self.next_id
        message: dict = {"jsonrpc": "2.0", "id": want, "method": method}
        if params is not None:
            message["params"] = params
        self._send(message)
        return self._read_until(want)

    def notify(self, method: str) -> None:
        self._send({"jsonrpc": "2.0", "method": method})

    def initialize(self) -> dict:
        reply = self.request(
            "initialize",
            {
                "protocolVersion": "2025-06-18",
                "capabilities": {},
                "clientInfo": {"name": "cad-mcp-test", "version": "1.0"},
            },
        )
        self.notify("notifications/initialized")
        return reply


class CadMcpTest(unittest.TestCase):
    def test_initialize_and_tools_list(self):
        server = McpServer()
        try:
            init = server.initialize()
            result = init["result"]
            self.assertEqual(result["serverInfo"]["name"], "cad-mcp")
            self.assertIn("tools", result["capabilities"])
            tools = server.request("tools/list")["result"]["tools"]
            names = sorted(tool["name"] for tool in tools)
            self.assertEqual(names, EXPECTED_TOOLS)
            for tool in tools:
                self.assertEqual(tool["inputSchema"]["type"], "object")
                self.assertTrue(tool["description"])
            inspect_tool = next(tool for tool in tools if tool["name"] == "inspect")
            self.assertEqual(
                inspect_tool["outputSchema"]["properties"]["schema"]["const"],
                INSPECT_SCHEMA,
            )
        finally:
            server.close()

    def test_inspect_tool_round_trip(self):
        with tempfile.TemporaryDirectory(prefix="cad-mcp-pkg-") as tmp:
            shutil.copy(
                REPO / "schemas" / "inspect.example.json",
                Path(tmp) / "inspect.json",
            )
            server = McpServer()
            try:
                server.initialize()
                reply = server.request(
                    "tools/call",
                    {"name": "inspect", "arguments": {"package": tmp}},
                )
                result = reply["result"]
                self.assertFalse(result.get("isError"), result)
                structured = result["structuredContent"]
                self.assertEqual(structured["schema"], INSPECT_SCHEMA)
                self.assertEqual(structured["name"], "base")
                self.assertIn('"schema"', result["content"][0]["text"])
                # Unknown methods stay JSON-RPC errors, not forged results.
                bad = server.request("no/such/method")
                self.assertEqual(bad["error"]["code"], -32601)
            finally:
                server.close()

    def test_missing_external_tools_degrade_gracefully(self):
        with tempfile.TemporaryDirectory(prefix="cad-mcp-empty-") as tmp:
            root = Path(tmp)
            empty_bin = root / "bin"
            empty_bin.mkdir()
            empty_home = root / "home"
            empty_home.mkdir()
            step = root / "dummy.step"
            step.write_text("ISO-10303-21;\nEND-ISO-10303-21;\n", encoding="utf-8")
            env = dict(os.environ)
            env["PATH"] = str(empty_bin)
            env["HOME"] = str(empty_home)
            server = McpServer(env=env)
            try:
                server.initialize()
                shot = server.request(
                    "tools/call",
                    {
                        "name": "snapshot",
                        "arguments": {
                            "step": str(step),
                            "out": str(root / "shot.png"),
                        },
                    },
                )
                self.assertTrue(shot["result"].get("isError"))
                shot_text = "".join(
                    block.get("text", "")
                    for block in shot["result"]["content"]
                    if block.get("type") == "text"
                )
                self.assertIn("solidcraft", shot_text.lower())
                validate = server.request(
                    "tools/call",
                    {"name": "validate", "arguments": {"step": str(step)}},
                )
                self.assertTrue(validate["result"].get("isError"))
                validate_text = "".join(
                    block.get("text", "")
                    for block in validate["result"]["content"]
                    if block.get("type") == "text"
                )
                self.assertIn("moon", validate_text.lower())
                # The server is still healthy after both tool failures.
                self.assertEqual(server.request("ping")["result"], {})
            finally:
                server.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
