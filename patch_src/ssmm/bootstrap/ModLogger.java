package ssmm.bootstrap;

import java.io.FileWriter;
import java.io.IOException;

public final class ModLogger {
    private static final String STARTUP_FILE = "mod_startup.txt";

    private ModLogger() {}

    public static void log(String message) {
        System.out.println(message);
        appendStartupFile(message);
    }

    private static void appendStartupFile(String message) {
        try (FileWriter writer = new FileWriter(STARTUP_FILE, true)) {
            writer.write(message);
            writer.write("\r\n");
        } catch (IOException ignored) {
        }
    }
}
