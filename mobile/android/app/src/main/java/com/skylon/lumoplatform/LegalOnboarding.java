package com.skylon.lumoplatform;

import android.app.Activity;
import android.app.Dialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.drawable.GradientDrawable;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import androidx.appcompat.app.AlertDialog;
import java.io.IOException;
import java.io.InputStream;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;

final class LegalOnboarding {
    static final String PREFS = "legal-onboarding";
    private static final String REVISION = "1.1";
    private static final String[] FILES = {"offer.txt", "privacy.txt", "consent.txt"};
    private static final String[] TITLES = {
        "Публичная оферта", "Политика конфиденциальности", "Согласие на обработку персональных данных"
    };

    private LegalOnboarding() {}

    static Dialog showIfNeeded(Activity activity, Runnable proceed) {
        SharedPreferences preferences = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        if (REVISION.equals(preferences.getString("read-local", ""))) {
            proceed.run();
            return null;
        }
        Dialog dialog = new Dialog(activity, android.R.style.Theme_Material_NoActionBar);
        dialog.setCancelable(false);
        ScrollView scroll = new ScrollView(activity);
        scroll.setFillViewport(true);
        scroll.setBackgroundColor(0xff111014);
        LinearLayout content = new LinearLayout(activity);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setFocusableInTouchMode(true);
        int pad = dp(activity, 24);
        content.setPadding(pad, pad, pad, pad);
        scroll.addView(content);
        TextView title = text(activity, "SKYLON\nLEGAL CENTER", 29, 0xffefd09a);
        content.addView(title);
        content.addView(text(activity, "Откройте документы перед входом. Подтверждения для аккаунта сохраняются через сервер.", 16, 0xffe4dcd1));
        for (int index = 0; index < FILES.length; index++) {
            final int document = index;
            Button button = glassButton(activity, TITLES[index]);
            button.setOnClickListener(view -> openDocument(activity, document));
            content.addView(button);
        }
        CheckBox offer = check(activity, "Принимаю условия публичной оферты");
        CheckBox privacy = check(activity, "Ознакомлен с политикой конфиденциальности");
        CheckBox consent = check(activity, "Даю согласие на обработку персональных данных (необязательно)");
        content.addView(offer);
        content.addView(privacy);
        content.addView(consent);
        TextView status = text(activity, "", 15, 0xffefd09a);
        content.addView(status);
        Button continueButton = glassButton(activity, "Продолжить");
        continueButton.setOnClickListener(view -> {
            if (!offer.isChecked() || !privacy.isChecked()) {
                status.setText("Подтвердите оферту и ознакомление с политикой.");
                return;
            }
            preferences.edit().putString("read-local", REVISION)
                .putBoolean("optional-choice", consent.isChecked()).apply();
            dialog.dismiss();
            proceed.run();
        });
        content.addView(continueButton);
        Button exit = glassButton(activity, "Отказаться и выйти");
        exit.setOnClickListener(view -> {
            dialog.dismiss();
            activity.finish();
        });
        content.addView(exit);
        dialog.setContentView(scroll);
        content.requestFocus();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN);
        }
        dialog.show();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
        }
        return dialog;
    }

    private static void openDocument(Activity activity, int index) {
        String body;
        try (InputStream input = activity.getAssets().open(FILES[index]);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[4096];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            body = new String(output.toByteArray(), StandardCharsets.UTF_8);
        } catch (IOException exception) {
            body = "Не удалось открыть документ.";
        }
        ScrollView scroll = new ScrollView(activity);
        TextView content = text(activity, body, 16, 0xffe9e1d6);
        int padding = dp(activity, 18);
        content.setPadding(padding, padding, padding, padding);
        scroll.setBackgroundColor(0xff17151b);
        scroll.addView(content);
        new AlertDialog.Builder(activity).setTitle(TITLES[index]).setView(scroll)
            .setPositiveButton("Закрыть", null).show();
    }

    static Button glassButton(Context activity, String label) {
        Button view = new Button(activity);
        view.setText(label);
        view.setAllCaps(false);
        view.setTextColor(0xfff8e9d6);
        view.setMinHeight(dp(activity, 52));
        GradientDrawable surface = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
            new int[]{0xff514637, 0xff2a262c, 0xff25212a});
        surface.setCornerRadius(dp(activity, 14));
        surface.setStroke(dp(activity, 1), 0xff80694d);
        view.setBackground(new android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(0x40fff0c9), surface, null));
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        params.topMargin = dp(activity, 8);
        view.setLayoutParams(params);
        return view;
    }

    private static CheckBox check(Activity activity, String label) {
        CheckBox checkbox = new CheckBox(activity);
        checkbox.setText(label);
        checkbox.setTextColor(0xfff1e9de);
        checkbox.setButtonTintList(android.content.res.ColorStateList.valueOf(0xffe4bf78));
        checkbox.setMinHeight(dp(activity, 48));
        return checkbox;
    }

    private static TextView text(Activity activity, String label, int size, int color) {
        TextView view = new TextView(activity);
        view.setText(label);
        view.setTextSize(size);
        view.setTextColor(color);
        return view;
    }

    private static int dp(Context activity, int amount) {
        return Math.round(amount * activity.getResources().getDisplayMetrics().density);
    }
}
