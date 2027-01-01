package vn.pentaos.ai;

import android.app.Activity;
import android.app.role.RoleManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.Inet4Address;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/**
 * Kết nối điện thoại mới với máy tính PentaOS qua Wi-Fi (mở từ biểu tượng PentaOS sau khi cài APK):
 *   1. tự tìm máy tính PentaOS trong cùng mạng (hỏi /api/hello trên cổng 3911)
 *   2. nhập tên người dùng PentaOS (tên đăng nhập Linux)
 *   3. hai bên hiện cùng mã 6 số, người dùng bấm Cho phép trên máy tính
 *   4. nhận mã ghép riêng của điện thoại, xin đặt PentaOS làm màn hình chính
 * Điện thoại không gửi mật khẩu nào; quyền nằm ở nút Cho phép trên máy tính.
 */
public class SetupActivity extends Activity {
    private static final int PORT = 3911, REQ_HOME = 7;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private LinearLayout body;
    private String pc, pcName, pairId;
    private JSONArray pcHosts;   // mọi địa chỉ máy tính gửi sang (Tailscale, Wi-Fi)
    private boolean polling;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setStatusBarColor(0xff0b0d10);
        getWindow().setNavigationBarColor(0xff0b0d10);
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(0xff0b0d10);
        sv.setFillViewport(true);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setPadding(dp(28), dp(56), dp(28), dp(28));
        sv.addView(col);

        PentaLogoView logo = new PentaLogoView(this);
        col.addView(logo, new LinearLayout.LayoutParams(dp(84), dp(84)));
        TextView t = text("PentaOS", 30, Color.WHITE);
        t.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
        t.setLetterSpacing(0.12f);
        t.setPadding(0, dp(14), 0, dp(4));
        col.addView(t);
        col.addView(text("Kết nối với máy tính PentaOS", 15, 0xff8a94a3));

        body = new LinearLayout(this);
        body.setOrientation(LinearLayout.VERTICAL);
        body.setGravity(Gravity.CENTER_HORIZONTAL);
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT);
        bl.topMargin = dp(36);
        col.addView(body, bl);
        setContentView(sv);

        SharedPreferences p = prefs();
        if (!p.getString("token", "").isEmpty() && !getIntent().getBooleanExtra("relink", false)) becomeHome();
        else search();
    }

    @Override
    protected void onDestroy() {
        polling = false;
        super.onDestroy();
    }

    // ---------- 1. tìm máy tính ----------
    private void search() {
        body.removeAllViews();
        body.addView(text("Đang tìm máy tính PentaOS trong Wi-Fi…", 15, 0xffc9d1db));
        new Thread(() -> {
            List<String[]> found = scan();
            ui.post(() -> showFound(found));
        }).start();
    }

    /** Hỏi /api/hello trên mọi địa chỉ cùng mạng /24 với điện thoại. */
    private List<String[]> scan() {
        List<String[]> out = new ArrayList<>();
        String base = null, self = null;
        try {
            ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
            LinkProperties lp = cm.getLinkProperties(cm.getActiveNetwork());
            if (lp != null) for (LinkAddress la : lp.getLinkAddresses())
                if (la.getAddress() instanceof Inet4Address) {
                    String ip = la.getAddress().getHostAddress();
                    self = ip;
                    base = ip.substring(0, ip.lastIndexOf('.') + 1);
                }
        } catch (RuntimeException ignored) { }
        if (base == null) return out;
        ExecutorService ex = Executors.newFixedThreadPool(48);
        for (int i = 1; i < 255; i++) {
            final String ip = base + i;
            if (ip.equals(self)) continue;          // bỏ chính điện thoại
            ex.execute(() -> {
                try {
                    JSONObject j = new JSONObject(http("GET", "http://" + ip + ":" + PORT + "/api/hello", null, 600));
                    if (j.optInt("pentaos") == 1) synchronized (out) { out.add(new String[] { ip, j.optString("pc", ip) }); }
                } catch (Exception ignored) { }
            });
        }
        ex.shutdown();
        try { ex.awaitTermination(15, TimeUnit.SECONDS); } catch (InterruptedException ignored) { }
        return out;
    }

    private void showFound(List<String[]> found) {
        body.removeAllViews();
        if (found.isEmpty()) {
            body.addView(text("Không thấy máy tính PentaOS nào.\nĐiện thoại và máy tính phải cùng một Wi-Fi.", 15, 0xffc9d1db));
        } else {
            body.addView(text("Chọn máy tính của bạn", 15, 0xffc9d1db));
            for (String[] f : found) {
                Button b = button("💻  " + f[1] + "   " + f[0], false);
                b.setOnClickListener(v -> askUser(f[0], f[1]));
                body.addView(b, wide(12));
            }
        }
        EditText ip = field("Hoặc nhập địa chỉ máy tính (vd 192.168.1.15)", InputType.TYPE_CLASS_PHONE);
        body.addView(ip, wide(24));
        Button go = button("Dùng địa chỉ này", false);
        go.setOnClickListener(v -> {
            String a = ip.getText().toString().trim();
            if (!a.isEmpty()) askUser(a, a);
        });
        body.addView(go, wide(8));
        Button again = button("Tìm lại", false);
        again.setOnClickListener(v -> search());
        body.addView(again, wide(8));
    }

    // ---------- 2. tên người dùng ----------
    private void askUser(String ip, String name) {
        pc = ip; pcName = name;
        body.removeAllViews();
        body.addView(text("Máy tính: " + name, 15, 0xffc9d1db));
        EditText user = field("Tên người dùng PentaOS", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PERSON_NAME);
        user.setImeOptions(EditorInfo.IME_ACTION_GO);
        body.addView(user, wide(16));
        TextView err = text("", 14, 0xffe5534b);
        body.addView(err, wide(8));
        Button go = button("Kết nối", true);
        Runnable send = () -> request(user.getText().toString().trim(), err);
        go.setOnClickListener(v -> send.run());
        user.setOnEditorActionListener((v, id, e) -> { send.run(); return true; });
        body.addView(go, wide(8));
        Button back = button("Chọn máy khác", false);
        back.setOnClickListener(v -> search());
        body.addView(back, wide(8));
        user.requestFocus();
    }

    private void request(String user, TextView err) {
        if (user.isEmpty()) { err.setText("Nhập tên người dùng trên máy tính"); return; }
        err.setText("");
        new Thread(() -> {
            try {
                JSONObject req = new JSONObject().put("user", user).put("device",
                    (Build.MANUFACTURER + " " + Build.MODEL).trim());
                JSONObject r = new JSONObject(http("POST", base() + "/api/pair/request", req.toString(), 8000));
                if (r.has("id")) {
                    pairId = r.getString("id");
                    String code = r.getString("code");
                    ui.post(() -> waitApproval(code));
                } else ui.post(() -> err.setText(r.optString("error", "Không kết nối được")));
            } catch (Exception e) {
                ui.post(() -> err.setText("Không kết nối được máy tính (" + e.getClass().getSimpleName() + ")"));
            }
        }).start();
    }

    // ---------- 3. chờ duyệt ----------
    private void waitApproval(String code) {
        body.removeAllViews();
        body.addView(text("Mã kết nối", 15, 0xff8a94a3));
        TextView c = text(code.substring(0, 3) + " " + code.substring(3), 44, Color.WHITE);
        c.setTypeface(Typeface.MONOSPACE);
        c.setPadding(0, dp(6), 0, dp(10));
        body.addView(c);
        body.addView(text("Trên máy tính " + pcName + ", kiểm tra cùng mã này rồi bấm Cho phép\n"
            + "(thông báo góc màn hình, hoặc PentaAI → Cài đặt → Kết nối điện thoại).", 14, 0xffc9d1db));
        polling = true;
        poll();
    }

    private void poll() {
        if (!polling) return;
        new Thread(() -> {
            String status;
            String token = null;
            try {
                JSONObject r = new JSONObject(http("GET", base() + "/api/pair/status?id=" + pairId, null, 5000));
                status = r.optString("status");
                token = r.optString("token", null);
                if (r.optJSONArray("hosts") != null) pcHosts = r.optJSONArray("hosts");
            } catch (Exception e) {
                status = "error";
            }
            final String st = status, tok = token;
            ui.post(() -> {
                if ("approved".equals(st) && tok != null && !tok.isEmpty()) { polling = false; paired(tok); }
                else if ("denied".equals(st) || "expired".equals(st)) {
                    polling = false;
                    body.removeAllViews();
                    body.addView(text("denied".equals(st) ? "Máy tính đã từ chối." : "Hết thời gian chờ duyệt.", 15, 0xffe5534b));
                    Button again = button("Thử lại", true);
                    again.setOnClickListener(v -> askUser(pc, pcName));
                    body.addView(again, wide(16));
                } else ui.postDelayed(this::poll, 1500);
            });
        }).start();
    }

    // ---------- 4. xong: lưu mã, làm màn hình chính ----------
    private void paired(String token) {
        prefs().edit()
            .putString("token", token)
            .putString("hosts", ChatWeb.joinHosts(base(), pcHosts))   // Tailscale, Wi-Fi, cáp USB
            .putString("pc", pcName)
            .apply();
        body.removeAllViews();
        body.addView(text("✓ Đã kết nối với " + pcName, 17, Color.WHITE));
        ui.postDelayed(this::becomeHome, 700);
    }

    private void becomeHome() {
        if (Build.VERSION.SDK_INT >= 29) {
            RoleManager rm = getSystemService(RoleManager.class);
            if (rm != null && rm.isRoleAvailable(RoleManager.ROLE_HOME) && !rm.isRoleHeld(RoleManager.ROLE_HOME)) {
                startActivityForResult(rm.createRequestRoleIntent(RoleManager.ROLE_HOME), REQ_HOME);
                return;
            }
        }
        openHome();
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req == REQ_HOME) openHome();
    }

    private void openHome() {
        startActivity(new Intent(this, HomeActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        finish();
    }

    // ---------- tiện ích ----------
    private String base() { return "http://" + pc + ":" + PORT; }

    private SharedPreferences prefs() { return getSharedPreferences("pentaai", Context.MODE_PRIVATE); }

    static String http(String method, String url, String body, int timeoutMs) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(timeoutMs);
        c.setReadTimeout(timeoutMs);
        c.setRequestMethod(method);
        if (body != null) {
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            try (OutputStream o = c.getOutputStream()) { o.write(body.getBytes(StandardCharsets.UTF_8)); }
        }
        int code = c.getResponseCode();
        try (InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream()) {
            if (in == null) throw new java.io.IOException("HTTP " + code);
            ByteArrayOutputStream bo = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            for (int n; (n = in.read(buf)) > 0; ) bo.write(buf, 0, n);
            return bo.toString("UTF-8");
        } finally {
            c.disconnect();
        }
    }

    private TextView text(String s, int sp, int color) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setGravity(Gravity.CENTER);
        return t;
    }

    private Button button(String s, boolean primary) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        b.setTextColor(primary ? 0xff0b0d10 : 0xffe9edf2);
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(dp(24));
        g.setColor(primary ? 0xfff2f2f2 : 0xff181c22);
        if (!primary) g.setStroke(dp(1), 0x33ffffff);
        b.setBackground(g);
        b.setStateListAnimator(null);
        b.setMinHeight(dp(48));
        return b;
    }

    private EditText field(String hint, int type) {
        EditText e = new EditText(this);
        e.setHint(hint);
        e.setInputType(type);
        e.setSingleLine(true);
        e.setTextColor(Color.WHITE);
        e.setHintTextColor(0xff6b7380);
        e.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        e.setPadding(dp(18), dp(12), dp(18), dp(12));
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(dp(24));
        g.setColor(0xff181c22);
        g.setStroke(dp(1), 0x44ffffff);
        e.setBackground(g);
        return e;
    }

    private LinearLayout.LayoutParams wide(int top) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT);
        p.topMargin = dp(top);
        return p;
    }

    private int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }

    static void open(Context c, boolean relink) {
        c.startActivity(new Intent(c, SetupActivity.class).putExtra("relink", relink)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
    }
}
