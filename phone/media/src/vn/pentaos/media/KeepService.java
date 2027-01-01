package vn.pentaos.media;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.drawable.Icon;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.net.wifi.WifiManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;
import android.util.Log;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/** Giữ PentaMusic (mở sẵn) và PentaClip (khi cần) sống, kèm nút điều khiển và cửa nhận lệnh của đồng hồ. */
public final class KeepService extends Service {
    static final String TAG = "PentaMedia";
    static final String MUSIC = "https://music.pentasys.id.vn/", CLIP = "https://clip.pentasys.id.vn/";
    private static final String CHANNEL = "phat";

    static KeepService me;
    private static Site music, clip;
    private static long watchUntil;

    private final Handler ui = new Handler(Looper.getMainLooper());
    private MediaSession session;
    private PowerManager.WakeLock cpu, brief;
    private WifiManager.WifiLock wifi;
    private Site shown;
    private String artUrl = "";
    private Bitmap artImage;
    private Server server;

    static void start(Context c) {
        try { c.startForegroundService(new Intent(c, KeepService.class)); }
        catch (Exception e) { Log.w(TAG, "chưa chạy được dịch vụ nền: " + e); }
    }
    static Site music(Context c) {
        if (music == null) music = new Site(c.getApplicationContext(), MUSIC, KeepService::changed);
        return music;
    }
    static Site clip(Context c) {
        if (clip == null) clip = new Site(c.getApplicationContext(), CLIP, KeepService::changed);
        return clip;
    }
    static Site openClip() { return clip; }

    static void hide(Page page) { for (Site s : new Site[]{music, clip}) if (s != null) s.hide(page); }
    /** Màn hình bị vuốt bỏ: đang phát thì phát tiếp, video đã dừng thì trả lại bộ nhớ. */
    static void leave(Page page) {
        for (Site s : new Site[]{music, clip}) if (s != null) s.detach(page);
        if (page instanceof ClipActivity && clip != null && clip.page() == null && !clip.playing && !fromWatch()) closeClip();
    }
    static void closeClip() {
        if (clip == null) return;
        Page page = clip.page();
        Site old = clip;
        old.destroy();
        clip = null;
        changed(old);
        if (page != null) page.finishAndRemoveTask();
    }
    static void playVideo(Context c, String id) {
        watchUntil = SystemClock.elapsedRealtime() + 60_000;
        if (music != null && music.playing) music.act("pause");
        clip(c).load(CLIP + "embed/" + id + "?autoplay=1");
        c.startActivity(new Intent(c, ClipActivity.class).putExtra(ClipActivity.FROM_WATCH, true).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
    }
    static boolean fromWatch() { return SystemClock.elapsedRealtime() < watchUntil; }

    /** Dừng nhạc PentaMusic. true = lúc đó đang phát. */
    static boolean stopMusic() {
        boolean was = music != null && music.playing;
        if (music != null) music.act("pause");
        return was;
    }
    // Hẹn giờ tắt nhạc. Lúc nhạc đang phát thì `cpu` giữ máy thức nên chuông của Handler chạy đúng giờ.
    private static final Handler clock = new Handler(Looper.getMainLooper());
    private static final Runnable sleep = () -> { sleepAt = 0; stopMusic(); };
    private static long sleepAt;
    static void sleepIn(long ms) {
        clock.removeCallbacks(sleep);
        sleepAt = ms > 0 ? SystemClock.elapsedRealtime() + ms : 0;
        if (ms > 0) clock.postDelayed(sleep, ms);
    }
    /** Còn bao nhiêu ms nữa thì tắt nhạc; 0 = chưa hẹn. */
    static long sleepLeft() { return sleepAt == 0 ? 0 : Math.max(0, sleepAt - SystemClock.elapsedRealtime()); }

    private static void changed(Site site) {
        Site other = site == music ? clip : music;
        if (site.playing && other != null && other.playing) other.act("pause");   // nhạc và video không chồng tiếng
        if (me != null) me.refresh(site.playing || other == null || !other.playing ? site : other);
    }

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public void onCreate() {
        super.onCreate();
        me = this;
        NotificationChannel ch = new NotificationChannel(CHANNEL, "Đang phát", NotificationManager.IMPORTANCE_LOW);
        ch.setShowBadge(false);
        getSystemService(NotificationManager.class).createNotificationChannel(ch);
        PowerManager pm = getSystemService(PowerManager.class);
        cpu = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "penta:phat");
        cpu.setReferenceCounted(false);
        brief = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "penta:lenh");
        brief.setReferenceCounted(false);
        wifi = ((WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE)).createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "penta:phat");
        wifi.setReferenceCounted(false);
        session = new MediaSession(this, "Penta");
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { act("play"); }
            @Override public void onPause() { act("pause"); }
            @Override public void onStop() { act("pause"); }
            @Override public void onSkipToNext() { act("nexttrack"); }
            @Override public void onSkipToPrevious() { act("previoustrack"); }
        }, ui);
        shown = music(this);
        startForeground(1, note());
        server = new Server(new Remote(this));
        server.start();
    }

    @Override public int onStartCommand(Intent i, int flags, int id) {
        String act = i == null ? null : i.getStringExtra("act");
        if (act != null) act(act);
        startForeground(1, note());
        // Hãng nào vẫn giết được dịch vụ thì chuông này dựng lại nó.
        getSystemService(AlarmManager.class).setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_FIFTEEN_MINUTES,
            PendingIntent.getBroadcast(this, 9, new Intent(this, StartReceiver.class), PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        return START_STICKY;
    }
    @Override public void onTaskRemoved(Intent i) { start(this); }
    @Override public void onDestroy() {
        me = null;
        if (server != null) server.close();
        session.release();
        cpu.release();
        wifi.release();
        start(this);
        super.onDestroy();
    }

    void act(String name) { if (shown != null) shown.act(name); }
    /** Đủ thức để làm xong một lệnh của đồng hồ khi điện thoại đang ngủ. */
    void stayAwake() { brief.acquire(60_000); }

    private void refresh(Site s) {
        shown = s == clip || s == music ? s : music(this);
        boolean on = shown.playing;
        if (on) { cpu.acquire(); wifi.acquire(); }
        else ui.postDelayed(() -> { if (me == this && !shown.playing) { cpu.release(); wifi.release(); } }, 30_000);   // khoảng lặng giữa hai bài
        session.setActive(shown.has);
        session.setMetadata(new MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, shown.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, shown.artist)
            .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, shown.art.equals(artUrl) ? artImage : null).build());
        session.setPlaybackState(new PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE | PlaybackState.ACTION_SKIP_TO_NEXT | PlaybackState.ACTION_SKIP_TO_PREVIOUS)
            .setState(on ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, PlaybackState.PLAYBACK_POSITION_UNKNOWN, 1).build());
        getSystemService(NotificationManager.class).notify(1, note());
        if (!shown.art.equals(artUrl)) cover(shown.art);
    }

    private Notification note() {
        boolean clipNow = shown != null && shown == clip;
        Notification.Builder b = new Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_note)
            .setOngoing(true).setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(PendingIntent.getActivity(this, clipNow ? 2 : 1, new Intent(this, clipNow ? ClipActivity.class : MusicActivity.class), PendingIntent.FLAG_IMMUTABLE));
        if (shown == null || !shown.has) return b.setContentTitle("PentaMusic").setContentText("Sẵn sàng").build();
        b.setContentTitle(shown.title.isEmpty() ? "Penta" : shown.title).setContentText(shown.artist)
            .addAction(button(R.drawable.ic_prev, "Bài trước", "previoustrack", 11))
            .addAction(shown.playing ? button(R.drawable.ic_pause, "Tạm dừng", "pause", 12) : button(R.drawable.ic_play, "Phát", "play", 13))
            .addAction(button(R.drawable.ic_next, "Bài tiếp", "nexttrack", 14))
            .setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken()).setShowActionsInCompactView(0, 1, 2));
        if (shown.art.equals(artUrl) && artImage != null) b.setLargeIcon(artImage);
        return b.build();
    }
    private Notification.Action button(int icon, String label, String act, int code) {
        PendingIntent p = PendingIntent.getService(this, code, new Intent(this, KeepService.class).putExtra("act", act), PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        return new Notification.Action.Builder(Icon.createWithResource(this, icon), label, p).build();
    }

    private void cover(String url) {
        artUrl = url;
        artImage = null;
        if (!url.startsWith("https://") || url.endsWith(".svg")) return;
        new Thread(() -> {
            Bitmap got = null;
            try {
                HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
                c.setConnectTimeout(8000);
                c.setReadTimeout(8000);
                BitmapFactory.Options o = new BitmapFactory.Options();
                o.inSampleSize = 2;
                try (InputStream in = c.getInputStream()) { got = BitmapFactory.decodeStream(in, null, o); }
            } catch (Exception ignored) { }
            Bitmap image = got;
            ui.post(() -> { if (me == this && image != null && url.equals(artUrl)) { artImage = image; refresh(shown); } });
        }).start();
    }
}
