#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="${1:?Pass the pinned Keiyoushi extensions-source checkout path}"
PIN="845bdcac2c4627204cdb13372eeed2b4b30a2386"
MODULE="$UPSTREAM/src/all/onepiecefans"
BUILD="$ROOT/Runtime/KeiyoushiApiProbe/build"
HOST="$BUILD/host-classes"
PROBE="$ROOT/Runtime/KeiyoushiApiProbe"
API_CLASSES="$PROBE/target/classes"

if [[ "$(git -C "$UPSTREAM" rev-parse HEAD)" != "$PIN" ]]; then
  echo "Keiyoushi checkout is not the pinned revision $PIN" >&2
  exit 2
fi

if [[ ! -d "$MODULE" ]]; then
  echo "The pinned checkout does not include src/all/onepiecefans." >&2
  exit 3
fi

# Build the real upstream extension module, not a hand-written approximation.
# Release JARs are ProGuard-obfuscated, so the Java test validates the generated
# entry point and metadata rather than expecting the original Kotlin class path.
cd "$UPSTREAM"
./gradlew --no-daemon :src:all:onepiecefans:assembleRelease

JAR="$(find "$MODULE/build/outputs/jar/release" -maxdepth 1 -type f -name '*.jar' -print -quit)"
SOURCE_INFO="$MODULE/build/keiyoushi-source-info.json"
if [[ -z "$JAR" || ! -f "$SOURCE_INFO" ]]; then
  echo "The One Piece Fans build did not produce its signed JAR and source metadata." >&2
  find "$MODULE/build/outputs" -type f -print | sort >&2 || true
  exit 4
fi

DEPS="$(cat "$BUILD/dependencies.txt")"
"$JAVA_HOME/bin/java" -cp "$HOST:$API_CLASSES:$DEPS" \
  app.mangadownloader.runtime.OnePieceFansJarIntegrationTest "$JAR" "$SOURCE_INFO"

echo "Built and inspected the actual One Piece Fans JAR: $JAR"
