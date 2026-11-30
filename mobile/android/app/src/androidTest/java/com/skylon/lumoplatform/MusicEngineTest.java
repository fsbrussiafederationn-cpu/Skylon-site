package com.skylon.lumoplatform;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import android.content.Context;
import android.net.Uri;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class MusicEngineTest {
    @Test public void requiresAutoplayConsentAndStopsWhenLocked() throws Exception {
        var instrumentation = InstrumentationRegistry.getInstrumentation();
        Context context = instrumentation.getTargetContext();
        assertTrue(context.getPackageName().endsWith(".preview"));
        context.getSharedPreferences("skylon-music", Context.MODE_PRIVATE).edit().clear().commit();
        File audio = File.createTempFile("skylon-test", ".wav", context.getCacheDir());
        writeTone(audio);
        MusicEngine[] engine = new MusicEngine[1];
        CountDownLatch started = new CountDownLatch(1);
        try (ActivityScenario<MainActivity> activity = ActivityScenario.launch(MainActivity.class)) {
            instrumentation.runOnMainSync(() -> {
                engine[0] = new MusicEngine(context, () -> {
                    if (engine[0] != null && engine[0].playing()) started.countDown();
                });
                engine[0].importTrack(0, Uri.fromFile(audio));
                engine[0].setAllowed(true);
                assertFalse(engine[0].autoplay());
                assertFalse(engine[0].playing());
                engine[0].setPreference("autoplay", true);
            });
            assertTrue("Imported WAV should play after consent", started.await(20, TimeUnit.SECONDS));
            instrumentation.runOnMainSync(() -> {
                engine[0].setAllowed(false);
                assertFalse(engine[0].playing());
            });
        } finally {
            instrumentation.runOnMainSync(() -> { if (engine[0] != null) engine[0].close(); });
            context.getSharedPreferences("skylon-music", Context.MODE_PRIVATE).edit().clear().commit();
            audio.delete();
        }
    }

    @Test public void decodesBundledOfflineCatalog() throws Exception {
        var instrumentation = InstrumentationRegistry.getInstrumentation();
        Context context = instrumentation.getTargetContext();
        MusicEngine[] engine = new MusicEngine[1];
        instrumentation.runOnMainSync(() -> engine[0] = new MusicEngine(context, () -> {}));
        int tracks = 0;
        try {
            for (int index = 0; index < engine[0].trackCount(); index++) {
                Uri uri = engine[0].source(index);
                if (uri == null || !"skylon-asset".equals(uri.getScheme())) continue;
                try (var asset = MusicEngine.openTrackAsset(context, uri)) {
                    var reader = new android.media.MediaMetadataRetriever();
                    try {
                        reader.setDataSource(asset.getFileDescriptor(), asset.getStartOffset(), asset.getLength());
                        String duration = reader.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION);
                        assertTrue(duration != null && Long.parseLong(duration) > 0);
                        assertTrue(!engine[0].title(index).isEmpty() && !engine[0].artist(index).isEmpty());
                    } finally {
                        reader.release();
                    }
                }
                tracks++;
            }
            org.junit.Assert.assertEquals(13, tracks);
        } finally {
            instrumentation.runOnMainSync(() -> engine[0].close());
        }
    }

    private void writeTone(File audio) throws Exception {
        int sampleRate = 16000;
        int samples = sampleRate * 4;
        int bytes = samples * 2;
        ByteBuffer wav = ByteBuffer.allocate(bytes + 44).order(ByteOrder.LITTLE_ENDIAN);
        wav.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(bytes + 36);
        wav.put("WAVEfmt ".getBytes(StandardCharsets.US_ASCII)).putInt(16);
        wav.putShort((short) 1).putShort((short) 1).putInt(sampleRate).putInt(sampleRate * 2);
        wav.putShort((short) 2).putShort((short) 16);
        wav.put("data".getBytes(StandardCharsets.US_ASCII)).putInt(bytes);
        for (int i = 0; i < samples; i++) {
            wav.putShort((short) (Math.sin(i * 2 * Math.PI * 110 / sampleRate) * 2500));
        }
        try (FileOutputStream output = new FileOutputStream(audio)) {
            output.write(wav.array());
        }
    }
}
