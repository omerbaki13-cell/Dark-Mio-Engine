package com.mio.engine;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.CookieManager;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

/**
 * MIO WEB — OYUN İÇİ GERÇEK WEBVİEW
 * ==================================================================
 * Amaç: MW butonuna basınca https://dark-mio-engine.onrender.com
 * sayfasının GERÇEKTEN çizilmesi (CSS gradyanları, yuvarlak inputlar,
 * renkli butonlar). FlxText ile bu görünüm birebir elde edilemiyordu.
 *
 * Çalışma şekli:
 *   - SDLActivity'nin view hiyerarşisine bir WebView eklenir.
 *   - Oyun GL yüzeyinin ÜSTÜNDE durur (addView en üste ekler).
 *   - Haxe tarafı sadece show/hide/evalJS çağırır (JNI).
 *
 * Otomatik giriş:
 *   Oyun hesabı cihaz hafızasında (FlxSave) duruyor. Haxe, oturum
 *   bilgisini JSON olarak setSession() ile verir. Biz de sayfa
 *   yüklenmeden ÖNCE bitişik alan adına `mio_session` çerezini
 *   yazıyoruz. Web sitesi (server/web/index.html) açılışta
 *   readSession() ile bu çerezi okuyup kullanıcıyı "giriş yapmış"
 *   sayıyor. Böylece kullanıcı adı/şifre YENİDEN YAZILMIYOR.
 *
 *   Çerez HttpOnly DEĞİL (site kendi JS'i yazıyor: document.cookie),
 *   bu yüzden CookieManager ile enjekte edilebiliyor.
 *
 * Güvenlik notu: şifre burada hiç görünmüyor — yalnızca kullanıcı
 * kimliği (user_id/username/points) taşınıyor.
 * ==================================================================
 */
public class MioWebView {

    private static final String SITE = "https://dark-mio-engine.onrender.com";
    private static final String COOKIE_NAME = "mio_session";

    private static WebView webView = null;
    private static int retryCount = 0;
    private static FrameLayout container = null;
    private static boolean visible = false;
    private static String pendingSession = null;
    private static String startUrl = SITE + "/";

    /** WebView hazır olduğunda Haxe'e haber vermek için. */
    public static volatile boolean pageReady = false;
    public static volatile String lastError = null;

    /** dp -> piksel (yogunluga gore olcek). */
    private static int dp(Context ctx, int value) {
        try {
            return (int) (value * ctx.getResources().getDisplayMetrics().density + 0.5f);
        } catch (Throwable t) {
            return value * 2;
        }
    }

    private static Handler getHandler() {
        return new Handler(Looper.getMainLooper());
    }

    /**
     * SDLActivity'nin içerik görünümünün üstüne WebView ekler.
     * @param activity SDLActivity (Context olarak)
     */
    @SuppressLint("SetJavaScriptEnabled")
    public static void ensureCreated(final Context activity) {
        if (webView != null) return;

        getHandler().post(new Runnable() {
            @Override
            public void run() {
                try {
                    WebView wv = new WebView(activity);
                    WebSettings s = wv.getSettings();
                    s.setJavaScriptEnabled(true);
                    s.setDomStorageEnabled(true);
                    s.setDatabaseEnabled(true);
                    s.setLoadWithOverviewMode(true);
                    s.setUseWideViewPort(true);
                    s.setSupportZoom(true);
                    s.setBuiltInZoomControls(true);
                    s.setDisplayZoomControls(false);
                    s.setCacheMode(WebSettings.LOAD_DEFAULT);
                    s.setMixedContentMode(WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE);
                    // Oyun tam ekran; sayfanın kendi ölçeği korunsun
                    s.setMediaPlaybackRequiresUserGesture(true);

                    CookieManager cm = CookieManager.getInstance();
                    cm.setAcceptCookie(true);
                    cm.setAcceptThirdPartyCookies(wv, true);

                    wv.setBackgroundColor(Color.parseColor("#140d20"));
                    wv.setWebChromeClient(new WebChromeClient());

                    wv.setWebViewClient(new WebViewClient() {
                        @Override
                        public void onPageFinished(WebView view, String url) {
                            pageReady = true;
                        }

                        @Override
                        public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                            if (request != null && request.isForMainFrame()) {
                                lastError = String.valueOf(error != null ? error.getDescription() : "hata");
                            }
                        }
                    });

                    // Görünmez başlasın; show() ile açılacak
                    wv.setVisibility(View.GONE);

                    FrameLayout root = new FrameLayout(activity);
                    root.addView(wv, new FrameLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.MATCH_PARENT));

                    // --- GERI DON SERIDI ---
                    // WebView tam ekran kapladigi icin kapatma yolu YOKTU;
                    // kullanici "acildi ama geri don yok" dedi. Ustune her
                    // zaman gorunen bir GERI dugmesi ekliyoruz.
                    android.widget.Button backBtn = new android.widget.Button(activity);
                    backBtn.setText("← GERI DON");
                    backBtn.setTextSize(15f);
                    backBtn.setAllCaps(false);
                    backBtn.setTextColor(Color.parseColor("#FFD34D"));
                    backBtn.setBackgroundColor(Color.parseColor("#E61A1128"));
                    backBtn.setPadding(dp(activity, 18), dp(activity, 10), dp(activity, 18), dp(activity, 10));
                    backBtn.setOnClickListener(new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            hide();
                        }
                    });

                    FrameLayout.LayoutParams bp = new FrameLayout.LayoutParams(
                            ViewGroup.LayoutParams.WRAP_CONTENT,
                            ViewGroup.LayoutParams.WRAP_CONTENT);
                    bp.gravity = android.view.Gravity.TOP | android.view.Gravity.START;
                    bp.leftMargin = dp(activity, 14);
                    bp.topMargin = dp(activity, 14);
                    root.addView(backBtn, bp);

                    // --- YENILE ---
                    // Sayfa yenilenince site hesabi/puani Supabase'den tekrar
                    // ceker; yani puan guncellemesi icin tek dokunus yeter.
                    android.widget.Button reloadBtn = new android.widget.Button(activity);
                    reloadBtn.setText("⟳ YENILE");
                    reloadBtn.setTextSize(13f);
                    reloadBtn.setAllCaps(false);
                    reloadBtn.setTextColor(Color.parseColor("#D9C9FF"));
                    reloadBtn.setBackgroundColor(Color.parseColor("#E61A1128"));
                    reloadBtn.setPadding(dp(activity, 14), dp(activity, 8), dp(activity, 14), dp(activity, 8));
                    reloadBtn.setOnClickListener(new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            if (webView != null) webView.reload();
                        }
                    });

                    FrameLayout.LayoutParams rp = new FrameLayout.LayoutParams(
                            ViewGroup.LayoutParams.WRAP_CONTENT,
                            ViewGroup.LayoutParams.WRAP_CONTENT);
                    rp.gravity = android.view.Gravity.TOP | android.view.Gravity.START;
                    rp.leftMargin = dp(activity, 150);   // GERI DON'un sagina
                    rp.topMargin = dp(activity, 16);
                    root.addView(reloadBtn, rp);

                    webView = wv;
                    container = root;

                    // SDLActivity'nin kök görünümüne en üste ekle
                    if (activity instanceof android.app.Activity) {
                        android.view.ViewGroup decor =
                                (android.view.ViewGroup) ((android.app.Activity) activity)
                                        .findViewById(android.R.id.content);
                        if (decor != null) {
                            decor.addView(container, new ViewGroup.LayoutParams(
                                    ViewGroup.LayoutParams.MATCH_PARENT,
                                    ViewGroup.LayoutParams.MATCH_PARENT));
                            container.setVisibility(View.GONE);
                            android.util.Log.i("MioWebView", "WebView kök görünüme eklendi");
                        } else {
                            android.util.Log.e("MioWebView", "içerik görünümü bulunamadı");
                        }
                    }

                    if (pendingSession != null) {
                        writeSessionCookie(pendingSession);
                        pendingSession = null;
                    }
                } catch (Throwable t) {
                    android.util.Log.e("MioWebView", "oluşturma hatası: " + t);
                    lastError = String.valueOf(t);
                }
            }
        });
    }

    /**
     * Oturum bilgisini çerez olarak yazar.
     * @param sessionJson {"user_id":12,"username":"ali","points":340}
     */
    public static void setSession(final String sessionJson) {
        if (sessionJson == null || sessionJson.length() == 0) return;
        if (webView == null) {
            pendingSession = sessionJson;
            return;
        }
        getHandler().post(new Runnable() {
            @Override
            public void run() {
                writeSessionCookie(sessionJson);
            }
        });
    }

    private static void writeSessionCookie(String sessionJson) {
        try {
            CookieManager cm = CookieManager.getInstance();
            String value = android.net.Uri.encode(sessionJson);
            // Alan adının her iki biçimi için de yaz (ör. .onrender.com ve tam host)
            String[] urls = {
                    "https://dark-mio-engine.onrender.com/",
                    "https://dark-mio-engine.onrender.com"
            };
            for (String u : urls) {
                cm.setCookie(u, COOKIE_NAME + "=" + value + "; path=/; SameSite=Lax");
            }
            cm.flush();
            android.util.Log.i("MioWebView", "oturum çerezi yazıldı");
        } catch (Throwable t) {
            android.util.Log.e("MioWebView", "çerez hatası: " + t);
        }
    }

    /**
     * Önce çerezi yaz, SONRA yükle. Sıra önemli: site açılışta
     * document.cookie'yi okuyor, çerez hazır değilse giriş kaçar.
     */
    public static void writeSessionNow(final String sessionJson) {
        if (sessionJson == null || sessionJson.length() == 0) return;
        try {
            writeSessionCookie(sessionJson);
        } catch (Throwable t) {
            android.util.Log.e("MioWebView", "oturum yazma hatası: " + t);
        }
    }

    /**
     * Sayfayi goster (URL verilirse oraya gider).
     *
     * ONEMLI: ensureCreated() isi ana thread'e post ediyor, yani webView
     * ancak o runnable calistiktan SONRA atanir. Eski kod burada
     * "if (webView == null) return;" yaptigi icin ILK MW tiklamasi
     * sessizce hicbir sey yapmiyordu (kullanici: "MW acilmiyor").
     * Artik kutu bossa olusturma bitene kadar bekleniyor.
     */
    public static void show(final String url) {
        if (url != null && url.length() > 0) startUrl = url;

        if (webView == null || container == null) {
            // Olusturma tamamlanmadi: bitene kadar bekle (en fazla 3 sn).
            if (retryCount < 50) {
                retryCount++;
                getHandler().postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        show(url);
                    }
                }, 60);
            } else {
                retryCount = 0;
                android.util.Log.e("MioWebView", "webView olusturulamadi (3 sn)");
            }
            return;
        }
        retryCount = 0;

        // SENKRON ISARET: Haxe tarafi her karede isVisible() soruyor. Eski kod
        // visible=true'yu asenkron runnable icinde atadigi icin ilk karede false
        // donuyor, substate "WebView kapandi" sanip hemen kapaniyordu. MW tam
        // olarak bu yuzden hic acilmiyordu. Istegi post etmeden once isaretle.
        visible = true;

        getHandler().post(new Runnable() {
            @Override
            public void run() {
                try {
                    container.setVisibility(View.VISIBLE);
                    webView.setVisibility(View.VISIBLE);
                    webView.bringToFront();
                    container.bringToFront();
                    if (webView.getUrl() == null || webView.getUrl().length() == 0) {
                        webView.loadUrl(startUrl);
                    } else {
                        webView.reload();
                    }
                    visible = true;
                } catch (Throwable t) {
                    visible = false;
                    android.util.Log.e("MioWebView", "gösterme hatası: " + t);
                }
            }
        });
    }

    public static void hide() {
        if (webView == null || container == null) return;
        getHandler().post(new Runnable() {
            @Override
            public void run() {
                try {
                    webView.setVisibility(View.GONE);
                    container.setVisibility(View.GONE);
                    visible = false;
                } catch (Throwable t) {
                    android.util.Log.e("MioWebView", "gizleme hatası: " + t);
                }
            }
        });
    }

    public static boolean isVisible() {
        return visible;
    }

    /** Sayfada JS çalıştır (ileride oturum senkronu için). */
    public static void evalJS(final String js) {
        if (webView == null) return;
        getHandler().post(new Runnable() {
            @Override
            public void run() {
                if (webView != null) webView.evaluateJavascript(js, null);
            }
        });
    }

    public static void openUrl(final String url) {
        if (webView == null) return;
        getHandler().post(new Runnable() {
            @Override
            public void run() {
                if (webView != null) webView.loadUrl(url);
            }
        });
    }

    public static void destroy() {
        if (webView == null) return;
        getHandler().post(new Runnable() {
            @Override
            public void run() {
                try {
                    if (container != null && container.getParent() instanceof ViewGroup) {
                        ((ViewGroup) container.getParent()).removeView(container);
                    }
                    webView.destroy();
                } catch (Throwable t) { /* yoksay */ }
                webView = null;
                container = null;
                visible = false;
                pageReady = false;
            }
        });
    }
}
