package ssmm.bootstrap;

import java.io.File;
import java.io.FileWriter;
import java.io.IOException;
import java.lang.reflect.Method;
import java.net.MalformedURLException;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Enumeration;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.jar.Manifest;

public final class Bootstrap {
    private static final String MODS_DIR = "./mods";
    private static final String ORIGINAL_MAIN_ATTR = "SSMM-Original-Main";

    private Bootstrap() {}

    public static void main(String[] args) throws Exception {
        String jarPath = getJarPath();
        if (jarPath == null) {
            ModLogger.log("SSMM: Unable to resolve game jar path.");
            return;
        }

        String originalMain = null;
        try (JarFile jar = new JarFile(jarPath)) {
            Manifest manifest = jar.getManifest();
            if (manifest != null) {
                originalMain = manifest.getMainAttributes().getValue(ORIGINAL_MAIN_ATTR);
                if (isBlank(originalMain)) {
                    originalMain = manifest.getMainAttributes().getValue("Main-Class");
                }
            }
        }

        if (isBlank(originalMain)) {
            ModLogger.log("SSMM: Missing original Main-Class in manifest.");
            return;
        }

        File modsDir = new File(MODS_DIR);
        File[] mods = modsDir.listFiles((d, n) -> n.toLowerCase().endsWith(".jar"));
        if (mods == null) {
            mods = new File[0];
        }
        Arrays.sort(mods, (a, b) -> a.getName().compareToIgnoreCase(b.getName()));

        ModLogger.log("SSMM: Found " + mods.length + " mod jar(s): " + listNames(mods));
        logConflicts(mods);

        List<URL> urls = new ArrayList<>();
        for (File mod : mods) {
            try {
                urls.add(mod.toURI().toURL());
            } catch (MalformedURLException e) {
                ModLogger.log("SSMM: Bad mod URL, skipping: " + mod.getName());
            }
        }
        try {
            urls.add(new File(jarPath).toURI().toURL());
        } catch (MalformedURLException e) {
            ModLogger.log("SSMM: Bad game jar URL.");
        }

        ClassLoader parent = getParentClassLoader();
        ModClassLoader loader = new ModClassLoader(urls.toArray(new URL[0]), parent);
        Thread.currentThread().setContextClassLoader(loader);
        Class<?> mainClass = Class.forName(originalMain, true, loader);
        Method main = mainClass.getMethod("main", String[].class);
        main.invoke(null, (Object) args);
    }

    private static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }

    private static String getJarPath() {
        try {
            URL location = Bootstrap.class.getProtectionDomain().getCodeSource().getLocation();
            if (location == null) return null;
            return new File(location.toURI()).getPath();
        } catch (Exception e) {
            return null;
        }
    }

    private static ClassLoader getParentClassLoader() {
        try {
            Method method = ClassLoader.class.getMethod("getPlatformClassLoader");
            return (ClassLoader) method.invoke(null);
        } catch (Exception ignored) {
            return Bootstrap.class.getClassLoader();
        }
    }

    private static String listNames(File[] files) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < files.length; i++) {
            if (i > 0) sb.append(", ");
            sb.append(files[i].getName());
        }
        return sb.toString();
    }

    private static void logConflicts(File[] mods) {
        Map<String, String> firstOwner = new HashMap<>();
        for (File mod : mods) {
            try (JarFile jar = new JarFile(mod)) {
                Enumeration<JarEntry> entries = jar.entries();
                while (entries.hasMoreElements()) {
                    JarEntry entry = entries.nextElement();
                    if (entry.isDirectory()) continue;
                    String name = entry.getName();
                    if ("META-INF/MANIFEST.MF".equalsIgnoreCase(name)) continue;
                    String owner = firstOwner.get(name);
                    if (owner == null) {
                        firstOwner.put(name, mod.getName());
                    } else if (!owner.equals(mod.getName())) {
                        ModLogger.log("ModConflict: " + name + " provided by " + owner + " and " + mod.getName());
                    }
                }
            } catch (IOException e) {
                ModLogger.log("SSMM: Failed to read mod jar, skipping: " + mod.getName());
            }
        }
    }
}
