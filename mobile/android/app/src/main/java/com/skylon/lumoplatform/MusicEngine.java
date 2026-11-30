package com.skylon.lumoplatform;

import android.content.Context;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

final class MusicEngine {
    static final String[][] TRACKS = {
        {"WhiteG", "ROUTINE"}, {"Lil Peep", "Save That Shit"}, {"SEREBRO", "Сломана"},
        {"Megazvers, Don Tobol, Edgars Bukovskis", "Bulletproof"},
        {"ICEGERGERT", "Мать императрица"}, {"madk1d", "так похуй"},
        {"madk1d", "ты че обиделась"}, {"тёмный принц", "подборка треков"},
        {"xxxmanera", "Скажи мне кто ты"}
    };
    private static final int FADE_MS = 420;
    private final Context context;
    private final SharedPreferences preferences;
    private final AudioManager audio;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final AudioAttributes attributes = new AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build();
    private final AudioManager.OnAudioFocusChangeListener listener = change -> onFocus(change);
    private final AudioFocusRequest request;
    private final Runnable refresh;
    private final List<Integer> queue = new ArrayList<>();
    private MediaPlayer player;
    private boolean ready;
    private boolean allowed;
    private boolean focused;
    private boolean resumeOnGain;
    private boolean manuallyPaused;
    private boolean transition;
    private int transitionId;
    private int track = -1;
    private float volume;
    private String status = "";
    private final Runnable tick = new Runnable() {
        @Override public void run() {
            if (playing() && !transition) {
                float in = Math.min(1f, position() / (float) FADE_MS);
                float out = Math.min(1f, Math.max(0, duration() - position()) / (float) FADE_MS);
                gain(Math.min(in, out));
            }
            refresh.run();
            if (playing()) handler.postDelayed(this, 80);
        }
    };

    MusicEngine(Context context, Runnable refresh) {
        this.context = context;
        this.refresh = refresh;
        preferences = context.getSharedPreferences("skylon-music", Context.MODE_PRIVATE);
        audio = context.getSystemService(AudioManager.class);
        request = Build.VERSION.SDK_INT >= 26 ? new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attributes).setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener(listener, handler).build() : null;
        volume = preferences.getFloat("volume", 0.65f);
    }

    boolean enabled() { return preferences.getBoolean("enabled", true); }
    boolean autoplay() { return preferences.getBoolean("autoplay", false); }
    boolean shuffle() { return preferences.getBoolean("shuffle", true); }
    boolean repeat() { return preferences.getBoolean("repeat", false); }
    boolean effects() { return preferences.getBoolean("effects", false); }
    boolean playing() { return player != null && ready && player.isPlaying(); }
    int position() { return ready ? player.getCurrentPosition() : 0; }
    int duration() { return ready ? player.getDuration() : 0; }
    int session() { return playing() ? player.getAudioSessionId() : 0; }
    int track() { return track; }
    float volume() { return volume; }
    String status() { return status; }
    int trackCount() { return TRACKS.length + preferences.getInt("libraryCount", 0); }
    String title(int index) {
        return preferences.getString("title_" + index, index < TRACKS.length ? TRACKS[index][1] : "Аудиофайл");
    }
    String artist(int index) {
        return preferences.getString("artist_" + index, index < TRACKS.length ? TRACKS[index][0] : "Неизвестный исполнитель");
    }
    boolean favorite(int index) { return preferences.getBoolean("favorite_" + index, false); }
    void toggleFavorite(int index) {
        preferences.edit().putBoolean("favorite_" + index, !favorite(index)).apply();
        refresh.run();
    }
    void appendTrack(Uri uri, String title, String artist) {
        for (int index = 0; index < trackCount(); index++) if (uri.equals(source(index))) return;
        int index = trackCount();
        preferences.edit().putString("source_" + index, uri.toString()).putString("title_" + index, title)
            .putString("artist_" + index, artist).putInt("libraryCount", index - TRACKS.length + 1).apply();
        queue.clear();
    }
    void refreshLibrary() { refresh.run(); maybeAutoplay(); }
    Uri source(int index) {
        String value = preferences.getString("source_" + index, null);
        return value == null ? null : Uri.parse(value);
    }

    void setPreference(String key, boolean value) {
        preferences.edit().putBoolean(key, value).apply();
        if ("shuffle".equals(key)) queue.clear();
        if ("enabled".equals(key) && !value) {
            pause(false);
            releasePlayer();
        }
        if (value && ("autoplay".equals(key) || "enabled".equals(key))) maybeAutoplay();
        refresh.run();
    }
    void setVolume(float value) {
        volume = value;
        preferences.edit().putFloat("volume", value).apply();
        gain(1f);
    }
    void setAllowed(boolean value) {
        if (allowed == value) return;
        allowed = value;
        if (value) maybeAutoplay();
        else pause(false);
    }
    void resetSession() {
        setAllowed(false);
        manuallyPaused = false;
        releasePlayer();
    }
    void importTrack(int index, Uri uri) {
        preferences.edit().putString("source_" + index, uri.toString()).apply();
        queue.clear();
        status = "";
        if (track == index) releasePlayer();
        refresh.run();
        maybeAutoplay();
    }
    void toggle() {
        if (!allowed || !enabled()) return;
        if (playing() || player != null && !ready) {
            pause(true);
            if (!ready) releasePlayer();
        } else {
            manuallyPaused = false;
            if (ready) startReady();
            else next(1);
        }
    }
    void choose(int index) {
        if (!allowed || !enabled() || source(index) == null) return;
        manuallyPaused = false;
        int sequence = ++transitionId;
        if (!playing()) {
            load(index);
            return;
        }
        transition = true;
        long started = android.os.SystemClock.uptimeMillis();
        handler.post(new Runnable() {
            @Override public void run() {
                if (sequence != transitionId) return;
                float remaining = 1f - (android.os.SystemClock.uptimeMillis() - started) / (float) FADE_MS;
                if (remaining <= 0 || !playing()) load(index);
                else {
                    gain(remaining);
                    handler.postDelayed(this, 32);
                }
            }
        });
    }
    void next(int direction) {
        int index = nextTrack(direction);
        if (index >= 0) choose(index);
        else {
            status = "Добавьте лицензированный аудиофайл из плейлиста";
            refresh.run();
        }
    }
    private int nextTrack(int direction) {
        if (shuffle() && direction > 0) {
            if (queue.isEmpty()) {
                for (int i = 0; i < trackCount(); i++) if (source(i) != null && i != track) queue.add(i);
                Collections.shuffle(queue);
            }
            if (!queue.isEmpty()) return queue.remove(0);
        }
        int start = track < 0 && direction > 0 ? -1 : Math.max(track, 0);
        int count = trackCount();
        for (int offset = 1; offset <= count; offset++) {
            int index = (start + direction * offset + count) % count;
            if (source(index) != null) return index;
        }
        return -1;
    }
    void seek(int millis) { if (ready) player.seekTo(millis); }
    private void maybeAutoplay() {
        if (allowed && enabled() && autoplay() && !manuallyPaused && !playing()) {
            if (ready) startReady();
            else if (player == null) next(1);
        }
    }
    private void load(int index) {
        releasePlayer();
        if (!allowed || !enabled()) return;
        track = index;
        status = "Загрузка…";
        MediaPlayer candidate = new MediaPlayer();
        player = candidate;
        try {
            candidate.setAudioAttributes(attributes);
            candidate.setDataSource(context, source(index));
            candidate.setOnPreparedListener(mp -> {
                if (player != mp) return;
                ready = true;
                status = "";
                if (allowed && !manuallyPaused) startReady();
                else refresh.run();
            });
            candidate.setOnCompletionListener(mp -> {
                if (player == mp && allowed) choose(repeat() ? track : nextTrack(1));
            });
            candidate.setOnErrorListener((mp, what, extra) -> {
                if (mp == player) failed();
                return true;
            });
            candidate.prepareAsync();
            refresh.run();
        } catch (IOException | RuntimeException error) {
            failed();
        }
    }
    private void failed() {
        releasePlayer();
        abandonFocus();
        status = "Файл недоступен. Выберите его снова.";
        refresh.run();
    }
    private void startReady() {
        if (!allowed || !enabled() || !ready) return;
        int result = Build.VERSION.SDK_INT >= 26 ? audio.requestAudioFocus(request)
            : audio.requestAudioFocus(listener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN);
        if (result != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            status = "Аудиофокус недоступен";
            refresh.run();
            return;
        }
        focused = true;
        status = "";
        gain(0f);
        player.start();
        handler.removeCallbacks(tick);
        handler.post(tick);
    }
    private void onFocus(int change) {
        if (!focused) return;
        if (change == AudioManager.AUDIOFOCUS_GAIN) {
            if (resumeOnGain && allowed && !manuallyPaused && ready) startReady();
            resumeOnGain = false;
        } else if (change == AudioManager.AUDIOFOCUS_LOSS) {
            pause(true);
        } else {
            resumeOnGain = playing();
            if (playing()) player.pause();
            transitionId++;
            transition = false;
            handler.removeCallbacks(tick);
            refresh.run();
        }
    }
    private void pause(boolean manual) {
        if (manual) manuallyPaused = true;
        resumeOnGain = false;
        if (playing()) player.pause();
        transitionId++;
        transition = false;
        handler.removeCallbacks(tick);
        abandonFocus();
        refresh.run();
    }
    private void abandonFocus() {
        if (!focused) return;
        focused = false;
        if (Build.VERSION.SDK_INT >= 26) audio.abandonAudioFocusRequest(request);
        else audio.abandonAudioFocus(listener);
    }
    private void gain(float envelope) {
        if (ready) player.setVolume(volume * envelope, volume * envelope);
    }
    private void releasePlayer() {
        transitionId++;
        transition = false;
        handler.removeCallbacks(tick);
        ready = false;
        if (player != null) player.release();
        player = null;
    }
    void close() {
        handler.removeCallbacksAndMessages(null);
        releasePlayer();
        abandonFocus();
    }
}
