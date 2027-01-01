package vn.pentaos.ai;

import android.app.Activity;
import android.app.ActivityOptions;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.usage.UsageStats;
import android.app.usage.UsageStatsManager;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorMatrix;
import android.graphics.ColorMatrixColorFilter;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Build;
import android.os.BatteryManager;
import android.os.Bundle;
import android.provider.Settings;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.text.format.DateUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.BaseAdapter;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.GridView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextClock;
import android.widget.TextView;

import java.text.Collator;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Màn hình chính PentaOS cho điện thoại, tối giản như máy tính.
 *
 *   [ Chat ] ◄─► [ Màn hình chính ] ◄─► [ Ứng dụng ] ◄─► [ PentaApp ]
 *
 * Vuốt ngang: trang chạy theo ngón tay. Vuốt lên ở màn hình chính: Ứng dụng.
 * Thanh trên (như Linux): logo ngũ giác bên trái (về màn hình chính) + tên các trang.
 * Quay lại / Home: về màn hình chính. Icon mọi app được vẽ lại một màu cho đồng bộ.
 */
public class HomeActivity extends Activity {
    static final int TEXT = 0xffe9edf2, MUTED = 0xff8a94a3, PANEL = 0xff15181d, LINE = 0xff2a3039;
    static final int CHAT = 0, HOME = 1, APPS = 2, STUDIO = 3;
    static final String STUDIO_PREFIX = "vn.pentaos.studio.";

    static class App {
        String label, key;
        ComponentName cn;
        Bitmap icon;
    }

    private final List<App> apps = new ArrayList<>();
    private final List<App> shown = new ArrayList<>();
    private final Grid adapter = new Grid();
    private final TextView[] tabs = new TextView[4];
    private Pager pager;
    private LinearLayout bar, dock, studioList, homePage, askBox;
    private PentaBackdrop backdrop;
    private View chatPage, appsPage, studioPage;
    private ChatWeb chat;
    private GridView grid;
    private EditText search, quick;
    private float downX, downY;
    private PentaClock clock;
    private TextClock barClock;
    private PentaLogoView barLogo;
    static HomeActivity live;          // để khung chat báo "AI đang trả lời" cho logo quay nhanh
    private int statusTop, barH;
    private Waker waker;               // giữ PentaMusic sẵn sàng cho đồng hồ

    private int dp(float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics()));
    }

    private static GradientDrawable pill(int color, int stroke, float radius) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(radius);
        if (stroke != 0) g.setStroke(1, stroke);
        return g;
    }

    private TextView label(String text, int sp, int color) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        return t;
    }

    @Override
    @SuppressWarnings("deprecation")
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        // phủ cả dải có camera ở mép trên (khi đã ẩn thanh trạng thái)
        android.view.WindowManager.LayoutParams wl = getWindow().getAttributes();
        wl.layoutInDisplayCutoutMode = android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        getWindow().setAttributes(wl);
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        else getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        ChatWeb.takePairing(this, getIntent());
        barH = dp(48);

        root = new FrameLayout(this);
        root.addView(backdrop = new PentaBackdrop(this));   // ngũ giác "thở" do launcher tự vẽ
        pager = new Pager(this);
        pager.addView(chatPage = buildChat());
        pager.addView(homePage = buildHome());
        pager.addView(appsPage = buildApps());
        pager.addView(studioPage = buildStudio());
        pager.page = HOME;
        pager.listener = (p, pos) -> onPagePos(pos);
        root.addView(pager);
        root.addView(bar = buildBar(), new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT));
        setContentView(root);

        root.setOnApplyWindowInsetsListener((v, in) -> {
            int bottom;
            if (Build.VERSION.SDK_INT >= 30) {
                statusTop = in.getInsetsIgnoringVisibility(WindowInsets.Type.statusBars()).top;
                bottom = Math.max(in.getInsets(WindowInsets.Type.navigationBars()).bottom,
                                  in.getInsets(WindowInsets.Type.ime()).bottom);
            } else {
                statusTop = in.getSystemWindowInsetTop();
                bottom = in.getSystemWindowInsetBottom();
            }
            bar.setPadding(dp(14), statusTop, dp(10), 0);
            int top = statusTop + barH;
            homePage.setPadding(dp(24), top + dp(12), dp(24), bottom + dp(18));
            chatPage.setPadding(0, top, 0, bottom);
            appsPage.setPadding(dp(16), top + dp(10), dp(16), bottom);
            studioPage.setPadding(0, top, 0, bottom);
            return in;
        });

        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_PACKAGE_ADDED);
        f.addAction(Intent.ACTION_PACKAGE_REMOVED);
        f.addAction(Intent.ACTION_PACKAGE_CHANGED);
        f.addDataScheme("package");
        registerReceiver(pkgChanged, f);
        waker = new Waker(this);
        registerReceiver(batteryChanged, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        loadApps();
        showBarLogo();
        live = this;
        onPagePos(HOME);
    }

    @Override
    protected void onDestroy() {
        unregisterReceiver(pkgChanged);
        unregisterReceiver(batteryChanged);
        waker.close();
        if (live == this) live = null;
        super.onDestroy();
    }

    private final BroadcastReceiver pkgChanged = new BroadcastReceiver() {
        @Override
        public void onReceive(Context c, Intent i) { loadApps(); }
    };

    private final BroadcastReceiver batteryChanged = new BroadcastReceiver() {
        @Override
        public void onReceive(Context c, Intent i) {
            int lvl = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1), scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
            int st = i.getIntExtra(BatteryManager.EXTRA_STATUS, 0);
            boolean charging = st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL;
            if (waker != null) waker.check();
            if (lvl >= 0 && clock != null) clock.setBattery(Math.round(lvl * 100f / scale), charging);
        }
    };

    private void hideStatusBar() {
        // Bỏ thanh Wi-Fi/pin của Android: PentaOS có thanh riêng (pin % nằm cùng hàng với Chat).
        if (Build.VERSION.SDK_INT < 30 || getWindow().peekDecorView() == null) return;
        android.view.WindowInsetsController c = getWindow().getInsetsController();
        if (c == null) return;
        c.setSystemBarsBehavior(android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        c.hide(WindowInsets.Type.statusBars());
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (focus) hideStatusBar();
    }

    /** Mở bảng thông báo (vuốt xuống ở màn hình chính). */
    private void openNotifications() {
        try {
            Object sb = getSystemService("statusbar");
            sb.getClass().getMethod("expandNotificationsPanel").invoke(sb);
        } catch (ReflectiveOperationException | RuntimeException ignored) { }
    }

    @Override
    protected void onResume() {
        super.onResume();
        waker.check();
        hideStatusBar();
        setDock(false);
        clearLaunchFx();
        fillDock();
        if (pager.page == STUDIO) fillStudio();
        // Màn hình chính đang hiện = hình nền đang hiện: nhắc hình nền chạy tiếp
        // (Blackview đôi khi báo nhầm "ẩn" sau khi cài lại).
        getWindow().getDecorView().postDelayed(() -> {
            try {
                android.os.IBinder tk = getWindow().getDecorView().getWindowToken();
                if (tk != null) android.app.WallpaperManager.getInstance(this)
                    .sendWallpaperCommand(tk, "vn.pentaos.WAKE", 0, 0, 0, null);
            } catch (RuntimeException ignored) { }
        }, 400);
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        if (ChatWeb.takePairing(this, i)) chat.connect();
        if ("vn.pentaos.ai.SET_STILL".equals(i.getAction())) setStillWallpaper();
        goPage(HOME);                // bấm Home: về màn hình chính
    }

    /**
     * Hình nền hệ thống = ảnh tĩnh ngũ giác PentaOS (màn hình khóa, và màn hình đa nhiệm
     * của Blackview làm mờ ảnh này). Màn hình chính thì launcher tự vẽ bản động (PentaBackdrop).
     */
    private void setStillWallpaper() {
        new Thread(() -> {
            try {
                int w, h;
                if (Build.VERSION.SDK_INT >= 30) {
                    android.graphics.Rect r = getWindowManager().getMaximumWindowMetrics().getBounds();
                    w = r.width(); h = r.height();
                } else {
                    android.util.DisplayMetrics dm = new android.util.DisplayMetrics();
                    getWindowManager().getDefaultDisplay().getRealMetrics(dm);
                    w = dm.widthPixels; h = dm.heightPixels;
                }
                Bitmap b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
                Canvas c = new Canvas(b);
                new PentaScene().draw(c, w, h, 0, 0, 1f / 3, 0f);
                android.app.WallpaperManager.getInstance(this).setBitmap(b, null, true,
                    android.app.WallpaperManager.FLAG_SYSTEM | android.app.WallpaperManager.FLAG_LOCK);
            } catch (Exception e) {
                android.util.Log.w("PentaOS", "still wallpaper", e);
            }
        }).start();
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        goPage(HOME);
    }

    private void goPage(int p) {
        hideKeyboard();
        pager.setPage(p, true);
    }

    private void hideKeyboard() {
        ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(pager.getWindowToken(), 0);
    }

    // ---------- dock tự ẩn: bấm ngũ giác hoặc vuốt nhẹ lên thì hiện (ngũ giác sáng tím), 3 giây không chạm thì ẩn ----------
    private boolean dockShown;
    private final Runnable dockAutoHide = () -> setDock(false);

    private void setDock(boolean show) {
        if (dock == null) return;
        dock.removeCallbacks(dockAutoHide);
        if (show) dock.postDelayed(dockAutoHide, 3000);
        if (backdrop != null) backdrop.setGlow(show);
        if (show == dockShown) return;
        dockShown = show;
        dock.animate().cancel();
        if (askBox != null) {   // khung hỏi AI nhường chỗ cho dock khi dock hiện, hạ xuống khi dock ẩn
            float space = dock.getHeight() > 0 ? dock.getHeight() + dp(4) : dp(62);
            askBox.animate().cancel();
            askBox.animate().translationY(show ? 0 : space).setDuration(show ? 220 : 200).start();
        }
        if (show) {
            dock.setVisibility(View.VISIBLE);
            dock.animate().translationY(0).alpha(1f).setDuration(220)
                .setInterpolator(new android.view.animation.DecelerateInterpolator()).withEndAction(null).start();
        } else {
            dock.animate().translationY(dp(110)).alpha(0f).setDuration(200)
                .setInterpolator(new android.view.animation.AccelerateInterpolator())
                .withEndAction(() -> { if (!dockShown) dock.setVisibility(View.INVISIBLE); }).start();
        }
    }

    /**
     * Màn hình chính: vuốt nhẹ lên hiện dock; dock đang hiện mà vuốt lên (hoặc vuốt rất dài) thì mở Ứng dụng;
     * vuốt xuống mở thông báo.
     */
    @Override
    public boolean dispatchTouchEvent(MotionEvent e) {
        if (e.getAction() == MotionEvent.ACTION_DOWN) {
            downX = e.getX(); downY = e.getY();
            if (dockShown) dock.removeCallbacks(dockAutoHide);           // đang chạm: giữ dock
        } else if (e.getAction() == MotionEvent.ACTION_UP && pager.page == HOME) {
            float dx = e.getX() - downX, dy = e.getY() - downY;
            boolean vertical = Math.abs(dy) > Math.abs(dx) * 1.5f;
            if (vertical && dy < -dp(30)) {
                if (dockShown && dy < -dp(80) || dy < -dp(260)) { setDock(false); goPage(APPS); }
                else setDock(true);
            } else if (vertical && dy > dp(80)) { setDock(false); openNotifications(); }
            else if (Math.abs(dx) < dp(12) && Math.abs(dy) < dp(12) && backdrop.hitLogo(e.getX(), e.getY())) setDock(true);
            else if (dockShown) dock.postDelayed(dockAutoHide, 3000);
        }
        return super.dispatchTouchEvent(e);
    }

    // ---------- thanh trên: ⬠  Chat  Ứng dụng  PentaApp ----------
    private LinearLayout buildBar() {
        LinearLayout b = new LinearLayout(this);
        b.setGravity(Gravity.CENTER_VERTICAL);
        b.setMinimumHeight(barH);
        PentaLogoView logo = barLogo = new PentaLogoView(this);
        logo.setOnClickListener(v -> goPage(HOME));
        logo.setOnLongClickListener(v -> { startActivity(new Intent(Settings.ACTION_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true; });
        b.addView(logo, new LinearLayout.LayoutParams(dp(32), dp(32)));
        String[] names = { "Chat", "", "Ứng dụng", "PentaApp" };
        for (int i = 0; i < 4; i++) {
            if (i == HOME) continue;
            TextView t = label(names[i], 14, MUTED);
            t.setPadding(dp(12), dp(6), dp(12), dp(6));
            t.setShadowLayer(dp(4), 0, 0, 0x80000000);
            final int k = i;
            t.setOnClickListener(v -> goPage(pager.page == k ? HOME : k));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.leftMargin = dp(i == CHAT ? 8 : 2);
            b.addView(tabs[i] = t, lp);
        }
        b.addView(new View(this), new LinearLayout.LayoutParams(0, 1, 1f));
        barClock = new TextClock(this);
        barClock.setFormat24Hour("HH:mm");
        barClock.setFormat12Hour("HH:mm");
        barClock.setTextColor(TEXT);
        barClock.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        barClock.setPadding(0, 0, dp(10), 0);
        b.addView(barClock);
        barClock.setOnClickListener(v -> openClock());
        return b;
    }

    /** Đổi kiểu thanh trên theo trang đang hiện (pos: 0 = Chat … 3 = PentaApp, có thể lẻ khi đang kéo). */
    void setBusy(boolean b) { if (barLogo != null) barLogo.setBusy(b); }

    private int shownTab = -1;

    private void onPagePos(float pos) {
        int cur = Math.round(pos);
        // Thanh trên trong suốt ở màn hình chính, nền tối ở các trang khác.
        // Hình nền động trượt chậm theo trang (4 trang: 0, 1/3, 2/3, 1).
        if (pager.getWindowToken() != null) {
            android.app.WallpaperManager wm = android.app.WallpaperManager.getInstance(this);
            wm.setWallpaperOffsetSteps(1f / 3, 0f);
            wm.setWallpaperOffsets(pager.getWindowToken(), Math.max(0f, Math.min(1f, pos / 3f)), 0.5f);
        }
        backdrop.setPos(Math.max(0f, Math.min(1f, pos / 3f)));
        float away = Math.min(1f, Math.abs(pos - HOME));
        bar.setBackgroundColor(Color.argb((int) (away * 0xf0), 0x0b, 0x0d, 0x10));
        if (cur == shownTab) return;
        shownTab = cur;
        barClock.setVisibility(cur == HOME ? View.GONE : View.VISIBLE);   // màn hình chính đã có đồng hồ lớn
        for (int i = 0; i < 4; i++) {
            if (tabs[i] == null) continue;
            boolean on = i == cur;
            tabs[i].setTextColor(on ? TEXT : (cur == HOME ? 0xb0ffffff : MUTED));
            tabs[i].setBackground(on ? pill(PANEL, LINE, dp(16)) : null);
        }
        if (cur == CHAT && !chat.loaded) chat.connect();
        if (cur == STUDIO) fillStudio();
        if (cur != APPS && search != null && search.hasFocus()) { search.clearFocus(); hideKeyboard(); }
    }

    // ---------- trang Chat (như phím Windows trên máy tính) ----------
    private View buildChat() {
        FrameLayout f = new FrameLayout(this);
        f.setBackgroundColor(0xf00b0d10);
        chat = new ChatWeb(this);
        chat.embed = true;
        f.addView(chat);
        return f;
    }

    // ---------- màn hình chính ----------
    private LinearLayout buildHome() {
        LinearLayout home = new LinearLayout(this);
        home.setOrientation(LinearLayout.VERTICAL);

        home.addView(clock = new PentaClock(this));   // 21:05 + ngũ giác năng lượng pin

        TextClock date = new TextClock(this);
        date.setFormat24Hour("EEEE, d MMMM");
        date.setFormat12Hour("EEEE, d MMMM");
        date.setTextColor(0xd0ffffff);
        date.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        date.setLetterSpacing(0.04f);
        date.setShadowLayer(dp(6), 0, 0, 0x80000000);
        date.setPadding(dp(4), 0, 0, 0);
        home.addView(date);
        clock.setOnClickListener(v -> openClock());
        date.setOnClickListener(v -> openClock());

        home.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1f));

        // Ô chat nhanh: "mở <app>" mở ngay; câu khác gửi sang trang Chat (AI của máy tính).
        LinearLayout ask = new LinearLayout(this);
        askBox = ask;
        ask.setGravity(Gravity.CENTER_VERTICAL);
        ask.setPadding(dp(16), 0, dp(6), 0);
        ask.setBackground(pill(0xd00b0d10, 0x40ffffff, dp(26)));
        PentaLogoView al = new PentaLogoView(this);
        ask.addView(al, new LinearLayout.LayoutParams(dp(24), dp(24)));
        quick = new EditText(this);
        quick.setHint("Hỏi PentaAI hoặc \"mở Facebook\"…");
        quick.setHintTextColor(0x90ffffff);
        quick.setTextColor(TEXT);
        quick.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        quick.setSingleLine(true);
        quick.setBackground(null);
        quick.setPadding(dp(10), 0, dp(6), 0);
        quick.setImeOptions(EditorInfo.IME_ACTION_SEND);
        quick.setOnEditorActionListener((v, id, e) -> { quickSend(); return true; });
        ask.addView(quick, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f));
        TextView go = label("➤", 18, 0xff0b0d10);
        go.setGravity(Gravity.CENTER);
        go.setBackground(pill(0xfff2f2f2, 0, dp(20)));
        go.setOnClickListener(v -> quickSend());
        ask.addView(go, new LinearLayout.LayoutParams(dp(40), dp(40)));
        LinearLayout.LayoutParams al2 = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(52));
        al2.bottomMargin = dp(14);
        home.addView(ask, al2);

        // Dock: 5 app dùng nhiều nhất (giống dock trên máy tính).
        dock = new LinearLayout(this);
        dock.setGravity(Gravity.CENTER);
        dock.setPadding(dp(8), dp(8), dp(8), dp(8));
        dock.setBackground(pill(0xb00b0d10, 0x30ffffff, dp(30)));
        LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        dl.gravity = Gravity.CENTER_HORIZONTAL;
        dl.topMargin = dp(4);
        home.addView(dock, dl);
        dock.setAlpha(0f);
        dock.setTranslationY(dp(110));
        dock.setVisibility(View.INVISIBLE);
        ask.setTranslationY(dp(62));                // dock ẩn: khung hỏi AI hạ xuống chỗ của dock
        return home;
    }

    private void fillDock() {
        if (dock == null || apps.isEmpty()) return;
        dock.removeAllViews();
        for (App a : topApps(5)) {
            ImageView iv = new ImageView(this);
            iv.setImageBitmap(a.icon);
            iv.setContentDescription(a.label);
            bindLaunch(iv, a);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(dp(42), dp(42));
            p.setMargins(dp(7), 0, dp(7), 0);
            dock.addView(iv, p);
        }
    }

    /**
     * App hay mở nhất: đếm số lần mở trong 7 ngày, lần mở gần đây nặng ký hơn (nửa giá trị sau mỗi 2 ngày),
     * nên dock đổi theo thói quen. Thiếu thì lấy Điện thoại, Tin nhắn, Máy ảnh, Trình duyệt, Cài đặt.
     */
    private List<App> topApps(int n) {
        Map<String, App> byPkg = new HashMap<>();
        for (App a : apps) if (!byPkg.containsKey(a.cn.getPackageName())) byPkg.put(a.cn.getPackageName(), a);
        List<App> out = new ArrayList<>();
        try {
            UsageStatsManager um = (UsageStatsManager) getSystemService(USAGE_STATS_SERVICE);
            long now = System.currentTimeMillis();
            android.app.usage.UsageEvents ev = um.queryEvents(now - 7L * 86400000L, now);
            android.app.usage.UsageEvents.Event e = new android.app.usage.UsageEvents.Event();
            Map<String, Double> score = new HashMap<>();
            String last = "";
            while (ev.hasNextEvent()) {
                ev.getNextEvent(e);
                if (e.getEventType() != android.app.usage.UsageEvents.Event.MOVE_TO_FOREGROUND) continue;
                String pkg = e.getPackageName();
                if (pkg.equals(last)) continue;              // chuyển màn hình trong cùng app: không tính thêm
                last = pkg;
                if (!byPkg.containsKey(pkg) || pkg.equals(getPackageName())) continue;
                double w = Math.pow(0.5, (now - e.getTimeStamp()) / (2.0 * 86400000L));
                score.put(pkg, score.getOrDefault(pkg, 0.0) + w);
            }
            List<String> l = new ArrayList<>(score.keySet());
            Collections.sort(l, (x, y) -> Double.compare(score.get(y), score.get(x)));
            for (String pkg : l) {
                App a = byPkg.get(pkg);
                if (!out.contains(a)) out.add(a);
                if (out.size() >= n) return out;
            }
        } catch (RuntimeException ignored) { }
        Intent[] defaults = {
            new Intent(Intent.ACTION_DIAL),
            new Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:")),
            new Intent("android.media.action.STILL_IMAGE_CAMERA"),
            new Intent(Intent.ACTION_VIEW, Uri.parse("https://")),
            new Intent(Settings.ACTION_SETTINGS),
        };
        for (Intent i : defaults) {
            if (out.size() >= n) break;
            ResolveInfo r = getPackageManager().resolveActivity(i, PackageManager.MATCH_DEFAULT_ONLY);
            App a = r == null ? null : byPkg.get(r.activityInfo.packageName);
            if (a != null && !out.contains(a)) out.add(a);
        }
        return out;
    }

    /** Mở app Đồng hồ của hệ thống (báo thức, hẹn giờ, bấm giờ). */
    private void openClock() {
        Intent i = null;
        ResolveInfo r = getPackageManager().resolveActivity(
            new Intent(android.provider.AlarmClock.ACTION_SHOW_ALARMS), PackageManager.MATCH_DEFAULT_ONLY);
        if (r != null) i = getPackageManager().getLaunchIntentForPackage(r.activityInfo.packageName);
        if (i == null) i = new Intent(android.provider.AlarmClock.ACTION_SHOW_ALARMS);
        try { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (RuntimeException ignored) { }
    }

    private void quickSend() {
        String t = quick.getText().toString().trim();
        if (t.isEmpty()) return;
        quick.setText("");
        hideKeyboard();
        java.util.regex.Matcher m = java.util.regex.Pattern
            .compile("^(m[oởờ]|open|b[aậ]t)\\s+(.+)$", java.util.regex.Pattern.CASE_INSENSITIVE).matcher(t);
        if (m.find() && !new ChatWeb.Phone(this).open(m.group(2)).isEmpty()) return;   // mở app ngay, không cần AI
        if (chat.offline) { ChatWeb.askGoogle(this, t); return; }   // không thấy máy tính: hỏi AI của Google
        goPage(CHAT);
        chat.send(t);
    }

    // ---------- trang Ứng dụng ----------
    private View buildApps() {
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setBackgroundColor(0xe60b0d10);

        search = new EditText(this);
        search.setHint("Tìm ứng dụng");
        search.setHintTextColor(MUTED);
        search.setTextColor(TEXT);
        search.setSingleLine(true);
        search.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        search.setPadding(dp(18), 0, dp(18), 0);
        search.setBackground(pill(PANEL, LINE, dp(24)));
        search.setImeOptions(EditorInfo.IME_ACTION_GO);
        search.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            public void onTextChanged(CharSequence s, int a, int b, int c) { filter(); }
            public void afterTextChanged(Editable e) { }
        });
        search.setOnEditorActionListener((v, id, e) -> {
            if (!shown.isEmpty()) launch(shown.get(0), v);
            return true;
        });
        col.addView(search, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(48)));

        grid = new GridView(this);
        grid.setNumColumns(4);
        grid.setVerticalSpacing(dp(20));
        grid.setPadding(0, dp(22), 0, dp(40));
        grid.setClipToPadding(false);
        grid.setSelector(new ColorDrawable(Color.TRANSPARENT));
        grid.setVerticalScrollBarEnabled(false);
        grid.setAdapter(adapter);
        col.addView(grid, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));
        return col;
    }

    // ---------- trang PentaApp: app do PentaStudio trên máy tính viết và tự cài ----------
    private View buildStudio() {
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(0xf00b0d10);
        studioList = new LinearLayout(this);
        studioList.setOrientation(LinearLayout.VERTICAL);
        studioList.setPadding(dp(16), dp(14), dp(16), dp(30));
        sv.addView(studioList);
        return sv;
    }

    private void fillStudio() {
        studioList.removeAllViews();
        PackageManager pm = getPackageManager();
        int n = 0;
        for (App a : apps) {
            String pkg = a.cn.getPackageName();
            // chỉ nhận app ký cùng khóa với PentaOS này (tức là do máy tính đã ghép nối viết)
            if (!isPenta(pm, pkg)) continue;
            LinearLayout row = new LinearLayout(this);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(14), dp(12), dp(14), dp(12));
            row.setBackground(pill(PANEL, LINE, dp(16)));
            ImageView iv = new ImageView(this);
            iv.setImageBitmap(a.icon);
            row.addView(iv, new LinearLayout.LayoutParams(dp(44), dp(44)));
            LinearLayout txt = new LinearLayout(this);
            txt.setOrientation(LinearLayout.VERTICAL);
            txt.setPadding(dp(14), 0, 0, 0);
            txt.addView(label(a.label, 16, TEXT));
            String when = "";
            try {
                when = "Cập nhật " + DateUtils.getRelativeTimeSpanString(pm.getPackageInfo(pkg, 0).lastUpdateTime);
            } catch (PackageManager.NameNotFoundException ignored) { }
            txt.addView(label(when, 12, MUTED));
            row.addView(txt);
            bindLaunch(row, a);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.bottomMargin = dp(10);
            studioList.addView(row, lp);
            n++;
        }
        TextView help = label(n == 0
            ? "Chưa có PentaApp nào.\n\nTrên máy tính: mở PentaStudio, xem thử app rồi bấm Deploy.\nApp hiện ngay ở đây, không phải bấm cài."
            : "PentaApp viết bằng PentaStudio trên máy tính (web, Java hoặc Kotlin). Ứng dụng thường nằm ở tab Ứng dụng.", 14, MUTED);
        help.setPadding(dp(4), dp(10), dp(4), 0);
        studioList.addView(help);
    }

    /** PentaApp: tên gói vn.pentaos.studio.* và ký cùng khóa với PentaOS này (do máy tính đã ghép nối viết). */
    private boolean isPenta(PackageManager pm, String pkg) {
        return pkg.startsWith(STUDIO_PREFIX)
            && pm.checkSignatures(getPackageName(), pkg) == PackageManager.SIGNATURE_MATCH;
    }

    // ---------- danh sách app ----------
    static String fold(String s) {
        return Normalizer.normalize(s, Normalizer.Form.NFD).replaceAll("\\p{M}", "")
            .replace('đ', 'd').replace('Đ', 'D').toLowerCase(Locale.ROOT);
    }

    private void filter() {
        String q = fold(search.getText().toString().trim());
        shown.clear();
        PackageManager pm = getPackageManager();
        for (App a : apps)
            if ((q.isEmpty() || a.key.contains(q)) && !isPenta(pm, a.cn.getPackageName())) shown.add(a);
        adapter.notifyDataSetChanged();
    }

    private void loadApps() {
        new Thread(() -> {
            PackageManager pm = getPackageManager();
            Intent main = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
            List<App> l = new ArrayList<>();
            for (ResolveInfo r : pm.queryIntentActivities(main, 0)) {
                if (r.activityInfo.packageName.equals(getPackageName())) continue;   // chính PentaOS
                App a = new App();
                a.label = String.valueOf(r.loadLabel(pm));
                a.key = fold(a.label);
                a.cn = new ComponentName(r.activityInfo.packageName, r.activityInfo.name);
                a.icon = monoIcon(originalIcon(pm, r));
                l.add(a);
            }
            Collator co = Collator.getInstance(new Locale("vi"));
            Collections.sort(l, (x, y) -> co.compare(x.label, y.label));
            runOnUiThread(() -> {
                apps.clear();
                apps.addAll(l);
                filter();
                fillDock();
                if (pager.page == STUDIO) fillStudio();
            });
        }).start();
    }

    /**
     * Icon gốc của app, đọc thẳng từ gói của app: bỏ qua bộ giao diện của hãng
     * (Blackview tô mọi icon thành tròn vàng).
     */
    private Drawable originalIcon(PackageManager pm, ResolveInfo r) {
        int res = r.getIconResource();
        if (res != 0) {
            try {
                android.content.res.Resources ar = pm.getResourcesForApplication(r.activityInfo.applicationInfo);
                Drawable d = ar.getDrawableForDensity(res, getResources().getDisplayMetrics().densityDpi, null);
                if (d != null) return d;
            } catch (PackageManager.NameNotFoundException | RuntimeException ignored) { }
        }
        return r.loadIcon(pm);
    }

    /** Icon đúng của app: giữ nguyên màu và hình dạng gốc. */
    private Bitmap monoIcon(Drawable d) {
        int s = dp(52);
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        if (d instanceof AdaptiveIconDrawable) {
            // Icon kiểu mới: bo góc chuẩn (khuôn của Blackview là hình vuông).
            AdaptiveIconDrawable ad = (AdaptiveIconDrawable) d;
            Path clip = new Path();
            float rr = s * 0.26f;
            clip.addRoundRect(0, 0, s, s, rr, rr, Path.Direction.CW);
            c.clipPath(clip);
            int e = Math.round(s * 0.25f);              // lớp 108dp, phần nhìn thấy 72dp
            for (Drawable layer : new Drawable[] { ad.getBackground(), ad.getForeground() }) {
                if (layer == null) continue;
                layer.setBounds(-e, -e, s + e, s + e);
                layer.draw(c);
            }
        } else {
            int in = Math.round(s * 0.04f);
            d.setBounds(in, in, s - in, s - in);
            d.draw(c);
        }
        return b;
    }

    private void bindLaunch(View v, App a) {
        v.setOnClickListener(x -> launch(a, x));
        v.setOnLongClickListener(x -> {        // giữ lâu: thông tin ứng dụng
            startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", a.cn.getPackageName(), null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            return true;
        });
    }

    private FrameLayout root;
    private View launchFx;

    /**
     * Mở app: logo ngũ giác bung ra từ icon vừa bấm, bay vào giữa màn hình, xoay và lớn dần,
     * rồi app hiện lên (mờ dần vào).
     */
    private void launch(App a, View from) {
        Intent i = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setComponent(a.cn)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
        clearLaunchFx();
        int[] at = new int[2], rootAt = new int[2];
        from.getLocationOnScreen(at);
        root.getLocationOnScreen(rootAt);
        int size = dp(64);
        FrameLayout fx = new FrameLayout(this);
        fx.setBackgroundColor(0xff0b0d10);
        fx.setAlpha(0f);
        PentaLogoView logo = new PentaLogoView(this);
        logo.setBusy(true);
        fx.addView(logo, new FrameLayout.LayoutParams(size, size));
        root.addView(fx, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        launchFx = fx;
        float sx = at[0] - rootAt[0] + from.getWidth() / 2f - size / 2f;
        float sy = at[1] - rootAt[1] + Math.min(from.getHeight(), dp(52)) / 2f - size / 2f;
        logo.setTranslationX(sx);
        logo.setTranslationY(sy);
        logo.setScaleX(0.7f);
        logo.setScaleY(0.7f);
        float cx = root.getWidth() / 2f - size / 2f, cy = root.getHeight() / 2f - size / 2f;
        fx.animate().alpha(1f).setDuration(160).start();
        logo.animate().translationX(cx).translationY(cy).scaleX(2.2f).scaleY(2.2f).rotation(144)
            .setDuration(300).setInterpolator(new android.view.animation.DecelerateInterpolator(1.8f))
            .withEndAction(() -> {
                try {
                    startActivity(i, ActivityOptions.makeCustomAnimation(this,
                        android.R.anim.fade_in, android.R.anim.fade_out).toBundle());
                } catch (RuntimeException e) { clearLaunchFx(); }
            }).start();
    }

    private void clearLaunchFx() {
        if (launchFx != null) { root.removeView(launchFx); launchFx = null; }
    }

    @Override
    protected void onStop() {
        super.onStop();
        clearLaunchFx();        // app đã mở: dọn hiệu ứng để lúc quay về màn hình chính sạch sẽ
    }

    /** Logo ngũ giác trên thanh trạng thái (trong mọi app); chạm để hỏi PentaAI. */
    private void showBarLogo() {
        NotificationManager nm = getSystemService(NotificationManager.class);
        NotificationChannel ch = new NotificationChannel("bar", "Logo PentaOS trên thanh trạng thái",
            NotificationManager.IMPORTANCE_DEFAULT);
        ch.setSound(null, null);
        ch.enableVibration(false);
        ch.setShowBadge(false);
        nm.createNotificationChannel(ch);
        PendingIntent pi = PendingIntent.getActivity(this, 0, new Intent(this, ChatActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE);
        Notification n = new Notification.Builder(this, "bar")
            .setSmallIcon(R.drawable.ic_tile)
            .setContentTitle("PentaOS")
            .setContentText("Chạm để hỏi PentaAI")
            .setContentIntent(pi)
            .setOngoing(true)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setColor(0xfff2f2f2)
            .build();
        try { nm.notify(1, n); } catch (SecurityException ignored) { }
    }

    private class Grid extends BaseAdapter {
        public int getCount() { return shown.size(); }
        public Object getItem(int i) { return shown.get(i); }
        public long getItemId(int i) { return i; }

        public View getView(int i, View v, ViewGroup parent) {
            LinearLayout cell = (LinearLayout) v;
            if (cell == null) {
                cell = new LinearLayout(HomeActivity.this);
                cell.setOrientation(LinearLayout.VERTICAL);
                cell.setGravity(Gravity.CENTER_HORIZONTAL);
                cell.addView(new ImageView(HomeActivity.this), new LinearLayout.LayoutParams(dp(52), dp(52)));
                TextView t = label("", 12, TEXT);
                t.setSingleLine(true);
                t.setEllipsize(TextUtils.TruncateAt.END);
                t.setGravity(Gravity.CENTER_HORIZONTAL);
                t.setPadding(dp(2), dp(6), dp(2), 0);
                cell.addView(t, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT));
            }
            App a = shown.get(i);
            ((ImageView) cell.getChildAt(0)).setImageBitmap(a.icon);
            ((TextView) cell.getChildAt(1)).setText(a.label);
            bindLaunch(cell, a);
            return cell;
        }
    }
}
