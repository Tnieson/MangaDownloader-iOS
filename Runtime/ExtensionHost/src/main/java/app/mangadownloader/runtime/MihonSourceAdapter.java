package app.mangadownloader.runtime;

import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * Reflective adapter for Mihon entry points.
 * The API interfaces must be owned by the host parent classloader.
 */
public final class MihonSourceAdapter {
    private static final String SOURCE_API = "eu.kanade.tachiyomi.source.Source";
    private static final String FACTORY_API = "eu.kanade.tachiyomi.source.SourceFactory";

    public static final class SourceInfo {
        public final String id;
        public final String name;
        public final String language;
        public final boolean supportsLatest;

        SourceInfo(String id, String name, String language, boolean supportsLatest) {
            this.id = id;
            this.name = name;
            this.language = language;
            this.supportsLatest = supportsLatest;
        }
    }

    private MihonSourceAdapter() {}

    public static List<SourceInfo> instantiate(Class<?> entryClass, ClassLoader extensionLoader) throws Exception {
        return describeSources(instantiateObjects(entryClass, extensionLoader));
    }

    public static List<Object> instantiateObjects(Class<?> entryClass, ClassLoader extensionLoader) throws Exception {
        Object entry = entryClass.getDeclaredConstructor().newInstance();
        ClassLoader hostLoader = MihonSourceAdapter.class.getClassLoader();
        Class<?> sourceApi = optionalHostApi(SOURCE_API, hostLoader);
        Class<?> factoryApi = optionalHostApi(FACTORY_API, hostLoader);

        if (sourceApi == null) {
            throw new IllegalStateException(
                "The host runtime is missing the Mihon Source API. Extension-bundled API copies are not accepted."
            );
        }

        if (sourceApi.isInstance(entry)) {
            return Collections.singletonList(entry);
        }

        if (factoryApi != null && factoryApi.isInstance(entry)) {
            Object result = factoryApi.getMethod("createSources").invoke(entry);
            if (!(result instanceof List<?>)) {
                throw new IllegalArgumentException("Mihon SourceFactory.createSources() did not return a List");
            }
            List<Object> sources = new ArrayList<Object>();
            for (Object source : (List<?>) result) {
                if (!sourceApi.isInstance(source)) {
                    throw new IllegalArgumentException("SourceFactory returned an object that does not implement the host Mihon Source API");
                }
                sources.add(source);
            }
            return sources;
        }

        throw new IllegalArgumentException(
            "Entry point does not implement the host eu.kanade.tachiyomi.source.Source or SourceFactory API."
        );
    }

    public static List<SourceInfo> describeSources(List<Object> sourceObjects) throws Exception {
        List<SourceInfo> sources = new ArrayList<SourceInfo>();
        for (Object source : sourceObjects) sources.add(describe(source));
        return sources;
    }

    private static Class<?> optionalHostApi(String name, ClassLoader hostLoader) {
        try {
            return Class.forName(name, false, hostLoader);
        } catch (ClassNotFoundException missing) {
            return null;
        }
    }

    private static SourceInfo describe(Object source) throws Exception {
        Class<?> type = source.getClass();
        String id = String.valueOf(property(type, source, "id"));
        String name = String.valueOf(property(type, source, "name"));
        Object languageValue = optionalProperty(type, source, "language");
        if (languageValue == null || languageValue.toString().isEmpty()) {
            languageValue = optionalProperty(type, source, "lang");
        }
        String language = languageValue == null ? "und" : String.valueOf(languageValue);
        Object latest = optionalProperty(type, source, "supportsLatest");
        boolean supportsLatest = latest instanceof Boolean && ((Boolean) latest).booleanValue();
        return new SourceInfo(id, name, language, supportsLatest);
    }

    private static Object property(Class<?> type, Object target, String name) throws Exception {
        Object value = optionalProperty(type, target, name);
        if (value == null) throw new IllegalArgumentException("Mihon Source is missing property: " + name);
        return value;
    }

    private static Object optionalProperty(Class<?> type, Object target, String name) throws Exception {
        String getter = "get" + Character.toUpperCase(name.charAt(0)) + name.substring(1);
        try {
            Method method = type.getMethod(getter);
            return method.invoke(target);
        } catch (NoSuchMethodException missing) {
            return null;
        }
    }
}
