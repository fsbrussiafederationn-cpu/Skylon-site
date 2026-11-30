package com.skylon.lumoplatform;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.util.Log;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;
import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;

public class SkylonMessagingService extends FirebaseMessagingService {
    private static final String CHANNEL = "skylon_updates";
    private static final String TOPIC = "skylon_updates_v1";

    static boolean isConfigured(Context context) {
        return !FirebaseApp.getApps(context).isEmpty();
    }

    static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = new NotificationChannel(CHANNEL,
                context.getString(R.string.push_channel), NotificationManager.IMPORTANCE_DEFAULT);
            context.getSystemService(NotificationManager.class).createNotificationChannel(channel);
        }
    }

    private static boolean notificationsAllowed(Context context) {
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
            && (Build.VERSION.SDK_INT >= 33 || context.getSharedPreferences("notifications", MODE_PRIVATE)
                .getBoolean("opted_in", false));
    }

    static void updateRegistration(Context context) {
        if (!isConfigured(context)) return;
        FirebaseMessaging messaging = FirebaseMessaging.getInstance();
        if (notificationsAllowed(context)) {
            messaging.setAutoInitEnabled(true);
            messaging.subscribeToTopic(TOPIC).addOnFailureListener(error ->
                Log.w("SkylonPush", "Could not subscribe to the updates topic"));
        } else {
            boolean wasEnabled = messaging.isAutoInitEnabled();
            messaging.setAutoInitEnabled(false);
            if (wasEnabled) messaging.unsubscribeFromTopic(TOPIC);
        }
    }

    @Override
    public void onNewToken(String token) {
        if (notificationsAllowed(this)) updateRegistration(this);
    }

    @Override
    public void onMessageReceived(RemoteMessage message) {
        if (!"update".equals(message.getData().get("type")) || !notificationsAllowed(this)) return;
        createChannel(this);
        Intent intent = new Intent(this, MainActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent open = PendingIntent.getActivity(this, 0, intent,
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        NotificationCompat.Builder notification = new NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(getString(R.string.push_title))
            .setContentText(getString(R.string.push_body))
            .setContentIntent(open)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setAutoCancel(true);
        try {
            getSystemService(NotificationManager.class).notify(CHANNEL, 1, notification.build());
        } catch (SecurityException ignored) {
            // The system permission may be revoked between checking and posting.
        }
    }
}
