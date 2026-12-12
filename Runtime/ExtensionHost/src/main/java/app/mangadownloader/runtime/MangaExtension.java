package app.mangadownloader.runtime;

import java.util.List;

/**
 * Temporary fixture contract for proving the host/classloader boundary.
 * This is NOT the Mihon/Tachiyomi extension API.
 */
public interface MangaExtension {
    String getSourceId();
    String getName();
    List<String> search(String query) throws Exception;
}