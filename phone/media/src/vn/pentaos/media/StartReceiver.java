package vn.pentaos.media;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Mở máy, vừa cập nhật app, hoặc chuông 15 phút: dịch vụ chưa chạy thì chạy lại. */
public final class StartReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) { KeepService.start(c); }
}
