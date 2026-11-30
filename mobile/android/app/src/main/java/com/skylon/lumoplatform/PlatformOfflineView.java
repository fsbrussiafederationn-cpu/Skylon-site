package com.skylon.lumoplatform;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

final class PlatformOfflineView extends FrameLayout {
    private boolean unlocked;
    private boolean failed;

    PlatformOfflineView(Context context, Runnable retry) {
        super(context);
        setBackgroundResource(R.drawable.skylon_secure_background);
        setClickable(true);
        setVisibility(GONE);

        LinearLayout content = new LinearLayout(context);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setGravity(Gravity.CENTER_HORIZONTAL);
        content.setPadding(dp(24), dp(20), dp(24), dp(20));
        addView(content, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER));

        ImageView emblem = new ImageView(context);
        emblem.setImageResource(R.drawable.skylon_icon);
        content.addView(emblem, new LinearLayout.LayoutParams(dp(84), dp(84)));

        TextView heading = new TextView(context);
        heading.setText(R.string.platform_offline_title);
        heading.setTextColor(Color.WHITE);
        heading.setTextSize(25);
        heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        heading.setGravity(Gravity.CENTER);
        heading.setAccessibilityLiveRegion(ACCESSIBILITY_LIVE_REGION_POLITE);
        content.addView(heading);

        TextView message = new TextView(context);
        message.setText(R.string.platform_offline_detail);
        message.setTextColor(0xffb5c0db);
        message.setTextSize(15);
        message.setGravity(Gravity.CENTER);
        message.setPadding(0, dp(12), 0, dp(24));
        content.addView(message);

        Button button = new Button(context);
        button.setText(R.string.platform_offline_retry);
        button.setTextColor(Color.WHITE);
        button.setAllCaps(false);
        button.setMinHeight(dp(48));
        button.setPadding(dp(22), 0, dp(22), 0);
        GradientDrawable surface = new GradientDrawable();
        surface.setColor(0xff5b57bc);
        surface.setCornerRadius(dp(14));
        button.setBackground(surface);
        button.setBackgroundTintList(ColorStateList.valueOf(0xff5b57bc));
        button.setOnClickListener(view -> retry.run());
        content.addView(button, new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT));
    }

    void setUnlocked(boolean unlocked) {
        this.unlocked = unlocked;
        render();
    }

    void loading() {
        failed = false;
        render();
    }

    void unavailable() {
        failed = true;
        render();
    }

    private void render() {
        setVisibility(unlocked && failed ? VISIBLE : GONE);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
