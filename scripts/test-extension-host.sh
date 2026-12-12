#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/Runtime/ExtensionHost/build"
MAIN="$ROOT/Runtime/ExtensionHost/src/main/java"
TEST="$ROOT/Runtime/ExtensionHost/src/test/java"
RES="$ROOT/Runtime/ExtensionHost/src/test/resources"
CLASSES="$BUILD/classes"
FIXTURE="$BUILD/fixture-classes"
JAR="$BUILD/fixture-extension.jar"
MIHON_JAR="$BUILD/mihon-source-fixture.jar"
FACTORY_JAR="$BUILD/mihon-factory-fixture.jar"

JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home 2>/dev/null || dirname "$(dirname "$(command -v javac)")")}"
JAVAC="$JAVA_HOME/bin/javac"
JAVA="$JAVA_HOME/bin/java"
JAR_TOOL="$JAVA_HOME/bin/jar"

rm -rf "$BUILD"
mkdir -p "$CLASSES" "$FIXTURE"
mapfile -t MAIN_SOURCES < <(find "$MAIN" -name '*.java' -type f | sort)
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -d "$CLASSES" "${MAIN_SOURCES[@]}"

mapfile -t TEST_SOURCES < <(find "$TEST" -name '*.java' -type f | sort)
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -cp "$CLASSES" -d "$FIXTURE" "${TEST_SOURCES[@]}"

"$JAR_TOOL" cf "$JAR" -C "$FIXTURE" fixture -C "$RES" AndroidManifest.xml
"$JAR_TOOL" cf "$MIHON_JAR" -C "$FIXTURE" fixture -C "$FIXTURE" eu -C "$RES" MihonSourceManifest.xml
"$JAR_TOOL" cf "$FACTORY_JAR" -C "$FIXTURE" fixture -C "$FIXTURE" eu -C "$RES" MihonFactoryManifest.xml
"$JAVA" -cp "$CLASSES:$FIXTURE" app.mangadownloader.runtime.ExtensionHostSmokeTest "$JAR" "$MIHON_JAR" "$FACTORY_JAR"
