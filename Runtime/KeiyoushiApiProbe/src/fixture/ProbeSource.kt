package fixture

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.*
import kotlinx.serialization.json.JsonObject

class ProbeSource : Source {
    override val id: Long = 7263819401L
    override val name: String = "Pinned Keiyoushi API Probe"
    override val supportsLatest: Boolean = true

    override suspend fun getPopularManga(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getLatestUpdates(page: Int) = MangasPage(emptyList(), false)

    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        lastQuery = query
        lastPage = page
        searchInvocations += 1
        return MangasPage(listOf(ProbeManga(query, page)), false)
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
        @JvmField var lastPage: Int = 0
        @JvmField var searchInvocations: Int = 0
    }
}

private class ProbeManga(query: String, page: Int) : SManga {
    override var url: String = "/probe"
    override var title: String = "Search result page $page: $query"
    override var thumbnail_url: String? = null
    override var artist: String? = null
    override var author: String? = null
    override var status: Int = SManga.UNKNOWN
    override var description: String? = null
    override var genre: String? = null
    override var update_strategy: UpdateStrategy = UpdateStrategy.ALWAYS_UPDATE
    override var memo: JsonObject = JsonObject(emptyMap())
    override var initialized: Boolean = true
}
