package ssmm.bootstrap;

import java.net.URL;
import java.net.URLClassLoader;

public class ModClassLoader extends URLClassLoader {
    public ModClassLoader(URL[] urls, ClassLoader parent) {
        super(urls, parent);
    }

    @Override
    protected Class<?> loadClass(String name, boolean resolve) throws ClassNotFoundException {
        synchronized (getClassLoadingLock(name)) {
            Class<?> clazz = findLoadedClass(name);
            if (clazz == null) {
                if (isSystemClass(name)) {
                    clazz = getParent().loadClass(name);
                } else {
                    try {
                        clazz = findClass(name);
                    } catch (ClassNotFoundException e) {
                        clazz = super.loadClass(name, false);
                    }
                }
            }
            if (resolve) {
                resolveClass(clazz);
            }
            return clazz;
        }
    }

    private static boolean isSystemClass(String name) {
        return name.startsWith("java.") ||
               name.startsWith("javax.") ||
               name.startsWith("jdk.") ||
               name.startsWith("sun.") ||
               name.startsWith("com.sun.") ||
               name.startsWith("org.w3c.") ||
               name.startsWith("org.xml.") ||
               name.startsWith("org.ietf.") ||
               name.startsWith("org.omg.");
    }
}
