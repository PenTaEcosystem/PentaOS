package vn.pentaos.media;

import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.UUID;

/** Lệnh cố định của đồng hồ khi không có máy tính (slot 1 playlist, 2/3 bài kế/trước, 4 tìm video, 5 tắt video, 6 tắt nhạc, 7 hẹn giờ tắt nhạc). Kết quả cùng dạng "task" như PentaKuru trả. */
final class Remote {
    private static final int MAX_CHOICES = 12;
    private final KeepService app;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private Task now;

    private static final class Task {
        final String id = "phone-" + UUID.randomUUID().toString().substring(0, 8);
        String phase = "running", message = "", kind = "";
        JSONArray choices = new JSONArray();
    }

    Remote(KeepService app) { this.app = app; }

    synchronized JSONObject handle(String path, JSONObject in) throws JSONException {
        switch (path) {
            case "/api/hello": return new JSONObject().put("pentamedia", 1);
            case "/api/run": return run(in.optInt("slot"), in.optString("text"));
            case "/api/status": return view(find(in));
            case "/api/choose": return choose(find(in), in.optInt("index", -1));
            case "/api/cancel": {
                Task t = find(in);
                if (!t.phase.equals("completed")) end(t, "cancelled", "Đã dừng");
                return view(t);
            }
            default: throw new IllegalArgumentException("không có lệnh này");
        }
    }
    private Task find(JSONObject in) {
        if (now == null || !now.id.equals(in.optString("id"))) throw new IllegalArgumentException("Yêu cầu đã cũ");
        return now;
    }
    private static JSONObject view(Task t) throws JSONException {
        JSONArray list = new JSONArray();
        for (int i = 0; i < t.choices.length(); i++) {
            JSONObject c = t.choices.getJSONObject(i);
            list.put(new JSONObject().put("title", cut(c.optString("title"), 70)).put("note", cut(c.optString("note"), 40)));
        }
        return new JSONObject().put("task", new JSONObject().put("id", t.id).put("phase", t.phase).put("message", t.message).put("choices", list));
    }
    private static String cut(String s, int n) { return s.length() > n ? s.substring(0, n - 1) + "…" : s; }

    private synchronized void end(Task t, String phase, String message) {
        if (!t.phase.equals("running") && !t.phase.equals("choose")) return;
        t.phase = phase;
        t.message = message == null ? "" : message;
        t.choices = new JSONArray();
    }
    private synchronized void offer(Task t, String kind, String question, JSONArray list) {
        if (!t.phase.equals("running")) return;
        if (list.length() == 0) { end(t, "failed", "Không có gì để chọn"); return; }
        while (list.length() > MAX_CHOICES) list.remove(list.length() - 1);
        t.kind = kind;
        t.choices = list;
        t.message = question;
        t.phase = "choose";
    }

    private JSONObject run(int slot, String text) throws JSONException {
        Task t = now = new Task();
        app.stayAwake();
        switch (slot) {
            case 1:
                ui.post(() -> KeepService.music(app).call("playlists", null, 25_000, (ok, v) -> {
                    if (!ok) { end(t, "failed", v); return; }
                    try { offer(t, "playlist", "Chọn playlist", new JSONArray(v)); }
                    catch (JSONException e) { end(t, "failed", "PentaMusic trả dữ liệu lạ"); }
                }));
                break;
            case 2: step(t, "nexttrack"); break;
            case 3: step(t, "previoustrack"); break;
            case 4: new Thread(() -> search(t, text)).start(); break;
            case 5:
                ui.post(() -> {
                    boolean open = KeepService.openClip() != null;
                    KeepService.closeClip();
                    end(t, "completed", open ? "Đã tắt video" : "Không có video đang mở");
                });
                break;
            case 6:
                ui.post(() -> end(t, "completed", KeepService.stopMusic() ? "Đã tắt nhạc" : "Không có nhạc đang phát"));
                break;
            case 7: offer(t, "timer", "Tắt nhạc sau", timers()); break;
            default: throw new IllegalArgumentException("không có lệnh này");
        }
        return view(t);
    }
    private static final int[] MINUTES = {15, 30, 45, 60, 90, 120};
    /** Các mốc hẹn giờ; đang hẹn thì dòng đầu là huỷ. key = số phút, "0" = huỷ. */
    private static JSONArray timers() throws JSONException {
        JSONArray list = new JSONArray();
        long left = KeepService.sleepLeft();
        if (left > 0) list.put(new JSONObject().put("key", "0").put("title", "Huỷ hẹn giờ").put("note", "Còn " + Math.max(1, Math.round(left / 60_000.0)) + " phút"));
        for (int m : MINUTES) list.put(new JSONObject().put("key", String.valueOf(m)).put("title", m < 60 || m % 60 != 0 ? m + " phút" : m / 60 + " giờ"));
        return list;
    }
    private void step(Task t, String name) { ui.post(() -> KeepService.music(app).call("step", name, 25_000, told(t, ""))); }
    /** Trang trả tên bài dưới dạng chuỗi JSON. */
    private Site.Reply told(Task t, String before) {
        return (ok, v) -> {
            String text = v;
            if (ok) try { text = before + new JSONArray("[" + v + "]").optString(0); } catch (JSONException e) { text = ""; }
            end(t, ok ? "completed" : "failed", text);
        };
    }

    private JSONObject choose(Task t, int index) throws JSONException {
        if (!t.phase.equals("choose") || index < 0 || index >= t.choices.length()) throw new IllegalArgumentException("Danh sách đã cũ");
        JSONObject c = t.choices.getJSONObject(index);
        String key = c.getString("key"), title = c.optString("title");
        t.phase = "running";
        t.message = "";
        t.choices = new JSONArray();
        app.stayAwake();
        if (t.kind.equals("timer")) {
            int m = Integer.parseInt(key);
            ui.post(() -> {
                KeepService.sleepIn(m * 60_000L);
                end(t, "completed", m == 0 ? "Đã huỷ hẹn giờ" : "Tắt nhạc lúc " + new java.text.SimpleDateFormat("HH:mm", java.util.Locale.US).format(new java.util.Date(System.currentTimeMillis() + m * 60_000L)));
            });
        }
        else if (t.kind.equals("playlist")) ui.post(() -> KeepService.music(app).call("playlist", key, 35_000, told(t, "Đang phát: ")));
        else ui.post(() -> {
            KeepService.playVideo(app, key);
            KeepService.clip(app).call("video", null, "/embed/" + key, 40_000, (ok, v) ->
                end(t, ok ? "completed" : "failed", !ok ? v : Settings.canDrawOverlays(app) ? "Đang mở: " + title : "Đang phát tiếng. Bật «Hiển thị trên ứng dụng khác» để thấy hình"));
        });
        return view(t);
    }

    /** "Video về kiến thức" → tìm "kiến thức"; để trống chủ đề thì lấy video phổ biến. */
    static String topic(String text) {
        return text.trim().replaceFirst("(?iu)^(mở |xem |tìm )?(video|viedo|clip)\\s*", "").replaceFirst("(?iu)^(về|đề xuất)(\\s+|$)", "").trim();
    }
    private void search(Task t, String text) {
        try {
            String q = topic(text);
            String url = KeepService.CLIP + "api/v1/" + (q.isEmpty() ? "popular" : "search?type=video&q=" + URLEncoder.encode(q, "UTF-8"));
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(10_000);
            c.setReadTimeout(20_000);
            if (c.getResponseCode() != 200) throw new IllegalStateException("PentaClip báo lỗi " + c.getResponseCode());
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            try (InputStream in = c.getInputStream()) {
                byte[] b = new byte[16384];
                for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
            }
            JSONArray all = new JSONArray(out.toString("UTF-8")), list = new JSONArray();
            for (int i = 0; i < all.length() && list.length() < MAX_CHOICES; i++) {
                JSONObject v = all.getJSONObject(i);
                String id = v.optString("videoId");
                if (!id.matches("[A-Za-z0-9_-]{6,20}") || v.optBoolean("liveNow")) continue;   // embed không phát được video trực tiếp
                list.put(new JSONObject().put("key", id).put("title", v.optString("title")).put("note", v.optString("author")));
            }
            offer(t, "video", "Chọn video", list);
        } catch (Exception e) {
            end(t, "failed", e instanceof IllegalStateException ? e.getMessage() : "Không tới được PentaClip. Kiểm tra mạng");
        }
    }
}
