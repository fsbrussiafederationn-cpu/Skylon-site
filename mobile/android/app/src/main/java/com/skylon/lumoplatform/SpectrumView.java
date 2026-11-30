package com.skylon.lumoplatform;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.media.audiofx.Visualizer;
import android.view.View;
import java.util.Arrays;

final class SpectrumView extends View {
    private final Path wave = new Path();
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float[] peaks = new float[32];
    private final float[] smooth = new float[32];
    private Visualizer capture;
    private int session;
    private int unavailableSession;

    SpectrumView(Context context) {
        super(context);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    void connect(int audioSession) {
        if (audioSession == session || audioSession != 0 && audioSession == unavailableSession) return;
        disconnect();
        if (audioSession == 0) return;
        try {
            capture = new Visualizer(audioSession);
            capture.setCaptureSize(Visualizer.getCaptureSizeRange()[1]);
            capture.setDataCaptureListener(new Visualizer.OnDataCaptureListener() {
                @Override public void onWaveFormDataCapture(Visualizer v, byte[] waveform, int rate) {}
                @Override public void onFftDataCapture(Visualizer v, byte[] fft, int rate) {
                    if (capture != v || rate <= 0 || fft.length < 4) return;
                    synchronized (peaks) {
                        int minBin = Math.max(1, Math.round(45f * fft.length * 1000f / rate));
                        int maxBin = Math.min(fft.length / 2 - 1, Math.round(7000f * fft.length * 1000f / rate));
                        for (int i = 0; i < peaks.length; i++) {
                            int from = (int) (minBin * Math.pow((double) maxBin / minBin, i / (double) peaks.length));
                            int to = (int) (minBin * Math.pow((double) maxBin / minBin, (i + 1d) / peaks.length));
                            float peak = 0;
                            for (int bin = from; bin <= to; bin++)
                                peak = Math.max(peak, (float) Math.hypot(fft[bin * 2], fft[bin * 2 + 1]));
                            peaks[i] = (float) Math.min(1, Math.log1p(peak) / Math.log(100));
                        }
                    }
                    postInvalidateOnAnimation();
                }
            }, Math.min(20000, Visualizer.getMaxCaptureRate()), false, true);
            if (capture.setEnabled(true) != Visualizer.SUCCESS) throw new IllegalStateException();
            session = audioSession;
        } catch (RuntimeException error) {
            disconnect();
            unavailableSession = audioSession;
        }
    }

    void disconnect() {
        if (capture != null) {
            Visualizer previous = capture;
            capture = null;
            previous.release();
        }
        session = 0;
        synchronized (peaks) {
            Arrays.fill(peaks, 0);
            Arrays.fill(smooth, 0);
        }
        invalidate();
    }

    @Override protected void onDraw(Canvas canvas) {
        float width = getWidth(), height = getHeight();
        if (width == 0 || height == 0) return;
        synchronized (peaks) {
            float bass = 0;
            for (int i = 0; i < peaks.length; i++) {
                smooth[i] += (peaks[i] - smooth[i]) * 0.32f;
                if (i < 5) bass += smooth[i] / 5;
            }
            paint.setShader(new RadialGradient(width / 2, height / 2, width / 2,
                (Math.round(bass * 85) << 24) | 0x7569e8, 0x007569e8, Shader.TileMode.CLAMP));
            canvas.drawRect(0, 0, width, height, paint);
            paint.setShader(new LinearGradient(0, 0, 0, height,
                new int[]{0xffe0e5ff, 0xff9a8afb, 0xff585eb5}, null, Shader.TileMode.CLAMP));
            float gap = width / peaks.length;
            for (int i = 0; i < peaks.length; i++) {
                float extent = height * (0.015f + 0.43f * smooth[i]);
                float center = (i + 0.5f) * gap;
                canvas.drawRoundRect(center - gap * .27f, height / 2 - extent, center + gap * .27f,
                    height / 2 + extent, gap / 2, gap / 2, paint);
            }
            paint.setShader(null);
            wave.reset();
            wave.moveTo(0, height / 2);
            for (int i = 0; i < smooth.length; i++) {
                float x = (i + .5f) * gap;
                float y = height / 2 + (i % 2 == 0 ? -1 : 1) * smooth[i] * height * .23f;
                wave.quadTo(x, y, x + gap / 2, height / 2);
            }
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(Math.max(1, gap * .12f));
            paint.setColor((Math.round(bass * 90) << 24) | 0xc4ccff);
            canvas.drawPath(wave, paint);
            paint.setStyle(Paint.Style.FILL);
        }
    }
}
