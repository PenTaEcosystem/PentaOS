package vn.pentaos.ai;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.graphics.Typeface;

import java.util.Random;

/**
 * Cảnh nền PentaOS (dùng chung cho launcher, hình nền động và ảnh tĩnh):
 * ngũ giác đen liền khối + vòng tròn giữa, cạnh và chữ PentaOS trắng → từ từ tím → trắng,
 * các vòng ngũ giác mờ xoay ngược chiều, hạt sáng bay lên. shown = vị trí trang (parallax).
 */
final class PentaScene {
    static final int N = 46;
    private final Paint bg = new Paint();
    private final Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint logo = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fillP = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path tri = new Path(), ring = new Path(), ring2 = new Path();
    private final Random rnd = new Random();
    private final float[] px = new float[N], py = new float[N], pv = new float[N], ps = new float[N], pp = new float[N];
    private int W, H;

    PentaScene() {
        edge.setStyle(Paint.Style.STROKE);
        logo.setStyle(Paint.Style.STROKE);
        logo.setStrokeJoin(Paint.Join.ROUND);
        logo.setStrokeCap(Paint.Cap.ROUND);
        text.setTextAlign(Paint.Align.CENTER);
        text.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
    }

    /** t = giây (đồng hồ chạy), dt = giây từ khung trước, shown = 0..1 vị trí trang, g < 0 = tự theo nhịp. */
    void draw(Canvas c, int w, int h, long nowMs, float dt, float shown, float gFixed) {
        if (w != W || h != H) {
            W = w; H = h;
            for (int i = 0; i < N; i++) spawn(i, true);
        }
        float t = (nowMs % 3_600_000L) / 1000f;
        float cx = W * 0.5f - (shown - 1f / 3) * 3 * W * 0.10f, cy = H * 0.44f;
        bg.setShader(new RadialGradient(cx, cy, H * 0.75f, 0xff1a1c20, 0xff030304, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, W, H, bg);

        float R = W * 0.30f;
        // Nhịp: trắng → từ từ sáng tím → từ từ về trắng (chu kỳ 6 s, đổi màu mượt).
        float period = 6f, ph = (nowMs % 600000L) / 1000f % period;
        float g = gFixed >= 0 ? gFixed : 0.5f - 0.5f * (float) Math.cos(2 * Math.PI * ph / period);

        // Quầng tím sau logo.
        float gr = R * 1.9f;
        if (g > 0.01f) {
            glow.setShader(new RadialGradient(cx, cy, gr,
                new int[] { Color.argb((int) (80 * g), 168, 85, 247), Color.TRANSPARENT },
                null, Shader.TileMode.CLAMP));
            c.drawCircle(cx, cy, gr, glow);
        }

        // Các vòng ngũ giác tím mờ, xoay ngược chiều nhau.
        float[] rs = { 1.55f, 2.15f, 2.85f, 3.7f };
        edge.setStrokeWidth(Math.max(1f, W * 0.0022f));
        for (int k = 0; k < rs.length; k++) {
            float rot = (k % 2 == 0 ? 1 : -1) * t * (4f - k * 0.7f);
            edge.setColor(Color.argb((int) ((28 - k * 5) * (0.6f + 0.4f * g)), 192, 132, 252));
            pent(c, cx, cy, R * rs[k], rot, edge);
        }

        // Logo: khối đen liền (5 tam giác dính nhau) + vòng tròn giữa; cạnh đổi màu theo nhịp.
        float sw = Math.max(2f, W * 0.005f);
        pentPath(cx, cy, R);
        fillP.setColor(0xff050507);
        c.drawPath(ring2, fillP);
        tri.reset();
        for (int i = 0; i < 5; i++) {
            double a = Math.toRadians(-90 + 72 * i);
            tri.moveTo(cx + (float) Math.cos(a) * R * 0.2f, cy + (float) Math.sin(a) * R * 0.2f);
            tri.lineTo(cx + (float) Math.cos(a) * R, cy + (float) Math.sin(a) * R);
        }
        tri.addPath(ring2);
        tri.addCircle(cx, cy, R * 0.2f, Path.Direction.CW);
        neon(c, tri, sw, g);

        // Chữ PentaOS ngay dưới logo.
        text.setTextSize(W * 0.105f);
        text.setLetterSpacing(0.18f);
        float ty = cy + R + W * 0.17f;
        text.setColor(Color.argb(255, (int) (242 - 30 * g), (int) (242 - 70 * g), (int) (245 + 10 * g)));
        text.setShadowLayer(W * (0.01f + 0.05f * g), 0, 0, Color.argb((int) (230 * g), 168, 85, 247));
        c.drawText("PentaOS", cx, ty, text);

        // Hạt sáng bay lên.
        for (int i = 0; i < N; i++) {
            py[i] -= pv[i] * dt;
            px[i] += (float) Math.sin(t * 0.8f + pp[i]) * 6 * dt;
            if (py[i] < -10) spawn(i, false);
            float life = Math.max(0f, Math.min(1f, py[i] / H));
            float tw = 0.6f + 0.4f * (float) Math.sin(t * 3 + pp[i]);
            int al = (int) (170 * life * tw);
            dot.setColor(Color.argb(al / 5, 168, 85, 247));
            c.drawCircle(px[i], py[i], ps[i] * 3f, dot);
            dot.setColor(Color.argb(al, 233, 213, 255));
            c.drawCircle(px[i], py[i], ps[i], dot);
        }
    }

    private void spawn(int i, boolean anywhere) {
        px[i] = rnd.nextFloat() * W;
        py[i] = anywhere ? rnd.nextFloat() * H : H + rnd.nextFloat() * 40;
        pv[i] = 18 + rnd.nextFloat() * 50;                 // px/giây, bay lên
        ps[i] = 1.2f + rnd.nextFloat() * 2.6f;             // kích thước
        pp[i] = rnd.nextFloat() * 6.28f;                   // pha nhấp nháy
    }

    /** Nét neon: g = 0 viền trắng, g = 1 sáng tím rực. */
    private void neon(Canvas c, Path p, float sw, float g) {
        if (g > 0.01f) {
            logo.setColor(Color.argb((int) (60 * g), 168, 85, 247));
            logo.setStrokeWidth(sw * 6f);
            c.drawPath(p, logo);
            logo.setColor(Color.argb((int) (140 * g), 192, 132, 252));
            logo.setStrokeWidth(sw * 2.4f);
            c.drawPath(p, logo);
        }
        logo.setColor(Color.argb(255, (int) (242 - 50 * g), (int) (242 - 110 * g), (int) (245 + 7 * g)));
        logo.setStrokeWidth(sw * 0.9f);
        c.drawPath(p, logo);
    }

    private void pentPath(float cx, float cy, float r) {
        ring2.reset();
        for (int k = 0; k < 5; k++) {
            double a = Math.toRadians(-90 + 72 * k);
            float x = cx + (float) Math.cos(a) * r, y = cy + (float) Math.sin(a) * r;
            if (k == 0) ring2.moveTo(x, y); else ring2.lineTo(x, y);
        }
        ring2.close();
    }

    private void pent(Canvas c, float cx, float cy, float r, float rotDeg, Paint p) {
        ring.reset();
        for (int k = 0; k < 5; k++) {
            double a = Math.toRadians(-90 + 72 * k + rotDeg);
            float x = cx + (float) Math.cos(a) * r, y = cy + (float) Math.sin(a) * r;
            if (k == 0) ring.moveTo(x, y); else ring.lineTo(x, y);
        }
        ring.close();
        c.drawPath(ring, p);
    }
}
