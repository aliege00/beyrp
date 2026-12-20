"""Probe the godot-mcp server over stdio JSON-RPC (no MCP client needed).

Usage: python3 tools/mcp_probe.py /path/to/project
"""

import json
import os
import subprocess
import sys
import time

PROJECT = os.path.abspath(sys.argv[1])
GODOT = os.environ["GODOT_PATH"]

proc = subprocess.Popen(
    ["npx", "-y", "@coding-solo/godot-mcp@0.1.1"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    text=True,
    bufsize=1,
    env={**os.environ, "GODOT_PATH": GODOT},
)


def send(msg):
    proc.stdin.write(json.dumps(msg) + "\n")
    proc.stdin.flush()


def wait_for(request_id, timeout=90):
    start = time.time()
    while time.time() - start < timeout:
        line = proc.stdout.readline()
        if not line:
            return {"error": {"message": "server closed"}}
        line = line.strip()
        if not line.startswith("{"):
            print("LOG:", line[:300])
            continue
        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            print("RAW:", line[:300])
            continue
        if msg.get("id") == request_id:
            return msg
    return {"error": {"message": "timeout"}}


send(
    {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "probe", "version": "1"},
        },
    }
)
init = wait_for(1)
print("INIT:", json.dumps(init.get("result", init))[:200])
send({"jsonrpc": "2.0", "method": "notifications/initialized"})

send({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
tools = wait_for(2)["result"]["tools"]
print("TOOLS:", len(tools))
for tool in tools:
    print(" -", tool["name"], list(tool["inputSchema"].get("properties", {})))


def call(call_id, name, arguments):
    send(
        {
            "jsonrpc": "2.0",
            "id": call_id,
            "method": "tools/call",
            "params": {"name": name, "arguments": arguments},
        }
    )
    reply = wait_for(call_id)
    text = json.dumps(reply)[:600]
    print(f"CALL {name}:", text)
    return reply


call(10, "get_godot_version", {})
call(
    11,
    "create_scene",
    {"projectPath": PROJECT, "scenePath": "res://scenes/mcp_test.tscn", "rootNodeType": "Node3D"},
)
call(
    12,
    "add_node",
    {
        "projectPath": PROJECT,
        "scenePath": "res://scenes/mcp_test.tscn",
        "nodeType": "Node3D",
        "nodeName": "McpChild",
        "parentNodePath": ".",
    },
)
call(13, "run_project", {"projectPath": PROJECT, "scene": "res://scenes/mcp_test.tscn"})
time.sleep(4)
call(14, "get_debug_output", {})
call(15, "stop_project", {})
proc.terminate()
