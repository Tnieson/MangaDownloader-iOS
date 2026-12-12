package app.mangadownloader.runtime;

public final class ExtensionHostSmokeTest {
    public static void main(String[] args) {
        if (args.length != 1) throw new IllegalArgumentException("Expected fixture JAR path");
        assertContains(ExtensionHost.dispatch("{\"action\":\"ping\"}"), "\"ok\":true");
        String inspected = ExtensionHost.dispatch("{\"action\":\"inspectExtension\",\"jarPath\":" + MiniJson.quote(args[0]) + "}");
        assertContains(inspected, "\"packageName\":\"fixture.echo\"");
        assertContains(inspected, "\"name\":\"Fixture Echo Source\"");
        assertContains(inspected, "\"version\":\"1.0.0\"");
        assertContains(inspected, "\"extensionLibrary\":\"1.6\"");
        assertContains(ExtensionHost.dispatch("{\"action\":\"loadExtension\",\"jarPath\":" + MiniJson.quote(args[0]) + "}"), "\"ok\":true");
        assertContains(ExtensionHost.dispatch("{\"action\":\"listSources\"}"), "\"sourceId\":\"fixture-en\"");
        String search = ExtensionHost.dispatch("{\"action\":\"searchManga\",\"extensionId\":\"fixture.echo\",\"query\":\"One Piece\"}");
        assertContains(search, "\"One Piece (fixture)\"");
        assertContains(ExtensionHost.dispatch("{\"action\":\"unloadExtension\",\"extensionId\":\"fixture.echo\"}"), "\"ok\":true");
        assertContains(ExtensionHost.dispatch("{\"action\":\"listSources\"}"), "\"sources\":[]");
        System.out.println("Extension host fixture smoke test passed.");
    }

    private static void assertContains(String value, String expected) {
        if (!value.contains(expected)) throw new AssertionError("Expected " + expected + " in " + value);
    }
}