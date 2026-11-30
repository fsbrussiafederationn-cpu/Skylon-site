package com.skylon.lumoplatform;

import android.Manifest;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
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
import java.security.GeneralSecurityException;
import java.util.Arrays;
import javax.crypto.Cipher;

public class MainActivity extends BridgeActivity {
    private DeviceLock lock;
    private FrameLayout gate;
    private boolean unlocked;
    private boolean foreground;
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
        gate = new FrameLayout(this);
        gate.setBackgroundColor(ContextCompat.getColor(this, R.color.skylon_background));
        ((FrameLayout) root).addView(gate, new FrameLayout.LayoutParams(-1, -1));
        getOnBackPressedDispatcher().addCallback(this, lockedBack);
        lock = new DeviceLock(this);
        showLock();
        if (SkylonMessagingService.isConfigured(this)) SkylonMessagingService.createChannel(this);
    }

    @Override
    public void onStart() {
        super.onStart();
        foreground = true;
    }

    @Override
    public void onStop() {
        foreground = false;
        if (gate != null) showLock();
        super.onStop();
    }

    private void showLock() {
        unlocked = false;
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
        icon.setImageResource(R.drawable.skylon_icon);
        form.addView(icon, new LinearLayout.LayoutParams(dp(80), dp(80)));
        TextView title = label(setup ? R.string.pin_setup : R.string.pin_unlock);
        title.setTextSize(24);
        form.addView(title);
        EditText pin = pinInput(R.string.pin_hint);
        form.addView(pin, fieldParams());
        EditText confirmation = pinInput(R.string.pin_confirm);
        CheckBox biometric = new CheckBox(this);
        biometric.setText(R.string.bio_enable);
        biometric.setTextColor(Color.WHITE);
        if (setup) {
            form.addView(confirmation, fieldParams());
            if (biometricAvailable) form.addView(biometric, fieldParams());
        }
        TextView status = label(R.string.pin_help);
        status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        form.addView(status, fieldParams());

        Button submit = new Button(this);
        submit.setText(setup ? R.string.pin_save : R.string.pin_open);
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
            form.addView(bio, fieldParams());
            bio.setOnClickListener(view -> authenticateBiometric(status));
        }
        form.requestFocus();
    }

    private void authenticateBiometric(TextView status) {
        try {
            Cipher cipher = lock.biometricCipher();
            BiometricPrompt prompt = new BiometricPrompt(this, ContextCompat.getMainExecutor(this),
                new BiometricPrompt.AuthenticationCallback() {
                    @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                        if (!foreground || !status.isAttachedToWindow() || result.getCryptoObject() == null) return;
                        try {
                            result.getCryptoObject().getCipher().doFinal(new byte[1]);
                            lock.clearAttempts();
                            unlock();
                        } catch (GeneralSecurityException | IOException exception) {
                            status.setText(R.string.bio_error);
                        }
                    }
                });
            prompt.authenticate(new BiometricPrompt.PromptInfo.Builder()
                .setTitle(getString(R.string.bio_unlock))
                .setNegativeButtonText(getString(R.string.bio_cancel))
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .build(), new BiometricPrompt.CryptoObject(cipher));
        } catch (GeneralSecurityException | IOException exception) {
            status.setText(R.string.bio_error);
        }
    }

    private void unlock() {
        if (!foreground || unlocked) return;
        unlocked = true;
        getSystemService(InputMethodManager.class).hideSoftInputFromWindow(gate.getWindowToken(), 0);
        gate.removeAllViews();
        gate.setVisibility(View.GONE);
        getBridge().getWebView().setVisibility(View.VISIBLE);
        lockedBack.setEnabled(false);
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

    private EditText pinInput(int hint) {
        EditText field = new EditText(this);
        field.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_VARIATION_PASSWORD);
        field.setFilters(new InputFilter[] { new InputFilter.LengthFilter(12) });
        field.setHint(hint);
        field.setTextColor(Color.WHITE);
        field.setHintTextColor(0xffbec5d4);
        field.setSaveEnabled(false);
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
