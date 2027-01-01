package vn.pentaos.media;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.Presentation;
import android.content.Context;
import android.content.Intent;
import android.content.MutableContextWrapper;
import android.content.pm.ApplicationInfo;
import android.hardware.display.DisplayManager;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.Display;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;

/** Một trang web do dịch vụ nền giữ: đóng màn hình thì trang vẫn sống, mở lại thì gắn vào màn hình. */
final class Site {
    interface Reply { void done(boolean ok, String value); }
    interface Watcher { void changed(Site site); }

    private static final long IDLE_MS = 60_000;
    private static String bridge;

    final String home;
    final Context app;
    boolean playing, has;
    String title = "", artist = "", art = "";

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final String host;
    private final Watcher watcher;
    private final MutableContextWrapper wrapper;
    private final Map<Integer, Reply> waiting = new HashMap<>();
    private int ticket;
    private volatile long heard;   // số lần trang báo còn chạy
    private boolean ready;
    private Web web;
    private Page page;
    private final Runnable rest = () -> { if (web != null && !busy()) web.onPause(); };

    Site(Context app, String home, Watcher watcher) {
        this.app = app;
        this.home = home;
        this.host = Uri.parse(home).getHost();
        this.watcher = watcher;
        this.wrapper = new MutableContextWrapper(app);
        create(home);
    }

    /** Android báo "không nhìn thấy" khi rời app và trang sẽ tự ngưng; ở đây trang luôn được coi là đang mở. */
    private static final class Web extends WebView {
        Web(Context c) { super(c); }
        @Override protected void onWindowVisibilityChanged(int visibility) { super.onWindowVisibilityChanged(View.VISIBLE); }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private void create(String url) {
        if ((app.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0) WebView.setWebContentsDebuggingEnabled(true);   // chỉ bản thử
        web = new Web(wrapper);
        web.setBackgroundColor(0xff000000);
        // Bộ vẽ trang là tiến trình riêng: giữ mức ưu tiên cao cả khi không ai nhìn, nếu không Android giết nó trước.
        web.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.addJavascriptInterface(new Bridge(), "PentaApp");
        web.setWebViewClient(new Client());
        web.setWebChromeClient(new Chrome());
        park();
        load(url);
    }

    void load(String url) {
        ready = false;
        wake();
        web.loadUrl(url);
    }

    String url() { return web == null || web.getUrl() == null ? "" : web.getUrl(); }
    boolean back() {
        if (web == null || !web.canGoBack()) return false;
        web.goBack();
        return true;
    }

    void attach(Page to) {
        if (page != null && page != to) page.release(web);
        page = to;
        wrapper.setBaseContext(to);
        unhook();
        to.show(web);
        wake();
    }
    void detach(Page from) {
        if (page != from) return;
        from.release(web);
        unhook();
        page = null;
        wrapper.setBaseContext(app);
        park();
        idle();
    }
    /** Màn hình bị che hoặc tắt: vẫn là của màn hình đó, nhưng trang chuyển sang chỗ giữ để không bị đóng băng. */
    void hide(Page from) {
        if (page != from) return;
        unhook();
        park();
        idle();
    }
    Page page() { return page; }

    private static FrameLayout stage;
    /** Trang không gắn vào cửa sổ đang hiện thì Android đóng băng nó sau ít phút và lệnh từ đồng hồ không đánh thức được.
     *  Lúc không có màn hình nào giữ, gắn trang vào một màn hình ảo riêng của app: không ai thấy, không vẽ gì. */
    private void park() {
        try {
            if (stage == null) {
                Display hidden = app.getSystemService(DisplayManager.class).createVirtualDisplay("penta-nen", 360, 640, 160, null, 0).getDisplay();
                Presentation window = new Presentation(app, hidden);
                FrameLayout box = new FrameLayout(window.getContext());
                window.setContentView(box);
                window.show();
                stage = box;
            }
            stage.addView(web, new FrameLayout.LayoutParams(-1, -1));
        } catch (RuntimeException e) { Log.w(KeepService.TAG, "chưa có chỗ giữ trang: " + e); }
    }

    private boolean busy() { return playing || !waiting.isEmpty() || page != null && page.visible; }
    void wake() {
        ui.removeCallbacks(rest);
        if (web != null) web.onResume();
        idle();
    }
    /** Không phát, không ai xem: cho trang nghỉ để đỡ pin. Trang vẫn nằm sẵn trong bộ nhớ. */
    void idle() {
        ui.removeCallbacks(rest);
        ui.postDelayed(rest, IDLE_MS);
    }

    void act(String name) {
        wake();
        run("window.__penta&&__penta.act(" + JSONObject.quote(name) + ")");
    }
    void pip(boolean on) { run("window.__penta&&__penta.pip(" + on + ")"); }
    private void run(String js) { if (web != null) web.evaluateJavascript(js, null); }

    /** Gọi một việc trong trang rồi đợi kết quả; trang chưa sẵn sàng thì gọi lại tới khi được. */
    void call(String name, String arg, long ms, Reply reply) { call(name, arg, null, ms, reply); }
    private void unhook() { if (web != null && web.getParent() != null) ((ViewGroup) web.getParent()).removeView(web); }
    /** `page`: chỉ gọi khi đã sang đúng trang có đoạn này trong địa chỉ. */
    void call(String name, String arg, String page, long ms, Reply reply) {
        wake();
        int id = ++ticket;
        waiting.put(id, reply);
        ui.postDelayed(() -> finish(id, false, "Trang không trả lời. Kiểm tra mạng trên điện thoại"), ms);
        // Trang vừa tạo còn trống một lúc: chỉ gọi khi đã thật sự ở đúng trang web.
        String at = "location.host===" + JSONObject.quote(host) + (page == null ? "" : "&&location.href.includes(" + JSONObject.quote(page) + ")");
        String js = "(()=>{if(!(" + at + ")||document.readyState==='loading'||!window.__penta)return 0;__penta.call(" + id + ","
            + JSONObject.quote(name) + "," + (arg == null ? "null" : JSONObject.quote(arg)) + ");return 1})()";
        send(id, js);
        // Trang bị đóng băng vẫn nhận mã nhưng hẹn giờ và mạng đứng im: dò bằng hẹn giờ, im thì dựng lại trang rồi gửi tiếp.
        if (page == null && ready && !playing) {
            long asked = heard;
            run("setTimeout(()=>PentaApp.alive(),0)");
            ui.postDelayed(() -> { if (heard == asked && waiting.containsKey(id) && !playing) { Log.w(KeepService.TAG, "trang im lặng, mở lại"); renew(); send(id, js); } }, 4000);
        }
    }
    /** Không đợi trang tải xong hẳn: trang video vừa phát vừa tải, có khi cả phút. */
    private void send(int id, String js) {
        if (!waiting.containsKey(id) || web == null) return;
        if (host.equals(Uri.parse(url()).getHost())) web.evaluateJavascript(bridge(), null);   // đã có thì không nạp lại
        web.evaluateJavascript(js, sent -> { if (!"1".equals(sent)) ui.postDelayed(() -> send(id, js), 250); });
    }
    private void finish(int id, boolean ok, String value) {
        Reply reply = waiting.remove(id);
        if (reply == null) return;
        reply.done(ok, value);
        idle();
    }

    private void renew() {
        Page was = page;
        Web old = web;
        if (was != null) was.release(old);
        unhook();
        old.destroy();
        playing = has = false;
        create(home);
        if (was != null && was.visible) attach(was);
        watcher.changed(this);
    }

    void destroy() {
        ui.removeCallbacksAndMessages(null);
        for (Reply reply : waiting.values().toArray(new Reply[0])) reply.done(false, "Đã tắt");
        waiting.clear();
        if (page != null) page.release(web);
        page = null;
        unhook();
        if (web != null) web.destroy();
        web = null;
        playing = has = false;
    }

    private String bridge() {
        if (bridge == null) try (InputStream in = app.getAssets().open("bridge.js")) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] b = new byte[8192];
            for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
            bridge = out.toString("UTF-8");
        } catch (Exception e) { throw new IllegalStateException(e); }
        return bridge;
    }

    private final class Bridge {
        @JavascriptInterface public void event(String json) {
            ui.post(() -> {
                try {
                    JSONObject o = new JSONObject(json);
                    playing = o.optBoolean("playing");
                    has = o.optBoolean("has");
                    title = o.optString("title");
                    artist = o.optString("artist");
                    art = o.optString("art");
                } catch (Exception ignored) { return; }
                if (web == null) return;
                if (playing) ui.removeCallbacks(rest); else idle();
                watcher.changed(Site.this);
            });
        }
        @JavascriptInterface public void alive() { heard++; }
        @JavascriptInterface public void reply(int id, boolean ok, String value) { ui.post(() -> finish(id, ok, value)); }
    }

    private final class Client extends WebViewClient {
        @Override public void onPageStarted(WebView v, String url, android.graphics.Bitmap icon) {
            ready = false;
            if (host.equals(Uri.parse(url).getHost())) v.evaluateJavascript(bridge(), null);
        }
        @Override public void onPageFinished(WebView v, String url) {
            if (!host.equals(Uri.parse(url).getHost())) return;
            v.evaluateJavascript(bridge(), done -> ready = true);
        }
        @Override public boolean shouldOverrideUrlLoading(WebView v, android.webkit.WebResourceRequest r) {
            Uri u = r.getUrl();
            if ("https".equals(u.getScheme()) && host.equals(u.getHost())) return false;
            if (!r.isForMainFrame()) return !"https".equals(u.getScheme());
            // Liên kết ra ngoài thì mở bằng trình duyệt, để trang lạ không chạm được vào cầu nối của app.
            if ("https".equals(u.getScheme()) || "http".equals(u.getScheme())) try {
                app.startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            } catch (Exception ignored) { }
            return true;
        }
        @Override public void onReceivedError(WebView v, android.webkit.WebResourceRequest r, android.webkit.WebResourceError e) {
            // Mất mạng lúc mở máy: thử lại, để lúc cần thì trang đã sẵn.
            if (r.isForMainFrame()) ui.postDelayed(() -> { if (web == v && !ready) v.reload(); }, 15_000);
        }
        @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
            if (web == v) renew(); else v.destroy();
            return true;
        }
    }

    private final class Chrome extends WebChromeClient {
        @Override public void onShowCustomView(View view, CustomViewCallback callback) {
            if (page == null) callback.onCustomViewHidden(); else page.fullscreen(view, callback);
        }
        @Override public void onHideCustomView() { if (page != null) page.endFullscreen(); }
    }
}
