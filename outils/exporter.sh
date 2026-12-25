#!/bin/sh
# Exporte la version web, le .exe Windows et la version Linux dans build/web, comme le fait le Dockerfile, sur 4 cœurs au plus.
# Les modèles d'export de l'image sont rangés chez root : on travaille sur une copie, puis on rend les fichiers.
cd "$(dirname "$0")/.." && mkdir -p build/web && exec docker run --rm --init --cpus 4 \
	-v "$PWD":/source:ro -v "$PWD/build/web":/sortie ceep3/godot:4.8 sh -c '
	mkdir -p /projet && cp -r /source/. /projet/ && cd /projet && rm -rf build .godot &&
	(godot --headless --import >/dev/null 2>&1 || true) &&
	godot --headless --export-release "Web" /sortie/index.html &&
	godot --headless --export-release "Windows Desktop" /sortie/GrotteAuxMarees.exe &&
	godot --headless --export-release "Linux" /sortie/GrotteAuxMarees.x86_64 &&
	chown -R '"$(id -u):$(id -g)"' /sortie'
