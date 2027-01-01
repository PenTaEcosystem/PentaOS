package vn.pentaos.media;

import android.util.Log;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Cửa nhận lệnh cho Zepp, chỉ mở trong chính điện thoại (127.0.0.1), chỉ làm được năm lệnh trong Remote. */
final class Server extends Thread {
    static final int PORT = 3912;
    private static final int MAX = 16 * 1024;
    private final Remote remote;
    private final ExecutorService pool = Executors.newFixedThreadPool(4);
    private volatile boolean closed;
    private volatile ServerSocket socket;

    Server(Remote remote) { super("penta-cua"); this.remote = remote; }

    void close() {
        closed = true;
        try { if (socket != null) socket.close(); } catch (IOException ignored) { }
        pool.shutdown();
    }
    @Override public void run() {
        while (!closed) {
            try (ServerSocket s = new ServerSocket(PORT, 8, InetAddress.getByAddress(new byte[]{127, 0, 0, 1}))) {
                socket = s;
                while (!closed) { Socket c = s.accept(); pool.execute(() -> serve(c)); }
            } catch (Exception e) {
                if (closed) return;
                Log.w(KeepService.TAG, "cửa đồng hồ: " + e);
                try { sleep(3000); } catch (InterruptedException x) { return; }
            }
        }
    }

    private void serve(Socket c) {
        try (Socket s = c) {
            s.setSoTimeout(5000);
            InputStream in = s.getInputStream();
            ByteArrayOutputStream head = new ByteArrayOutputStream();
            int end = 0;
            for (int b; end < 4 && head.size() < MAX && (b = in.read()) >= 0; ) {
                head.write(b);
                end = b == (end % 2 == 0 ? '\r' : '\n') ? end + 1 : b == '\r' ? 1 : 0;
            }
            if (end < 4) return;
            String[] lines = head.toString("UTF-8").split("\r\n");
            String[] first = lines[0].split(" ");
            String host = "", mark = "";
            int size = 0;
            for (String line : lines) {
                int k = line.indexOf(':');
                if (k < 0) continue;
                String name = line.substring(0, k).trim().toLowerCase(), value = line.substring(k + 1).trim();
                if (name.equals("host")) host = value;
                if (name.equals("x-pentaos")) mark = value;
                if (name.equals("content-length")) try { size = Integer.parseInt(value); } catch (NumberFormatException e) { size = -1; }
            }
            // Trang web trong trình duyệt không tự gửi được X-PentaOS sang địa chỉ này, nên không điều khiển ké được.
            if (first.length < 2 || !mark.equals("1") || !(host.equals("127.0.0.1:" + PORT) || host.equals("localhost:" + PORT))) {
                answer(s, 403, new JSONObject().put("error", "không được phép"));
                return;
            }
            if (size < 0 || size > MAX) { answer(s, 413, new JSONObject().put("error", "quá dài")); return; }
            byte[] body = new byte[size];
            for (int at = 0, n; at < size; at += n) if ((n = in.read(body, at, size - at)) < 0) return;
            JSONObject args = size == 0 ? new JSONObject() : new JSONObject(new String(body, StandardCharsets.UTF_8));
            try { answer(s, 200, remote.handle(first[1], args)); }
            catch (IllegalArgumentException e) { answer(s, 400, new JSONObject().put("error", e.getMessage())); }
        } catch (Exception e) { Log.w(KeepService.TAG, "yêu cầu hỏng: " + e); }
    }
    private static void answer(Socket s, int code, JSONObject o) throws IOException {
        byte[] b = o.toString().getBytes(StandardCharsets.UTF_8);
        s.getOutputStream().write(("HTTP/1.1 " + code + " OK\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: " + b.length + "\r\nConnection: close\r\n\r\n").getBytes(StandardCharsets.US_ASCII));
        s.getOutputStream().write(b);
        s.getOutputStream().flush();
    }
}
