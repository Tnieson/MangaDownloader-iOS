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
    fun searchTitles(source: Source, query: String): List<String> = runBlocking {
        source.getSearchManga(1, query, FilterList()).mangas.map { it.title }
    }
}
