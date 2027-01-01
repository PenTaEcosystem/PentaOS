package vn.pentaos.media;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.PowerManager;
import android.provider.Settings;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.widget.FrameLayout;

/** Khung hiển thị một trang đang được dịch vụ nền giữ. */
abstract class Page extends Activity {
    boolean visible;
    private FrameLayout frame;
    private View full;
    private WebChromeClient.CustomViewCallback fullDone;

    abstract Site site();

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        frame = new FrameLayout(this);
        frame.setBackgroundColor(0xff000000);
        setContentView(frame);
        KeepService.start(this);
        site().attach(this);
        askPermissions();
    }
    @Override protected void onStart() { super.onStart(); visible = true; site().attach(this); }
    @Override protected void onStop() {
        visible = false;
        KeepService.hide(this);
        super.onStop();
    }
    @Override protected void onDestroy() {
        KeepService.leave(this);
        super.onDestroy();
    }
    void show(WebView web) { frame.addView(web, 0, new FrameLayout.LayoutParams(-1, -1)); }
    void release(WebView web) { endFullscreen(); if (web != null) frame.removeView(web); }

    @Override public void onBackPressed() {
        if (full != null) { endFullscreen(); return; }
        if (!site().back()) moveTaskToBack(true);   // Thoát ra nhưng không tắt.
    }

    void fullscreen(View view, WebChromeClient.CustomViewCallback done) {
        endFullscreen();
        full = view;
        fullDone = done;
        frame.addView(view, new FrameLayout.LayoutParams(-1, -1));
        bars(false);
    }
    void endFullscreen() {
        if (full == null) return;
        frame.removeView(full);
        full = null;
        bars(true);
        WebChromeClient.CustomViewCallback done = fullDone;
        fullDone = null;
        done.onCustomViewHidden();
    }
    private void bars(boolean on) {
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = getWindow().getInsetsController();
            if (c == null) return;
            c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            if (on) c.show(WindowInsets.Type.systemBars()); else c.hide(WindowInsets.Type.systemBars());
        } else getWindow().getDecorView().setSystemUiVisibility(on ? 0 : View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
    }

    // ---------- quyền: mỗi thứ hỏi một lần ----------
    private void askPermissions() {
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != 0)
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 1);
        else askRest();
    }
    @Override public void onRequestPermissionsResult(int code, String[] names, int[] results) { askRest(); }
    private void askRest() {
        Uri me = Uri.parse("package:" + getPackageName());
        if (!getSystemService(PowerManager.class).isIgnoringBatteryOptimizations(getPackageName()))
            ask("pin", "Để không bị tắt giữa chừng", "Cho app chạy nền không giới hạn, điện thoại sẽ không tắt nhạc và video để tiết kiệm pin.",
                new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, me));
        else if (!Settings.canDrawOverlays(this))
            ask("noi", "Để đồng hồ mở được video", "Bật «Hiển thị trên ứng dụng khác» cho app này.",
                new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, me));
    }
    private void ask(String key, String title, String text, Intent open) {
        SharedPreferences p = getSharedPreferences("hoi", 0);
        if (p.getBoolean(key, false)) return;
        p.edit().putBoolean(key, true).apply();
        new AlertDialog.Builder(this).setTitle(title).setMessage(text)
            .setNegativeButton("Để sau", null)
            .setPositiveButton("Mở", (d, w) -> { try { startActivity(open); } catch (Exception ignored) { } })
            .show();
    }
}
