package com.skylon.lumoplatform;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.SystemClock;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import java.io.IOException;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.Mac;
import javax.crypto.SecretKey;

final class DeviceLock {
    private static final String PIN_KEY = "skylon-pin-v1";
    private static final String BIO_KEY = "skylon-biometric-v1";
    private static final int FREE_ATTEMPTS = 4;
    private final SharedPreferences state;
    private long blockedUntilElapsed;

    DeviceLock(Context context) {
        state = context.getSharedPreferences("device-lock", Context.MODE_PRIVATE);
        long remaining = state.getLong("retry_at", 0) - System.currentTimeMillis();
        blockedUntilElapsed = SystemClock.elapsedRealtime() + Math.min(300_000, Math.max(0, remaining));
    }

    boolean hasPin() {
        return state.contains("verifier");
    }

    boolean hasBiometric() {
        return state.getBoolean("biometric", false);
    }

    void create(char[] pin, boolean biometric) throws GeneralSecurityException, IOException {
        if (hasPin()) throw new GeneralSecurityException("PIN already configured");
        KeyStore keyStore = loadKeys();
        if (!keyStore.containsAlias(PIN_KEY)) {
            KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_HMAC_SHA256, "AndroidKeyStore");
            generator.init(new KeyGenParameterSpec.Builder(PIN_KEY, KeyProperties.PURPOSE_SIGN).build());
            generator.generateKey();
        }
        if (biometric) createBiometricKey();
        String verifier = Base64.encodeToString(verifier(keyStore, pin), Base64.NO_WRAP);
        save(state.edit().putString("verifier", verifier).putBoolean("biometric", biometric));
    }

    void enableBiometricAfterVerifiedPin() throws GeneralSecurityException, IOException {
        if (!hasPin()) throw new GeneralSecurityException("PIN required");
        createBiometricKey();
        save(state.edit().putBoolean("biometric", true));
    }

    private void createBiometricKey() throws GeneralSecurityException {
        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
        generator.init(new KeyGenParameterSpec.Builder(BIO_KEY, KeyProperties.PURPOSE_ENCRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_CBC)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_PKCS7)
            .setUserAuthenticationRequired(true)
            .build());
        generator.generateKey();
    }

    long remainingMillis() {
        return Math.max(0, blockedUntilElapsed - SystemClock.elapsedRealtime());
    }

    boolean verify(char[] pin) throws GeneralSecurityException, IOException {
        if (remainingMillis() > 0) return false;
        byte[] expected = Base64.decode(state.getString("verifier", ""), Base64.NO_WRAP);
        if (MessageDigest.isEqual(expected, verifier(loadKeys(), pin))) {
            clearAttempts();
            return true;
        }
        int failures = Math.min(16, state.getInt("failures", 0) + 1);
        long delay = failures <= FREE_ATTEMPTS ? 0 : Math.min(300_000, 30_000L << (failures - FREE_ATTEMPTS - 1));
        blockedUntilElapsed = SystemClock.elapsedRealtime() + delay;
        save(state.edit().putInt("failures", failures).putLong("retry_at", System.currentTimeMillis() + delay));
        return false;
    }

    Cipher biometricCipher() throws GeneralSecurityException, IOException {
        Cipher cipher = Cipher.getInstance("AES/CBC/PKCS7Padding");
        cipher.init(Cipher.ENCRYPT_MODE, loadKeys().getKey(BIO_KEY, null));
        return cipher;
    }

    void clearAttempts() throws IOException {
        save(state.edit().remove("failures").remove("retry_at"));
        blockedUntilElapsed = 0;
    }

    private static byte[] verifier(KeyStore keys, char[] pin) throws GeneralSecurityException {
        SecretKey key = (SecretKey) keys.getKey(PIN_KEY, null);
        if (key == null) throw new GeneralSecurityException("PIN key unavailable");
        byte[] digits = new byte[pin.length];
        try {
            for (int i = 0; i < digits.length; i++) digits[i] = (byte) pin[i];
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(key);
            return mac.doFinal(digits);
        } finally {
            Arrays.fill(digits, (byte) 0);
        }
    }

    private static KeyStore loadKeys() throws GeneralSecurityException, IOException {
        KeyStore keys = KeyStore.getInstance("AndroidKeyStore");
        keys.load(null);
        return keys;
    }

    private static void save(SharedPreferences.Editor edit) throws IOException {
        if (!edit.commit()) throw new IOException("Could not persist app lock state");
    }
}
