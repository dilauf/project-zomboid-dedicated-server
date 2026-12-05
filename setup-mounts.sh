#!/bin/bash

# Create the bind-mount directories and give them to the container's
# "steam" user (uid 1000). Run ONCE before the first `docker compose up -d` —
# otherwise Docker creates them as root and SteamCMD cannot write to them.

set -e
cd "$(dirname "$0")"

for dir in server-data server-files; do
  if [[ ! -d "$dir" ]]; then
    mkdir "$dir"
    echo ">>> Created ./$dir"
  else
    echo ">>> ./$dir already exists"
  fi
  chown 1000:1000 "$dir"
done

echo ">>> Mount dirs ready. Start with: docker compose up -d --build"
