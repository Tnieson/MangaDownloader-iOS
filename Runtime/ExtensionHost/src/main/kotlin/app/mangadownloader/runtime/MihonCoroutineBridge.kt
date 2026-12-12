package app.mangadownloader.runtime

import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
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
            val manga = SManga.create().apply {
                url = mangaUrl
                this.title = title
                thumbnail_url = thumbnailUrl
                initialized = false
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
            val chapter = SChapter.create().apply {
                url = chapterUrl
                name = chapterName
                chapter_number = chapterNumber
                date_upload = dateUpload
                this.scanlator = scanlator
            }
            source.getPageList(chapter).map { page ->
                linkedMapOf<String, Any?>("index" to page.index, "url" to page.url, "imageUrl" to page.imageUrl)
            }
        }
}
