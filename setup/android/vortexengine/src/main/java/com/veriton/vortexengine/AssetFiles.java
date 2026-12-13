package com.veriton.vortexengine;

import java.io.*;
import java.util.Properties;
import java.util.zip.*;

/** Uses the APK central directory as the build manifest. Only used on the loading screen's thread. */
public final class AssetFiles {
    private static ZipFile apk;
    private static File root;
    private static boolean useNio;
    private static Properties next;
    private static final byte[] buffer = new byte[64 * 1024];

    private static void close() {
        if (apk != null) try { apk.close(); } catch (IOException ignored) {}
        apk = null;
        next = null;
    }

    // null asks Lime to handle packages without standard ZIP paths.
    public static String prepare(String path, String folder, String ids, boolean nio) {
        close();
        useNio = nio;
        try {
            root = new File(folder);
            File marker = new File(root, ".copied");
            Properties previous = new Properties();
            if (marker.isFile()) {
                try (InputStream in = new BufferedInputStream(new FileInputStream(marker))) {
                    previous.load(in);
                } catch (IOException | IllegalArgumentException invalid) {
                    previous.clear();
                }
            }
            apk = new ZipFile(path);
            next = new Properties();
            String[] names = ids.split("\n");
            for (String id : names) {
                ZipEntry entry = apk.getEntry("assets/" + id);
                if (entry == null) throw new IOException("Missing APK entry " + id);
                next.setProperty(id, entry.getSize() + ":" + entry.getCrc());
            }
            // Avoid two filesystem queries per asset on every normal launch.
            if (previous.equals(next) && new File(root, "assets/shared").isDirectory()) {
                close();
                return "";
            }
            StringBuilder pending = new StringBuilder();
            for (String id : names) {
                File target = new File(root, id);
                // Files outside the engine's asset trees are initial defaults owned by the user.
                if (target.isFile() && (!(id.startsWith("assets/") || id.startsWith("flixel/"))
                        || (next.getProperty(id).equals(previous.getProperty(id))
                            && target.length() == apk.getEntry("assets/" + id).getSize()))) continue;
                if (pending.length() != 0) pending.append('\n');
                pending.append(id);
            }
            if (pending.length() == 0) finish(true);
            else if (marker.exists() && previous.equals(next)) marker.delete();
            return pending.toString();
        } catch (Exception e) {
            close();
            return null;
        }
    }

    private static boolean replace(File tmp, File target) throws IOException {
        // Android 7 has POSIX rename but no java.nio.file yet.
        if (!useNio) return tmp.renameTo(target);
        try {
            java.nio.file.Files.move(tmp.toPath(), target.toPath(),
                    java.nio.file.StandardCopyOption.ATOMIC_MOVE, java.nio.file.StandardCopyOption.REPLACE_EXISTING);
            return true;
        } catch (java.nio.file.AtomicMoveNotSupportedException unsupported) {
            return tmp.renameTo(target);
        }
    }

    public static boolean copy(String id) {
        File tmp = null;
        try {
            if (apk == null || !next.containsKey(id)) return false;
            File target = new File(root, id);
            File parent = target.getParentFile();
            if (!parent.isDirectory() && !parent.mkdirs() && !parent.isDirectory()) return false;
            ZipEntry entry = apk.getEntry("assets/" + id);
            tmp = File.createTempFile(".vtx-", ".part", parent);
            CRC32 crc = new CRC32();
            try (InputStream in = apk.getInputStream(entry); OutputStream out = new FileOutputStream(tmp)) {
                int n;
                while ((n = in.read(buffer)) != -1) {
                    out.write(buffer, 0, n);
                    crc.update(buffer, 0, n);
                }
            }
            return tmp.length() == entry.getSize() && crc.getValue() == entry.getCrc() && replace(tmp, target);
        } catch (IOException e) {
            return false;
        } finally {
            if (tmp != null && tmp.exists()) tmp.delete();
        }
    }

    public static boolean finish(boolean success) {
        File tmp = null;
        try {
            if (!success || next == null) return false;
            tmp = File.createTempFile(".vtx-", ".part", root);
            try (OutputStream out = new BufferedOutputStream(new FileOutputStream(tmp))) {
                next.store(out, "Vortex APK assets");
            }
            return replace(tmp, new File(root, ".copied"));
        } catch (IOException e) {
            return false;
        } finally {
            close();
            if (tmp != null && tmp.exists()) tmp.delete();
        }
    }
}
