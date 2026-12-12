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
}
