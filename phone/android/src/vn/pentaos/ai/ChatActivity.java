package vn.pentaos.ai;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;

/**
 * Khung PentaAI nổi phía dưới màn hình, gọi từ bất kỳ đâu (cử chỉ trợ lý, ô trong
 * bảng thông báo). Ở màn hình chính thì chat nằm sẵn trong khung làm việc.
 */
public class ChatActivity extends Activity {
    private ChatWeb web;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        ChatWeb.takePairing(this, getIntent());
        web = new ChatWeb(this);
        setContentView(web);
        int h = getResources().getDisplayMetrics().heightPixels;
        getWindow().setLayout(WindowManager.LayoutParams.MATCH_PARENT, (int) (h * 0.86));
        getWindow().setGravity(Gravity.BOTTOM);
        setFinishOnTouchOutside(false);
        web.connect();
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        if (ChatWeb.takePairing(this, i) || !web.loaded) web.connect();
    }

    /** Chạm ra ngoài hoặc bấm Quay lại: ẩn khung, giữ câu trả lời đang chờ. */
    @Override
    public boolean onTouchEvent(MotionEvent ev) {
        if (ev.getAction() == MotionEvent.ACTION_DOWN) {
            View d = getWindow().getDecorView();
            if (ev.getX() < 0 || ev.getY() < 0 || ev.getX() > d.getWidth() || ev.getY() > d.getHeight()) {
                moveTaskToBack(true);
                return true;
            }
        }
        return super.onTouchEvent(ev);
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        moveTaskToBack(true);
    }
}
