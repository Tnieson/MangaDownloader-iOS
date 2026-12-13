package app.mangadownloader.runtime;

import java.io.InputStream;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilderFactory;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/**
 * Reads the textual AndroidManifest.xml used by Mihon/Keiyoushi extension JARs.
 *
 * Metadata names intentionally match the manifest generator used by Keiyoushi:
 * tachiyomix.name, tachiyomi.extension.class, and tachiyomix.extensionLib.
 */
public final class ExtensionMetadata {
    private static final String ANDROID_NS = "http://schemas.android.com/apk/res/android";

    public final String packageName;
    public final String extensionClass;
    public final String extensionFactory;
    public final String name;
    public final String version;
    public final String versionCode;
    public final String extensionLibrary;
    public final String contentWarning;

    private ExtensionMetadata(String packageName, String extensionClass, String extensionFactory,
                              String name, String version, String versionCode,
                              String extensionLibrary, String contentWarning) {
        this.packageName = packageName;
        this.extensionClass = extensionClass;
        this.extensionFactory = extensionFactory;
        this.name = name;
        this.version = version;
        this.versionCode = versionCode;
        this.extensionLibrary = extensionLibrary;
        this.contentWarning = contentWarning;
    }

    public static ExtensionMetadata read(String jarPath) throws Exception {
        try (JarFile jar = new JarFile(jarPath)) {
            JarEntry entry = jar.getJarEntry("AndroidManifest.xml");
            if (entry == null) throw new IllegalArgumentException("JAR has no textual AndroidManifest.xml");
            try (InputStream input = jar.getInputStream(entry)) {
                DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
                factory.setNamespaceAware(true);
                factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
                factory.setFeature("http://xml.org/sax/features/external-general-entities", false);
                factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
                factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "");
                factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
                Document document = factory.newDocumentBuilder().parse(input);
                Element manifest = document.getDocumentElement();

                String packageName = manifest.getAttribute("package");
                String version = manifest.getAttributeNS(ANDROID_NS, "versionName");
                String versionCode = manifest.getAttributeNS(ANDROID_NS, "versionCode");
                String name = metadata(document, "tachiyomix.name");
                String extensionLibrary = metadata(document, "tachiyomix.extensionLib");
                String extensionClass = metadata(document, "tachiyomi.extension.class");
                String extensionFactory = metadata(document, "tachiyomi.extension.factory");
                String contentWarning = metadata(document, "tachiyomix.contentWarning");

                if (packageName.isEmpty()) throw new IllegalArgumentException("Extension manifest is missing package name");
                if (extensionClass.isEmpty() && extensionFactory.isEmpty()) {
                    throw new IllegalArgumentException("Extension manifest is missing its source class/factory metadata");
                }
                if (extensionLibrary.isEmpty()) {
                    throw new IllegalArgumentException("Extension manifest is missing tachiyomix.extensionLib");
                }
                return new ExtensionMetadata(packageName, extensionClass, extensionFactory,
                    name, version, versionCode, extensionLibrary, contentWarning);
            }
        }
    }

    private static String metadata(Document document, String key) {
        NodeList nodes = document.getElementsByTagName("meta-data");
        for (int i = 0; i < nodes.getLength(); i++) {
            Element element = (Element) nodes.item(i);
            String name = element.getAttributeNS(ANDROID_NS, "name");
            if (key.equals(name)) return element.getAttributeNS(ANDROID_NS, "value");
        }
        return "";
    }
}