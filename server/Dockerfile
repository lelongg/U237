FROM ubuntu:24.04

ARG GODOT_VERSION=4.7.1-stable

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
    && curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
    && unzip -q /tmp/godot.zip -d /opt \
    && mv "/opt/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && rm /tmp/godot.zip \
    && apt-get purge -y curl unzip && apt-get autoremove -y && rm -rf /var/lib/apt/lists/*

COPY game /game
RUN godot --headless --path /game --import

ENV PORT=8910
EXPOSE 8910
CMD ["sh", "-c", "exec godot --headless --path /game --audio-driver Dummy -- --net=server --port=${PORT}"]
