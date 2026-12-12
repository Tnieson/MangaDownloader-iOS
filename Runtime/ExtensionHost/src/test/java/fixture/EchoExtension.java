package fixture;

import app.mangadownloader.runtime.MangaExtension;
import java.util.ArrayList;
import java.util.List;

public final class EchoExtension implements MangaExtension {
    public String getSourceId() { return "fixture-en"; }
    public String getName() { return "Fixture Echo Source"; }
    public List<String> search(String query) {
        List<String> result = new ArrayList<String>();
        result.add(query + " (fixture)");
        return result;
    }
}