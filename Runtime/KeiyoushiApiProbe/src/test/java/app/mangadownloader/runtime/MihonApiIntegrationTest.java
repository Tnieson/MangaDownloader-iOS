package app.mangadownloader.runtime;

import eu.kanade.tachiyomi.source.Source;
import eu.kanade.tachiyomi.source.SourceFactory;
import java.lang.reflect.Field;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.Paths;
import java.util.List;

public final class MihonApiIntegrationTest {
    public static void main(String[] args) throws Exception {
        if (args.length != 1) throw new IllegalArgumentException("Expected generated extension fixture JAR");
        URLClassLoader extensionLoader = new URLClassLoader(
            new URL[] { Paths.get(args[0]).toUri().toURL() },
            MihonApiIntegrationTest.class.getClassLoader()
        );
        try {
            Class<?> entryClass = Class.forName("keiyoushi.source.Generated", true, extensionLoader);
            if (!SourceFactory.class.isAssignableFrom(entryClass)) {
                throw new AssertionError("Generated entry point does not implement the pinned SourceFactory API");
            }
            List<MihonSourceAdapter.SourceInfo> sources =
                MihonSourceAdapter.instantiate(entryClass, extensionLoader);
            if (sources.size() != 1 || !"7263819401".equals(sources.get(0).id) ||
                !"Pinned Keiyoushi API Probe".equals(sources.get(0).name)) {
                throw new AssertionError("Unexpected source metadata from pinned API fixture");
            }

            Object generated = entryClass.getDeclaredConstructor().newInstance();
            Source source = ((SourceFactory) generated).createSources().get(0);
            List<?> titles = MihonCoroutineBridge.searchTitles(source, "One Piece");
            if (!titles.isEmpty()) throw new AssertionError("Probe search should return no fixture titles");

            Class<?> sourceClass = Class.forName("fixture.ProbeSource", true, extensionLoader);
            Field query = sourceClass.getField("lastQuery");
            Field invocations = sourceClass.getField("searchInvocations");
            if (!"One Piece".equals(query.get(null)) || invocations.getInt(null) != 1) {
                throw new AssertionError("Kotlin coroutine bridge did not invoke Source.getSearchManga");
            }
            System.out.println("Pinned Keiyoushi Source API, generated entry-point shape, and suspend search bridge passed.");
        } finally {
            extensionLoader.close();
        }
    }
}
