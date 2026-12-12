package app.mangadownloader.runtime;

import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.Paths;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Small host prototype. The JSON boundary is intended to remain stable when
 * the fixture contract is replaced by the approved Mihon source API.
 */
public final class ExtensionHost {
    private static final Map<String, Loaded> loaded = new LinkedHashMap<String, Loaded>();

    private static final class Loaded {
        final ExtensionMetadata metadata;
        final URLClassLoader classLoader;
        final MangaExtension extension;

        Loaded(ExtensionMetadata metadata, URLClassLoader classLoader, MangaExtension extension) {
            this.metadata = metadata;
            this.classLoader = classLoader;
            this.extension = extension;
        }
    }

    private ExtensionHost() {}

    public static synchronized String dispatch(String request) {
        try {
            Map<String, String> fields = MiniJson.parseObject(request);
            String action = required(fields, "action");
            if ("ping".equals(action)) return "{\"ok\":true,\"runtime\":\"fixture-host\"}";
            if ("inspectExtension".equals(action)) {
                ExtensionMetadata metadata = ExtensionMetadata.read(required(fields, "jarPath"));
                return metadataJson(metadata);
            }
            if ("loadExtension".equals(action)) return load(required(fields, "jarPath"));
            if ("listSources".equals(action)) return listSources();
            if ("searchManga".equals(action)) {
                Loaded item = requireLoaded(required(fields, "extensionId"));
                List<String> titles = item.extension.search(required(fields, "query"));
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
            return "{\"ok\":false,\"error\":" + MiniJson.quote(error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage()) + "}";
        }
    }

    private static String load(String jarPath) throws Exception {
        ExtensionMetadata metadata = ExtensionMetadata.read(jarPath);
        if (!("1.3".equals(metadata.extensionLibrary) ||
              "1.4".equals(metadata.extensionLibrary) ||
              "1.5".equals(metadata.extensionLibrary) ||
              "1.6".equals(metadata.extensionLibrary))) {
            throw new IllegalArgumentException("Fixture host metadata gate accepts extension-lib 1.3–1.6 only; this is not a real compatibility guarantee");
        }
        URLClassLoader loader = new URLClassLoader(
            new URL[] { Paths.get(jarPath).toUri().toURL() },
            MangaExtension.class.getClassLoader()
        );
        try {
            Class<?> type = Class.forName(metadata.extensionClass, true, loader);
            if (!MangaExtension.class.isAssignableFrom(type)) {
                throw new IllegalArgumentException("Fixture class does not implement the prototype MangaExtension contract");
            }
            MangaExtension extension = (MangaExtension) type.newInstance();
            String id = metadata.packageName;
            Loaded previous = loaded.put(id, new Loaded(metadata, loader, extension));
            if (previous != null) previous.classLoader.close();
            return "{\"ok\":true,\"extensionId\":" + MiniJson.quote(id) +
                ",\"name\":" + MiniJson.quote(extension.getName()) + "}";
        } catch (Exception error) {
            loader.close();
            throw error;
        }
    }

    private static String listSources() {
        StringBuilder result = new StringBuilder("{\"ok\":true,\"sources\":[");
        boolean first = true;
        for (Map.Entry<String, Loaded> entry : loaded.entrySet()) {
            if (!first) result.append(',');
            first = false;
            result.append("{\"extensionId\":").append(MiniJson.quote(entry.getKey()))
                .append(",\"sourceId\":").append(MiniJson.quote(entry.getValue().extension.getSourceId()))
                .append(",\"name\":").append(MiniJson.quote(entry.getValue().extension.getName())).append('}');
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