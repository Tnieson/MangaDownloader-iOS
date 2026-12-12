package app.mangadownloader.runtime;

public final class ExtensionHostSmokeTest {
    public static void main(String[] args) {
        if (args.length != 3) throw new IllegalArgumentException("Expected fixture, Mihon Source, and SourceFactory JAR paths");
        assertContains(ExtensionHost.dispatch("{\"action\":\"ping\"}"), "\"ok\":true");

        String inspected = ExtensionHost.dispatch("{\"action\":\"inspectExtension\",\"jarPath\":" + MiniJson.quote(args[0]) + "}");
        assertContains(inspected, "\"packageName\":\"fixture.echo\"");
        assertContains(inspected, "\"name\":\"Fixture Echo Source\"");
        assertContains(inspected, "\"version\":\"1.0.0\"");
        assertContains(inspected, "\"extensionLibrary\":\"1.6\"");

        assertContains(load(args[0]), "\"ok\":true");
        assertContains(load(args[1]), "\"ok\":true");
        assertContains(load(args[2]), "\"sourceCount\":2");

        String sources = ExtensionHost.dispatch("{\"action\":\"listSources\"}");
        assertContains(sources, "\"sourceId\":\"fixture-en\"");
        assertContains(sources, "\"sourceId\":\"4815162342\"");
        assertContains(sources, "\"name\":\"Mihon ABI Fixture\"");
        assertContains(sources, "\"sourceId\":\"4815162343\"");
        assertContains(sources, "\"name\":\"Mihon Factory Fixture\"");
        assertContains(sources, "\"language\":\"ja\"");
        assertContains(sources, "\"supportsLatest\":false");

        String search = ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.echo\",\"query\":\"One Piece\"}");
        assertContains(search, "\"One Piece (fixture)\"");
        assertContains(ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.mihon.source\",\"query\":\"One Piece\"}"), "coroutine bridge");
        // SourceFactory extensions may expose multiple language/provider instances.
        // A valid non-first source ID must resolve; an unknown one must fail clearly.
        assertContains(ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.mihon.factory\",\"sourceId\":\"4815162343\",\"query\":\"One Piece\"}"), "coroutine bridge");
        assertContains(ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.mihon.factory\",\"sourceId\":\"missing-source\",\"query\":\"One Piece\"}"), "does not expose source ID: missing-source");

        assertContains(ExtensionHost.dispatch("{\"action\":\"unloadExtension\",\"extensionId\":\"fixture.echo\"}"), "\"ok\":true");
        assertContains(ExtensionHost.dispatch("{\"action\":\"unloadExtension\",\"extensionId\":\"fixture.mihon.source\"}"), "\"ok\":true");
        assertContains(ExtensionHost.dispatch("{\"action\":\"unloadExtension\",\"extensionId\":\"fixture.mihon.factory\"}"), "\"ok\":true");
        assertContains(ExtensionHost.dispatch("{\"action\":\"listSources\"}"), "\"sources\":[]");
        System.out.println("Extension host fixture and Mihon entry-point ABI tests passed.");
    }

    private static String load(String jarPath) {
        return ExtensionHost.dispatch("{\"action\":\"loadExtension\",\"jarPath\":" + MiniJson.quote(jarPath) + "}");
    }

    private static void assertContains(String value, String expected) {
        if (!value.contains(expected)) throw new AssertionError("Expected " + expected + " in " + value);
    }
}