package fixture;

import eu.kanade.tachiyomi.source.Source;
import eu.kanade.tachiyomi.source.SourceFactory;
import java.util.Arrays;
import java.util.List;

/** Test fixture shaped like the legacy SourceFactory entry point. */
public final class RealMihonFactory implements SourceFactory {
    public List<Source> createSources() {
        return Arrays.<Source>asList(
            new RealMihonSource(),
            new SecondMihonSource()
        );
    }

    public static final class SecondMihonSource implements Source {
        public long getId() { return 4815162343L; }
        public String getName() { return "Mihon Factory Fixture"; }
        public String getLang() { return "ja"; }
        public boolean getSupportsLatest() { return false; }
    }
}