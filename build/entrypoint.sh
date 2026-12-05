#!/bin/bash

SERVER_EXECUTABLE="/home/steam/server-files/start-server.sh"
STEAMCMD="/home/steam/steamcmd/steamcmd.sh"
CONSOLE_FIFO="/tmp/pz-console"

export PATH=$PATH:/usr/games

# (Re)generate the SteamCMD script at runtime so the game branch is
# configurable without rebuilding the image.
# Default (GAME_BRANCH empty) = official latest stable build.
cat > /home/steam/update_zomboid.txt <<'EOL'
// Install or Update Zomboid
//
@ShutdownOnFailedCommand 1 //set to 0 if updating multiple servers at once
@NoPromptForPassword 1
//
force_install_dir /home/steam/server-files
login anonymous
app_update 380870 validate
quit
EOL

if [[ -n "${GAME_BRANCH}" ]]; then
  sed -i "s|app_update 380870 validate|app_update 380870 -beta ${GAME_BRANCH} validate|" /home/steam/update_zomboid.txt
  echo ">>> Pinned to game branch: ${GAME_BRANCH}"
fi

# Download or update server files if missing or requested.
if [[ ! -f $SERVER_EXECUTABLE || "$update_server_files" = "true" ]]; then
  echo ">>> Downloading/updating server files (SteamCMD)..."
  bash $STEAMCMD +runscript /home/steam/update_zomboid.txt
fi

# Console pipe: lets us push "save" + "quit" into the server console on
# shutdown so the world is always saved before the container stops.
rm -f $CONSOLE_FIFO
mkfifo $CONSOLE_FIFO
exec 3<>$CONSOLE_FIFO

# Forward anything typed via `docker attach` into the server console.
( while IFS= read -r line; do printf '%s\n' "$line" >&3; done ) &
FWD_PID=$!

echo ">>> Starting Project Zomboid server \"${server_name}\"..."
bash $SERVER_EXECUTABLE -servername "$server_name" < $CONSOLE_FIFO &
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
