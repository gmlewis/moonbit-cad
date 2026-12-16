#!/usr/bin/env python3
"""Stdio MCP server for gmlewis/cad.

Exposes the repository's existing command-line tools as five MCP tools:

* ``inspect``      read or produce an ``inspect@1`` document,
* ``export_step``  run an example with ``--headless -o <path>``,
* ``measure``      measure a STEP file's bounding box through SolidCraft,
* ``validate``     run ``scripts/validate-step --no-mesh --json`` on a STEP file,
* ``snapshot``     render a PNG view of a STEP file through SolidCraft.

The server is a thin stdio JSON-RPC 2.0 adapter: JSON objects are exchanged one
per line, as the MCP stdio transport specifies. It does not import the CAD
library and never raises a GUI. Missing external tools (MoonBit, OCCT,
SolidCraft) turn into MCP tool errors with a clear message; the server itself
keeps serving.

Run it directly (``python3 scripts/cad_mcp.py``) or point an MCP client at that
command. ``python3 scripts/mcp_test.py`` exercises the protocol hermetically.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
INSPECT_SCHEMA = "gmlewis/cad/inspect@1"
DEFAULT_TIMEOUT_S = 1800

TOOLS = [
    {
        "name": "inspect",
        "description": (
            "Return a gmlewis/cad inspect@1 document. Pass 'package' to read "
            "inspect.json from an existing build package, or 'example' to run "
            "that example's CLI with --inspect-json."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "package": {
                    "type": "string",
                    "description": "Build package directory, or its inspect.json path.",
                },
                "example": {
                    "type": "string",
                    "description": "Example name or number passed to run-example.sh.",
                },
            },
            "anyOf": [{"required": ["package"]}, {"required": ["example"]}],
        },
    },
    {
        "name": "export_step",
        "description": (
            "Export an example's default-detail STEP file with run-example.sh "
            "--headless -o <path>. Pass --assembly-detail through 'assembly_detail' "
            "to coarsen very large assemblies."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "example": {"type": "string"},
                "out": {
                    "type": "string",
                    "description": "Output STEP path (default: /tmp/cad-mcp-<example>.step).",
                },
                "detail": {
                    "type": "string",
                    "enum": ["simplified", "detailed", "fully-modeled"],
                },
                "assembly_detail": {
                    "type": "string",
                    "enum": ["simplified", "detailed", "fully-modeled"],
                },
            },
            "required": ["example"],
        },
    },
    {
        "name": "measure",
        "description": (
            "Measure a STEP file's overall bounding box in millimetres with "
            "SolidCraft. Returns gmlewis/cad/measure@1 JSON; degrades to a tool "
            "error when SolidCraft is absent."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "step": {"type": "string", "description": "Path to a STEP file."},
            },
            "required": ["step"],
        },
    },
    {
        "name": "validate",
        "description": (
            "Validate a STEP file with scripts/validate-step --no-mesh --json. "
            "Returns the validator's JSON result; a failing check is a reported "
            "result, not a protocol error."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "step": {"type": "string", "description": "Path to a STEP file."},
            },
            "required": ["step"],
        },
    },
    {
        "name": "snapshot",
        "description": (
            "Render a PNG snapshot of a STEP file with solidcraft-cli. Degrades "
            "to a tool error when SolidCraft is absent."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "step": {"type": "string", "description": "Path to a STEP file."},
                "out": {
                    "type": "string",
                    "description": "Output PNG path (default: /tmp/cad-mcp-snapshot.png).",
                },
                "view": {
                    "type": "string",
                    "enum": ["iso", "front", "left", "top", "right"],
                    "description": "Camera view (default: iso).",
                },
                "width": {"type": "integer", "minimum": 16},
                "height": {"type": "integer", "minimum": 16},
            },
            "required": ["step"],
        },
    },
]


def resolve_path(value: str) -> Path:
    path = Path(value).expanduser()
    if not path.is_absolute():
        path = REPO / path
    return path.resolve()


def find_executable(name: str) -> str | None:
    """Look in ~/tools/bin first, then PATH, like the repository scripts."""
    home_bin = Path.home() / "tools" / "bin" / name
    if home_bin.is_file() and os.access(home_bin, os.X_OK):
        return str(home_bin)
    return shutil.which(name)


def run(
    command: list[str],
    timeout: int = DEFAULT_TIMEOUT_S,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess:
    return subprocess.run(
        command,
        cwd=str(REPO),
        capture_output=True,
        text=True,
        timeout=timeout,
        env=env,
    )


def tool_result(text: str, structured: object | None = None, is_error: bool = False) -> dict:
    result: dict = {
        "content": [{"type": "text", "text": text}],
        "isError": is_error,
    }
    if structured is not None:
        result["structuredContent"] = structured
    return result


def tool_error(message: str) -> dict:
    return tool_result(message, is_error=True)


def json_from_output(stdout: str) -> object:
    text = stdout.strip()
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        start = text.find("[")
        if start < 0:
            start = text.find("{")
        if start >= 0:
            return json.loads(text[start:])
        raise


def tool_inspect(arguments: dict) -> dict:
    package = arguments.get("package")
    example = arguments.get("example")
    if isinstance(package, str) and package:
        path = resolve_path(package)
        if path.is_dir():
            path = path / "inspect.json"
        if not path.is_file():
            return tool_error(f"inspect: {path} does not exist; build the package with --package first")
        text = path.read_text(encoding="utf-8")
    elif isinstance(example, str) and example:
        launcher = REPO / "run-example.sh"
        try:
            completed = run([str(launcher), example, "--headless", "--inspect-json"])
        except FileNotFoundError as error:
            return tool_error(f"inspect: cannot run {launcher}: {error}")
        except subprocess.TimeoutExpired:
            return tool_error("inspect: run-example.sh timed out")
        if completed.returncode != 0:
            detail = (completed.stderr or completed.stdout).strip()[-2000:]
            return tool_error(f"inspect: run-example.sh exited {completed.returncode}: {detail}")
        text = completed.stdout
    else:
        return tool_error("inspect: pass either 'package' or 'example'")
    try:
        document = json.loads(text)
    except json.JSONDecodeError as error:
        return tool_error(f"inspect: output is not JSON: {error}")
    if not isinstance(document, dict) or document.get("schema") != INSPECT_SCHEMA:
        return tool_error(
            f"inspect: document does not declare schema {INSPECT_SCHEMA!r}"
        )
    return tool_result(json.dumps(document, indent=2), structured=document)


def tool_export_step(arguments: dict) -> dict:
    example = arguments.get("example")
    if not isinstance(example, str) or not example:
        return tool_error("export_step: 'example' is required")
    out_value = arguments.get("out")
    if isinstance(out_value, str) and out_value:
        out = resolve_path(out_value)
    else:
        out = Path(tempfile.gettempdir()) / f"cad-mcp-{example}.step"
    out.parent.mkdir(parents=True, exist_ok=True)
    command = [str(REPO / "run-example.sh"), example, "--headless", "-o", str(out)]
    detail = arguments.get("detail")
    if isinstance(detail, str) and detail:
        command += ["--detail", detail]
    assembly_detail = arguments.get("assembly_detail")
    if isinstance(assembly_detail, str) and assembly_detail:
        command += ["--assembly-detail", assembly_detail]
    try:
        completed = run(command)
    except FileNotFoundError as error:
        return tool_error(f"export_step: cannot run run-example.sh: {error}")
    except subprocess.TimeoutExpired:
        return tool_error(f"export_step: timed out writing {out}")
    if completed.returncode != 0:
        detail_text = (completed.stderr or completed.stdout).strip()[-2000:]
        return tool_error(
            f"export_step: run-example.sh exited {completed.returncode}: {detail_text}"
        )
    if not out.is_file():
        return tool_error(f"export_step: run-example.sh did not write {out}")
    document = {
        "schema": "gmlewis/cad/export@1",
        "example": example,
        "path": str(out),
        "bytes": out.stat().st_size,
    }
    return tool_result(json.dumps(document, indent=2), structured=document)


def tool_measure(arguments: dict) -> dict:
    step_value = arguments.get("step")
    if not isinstance(step_value, str) or not step_value:
        return tool_error("measure: 'step' is required")
    step = resolve_path(step_value)
    if not step.is_file():
        return tool_error(f"measure: STEP file not found: {step}")
    solidcraft = find_executable("solidcraft-cli")
    if solidcraft is None:
        return tool_error(
            "measure: solidcraft-cli is not installed; install SolidCraft to measure STEP files"
        )
    tmpdir = Path(tempfile.mkdtemp(prefix="cad-mcp-eval-"))
    try:
        result_path = tmpdir / "eval.json"
        try:
            completed = run(
                [solidcraft, "eval", "--in", str(step), "--json-out", str(result_path)]
            )
        except subprocess.TimeoutExpired:
            return tool_error("measure: solidcraft-cli eval timed out")
        if completed.returncode != 0 or not result_path.is_file():
            detail = (completed.stderr or completed.stdout).strip()[-2000:]
            return tool_error(
                f"measure: solidcraft-cli eval failed (exit {completed.returncode}): {detail}"
            )
        try:
            data = json.loads(result_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as error:
            return tool_error(f"measure: cannot parse solidcraft-cli eval JSON: {error}")
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)
    bodies = data.get("bodies") if isinstance(data, dict) else None
    if not isinstance(bodies, list) or not bodies:
        return tool_error(f"measure: no bodies found in {step}")
    points: list[list[float]] = []
    for body in bodies:
        bbox = body.get("bbox") if isinstance(body, dict) else None
        if isinstance(bbox, dict):
            low = bbox.get("min")
            high = bbox.get("max")
            if isinstance(low, list) and len(low) >= 3:
                points.append([float(v) for v in low[:3]])
            if isinstance(high, list) and len(high) >= 3:
                points.append([float(v) for v in high[:3]])
    if not points:
        return tool_error(f"measure: no body bounding boxes found in {step}")
    low = [min(point[i] for point in points) for i in range(3)]
    high = [max(point[i] for point in points) for i in range(3)]
    size = [round(high[i] - low[i], 6) for i in range(3)]
    document = {
        "schema": "gmlewis/cad/measure@1",
        "units": "mm",
        "step": str(step),
        "bbox_mm": {"min": low, "max": high},
        "size_mm": size,
        "bodies": len(bodies),
    }
    return tool_result(json.dumps(document, indent=2), structured=document)


def tool_validate(arguments: dict) -> dict:
    step_value = arguments.get("step")
    if not isinstance(step_value, str) or not step_value:
        return tool_error("validate: 'step' is required")
    step = resolve_path(step_value)
    if not step.is_file():
        return tool_error(f"validate: STEP file not found: {step}")
    moon = find_executable("moon")
    if moon is None:
        return tool_error(
            "validate: moon is not installed; install MoonBit to run scripts/validate-step"
        )
    try:
        completed = run(
            [
                moon,
                "run",
                "--quiet",
                "scripts/validate-step",
                "--",
                "--no-mesh",
                "--json",
                str(step),
            ]
        )
    except subprocess.TimeoutExpired:
        return tool_error("validate: scripts/validate-step timed out")
    try:
        parsed = json_from_output(completed.stdout)
    except json.JSONDecodeError:
        detail = (completed.stderr or completed.stdout).strip()[-2000:]
        return tool_error(
            f"validate: validate-step produced no JSON (exit {completed.returncode}): {detail}"
        )
    if not isinstance(parsed, list) or not parsed:
        return tool_error("validate: validate-step returned an empty result")
    document = parsed[0]
    return tool_result(json.dumps(document, indent=2), structured=document)


def tool_snapshot(arguments: dict) -> dict:
    step_value = arguments.get("step")
    if not isinstance(step_value, str) or not step_value:
        return tool_error("snapshot: 'step' is required")
    step = resolve_path(step_value)
    if not step.is_file():
        return tool_error(f"snapshot: STEP file not found: {step}")
    solidcraft = find_executable("solidcraft-cli")
    if solidcraft is None:
        return tool_error(
            "snapshot: solidcraft-cli is not installed; install SolidCraft to render STEP snapshots"
        )
    out_value = arguments.get("out")
    if isinstance(out_value, str) and out_value:
        out = resolve_path(out_value)
    else:
        out = Path(tempfile.gettempdir()) / "cad-mcp-snapshot.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    view = arguments.get("view")
    if not isinstance(view, str) or not view:
        view = "iso"
    command = [
        solidcraft,
        "snapshot",
        "--in",
        str(step),
        "--out",
        str(out),
        "--view",
        view,
        "--no-grid",
        "--no-axes",
    ]
    width = arguments.get("width")
    if isinstance(width, int) and width >= 16:
        command += ["--width", str(width)]
    height = arguments.get("height")
    if isinstance(height, int) and height >= 16:
        command += ["--height", str(height)]
    try:
        completed = run(command)
    except subprocess.TimeoutExpired:
        return tool_error("snapshot: solidcraft-cli snapshot timed out")
    if completed.returncode != 0 or not out.is_file():
        detail = (completed.stderr or completed.stdout).strip()[-2000:]
        return tool_error(
            f"snapshot: solidcraft-cli snapshot failed (exit {completed.returncode}): {detail}"
        )
    document = {
        "schema": "gmlewis/cad/snapshot@1",
        "step": str(step),
        "path": str(out),
        "view": view,
        "bytes": out.stat().st_size,
    }
    return tool_result(json.dumps(document, indent=2), structured=document)


DISPATCH = {
    "inspect": tool_inspect,
    "export_step": tool_export_step,
    "measure": tool_measure,
    "validate": tool_validate,
    "snapshot": tool_snapshot,
}


def repo_version() -> str:
    manifest = REPO / "moon.mod"
    if manifest.is_file():
        match = re.search(r'^version\s*=\s*"([^"]+)"', manifest.read_text(encoding="utf-8"), re.M)
        if match:
            return match.group(1)
    return "0.0.0"


def tools_payload() -> list[dict]:
    result = []
    for tool in TOOLS:
        entry = dict(tool)
        if tool["name"] == "inspect":
            schema_path = REPO / "schemas" / "inspect.schema.json"
            if schema_path.is_file():
                entry["outputSchema"] = json.loads(schema_path.read_text(encoding="utf-8"))
        result.append(entry)
    return result


def response(message_id: object, result: object) -> dict:
    return {"jsonrpc": "2.0", "id": message_id, "result": result}


def error_response(message_id: object, code: int, message: str) -> dict:
    return {
        "jsonrpc": "2.0",
        "id": message_id,
        "error": {"code": code, "message": message},
    }


def handle(message: dict) -> dict | None:
    method = message.get("method")
    message_id = message.get("id")
    if message_id is None:
        # Notification (e.g. notifications/initialized): no response.
        return None
    if method == "initialize":
        params = message.get("params") or {}
        requested = params.get("protocolVersion")
        supported = {"2024-11-05", "2025-03-26", "2025-06-18"}
        version = requested if requested in supported else "2025-06-18"
        return response(
            message_id,
            {
                "protocolVersion": version,
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {"name": "cad-mcp", "version": repo_version()},
            },
        )
    if method == "ping":
        return response(message_id, {})
    if method == "tools/list":
        return response(message_id, {"tools": tools_payload()})
    if method == "tools/call":
        params = message.get("params") or {}
        name = params.get("name")
        if not isinstance(name, str) or name not in DISPATCH:
            return error_response(message_id, -32602, f"unknown tool: {name}")
        arguments = params.get("arguments")
        if not isinstance(arguments, dict):
            arguments = {}
        try:
            result = DISPATCH[name](arguments)
        except Exception as error:  # never let one tool kill the server
            result = tool_error(f"{name}: {type(error).__name__}: {error}")
        return response(message_id, result)
    return error_response(message_id, -32601, f"unknown method: {method}")


def main() -> int:
    for line in sys.stdin:
        stripped = line.strip()
        if not stripped:
            continue
        try:
            message = json.loads(stripped)
        except json.JSONDecodeError as error:
            reply = error_response(None, -32700, f"parse error: {error}")
        else:
            if not isinstance(message, dict):
                reply = error_response(None, -32600, "invalid request")
            else:
                reply = handle(message)
        if reply is not None:
            sys.stdout.write(json.dumps(reply) + "\n")
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
