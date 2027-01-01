package vn.pentaos.ai;

import android.content.Context;
import android.graphics.Canvas;
import android.os.SystemClock;
import android.view.View;

/**
 * Nền động của màn hình chính, launcher tự vẽ (không dùng hình nền động của hệ thống,
 * để hình nền hệ thống là ảnh tĩnh tối, màn hình đa nhiệm Blackview làm mờ ảnh đó).
 * Chỉ vẽ khi cửa sổ đang hiện, khoảng 30 khung/giây.
 */
public class PentaBackdrop extends View {
    private final PentaScene scene = new PentaScene();
    private float target = 1f / 3, shown = 1f / 3;
    private float glow, glowTarget;          // 0 = ngũ giác trắng, 1 = sáng tím
    private long last;
    private boolean on;

    public PentaBackdrop(Context c) { super(c); }

    /** Sáng tím (dock đang hiện) hoặc về trắng; đổi màu từ từ. */
    void setGlow(boolean on) { glowTarget = on ? 1f : 0f; }

    /** Điểm (tọa độ cửa sổ) có nằm trên ngũ giác lớn không. */
    boolean hitLogo(float x, float y) {
        int[] o = new int[2];
        getLocationInWindow(o);
        float w = getWidth(), h = getHeight();
        float cx = o[0] + w * 0.5f - (shown - 1f / 3) * 3 * w * 0.10f, cy = o[1] + h * 0.44f, r = w * 0.30f;
        return (x - cx) * (x - cx) + (y - cy) * (y - cy) < r * r;
    }

    /** 0..1: vị trí trang (parallax). */
    void setPos(float p) { target = p; }

    @Override
    protected void onWindowVisibilityChanged(int v) {
        super.onWindowVisibilityChanged(v);
        on = v == VISIBLE;
        last = 0;
        if (on) invalidate();
    }

    @Override
    protected void onDraw(Canvas c) {
        long now = SystemClock.uptimeMillis();
        float dt = last == 0 ? 0 : Math.min(0.1f, (now - last) / 1000f);
        last = now;
        shown += (target - shown) * Math.min(1f, dt * 10);
        // Sáng tím từ từ (~1,6 giây), về trắng ~1,2 giây; smoothstep cho đầu/cuối êm.
        if (glow < glowTarget) glow = Math.min(glowTarget, glow + dt / 1.6f);
        else if (glow > glowTarget) glow = Math.max(glowTarget, glow - dt / 1.2f);
        float g = glow * glow * (3 - 2 * glow);
        scene.draw(c, getWidth(), getHeight(), now, dt, shown, g);
        c.drawColor(0x40000000);                 // tối nhẹ cho chữ dễ đọc
        if (on) postInvalidateDelayed(33);
    }
}
