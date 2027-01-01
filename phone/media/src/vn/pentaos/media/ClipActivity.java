package vn.pentaos.media;

import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.res.Configuration;
import android.os.Build;
import android.os.Bundle;
import android.util.Rational;

public final class ClipActivity extends Page {
    static final String FROM_WATCH = "vn.pentaos.media.FROM_WATCH";

    @Override Site site() { return KeepService.clip(this); }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        opened(getIntent());
    }
    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        opened(intent);
    }
    private void opened(Intent intent) {
        // Chỉ video do đồng hồ gọi mới được sáng màn hình và hiện trên màn hình khoá.
        boolean watch = intent.getBooleanExtra(FROM_WATCH, false) && KeepService.fromWatch();
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(watch); setTurnScreenOn(watch); }
        // Mở lại từ biểu tượng mà video của đồng hồ đã hết thì về trang chính.
        if (!watch && !site().playing && site().url().contains("/embed/")) site().load(site().home);
    }
    @Override protected void onUserLeaveHint() {
        if (site().playing) try {
            enterPictureInPictureMode(new PictureInPictureParams.Builder().setAspectRatio(new Rational(16, 9)).build());
        } catch (Exception ignored) { }
    }
    @Override public void onPictureInPictureModeChanged(boolean on, Configuration c) {
        super.onPictureInPictureModeChanged(on, c);
        site().pip(on);
    }
}
