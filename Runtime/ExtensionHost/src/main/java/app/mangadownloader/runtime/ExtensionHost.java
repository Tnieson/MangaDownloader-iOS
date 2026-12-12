package app.mangadownloader.runtime;

import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public final class ExtensionHost {
    private static final Map<String, Loaded> loaded = new LinkedHashMap<String, Loaded>();

    private static final class Loaded {
        final ExtensionMetadata metadata;
        final URLClassLoader classLoader;
        final MangaExtension fixtureExtension;
        final List<MihonSourceAdapter.SourceInfo> mihonSources;

        Loaded(ExtensionMetadata metadata, URLClassLoader classLoader,
               MangaExtension fixtureExtension, List<MihonSourceAdapter.SourceInfo> mihonSources) {
            this.metadata = metadata;
            this.classLoader = classLoader;
            this.fixtureExtension = fixtureExtension;
            this.mihonSources = mihonSources;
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
                if (item.fixtureExtension == null) {
                    throw new UnsupportedOperationException(
                        "Real Mihon Source search requires the Kotlin coroutine bridge; source enumeration is available."
                    );
                }
                List<String> titles = item.fixtureExtension.search(required(fields, "query"));
                StringBuilder result = new StringBuilder("{\"ok\":true,\"items\":[");
                for (int i = 0; i < titles.size(); i++) {
                    if (i > 0) result.append(',');
                    result.append(MiniJson.quote(titles.get(i)));
                }
                return result.append("]}").toString();
            }
            if ("unloadExtension".equals(action)) return unload(required(fields, "extensionId"));
            throw new IllegalArgumentException("Unsupported host action: " + action);
        } catch (Exception error) {
            return "{\"ok\":false,\"error\":" + MiniJson.quote(
                error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage()
            ) + "}";
        }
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
            if (MangaExtension.class.isAssignableFrom(type)) {
                fixture = (MangaExtension) type.getDeclaredConstructor().newInstance();
            } else {
                mihonSources = MihonSourceAdapter.instantiate(type, loader);
                if (mihonSources.isEmpty()) {
                    throw new IllegalArgumentException("Mihon entry point did not provide any sources.");
                }
            }

            String id = metadata.packageName;
            Loaded previous = loaded.put(id, new Loaded(metadata, loader, fixture, mihonSources));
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