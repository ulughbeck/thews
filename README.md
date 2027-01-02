# Thews

**Agents have brains. Agents have hands. Now let's give them thews.** 💪

*thews* (noun): muscles, strength.

We all have agents now, and they can do (almost) anything, as long as their hands are strong enough.

But you're the one who has to give them access to everything and connect them to everything. Have more than one agent? Do it all over again for each. And every service is different: some have an API, some have an MCP server, and some have nothing but a website.

**So let your agents grow their own thews.**

Thews turns all of that into one thing: the app. Think of each one as a new muscle. An app is a small program that turns your accounts into tools for your agents and pages for you. It can mix several services, store data, run in the background, and ask before it does anything risky. Want it different? Just ask.

- **Missing a capability?** Ask your agent to build it. Any API, GraphQL, CLI, MCP server or plain website, with any account you have. If you can use it, your agent can turn it into an app.
- **Many agents?** Give them all Thews. Connect an account once, build an app once, and every agent has it. One set of muscles for all of them.
- **What about control?** It stays with you. Agents never see your keys. You decide what each one can touch, and what needs your yes.

![The Thews dashboard](docs/dashboard.png)

Thews is written ~~with~~ in [blood](https://blood-lang.org/). Inspired by [Executor](https://executor.sh).

## Install

**macOS (Apple silicon) and Linux**

```sh
curl -fsSL https://github.com/ulughbeck/thews/releases/latest/download/install.sh | sh
```

**Windows 10 and 11**

```powershell
powershell -c "irm https://github.com/ulughbeck/thews/releases/latest/download/install.ps1 | iex"
```

Then open a new terminal and run `thews`. It starts in the background and opens the dashboard in your browser.

| | What it needs |
|---|---|
| macOS | Apple's command line tools, version 27 or later: `xcode-select --install`. With older ones, `brew install llvm` |
| Linux | arm64, or x86-64 with AVX2 (Intel from 2013 on, AMD from 2017 on), such as Debian 13, Ubuntu 24.04 or newer. Older ones need a newer Clang (18 or later on arm64, 16 on x86-64, named in `BLOOD_CC`) and kernel (5.13). Not Alpine. `sudo apt install ca-certificates clang curl libcurl4 tzdata xz-utils` |
| Windows | WSL 2. The installer sets it up, and Thews gets a small Linux of its own there |
| Any | 2 GB of memory and 2 GB of disk |

The download has 160 MB. When Thews starts for the first time, it prepares its compiler and gets a browser for apps (110 to 130 MB). In all it takes about 1 GB.

**Where it is.** Everything is in `~/.thews`: the program in `versions`, and your apps, accounts and history in `data`. The command is a link in `~/.local/bin`. On a Mac, a small file in `~/Library/LaunchAgents` starts Thews when you log in. On Windows all of this is inside the Linux called `Thews`, and the command is in `%LOCALAPPDATA%\Programs\Thews`.

## Use

**Add an app.** The dashboard has a catalog of thousands of services from [integrations.sh](https://integrations.sh), such as Notion, Linear and GitHub.
One click adds one, and then you sign in to your account. An MCP server, an OpenAPI document or a GraphQL address works too.

**Connect an agent.** Paste the prompt from the Connections page to your agent. It adds `http://127.0.0.1:7433/mcp` to its MCP servers, your browser opens, and you choose the apps, accounts and tools that it gets. You can change that at any time.

**Have an app built.** Ask your agent for it. Every app is a Git repository, and each change is a version that you can go back to: `git clone http://127.0.0.1:7433/git/my-app`, with a connection's token as the password. [The guide](apps/thews/skills/app-authoring/sdk.md) explains how apps are written.

**Websites without an API.** Thews has a hidden browser of its own. You sign in once, in the dashboard, and apps and agents use that session. You can
watch them there and take over.

| Command | |
|---|---|
| `thews` | Start it and open the dashboard |
| `thews stop`, `restart`, `status` | The server in the background |
| `thews pair` | Print a link that opens the dashboard in another browser |
| `thews doctor` | Check that everything is there, and say how to fix what isn't |
| `thews upgrade` | Install the newest version. `--rollback` returns to the one before |
| `thews uninstall` | Remove Thews. Your data stays, unless you add `--delete-data` |

## Is it safe?

**On your own computer, an app can do what you can.** It can start programs, read your files and reach any address. So only use apps you trust, and only
let agents build apps if you'd also let them work on this computer.

- **You decide what an agent gets:** which apps, which accounts and which tools. Building apps is a right of its own.
- **You approve what matters.** An app marks the tools that need a yes, and you can ask for more.
- **Agents and apps never see your passwords and keys.** They're encrypted on disk, and Thews adds them to requests, only for the addresses you gave them for.
- **Everything is in the history.** You can stop a run at any time, and a change with an unknown outcome is never repeated by itself.
- **The data folder holds everything**, with the key to your credentials. Treat a copy of it like a password.

## On a server

Install it as above, or use Docker:

```sh
git clone https://github.com/ulughbeck/thews && cd thews
docker compose -f deploy/compose.yaml up -d
docker compose -f deploy/compose.yaml exec thews bin/thews pair    # prints the link to the dashboard
```

[deploy/thews.service](deploy/thews.service) is for systemd without Docker.

Thews listens on its own computer only. To reach it from elsewhere, give it an address with `THEWS_URL`:

- **SSH:** `ssh -L 7433:127.0.0.1:7433 SERVER`, and open http://127.0.0.1:7433. This needs no `THEWS_URL`.
- **Tailscale:** `tailscale serve --bg 7433`, and `THEWS_URL=https://NAME.TAILNET.ts.net`.
- **A public address:** a proxy with a certificate in front, such as Caddy with `thews.example.com { reverse_proxy 127.0.0.1:7433 }`. It must pass on WebSockets and the `Host` header.

With such an address, apps can't start programs or reach private networks until you allow it.

**The browser on Linux** needs the libraries of any Chromium, which `thews doctor` names if they're missing, and its sandbox needs user namespaces.
Docker gets them through [deploy/seccomp.json](deploy/seccomp.json). Ubuntu 23.10 and later need
`sudo sysctl kernel.apparmor_restrict_unprivileged_userns=0`. `THEWS_BROWSER=none` does without a browser.

## Settings

Put them in the file `settings` in the data folder, one `NAME=VALUE` on each line, and run `thews restart`. With `serve` and Docker they are environment variables.

| | |
|---|---|
| `PORT` | 7433 by default. With `serve`, it's `--port` |
| `THEWS_URL` | The address that people use, if it isn't this computer only |
| `THEWS_PROGRAMS` | `on` or `off`: whether apps can start programs. Off by default when others can reach Thews |
| `THEWS_PRIVATE_NETWORK` | `on` or `off`: whether apps can reach this computer and private networks. The same default |
| `THEWS_PRIVATE_ORIGINS` | With that off, the private addresses that apps may still use, separated by commas |
| `THEWS_BROWSER` | `auto` for [Helium](https://helium.computer), a Chromium. `blood` for [Blood Browser](https://github.com/context-dot-dev/blood-browser), which has no video and forgets IndexedDB. `none`, or the path of one |
| `THEWS_BROWSER_SANDBOX` | `off` runs the browser without its sandbox. A hostile website could then read your data |
| `THEWS_BUILDS` | How many apps are built at once. 2 by default, and 1 with less than 8 GB of memory |
| `THEWS_CATALOG` | The address of a catalog of your own, in the form of `https://integrations.sh/api.json` |
| `THEWS_OTLP` | The address of an OpenTelemetry collector for the times of finished runs. `THEWS_OTLP_HEADERS=name=value,…` goes along |

`THEWS_DATA` is another data folder, as `--data` is.

## Develop

This needs git, rsync and Clang: Apple's 17 or later on a Mac, and elsewhere 18 or later on arm64 and 16 on x86-64. Linux also needs the headers of
libcurl: `sudo apt install clang curl git libcurl4-openssl-dev rsync tzdata xz-utils`. The tests use the `openssl` command.

```sh
scripts/setup                # downloads Blood and Wasmtime into .tools, and checks their hashes
scripts/build                # makes bin/thews
bin/thews                    # runs it, with its data in .local
scripts/test                 # everything. Names of packages test only those: scripts/test host notes
scripts/journeys agent       # some of the end-to-end tests
```

| | |
|---|---|
| `src/` | Thews itself. `host` is its core, `dash` the dashboard, `gate` the API and MCP, `engine` the browser, `runner` builds and runs apps |
| `sdk/` | What apps are written with |
| `apps/` | Built-in apps that comes with Thews |
| `tests/` | End-to-end tests, sample apps, and the fake services they use |
| `deploy/`, `scripts/` | Docker and systemd, and setup, build, test and release |

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the idea behind it, the rules that a change must not break, and the known gaps.

**A release:** `scripts/deploy 0.0.2` sets the version, commits it and pushes the tag `v0.0.2`. GitHub then builds and tests Thews for each system and publishes it.
