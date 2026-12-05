# Project Zomboid Dedicated Server

A Project Zomboid dedicated server container based on SteamCMD's Debian Bookworm image. Runs and updates the **latest stable** Project Zomboid build (Build 42) automatically.

Setup details from the [Project Zomboid Wiki](https://pzwiki.net/wiki/Dedicated_server).

## Requirements

- Docker with Docker Compose (`docker compose`) on Linux
- ~3–4 GB free disk space (game install lives in `./server-files`)
- Ports **16261/udp** and **16262/udp** open on the host + forwarded on your router if players join from outside your network

## Setup

```bash
# 1. Clone the repo
git clone https://github.com/dilauf/Project-Zomboid-Dedicated-Server.git
cd Project-Zomboid-Dedicated-Server

# 2. Prepare the mount directories (run ONCE — see note below)
./setup-mounts.sh

# 3. Build and start
docker compose up -d --build
```

First start downloads the server files via SteamCMD (~1–2 GB), then launches the server. Watch it boot with:

```bash
docker compose logs -f
```

You'll know it's ready when you see `SERVER STARTED` / `Dedicated server started` in the logs (usually 1–3 minutes after the download finishes).

> **Why `setup-mounts.sh`?** The container uses bind mounts (`./server-files`, `./server-data`). If Docker creates those directories itself they end up owned by root and SteamCMD can't write to them. The script creates them owned by the container's `steam` user (uid 1000). Only needs to run once per clone.

### Stopping / restarting

```bash
docker compose stop      # saves the world, then stops (graceful)
docker compose start     # starts it again
docker compose down      # stops and removes the container (world data is kept in ./server-data)
```

`docker compose stop` sends the server a **save** command and waits for it to shut down cleanly, so you never lose progress on a world. The container also restarts automatically on crash / host reboot (`restart: unless-stopped`).

## Configuration

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `server_name` | `servertest` | Name of the server. Controls the ini file name (e.g. `servertest.ini`) and the name players see in the server list. |
| `update_server_files` | `true` | Check for + install game updates via SteamCMD every time the container starts. Set to `false` to skip the check for faster restarts. |
| `GAME_BRANCH` | *(empty)* | Empty = official latest **stable** build. Set a Steam beta branch name here (e.g. `prerelease`) only if you deliberately want a test build. |

### Server settings (sandbox, admin password, players, etc.)

Game settings are stored in `./server-data/Zomboid/Server/<server_name>.ini`. Edit that file, then restart the container:

```bash
nano server-data/Zomboid/Server/servertest.ini   # change whatever you like
docker compose restart
```

Important keys inside it: `Password` (join password for players), `AdminPassword` (in-game admin access), `MaxPlayers`, `SaveWorldEveryMinutes` (auto-save frequency, default 30).

### Server console

```bash
docker attach project-zomboid-dedicated-server
```

Type commands like `save`, `players`, `teleport <to> <who>` etc. Detach with `Ctrl+P Ctrl+Q` (do **not** use `Ctrl+C` — that kills the server without saving; use `docker compose stop` instead).

## Updating the game

With `update_server_files=true` (default), every container start automatically checks Steam for the latest stable build and updates if needed:

```bash
docker compose restart   # checks & installs updates, then starts the server
```

Players must be on the same game version to join — keeping the server on `latest stable` keeps everyone compatible.

## Docker Image Details

- Image uses SteamCMD's Debian Bookworm as its base image (`cm2network/steamcmd:steam-bookworm`).
- Two bind mounts:
  - `./server-files` — the Project Zomboid installation folder (managed by SteamCMD)
  - `./server-data` — persistent game data: configs, saves, mods, logs
- Server files download on first run, not at image build time, so a game update never requires rebuilding the image.

## Server Details

Information on how the server is built inside this image as well as how to configure, manage, and operate the server: [Project Zomboid Wiki — Dedicated Server](https://pzwiki.net/wiki/Dedicated_server)
