package com.skylon.lumoplatform;

import static org.junit.Assert.assertEquals;

import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class PlatformOfflineViewTest {
    @Test public void showsFailureOnlyAfterUnlockAndAllowsRetry() {
        var instrumentation = InstrumentationRegistry.getInstrumentation();
        var retries = new AtomicInteger();
        instrumentation.runOnMainSync(() -> {
            var view = new PlatformOfflineView(instrumentation.getTargetContext(), retries::incrementAndGet);
            view.unavailable();
            assertEquals(View.GONE, view.getVisibility());

            view.setUnlocked(true);
            assertEquals(View.VISIBLE, view.getVisibility());
            var content = (LinearLayout) view.getChildAt(0);
            var button = (Button) content.getChildAt(content.getChildCount() - 1);
            button.performClick();
            assertEquals(1, retries.get());

            view.setUnlocked(false);
            assertEquals(View.GONE, view.getVisibility());
            view.loading();
            view.setUnlocked(true);
            assertEquals(View.GONE, view.getVisibility());
        });
    }
}
