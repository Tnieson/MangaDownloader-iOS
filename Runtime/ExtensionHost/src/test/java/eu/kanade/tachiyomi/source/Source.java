package eu.kanade.tachiyomi.source;

/** Test-only stand-in for the public Mihon Source interface ABI. */
public interface Source {
    long getId();
    String getName();
    String getLang();
    boolean getSupportsLatest();
}