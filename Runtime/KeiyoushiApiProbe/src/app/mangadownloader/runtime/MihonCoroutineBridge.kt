package app.mangadownloader.runtime

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.FilterList
import kotlinx.coroutines.runBlocking

/**
 * Executes the real Mihon suspend API from a blocking host boundary.
 * Production calls should be dispatched off the UI thread.
 */
object MihonCoroutineBridge {
    @JvmStatic
    fun searchTitles(source: Source, query: String): List<String> = runBlocking {
        source.getSearchManga(1, query, FilterList()).mangas.map { it.title }
    }
}
