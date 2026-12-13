package eu.kanade.tachiyomi.source;

import java.util.List;

/** Test-only stand-in for the public Mihon SourceFactory interface ABI. */
public interface SourceFactory {
    List<Source> createSources();
}