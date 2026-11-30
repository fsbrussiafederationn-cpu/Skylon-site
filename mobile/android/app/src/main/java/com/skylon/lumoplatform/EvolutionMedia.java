package com.skylon.lumoplatform;

import android.content.res.AssetFileDescriptor;
import android.content.res.AssetManager;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import java.io.ByteArrayInputStream;
import java.io.FilterInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

final class EvolutionMedia {
    private static final Pattern RANGE = Pattern.compile("bytes=(\\d+)-(\\d*)");

    private EvolutionMedia() {}

    static WebResourceResponse load(AssetManager assets, WebResourceRequest request) {
        android.net.Uri uri = request.getUrl();
        if (!"https".equals(uri.getScheme()) || !"skylon-orpin.vercel.app".equals(uri.getHost())
            || uri.getPort() != -1 && uri.getPort() != 443 || !"GET".equals(request.getMethod())) return null;
        String path = uri.getPath();
        if (path != null && path.matches("/__skylon_competition/[a-z0-9-]{1,48}\\.webp")) {
            try {
                String filename = path.substring(path.lastIndexOf('/') + 1);
                return new WebResourceResponse("image/webp", null, assets.open("competition-art/" + filename));
            } catch (IOException ignored) { return missing(); }
        }

        if ("/__skylon_evolution/home.jpg".equals(path)) {
            try {
                return new WebResourceResponse("image/jpeg", null, assets.open("evolution-home.jpg"));
            } catch (IOException ignored) { return missing(); }
        }
        if (!"/__skylon_evolution/home.mp4".equals(path)) return null;

        String requestedRange = null;
        for (Map.Entry<String, String> header : request.getRequestHeaders().entrySet())
            if ("Range".equalsIgnoreCase(header.getKey())) requestedRange = header.getValue();

        try (AssetFileDescriptor descriptor = assets.openFd("evolution-home.mp4")) {
            long length = descriptor.getLength();
            long start = 0, end = length - 1;
            Map<String, String> headers = new HashMap<>();
            headers.put("Accept-Ranges", "bytes");
            if (requestedRange != null) {
                Matcher matcher = RANGE.matcher(requestedRange);
                if (!matcher.matches()) return invalidRange(length);
                try {
                    start = Long.parseLong(matcher.group(1));
                    if (!matcher.group(2).isEmpty()) end = Math.min(end, Long.parseLong(matcher.group(2)));
                } catch (NumberFormatException ignored) { return invalidRange(length); }
                if (start > end) return invalidRange(length);
                headers.put("Content-Range", "bytes " + start + "-" + end + "/" + length);
            }
            long count = end - start + 1;
            headers.put("Content-Length", Long.toString(count));
            InputStream input = assets.open("evolution-home.mp4");
            try {
                long skip = start;
                while (skip > 0) {
                    long read = input.skip(skip);
                    if (read <= 0) throw new IOException("Invalid asset position");
                    skip -= read;
                }
            } catch (IOException exception) {
                input.close();
                throw exception;
            }
            return new WebResourceResponse("video/mp4", null, requestedRange == null ? 200 : 206,
                requestedRange == null ? "OK" : "Partial Content", headers, new LimitedInput(input, count));
        } catch (IOException ignored) { return missing(); }
    }

    private static WebResourceResponse invalidRange(long length) {
        return new WebResourceResponse("video/mp4", null, 416, "Range Not Satisfiable",
            java.util.Collections.singletonMap("Content-Range", "bytes */" + length), new ByteArrayInputStream(new byte[0]));
    }

    private static WebResourceResponse missing() {
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found",
            java.util.Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
    }

    private static final class LimitedInput extends FilterInputStream {
        private long remaining;

        LimitedInput(InputStream input, long count) { super(input); remaining = count; }

        @Override public int read() throws IOException {
            if (remaining == 0) return -1;
            int value = in.read();
            if (value >= 0) remaining--;
            return value;
        }

        @Override public int read(byte[] buffer, int offset, int count) throws IOException {
            if (count == 0) return 0;
            if (remaining == 0) return -1;
            int value = in.read(buffer, offset, (int) Math.min(remaining, count));
            if (value > 0) remaining -= value;
            return value;
        }
    }
}
