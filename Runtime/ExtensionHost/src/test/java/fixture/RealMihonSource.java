package fixture;

import eu.kanade.tachiyomi.source.Source;

/** Test fixture shaped like an extension entry point implementing Mihon Source. */
public final class RealMihonSource implements Source {
    public long getId() { return 4815162342L; }
    public String getName() { return "Mihon ABI Fixture"; }
    public String getLang() { return "en"; }
    public boolean getSupportsLatest() { return true; }
}