#!/bin/sh
# Lance Godot 4.8 (image du serveur) dans ce dossier, sans abîmer les droits des fichiers, sur 4 cœurs au plus.
# Exemple : sh outils/godot.sh --headless -s tests/simulation.gd
cd "$(dirname "$0")/.." && exec docker run --rm --init --cpus 4 --user "$(id -u):$(id -g)" -e HOME=/tmp \
	-v "$PWD":/projet -w /projet ceep3/godot:4.8 "$@"
