#!/usr/bin/env bash
set -euo pipefail

UPSTREAM="${1:?Pass the pinned Keiyoushi extensions-source checkout path}"
MODULE="$UPSTREAM/src/en/runtimeprobe"
PACKAGE_DIR="$MODULE/src/eu/kanade/tachiyomi/extension/en/runtimeprobe"

mkdir -p "$PACKAGE_DIR"
cat > "$MODULE/build.gradle.kts" <<'GRADLE'
import io.github.keiyoushi.gradle.api.ContentWarning

plugins {
    alias(kei.plugins.extension)
}

keiyoushi {
    name = "Runtime Probe"
    versionCode = 1
    contentWarning = ContentWarning.MIXED
    source {
        lang = "en"
        baseUrl = "https://example.org"
    }
}
GRADLE

cat > "$PACKAGE_DIR/RuntimeProbe.kt" <<'KOTLIN'
package eu.kanade.tachiyomi.extension.en.runtimeprobe

import eu.kanade.tachiyomi.source.model.FilterList
import keiyoushi.annotation.Source
import keiyoushi.source.KeiSource
import keiyoushi.source.model.MangasPage
import keiyoushi.source.model.Page
import keiyoushi.source.model.SChapter
import keiyoushi.source.model.SManga
import keiyoushi.source.model.SMangaUpdate

@Source
abstract class RuntimeProbe : KeiSource() {
    override suspend fun getPopularMangaList(page: Int) = MangasPage(emptyList(), hasNextPage = false)

    override suspend fun getLatestMangaList(page: Int) = MangasPage(emptyList(), hasNextPage = false)

    override suspend fun getSearchMangaList(page: Int, query: String, filters: FilterList) = MangasPage(emptyList(), hasNextPage = false)

    override suspend fun getMangaUpdate(
        manga: SManga,
        chapters: List<SChapter>,
        fetchDetails: Boolean,
        fetchChapters: Boolean,
    ) = SMangaUpdate(manga, chapters)

    override suspend fun getPageList(chapter: SChapter): List<Page> = emptyList()

    override fun getMangaUrl(manga: SManga): String = baseUrl + manga.url

    override fun getChapterUrl(chapter: SChapter): String = baseUrl + chapter.url
}
KOTLIN

cd "$UPSTREAM"
./gradlew --no-daemon :src:en:runtimeprobe:spotlessApply
./gradlew --no-daemon :src:en:runtimeprobe:compileReleaseKotlin
./gradlew --no-daemon :src:en:runtimeprobe:assembleRelease

GENERATED_ROOT="$MODULE/build/generated/ksp"
GENERATED_SOURCE="$(find "$GENERATED_ROOT" -type f -path '*/release/kotlin/*' -name 'Generated.kt' -print -quit)"
if [[ -z "$GENERATED_SOURCE" ]]; then
  echo "Keiyoushi KSP did not generate keiyoushi.source.Generated." >&2
  find "$GENERATED_ROOT" -type f | sort | head -100 >&2 || true
  exit 4
fi

if ! grep -q 'class Generated' "$GENERATED_SOURCE"; then
  echo "Generated entry point source did not contain the expected Generated class." >&2
  cat "$GENERATED_SOURCE" >&2
  exit 5
fi

GENERATED_CLASS="$(find "$MODULE/build" -type f -path '*/keiyoushi/source/Generated.class' -print -quit)"
if [[ -z "$GENERATED_CLASS" ]]; then
  echo "Kotlin compiler did not emit keiyoushi.source.Generated.class." >&2
  find "$MODULE/build" -type f | sort | grep -E 'Generated|RuntimeProbe' >&2 || true
  exit 6
fi

echo "Real Keiyoushi KSP generated entry point compiled: $GENERATED_SOURCE"
echo "Compiled entry point class: $GENERATED_CLASS"
echo "--- Generated entry point source ---"
cat "$GENERATED_SOURCE"

APK="$(find "$MODULE/build/outputs/apk/release" -maxdepth 1 -type f -name '*.apk' -print -quit)"
if [[ -z "$APK" ]]; then
  echo "Keiyoushi probe APK was not produced." >&2
  find "$MODULE/build/outputs" -type f -print | sort >&2 || true
  exit 7
fi

python3 - "$APK" <<'PYTHON'
import sys
import zipfile

apk = sys.argv[1]
with zipfile.ZipFile(apk) as archive:
    dex_files = [name for name in archive.namelist() if name.startswith("classes") and name.endswith(".dex")]
    if not dex_files:
        raise SystemExit("Probe APK contains no DEX bytecode.")
    dex_bytes = b"".join(archive.read(name) for name in dex_files)
    descriptor = b"Lkeiyoushi/source/Generated;"
    if descriptor not in dex_bytes:
        raise SystemExit("Probe APK DEX does not contain keiyoushi.source.Generated.")
    print("Probe APK contains generated entry-point DEX descriptor:", descriptor.decode())
    print("DEX files:", ", ".join(dex_files))
print("Built extension APK:", apk)
PYTHON
