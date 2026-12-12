#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="${1:?Pass the checkout path of keiyoushi/extensions-source}"
PIN="845bdcac2c4627204cdb13372eeed2b4b30a2386"
PROBE="$ROOT/Runtime/KeiyoushiApiProbe"
BUILD="$PROBE/build"
SRC="$PROBE/src/main/kotlin"
HOST="$BUILD/host-classes"
EXT="$BUILD/extension"
API="$UPSTREAM/stub/src/main/java"

if [[ "$(git -C "$UPSTREAM" rev-parse HEAD)" != "$PIN" ]]; then
  echo "Keiyoushi checkout is not the pinned revision $PIN" >&2
  exit 2
fi

rm -rf "$BUILD" "$SRC" "$PROBE/target"
mkdir -p "$SRC" "$HOST" "$EXT"
mkdir -p "$SRC/eu/kanade/tachiyomi/source/model" "$SRC/fixture" "$SRC/keiyoushi/source" "$SRC/app/mangadownloader/runtime"

# Compile the upstream API contract files directly from the pinned checkout.
cp "$API/eu/kanade/tachiyomi/source/Source.kt" "$SRC/eu/kanade/tachiyomi/source/"
cp "$API/eu/kanade/tachiyomi/source/SourceFactory.kt" "$SRC/eu/kanade/tachiyomi/source/"
for file in Filter.kt FilterList.kt MangasPage.kt Page.kt SChapter.kt SManga.kt SMangaUpdate.kt UpdateStrategy.kt; do
  cp "$API/eu/kanade/tachiyomi/source/model/$file" "$SRC/eu/kanade/tachiyomi/source/model/"
done
cp "$PROBE/src/fixture/ProbeSource.kt" "$SRC/fixture/"
cp "$PROBE/src/keiyoushi/Generated.kt" "$SRC/keiyoushi/source/"
cp "$ROOT/Runtime/ExtensionHost/src/main/kotlin/app/mangadownloader/runtime/MihonCoroutineBridge.kt" "$SRC/app/mangadownloader/runtime/"

mvn -B -f "$PROBE/pom.xml" package dependency:build-classpath \
  -Dmdep.outputFile="$BUILD/dependencies.txt" -Dmdep.includeScope=runtime
DEPS="$(cat "$BUILD/dependencies.txt")"
API_CLASSES="$PROBE/target/classes"

if [[ ! -f "$API_CLASSES/eu/kanade/tachiyomi/source/Source.class" ]]; then
  echo "Pinned Source API was not compiled into the host classpath." >&2
  find "$API_CLASSES" -type f | sort | head -80 >&2 || true
  exit 3
fi

mapfile -t MAIN_SOURCES < <(find "$ROOT/Runtime/ExtensionHost/src/main/java" -name '*.java' -type f | sort)
"$JAVA_HOME/bin/javac" -source 8 -target 8 -encoding UTF-8 -cp "$API_CLASSES:$DEPS" -d "$HOST" "${MAIN_SOURCES[@]}"
"$JAVA_HOME/bin/javac" -source 8 -target 8 -encoding UTF-8 -cp "$HOST:$API_CLASSES:$DEPS" -d "$HOST" \
  "$PROBE/src/test/java/app/mangadownloader/runtime/MihonApiIntegrationTest.java" \
  "$PROBE/src/test/java/app/mangadownloader/runtime/OnePieceFansJarIntegrationTest.java"

mkdir -p "$EXT"
"$JAVA_HOME/bin/jar" cf "$BUILD/pinned-keiyoushi-api-probe.jar" \
  -C "$API_CLASSES" fixture -C "$API_CLASSES" keiyoushi/source \
  -C "$PROBE/src/test/resources" AndroidManifest.xml

"$JAVA_HOME/bin/java" -cp "$HOST:$API_CLASSES:$DEPS" \
  app.mangadownloader.runtime.MihonApiIntegrationTest "$BUILD/pinned-keiyoushi-api-probe.jar"
