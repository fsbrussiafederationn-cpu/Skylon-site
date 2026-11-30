package com.skylon.lumoplatform;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import androidx.appcompat.app.AlertDialog;
import androidx.core.content.ContextCompat;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class MusicPanel {
    private final MainActivity activity;
    private final MusicEngine engine;
    private final FrameLayout container;
    private final LinearLayout mini;
    private final SpectrumView spectrum;
    private final Button open;
    private final Button toggle;
    private final ExecutorService artworkExecutor = Executors.newSingleThreadExecutor();
    private ScrollView full;
    private TextView title;
    private TextView artist;
    private TextView progress;
    private TextView status;
    private ImageView artwork;
    private Button play;
    private SeekBar timeline;
    private Uri renderedArtwork;
    private boolean seeking;
    private boolean available;

    MusicPanel(MainActivity activity, FrameLayout container) {
        this.activity = activity;
        this.container = container;
        engine = new MusicEngine(activity, this::render);
        mini = new LinearLayout(activity);
        mini.setGravity(Gravity.CENTER_VERTICAL);
        mini.setPadding(dp(12), dp(3), dp(8), dp(3));
        mini.setBackground(background(0xff171b30, 16));
        open = button("♫  SKYLON Music", this::expand);
        open.setSingleLine();
        mini.addView(open, new LinearLayout.LayoutParams(0, dp(48), 1));
        toggle = button("▶", engine::toggle);
        mini.addView(toggle, new LinearLayout.LayoutParams(dp(56), dp(48)));
        FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        params.setMargins(dp(10), 0, dp(10), dp(8));
        container.addView(mini, params);
        mini.setVisibility(View.GONE);
        spectrum = new SpectrumView(activity);
    }

    void setAvailable(boolean available) {
        this.available = available;
        engine.setAllowed(available);
        if (!available) collapse();
        render();
    }
    void resetSession() { engine.resetSession(); }
    void imported(int index, Uri uri) { engine.importTrack(index, uri); }
    void setEffects(boolean enabled) {
        engine.setPreference("effects", enabled);
        if (!enabled) spectrum.disconnect();
    }
    boolean collapse() {
        if (full == null) return false;
        ((LinearLayout) full.getChildAt(0)).removeView(spectrum);
        container.removeView(full);
        activity.setMusicWebHidden(false);
        full = null;
        seeking = false;
        spectrum.disconnect();
        render();
        return true;
    }
    boolean expanded() { return full != null; }

    private void expand() {
        if (!available || full != null) return;
        full = new ScrollView(activity);
        activity.setMusicWebHidden(true);
        full.setBackgroundResource(R.drawable.skylon_secure_background);
        full.setFillViewport(true);
        LinearLayout column = new LinearLayout(activity);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setPadding(dp(18), dp(12), dp(18), dp(22));
        full.addView(column, new ScrollView.LayoutParams(-1, -2));
        LinearLayout top = new LinearLayout(activity);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.addView(button("⌄", this::collapse), new LinearLayout.LayoutParams(dp(48), dp(48)));
        TextView heading = label("SKYLON MUSIC ENGINE", 17, true);
        top.addView(heading, new LinearLayout.LayoutParams(0, -2, 1));
        top.addView(button("⚙", this::settings), new LinearLayout.LayoutParams(dp(48), dp(48)));
        column.addView(top);
        column.addView(spectrum, new LinearLayout.LayoutParams(-1, dp(130)));
        LinearLayout row = new LinearLayout(activity);
        row.setGravity(Gravity.CENTER_VERTICAL);
        artwork = new ImageView(activity);
        artwork.setScaleType(ImageView.ScaleType.CENTER_CROP);
        artwork.setBackground(background(0xff242752, 16));
        artwork.setClipToOutline(true);
        row.addView(artwork, new LinearLayout.LayoutParams(dp(70), dp(70)));
        LinearLayout metadata = new LinearLayout(activity);
        metadata.setOrientation(LinearLayout.VERTICAL);
        metadata.setPadding(dp(14), 0, 0, 0);
        title = label("", 22, true);
        artist = label("", 15, false);
        metadata.addView(title);
        metadata.addView(artist);
        row.addView(metadata, new LinearLayout.LayoutParams(0, -2, 1));
        column.addView(row);
        timeline = new SeekBar(activity);
        timeline.setProgressTintList(android.content.res.ColorStateList.valueOf(0xffa598ff));
        timeline.setContentDescription("Позиция воспроизведения");
        timeline.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar bar, int value, boolean user) {}
            @Override public void onStartTrackingTouch(SeekBar bar) { seeking = true; }
            @Override public void onStopTrackingTouch(SeekBar bar) { engine.seek(bar.getProgress()); seeking = false; }
        });
        column.addView(timeline);
        progress = label("", 13, false);
        column.addView(progress);
        LinearLayout controls = new LinearLayout(activity);
        controls.setGravity(Gravity.CENTER);
        controls.addView(button("⏮", () -> engine.next(-1)), new LinearLayout.LayoutParams(dp(60), dp(56)));
        play = button("▶", engine::toggle);
        play.setBackground(background(0xff5c57c1, 26));
        controls.addView(play, new LinearLayout.LayoutParams(dp(72), dp(56)));
        controls.addView(button("⏭", () -> engine.next(1)), new LinearLayout.LayoutParams(dp(60), dp(56)));
        column.addView(controls);
        TextView volumeLabel = label("Громкость", 14, false);
        column.addView(volumeLabel);
        SeekBar volume = new SeekBar(activity);
        volume.setMax(100);
        volume.setProgress(Math.round(engine.volume() * 100));
        volume.setContentDescription("Громкость");
        volume.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar bar, int value, boolean user) {
                if (user) engine.setVolume(value / 100f);
            }
            @Override public void onStartTrackingTouch(SeekBar bar) {}
            @Override public void onStopTrackingTouch(SeekBar bar) {}
        });
        column.addView(volume);
        status = label("", 14, false);
        column.addView(status);
        column.addView(button("Открыть плейлист", this::playlist));
        container.addView(full, new FrameLayout.LayoutParams(-1, -1));
        renderedArtwork = null;
        artwork.setImageResource(R.drawable.skylon_icon);
        render();
    }

    private void settings() {
        LinearLayout choices = new LinearLayout(activity);
        choices.setOrientation(LinearLayout.VERTICAL);
        choices.setPadding(dp(20), 0, dp(20), 0);
        setting(choices, "Музыка включена", engine.enabled(), checked -> engine.setPreference("enabled", checked));
        setting(choices, "Автовоспроизведение после входа", engine.autoplay(), checked -> engine.setPreference("autoplay", checked));
        setting(choices, "Случайный порядок", engine.shuffle(), checked -> engine.setPreference("shuffle", checked));
        setting(choices, "Повтор композиции", engine.repeat(), checked -> engine.setPreference("repeat", checked));
        setting(choices, "Визуализатор · анализ звука плеера", engine.effects(), activity::requestMusicEffects);
        new AlertDialog.Builder(activity).setTitle("Настройки музыки").setView(choices)
            .setPositiveButton("Готово", null).show();
    }
    private interface SettingChange { void accept(boolean checked); }

    private void setting(LinearLayout choices, String title, boolean checked, SettingChange change) {
        CheckBox box = new CheckBox(activity);
        box.setText(title);
        box.setChecked(checked);
        box.setMinHeight(dp(48));
        box.setOnCheckedChangeListener((view, value) -> change.accept(value));
        choices.addView(box);
    }

    private void playlist() {
        String[] names = new String[MusicEngine.TRACKS.length];
        for (int i = 0; i < names.length; i++) {
            names[i] = MusicEngine.TRACKS[i][1] + " · " + MusicEngine.TRACKS[i][0]
                + (engine.source(i) == null ? "" : " ✓");
        }
        new AlertDialog.Builder(activity).setTitle("Плейлист SKYLON")
            .setItems(names, (dialog, index) -> trackOptions(index)).setNegativeButton("Закрыть", null).show();
    }
    private void trackOptions(int index) {
        AlertDialog.Builder dialog = new AlertDialog.Builder(activity).setTitle(MusicEngine.TRACKS[index][1])
            .setMessage(MusicEngine.TRACKS[index][0])
            .setNegativeButton("Выбрать аудиофайл", (ignored, which) -> activity.importMusic(index))
            .setNeutralButton("Найти в Apple Music", (ignored, which) -> openProvider(index));
        if (engine.source(index) != null) dialog.setPositiveButton("Воспроизвести", (ignored, which) -> engine.choose(index));
        dialog.show();
    }
    private void openProvider(int index) {
        String query = MusicEngine.TRACKS[index][0] + " " + MusicEngine.TRACKS[index][1];
        Uri uri = Uri.parse("https://music.apple.com/us/search").buildUpon().appendQueryParameter("term", query).build();
        try {
            activity.startActivity(new Intent(Intent.ACTION_VIEW, uri));
        } catch (android.content.ActivityNotFoundException exception) {
            android.widget.Toast.makeText(activity, "Браузер недоступен", android.widget.Toast.LENGTH_SHORT).show();
        }
    }

    private void render() {
        if (mini == null) return;
        mini.setVisibility(available && full == null ? View.VISIBLE : View.GONE);
        int index = engine.track();
        String track = index < 0 ? "SKYLON Music" : MusicEngine.TRACKS[index][1];
        String performer = index < 0 ? "Добавьте файлы в плейлист" : MusicEngine.TRACKS[index][0];
        open.setText("♫  " + track);
        toggle.setText(engine.playing() ? "Ⅱ" : "▶");
        toggle.setContentDescription(engine.playing() ? "Пауза" : "Воспроизвести");
        toggle.setEnabled(engine.enabled());
        if (full == null) return;
        title.setText(track);
        artist.setText(performer);
        play.setText(engine.playing() ? "Ⅱ" : "▶");
        play.setContentDescription(engine.playing() ? "Пауза" : "Воспроизвести");
        play.setEnabled(engine.enabled());
        int duration = engine.duration();
        timeline.setEnabled(duration > 0);
        if (!seeking) {
            timeline.setMax(Math.max(1, duration));
            timeline.setProgress(engine.position());
        }
        progress.setText(format(engine.position()) + "  /  " + format(duration));
        String message = engine.enabled() ? engine.status() : "Музыка отключена";
        status.setText(message);
        status.setVisibility(message.isEmpty() ? View.GONE : View.VISIBLE);
        updateArtwork(index < 0 ? null : engine.source(index));
        boolean visualize = engine.effects() && ContextCompat.checkSelfPermission(activity,
            Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
        spectrum.setVisibility(visualize ? View.VISIBLE : View.GONE);
        spectrum.connect(visualize ? engine.session() : 0);
    }
    private void updateArtwork(Uri uri) {
        if (java.util.Objects.equals(renderedArtwork, uri)) return;
        renderedArtwork = uri;
        ImageView target = artwork;
        target.setImageResource(R.drawable.skylon_icon);
        if (uri == null) return;
        artworkExecutor.execute(() -> {
            Bitmap bitmap = null;
            MediaMetadataRetriever reader = new MediaMetadataRetriever();
            try {
                reader.setDataSource(activity, uri);
                byte[] bytes = reader.getEmbeddedPicture();
                if (bytes != null && bytes.length <= 8_000_000) {
                    BitmapFactory.Options options = new BitmapFactory.Options();
                    options.inJustDecodeBounds = true;
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.length, options);
                    options.inSampleSize = Math.max(1, Integer.highestOneBit(Math.max(options.outWidth, options.outHeight) / 350));
                    options.inJustDecodeBounds = false;
                    bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.length, options);
                }
            } catch (RuntimeException ignored) {
                // Missing artwork does not prevent playback.
            } finally {
                try { reader.release(); } catch (Exception ignored) {}
            }
            Bitmap result = bitmap;
            activity.runOnUiThread(() -> {
                if (result != null && full != null && artwork == target && uri.equals(renderedArtwork)) target.setImageBitmap(result);
            });
        });
    }
    void close() {
        spectrum.disconnect();
        engine.close();
        artworkExecutor.shutdownNow();
    }

    private static String format(int millis) {
        return String.format(Locale.ROOT, "%d:%02d", millis / 60000, millis / 1000 % 60);
    }
    private Button button(String label, Runnable action) {
        Button button = new Button(activity);
        button.setText(label);
        button.setAllCaps(false);
        button.setTextColor(0xffdce1ff);
        button.setBackgroundColor(Color.TRANSPARENT);
        button.setOnClickListener(view -> action.run());
        return button;
    }
    private TextView label(String content, int size, boolean bold) {
        TextView view = new TextView(activity);
        view.setText(content);
        view.setTextSize(size);
        view.setTextColor(bold ? Color.WHITE : 0xffb1bad5);
        if (bold) view.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        return view;
    }
    private GradientDrawable background(int color, int radius) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(color);
        shape.setCornerRadius(dp(radius));
        return shape;
    }
    private int dp(int value) { return Math.round(value * activity.getResources().getDisplayMetrics().density); }
}
