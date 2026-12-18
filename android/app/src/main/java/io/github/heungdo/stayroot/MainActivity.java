package io.github.heungdo.stayroot;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.CookieManager;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

/**
 * STAY ROOT 앱: 배포된 홈페이지(Vercel)를 그대로 앱 화면에 보여 줘요.
 * 가입·로그인·내 추천 기록은 홈페이지와 같은 Supabase 서버·DB를 써요.
 * 앱 안에는 키나 비밀번호가 없어요 (홈페이지가 쓰는 공개용 키만 홈페이지에서 불러와요).
 */
public class MainActivity extends Activity {

    /** 앱이 처음 여는 주소 */
    static final String HOME_URL = "https://stay-root.vercel.app/stay.html";
    /** 앱 안에서 열어도 되는 주소(우리 홈페이지). 나머지(카카오맵 등)는 휴대폰 브라우저로 열어요 */
    static final String APP_HOST = "stay-root.vercel.app";

    private WebView web;
    private ProgressBar bar;
    private LinearLayout offline;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.parseColor("#F7F4EF"));

        web = new WebView(this);
        root.addView(web, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        bar.setMax(100);
        bar.setIndeterminate(false);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(3), Gravity.TOP);
        root.addView(bar, lp);

        offline = buildOfflineView();
        offline.setVisibility(View.GONE);
        root.addView(offline, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        setContentView(root);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);          // 노을지기·로그인 화면이 자바스크립트로 움직여요
        s.setDomStorageEnabled(true);          // 로그인 상태를 sessionStorage에 둬요
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        s.setSupportMultipleWindows(false);
        s.setMediaPlaybackRequiresUserGesture(true);
        s.setUserAgentString(s.getUserAgentString() + " StayRootApp/" + BuildConfigLite.VERSION);
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, false);

        web.setWebChromeClient(new WebChromeClient() {
            @Override public void onProgressChanged(WebView view, int p) {
                bar.setProgress(p);
                bar.setVisibility(p < 100 ? View.VISIBLE : View.GONE);
            }
        });

        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                return openOutside(req.getUrl());
            }
            @Override public void onPageStarted(WebView view, String url, Bitmap icon) {
                offline.setVisibility(View.GONE);
            }
            @Override public void onReceivedError(WebView view, WebResourceRequest req, WebResourceError err) {
                // 홈페이지 자체가 안 열릴 때만 안내 화면을 띄워요 (날씨 파일 하나가 없는 것 같은 일은 무시)
                if (req.isForMainFrame()) offline.setVisibility(View.VISIBLE);
            }
        });

        if (savedInstanceState != null) web.restoreState(savedInstanceState);
        else web.loadUrl(HOME_URL);
    }

    /** 우리 홈페이지가 아닌 주소는 휴대폰 브라우저·지도 앱으로 열고 true를 돌려줘요 */
    private boolean openOutside(Uri uri) {
        String scheme = uri.getScheme() == null ? "" : uri.getScheme();
        if (scheme.equals("https") && APP_HOST.equals(uri.getHost())) return false;
        if (scheme.equals("about") || scheme.equals("javascript")) return false;
        try {
            Intent i = new Intent(Intent.ACTION_VIEW, uri);
            i.addCategory(Intent.CATEGORY_BROWSABLE);
            startActivity(i);
        } catch (ActivityNotFoundException ignored) { }
        return true;
    }

    private LinearLayout buildOfflineView() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);
        box.setPadding(dp(32), dp(32), dp(32), dp(32));
        box.setBackgroundColor(Color.parseColor("#F7F4EF"));
        box.setClickable(true);

        TextView title = new TextView(this);
        title.setText("인터넷에 연결되지 않았어요");
        title.setTextSize(20);
        title.setTextColor(Color.parseColor("#3B3632"));
        title.setGravity(Gravity.CENTER);
        box.addView(title);

        TextView body = new TextView(this);
        body.setText("STAY ROOT는 인터넷으로 홈페이지를 불러와요.\n와이파이나 데이터를 켠 뒤 다시 시도해 주세요.");
        body.setTextSize(15);
        body.setTextColor(Color.parseColor("#6B625A"));
        body.setGravity(Gravity.CENTER);
        body.setPadding(0, dp(12), 0, dp(20));
        box.addView(body);

        Button retry = new Button(this);
        retry.setText("다시 시도");
        retry.setOnClickListener(v -> {
            offline.setVisibility(View.GONE);
            String now = web.getUrl();
            if (now == null || now.startsWith("about:") || now.startsWith("data:")) web.loadUrl(HOME_URL);
            else web.reload();
        });
        box.addView(retry);
        return box;
    }

    @Override
    public void onBackPressed() {
        if (offline.getVisibility() == View.VISIBLE) { super.onBackPressed(); return; }
        // 노을지기 창이 열려 있으면 먼저 닫고, 아니면 이전 화면, 그것도 없으면 앱을 닫아요
        web.evaluateJavascript(
            "(function(){var p=document.querySelector('.chat-panel.open');" +
            "if(p){var b=document.querySelector('[data-close-chat],.chat-close,#chatClose');" +
            "if(b){b.click();return 'closed';}}return 'none';})()",
            r -> {
                if (r != null && r.contains("closed")) return;
                if (web.canGoBack()) web.goBack();
                else finish();
            });
    }

    @Override protected void onSaveInstanceState(Bundle out) { super.onSaveInstanceState(out); web.saveState(out); }
    @Override protected void onPause() { web.onPause(); super.onPause(); }
    @Override protected void onResume() { super.onResume(); web.onResume(); }
    @Override protected void onDestroy() { web.destroy(); super.onDestroy(); }

    private int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }

    /** BuildConfig를 켜지 않고 앱 버전만 쓰려고 둔 작은 상수 */
    static final class BuildConfigLite { static final String VERSION = "1.0"; }
}
