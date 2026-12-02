package com.skylon.lumoplatform;

import android.Manifest;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.net.Uri;
import android.content.Intent;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.Editable;
import android.text.TextWatcher;
import android.text.InputFilter;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.view.inputmethod.InputMethodManager;
import android.webkit.WebView;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import androidx.activity.OnBackPressedCallback;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.biometric.BiometricManager;
import androidx.biometric.BiometricPrompt;
import androidx.core.content.ContextCompat;
import androidx.core.graphics.Insets;
import androidx.core.splashscreen.SplashScreen;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import com.getcapacitor.BridgeActivity;
import java.io.IOException;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import com.getcapacitor.BridgeWebViewClient;
import com.getcapacitor.BridgeWebChromeClient;
import java.security.GeneralSecurityException;
import java.util.Arrays;
import javax.crypto.Cipher;

public class MainActivity extends BridgeActivity {
    private DeviceLock lock;
    private FrameLayout gate;
    private boolean unlocked;
    private boolean foreground;
    private PlatformOfflineView offline;
    private CompetitionGallery competitionGallery;
    private Button competitionEntry;
    private TextView biometricStatus;
    private BiometricPrompt biometricPrompt;
    private boolean automaticBiometricPending;
    private MusicPanel music;
    private boolean webAuthenticated;
    private boolean legacyWebUi;
    private int authEpoch;
    private int importingTrack = -1;
    private final Handler webObserver = new Handler(Looper.getMainLooper());
    private final Runnable observeLogin = this::checkWebLogin;
    private static final String ORIGIN = "https://skylon-orpin.vercel.app";
    private final androidx.activity.result.ActivityResultLauncher<String[]> audioPicker =
        registerForActivityResult(new ActivityResultContracts.OpenDocument(), uri -> {
            int track = importingTrack;
            importingTrack = -1;
            if (uri == null || track < 0 || music == null) return;
            try {
                getContentResolver().takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION);
                music.imported(track, uri);
            } catch (SecurityException exception) {
                android.widget.Toast.makeText(this, "Не удалось сохранить доступ к аудиофайлу",
                    android.widget.Toast.LENGTH_LONG).show();
            }
        });
    private final androidx.activity.result.ActivityResultLauncher<String[]> libraryPicker =
        registerForActivityResult(new ActivityResultContracts.OpenMultipleDocuments(), files -> {
            if (music == null || files.isEmpty()) return;
            java.util.List<Uri> accepted = new java.util.ArrayList<>();
            for (Uri uri : files) {
                try {
                    getContentResolver().takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    accepted.add(uri);
                } catch (SecurityException ignored) {
                    // A provider may not offer persistent read access.
                }
            }
            if (accepted.size() != files.size()) android.widget.Toast.makeText(this,
                "Некоторые файлы недоступны для постоянного доступа", android.widget.Toast.LENGTH_LONG).show();
            music.importLibrary(accepted);
        });

    void importMusicLibrary() { libraryPicker.launch(new String[]{"audio/*"}); }

    private final androidx.activity.result.ActivityResultLauncher<String> visualizerPermission =
        registerForActivityResult(new ActivityResultContracts.RequestPermission(), granted -> {
            if (music != null) music.setEffects(granted);
        });
    private final OnBackPressedCallback evolutionBack = new OnBackPressedCallback(true) {
        @Override public void handleOnBackPressed() {
            getBridge().getWebView().evaluateJavascript(
                "!!(window.skylonEvolutionCloseAdmin && window.skylonEvolutionCloseAdmin())", result -> {
                    if ("true".equals(result) || isFinishing()) return;
                    setEnabled(false);
                    try { getOnBackPressedDispatcher().onBackPressed(); }
                    finally { setEnabled(true); }
                });
        }
    };
    private final OnBackPressedCallback competitionBack = new OnBackPressedCallback(false) {
        @Override public void handleOnBackPressed() { closeCompetition(); }
    };
    private final OnBackPressedCallback musicBack = new OnBackPressedCallback(false) {
        @Override public void handleOnBackPressed() { if (music != null) music.collapse(); }
    };
    private final OnBackPressedCallback lockedBack = new OnBackPressedCallback(true) {
        @Override public void handleOnBackPressed() { finish(); }
    };
    private final androidx.activity.result.ActivityResultLauncher<String> pushPermission =
        registerForActivityResult(new ActivityResultContracts.RequestPermission(), granted -> {
            SkylonMessagingService.updateRegistration(this);
        });

    @Override
    public void onCreate(Bundle savedInstanceState) {
        SplashScreen splash = SplashScreen.installSplashScreen(this);
        splash.setOnExitAnimationListener(provider -> provider.getView().animate()
            .alpha(0f).setDuration(180).withEndAction(provider::remove).start());
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        super.onCreate(savedInstanceState);
        if (getBridge() == null) return;

        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        View root = findViewById(android.R.id.content);
        root.setBackgroundColor(ContextCompat.getColor(this, R.color.skylon_background));
        ViewCompat.setOnApplyWindowInsetsListener(root, (view, windowInsets) -> {
            Insets safe = windowInsets.getInsets(WindowInsetsCompat.Type.systemBars()
                | WindowInsetsCompat.Type.displayCutout() | WindowInsetsCompat.Type.ime());
            view.setPadding(safe.left, safe.top, safe.right, safe.bottom);
            return WindowInsetsCompat.CONSUMED;
        });

        WebView web = getBridge().getWebView();
        web.setBackgroundColor(ContextCompat.getColor(this, R.color.skylon_background));
        web.getSettings().setAllowFileAccess(false);
        web.setWebChromeClient(new BridgeWebChromeClient(getBridge()) {
            @Override public void onPermissionRequest(android.webkit.PermissionRequest request) {
                // The native spectrum permission does not authorize microphone capture in web pages.
                if (Arrays.asList(request.getResources()).contains(android.webkit.PermissionRequest.RESOURCE_AUDIO_CAPTURE)) {
                    request.deny();
                    return;
                }
                super.onPermissionRequest(request);
            }
        });
        if (savedInstanceState != null) importingTrack = savedInstanceState.getInt("importingTrack", -1);
        offline = new PlatformOfflineView(this, () -> web.loadUrl(ORIGIN + "/"));
        ((FrameLayout) root).addView(offline, new FrameLayout.LayoutParams(-1, -1));
        music = new MusicPanel(this, (FrameLayout) root);
        getOnBackPressedDispatcher().addCallback(this, musicBack);
        getOnBackPressedDispatcher().addCallback(this, evolutionBack);
        competitionEntry = new Button(this);
        competitionEntry.setText("SKYLON  ·  Competition Pack");
        competitionEntry.setAllCaps(false);
        competitionEntry.setTextColor(0xffffe8be);
        competitionEntry.setBackgroundColor(0xff242032);
        competitionEntry.setOnClickListener(view -> openCompetition());
        competitionEntry.setVisibility(View.GONE);
        ((FrameLayout) root).addView(competitionEntry, new FrameLayout.LayoutParams(-1, dp(48), Gravity.TOP));
        competitionGallery = new CompetitionGallery(this, this::closeCompetition);
        ((FrameLayout) root).addView(competitionGallery, new FrameLayout.LayoutParams(-1, -1));
        getOnBackPressedDispatcher().addCallback(this, competitionBack);
        gate = new FrameLayout(this);
        gate.setBackgroundResource(R.drawable.skylon_secure_background);
        ((FrameLayout) root).addView(gate, new FrameLayout.LayoutParams(-1, -1));
        getOnBackPressedDispatcher().addCallback(this, lockedBack);
        lock = new DeviceLock(this);
        showLock();
        installAndroidWebExperience();
        if (SkylonMessagingService.isConfigured(this)) SkylonMessagingService.createChannel(this);
    }

    @Override
    public void onStart() {
        super.onStart();
        foreground = true;
    }

    @Override
    protected void onPostResume() {
        super.onPostResume();
        if (automaticBiometricPending && foreground && !unlocked && biometricStatus != null) {
            automaticBiometricPending = false;
            authenticateBiometric(biometricStatus);
        }
    }

    @Override
    public void onStop() {
        foreground = false;
        if (gate != null) showLock();
        super.onStop();
    }

    private void showLock() {
        unlocked = false;
        closeCompetition();
        if (competitionEntry != null) competitionEntry.setVisibility(View.GONE);
        if (offline != null) offline.setUnlocked(false);
        cancelBiometricPrompt();
        biometricStatus = null;
        automaticBiometricPending = false;
        evolutionForeground(false);
        authEpoch++;
        webObserver.removeCallbacks(observeLogin);
        if (music != null) music.setAvailable(false);
        lockedBack.setEnabled(true);
        getBridge().getWebView().setVisibility(View.INVISIBLE);
        gate.setVisibility(View.VISIBLE);
        gate.removeAllViews();
        boolean setup = !lock.hasPin();
        boolean biometricAvailable = BiometricManager.from(this)
            .canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS;

        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        gate.addView(scroll, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setGravity(Gravity.CENTER);
        form.setPadding(dp(28), dp(24), dp(28), dp(24));
        form.setFocusableInTouchMode(true);
        scroll.addView(form, new ScrollView.LayoutParams(-1, -1));
        ImageView icon = new ImageView(this);
        icon.setImageResource(R.drawable.skylon_shield);
        form.addView(icon, new LinearLayout.LayoutParams(dp(80), dp(80)));
        TextView title = label(setup ? R.string.pin_setup : R.string.pin_unlock);
        title.setTextSize(28);
        title.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        title.setGravity(Gravity.CENTER);
        form.addView(title);
        EditText pin = pinInput(R.string.pin_hint);
        if (setup) form.addView(pin, fieldParams());
        else {
            TextView subtitle = label(R.string.pin_prompt);
            subtitle.setGravity(Gravity.CENTER);
            subtitle.setTextColor(0xffadb6cf);
            form.addView(subtitle, fieldParams());
            form.addView(pinPad(pin), fieldParams());
        }
        EditText confirmation = pinInput(R.string.pin_confirm);
        CheckBox biometric = new CheckBox(this);
        biometric.setText(R.string.bio_enable);
        biometric.setTextColor(Color.WHITE);
        if (setup) {
            form.addView(confirmation, fieldParams());
        }
        if (biometricAvailable && !lock.hasBiometric()) form.addView(biometric, fieldParams());
        TextView status = label(R.string.pin_help);
        status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        status.setGravity(Gravity.CENTER);
        status.setTextColor(0xffadb6cf);
        if (!setup) status.setText("");
        form.addView(status, fieldParams());

        Button submit = new Button(this);
        submit.setText(setup ? R.string.pin_save : R.string.pin_open);
        submit.setAllCaps(false);
        submit.setTextColor(Color.WHITE);
        submit.setBackground(keyBackground(0xff5653bc, 14));
        form.addView(submit, fieldParams());
        submit.setOnClickListener(view -> {
            if (lock.remainingMillis() > 0) {
                status.setText(getString(R.string.pin_wait, (lock.remainingMillis() + 999) / 1000));
                return;
            }
            char[] value = copyPin(pin);
            char[] repeated = setup ? copyPin(confirmation) : new char[0];
            try {
                if (!validPin(value)) {
                    status.setText(R.string.pin_help);
                } else if (setup && !Arrays.equals(value, repeated)) {
                    status.setText(R.string.pin_mismatch);
                } else if (setup) {
                    lock.create(value, biometricAvailable && biometric.isChecked());
                    unlock();
                } else if (lock.verify(value)) {
                    if (biometricAvailable && biometric.isChecked() && !lock.hasBiometric()) {
                        lock.enableBiometricAfterVerifiedPin();
                    }
                    unlock();
                } else if (lock.remainingMillis() > 0) {
                    status.setText(getString(R.string.pin_wait, (lock.remainingMillis() + 999) / 1000));
                } else {
                    status.setText(R.string.pin_invalid);
                }
            } catch (GeneralSecurityException | IOException exception) {
                status.setText(R.string.lock_error);
            } finally {
                Arrays.fill(value, '\0');
                Arrays.fill(repeated, '\0');
            }
        });

        if (!setup && lock.hasBiometric() && biometricAvailable) {
            Button bio = new Button(this);
            bio.setText(R.string.bio_unlock);
            bio.setAllCaps(false);
            bio.setTextColor(0xffdce4ff);
            bio.setMinHeight(dp(52));
            bio.setBackground(keyBackground(0xff24284d, 16));
            android.graphics.drawable.Drawable mark = ContextCompat.getDrawable(this, R.drawable.skylon_fingerprint);
            bio.setCompoundDrawablesRelativeWithIntrinsicBounds(mark, null, null, null);
            bio.setPadding(dp(14), 0, dp(14), 0);
            bio.setCompoundDrawablePadding(dp(8));
            biometricStatus = status;
            automaticBiometricPending = true;
            form.addView(bio, fieldParams());
            bio.setOnClickListener(view -> {
                view.performHapticFeedback(android.view.HapticFeedbackConstants.VIRTUAL_KEY);
                automaticBiometricPending = false;
                authenticateBiometric(status);
            });
        }
        if (!setup) {
            Button forgot = new Button(this);
            forgot.setText(R.string.pin_forgot);
            forgot.setAllCaps(false);
            forgot.setTextColor(0xffadb7ff);
            forgot.setBackgroundColor(Color.TRANSPARENT);
            forgot.setOnClickListener(view -> new androidx.appcompat.app.AlertDialog.Builder(this)
                .setTitle(R.string.pin_forgot).setMessage(R.string.pin_recovery)
                .setPositiveButton(android.R.string.ok, null).show());
            form.addView(forgot, fieldParams());
        }
        form.requestFocus();
    }

    private void cancelBiometricPrompt() {
        BiometricPrompt prompt = biometricPrompt;
        biometricPrompt = null;
        if (prompt != null) prompt.cancelAuthentication();
    }

    private void authenticateBiometric(TextView status) {
        if (biometricPrompt != null || unlocked || !foreground || !status.isAttachedToWindow()) return;
        try {
            Cipher cipher = lock.biometricCipher();
            BiometricPrompt prompt = new BiometricPrompt(this, ContextCompat.getMainExecutor(this),
                new BiometricPrompt.AuthenticationCallback() {
                    @Override public void onAuthenticationError(int code, CharSequence message) {
                        if (status != biometricStatus || biometricPrompt == null) return;
                        biometricPrompt = null;
                        if (code != BiometricPrompt.ERROR_NEGATIVE_BUTTON && code != BiometricPrompt.ERROR_USER_CANCELED
                            && code != BiometricPrompt.ERROR_CANCELED) status.setText(R.string.bio_error);
                    }

                    @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                        if (!foreground || unlocked || status != biometricStatus || biometricPrompt == null) return;
                        biometricPrompt = null;
                        if (result.getCryptoObject() == null || result.getCryptoObject().getCipher() == null) {
                            status.setText(R.string.bio_error);
                            return;
                        }
                        try {
                            result.getCryptoObject().getCipher().doFinal(new byte[1]);
                            lock.clearAttempts();
                            unlock();
                        } catch (GeneralSecurityException | IOException exception) {
                            status.setText(R.string.bio_error);
                        }
                    }
                });
            biometricPrompt = prompt;
            prompt.authenticate(new BiometricPrompt.PromptInfo.Builder()
                .setTitle(getString(R.string.bio_unlock))
                .setNegativeButtonText(getString(R.string.bio_cancel))
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .build(), new BiometricPrompt.CryptoObject(cipher));
        } catch (GeneralSecurityException | IOException | RuntimeException exception) {
            cancelBiometricPrompt();
            status.setText(R.string.bio_error);
        }
    }

    private void unlock() {
        if (!foreground || unlocked) return;
        unlocked = true;
        competitionEntry.setVisibility(legacyWebUi ? View.VISIBLE : View.GONE);
        updateWebMargins();
        if (offline != null) offline.setUnlocked(true);
        cancelBiometricPrompt();
        getSystemService(InputMethodManager.class).hideSoftInputFromWindow(gate.getWindowToken(), 0);
        gate.removeAllViews();
        gate.setVisibility(View.GONE);
        getBridge().getWebView().setVisibility(View.VISIBLE);
        lockedBack.setEnabled(false);
        evolutionForeground(true);
        checkWebLogin();
        configureNotifications();
    }

    private void configureNotifications() {
        if (!SkylonMessagingService.isConfigured(this)) return;
        android.content.SharedPreferences preferences = getSharedPreferences("notifications", MODE_PRIVATE);
        if (Build.VERSION.SDK_INT >= 33
            && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            && !preferences.getBoolean("permission_requested", false)) {
            preferences.edit().putBoolean("permission_requested", true).apply();
            pushPermission.launch(Manifest.permission.POST_NOTIFICATIONS);
            return;
        }
        if (Build.VERSION.SDK_INT < 33 && !preferences.getBoolean("permission_requested", false)) {
            new androidx.appcompat.app.AlertDialog.Builder(this)
                .setMessage(R.string.push_opt_in)
                .setPositiveButton(R.string.push_allow, (dialog, which) -> {
                    preferences.edit().putBoolean("permission_requested", true).putBoolean("opted_in", true).apply();
                    SkylonMessagingService.updateRegistration(this);
                })
                .setNegativeButton(R.string.push_decline, (dialog, which) ->
                    preferences.edit().putBoolean("permission_requested", true).apply())
                .show();
            return;
        }
        SkylonMessagingService.updateRegistration(this);
    }

    void requestMusicEffects(boolean enabled) {
        if (!enabled || ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
            == PackageManager.PERMISSION_GRANTED) music.setEffects(enabled);
        else visualizerPermission.launch(Manifest.permission.RECORD_AUDIO);
    }

    void importMusic(int index) {
        importingTrack = index;
        audioPicker.launch(new String[]{"audio/*"});
    }

    void setMusicWebHidden(boolean hidden) {
        musicBack.setEnabled(hidden);
        if (unlocked) {
            getBridge().getWebView().setVisibility(hidden || competitionBack.isEnabled() ? View.INVISIBLE : View.VISIBLE);
            competitionEntry.setVisibility(legacyWebUi && !hidden && !competitionBack.isEnabled()
                ? View.VISIBLE : View.GONE);
            updateWebMargins();
        }
    }

    private void openCompetition() {
        if (!legacyWebUi || !unlocked || competitionBack.isEnabled()) return;
        getBridge().getWebView().evaluateJavascript("window.skylonLegalApproved === true", result -> {
            if (!unlocked || !foreground || competitionBack.isEnabled()) return;
            if ("true".equals(result)) {
                openApprovedCompetition();
            } else {
                new androidx.appcompat.app.AlertDialog.Builder(this)
                    .setTitle("LEGAL CENTER")
                    .setMessage("Войдите и подтвердите актуальные документы, чтобы открыть Competition.")
                    .setPositiveButton(android.R.string.ok, null)
                    .show();
            }
        });
    }

    private void openApprovedCompetition() {
        competitionBack.setEnabled(true);
        competitionEntry.setVisibility(View.GONE);
        getBridge().getWebView().setVisibility(View.INVISIBLE);
        evolutionForeground(false);
        competitionGallery.open();
    }

    private void closeCompetition() {
        if (competitionGallery == null || !competitionGallery.close()) return;
        competitionBack.setEnabled(false);
        if (!unlocked) return;
        competitionEntry.setVisibility(View.VISIBLE);
        getBridge().getWebView().setVisibility(View.VISIBLE);
        updateWebMargins();
        evolutionForeground(true);
        competitionEntry.requestFocus();
    }

    @Override public void onSaveInstanceState(Bundle state) {
        super.onSaveInstanceState(state);
        state.putInt("importingTrack", importingTrack);
    }

    @Override public void onDestroy() {
        cancelBiometricPrompt();
        webObserver.removeCallbacksAndMessages(null);
        if (music != null) music.close();
        super.onDestroy();
    }

    private void installAndroidWebExperience() {
        String script;
        try {
            script = readAssetScript("skylon-android.js") + "\n" + readAssetScript("skylon-evolution.js")
                + "\n" + readAssetScript("skylon-competition.js");
        } catch (IOException exception) {
            android.util.Log.e("Skylon", "Android web assets unavailable", exception);
            return;
        }
        getBridge().setWebViewClient(new BridgeWebViewClient(getBridge()) {
            @Override public android.webkit.WebResourceResponse shouldInterceptRequest(
                    WebView view, android.webkit.WebResourceRequest request) {
                android.webkit.WebResourceResponse media = EvolutionMedia.load(getAssets(), request);
                return media != null ? media : super.shouldInterceptRequest(view, request);
            }
            @Override public void onPageStarted(WebView view, String url, android.graphics.Bitmap icon) {
                super.onPageStarted(view, url, icon);
                if (isSkylonOrigin(url)) {
                    offline.loading();
                    setLegacyWebUi(false);
                }
            }
            @Override public void onReceivedError(WebView view, android.webkit.WebResourceRequest request,
                    android.webkit.WebResourceError error) {
                super.onReceivedError(view, request, error);
                if (request.isForMainFrame() && isSkylonOrigin(request.getUrl().toString())) offline.unavailable();
            }
            @Override public void onReceivedHttpError(WebView view, android.webkit.WebResourceRequest request,
                    android.webkit.WebResourceResponse response) {
                super.onReceivedHttpError(view, request, response);
                if (request.isForMainFrame() && isSkylonOrigin(request.getUrl().toString())
                    && response.getStatusCode() >= 500) offline.unavailable();
            }
            @Override public void onPageFinished(WebView view, String url) {
                super.onPageFinished(view, url);
                if (!isSkylonHome(url)) return;
                // Keep the bundled UI available for a rollback to an older website.
                view.evaluateJavascript("(function(){return !!document.getElementById('auth-screen') "
                    + "&& !document.querySelector('meta[name=skylon-android-ui][content=web]');})()", result -> {
                        if (!"true".equals(result) || !url.equals(view.getUrl())) return;
                        setLegacyWebUi(true);
                        view.evaluateJavascript(script, ignored -> {
                            evolutionForeground(unlocked && foreground);
                            checkWebLogin();
                        });
                    });
            }
        });
    }

    private String readAssetScript(String name) throws IOException {
        try (InputStream input = getAssets().open(name);
             ByteArrayOutputStream bytes = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[4096];
            int count;
            while ((count = input.read(buffer)) != -1) bytes.write(buffer, 0, count);
            return new String(bytes.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    private void evolutionForeground(boolean active) {
        getBridge().getWebView().evaluateJavascript(
            "if(window.skylonEvolutionForeground)window.skylonEvolutionForeground(" + active + ");"
            + (active ? "" : "if(window.skylonEvolutionCloseAdmin)window.skylonEvolutionCloseAdmin();"), null);
    }

    private void setLegacyWebUi(boolean legacy) {
        if (legacyWebUi == legacy) return;
        legacyWebUi = legacy;
        if (!legacy) {
            authEpoch++;
            webObserver.removeCallbacks(observeLogin);
            updateMusicAuth(false);
        }
        competitionEntry.setVisibility(legacy && unlocked ? View.VISIBLE : View.GONE);
        updateWebMargins();
    }

    private boolean isSkylonOrigin(String address) {
        if (address == null) return false;
        Uri uri = Uri.parse(address);
        return "https".equals(uri.getScheme()) && "skylon-orpin.vercel.app".equals(uri.getHost())
            && (uri.getPort() == -1 || uri.getPort() == 443);
    }

    private boolean isSkylonHome(String address) {
        if (!isSkylonOrigin(address)) return false;
        String path = Uri.parse(address).getPath();
        return path == null || path.isEmpty() || "/".equals(path);
    }

    private void checkWebLogin() {
        webObserver.removeCallbacks(observeLogin);
        if (!legacyWebUi || !unlocked || !foreground || music == null) return;
        WebView web = getBridge().getWebView();
        if (!isSkylonHome(web.getUrl())) updateMusicAuth(false);
        else {
            int epoch = ++authEpoch;
            web.evaluateJavascript("(function(){var a=document.getElementById('app-screen');"
                + "return location.origin===" + org.json.JSONObject.quote(ORIGIN)
                + "&&a!==null&&a.classList.contains('active')})()", result -> {
                    if (unlocked && foreground && epoch == authEpoch) updateMusicAuth("true".equals(result));
                });
        }
        webObserver.postDelayed(observeLogin, 1000);
    }

    private void updateMusicAuth(boolean authenticated) {
        if (webAuthenticated && !authenticated) music.resetSession();
        webAuthenticated = authenticated;
        music.setAvailable(authenticated);
        updateWebMargins();
    }

    private void updateWebMargins() {
        View web = getBridge().getWebView();
        android.view.ViewGroup.LayoutParams params = web.getLayoutParams();
        if (params instanceof android.view.ViewGroup.MarginLayoutParams) {
            android.view.ViewGroup.MarginLayoutParams margins = (android.view.ViewGroup.MarginLayoutParams) params;
            int bottom = webAuthenticated ? dp(66) : 0;
            int top = legacyWebUi && unlocked && !competitionBack.isEnabled() && !musicBack.isEnabled() ? dp(48) : 0;
            if (margins.bottomMargin != bottom || margins.topMargin != top) {
                margins.bottomMargin = bottom;
                margins.topMargin = top;
                web.setLayoutParams(margins);
            }
        }
    }

    private LinearLayout pinPad(EditText field) {
        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        TextView dots = label(R.string.pin_empty_dots);
        dots.setTextSize(21);
        dots.setTextColor(0xffadb7ff);
        dots.setGravity(Gravity.CENTER);
        dots.setContentDescription(getString(R.string.pin_count, 0));
        panel.addView(dots, new LinearLayout.LayoutParams(-1, dp(42)));
        field.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {
                StringBuilder mask = new StringBuilder();
                for (int i = 0; i < Math.max(6, s.length()); i++) mask.append(i < s.length() ? "● " : "○ ");
                dots.setText(mask.toString().trim());
                dots.setContentDescription(getString(R.string.pin_count, s.length()));
            }
            @Override public void afterTextChanged(Editable text) {}
        });
        String[] keys = {"1","2","3","4","5","6","7","8","9","","0","⌫"};
        for (int offset = 0; offset < keys.length; offset += 3) {
            LinearLayout row = new LinearLayout(this);
            row.setGravity(Gravity.CENTER);
            for (int i = offset; i < offset + 3; i++) {
                String key = keys[i];
                Button button = new Button(this);
                button.setText(key);
                button.setTextSize(22);
                button.setTextColor(Color.WHITE);
                button.setPadding(0, 0, 0, 0);
                button.setMinWidth(0);
                button.setMinimumWidth(0);
                button.setBackground(keyBackground(0xff161c2d, 40));
                LinearLayout.LayoutParams size = new LinearLayout.LayoutParams(dp(54), dp(54));
                size.setMargins(dp(7), dp(4), dp(7), dp(4));
                row.addView(button, size);
                if (key.isEmpty()) button.setVisibility(View.INVISIBLE);
                else if ("⌫".equals(key)) {
                    button.setContentDescription(getString(R.string.pin_delete));
                    button.setOnClickListener(view -> {
                        Editable value = field.getText();
                        if (value.length() > 0) value.delete(value.length() - 1, value.length());
                    });
                } else button.setOnClickListener(view -> {
                    view.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP);
                    field.append(key);
                });
            }
            panel.addView(row);
        }
        return panel;
    }

    private GradientDrawable keyBackground(int color, int radius) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setColor(color);
        drawable.setCornerRadius(dp(radius));
        drawable.setStroke(dp(1), 0xff39415c);
        return drawable;
    }

    private EditText pinInput(int hint) {
        EditText field = new EditText(this);
        field.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_VARIATION_PASSWORD);
        field.setFilters(new InputFilter[] { new InputFilter.LengthFilter(12) });
        field.setHint(hint);
        field.setTextColor(Color.WHITE);
        field.setHintTextColor(0xffbec5d4);
        field.setSaveEnabled(false);
        field.setMinHeight(dp(48));
        field.setPadding(dp(14), dp(6), dp(14), dp(6));
        field.setBackground(keyBackground(0xff161c2d, 14));
        if (Build.VERSION.SDK_INT >= 26) field.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);
        return field;
    }

    private TextView label(int text) {
        TextView label = new TextView(this);
        label.setText(text);
        label.setTextColor(Color.WHITE);
        return label;
    }

    private LinearLayout.LayoutParams fieldParams() {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(Math.min(dp(300),
            getResources().getDisplayMetrics().widthPixels - dp(72)), -2);
        params.topMargin = dp(10);
        return params;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private static char[] copyPin(EditText field) {
        char[] value = new char[field.length()];
        field.getText().getChars(0, value.length, value, 0);
        field.getText().clear();
        return value;
    }

    private static boolean validPin(char[] value) {
        if (value.length < 6 || value.length > 12) return false;
        for (char digit : value) if (digit < '0' || digit > '9') return false;
        return true;
    }
}
