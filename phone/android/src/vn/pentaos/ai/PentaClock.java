package vn.pentaos.ai;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PathMeasure;
import android.graphics.Typeface;
import android.util.TypedValue;
import android.view.View;

import java.util.Calendar;

/**
 * Đồng hồ PentaOS:
 *
 *    20:32 ⬠   ← ngũ giác năng lượng: viền sáng = pin còn lại (đầy = sáng cả viền,
 *              yếu dần thì tắt dần), 5 tam giác bên trong, số % ở vòng tròn giữa;
 *              đang sạc có đốm sáng chạy dọc viền, pin ≤ 15% thì đỏ
 *
 * Một màu trắng cho dễ đọc trên mọi hình nền; giờ phút một hàng ngang.
 */
public class PentaClock extends View {
    private final Paint hour = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint min = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint run = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint seg = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path pent = new Path(), part = new Path(), tri = new Path();
    private final float digit, gap;
    private final Paint pctPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private boolean running, charging;
    private int level = -1;

    /** Pin: phần trăm và đang sạc hay không (HomeActivity gọi khi pin đổi). */
    void setBattery(int pct, boolean chg) {
        level = pct; charging = chg;
        invalidate();
    }

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            invalidate();
            if (running) postDelayed(this, charging ? 50 : 1000);   // đang sạc: thở mượt
        }
    };

    public PentaClock(Context c) {
        super(c);
        digit = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 80, getResources().getDisplayMetrics());
        gap = digit * 0.06f;
        Typeface thin = Typeface.create("sans-serif-light", Typeface.NORMAL);
        for (Paint p : new Paint[] { hour, min }) {
            p.setTypeface(thin);
            p.setTextSize(digit);
            p.setFontFeatureSettings("tnum");           // chữ số đều nhau, không nhảy
            p.setLetterSpacing(0.06f);
            p.setShadowLayer(digit * 0.06f, 0, digit * 0.01f, 0xd0000000);
            p.setColor(Color.WHITE);
        }
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeJoin(Paint.Join.ROUND);
        line.setColor(0x99ffffff);
        line.setShadowLayer(4, 0, 0, 0xc0000000);
        run.setStyle(Paint.Style.STROKE);
        run.setStrokeJoin(Paint.Join.ROUND);
        run.setStrokeCap(Paint.Cap.ROUND);
        run.setColor(Color.WHITE);
        seg.setStyle(Paint.Style.FILL);
        pctPaint.setTextAlign(Paint.Align.CENTER);
        pctPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        pctPaint.setFontFeatureSettings("tnum");
    }

    @Override
    protected void onMeasure(int w, int h) {
        Paint.FontMetrics fm = hour.getFontMetrics();
        int height = (int) ((fm.descent - fm.ascent) * 0.92f);
        setMeasuredDimension(MeasureSpec.getSize(w), height);
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        running = true;
        post(tick);
    }

    @Override
    protected void onDetachedFromWindow() {
        running = false;
        removeCallbacks(tick);
        super.onDetachedFromWindow();
    }

    @Override
    protected void onVisibilityChanged(View v, int vis) {
        super.onVisibilityChanged(v, vis);
        boolean on = vis == VISIBLE && isAttachedToWindow();
        if (on && !running) { running = true; post(tick); }
        else if (!on) { running = false; removeCallbacks(tick); }
    }

    @Override
    protected void onDraw(Canvas c) {
        Calendar now = Calendar.getInstance();
        String hh = String.format("%02d", now.get(Calendar.HOUR_OF_DAY));
        String mm = String.format("%02d", now.get(Calendar.MINUTE));
        float sec = now.get(Calendar.SECOND) + now.get(Calendar.MILLISECOND) / 1000f;

        Paint.FontMetrics fm = hour.getFontMetrics();
        float base = -fm.ascent * 0.9f;
        String txt = hh + ":" + mm;
        float textW = hour.measureText(txt);
        c.drawText(txt, 0, base, hour);
        android.graphics.Rect cap = new android.graphics.Rect();
        hour.getTextBounds("0", 0, 1, cap);

        // Ngũ giác năng lượng pin: viền sáng = pin còn lại (chạy từ đỉnh, theo chiều kim đồng hồ),
        // pin yếu dần thì viền tắt dần. Bên trong vẫn 5 tam giác; số phần trăm trong vòng tròn giữa.
        float R = cap.height() * 0.5f, cy = base - cap.height() / 2f;
        float cx = Math.max(textW + digit * 0.14f + R, getWidth() - R - digit * 0.06f);   // sát mép phải
        float stroke = Math.max(1.5f, digit * 0.016f);
        float[] vx = new float[5], vy = new float[5];
        pent.reset();
        for (int k = 0; k < 5; k++) {
            double a = Math.toRadians(-90 + 72 * k);
            vx[k] = cx + (float) Math.cos(a) * R;
            vy[k] = cy + (float) Math.sin(a) * R;
            if (k == 0) pent.moveTo(vx[k], vy[k]); else pent.lineTo(vx[k], vy[k]);
        }
        pent.close();
        int pct = Math.max(0, Math.min(100, level < 0 ? 0 : level));
        boolean low = pct <= 15 && !charging;
        int lit = low ? 0xffe5534b : Color.WHITE;
        float cr = R * 0.42f;                              // vòng tròn giữa chứa số

        // Phần tối: viền + nan + vòng tròn, mờ.
        line.setStrokeWidth(stroke);
        line.setColor(0x40ffffff);
        line.setShadowLayer(0, 0, 0, 0);
        c.drawPath(pent, line);
        for (int k = 0; k < 5; k++) {
            float dx = vx[k] - cx, dy = vy[k] - cy, d = (float) Math.hypot(dx, dy);
            c.drawLine(cx + dx / d * cr, cy + dy / d * cr, vx[k], vy[k], line);
        }
        line.setColor(0x99ffffff);
        c.drawCircle(cx, cy, cr, line);

        // Phần năng lượng: đoạn viền sáng dài theo phần trăm pin.
        PathMeasure pm = new PathMeasure(pent, true);
        float len = pm.getLength() * pct / 100f;
        part.reset();
        pm.getSegment(0, len, part, true);
        run.setColor(lit);
        run.setStrokeWidth(stroke * 1.8f);
        run.setShadowLayer(stroke * 3, 0, 0, low ? 0xc0e5534b : 0xc0ffffff);
        c.drawPath(part, run);
        if (charging && len > 1) {                        // đang sạc: một đốm sáng chạy dọc phần đã nạp
            float[] pos = new float[2];
            pm.getPosTan((sec % 2f) / 2f * len, pos, null);
            seg.setColor(Color.WHITE);
            seg.setShadowLayer(stroke * 4, 0, 0, 0xffffffff);
            c.drawCircle(pos[0], pos[1], stroke * 1.6f, seg);
            seg.setShadowLayer(0, 0, 0, 0);
        }
        line.setColor(0x99ffffff);

        // Số phần trăm trong vòng tròn giữa.
        String num = level < 0 ? "–" : String.valueOf(pct);
        pctPaint.setTextSize(cr * (pct == 100 ? 0.95f : 1.15f));
        Paint.FontMetrics pf = pctPaint.getFontMetrics();
        pctPaint.setColor(low ? 0xffe5534b : Color.WHITE);
        pctPaint.setShadowLayer(stroke * 2, 0, 0, 0xc0000000);
        c.drawText(num, cx, cy - (pf.ascent + pf.descent) / 2f, pctPaint);
    }
}
