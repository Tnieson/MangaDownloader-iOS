package app.mangadownloader.runtime

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.UpdateStrategy
import kotlinx.serialization.json.JsonObject
import kotlinx.coroutines.runBlocking

object MihonCoroutineBridge {
    @JvmStatic
    fun searchTitles(source: Source, query: String): List<String> = searchTitles(source, query, 1)

    @JvmStatic
    fun searchTitles(source: Source, query: String, page: Int): List<String> {
        require(page >= 1) { "Search page must be a positive integer." }
        return runBlocking { source.getSearchManga(page, query, FilterList()).mangas.map { it.title } }
    }

    @JvmStatic
    fun searchMangaPage(source: Source, query: String, page: Int): Map<String, Any?> {
        require(page >= 1) { "Search page must be a positive integer." }
        return runBlocking {
            val result = source.getSearchManga(page, query, FilterList())
            val mangas = result.mangas.map { manga ->
                linkedMapOf<String, Any?>(
                    "title" to manga.title, "url" to manga.url, "thumbnailUrl" to manga.thumbnail_url,
                    "author" to manga.author, "artist" to manga.artist, "description" to manga.description,
                    "genre" to manga.genre, "status" to manga.status,
                )
            }
            linkedMapOf<String, Any?>("mangas" to mangas, "hasNextPage" to result.hasNextPage)
        }
    }

    @JvmStatic
    fun getMangaUpdate(source: Source, mangaUrl: String, title: String, thumbnailUrl: String?): Map<String, Any?> =
        runBlocking {
            val manga = object : SManga {
                override var url = mangaUrl
                override var title = title
                override var thumbnail_url = thumbnailUrl
                override var artist: String? = null
                override var author: String? = null
                override var status: Int = SManga.UNKNOWN
                override var description: String? = null
                override var genre: String? = null
                override var update_strategy: UpdateStrategy = UpdateStrategy.ALWAYS_UPDATE
                override var memo: JsonObject = JsonObject(emptyMap())
                override var initialized: Boolean = false
            }
            val update = source.getMangaUpdate(manga, emptyList(), true, true)
            val updated = update.manga
            val chapters = update.chapters.map { chapter ->
                linkedMapOf<String, Any?>(
                    "url" to chapter.url, "name" to chapter.name,
                    "chapterNumber" to chapter.chapter_number, "dateUpload" to chapter.date_upload,
                    "scanlator" to chapter.scanlator,
                )
            }
            linkedMapOf<String, Any?>(
                "manga" to linkedMapOf<String, Any?>(
                    "url" to updated.url, "title" to updated.title, "thumbnailUrl" to updated.thumbnail_url,
                    "author" to updated.author, "artist" to updated.artist, "description" to updated.description,
                    "genre" to updated.genre, "status" to updated.status,
                ),
                "chapters" to chapters,
            )
        }

    @JvmStatic
    fun getChapterPages(source: Source, chapterUrl: String, chapterName: String,
                        chapterNumber: Float, dateUpload: Long, scanlator: String?): List<Map<String, Any?>> =
        runBlocking {
            val chapter = object : SChapter {
                override var url = chapterUrl
                override var name = chapterName
                override var thumbnail: SChapter.Thumbnail? = null
                override var chapter_number = chapterNumber
                override var scanlator = scanlator
                override var date_upload = dateUpload
                override var memo: JsonObject = JsonObject(emptyMap())
            }
            source.getPageList(chapter).map { page ->
                linkedMapOf<String, Any?>("index" to page.index, "url" to page.url, "imageUrl" to page.imageUrl)
            }
        }
}
