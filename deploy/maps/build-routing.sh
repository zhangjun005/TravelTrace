#!/bin/sh
set -eu

work=$(mktemp -d)

valhalla_build_config \
  --mjolnir-tile-dir "$work/tiles" \
  --mjolnir-tile-extract "$work/valhalla_tiles.tar" \
  --mjolnir-concurrency 4 > "$work/build.json"
valhalla_build_tiles -c "$work/build.json" /source/hubei.osm.pbf
valhalla_build_extract -c "$work/build.json"

valhalla_build_config \
  --mjolnir-tile-dir '' \
  --mjolnir-tile-extract /routing/valhalla_tiles.tar \
  --mjolnir-traffic-extract '' > "$work/valhalla.json"

test -s "$work/valhalla_tiles.tar"
cp "$work/valhalla_tiles.tar" /routing/valhalla_tiles.tar.new
cp "$work/valhalla.json" /routing/valhalla.json.new
mv -f /routing/valhalla_tiles.tar.new /routing/valhalla_tiles.tar
mv -f /routing/valhalla.json.new /routing/valhalla.json
