FROM ubuntu:24.04 AS build

ARG GODOT_VERSION=4.7.1-stable

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl unzip python3 libfontconfig1 \
    && curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
    && unzip -q /tmp/godot.zip -d /opt \
    && mv "/opt/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && rm /tmp/godot.zip

COPY tools/fetch_template.py /tmp/fetch_template.py
RUN dir="/root/.local/share/godot/export_templates/$(echo ${GODOT_VERSION} | tr - .)" \
    && mkdir -p "$dir" \
    && python3 /tmp/fetch_template.py "${GODOT_VERSION}" linux_release.x86_64 "$dir/linux_release.x86_64"

COPY game /game
RUN godot --headless --path /game --import \
    && mkdir -p /server \
    && godot --headless --path /game --export-release Server /server/u237_server.x86_64 \
    && test -f /server/u237_server.pck

FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /server /server

ENV PORT=8910
EXPOSE 8910
CMD ["sh", "-c", "exec /server/u237_server.x86_64 --headless --audio-driver Dummy -- --net=server --port=${PORT}"]
