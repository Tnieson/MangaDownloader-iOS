#!/usr/bin/env bash
set -euo pipefail

UPSTREAM="${1:?Pass the pinned Keiyoushi extensions-source checkout path}"
MODULE="$UPSTREAM/src/en/runtimeprobe"
PACKAGE_DIR="$MODULE/src/eu/kanade/tachiyomi/extension/en/runtimeprobe"

mkdir -p "$PACKAGE_DIR"
cat > "$MODULE/build.gradle.kts" <<'GRADLE'
plugins {
    alias(kei.plugins.extension)
}

keiyoushi {
    name = "Runtime Probe"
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
    override val name: String = "Runtime Probe"
    override val lang: String = "en"
    override val baseUrl: String = "https://example.org"
    override val versionId: Int = 1

    override suspend fun getPopularMangaList(page: Int) =
        MangasPage(emptyList(), hasNextPage = false)

    override suspend fun getLatestMangaList(page: Int) =
        MangasPage(emptyList(), hasNextPage = false)

    override suspend fun getSearchMangaList(page: Int, query: String, filters: FilterList) =
        MangasPage(emptyList(), hasNextPage = false)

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
./gradlew --no-daemon :src:en:runtimeprobe:compileReleaseKotlin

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

GENERATED_CLASS="$(find "$MODULE/build/tmp/kotlin-classes" -type f -path '*/release/keiyoushi/source/Generated.class' -print -quit)"
if [[ -z "$GENERATED_CLASS" ]]; then
  echo "Kotlin compiler did not emit keiyoushi.source.Generated.class." >&2
  find "$MODULE/build/tmp/kotlin-classes" -type f | sort | grep -E 'Generated|RuntimeProbe' >&2 || true
  exit 6
fi

echo "Real Keiyoushi KSP generated entry point compiled: $GENERATED_SOURCE"
echo "Compiled entry point class: $GENERATED_CLASS"
