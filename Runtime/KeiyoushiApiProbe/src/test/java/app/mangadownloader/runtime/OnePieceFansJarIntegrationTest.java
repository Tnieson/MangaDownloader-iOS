package app.mangadownloader.runtime;

import java.io.File;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.nio.file.Files;
import java.nio.charset.StandardCharsets;

public final class OnePieceFansJarIntegrationTest {
    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("Expected One Piece Fans JAR and generated source-info JSON");
        }

        File jarFile = new File(args[0]);
        ExtensionMetadata metadata = ExtensionMetadata.read(jarFile.getAbsolutePath());
        assertEquals("eu.kanade.tachiyomi.extension.all.onepiecefans", metadata.packageName);
        assertEquals("keiyoushi.source.Generated", metadata.extensionClass);
        assertEquals("One Piece Fans", metadata.name);
        assertEquals("1.6", metadata.extensionLibrary);

        try (JarFile jar = new JarFile(jarFile)) {
            requireEntry(jar, "AndroidManifest.xml");
            requireEntry(jar, "keiyoushi/source/Generated.class");
            requireEntry(jar,
                "eu/kanade/tachiyomi/extension/all/onepiecefans/OnePieceFans.class");
        }

        String sourceInfo = new String(
            Files.readAllBytes(new File(args[1]).toPath()), StandardCharsets.UTF_8
        );
        assertContains(sourceInfo, "6602141352900990132");
        assertContains(sourceInfo, "3010838382018156522");
        assertContains(sourceInfo, "\"lang\":\"en\"");
        assertContains(sourceInfo, "\"lang\":\"es\"");

        String inspected = ExtensionHost.dispatch(
            "{\"action\":\"inspectExtension\",\"jarPath\":" +
                MiniJson.quote(jarFile.getAbsolutePath()) + "}"
        );
        assertContains(inspected, "\"ok\":true");
        assertContains(inspected, "\"packageName\":\"eu.kanade.tachiyomi.extension.all.onepiecefans\"");
        assertContains(inspected, "\"extensionClass\":\"keiyoushi.source.Generated\"");
        assertContains(inspected, "\"extensionLibrary\":\"1.6\"");

        System.out.println(
            "One Piece Fans 1.6.2 JAR metadata, generated entry point, source class, " +
            "and English/Spanish source IDs verified."
        );
    }

    private static void requireEntry(JarFile jar, String name) {
        JarEntry entry = jar.getJarEntry(name);
        if (entry == null) throw new AssertionError("One Piece Fans JAR is missing " + name);
    }

    private static void assertContains(String value, String expected) {
        if (!value.contains(expected)) throw new AssertionError("Expected " + expected + " in " + value);
    }

    private static void assertEquals(String expected, String actual) {
        if (!expected.equals(actual)) {
            throw new AssertionError("Expected " + expected + " but got " + actual);
        }
    }
}
