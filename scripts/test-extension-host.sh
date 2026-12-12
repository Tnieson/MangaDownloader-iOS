#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/Runtime/ExtensionHost/build"
MAIN="$ROOT/Runtime/ExtensionHost/src/main/java"
TEST="$ROOT/Runtime/ExtensionHost/src/test/java"
RES="$ROOT/Runtime/ExtensionHost/src/test/resources"
CLASSES="$BUILD/classes"
TEST_CLASSES="$BUILD/test-classes"
FIXTURE="$BUILD/fixture-classes"
JAR="$BUILD/fixture-extension.jar"
MIHON_JAR="$BUILD/mihon-source-fixture.jar"
FACTORY_JAR="$BUILD/mihon-factory-fixture.jar"
MIHON_RES="$BUILD/mihon-source-res"
FACTORY_RES="$BUILD/mihon-factory-res"

JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home 2>/dev/null || dirname "$(dirname "$(command -v javac)")")}"
JAVAC="$JAVA_HOME/bin/javac"
JAVA="$JAVA_HOME/bin/java"
JAR_TOOL="$JAVA_HOME/bin/jar"

rm -rf "$BUILD"
mkdir -p "$CLASSES" "$TEST_CLASSES" "$FIXTURE" "$MIHON_RES" "$FACTORY_RES"
mapfile -t MAIN_SOURCES < <(find "$MAIN" -name '*.java' -type f | sort)
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -d "$CLASSES" "${MAIN_SOURCES[@]}"

mapfile -t FIXTURE_SOURCES < <(find "$TEST" -name '*.java' -type f ! -name 'ExtensionHostSmokeTest.java' | sort)
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -cp "$CLASSES" -d "$FIXTURE" "${FIXTURE_SOURCES[@]}"
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -cp "$CLASSES" -d "$TEST_CLASSES" "$TEST/app/mangadownloader/runtime/ExtensionHostSmokeTest.java"

"$JAR_TOOL" cf "$JAR" -C "$FIXTURE" fixture -C "$RES" AndroidManifest.xml
cp "$RES/MihonSourceManifest.xml" "$MIHON_RES/AndroidManifest.xml"
cp "$RES/MihonFactoryManifest.xml" "$FACTORY_RES/AndroidManifest.xml"
"$JAR_TOOL" cf "$MIHON_JAR" -C "$FIXTURE" fixture -C "$FIXTURE" eu -C "$MIHON_RES" AndroidManifest.xml
"$JAR_TOOL" cf "$FACTORY_JAR" -C "$FIXTURE" fixture -C "$FIXTURE" eu -C "$FACTORY_RES" AndroidManifest.xml
"$JAVA" -cp "$CLASSES:$TEST_CLASSES" app.mangadownloader.runtime.ExtensionHostSmokeTest "$JAR" "$MIHON_JAR" "$FACTORY_JAR"
