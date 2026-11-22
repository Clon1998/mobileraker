#!/usr/bin/env python3
"""Composes the store images in Shotsmith over its MCP server and exports them.

    shotsmith_export.py <shotsmith binary> <project folder> [--targets a,b] [--preview out_dir]

Shotsmith must be running with "AI access (MCP)" turned on (tool/store_images.sh starts it). Writes
<project>/export/<target>/en/<target>_NN_<page>.png. With --preview it only renders one PNG per target (all pages side
by side) into out_dir instead of exporting, to check the layout quickly.
"""

import argparse
import base64
import json
import subprocess
import sys
import time


class Mcp:
    def __init__(self, binary: str):
        self.proc = subprocess.Popen([binary, "--mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.next_id = 0
        self.request("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                    "clientInfo": {"name": "store_images", "version": "1"}})
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    def send(self, msg):
        assert self.proc.stdin
        self.proc.stdin.write(json.dumps(msg) + "\n")
        self.proc.stdin.flush()

    def request(self, method, params):
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": self.next_id, "method": method, "params": params})
        assert self.proc.stdout
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise SystemExit("Shotsmith's MCP server closed the connection")
            msg = json.loads(line)
            if msg.get("id") == self.next_id:
                if "error" in msg:
                    raise SystemExit(f"{method}: {msg['error']}")
                return msg["result"]

    def tool(self, name, args=None):
        result = self.request("tools/call", {"name": name, "arguments": args or {}})
        texts = [c["text"] for c in result.get("content", []) if c["type"] == "text"]
        images = [c["data"] for c in result.get("content", []) if c["type"] == "image"]
        if result.get("isError"):
            raise ToolError("\n".join(texts))
        return texts, images


class ToolError(Exception):
    pass


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("binary")
    parser.add_argument("project")
    parser.add_argument("--targets", default="")
    parser.add_argument("--preview", default="")
    args = parser.parse_args()

    mcp = Mcp(args.binary)
    # The app may still be starting, or AI access may still be off.
    for attempt in range(60):
        try:
            mcp.tool("open_project", {"path": args.project})
            break
        except ToolError as error:
            message = str(error)
            if "AI access is off" in message:
                if attempt == 0:
                    print('[store_images] turn on "AI access (MCP)" in Shotsmith\'s inspector, waiting...', flush=True)
            elif "unsaved" in message.lower():
                raise SystemExit(f"Shotsmith has unsaved changes, save or discard them first: {message}")
            elif attempt > 5:
                raise SystemExit(message)
            time.sleep(2)
    else:
        raise SystemExit("Shotsmith did not accept the project")

    texts, _ = mcp.tool("get_project")
    project = json.loads(texts[0])["project"]
    targets = [t for t in args.targets.split(",") if t] or [t["id"] for t in project["targets"]]

    if args.preview:
        for target in targets:
            texts, images = mcp.tool("render_preview", {"target": target, "maxSize": 2000})
            path = f"{args.preview}/{target}.png"
            with open(path, "wb") as f:
                f.write(base64.b64decode(images[0]))
            print(f"[store_images] preview {path}")
            for t in texts:
                if "Warnings" in t:
                    print(t)
        return

    texts, _ = mcp.tool("export", {"targets": targets, "locales": [project["defaultLocale"]]})
    result = json.loads(texts[0])
    print(f"[store_images] wrote {result['written']} images to {result['folder']}")
    for warning in result.get("warnings", []):
        print(f"[store_images] warning: {warning}")


if __name__ == "__main__":
    sys.exit(main())
