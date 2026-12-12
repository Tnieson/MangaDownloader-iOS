package app.mangadownloader.runtime;

import java.io.InputStream;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilderFactory;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/** Reads the textual AndroidManifest.xml used by TachiyomiX extension JARs. */
public final class ExtensionMetadata {
    public final String packageName;
    public final String extensionClass;
    public final String name;
    public final String version;
    public final String extensionLibrary;

    private ExtensionMetadata(String packageName, String extensionClass,
                              String name, String version, String extensionLibrary) {
        this.packageName = packageName;
        this.extensionClass = extensionClass;
        this.name = name;
        this.version = version;
        this.extensionLibrary = extensionLibrary;
    }

    public static ExtensionMetadata read(String jarPath) throws Exception {
        try (JarFile jar = new JarFile(jarPath)) {
            JarEntry entry = jar.getJarEntry("AndroidManifest.xml");
            if (entry == null) throw new IllegalArgumentException("JAR has no textual AndroidManifest.xml");
            try (InputStream input = jar.getInputStream(entry)) {
                DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
                factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
                factory.setFeature("http://xml.org/sax/features/external-general-entities", false);
                factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
                factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "");
                factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
                Document document = factory.newDocumentBuilder().parse(input);
                Element manifest = document.getDocumentElement();
                String packageName = manifest.getAttribute("package");
                String name = metadata(document, "tachiyomi.extension.name");
                String version = metadata(document, "tachiyomi.extension.version");
                String extensionLibrary = metadata(document, "tachiyomi.extension-lib");
                String extensionClass = metadata(document, "tachiyomi.extension.class");
                if (packageName.isEmpty()) throw new IllegalArgumentException("Extension manifest is missing package name");
                if (extensionClass.isEmpty()) throw new IllegalArgumentException("Extension manifest is missing tachiyomi.extension.class");
                return new ExtensionMetadata(packageName, extensionClass, name, version, extensionLibrary);
            }
        }
    }

    private static String metadata(Document document, String key) {
        NodeList nodes = document.getElementsByTagName("meta-data");
        for (int i = 0; i < nodes.getLength(); i++) {
            Element element = (Element) nodes.item(i);
            String name = element.getAttribute("android:name");
            if (key.equals(name)) return element.getAttribute("android:value");
        }
        return "";
    }
}