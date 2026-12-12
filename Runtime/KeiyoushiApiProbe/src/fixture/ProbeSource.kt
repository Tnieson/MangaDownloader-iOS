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
        return MangasPage(listOf(probeManga(query, page)), false)
    }

    override suspend fun getMangaUpdate(
        manga: SManga, chapters: List<SChapter>, fetchDetails: Boolean, fetchChapters: Boolean,
    ): SMangaUpdate {
        if (fetchDetails) {
            manga.title = "Detailed: ${manga.title}"
            manga.description = "Probe manga description"
            manga.author = "Probe author"
        }
        val chapter = object : SChapter {
            override var url = "/chapter-1"
            override var name = "Chapter 1"
            override var thumbnail: SChapter.Thumbnail? = null
            override var chapter_number = 1f
            override var scanlator: String? = "Probe scanlator"
            override var date_upload = 123456L
            override var memo = JsonObject(emptyMap())
        }
        return SMangaUpdate(manga, if (fetchChapters) listOf(chapter) else chapters)
    }

    override suspend fun getPageList(chapter: SChapter): List<Page> =
        listOf(Page(0, "https://example.org/page/1", "https://example.org/image/1.jpg"))

    private fun probeManga(query: String, page: Int): SManga = object : SManga {
        override var url = "/probe"
        override var title = "Search result page $page: $query"
        override var thumbnail_url: String? = "https://example.org/cover.jpg"
        override var artist: String? = "Probe artist"
        override var author: String? = "Probe author"
        override var status: Int = SManga.ONGOING
        override var description: String? = "Search description"
        override var genre: String? = "Action"
        override var update_strategy: UpdateStrategy = UpdateStrategy.ALWAYS_UPDATE
        override var memo: JsonObject = JsonObject(emptyMap())
        override var initialized: Boolean = true
    }

    companion object {
        @JvmField var lastQuery: String = ""
        @JvmField var lastPage: Int = 0
        @JvmField var searchInvocations: Int = 0
    }
}
