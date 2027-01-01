package vn.pentaos.ai;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.view.View;
import android.view.animation.AccelerateDecelerateInterpolator;
import android.view.animation.OvershootInterpolator;
import android.view.animation.PathInterpolator;

/**
 * Logo PentaOS động, giống logo trên máy tính (logo/PentaLogo.qml):
 * ngũ giác chia 5 tam giác, tâm là vòng tròn rỗng. Mỗi nhịp xoay 72°,
 * một tam giác bung ra rồi thu về. busy = AI đang trả lời: quay nhanh hơn.
 */
public class PentaLogoView extends View {
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path tri = new Path();
    private int active;
    private float rotation, pop;
    private boolean busy, running;
    private ValueAnimator spin, popAnim;
    int lineColor = 0xfff2f2f2, fillColor = Color.TRANSPARENT, accent = 0xfff2f2f2;

    private final Runnable step = new Runnable() {
        @Override
        public void run() {
            active = (active + 1) % 5;
            float from = rotation, to = (float) (Math.ceil(rotation / 72f) * 72f) + 72f;
            if (spin != null) spin.cancel();
            spin = ValueAnimator.ofFloat(from, to);
            spin.setDuration(busy ? 420 : 700);
            spin.setInterpolator(new PathInterpolator(0.65f, 0f, 0.35f, 1f));   // InOutCubic
            spin.addUpdateListener(a -> { rotation = (float) a.getAnimatedValue(); invalidate(); });
            spin.start();
            if (popAnim != null) popAnim.cancel();
            int up = busy ? 160 : 260, hold = busy ? 60 : 180, down = busy ? 200 : 340;
            popAnim = ValueAnimator.ofFloat(0f, 1f);
            popAnim.setDuration(up + hold + down);
            final OvershootInterpolator outBack = new OvershootInterpolator(1.7f);
            final AccelerateDecelerateInterpolator inOut = new AccelerateDecelerateInterpolator();
            popAnim.addUpdateListener(a -> {
                float ms = a.getAnimatedFraction() * (up + hold + down);
                pop = ms < up ? outBack.getInterpolation(ms / up)
                    : ms < up + hold ? 1f
                    : 1f - inOut.getInterpolation((ms - up - hold) / down);
                invalidate();
            });
            popAnim.start();
            if (running) postDelayed(this, busy ? 650 : 1600);
        }
    };

    public PentaLogoView(Context c) {
        super(c);
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeJoin(Paint.Join.ROUND);
        fill.setStyle(Paint.Style.FILL);
    }

    void setBusy(boolean b) {
        if (busy == b) return;
        busy = b;
        restart();
    }

    private void restart() {
        removeCallbacks(step);
        if (running) post(step);
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        running = true;
        restart();
    }

    @Override
    protected void onDetachedFromWindow() {
        running = false;
        removeCallbacks(step);
        if (spin != null) spin.cancel();
        if (popAnim != null) popAnim.cancel();
        super.onDetachedFromWindow();
    }

    @Override
    protected void onVisibilityChanged(View v, int vis) {
        super.onVisibilityChanged(v, vis);
        boolean on = vis == VISIBLE && isAttachedToWindow();
        if (on != running) { running = on; restart(); }
    }

    private static int tint(int base, int accent, float k) {
        k = Math.max(0f, Math.min(1f, k));
        int a = Math.round(Color.alpha(base) + (Color.alpha(accent) - Color.alpha(base)) * k);
        int r = Math.round(Color.red(base) + (Color.red(accent) - Color.red(base)) * k);
        int g = Math.round(Color.green(base) + (Color.green(accent) - Color.green(base)) * k);
        int bl = Math.round(Color.blue(base) + (Color.blue(accent) - Color.blue(base)) * k);
        return Color.argb(a, r, g, bl);
    }

    @Override
    protected void onDraw(Canvas c) {
        float s = Math.min(getWidth(), getHeight()), r = s * 0.40f, stroke = Math.max(1.5f, s * 0.05f);
        float cx = getWidth() / 2f, cy = getHeight() / 2f;
        line.setColor(lineColor);
        line.setStrokeWidth(stroke);
        c.save();
        c.rotate(rotation, cx, cy);
        for (int i = 0; i < 5; i++) {
            boolean on = i == active;
            double dir = Math.toRadians(-90 + 72 * i + 36);
            float out = on ? pop * s * 0.09f : 0f;
            float ox = (float) Math.cos(dir) * out, oy = (float) Math.sin(dir) * out;
            double a1 = Math.toRadians(-90 + 72 * i), a2 = Math.toRadians(-90 + 72 * (i + 1));
            tri.reset();
            tri.moveTo(cx + ox, cy + oy);
            tri.lineTo(cx + ox + (float) Math.cos(a1) * r, cy + oy + (float) Math.sin(a1) * r);
            tri.lineTo(cx + ox + (float) Math.cos(a2) * r, cy + oy + (float) Math.sin(a2) * r);
            tri.close();
            int f = on && pop > 0.05f ? tint(fillColor, accent, pop) : fillColor;
            if (Color.alpha(f) > 0) { fill.setColor(f); c.drawPath(tri, fill); }
            c.drawPath(tri, line);
        }
        c.restore();
        // Tâm: vòng tròn rỗng (chỉ có viền), che các cạnh bên trong.
        float cr = s * 0.1f;
        fill.setColor(Color.alpha(fillColor) > 0 ? fillColor : 0xff15181d);
        c.drawCircle(cx, cy, cr, fill);
        c.drawCircle(cx, cy, cr, line);
    }
}
