#!/bin/bash

SERVER_EXECUTABLE="/home/steam/server-files/start-server.sh"
STEAMCMD="/home/steam/steamcmd/steamcmd.sh"
CONSOLE_FIFO="/tmp/pz-console"

export PATH=$PATH:/usr/games

# (Re)generate the SteamCMD script at runtime so branch + validation are
# configurable without rebuilding the image.
# Default (GAME_BRANCH empty) = official latest stable build.
# VALIDATE_FILES=false skips the slow full-file verification pass.
APP_UPDATE="app_update 380870"
if [[ -n "${GAME_BRANCH}" ]]; then
  APP_UPDATE="${APP_UPDATE} -beta ${GAME_BRANCH}"
  echo ">>> Pinned to game branch: ${GAME_BRANCH}"
fi
if [[ "${VALIDATE_FILES:-true}" = "true" ]]; then
  APP_UPDATE="${APP_UPDATE} validate"
else
  echo ">>> VALIDATE_FILES=false - skipping the full file verification pass."
fi
cat > /home/steam/update_zomboid.txt <<EOL
// Install or Update Zomboid
//
@ShutdownOnFailedCommand 1 //set to 0 if updating multiple servers at once
@NoPromptForPassword 1
//
force_install_dir /home/steam/server-files
login anonymous
${APP_UPDATE}
quit
EOL

# Download or update server files if missing or requested.
if [[ ! -f $SERVER_EXECUTABLE || "$update_server_files" = "true" ]]; then
  echo ">>> Downloading/updating server files (SteamCMD)..."
  bash $STEAMCMD +runscript /home/steam/update_zomboid.txt
fi

# Server arguments. ADMIN_PASSWORD (when set) creates the first-boot admin
# account non-interactively, bypassing the console password prompt.
SERVER_ARGS=(-servername "$server_name")
if [[ -n "${ADMIN_PASSWORD:-}" ]]; then
  SERVER_ARGS+=(-adminpassword "$ADMIN_PASSWORD")
  echo ">>> Using ADMIN_PASSWORD to create the admin account on first boot."
fi

# Console channel for graceful shutdown, TTY-first:
#   - The container runs with a TTY (tty: true), so the server keeps the TTY
#     as its stdin and `docker attach` input reaches it DIRECTLY (including
#     interactive prompts like the first-boot admin password). We open
#     /dev/tty on fd 3 so the shutdown trap can push "save" + "quit" into
#     the same input queue. No forwarding loop: a second reader would race
#     the server's own console and swallow keystrokes (echo-only lines).
#   - Headless fallback (no /dev/tty): a FIFO is used only for the trap's
#     save/quit; attach-typed console commands are unavailable in this mode.
if [[ -e /dev/tty ]]; then
  exec 3<>/dev/tty
  echo ">>> Starting Project Zomboid server \"${server_name}\"..."
  bash "$SERVER_EXECUTABLE" "${SERVER_ARGS[@]}" &
else
  rm -f $CONSOLE_FIFO
  mkfifo $CONSOLE_FIFO
  exec 3<>$CONSOLE_FIFO
  echo ">>> Starting Project Zomboid server \"${server_name}\" (headless FIFO console)..."
  bash "$SERVER_EXECUTABLE" "${SERVER_ARGS[@]}" < $CONSOLE_FIFO &
fi
SERVER_PID=$!

graceful_shutdown() {
  echo ">>> Stop signal received — saving world and shutting down..."
  printf 'save\n' >&3
  sleep 1
  printf 'quit\n' >&3

  for i in $(seq 1 20); do
    if ! kill -0 $SERVER_PID 2>/dev/null; then
      wait $SERVER_PID 2>/dev/null
      echo ">>> Server exited cleanly."
      exit 0
    fi
    sleep 1
  done

  echo ">>> Server did not exit in time, forcing stop."
  kill $SERVER_PID 2>/dev/null
  wait $SERVER_PID 2>/dev/null
  exit 0
}

trap graceful_shutdown TERM INT

wait $SERVER_PID
