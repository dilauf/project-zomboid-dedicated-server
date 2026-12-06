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

> **Why `setup-mounts.sh`?** The container uses bind mounts (`./server-files`, `./game-data`). If Docker creates those directories itself they end up owned by root and SteamCMD can't write to them. The script creates them owned by the container's `steam` user (uid 1000). Only needs to run once per clone.

### Stopping / restarting

```bash
docker compose stop      # saves the world, then stops (graceful)
docker compose start     # starts it again
docker compose down      # stops and removes the container (world data is kept in ./game-data)
```

`docker compose stop` sends the server a **save** command and waits for it to shut down cleanly, so you never lose progress on a world. The container also restarts automatically on crash / host reboot (`restart: unless-stopped`).

## Configuration

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `server_name` | `servertest` | Name of the server. Controls the ini file name (e.g. `servertest.ini`) and the name players see in the server list. |
| `update_server_files` | `true` | Check for + install game updates via SteamCMD every time the container starts. Set to `false` to skip the check for faster restarts. |
| `GAME_BRANCH` | *(empty)* | Empty = official latest **stable** build. Set a Steam beta branch name here (e.g. `prerelease`) only if you deliberately want a test build. |
| `ADMIN_PASSWORD` | *(empty)* | Sets the first-boot **admin** account password automatically (skips the interactive console prompt). Only applies on the very first boot when the admin user doesn't exist yet; once created it's ignored. **Required for detached boots**: without it, the first-boot prompt reads an empty stdin and the server exits — if you leave it empty, attach to the console and answer the prompt. |
| `VALIDATE_FILES` | `true` | SteamCMD's slow full-file verification pass on update. Set `false` to skip the ~7 GB file check while still checking for updates — much faster boots when testing. |

### Server settings (sandbox, admin password, players, etc.)

Game settings are stored in `./game-data/Zomboid/Server/<server_name>.ini`. Edit that file, then restart the container:

```bash
nano game-data/Zomboid/Server/servertest.ini   # change whatever you like
docker compose restart
```

Important keys inside it: `Password` (join password for players), `AdminPassword` (in-game admin access), `MaxPlayers`, `SaveWorldEveryMinutes` (auto-save frequency, default 30 — lower it to 10 if you want tighter crash protection). Note: a clean stop (`docker compose stop`) always saves the world, so the auto-save interval only matters when the container is killed/crashes.

### Server console

```bash
docker attach project-zomboid
```

Type commands like `save`, `players`, `teleport <to> <who>` etc. Detach with `Ctrl+P Ctrl+Q`. On the very first boot, if `ADMIN_PASSWORD` isn't set, the server asks for a new admin password right here in the console (enter it, then confirm it) — if it's set, the prompt is skipped. Do **not** use `Ctrl+C` to stop — that's handled gracefully by the container (it saves and quits), but the clean way is `docker compose stop`.

## Migrating an existing world (saves, characters & mods)

Bring an existing world (co-op host or another server) into this container — world files, mods, characters and settings all move together:

1. **From the machine that has the world** (do this when the world is NOT being played — clean save), all under the game's user folder (`C:/Users/<user>/Zomboid` on the old host):
   - the save folder: `Saves/Multiplayer/<worldname>/` **plus its `<worldname>_player/` overlay** (co-op/server worlds) — solo worlds live under `Saves/Single/` or `Saves/Sandbox/`
   - the server config: `Server/<worldname>.ini` and `<worldname>_SandboxVars.lua` if they exist — this ini already contains your mod list, sandbox settings and server options
   - manual mods: `mods/`
   - workshop mod files: the item folders (named by numeric workshop ID). On a Steam install they live in `Steam/steamapps/workshop/content/108600/`; if already server-side they're under `Zomboid/Workshop/Content/`
2. Zip everything keeping that structure, copy to the server, and extract into `game-data/Zomboid/` while the container is **stopped** — you want e.g. `game-data/Zomboid/Saves/Multiplayer/<worldname>/`.
3. **Set `server_name=<worldname>` in docker-compose.yaml — it must EXACTLY match the save folder name** (the server loads only that folder; no renaming tricks). `game-data/Zomboid` maps to the game's user folder, so everything lands where the server looks.
4. **Mods** — after the first boot, check `game-data/Zomboid/Server/<worldname>.ini` has the same two lines as the old ini:
   - `WorkshopItems=` = semicolon-separated Steam Workshop IDs (the download list)
   - `Mods=` = semicolon-separated internal mod IDs (the load order)
   Easiest and safest: copy those two lines **verbatim** from the old ini into the new one — don't reformat, the game writes them in its own style per version. When writing them by hand on Build 42, prefix each internal ID with `\` (e.g. `Mods=\CommonSense;...`); internal IDs come from each mod's `mod.info` `id=` field, workshop IDs are the numbers in the workshop URL. If a mod is missing, the server refuses to start the world and logs the exact required list — add them and restart.
5. `docker compose up -d` — everyone joins with their existing account (see below) and characters resume where they left off.

**Workshop downloads note:** the PZ server downloads missing workshop items itself at boot (its own downloader works with the anonymous login — only SteamCMD can't). The mod FILES in the pack are a speed-up, not a requirement: the server self-heals incomplete folders on the next boot. If a boot hangs on a tile/property error (e.g. `Property Name not found`), a restart after the download completes usually clears it.

## Accounts & access (Build 42)

Since Build 42, dedicated-server players use **in-server accounts (username + password)** — not Steam identities:

- **Open vs whitelist**: `Open=true` (default) — anyone who can reach the server creates their own account at the login screen (any username/password they choose). `Open=false` turns it into a whitelist: only accounts an admin creates can log in.
- **Admin account**: the very first boot creates the `admin` account with the password from `ADMIN_PASSWORD` (or the console prompt if unset). Log in as `admin` with that password; manage everything from the in-game admin panel or the server console.
- **Console commands** (via `docker attach project-zomboid`, or in-game admin):
  - `adduser "name" "password"` — create an account (whitelist servers)
  - `setpassword "name" "newpassword"` — reset a password
  - `kickuser "name"`, `banuser "name" -r "reason"`, `unbanuser "name"`, `banid <SteamID>`, `unbanid <SteamID>`
- **Characters in a migrated world are tied to the server account, not the Steam account**: the same username that played before resumes the same character (skills, base, everything) — from any machine. That's how your old bodies survive the move. (Build 41-era saves keyed characters to Steam IDs; for those, join with the same Steam account instead.)

## Troubleshooting

- **Server exits at startup with a role-related null pointer** (e.g. `Roles.getDefaultForAdmin()` is null) after a previous crashed first boot: the account database is corrupt. Stop the container and delete it — it's recreated fresh on next boot: `rm -rf game-data/Zomboid/db` (accounts only; world data untouched).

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
  - `./game-data` — persistent game data: configs, saves, mods, logs
- Server files download on first run, not at image build time, so a game update never requires rebuilding the image.

## Server Details

Information on how the server is built inside this image as well as how to configure, manage, and operate the server: [Project Zomboid Wiki — Dedicated Server](https://pzwiki.net/wiki/Dedicated_server)
