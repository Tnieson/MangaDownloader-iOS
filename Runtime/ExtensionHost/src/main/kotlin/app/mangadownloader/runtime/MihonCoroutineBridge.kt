package app.mangadownloader.runtime

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.FilterList
import kotlinx.coroutines.runBlocking

/**
 * Bridges Mihon suspend APIs to the host's blocking request boundary.
 * Callers must invoke this from a background worker, never the UI thread.
 */
object MihonCoroutineBridge {
    @JvmStatic
    fun searchTitles(source: Source, query: String): List<String> =
        searchTitles(source, query, 1)

    @JvmStatic
    fun searchTitles(source: Source, query: String, page: Int): List<String> {
        require(page >= 1) { "Search page must be a positive integer." }
        return runBlocking {
            source.getSearchManga(page, query, FilterList()).mangas.map { it.title }
        }
    }

    /**
     * Preserve source URLs and catalogue metadata for the detail/reader lifecycle.
     */
    @JvmStatic
    fun searchMangaPage(source: Source, query: String, page: Int): Map<String, Any?> {
        require(page >= 1) { "Search page must be a positive integer." }
        return runBlocking {
            val result = source.getSearchManga(page, query, FilterList())
            val mangas = result.mangas.map { manga ->
                linkedMapOf<String, Any?>(
                    "title" to manga.title,
                    "url" to manga.url,
                    "thumbnailUrl" to manga.thumbnail_url,
                    "author" to manga.author,
                    "artist" to manga.artist,
                    "description" to manga.description,
                    "genre" to manga.genre,
                    "status" to manga.status,
                )
            }
            linkedMapOf<String, Any?>(
                "mangas" to mangas,
                "hasNextPage" to result.hasNextPage,
            )
        }
    }
}
