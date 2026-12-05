# syntax=docker/dockerfile:1

FROM cm2network/steamcmd:steam-bookworm

# Environment Variables
ENV server_name="servertest"
ENV update_server_files="true"
ENV GAME_BRANCH=""
ENV ADMIN_PASSWORD=""
ENV VALIDATE_FILES="true"

# Document Ports

# Dedicated Server Ports
EXPOSE 16261/udp
EXPOSE 16262/udp

COPY entrypoint.sh /entrypoint.sh

WORKDIR /home/steam/server-files

USER root

RUN chown steam:steam /entrypoint.sh
RUN chmod 700 /entrypoint.sh
RUN rm -rf /var/lib/apt/lists/*

# Set final user here.
USER steam

ENTRYPOINT [ "/entrypoint.sh" ]
