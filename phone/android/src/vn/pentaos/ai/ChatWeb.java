package vn.pentaos.ai;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Khung chat PentaAI: trang do máy tính phục vụ (pentaphone-link). Điện thoại chỉ giữ
 * mã ghép nối, không giữ tài khoản AI nào. Thử lần lượt các đường tới máy tính.
 */
@SuppressLint("ViewConstructor")
public class ChatWeb extends WebView {
    static final String DEFAULT_HOSTS = "http://127.0.0.1:3911";
    private final SharedPreferences prefs;
    private String[] hosts = new String[0];
    private int hostIdx;
    boolean loaded;
    boolean embed;          // nằm trong khung làm việc (ẩn tiêu đề trùng)
    boolean offline;        // lần thử gần nhất không tới được máy tính

    /**
     * Hỏi AI của Google khi không có máy tính: gửi câu sang app Gemini (tài khoản Google trên điện thoại,
     * không cần key); không có Gemini thì app Google, cuối cùng là tìm kiếm web.
     */
    static void askGoogle(Context c, String text) {
        String[] pkgs = { "com.google.android.apps.bard", "com.google.android.googlequicksearchbox" };
        for (String pkg : pkgs) {
            if (text.isEmpty()) {           // chỉ mở app
                Intent l = c.getPackageManager().getLaunchIntentForPackage(pkg);
                if (l != null) { c.startActivity(l.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return; }
                continue;
            }
            Intent i = new Intent(Intent.ACTION_SEND).setType("text/plain").setPackage(pkg)
                .putExtra(Intent.EXTRA_TEXT, text).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            if (i.resolveActivity(c.getPackageManager()) != null) {
                try { c.startActivity(i); return; } catch (RuntimeException ignored) { }
            }
        }
        try {
            c.startActivity(new Intent(Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, text)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } catch (RuntimeException ignored) { }
    }

    @SuppressLint("SetJavaScriptEnabled")
    public ChatWeb(Context c) {
        super(c);
        prefs = c.getSharedPreferences("pentaai", Context.MODE_PRIVATE);
        setBackgroundColor(0xff0b0d10);
        WebSettings s = getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setCacheMode(WebSettings.LOAD_NO_CACHE);
        setWebViewClient(new Client());
        addJavascriptInterface(new Phone(c.getApplicationContext()), "PentaOS");
    }

    /** Gửi một câu vào khung chat (từ ô chat nhanh ở màn hình chính). */
    void send(String text) {
        String js = "window.pentaSend && window.pentaSend(" + JSONObject.quote(text) + ")";
        if (loaded) evaluateJavascript(js, null);
        else { pending = text; connect(); }
    }
    private String pending;

    /** Trang chat (từ máy tính đã ghép nối) được mở app trên điện thoại, như PentaAI mở app trên Linux. */
    static class Phone {
        private final Context c;
        Phone(Context c) { this.c = c; }

        private java.util.List<ResolveInfo> launchable() {
            Intent main = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
            return c.getPackageManager().queryIntentActivities(main, 0);
        }

        @JavascriptInterface
        public String apps() {
            PackageManager pm = c.getPackageManager();
            JSONArray a = new JSONArray();
            for (ResolveInfo r : launchable()) {
                try {
                    a.put(new JSONObject().put("l", String.valueOf(r.loadLabel(pm))).put("p", r.activityInfo.packageName));
                } catch (org.json.JSONException ignored) { }
            }
            return a.toString();
        }

        /** Khung chat báo AI đang trả lời: logo PentaOS quay nhanh như trên máy tính. */
        @JavascriptInterface
        public void busy(boolean b) {
            new android.os.Handler(android.os.Looper.getMainLooper()).post(() -> {
                if (HomeActivity.live != null) HomeActivity.live.setBusy(b);
            });
        }

        /** Tìm app theo tên gói hoặc tên hiển thị (gõ không dấu cũng được). */
        private ResolveInfo find(String what) {
            PackageManager pm = c.getPackageManager();
            String q = HomeActivity.fold(what.trim());
            if (q.isEmpty()) return null;
            ResolveInfo best = null;
            int bestScore = 0;
            for (ResolveInfo r : launchable()) {
                String pkg = r.activityInfo.packageName, l = HomeActivity.fold(String.valueOf(r.loadLabel(pm)));
                int score = pkg.equals(what.trim()) ? 4 : l.equals(q) ? 3 : l.startsWith(q) ? 2 : l.contains(q) ? 1 : 0;
                if (score > bestScore) { best = r; bestScore = score; }
            }
            return best;
        }

        private String label(ResolveInfo r) { return String.valueOf(r.loadLabel(c.getPackageManager())); }

        /** Mở app. Trả về tên app đã mở, rỗng nếu không thấy. */
        @JavascriptInterface
        public String open(String what) {
            ResolveInfo best = find(what);
            if (best == null) return "";
            Intent i = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                .setClassName(best.activityInfo.packageName, best.activityInfo.name)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
            c.startActivity(i);
            return label(best);
        }

        /** Gỡ app: Android hiện hộp hỏi "Gỡ cài đặt?", người dùng bấm OK mới gỡ. Không gỡ app hệ thống và chính PentaOS. */
        @JavascriptInterface
        public String uninstall(String what) {
            ResolveInfo r = find(what);
            if (r == null) return "";
            String pkg = r.activityInfo.packageName;
            if (pkg.equals(c.getPackageName())) return "!PentaOS";
            if ((r.activityInfo.applicationInfo.flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0)
                return "!" + label(r);
            c.startActivity(new Intent(Intent.ACTION_DELETE, Uri.parse("package:" + pkg))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            return label(r);
        }

        /** Đóng app chạy ngầm (giải phóng RAM). "*" = tất cả. Trả về số app đã đóng hoặc tên app. */
        @JavascriptInterface
        public String close(String what) {
            android.app.ActivityManager am = (android.app.ActivityManager) c.getSystemService(Context.ACTIVITY_SERVICE);
            if ("*".equals(what.trim()) || what.trim().isEmpty()) {
                java.util.Set<String> done = new java.util.HashSet<>();
                for (ResolveInfo r : launchable()) {
                    String pkg = r.activityInfo.packageName;
                    if (pkg.equals(c.getPackageName()) || !done.add(pkg)) continue;
                    am.killBackgroundProcesses(pkg);
                }
                return String.valueOf(done.size());
            }
            ResolveInfo r = find(what);
            if (r == null) return "";
            am.killBackgroundProcesses(r.activityInfo.packageName);
            return label(r);
        }

        /**
         * Dọn cả máy: đóng app chạy ngầm rồi gọi lệnh hệ thống "Xóa bộ nhớ đệm của mọi ứng dụng"
         * (Android 11+, cần quyền Truy cập mọi tệp; Android hỏi xác nhận một lần).
         * Trả về "ok", "perm" (vừa mở trang cấp quyền) hoặc "old" (Android quá cũ).
         */
        private String cleanAll() {
            close("*");
            if (android.os.Build.VERSION.SDK_INT < 30) return "old";
            if (!android.os.Environment.isExternalStorageManager()) {
                c.startActivity(new Intent(android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:" + c.getPackageName())).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                return "perm";
            }
            final HomeActivity a = HomeActivity.live;
            if (a == null) return "";
            a.runOnUiThread(() -> {
                try { a.startActivityForResult(new Intent(android.os.storage.StorageManager.ACTION_CLEAR_APP_CACHE), 77); }
                catch (RuntimeException ignored) { }
            });
            return "ok";
        }

        /** Mở trang thông tin app (Bộ nhớ → Xóa bộ nhớ đệm): Android không cho app khác tự xóa cache. */
        @JavascriptInterface
        public String cache(String what) {
            if ("*".equals(what.trim())) return cleanAll();
            ResolveInfo r = find(what);
            if (r == null) return "";
            c.startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:" + r.activityInfo.packageName)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            return label(r);
        }
    }

    /** Danh sách địa chỉ máy tính: Tailscale trước (dùng được ở mọi nơi), rồi Wi-Fi, cuối cùng cáp USB.
     *  first: địa chỉ vừa nối được; pc: địa chỉ máy tính tự báo (/api/hello "hosts"). */
    static String joinHosts(String first, JSONArray pc) {
        java.util.LinkedHashSet<String> out = new java.util.LinkedHashSet<>();
        java.util.List<String> all = new java.util.ArrayList<>();
        if (pc != null) for (int i = 0; i < pc.length(); i++) all.add(pc.optString(i));
        if (first != null) all.add(first);
        for (String h : all) if (h.matches("https?://100\\.(6[4-9]|[7-9]\\d|1[01]\\d|12[0-7])\\..*")) out.add(h);
        for (String h : all) if (!h.isEmpty() && !h.contains("127.0.0.1")) out.add(h);
        out.add(DEFAULT_HOSTS);
        return android.text.TextUtils.join(",", out);
    }

    /** Nối được máy tính rồi: hỏi nó đang có những địa chỉ nào (đổi Wi-Fi, bật Tailscale…) để lần sau tự tìm. */
    private void refreshHosts(String current) {
        new Thread(() -> {
            try {
                JSONObject j = new JSONObject(SetupActivity.http("GET", current + "/api/hello", null, 8000));
                JSONArray hs = j.optJSONArray("hosts");
                if (hs == null || hs.length() == 0) return;
                String joined = joinHosts(current.contains("127.0.0.1") ? null : current, hs);
                if (!joined.equals(prefs.getString("hosts", ""))) prefs.edit().putString("hosts", joined).apply();
            } catch (Exception ignored) { }
        }).start();
    }

    /** Lưu mã ghép nối và địa chỉ máy tính do máy tính gửi sang qua adb. */
    static boolean takePairing(Context c, Intent i) {
        if (i == null) return false;
        String t = i.getStringExtra("token"), hs = i.getStringExtra("hosts");
        if (t == null && hs == null) return false;
        SharedPreferences.Editor e = c.getSharedPreferences("pentaai", Context.MODE_PRIVATE).edit();
        if (t != null) e.putString("token", t.trim());
        if (hs != null) e.putString("hosts", hs.trim());
        e.apply();
        return true;
    }

    void connect() {
        loaded = false;
        hosts = prefs.getString("hosts", DEFAULT_HOSTS).split("[,\\s]+");
        hostIdx = 0;
        if (prefs.getString("token", "").isEmpty()) {
            offline = true;
            page("Chưa kết nối máy tính", "Điện thoại và máy tính PentaOS cùng Wi-Fi, bấm Kết nối rồi nhập tên người dùng.");
            return;
        }
        loadHost();
    }

    private void loadHost() {
        loadUrl(hosts[hostIdx] + (embed ? "/m?e=1" : "/m") + "#t=" + Uri.encode(prefs.getString("token", "")));
    }

    private void page(String title, String body) {
        String html = "<!DOCTYPE html><meta name=viewport content='width=device-width,initial-scale=1'>"
            + "<body style='margin:0;height:100vh;display:flex;flex-direction:column;align-items:center;"
            + "justify-content:center;gap:10px;background:#0b0d10;color:#8a94a3;font:16px system-ui;"
            + "text-align:center;padding:24px;box-sizing:border-box'>"
            + "<b style='color:#e9edf2;font-size:22px'>PentaAI</b><div style='color:#e5534b'>" + title + "</div>"
            + "<div>" + body + "</div>"
            + "<a href='pentaai://retry' style='margin-top:14px;padding:10px 22px;border-radius:20px;"
            + "background:#f2f2f2;color:#0b0d10;text-decoration:none'>"
            + (prefs.getString("token", "").isEmpty() ? "Kết nối" : "Thử lại") + "</a>"
            + "<a href='pentaai://google' style='padding:10px 22px;border-radius:20px;border:1px solid #3a4250;"
            + "color:#e9edf2;text-decoration:none'>Hỏi Gemini (AI của Google)</a></body>";
        loadDataWithBaseURL("pentaai://offline/", html, "text/html", "utf-8", null);
    }

    private class Client extends WebViewClient {
        @Override
        public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if ("pentaai".equals(u.getScheme())) {
                if ("google".equals(u.getHost())) { askGoogle(getContext(), ""); return true; }
                if ("setup".equals(u.getHost()) || prefs.getString("token", "").isEmpty())
                    SetupActivity.open(getContext(), true);
                else connect();
                return true;
            }
            if (u.getHost() != null && hosts.length > 0
                && !u.getHost().equals(Uri.parse(hosts[hostIdx]).getHost())) {
                try {   // liên kết ngoài: mở bằng trình duyệt
                    getContext().startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                } catch (Exception ignored) { }
                return true;
            }
            return false;
        }

        @Override
        public void onPageFinished(WebView v, String url) {
            if (url != null && url.startsWith("http")) {
                loaded = true;
                offline = false;
                refreshHosts(hosts[hostIdx]);
                if (pending != null) { String t = pending; pending = null; send(t); }
            }
        }

        @Override
        public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
            if (!r.isForMainFrame()) return;
            if (++hostIdx < hosts.length) { loadHost(); return; }
            offline = true;
            if (pending != null) { String t = pending; pending = null; askGoogle(getContext(), t); }
            page("Không thấy máy tính", "Máy tính PentaOS đang tắt hoặc chưa nối mạng.<br>"
                + "Bật máy tính hoặc cắm cáp rồi bấm Thử lại.");
        }
    }
}
