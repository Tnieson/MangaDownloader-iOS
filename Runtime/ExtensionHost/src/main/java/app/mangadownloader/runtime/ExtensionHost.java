package app.mangadownloader.runtime;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public final class ExtensionHost {
    private static final String MIHON_SOURCE_API = "eu.kanade.tachiyomi.source.Source";
    private static final Map<String, Loaded> loaded = new LinkedHashMap<String, Loaded>();

    private static final class Loaded {
        final ExtensionMetadata metadata;
        final URLClassLoader classLoader;
        final MangaExtension fixtureExtension;
        final List<MihonSourceAdapter.SourceInfo> mihonSources;
        final List<Object> mihonSourceInstances;

        Loaded(ExtensionMetadata metadata, URLClassLoader classLoader,
               MangaExtension fixtureExtension, List<MihonSourceAdapter.SourceInfo> mihonSources,
               List<Object> mihonSourceInstances) {
            this.metadata = metadata;
            this.classLoader = classLoader;
            this.fixtureExtension = fixtureExtension;
            this.mihonSources = mihonSources;
            this.mihonSourceInstances = mihonSourceInstances;
        }
    }

    private ExtensionHost() {}

    public static synchronized String dispatch(String request) {
        try {
            Map<String, String> fields = MiniJson.parseObject(request);
            String action = required(fields, "action");
            if ("ping".equals(action)) return "{\"ok\":true,\"runtime\":\"extension-host-prototype\"}";
            if ("inspectExtension".equals(action)) {
                return metadataJson(ExtensionMetadata.read(required(fields, "jarPath")));
            }
            if ("loadExtension".equals(action)) return load(required(fields, "jarPath"));
            if ("listSources".equals(action)) return listSources();
            if ("searchManga".equals(action)) {
                Loaded item = requireLoaded(required(fields, "extensionId"));
                String query = required(fields, "query");
                int page = 1;
                String pageValue = fields.get("page");
                if (pageValue != null && !pageValue.trim().isEmpty()) {
                    try {
                        page = Integer.parseInt(pageValue);
                    } catch (NumberFormatException invalidPage) {
                        throw new IllegalArgumentException("Search page must be a positive integer.");
                    }
                    if (page < 1) throw new IllegalArgumentException("Search page must be a positive integer.");
                }
                List<String> titles;
                Map<String, Object> searchPage = null;
                if (item.fixtureExtension != null) {
                    titles = item.fixtureExtension.search(query);
                } else {
                    if (item.mihonSourceInstances.isEmpty()) {
                        throw new IllegalStateException("Loaded Mihon extension has no source instances.");
                    }
                    String requestedSourceId = fields.get("sourceId");
                    int sourceIndex = 0;
                    if (requestedSourceId != null && !requestedSourceId.trim().isEmpty()) {
                        sourceIndex = -1;
                        for (int i = 0; i < item.mihonSources.size(); i++) {
                            if (requestedSourceId.equals(item.mihonSources.get(i).id)) {
                                sourceIndex = i;
                                break;
                            }
                        }
                        if (sourceIndex < 0) {
                            throw new IllegalArgumentException(
                                "Loaded extension does not expose source ID: " + requestedSourceId
                            );
                        }
                    }
                    searchPage = searchMihonSource(item.mihonSourceInstances.get(sourceIndex), query, page);
                    Object mangaValue = searchPage.get("mangas");
                    if (!(mangaValue instanceof List<?>)) {
                        throw new IllegalStateException("Mihon search result did not contain a manga list.");
                    }
                    titles = new ArrayList<String>();
                    for (Object manga : (List<?>) mangaValue) {
                        if (manga instanceof Map<?, ?>) {
                            Object title = ((Map<?, ?>) manga).get("title");
                            if (title != null) titles.add(String.valueOf(title));
                        }
                    }
                }
                StringBuilder result = new StringBuilder("{\"ok\":true,\"items\":[");
                for (int i = 0; i < titles.size(); i++) {
                    if (i > 0) result.append(',');
                    result.append(MiniJson.quote(titles.get(i)));
                }
                result.append(']');
                if (searchPage != null) {
                    result.append(",\"mangas\":[");
                    List<?> mangas = (List<?>) searchPage.get("mangas");
                    for (int i = 0; i < mangas.size(); i++) {
                        if (i > 0) result.append(',');
                        Object record = mangas.get(i);
                        if (!(record instanceof Map<?, ?>)) {
                            throw new IllegalStateException("Mihon search returned an invalid manga record.");
                        }
                        Map<?, ?> manga = (Map<?, ?>) record;
                        result.append("{\"title\":").append(jsonValue(manga.get("title")))
                            .append(",\"url\":").append(jsonValue(manga.get("url")))
                            .append(",\"thumbnailUrl\":").append(jsonValue(manga.get("thumbnailUrl")))
                            .append(",\"author\":").append(jsonValue(manga.get("author")))
                            .append(",\"artist\":").append(jsonValue(manga.get("artist")))
                            .append(",\"description\":").append(jsonValue(manga.get("description")))
                            .append(",\"genre\":").append(jsonValue(manga.get("genre")))
                            .append(",\"status\":").append(jsonValue(manga.get("status"))).append('}');
                    }
                    result.append("],\"hasNextPage\":")
                        .append(Boolean.TRUE.equals(searchPage.get("hasNextPage")));
                }
                return result.append('}').toString();
            }
            if ("getMangaUpdate".equals(action)) {
                Loaded item = requireLoaded(required(fields, "extensionId"));
                Object source = requireMihonSource(item, fields.get("sourceId"));
                return mapJson(invokeMihonMap(source, required(fields, "mangaUrl"),
                    required(fields, "title"), fields.get("thumbnailUrl")));
            }
            if ("getChapterPages".equals(action)) {
                Loaded item = requireLoaded(required(fields, "extensionId"));
                Object source = requireMihonSource(item, fields.get("sourceId"));
                float number;
                long uploaded;
                try {
                    number = Float.parseFloat(valueOrDefault(fields.get("chapterNumber"), "-1"));
                    uploaded = Long.parseLong(valueOrDefault(fields.get("dateUpload"), "0"));
                } catch (NumberFormatException invalid) {
                    throw new IllegalArgumentException("Chapter number or upload date is invalid.");
                }
                List<?> pages = invokeMihonPages(source, required(fields, "chapterUrl"),
                    required(fields, "chapterName"), number, uploaded, fields.get("scanlator"));
                Map<String, Object> response = new LinkedHashMap<String, Object>();
                response.put("pages", pages);
                return mapJson(response);
            }
            if ("unloadExtension".equals(action)) return unload(required(fields, "extensionId"));
            throw new IllegalArgumentException("Unsupported host action: " + action);
        } catch (Exception error) {
            Throwable reported = error instanceof InvocationTargetException && error.getCause() != null
                ? error.getCause() : error;
            return "{\"ok\":false,\"error\":" + MiniJson.quote(
                reported.getMessage() == null ? reported.getClass().getSimpleName() : reported.getMessage()
            ) + "}";
        }
    }

    private static Object requireMihonSource(Loaded item, String requestedId) {
        if (item.fixtureExtension != null || item.mihonSourceInstances.isEmpty())
            throw new IllegalStateException("This operation requires a loaded Mihon source.");
        int index = 0;
        if (requestedId != null && !requestedId.trim().isEmpty()) {
            index = -1;
            for (int i = 0; i < item.mihonSources.size(); i++)
                if (requestedId.equals(item.mihonSources.get(i).id)) { index = i; break; }
            if (index < 0) throw new IllegalArgumentException("Loaded extension does not expose source ID: " + requestedId);
        }
        return item.mihonSourceInstances.get(index);
    }

    private static Map<String, Object> invokeMihonMap(Object source, String mangaUrl, String title, String thumbnailUrl) throws Exception {
        Class<?> api = Class.forName(MIHON_SOURCE_API, false, ExtensionHost.class.getClassLoader());
        Class<?> bridge = Class.forName("app.mangadownloader.runtime.MihonCoroutineBridge", true, ExtensionHost.class.getClassLoader());
        Object value = bridge.getMethod("getMangaUpdate", api, String.class, String.class, String.class)
            .invoke(null, source, mangaUrl, title, thumbnailUrl);
        if (!(value instanceof Map<?, ?>)) throw new IllegalStateException("Mihon bridge returned an invalid manga update.");
        Map<String, Object> result = new LinkedHashMap<String, Object>();
        for (Map.Entry<?, ?> e : ((Map<?, ?>) value).entrySet()) if (e.getKey() != null) result.put(String.valueOf(e.getKey()), e.getValue());
        return result;
    }

    private static List<?> invokeMihonPages(Object source, String url, String name, float number, long uploaded, String scanlator) throws Exception {
        Class<?> api = Class.forName(MIHON_SOURCE_API, false, ExtensionHost.class.getClassLoader());
        Class<?> bridge = Class.forName("app.mangadownloader.runtime.MihonCoroutineBridge", true, ExtensionHost.class.getClassLoader());
        Object value = bridge.getMethod("getChapterPages", api, String.class, String.class, Float.TYPE, Long.TYPE, String.class)
            .invoke(null, source, url, name, Float.valueOf(number), Long.valueOf(uploaded), scanlator);
        if (!(value instanceof List<?>)) throw new IllegalStateException("Mihon bridge returned an invalid page list.");
        return (List<?>) value;
    }

    private static String valueOrDefault(String value, String fallback) {
        return value == null || value.trim().isEmpty() ? fallback : value;
    }

    private static String mapJson(Object value) {
        if (value == null) return "null";
        if (value instanceof String || value instanceof Character) return MiniJson.quote(String.valueOf(value));
        if (value instanceof Number || value instanceof Boolean) return String.valueOf(value);
        if (value instanceof Map<?, ?>) {
            StringBuilder out = new StringBuilder("{"); boolean first = true;
            for (Map.Entry<?, ?> e : ((Map<?, ?>) value).entrySet()) {
                if (!first) out.append(','); first = false;
                out.append(MiniJson.quote(String.valueOf(e.getKey()))).append(':').append(mapJson(e.getValue()));
            }
            return out.append('}').toString();
        }
        if (value instanceof Iterable<?>) {
            StringBuilder out = new StringBuilder("["); boolean first = true;
            for (Object item : (Iterable<?>) value) {
                if (!first) out.append(','); first = false; out.append(mapJson(item));
            }
            return out.append(']').toString();
        }
        return MiniJson.quote(String.valueOf(value));
    }

    private static Map<String, Object> searchMihonSource(Object source, String query, int page) throws Exception {
        ClassLoader hostLoader = ExtensionHost.class.getClassLoader();
        final Class<?> sourceApi;
        final Class<?> bridge;
        try {
            sourceApi = Class.forName(MIHON_SOURCE_API, false, hostLoader);
            bridge = Class.forName("app.mangadownloader.runtime.MihonCoroutineBridge", true, hostLoader);
        } catch (ClassNotFoundException missing) {
            throw new UnsupportedOperationException(
                "Mihon coroutine bridge or Source API is not available in this host runtime.", missing
            );
        }

        Method search = bridge.getMethod("searchMangaPage", sourceApi, String.class, Integer.TYPE);
        Object result = search.invoke(null, source, query, Integer.valueOf(page));
        if (!(result instanceof Map<?, ?>)) {
            throw new IllegalStateException("Mihon coroutine bridge returned an invalid search page.");
        }
        Map<String, Object> normalized = new LinkedHashMap<String, Object>();
        for (Map.Entry<?, ?> entry : ((Map<?, ?>) result).entrySet()) {
            if (entry.getKey() != null) normalized.put(String.valueOf(entry.getKey()), entry.getValue());
        }
        return normalized;
    }

    private static String jsonValue(Object value) {
        return value == null ? "null" : MiniJson.quote(String.valueOf(value));
    }

    private static String load(String jarPath) throws Exception {
        ExtensionMetadata metadata = ExtensionMetadata.read(jarPath);
        if (!("1.3".equals(metadata.extensionLibrary) ||
              "1.4".equals(metadata.extensionLibrary) ||
              "1.5".equals(metadata.extensionLibrary) ||
              "1.6".equals(metadata.extensionLibrary))) {
            throw new IllegalArgumentException("This prototype currently accepts extension-lib 1.3–1.6 metadata only.");
        }

        URLClassLoader loader = new URLClassLoader(
            new URL[] { Paths.get(jarPath).toUri().toURL() },
            ExtensionHost.class.getClassLoader()
        );
        try {
            String entryName = metadata.extensionClass.isEmpty()
                ? metadata.extensionFactory : metadata.extensionClass;
            Class<?> type = Class.forName(entryName, true, loader);

            MangaExtension fixture = null;
            List<MihonSourceAdapter.SourceInfo> mihonSources = new ArrayList<MihonSourceAdapter.SourceInfo>();
            List<Object> mihonSourceInstances = new ArrayList<Object>();
            if (MangaExtension.class.isAssignableFrom(type)) {
                fixture = (MangaExtension) type.getDeclaredConstructor().newInstance();
            } else {
                mihonSourceInstances = MihonSourceAdapter.instantiateObjects(type, loader);
                mihonSources = MihonSourceAdapter.describeSources(mihonSourceInstances);
                if (mihonSources.isEmpty()) {
                    throw new IllegalArgumentException("Mihon entry point did not provide any sources.");
                }
            }

            String id = metadata.packageName;
            Loaded previous = loaded.put(id, new Loaded(
                metadata, loader, fixture, mihonSources, mihonSourceInstances
            ));
            if (previous != null) previous.classLoader.close();
            String displayName = fixture != null ? fixture.getName() : mihonSources.get(0).name;
            return "{\"ok\":true,\"extensionId\":" + MiniJson.quote(id) +
                ",\"name\":" + MiniJson.quote(displayName) +
                ",\"sourceCount\":" + (fixture != null ? 1 : mihonSources.size()) + "}";
        } catch (Exception error) {
            loader.close();
            throw error;
        }
    }

    private static String listSources() {
        StringBuilder result = new StringBuilder("{\"ok\":true,\"sources\":[");
        boolean first = true;
        for (Map.Entry<String, Loaded> entry : loaded.entrySet()) {
            Loaded item = entry.getValue();
            if (item.fixtureExtension != null) {
                if (!first) result.append(',');
                first = false;
                result.append("{\"extensionId\":").append(MiniJson.quote(entry.getKey()))
                    .append(",\"sourceId\":").append(MiniJson.quote(item.fixtureExtension.getSourceId()))
                    .append(",\"name\":").append(MiniJson.quote(item.fixtureExtension.getName()))
                    .append(",\"language\":\"en\",\"supportsLatest\":true}");
            } else {
                for (MihonSourceAdapter.SourceInfo source : item.mihonSources) {
                    if (!first) result.append(',');
                    first = false;
                    result.append("{\"extensionId\":").append(MiniJson.quote(entry.getKey()))
                        .append(",\"sourceId\":").append(MiniJson.quote(source.id))
                        .append(",\"name\":").append(MiniJson.quote(source.name))
                        .append(",\"language\":").append(MiniJson.quote(source.language))
                        .append(",\"supportsLatest\":").append(source.supportsLatest).append('}');
                }
            }
        }
        return result.append("]}").toString();
    }

    private static String unload(String id) throws Exception {
        Loaded item = loaded.remove(id);
        if (item == null) throw new IllegalArgumentException("Extension is not loaded: " + id);
        item.classLoader.close();
        return "{\"ok\":true}";
    }

    private static Loaded requireLoaded(String id) {
        Loaded item = loaded.get(id);
        if (item == null) throw new IllegalArgumentException("Extension is not loaded: " + id);
        return item;
    }

    private static String required(Map<String, String> fields, String key) {
        String value = fields.get(key);
        if (value == null || value.trim().isEmpty()) throw new IllegalArgumentException("Missing request field: " + key);
        return value;
    }

    private static String metadataJson(ExtensionMetadata m) {
        return "{\"ok\":true,\"packageName\":" + MiniJson.quote(m.packageName) +
            ",\"extensionClass\":" + MiniJson.quote(m.extensionClass) +
            ",\"extensionFactory\":" + MiniJson.quote(m.extensionFactory) +
            ",\"name\":" + MiniJson.quote(m.name) +
            ",\"version\":" + MiniJson.quote(m.version) +
            ",\"versionCode\":" + MiniJson.quote(m.versionCode) +
            ",\"extensionLibrary\":" + MiniJson.quote(m.extensionLibrary) +
            ",\"contentWarning\":" + MiniJson.quote(m.contentWarning) + "}";
    }
}
