#!/bin/sh
# Talks to a running Thews with the official MCP Python SDK, over HTTP and over `thews mcp`.
# usage: THEWS_DATA=DIR tests/mcp-client.sh   (the data folder of the running server, .local by default)
# MCP_VERSION picks another release of the SDK. The script makes a connection and an app called mcp-check, and deletes both at the end. Needs uv, which downloads the SDK.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
thews="${THEWS_BIN:-$root/bin/thews}"
data="${THEWS_DATA:-$root/.local}"
export THEWS_DATA="$data" THEWS_ROOT="$root"
command -v uvx >/dev/null || { echo "This needs uv: https://docs.astral.sh/uv" >&2; exit 1; }
[ -f "$data/server.json" ] || { echo "No server is running on $data. Start one with: Thews serve" >&2; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mcp-client.XXXXXX")
made=""
clean() {
  [ -z "$made" ] || curl -s -o /dev/null -K "$tmp/owner" -X DELETE "$url/api/apps/mcp-check" || :
  [ ! -f "$tmp/id" ] || curl -s -o /dev/null -K "$tmp/owner" -X DELETE "$url/api/connections/$(cat "$tmp/id")" || :
  rm -rf "$tmp"
}
trap clean EXIT
trap 'exit 130' INT TERM
umask 077
field() { sed -n "s/.*\"$1\":\"\([^\"]*\)\".*/\1/p" "$2"; }
url=$(field address "$data/server.json")
# Tokens go through files, so they don't show in the process list.
printf 'header = "Authorization: Bearer %s"\nheader = "Content-Type: application/json"\n' "$(field token "$data/server.json")" > "$tmp/owner"
curl -sf -K "$tmp/owner" -X POST -d '{"name":"mcp-client.sh","approvals":"browser"}' "$url/api/connections" > "$tmp/connection"
field token "$tmp/connection" > "$tmp/token"
sed -n 's/.*"connection":{"id":"\([^"]*\)".*/\1/p' "$tmp/connection" > "$tmp/id"
python3 -I - "$root/tests/apps/notes" > "$tmp/app.json" <<'PY'
import json, sys
files = [{"path": f, "text": open(f"{sys.argv[1]}/{f}").read()} for f in ("app.blood", "page.blood")]
print(json.dumps({"slug": "mcp-check", "files": files}))
PY
curl -sf -o /dev/null -K "$tmp/owner" -X POST -d "@$tmp/app.json" "$url/api/apps"
made=yes
curl -sf -K "$tmp/owner" -X POST -d '{}' "$url/api/apps/mcp-check/deploy" | grep -q '"ok":true'
# Writing asks, so that there's something to approve.
curl -sf -o /dev/null -K "$tmp/owner" -X PATCH -d '{"policy":"writes"}' "$url/api/apps/mcp-check"

cat > "$tmp/client.py" <<'PY'
import asyncio, json, os, subprocess, sys
from mcp import Client, StdioServerParameters, types
from mcp.client.streamable_http import create_mcp_http_client, streamable_http_client

tmp, url, exe, data, root = sys.argv[1:]
token = open(f"{tmp}/token").read().strip()

def approve(request):
    # The person's part. The agent's own token can't do this.
    subprocess.run(["curl", "-sf", "-o", "/dev/null", "-K", f"{tmp}/owner", "-X", "POST", "-d", '{"answer":"approve"}', f"{url}/api/approvals/{request}"], check=True)

def switch(approvals):
    # Where this connection's calls get their approval. It counts at once, for the same token.
    body = json.dumps({"name": "mcp-client.sh", "approvals": approvals, "manage": True})
    subprocess.run(["curl", "-sf", "-o", "/dev/null", "-K", f"{tmp}/owner", "-X", "PUT", "-d", body, f"{url}/api/connections/{open(f'{tmp}/id').read().strip()}"], check=True)

async def prompted(name, server, mode):
    seen = []
    async def answer(context, params):
        seen.append(params.message)
        return types.ElicitResult(action="accept", content={})
    async with Client(server, mode=mode, elicitation_callback=answer) as s:
        r = await s.call_tool("call", {"calls": {"path": "mcp-check.add", "input": {"title": f"asked {name}"}}})
        assert r.structured_content["status"] == "done" and len(seen) == 1 and f"asked {name}" in seen[0], (seen, r)
        print(f"pass  {name}  asked in the client's own prompt")

async def walk(name, server, mode):
    async with Client(server, mode=mode) as s:
        assert s.server_info.name == "thews" and s.instructions
        tools = [t.name for t in (await s.list_tools()).tools]
        assert {"skills", "search", "describe", "call", "execute", "resume"} <= set(tools), tools
        assert (await s.list_resources()).resources

        async def ask(tool, failed=False, **args):
            r = await s.call_tool(tool, args)
            assert bool(r.is_error) == failed, r
            return r.content[0].text

        assert "code-mode" in await ask("skills")
        assert "mcp-check.add" in await ask("search", query="save a note")
        assert json.loads(await ask("describe", paths=["mcp-check.add"]))["items"][0]["effect"] == "write"
        before = len(json.loads(await ask("call", calls={"path": "mcp-check.find"}))["value"])
        held = json.loads(await ask("call", calls={"path": "mcp-check.add", "input": {"title": name}}))
        assert held["status"] == "approval-required", held
        approve(held["request"]["id"])
        done = json.loads(await ask("resume", run=held["run"]))
        assert done["status"] == "done" and done["value"]["title"] == name, done
        count = json.loads(await ask("execute", code='sdk.json(sdk.call("mcp-check.find", sdk.obj())?.items().len())'))
        assert count["value"] == before + 1, count
        assert "not_found" in await ask("call", failed=True, calls={"path": "mcp-check.nothing"})
        print(f"pass  {name}  protocol {s.protocol_version}, tools {', '.join(tools)}")

async def main():
    env = {**os.environ, "THEWS_TOKEN": token, "THEWS_ROOT": root}
    # auto asks for the current revision first, and legacy starts with initialize.
    for step, approvals in [(walk, "browser"), (prompted, "native")]:
        switch(approvals)
        for mode in ["auto", "legacy"]:
            async with create_mcp_http_client(headers={"Authorization": f"Bearer {token}"}) as http:
                await step(f"http {mode}", streamable_http_client(f"{url}/mcp", http_client=http), mode)
            await step(f"stdio {mode}", StdioServerParameters(command=exe, args=["mcp", "--data", data], env=env), mode)

asyncio.run(main())
PY
uvx --quiet --from "mcp==${MCP_VERSION:-2.3.0}" python "$tmp/client.py" "$tmp" "$url" "$thews" "$data" "$root"
