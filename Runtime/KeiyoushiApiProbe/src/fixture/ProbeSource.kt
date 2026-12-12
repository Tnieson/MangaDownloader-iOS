package fixture

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.*

class ProbeSource : Source {
    override val id: Long = 7263819401L
    override val name: String = "Pinned Keiyoushi API Probe"
    override val supportsLatest: Boolean = true

    override suspend fun getPopularManga(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getLatestUpdates(page: Int) = MangasPage(emptyList(), false)

    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        lastQuery = query
        searchInvocations += 1
        return MangasPage(emptyList(), false)
    }

    override suspend fun getMangaUpdate(
        manga: SManga,
        chapters: List<SChapter>,
        fetchDetails: Boolean,
        fetchChapters: Boolean,
    ): SMangaUpdate = throw UnsupportedOperationException("Not used by API probe")

    override suspend fun getPageList(chapter: SChapter): List<Page> = emptyList()

    companion object {
        @JvmField var lastQuery: String = ""
        @JvmField var searchInvocations: Int = 0
    }
}
