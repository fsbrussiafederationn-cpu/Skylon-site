package com.skylon.lumoplatform;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.io.IOException;
import java.io.InputStream;

final class CompetitionGallery extends FrameLayout {
    private static final String[] MEDALS = {"Bronze", "Silver", "Gold", "Elite Gold", "Diamond"};
    private static final String[] SKINS = {"Five-Seven Competitive", "TEC-9 Restored", "AKR Storm", "M4 Storm", "Butterfly Storm"};
    private static final int[] PRICES = {50, 100, 500, 899, 1999};
    private static final int[] COLORS = {0xff835139, 0xff4a5d75, 0xff8c6b27, 0xff674522, 0xff60518c};
    private final Runnable exit;
    private LinearLayout body;
    private boolean cases;

    CompetitionGallery(Context context, Runnable exit) {
        super(context);
        this.exit = exit;
        setClickable(true);
        setBackground(surface(0xff171629, 0xff0a0c12, 0));
        setVisibility(GONE);
    }

    void open() {
        setVisibility(VISIBLE);
        showCollection();
        announceForAccessibility("Competition Collection");
    }

    boolean close() {
        if (getVisibility() != VISIBLE) return false;
        setVisibility(GONE);
        removeAllViews();
        body = null;
        return true;
    }

    private void startPage(String title, String subtitle) {
        removeAllViews();
        LinearLayout shell = new LinearLayout(getContext());
        shell.setOrientation(LinearLayout.VERTICAL);
        addView(shell, new LayoutParams(-1, -1));
        LinearLayout top = new LinearLayout(getContext());
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(18), dp(10), dp(12), dp(8));
        TextView heading = text(title, 23, 0xfff7f0dc, true);
        top.addView(heading, new LinearLayout.LayoutParams(0, -2, 1));
        top.addView(button("Закрыть", exit));
        shell.addView(top);

        ScrollView scroll = new ScrollView(getContext());
        scroll.setFillViewport(true);
        shell.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        body = new LinearLayout(getContext());
        body.setOrientation(LinearLayout.VERTICAL);
        body.setPadding(dp(18), dp(8), dp(18), dp(24));
        scroll.addView(body, new ScrollView.LayoutParams(-1, -2));
        body.addView(text(subtitle, 14, 0xffc7bed0, false));
    }

    private void showCollection() {
        cases = false;
        startPage("Competition Collection", "Пять последовательных наборов · 3 548 ₽ за коллекцию");
        addNavigation();
        for (int i = 0; i < MEDALS.length; i++) {
            final int index = i;
            LinearLayout card = card(COLORS[i]);
            card.addView(text(roman(i) + "   " + MEDALS[i], 20, Color.WHITE, true));
            card.addView(image("medal-" + (i + 1), MEDALS[i], 104));
            card.addView(text(SKINS[i] + " · " + PRICES[i] + " ₽", 15, 0xfff5e5c4, false));
            card.addView(button("Состав набора", () -> showPack(index)));
        }
    }

    private void showPack(int index) {
        startPage(roman(index) + "   " + MEDALS[index], "Состав набора · " + PRICES[index] + " ₽");
        body.addView(button("К коллекции", this::showCollection));
        LinearLayout card = card(COLORS[index]);
        card.addView(text("Медаль " + MEDALS[index], 19, Color.WHITE, true));
        card.addView(image("medal-" + (index + 1), MEDALS[index], 150));
        card.addView(text(SKINS[index], 19, Color.WHITE, true));
        card.addView(image("skin-" + (index + 1), SKINS[index], 155));
        if (index > 0) card.addView(text("Требуется предыдущий набор: " + MEDALS[index - 1], 14, 0xffe6d4bb, false));
        card.addView(text("Продажи Competition ещё не открыты.", 14, 0xffe6d4bb, false));
    }

    private void showCases() {
        cases = true;
        startPage("Кейсы Competition", "Состав и объявленные шансы. Открытия пока недоступны.");
        addNavigation();
        LinearLayout fragments = card(0xff394662);
        fragments.addView(text("Fragments", 20, Color.WHITE, true));
        fragments.addView(image("fragments-box", "Коробка Fragments", 122));
        fragments.addView(text("10 G после запуска · сейчас доступен просмотр", 14, 0xffe6d4bb, false));
        String[] names = {"Uncommon", "Rare", "Epic", "Legendary", "Arcane", "Nameless"};
        String[] odds = {"82,118%", "12,62%", "4,73%", "0,47%", "0,06%", "0,002%"};
        String[] art = {"fragment-uncommon", "fragment-rare", null, "fragment-legendary", "fragment-arcane", "fragment-nameless"};
        for (int i = 0; i < names.length; i++) addItem(fragments, names[i] + " · " + odds[i], art[i]);
        LinearLayout gift = card(0xff6d3e42);
        gift.addView(text("Gift Box", 20, Color.WHITE, true));
        gift.addView(text("Цена и вероятности уточняются.", 14, 0xffe6d4bb, false));
        addItem(gift, "Desert Eagle Predator", "de-predator");
        addItem(gift, "AWM V2", "awm-v2");
        addItem(gift, "Charm V2", "charm-v2");
        addItem(gift, "Karambit Gold", "karambit-gold");
        addItem(gift, "G22 Relic", "g22-relic");
        addItem(gift, "AWM Treasure Hunter", "awm-treasure-hunter");
        addItem(gift, "Charm Black Spot", "charm-black-spot");
    }

    private void addItem(LinearLayout section, String name, String art) {
        LinearLayout row = new LinearLayout(getContext());
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setMinimumHeight(dp(54));
        if (art != null) {
            ImageView image = image(art, name, 48);
            row.addView(image, new LinearLayout.LayoutParams(dp(82), dp(48)));
        }
        TextView label = text(name, 15, 0xffeee5d9, false);
        label.setPadding(dp(8), 0, 0, 0);
        row.addView(label, new LinearLayout.LayoutParams(0, -2, 1));
        section.addView(row);
    }

    private void addNavigation() {
        Button navigation = cases ? button("К коллекции", this::showCollection) : button("Смотреть кейсы", this::showCases);
        body.addView(navigation);
    }

    private LinearLayout card(int accent) {
        LinearLayout result = new LinearLayout(getContext());
        result.setOrientation(LinearLayout.VERTICAL);
        result.setPadding(dp(14), dp(12), dp(14), dp(12));
        result.setBackground(surface(accent, 0xff181826, dp(18)));
        LinearLayout.LayoutParams size = new LinearLayout.LayoutParams(-1, -2);
        size.topMargin = dp(12);
        body.addView(result, size);
        return result;
    }

    private ImageView image(String key, String description, int height) {
        ImageView view = new ImageView(getContext());
        view.setLayoutParams(new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(height)));
        view.setScaleType(ImageView.ScaleType.FIT_CENTER);
        view.setContentDescription(description);
        try (InputStream input = getContext().getAssets().open("competition-art/" + key + ".webp")) {
            view.setImageDrawable(Drawable.createFromStream(input, key));
        } catch (IOException error) {
            android.util.Log.w("CompetitionGallery", "Artwork unavailable: " + key, error);
            view.setVisibility(GONE);
        }
        return view;
    }

    private Button button(String label, Runnable action) {
        Button view = new Button(getContext());
        view.setText(label);
        view.setAllCaps(false);
        view.setMinHeight(dp(48));
        view.setTextColor(0xffffebc7);
        view.setBackgroundTintList(ColorStateList.valueOf(0xff2e293b));
        view.setOnClickListener(v -> action.run());
        return view;
    }

    private TextView text(String value, int size, int color, boolean bold) {
        TextView view = new TextView(getContext());
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        if (bold) view.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        return view;
    }

    private GradientDrawable surface(int top, int bottom, int radius) {
        GradientDrawable drawable = new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{top,bottom});
        drawable.setCornerRadius(radius);
        return drawable;
    }

    private String roman(int index) {
        return new String[]{"I", "II", "III", "IV", "V"}[index];
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
