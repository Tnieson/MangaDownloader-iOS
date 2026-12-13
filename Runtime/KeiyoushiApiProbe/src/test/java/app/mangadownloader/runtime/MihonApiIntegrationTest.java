package app.mangadownloader.runtime;

public final class MihonApiIntegrationTest {
    public static void main(String[] args) {
        if (args.length != 1) throw new IllegalArgumentException("Expected generated extension fixture JAR");

        String loaded = ExtensionHost.dispatch(
            "{\"action\":\"loadExtension\",\"jarPath\":" + MiniJson.quote(args[0]) + "}"
        );
        assertContains(loaded, "\"ok\":true");
        assertContains(loaded, "\"extensionId\":\"fixture.keiyoushi.api\"");

        String sources = ExtensionHost.dispatch("{\"action\":\"listSources\"}");
        assertContains(sources, "\"sourceId\":\"7263819401\"");
        assertContains(sources, "\"name\":\"Pinned Keiyoushi API Probe\"");

        String search = ExtensionHost.dispatch(
            "{\"action\":\"searchManga\",\"extensionId\":\"fixture.keiyoushi.api\",\"query\":\"One Piece\"}"
        );
        assertContains(search, "\"ok\":true");
        assertContains(search, "Search result page 1: One Piece");
        assertContains(search, "\"mangas\":[{\"title\":\"Search result page 1: One Piece\"");
        assertContains(search, "\"url\":\"/probe\"");
        assertContains(search, "\"hasNextPage\":false");

        String pageThree = ExtensionHost.dispatch(
            "{\"action\":\"searchManga\",\"extensionId\":\"fixture.keiyoushi.api\",\"query\":\"One Piece\",\"page\":\"3\"}"
        );
        assertContains(pageThree, "\"ok\":true");
        assertContains(pageThree, "Search result page 3: One Piece");
        assertContains(pageThree, "\"url\":\"/probe\"");
        assertContains(pageThree, "\"hasNextPage\":false");

        String update = ExtensionHost.dispatch(
            "{\"action\":\"getMangaUpdate\",\"extensionId\":\"fixture.keiyoushi.api\",\"mangaUrl\":\"/probe\",\"title\":\"One Piece\",\"thumbnailUrl\":\"https://example.org/cover.jpg\"}"
        );
        assertContains(update, "\"title\":\"Detailed: One Piece\"");
        assertContains(update, "\"description\":\"Probe manga description\"");
        assertContains(update, "\"name\":\"Chapter 1\"");
        assertContains(update, "\"chapterNumber\":1.0");
        assertContains(update, "\"scanlator\":\"Probe scanlator\"");

        String pages = ExtensionHost.dispatch(
            "{\"action\":\"getChapterPages\",\"extensionId\":\"fixture.keiyoushi.api\",\"chapterUrl\":\"/chapter-1\",\"chapterName\":\"Chapter 1\",\"chapterNumber\":\"1.0\",\"dateUpload\":\"123456\",\"scanlator\":\"Probe scanlator\"}"
        );
        assertContains(pages, "\"url\":\"https://example.org/page/1\"");
        assertContains(pages, "\"imageUrl\":\"https://example.org/image/1.jpg\"");

        assertContains(
            ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.keiyoushi.api\",\"query\":\"One Piece\",\"page\":\"0\"}"),
            "positive integer"
        );

        assertContains(
            ExtensionHost.dispatch("{\"action\":\"unloadExtension\",\"extensionId\":\"fixture.keiyoushi.api\"}"),
            "\"ok\":true"
        );
        assertContains(ExtensionHost.dispatch("{\"action\":\"listSources\"}"), "\"sources\":[]");
        System.out.println("Pinned Keiyoushi Source API, host loading, and suspend search dispatch passed.");
    }

    private static void assertContains(String value, String expected) {
        if (!value.contains(expected)) throw new AssertionError("Expected " + expected + " in " + value);
    }
}
