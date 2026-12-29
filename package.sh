#!/usr/bin/env bash
# Package only the intended deliverables. Keep local caches and personal files out.
set -euo pipefail
cd "$(dirname "$0")"
version=$(sed -n 's,^config/version="\([0-9.]*\)"$,\1,p' game/project.godot)
test -n "$version"
name="Saltwake-$version"
mkdir -p packages
python3 bench/check-assets.py --export
cmp game/credits.txt dist/credits.txt
cmp native-launch.sh dist/Play.sh
cmp PLAY.txt dist/PLAY.txt
test -x dist/Saltwake.x86_64 && test -s dist/Saltwake.pck
release=(Play.sh Saltwake.x86_64 Saltwake.pck PLAY.txt credits.txt Text.LICENSE.txt Titling.LICENSE.txt ENGINE_LICENSE.txt ENGINE_COPYRIGHT.txt)
export LC_ALL=C.UTF-8
folder="$name-Linux-x86_64"
# Lengthy compression is unnecessary on precompressed textures.
tar --sort=name --owner=0 --group=0 --transform="s,^,$folder/," -C dist -cf - "${release[@]}" | gzip -n -3 >"packages/$folder.tar.gz.part"
tar -tzf "packages/$folder.tar.gz.part" >/dev/null
mv "packages/$folder.tar.gz.part" "packages/$folder.tar.gz"
if [[ ${1:-} != --play-only ]]; then
    sources=(.gitignore README.md PLAY.txt PRODUCTION.md BUILD_PROMPT.md index.html Saltwake.pdf
        mission.json assets.csv native-launch.sh build.sh package.sh game art bench)
    [[ -d qa ]] && sources+=(qa)
    tar --sort=name --owner=0 --group=0 --transform="s,^,$name/," --exclude=.godot --exclude=__pycache__ \
        --exclude=art/source --exclude='*.blend1' --exclude='*.log' --exclude='*.part' \
        -cf - "${sources[@]}" | gzip -n -3 >"packages/$name-source.tar.gz.part"
    tar -tzf "packages/$name-source.tar.gz.part" >/dev/null
    mv "packages/$name-source.tar.gz.part" "packages/$name-source.tar.gz"
fi
cd packages
sha256sum Saltwake-*.tar.gz > SHA256SUMS
sha256sum --check SHA256SUMS
