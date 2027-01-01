package vn.pentaos.ai;

import android.graphics.Canvas;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.service.wallpaper.WallpaperService;
import android.view.SurfaceHolder;

/**
 * Hình nền động PentaOS, vẽ bằng code: ngũ giác đen liền khối (có vòng tròn giữa), cạnh trắng định kỳ
 * từ từ sáng tím rồi về trắng, chữ PentaOS sáng cùng nhịp
 * (như logo trên máy tính), các vòng ngũ giác mờ xoay ngược chiều, hạt sáng trắng bay lên,
 * trượt chậm theo khi vuốt giữa các trang (parallax). Chỉ vẽ khi đang nhìn thấy.
 */
public class PentaWallpaper extends WallpaperService {
    @Override
    public Engine onCreateEngine() { return new E(); }

    private class E extends Engine {
        static final int FPS = 30;
        private final Handler h = new Handler(Looper.getMainLooper());
        private final Runnable tick = this::frame;
        private final PentaScene scene = new PentaScene();
        private int W, H;
        private boolean visible;
        private float xOff = 1f / 3;      // trang "Màn hình chính" (trang 2/4)
        private float shown = 1f / 3;     // vị trí đang vẽ, đuổi theo xOff cho mượt
        private long last;

        @Override
        public void onSurfaceChanged(SurfaceHolder s, int format, int w, int hh) {
            super.onSurfaceChanged(s, format, w, hh);
            W = w; H = hh;
            frame();
        }

        @Override
        public void onVisibilityChanged(boolean v) {
            visible = v;
            h.removeCallbacks(tick);
            if (v) { last = 0; frame(); }
        }

        @Override
        public void onSurfaceDestroyed(SurfaceHolder s) {
            visible = false;
            h.removeCallbacks(tick);
            super.onSurfaceDestroyed(s);
        }

        @Override
        public void onDestroy() {
            h.removeCallbacks(tick);
            super.onDestroy();
        }

        @Override
        public android.os.Bundle onCommand(String action, int x, int y, int z, android.os.Bundle extras, boolean result) {
            if ("vn.pentaos.WAKE".equals(action) && !visible) {   // launcher đang hiện → chạy lại
                visible = true;
                h.removeCallbacks(tick);
                last = 0;
                frame();
            }
            return null;
        }

        @Override
        public void onOffsetsChanged(float x, float y, float xs, float ys, int xp, int yp) {
            xOff = x;
        }

        private void frame() {
            if (W == 0) return;
            long now = SystemClock.uptimeMillis();
            float dt = last == 0 ? 0 : Math.min(0.1f, (now - last) / 1000f);
            last = now;
            shown += (xOff - shown) * Math.min(1f, dt * 10);

            SurfaceHolder sh = getSurfaceHolder();
            Canvas c = null;
            try {
                c = sh.lockHardwareCanvas();
            } catch (RuntimeException e) {
                try { c = sh.lockCanvas(); } catch (RuntimeException ignored) { }
            }
            if (c == null) { schedule(); return; }
            try {
                scene.draw(c, W, H, now, dt, shown, -1f);
            } finally {
                sh.unlockCanvasAndPost(c);
            }
            schedule();
        }

        private void schedule() {
            h.removeCallbacks(tick);
            if (visible) h.postDelayed(tick, 1000 / FPS);
        }
    }
}
