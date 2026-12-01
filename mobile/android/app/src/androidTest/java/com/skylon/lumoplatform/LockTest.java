package com.skylon.lumoplatform;

import static androidx.test.espresso.Espresso.onView;
import static androidx.test.espresso.action.ViewActions.click;
import static androidx.test.espresso.action.ViewActions.closeSoftKeyboard;
import static androidx.test.espresso.action.ViewActions.replaceText;
import static androidx.test.espresso.assertion.ViewAssertions.matches;
import static androidx.test.espresso.matcher.ViewMatchers.isDisplayed;
import static androidx.test.espresso.matcher.ViewMatchers.withHint;
import static androidx.test.espresso.matcher.ViewMatchers.withText;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import android.content.Context;
import androidx.lifecycle.Lifecycle;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class LockTest {
    private Context context;

    @Before
    public void clearPreviewPin() {
        context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        assertTrue(context.getPackageName().endsWith(".preview"));
        assertTrue(context.getSharedPreferences("device-lock", Context.MODE_PRIVATE).edit().clear().commit());
        assertTrue(context.getSharedPreferences(LegalOnboarding.PREFS, Context.MODE_PRIVATE).edit().clear().commit());
    }

    @Test
    public void protectsWebViewAfterCreatingPinAndReturningFromBackground() {
        try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
            scenario.onActivity(activity -> assertFalse(activity.getBridge().getWebView().isShown()));
            onView(withHint(R.string.pin_hint)).perform(replaceText("438291"), closeSoftKeyboard());
            onView(withHint(R.string.pin_confirm)).perform(replaceText("438291"), closeSoftKeyboard());
            onView(withText(R.string.pin_save)).perform(click());
            onView(withText("SKYLON\nLEGAL CENTER")).check(matches(isDisplayed()));
            onView(withText("Принимаю условия публичной оферты")).perform(androidx.test.espresso.action.ViewActions.scrollTo(), click());
            onView(withText("Ознакомлен с политикой конфиденциальности")).perform(androidx.test.espresso.action.ViewActions.scrollTo(), click());
            onView(withText("Продолжить")).perform(androidx.test.espresso.action.ViewActions.scrollTo(), click());
            scenario.onActivity(activity -> assertTrue(activity.getBridge().getWebView().isShown()));
            onView(withText("SKYLON  ·  Competition Pack")).perform(click());
            onView(withText("LEGAL CENTER")).check(matches(isDisplayed()));
            onView(withText(android.R.string.ok)).perform(click());
            java.util.concurrent.CountDownLatch injected = new java.util.concurrent.CountDownLatch(1);
            scenario.onActivity(activity -> activity.getBridge().getWebView().evaluateJavascript(
                "window.skylonLegalApproved = true", value -> injected.countDown()));
            try {
                assertTrue(injected.await(5, java.util.concurrent.TimeUnit.SECONDS));
            } catch (InterruptedException exception) {
                Thread.currentThread().interrupt();
                throw new AssertionError(exception);
            }
            onView(withText("SKYLON  ·  Competition Pack")).perform(click());
            onView(withText("Competition Collection")).check(matches(isDisplayed()));
            scenario.onActivity(activity -> assertFalse(activity.getBridge().getWebView().isShown()));
            onView(withText("Смотреть кейсы")).perform(click());
            onView(withText("Кейсы Competition")).check(matches(isDisplayed()));
            onView(withText("Uncommon · 82,118%")).perform(androidx.test.espresso.action.ViewActions.scrollTo())
                .check(matches(isDisplayed()));
            androidx.test.espresso.Espresso.pressBack();
            scenario.onActivity(activity -> assertTrue(activity.getBridge().getWebView().isShown()));

            scenario.moveToState(Lifecycle.State.CREATED);
            scenario.moveToState(Lifecycle.State.RESUMED);
            scenario.onActivity(activity -> assertFalse(activity.getBridge().getWebView().isShown()));
            enterKeypadPin("000000");
            onView(withText(R.string.pin_open)).perform(androidx.test.espresso.action.ViewActions.scrollTo(), click());
            onView(withText(R.string.pin_invalid)).check(matches(isDisplayed()));
            enterKeypadPin("438291");
            onView(withText(R.string.pin_open)).perform(androidx.test.espresso.action.ViewActions.scrollTo(), click());
            scenario.onActivity(activity -> assertTrue(activity.getBridge().getWebView().isShown()));
        }
    }

    private void enterKeypadPin(String pin) {
        for (int index = 0; index < pin.length(); index++) {
            onView(withText(String.valueOf(pin.charAt(index)))).perform(
                androidx.test.espresso.action.ViewActions.scrollTo(), click());
        }
    }

    @Test
    public void persistsThrottlingAcrossLockInstances() throws Exception {
        DeviceLock lock = new DeviceLock(context);
        lock.create("627419".toCharArray(), false);
        for (int attempt = 0; attempt < 5; attempt++) {
            assertFalse(lock.verify("000000".toCharArray()));
        }
        DeviceLock reopened = new DeviceLock(context);
        assertTrue(reopened.remainingMillis() > 0);
        assertFalse(reopened.verify("627419".toCharArray()));
    }
}
