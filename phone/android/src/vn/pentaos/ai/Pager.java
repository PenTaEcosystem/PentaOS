package vn.pentaos.ai;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Rect;
import android.os.Build;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;

import java.util.ArrayList;
import java.util.List;

/** Các trang xếp ngang, kéo theo ngón tay (như các màn hình của iPhone). */
public class Pager extends ViewGroup {
    interface Listener { void onPage(int page, float position); }

    private final int slop;
    private final float density;
    private float downX, downY, startScroll;
    private boolean dragging;
    private VelocityTracker vt;
    private ValueAnimator anim;
    int page;
    Listener listener;

    public Pager(Context c) {
        super(c);
        slop = ViewConfiguration.get(c).getScaledTouchSlop();
        density = c.getResources().getDisplayMetrics().density;
    }

    @Override
    protected void onMeasure(int w, int h) {
        int W = MeasureSpec.getSize(w), H = MeasureSpec.getSize(h);
        for (int i = 0; i < getChildCount(); i++)
            getChildAt(i).measure(MeasureSpec.makeMeasureSpec(W, MeasureSpec.EXACTLY),
                                  MeasureSpec.makeMeasureSpec(H, MeasureSpec.EXACTLY));
        setMeasuredDimension(W, H);
    }

    @Override
    protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = r - l, h = b - t;
        for (int i = 0; i < getChildCount(); i++) getChildAt(i).layout(i * w, 0, (i + 1) * w, h);
        // đang kéo hoặc đang trượt thì không kéo giật về trang cũ
        if (!dragging && (anim == null || !anim.isRunning())) scrollTo(page * w, 0);
        // Vuốt từ giữa mép trái/phải là đổi trang, không phải cử chỉ Quay lại của Android.
        if (Build.VERSION.SDK_INT >= 29) {
            int band = (int) (100 * density), edge = (int) (40 * density);
            List<Rect> ex = new ArrayList<>();
            ex.add(new Rect(page * w, h / 2 - band, page * w + edge, h / 2 + band));
            ex.add(new Rect((page + 1) * w - edge, h / 2 - band, (page + 1) * w, h / 2 + band));
            setSystemGestureExclusionRects(ex);
        }
    }

    // Trang con (trang web, danh sách) không được giữ riêng cử chỉ vuốt ngang.
    @Override
    public void requestDisallowInterceptTouchEvent(boolean disallow) { }

    @Override
    public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = e.getX(); downY = e.getY(); startScroll = getScrollX(); dragging = false;
                if (anim != null && anim.isRunning()) { anim.cancel(); dragging = true; }
                track(e);
                break;
            case MotionEvent.ACTION_MOVE:
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (Math.abs(dx) > slop && Math.abs(dx) > Math.abs(dy) * 1.2f) {
                    dragging = true;
                    downX = e.getX();
                    startScroll = getScrollX();
                }
                track(e);
                break;
        }
        return dragging;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        track(e);
        int w = getWidth(), max = (getChildCount() - 1) * w;
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = e.getX(); startScroll = getScrollX(); dragging = true;
                return true;
            case MotionEvent.ACTION_MOVE: {
                float x = startScroll - (e.getX() - downX);
                if (x < 0) x /= 3; else if (x > max) x = max + (x - max) / 3;   // kéo quá đầu/cuối: chậm lại
                scrollTo((int) x, 0);
                notifyPos();
                return true;
            }
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL: {
                vt.computeCurrentVelocity(1000);
                float v = vt.getXVelocity();
                // kéo quá 1/5 màn hình hoặc vuốt nhanh là sang trang bên cạnh
                float frac = (float) getScrollX() / w - page;
                int target = page;
                if (frac > 0.2f || v < -400 * density) target = page + 1;
                else if (frac < -0.2f || v > 400 * density) target = page - 1;
                vt.recycle(); vt = null; dragging = false;
                setPage(target, true);
                return true;
            }
        }
        return true;
    }

    private void track(MotionEvent e) {
        if (vt == null) vt = VelocityTracker.obtain();
        vt.addMovement(e);
    }

    private void notifyPos() {
        if (listener != null && getWidth() > 0) listener.onPage(page, (float) getScrollX() / getWidth());
    }

    void setPage(int p, boolean animate) {
        p = Math.max(0, Math.min(getChildCount() - 1, p));
        page = p;
        int to = p * getWidth();
        if (anim != null) anim.cancel();
        if (!animate || getWidth() == 0) { scrollTo(to, 0); notifyPos(); requestLayout(); return; }
        anim = ValueAnimator.ofInt(getScrollX(), to);
        anim.setDuration(Math.min(320, 120 + Math.abs(getScrollX() - to) / 4));
        anim.setInterpolator(new DecelerateInterpolator(1.6f));
        anim.addUpdateListener(a -> { scrollTo((int) a.getAnimatedValue(), 0); notifyPos(); });
        anim.start();
        requestLayout();
    }

    View pageView(int i) { return getChildAt(i); }

}
