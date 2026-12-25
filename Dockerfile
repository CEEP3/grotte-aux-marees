# La Grotte aux marées sur le serveur CEEP3 : Godot fabrique la version web, le .exe Windows et la version Linux,
# puis Caddy les sert.
# ceep3/godot:4.8 est l'image locale du serveur (Godot officiel, voir ~/outils/godot/LISEZMOI.md).
FROM ceep3/godot:4.8 AS fabrique
WORKDIR /projet
COPY . .
RUN mkdir -p build/web && \
    sed -n 's/^config\/version="\(.*\)"/{"version":"\1"}/p' project.godot > build/web/version.json && \
    (godot --headless --import >/dev/null 2>&1 || true) && \
    godot --headless --export-release "Web" build/web/index.html && \
    godot --headless --export-release "Windows Desktop" build/web/GrotteAuxMarees.exe && \
    godot --headless --export-release "Linux" build/web/GrotteAuxMarees.x86_64 && \
    test -s build/web/index.wasm && test -s build/web/GrotteAuxMarees.exe && test -s build/web/GrotteAuxMarees.x86_64

FROM caddy:2-alpine
COPY Caddyfile /etc/caddy/Caddyfile
COPY --from=fabrique /projet/build/web /srv
COPY web/ /srv/
EXPOSE 8080
