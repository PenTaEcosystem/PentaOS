package vn.pentaos.ai;

import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;

/**
 * Giữ cửa điều khiển của đồng hồ luôn mở. Blackview dọn app là ép dừng PentaMusic, app bị ép dừng thì không tự dậy được;
 * màn hình chính không bị dọn nên đứng ra gọi nó dậy. PentaMusic đang chạy rồi thì lời gọi này không làm gì thêm.
 */
final class Waker extends BroadcastReceiver {
    private static final String MEDIA = "vn.pentaos.media";
    private static final long EVERY = 5 * 60_000;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final Context app;
    private long last = -EVERY;

    Waker(Context c) {
        app = c.getApplicationContext();
        IntentFilter f = new IntentFilter(Intent.ACTION_PACKAGE_RESTARTED);   // hệ thống báo khi một app bị ép dừng
        f.addDataScheme("package");
        app.registerReceiver(this, f);
    }
    void close() { ui.removeCallbacksAndMessages(null); app.unregisterReceiver(this); }

    @Override public void onReceive(Context c, Intent i) {
        if (i.getData() == null || !MEDIA.equals(i.getData().getSchemeSpecificPart())) return;
        // Bộ dọn ép dừng hai lần liền nhau, nên đợi nó xong rồi mới gọi.
        ui.removeCallbacksAndMessages(null);
        ui.postDelayed(this::wake, 3000);
    }
    /** Gọi kèm lúc về màn hình chính và lúc pin đổi: phòng khi lỡ mất tin ở trên. */
    void check() { if (SystemClock.elapsedRealtime() - last >= EVERY) wake(); }

    private void wake() {
        last = SystemClock.elapsedRealtime();
        try {
            app.sendBroadcast(new Intent().setComponent(new ComponentName(MEDIA, MEDIA + ".StartReceiver"))
                .addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES | Intent.FLAG_RECEIVER_FOREGROUND));
        } catch (RuntimeException e) { Log.w("PentaOS", "chưa gọi được PentaMusic: " + e); }
    }
}
