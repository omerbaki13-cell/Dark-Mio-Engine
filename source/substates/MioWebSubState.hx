package substates;

import haxe.Http;
import haxe.Json;
import flixel.FlxObject;
import backend.ServerConfig;
import backend.UserSession;
import backend.MioWebView;
import backend.ClientPrefs;

/**
 * MIO WEB – OYUN ICI WEB (HTML PORTAL) GORUNTULEYICI
 * ------------------------------------------------------------------
 * Ana menudeki "MW" butonuna basilinca ACILIR (artik tarayiciya
 * atmiyor; sayfa oyunun ICINDE gorunuyor).
 *
 * Web sitesindeki (server/web/index.html) kartlarin icerigi oyun
 * icinde cizilir:
 *   HESABIM     -> kullanici adi, puan, sarki sayisi, en iyi skor,
 *                  gunluk giris odulu durumu
 *   LIDERLIK    -> ilk 10 oyuncu (puan + sarki)
 *   GOREVLER    -> gunluk gorevler (ilerleme / hedef / odul)
 *   BILDIRIMLER -> yonetici mesajlari ve puan bildirimleri
 *
 * Veriler hesap sunucusundan (Render) arka planda cekilir, oyun
 * kilitlenmez. Gercek HTML sayfasini tarayicida acmak isteyenler
 * icin "TARAYICIDA AC" butonu da duruyor.
 * ------------------------------------------------------------------
 */
class MioWebSubState extends MusicBeatSubstate
{
	/** Bu substate acik oldugu surece true (main menu yeniden acilirsa kilidi birakir). */
	public static var online:Bool = false;

	inline static var LINE_H:Float = 27;

	var bg:FlxSprite;
	var headerBar:FlxSprite;
	var footerBar:FlxSprite;
	var panelBg:FlxSprite;

	var titleText:FlxText;
	var subtitleText:FlxText;
	var statusText:FlxText;
	var hintText:FlxText;

	var closeBtnBg:FlxSprite;
	var closeBtnText:FlxText;
	var browserBtnBg:FlxSprite;
	var browserBtnText:FlxText;
	var refreshBtnBg:FlxSprite;
	var refreshBtnText:FlxText;

	var tabBgs:Array<FlxSprite> = [];
	var tabTexts:Array<FlxText> = [];
	var tabNames:Array<String> = [];
	var tabIds:Array<String> = [];

	var slots:Array<FlxText> = [];
	var lines:Array<String> = [];
	var sizes:Array<Int> = [];
	var colors:Array<Int> = [];

	var contentX:Float = 90;
	var contentY:Float = 196;
	var contentW:Float = 1100;
	var contentH:Float = 420;

	var claimRow:Int = -1;

	var scroll:Float = 0;
	var maxScroll:Float = 0;
	var lastWindowStart:Int = -1;

	var tab:Int = 0;

	// Etkilesim / durum alanlari (Haxe'de kullanilan her alan sinif basinda tanimli olmali)
	var nativeWeb:Bool = false;   // gerçek Android WebView açık mı
	var nativeGrace:Float = 0;    // açılışta yanlış kapanmayı önleyen süre
	var mioDragY:Float = -1;
	var dragActive:Bool = false;
	var dragStartY:Float = 0;
	var dragStartScroll:Float = 0;
	var inputLock:Float = 0.3;
	var dataApplied:Bool = false;

	/** Hesap sunucusu adresi: tek kaynak backend.ServerConfig. */
	function serverUrl():String
	{
		return ServerConfig.base();
	}

	// --- veriler (arka plan thread'i doldurur) ---
	var profile:Dynamic = null;
	var profileErr:String = null;
	var profileReady:Bool = false;
	var profilePending:Bool = false;

	// Gunluk odul alma (oyun ici butondaki gibi sifresiz; hesap cihazda acik)
	var claimingDaily:Bool = false;
	var dailyClaimResult:Dynamic = null;
	var dailyClaimErr:String = null;
	var hasDailyClaim:Bool = false;
	var claimBtnBg:FlxSprite;
	var claimBtnText:FlxText;
	var claimStatus:String = '';

	var board:Array<Dynamic> = null;
	var boardErr:String = null;
	var boardReady:Bool = false;
	var boardPending:Bool = false;

	// --- OYUN ICI GERCEK WEB SAYFASI (server/web/index.html) ---
	var htmlLoaded:Bool = false;
	var htmlRendered:Bool = false;
	var htmlLoading:Bool = false;
	var htmlScroll:Float = 0;         // sayfa kaydirmasi
	var docContentH:Float = 0;        // render edilen icerigin toplam yuksekligi
	var scrollTrack:FlxSprite;
	var scrollThumb:FlxSprite;
	var docPanel:FlxSprite;
	var docStatus:FlxText;
	var htmlUrl:String = '';
	var urlBarBg:FlxSprite;
	var urlBarText:FlxText;

	// In-game web portalini gosterecegimiz adres
	public function new()
	{
		super();
		online = true;

		// MW tiklandiginda ONCE bos oyun ici panel ciziliyordu, sonra WebView
		// ustune geliyordu (ekran goruntusundeki bos kutular). WebView varsa
		// FlxSprite/FlxText'lerin HICBIRINI olusturmuyoruz.
		if(MioWebView.available())
		{
			openNativeWeb();
			return;
		}

		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF120D1C);
		bg.scrollFactor.set();
		add(bg);

		// Ust baslik cubugu
		headerBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 112, 0xFF1A1128);
		headerBar.scrollFactor.set();
		add(headerBar);

		var line:FlxSprite = new FlxSprite(0, 110).makeGraphic(FlxG.width, 2, 0xFF7850C8);
		line.scrollFactor.set();
		add(line);

		// Sol ust logo kutusu
		var logoBg:FlxSprite = new FlxSprite(34, 26).makeGraphic(60, 60, 0xFF7850C8);
		logoBg.scrollFactor.set();
		add(logoBg);
		var logoText:FlxText = new FlxText(34, 40, 60, 'MW', 22);
		logoText.setFormat(Paths.font("vcr-tr.ttf"), 22, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		logoText.scrollFactor.set();
		add(logoText);

		titleText = new FlxText(110, 24, 700, 'MIO WEB', 30);
		titleText.setFormat(Paths.font("vcr-tr.ttf"), 30, 0xFFFFFFFF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		titleText.scrollFactor.set();
		add(titleText);

		subtitleText = new FlxText(112, 62, 760, Language.getPhrase('mio_web_subtitle', 'Hesabim, liderlik tablosu, gunluk odul ve gorevler'), 16);
		subtitleText.setFormat(Paths.font("vcr-tr.ttf"), 16, 0xFFA99CC4, LEFT);
		subtitleText.scrollFactor.set();
		add(subtitleText);

		// Ust sag butonlar
		refreshBtnBg = new FlxSprite(FlxG.width - 500, 34).makeGraphic(140, 44, 0xFF241A36);
		refreshBtnBg.scrollFactor.set();
		add(refreshBtnBg);
		refreshBtnText = new FlxText(FlxG.width - 500, 46, 140, Language.getPhrase('mio_web_refresh', 'YENILE'), 18);
		refreshBtnText.setFormat(Paths.font("vcr-tr.ttf"), 18, 0xFF9B6DFF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		refreshBtnText.scrollFactor.set();
		add(refreshBtnText);

		browserBtnBg = new FlxSprite(FlxG.width - 350, 34).makeGraphic(190, 44, 0xFF241A36);
		browserBtnBg.scrollFactor.set();
		add(browserBtnBg);
		browserBtnText = new FlxText(FlxG.width - 350, 46, 190, Language.getPhrase('mio_web_browser', 'TARAYICIDA AC'), 18);
		browserBtnText.setFormat(Paths.font("vcr-tr.ttf"), 18, 0xFFD9C9FF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		browserBtnText.scrollFactor.set();
		add(browserBtnText);

		closeBtnBg = new FlxSprite(FlxG.width - 148, 34).makeGraphic(114, 44, 0xFF43202C);
		closeBtnBg.scrollFactor.set();
		add(closeBtnBg);
		closeBtnText = new FlxText(FlxG.width - 148, 46, 114, 'KAPAT', 18);
		closeBtnText.setFormat(Paths.font("vcr-tr.ttf"), 18, 0xFFFF8A8A, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		closeBtnText.scrollFactor.set();
		add(closeBtnText);

		// Sekmeler
		tabNames = [
			Language.getPhrase('mio_web_tab_profile', 'HESABIM'),
			Language.getPhrase('mio_web_tab_board', 'LIDERLIK'),
			Language.getPhrase('mio_web_tab_quests', 'GOREVLER'),
			Language.getPhrase('mio_web_tab_notes', 'BILDIRIMLER')
		];
		tabIds = ['profile', 'board', 'quests', 'notes'];

		var tabX:Float = 34;
		for (i in 0...tabNames.length)
		{
			var w:Int = Std.int(tabNames[i].length * 13 + 44);
			var tbg:FlxSprite = new FlxSprite(tabX, 124).makeGraphic(w, 44, i == 0 ? 0xFF7850C8 : 0xFF241A36);
			tbg.scrollFactor.set();
			add(tbg);
			tabBgs.push(tbg);

			var ttxt:FlxText = new FlxText(tabX, 136, w, tabNames[i], 18);
			ttxt.setFormat(Paths.font("vcr-tr.ttf"), 18, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			ttxt.scrollFactor.set();
			add(ttxt);
			tabTexts.push(ttxt);

			tabX += w + 10;
		}

		// Icerik paneli (alt bilgi cubugu ve durum satiri icin yer birak)
		contentW = FlxG.width - 176;
		var panelH:Float = FlxG.height - contentY - 62;
		contentH = panelH - 46;
		panelBg = new FlxSprite(60, contentY - 16).makeGraphic(Std.int(FlxG.width - 120), Std.int(panelH + 16), 0xFF1A1128);
		panelBg.scrollFactor.set();
		add(panelBg);

		// Sag kaydirma cubugu
		var trackH:Int = Std.int(contentH);
		var track:FlxSprite = new FlxSprite(FlxG.width - 54, contentY).makeGraphic(8, trackH, 0xFF2C2042);
		track.scrollFactor.set();
		add(track);

		// Icerik satirlari (yeniden kullanilan slot'lar)
		var slotCount:Int = Std.int(contentH / LINE_H) + 1;
		for (i in 0...slotCount)
		{
			var txt:FlxText = new FlxText(contentX, contentY + (i * LINE_H), contentW, '', 17);
			txt.setFormat(Paths.font("vcr-tr.ttf"), 17, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			txt.scrollFactor.set();
			add(txt);
			slots.push(txt);
		}

		statusText = new FlxText(contentX, contentY + contentH + 8, contentW, '', 15);
		statusText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFFFD34D, LEFT);
		statusText.scrollFactor.set();
		add(statusText);

		// Alt bilgi cubugu
		footerBar = new FlxSprite(0, FlxG.height - 56).makeGraphic(FlxG.width, 56, 0xFF1A1128);
		footerBar.scrollFactor.set();
		add(footerBar);

		hintText = new FlxText(34, FlxG.height - 40, FlxG.width - 68, Language.getPhrase('mio_web_hint',
			'YUKARI/ASAGI: Kaydir   |   SOL/SAG: Sekme   |   GERI: Kapat   |   SIFIRLA: Yenile'), 15);
		hintText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFA99CC4, LEFT);
		hintText.scrollFactor.set();
		add(hintText);

		claimBtnBg = new FlxSprite(contentX, 0).makeGraphic(360, 38, 0xFF3E5C27);
		claimBtnBg.scrollFactor.set();
		claimBtnBg.visible = false;
		add(claimBtnBg);

		claimBtnText = new FlxText(contentX, 0, 360, Language.getPhrase('mio_web_claim_btn', 'GUNLUK ODULU AL'), 17);
		claimBtnText.setFormat(Paths.font("vcr-tr.ttf"), 17, 0xFFDFFFD0, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		claimBtnText.scrollFactor.set();
		claimBtnText.visible = false;
		add(claimBtnText);

		// ---- gercek web sayfasi gorunumu icin adres cubugu ve sayfa kutulari ----
		urlBarBg = new FlxSprite(34, 124).makeGraphic(FlxG.width - 68, 40, 0xFF241A36);
		urlBarBg.scrollFactor.set();
		add(urlBarBg);

		urlBarText = new FlxText(46, 134, FlxG.width - 92, '', 15);
		urlBarText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFB9A6E8, LEFT);
		urlBarText.scrollFactor.set();
		add(urlBarText);

		// ---- gercek sayfa icerigi icin panel ----
		docPanel = new FlxSprite(60, 172).makeGraphic(Std.int(FlxG.width - 120), Std.int(FlxG.height - 172 - 92), 0xFF1A1128);
		docPanel.scrollFactor.set();
		docPanel.visible = false;
		add(docPanel);

		docStatus = new FlxText(74, FlxG.height - 88, FlxG.width - 148, '', 15);
		docStatus.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		docStatus.scrollFactor.set();
		docStatus.visible = false;
		add(docStatus);

		ensureScrollBar();

		addTouchPad('NONE', 'B');

		// WebView varsa new() icinde acilip panel hic kurulmadi; buraya gelinmez.
		// WebView yoksa (masaustu) eski oyun ici gorunum:
		if(ClientPrefs.data.webPortalUrlBar)
		{
			loadHtmlPage();
		}
		refreshView(true);
		fetchAll();
	}

	// ------------------------------------------------------------------
	// veri cekme
	// ------------------------------------------------------------------
	function fetchAll():Void
	{
		if(profilePending || boardPending) return;

		profilePending = true;
		boardPending = true;
		profileReady = false;
		boardReady = false;
		dataApplied = false;
		profileErr = null;
		boardErr = null;
		statusText.text = Language.getPhrase('mio_web_loading', 'Sunucuya baglaniliyor... (ilk acilista 1 dakika surebilir)');

		var uname:String = backend.UserSession.username;
		var loggedIn:Bool = (backend.UserSession.isLoggedIn && uname != null && uname.length > 0);

		#if sys
		sys.thread.Thread.create(function()
		{
			fetchProfileThread(loggedIn, uname);
			fetchBoardThread();
		});
		#else
		fetchProfileThread(loggedIn, uname);
		fetchBoardThread();
		#end
	}

	function fetchProfileThread(loggedIn:Bool, uname:String):Void
	{
		if(!loggedIn)
		{
			profile = null;
			profileErr = null;
			profileReady = true;
			profilePending = false;
			return;
		}

		var err:String = null;
		var body:String = null;
		try
		{
			var http:Http = new Http(serverUrl() + '/profile?username=' + StringTools.urlEncode(uname));
			http.cnxTimeout = 60;
			http.onData = function(d:String) body = d;
			http.onError = function(e:String) err = e;
			http.request(false);
		}
		catch(e:Dynamic) { err = Std.string(e); }

		if(body != null)
		{
			try
			{
				var res:Dynamic = Json.parse(body);
				if(res != null && res.success == true)
				{
					profile = res;
					profileErr = null;
					// Profil avatar iceriyorsa onbellege al (oyunda isim yaninda kullanilir)
					if(res.avatar != null && backend.UserSession.username != null)
						backend.Avatars.load(Std.string(res.avatar), backend.UserSession.username);
				}
				else
				{
					profileErr = (res != null && res.error != null) ? Std.string(res.error) : 'Profil alinamadi';
				}
			}
			catch(e:Dynamic) { profileErr = 'Sunucu yaniti okunamadi'; }
		}
		else
		{
			profileErr = (err != null) ? err : 'Baglanti yok';
		}

		profileReady = true;
		profilePending = false;
	}

	function fetchBoardThread():Void
	{
		var err:String = null;
		var body:String = null;
		try
		{
			var http:Http = new Http(serverUrl() + '/leaderboard?limit=10');
			http.cnxTimeout = 60;
			http.onData = function(d:String) body = d;
			http.onError = function(e:String) err = e;
			http.request(false);
		}
		catch(e:Dynamic) { err = Std.string(e); }

		if(body != null)
		{
			try
			{
				var res:Dynamic = Json.parse(body);
				if(res != null && res.leaderboard != null && Std.isOfType(res.leaderboard, Array))
				{
					var arr:Array<Dynamic> = cast res.leaderboard;
					board = arr;
					boardErr = null;
				}
				else
				{
					boardErr = 'Liderlik tablosu alinamadi';
				}
			}
			catch(e:Dynamic) { boardErr = 'Sunucu yaniti okunamadi'; }
		}
		else
		{
			boardErr = (err != null) ? err : 'Baglanti yok';
		}

		boardReady = true;
		boardPending = false;
	}

	// ------------------------------------------------------------------
	// OYUN ICI GERCEK WEB SAYFASI
	// Sunucudaki index.html indirilir, HTML'i sadelestirilip satirlara
	// bolunur ve kartlar halinde cizilir. Boylece MW butonu tarayiciya
	// atmadan gercek sayfa icerigini gosterir.
	// ------------------------------------------------------------------
	function loadHtmlPage():Void
	{
		htmlLoading = true;
		htmlLoaded = false;
		htmlUrl = serverUrl() + '/';
		htmlScroll = 0;

		#if sys
		sys.thread.Thread.create(function() { doFetchHtml(); });
		#else
		doFetchHtml();
		#end
	}

	function doFetchHtml():Void
	{
		var body:String = null;
		try
		{
			var http:Http = new Http(htmlUrl);
			http.cnxTimeout = 60;
			http.onData = function(d:String) body = d;
			http.onError = function(e:String) {};
			http.request(false);
		}
		catch(e:Dynamic) {}

		if(body != null && body.length > 40)
		{
			try { parseHtml(body); }
			catch(e:Dynamic) { buildFallbackDoc(); }
		}
		else
		{
			buildFallbackDoc();
		}

		htmlLoaded = true;
		htmlLoading = false;
		htmlRendered = false; // update() yeni icerigi cizsin
	}

	// ==================================================================
	// HTML RENDER (gercek sayfa: kartlar, basliklar, butonler, renkler)
	// CSS/JS calistirilmaz; ama HTML'in yapisi ve metni birebir cizilir.
	// Yazitipi VCR OSD Mono (Psych fontu) ve TEK ARALIKLI oldugu icin
	// satir kirma ve punto hesaplari tam olarak yapilabiliyor.
	// ==================================================================

	/** VCR OSD Mono: 1200 birim / 2048 upem -> genislik = punto * 0.586 */
	inline static var ADV:Float = 1200 / 2048;

	var doc:Array<Dynamic> = [];       // render edilecek ogeler
	var htmlBody:String = '';          // ham html (yeniden render icin)

	/** Bir HTML blogunu (style/script/head) tamamen siler. */
	static function stripBlocks(src:String, tag:String):String
	{
		var out:String = src;
		var openTag:String = '<' + tag;
		var closeTag:String = '</' + tag;
		var guard:Int = 0;
		while(guard++ < 60)
		{
			var lower:String = out.toLowerCase();
			var a:Int = lower.indexOf(openTag);
			if(a < 0) break;
			var b:Int = lower.indexOf(closeTag);
			if(b < 0 || b < a)
			{
				var gt:Int = out.indexOf('>', a);
				if(gt < 0) break;
				out = out.substring(0, a) + out.substring(gt + 1);
				continue;
			}
			var endB:Int = out.indexOf('>', b);
			if(endB < 0) endB = out.length - 1;
			out = out.substring(0, a) + out.substring(endB + 1);
		}
		return out;
	}

	static function stripComments(src:String):String
	{
		var out:String = src;
		var guard:Int = 0;
		while(guard++ < 60)
		{
			var a:Int = out.indexOf('<!--');
			if(a < 0) break;
			var b:Int = out.indexOf('-->', a);
			if(b < 0) { out = out.substring(0, a); break; }
			out = out.substring(0, a) + out.substring(b + 3);
		}
		return out;
	}

	/** HTML entity'lerini cozer (&#305; gibi sayisal olanlar dahil). */
	static function decodeEntities(src:String):String
	{
		var out:String = src;
		out = StringTools.replace(out, '&nbsp;', ' ');
		out = StringTools.replace(out, '&amp;', '&');
		out = StringTools.replace(out, '&lt;', '<');
		out = StringTools.replace(out, '&gt;', '>');
		out = StringTools.replace(out, '&quot;', '"');
		out = StringTools.replace(out, '&#39;', "'");
		out = StringTools.replace(out, '&apos;', "'");
		out = StringTools.replace(out, '&hellip;', '...');
		out = StringTools.replace(out, '&middot;', '.');
		out = StringTools.replace(out, '&mdash;', '-');
		out = StringTools.replace(out, '&ndash;', '-');
		out = StringTools.replace(out, '&bull;', '*');
		out = StringTools.replace(out, '&times;', 'x');

		// sayisal entity: &#123; / &#x1F;
		var guard:Int = 0;
		while(guard++ < 500)
		{
			var a:Int = out.indexOf('&#');
			if(a < 0) break;
			var b:Int = out.indexOf(';', a);
			if(b < 0 || b - a > 10) break;
			var numPart:String = out.substring(a + 2, b);
			// Statik platformlarda Int null olamaz: dogrudan Null<Int> kullan.
			var parsed:Null<Int> = null;
			try
			{
				parsed = (numPart.charAt(0) == 'x' || numPart.charAt(0) == 'X')
					? Std.parseInt('0x' + numPart.substring(1))
					: Std.parseInt(numPart);
			}
			catch(e:Dynamic) { parsed = null; }

			if(parsed == null || parsed <= 0)
			{
				out = out.substring(0, a) + out.substring(b + 1);
				continue;
			}
			out = out.substring(0, a) + String.fromCharCode(parsed) + out.substring(b + 1);
		}
		return out;
	}

	/** VCR'de olmayan karakterleri (emoji vb.) ve CSS/JS artiklarini atar. */
	static function cleanText(v:String):String
	{
		if(v == null) return '';
		var buf:StringBuf = new StringBuf();
		for (i in 0...v.length)
		{
			var c:Int = v.charCodeAt(i);
			var keep:Bool = (c >= 32 && c < 127);
			if(!keep)
			{
				// Turkce + bazi tipografik isaretler
				if(c == 0x130 || c == 0x131 || c == 0x15E || c == 0x15F
					|| c == 0x11E || c == 0x11F || c == 0xC7 || c == 0xE7
					|| c == 0xD6 || c == 0xF6 || c == 0xDC || c == 0xFC) keep = true;
			}
			if(!keep)
			{
				// tipografik isaretler -> ASCII karsiligi (VCR'de karsiligi yok)
				if(c == 0x2013 || c == 0x2014) buf.add('-');
				else if(c == 0x2018 || c == 0x2019) buf.add("'");
				else if(c == 0x201C || c == 0x201D) buf.add('"');
				else if(c == 0x2026) buf.add('...');
				else if(c == 0x00B7 || c == 0x2022) buf.add('-');
				continue;
			}
			buf.add(String.fromCharCode(c));
		}
		var out:String = buf.toString();
		while(out.indexOf('  ') > -1) out = StringTools.replace(out, '  ', ' ');
		return trimText(out);
	}

	static function trimText(v:String):String
	{
		if(v == null) return '';
		var a:Int = 0;
		var b:Int = v.length;
		while(a < b && v.charCodeAt(a) <= 32) a++;
		while(b > a && v.charCodeAt(b - 1) <= 32) b--;
		return v.substring(a, b);
	}

	// ---- HTML -> icerik modeli ----------------------------------------

	/**
	 * HTML'i basit bir blok listesine cevirir:
	 *   {kind:'h1'|'h2'|'p'|'btn'|'label'|'badge'|'stat'|'gap', text:...}
	 */
	function parseHtml(html:String):Void
	{
		htmlBody = html;
		doc = [];

		var out:String = html;
		out = stripBlocks(out, 'style');
		out = stripBlocks(out, 'script');
		out = stripBlocks(out, 'head');
		out = stripComments(out);

		// sadece <body> icerigi
		var bStart:Int = out.toLowerCase().indexOf('<body');
		if(bStart >= 0)
		{
			var gt:Int = out.indexOf('>', bStart);
			if(gt >= 0) out = out.substring(gt + 1);
		}
		var bEnd:Int = out.toLowerCase().lastIndexOf('</body');
		if(bEnd > 0) out = out.substring(0, bEnd);

		// gizli ogeler (hidden) gorunmez -> tamamen at
		var guard:Int = 0;
		while(guard++ < 40)
		{
			var lower:String = out.toLowerCase();
			var hAt:Int = lower.indexOf(' hidden');
			if(hAt < 0) break;
			var openStart:Int = lower.lastIndexOf('<', hAt);
			if(openStart < 0) break;
			var openEnd:Int = out.indexOf('>', hAt);
			if(openEnd < 0) break;
			var tagName:String = '';
			var ti:Int = openStart + 1;
			while(ti < out.length)
			{
				var ch:String = out.charAt(ti);
				var cc:Int = out.charCodeAt(ti);
				var letter:Bool = (cc >= 65 && cc <= 90) || (cc >= 97 && cc <= 122);
				if(!letter) break;
				tagName += ch;
				ti++;
			}
			if(tagName.length == 0)
			{
				out = out.substring(0, hAt) + out.substring(hAt + 7);
				continue;
			}
			var closeTag:String = '</' + tagName;
			var closeAt:Int = out.toLowerCase().indexOf(closeTag, openEnd);
			if(closeAt < 0)
			{
				out = out.substring(0, openStart) + out.substring(openEnd + 1);
				continue;
			}
			var closeEnd:Int = out.indexOf('>', closeAt);
			if(closeEnd < 0) closeEnd = out.length - 1;
			out = out.substring(0, openStart) + out.substring(closeEnd + 1);
		}

		// <br> -> satir sonu
		out = ~/<br[ ]*[\/]?>/gi.replace(out, '\n');

		// blok etiketlerini isaretle
		var MARK:String = '\x01';
		out = ~/<h1[^>]*>/gi.replace(out, MARK + 'h1' + MARK);
		out = ~/<h2[^>]*>/gi.replace(out, MARK + 'h2' + MARK);
		out = ~/<h3[^>]*>/gi.replace(out, MARK + 'h3' + MARK);
		out = ~/<label[^>]*>/gi.replace(out, MARK + 'lb' + MARK);
		out = ~/<button[^>]*>/gi.replace(out, MARK + 'bt' + MARK);
		out = ~/<p[^>]*>/gi.replace(out, MARK + 'p' + MARK);
		out = ~/<li[^>]*>/gi.replace(out, MARK + 'p' + MARK);
		out = ~/<span[^>]*class="badge[^"]*"[^>]*>/gi.replace(out, MARK + 'bd' + MARK);
		out = ~/<section[^>]*>/gi.replace(out, MARK + 'gap' + MARK);
		out = ~/<div[^>]*class="(card|panel-card|daily-box|mini-stat)[^"]*"[^>]*>/gi.replace(out, MARK + 'gap' + MARK);
		out = ~/<\/(h1|h2|h3|label|button|p|li|span|section|div|a|strong)>/gi.replace(out, MARK + 'end' + MARK);

		// kalan etiketler: sadece sil (satir icinde)
		out = ~/<[^>]+>/g.replace(out, '');

		out = decodeEntities(out);

		// isaretlere gore bloklara ayir
		var parts:Array<String> = out.split(MARK);
		var curKind:String = 'p';
		var buf:String = '';
		for (k in 0...parts.length)
		{
			var piece:String = parts[k];
			if(k % 2 == 1)
			{
				// etiket adi
				flushBlock(curKind, buf);
				buf = '';
				curKind = (piece == 'end' || piece == 'gap') ? 'p' : piece;
				if(piece == 'gap') pushGap();
				continue;
			}
			buf += piece;
		}
		flushBlock(curKind, buf);

		// ust uste bosluklari tek bosluga indir
		var cleanDoc:Array<Dynamic> = [];
		var lastGap:Bool = true;
		for (item in doc)
		{
			var isGap:Bool = (item.kind == 'gap');
			if(isGap && lastGap) continue;
			cleanDoc.push(item);
			lastGap = isGap;
		}
		doc = cleanDoc;
	}

	function pushGap():Void
	{
		doc.push({kind: 'gap', text: ''});
	}

	function flushBlock(kind:String, raw:String):Void
	{
		var t:String = cleanText(raw);
		if(t.length == 0) return;

		// cok uzun metinleri (CSS/JS artigi) atla
		if(t.length > 400) return;

		// JS / CSS / etiket artigi satirlarini atla
		if(t.indexOf('<') > -1 || t.indexOf('>') > -1) return;
		if(t.indexOf('{') > -1 || t.indexOf('}') > -1) return;
		if(t.indexOf('function(') > -1 || t.indexOf('document.') > -1) return;
		if(t.indexOf('return ') == 0 || t.indexOf('var ') == 0 || t.indexOf('const ') == 0) return;

		var k:String = kind;
		if(k == 'bd') k = 'badge';
		else if(k == 'bt') k = 'btn';
		else if(k == 'lb') k = 'label';
		else if(k == 'p' || k == 'end' || k == 'gap') k = 'p';

		doc.push({kind: k, text: t});
	}

	/** Metni verilen genislige gore kelime bazli sarar (monospace -> kesin). */
	static function wrapText(text:String, fontSize:Int, maxWidth:Float):Array<String>
	{
		var charW:Float = fontSize * ADV;
		var maxChars:Int = Std.int(maxWidth / charW);
		if(maxChars < 8) maxChars = 8;

		var out:Array<String> = [];
		var paragraphs:Array<String> = text.split('\n');
		for (par in paragraphs)
		{
			var words:Array<String> = par.split(' ');
			var line:String = '';
			for (w in words)
			{
				var candidate:String = (line.length == 0) ? w : line + ' ' + w;
				if(candidate.length <= maxChars)
				{
					line = candidate;
				}
				else
				{
					if(line.length > 0) out.push(line);
					// tek kelime satirdan uzunsa sert bol
					var rest:String = w;
					while(rest.length > maxChars)
					{
						out.push(rest.substring(0, maxChars));
						rest = rest.substring(maxChars);
					}
					line = rest;
				}
			}
			out.push(line);
		}
		return out;
	}

	/** Web sayfasi gorunumu acik mi? */
	function htmlModeActive():Bool
	{
		return ClientPrefs.data.webPortalUrlBar;
	}

	// ---- cizim --------------------------------------------------------

	var docTexts:Array<FlxText> = [];
	var docLines:Array<Int> = [];
	var docBadges:Array<FlxSprite> = [];
	var docUnderlines:Array<FlxSprite> = [];

	function getDocText(idx:Int):FlxText
	{
		while(docTexts.length <= idx)
		{
			var t:FlxText = new FlxText(0, 0, 0, '', 16);
			t.scrollFactor.set();
			t.visible = false;
			add(t);
			docTexts.push(t);
		}
		return docTexts[idx];
	}

	/** Cizim alaninin sol ust kosesi (panel/URL cubugu altinda). */
	function docX():Float
	{
		return 74;
	}

	function docY():Float
	{
		return 190;
	}

	function docW():Float
	{
		return FlxG.width - 74 - 88;
	}

	function docH():Float
	{
		return FlxG.height - 190 - 96;
	}

	/** HTML belgesini (doc) sayfaya cizer. scrollY: sayfa kaydirmasi. */
	function renderDoc(scrollY:Float):Void
	{
		var x0:Float = docX();
		var topY:Float = docY();
		var bottomY:Float = topY + docH();
		var width:Float = docW();

		var used:Int = 0;
		var badgeSlot:Int = 0;
		var underlineSlot:Int = 0;
		var y:Float = topY - scrollY;

		for (item in doc)
		{
			var kind:String = item.kind;
			var text:String = item.text;

			if(kind == 'gap')
			{
				y += 14;
				continue;
			}

			var size:Int = 16;
			var color:Int = 0xFFF2ECFF;
			var indent:Float = 0;
			var lineGap:Float = 3;

			switch(kind)
			{
				case 'h1':
					size = 30; color = 0xFFFFD34D; y += 6;
				case 'h2':
					size = 19; color = 0xFFFFD34D; y += 8;
				case 'h3':
					size = 16; color = 0xFFFFD34D;
				case 'badge':
					size = 13; color = 0xFF9B6DFF; indent = 8;
				case 'label':
					size = 13; color = 0xFFA99CC4;
				case 'btn':
					size = 15; color = 0xFFFFFFFF; indent = 12;
				case 'p':
					size = 16; color = 0xFFF2ECFF;
				default:
					size = 16; color = 0xFFF2ECFF;
			}

			var avail:Float = width - indent;
			var wrapped:Array<String> = wrapText(text, size, avail);
			var lineH:Float = size * 1.32;

			for (li in 0...wrapped.length)
			{
				var ly:Float = y + li * lineH;
				// ekran disindaysa bosa cizim yapma
				if(ly > bottomY + lineH || ly < topY - lineH * 2) continue;

				var ft:FlxText = getDocText(used);
				used++;
				ft.visible = true;
				ft.x = x0 + indent;
				ft.y = ly;
				ft.fieldWidth = Std.int(avail);
				ft.text = wrapped[li];
				ft.setFormat(Paths.font("vcr-tr.ttf"), size, color, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				ft.borderSize = 1.6;

				// "badge" -> arkasina renkli kutu
				if(kind == 'badge')
				{
					var bgS:FlxSprite = getBadge(badgeSlot);
					badgeSlot++;
					bgS.visible = true;
					bgS.setPosition(ft.x - 6, ft.y + 1);
					bgS.scale.set((ft.width + 16) / 8, (ft.height + 4) / 8);
					bgS.updateHitbox();
				}
				// buton -> altina ince cizgi
				if(kind == 'btn')
				{
					var uS:FlxSprite = getUnderline(underlineSlot);
					underlineSlot++;
					uS.visible = true;
					uS.setPosition(ft.x, ft.y + ft.height + 2);
					uS.scale.set(avail / 8, 1);
					uS.updateHitbox();
				}
			}

			y += wrapped.length * lineH + lineGap;
			if(kind == 'h1' || kind == 'h2') y += 6;
		}

		// kullanilmayanlari gizle
		for (i in used...docTexts.length)
			docTexts[i].visible = false;
		for (i in badgeSlot...docBadges.length)
			docBadges[i].visible = false;
		for (i in underlineSlot...docUnderlines.length)
			docUnderlines[i].visible = false;

		docContentH = y + scrollY - topY;
		if(docContentH < 0) docContentH = 0;

		// sayfa modunda klasik sekmeleri / icerik slotlarini gizle
		for (t in tabBgs) t.visible = false;
		for (t in tabTexts) t.visible = false;
		if(panelBg != null) panelBg.visible = false;
		if(statusText != null) statusText.visible = false;
		if(claimBtnBg != null) claimBtnBg.visible = false;
		if(claimBtnText != null) claimBtnText.visible = false;
		for (slot in slots) slot.visible = false;
		if(urlBarBg != null) urlBarBg.visible = true;
		if(urlBarText != null)
		{
			urlBarText.visible = true;
			urlBarText.text = htmlUrl + (htmlLoading ? '   (indiriliyor...)' : '');
		}
		if(docPanel != null) docPanel.visible = true;
		if(docStatus != null)
		{
			docStatus.visible = true;
			if(htmlLoading)
				docStatus.text = Language.getPhrase('mio_web_html_loading', 'Mio Web sayfasi indiriliyor...');
			else
				docStatus.text = Language.getPhrase('mio_web_html_hint', 'KAYDIR: SURUKLE / SOL-SAG   |   SIFIRLA: YENILE   |   GERI: KAPAT');
		}
	}

	function getBadge(idx:Int):FlxSprite
	{
		while(docBadges.length <= idx)
		{
			var s:FlxSprite = new FlxSprite(0, 0);
			s.makeGraphic(8, 8, 0xFF2A1C44);
			s.scrollFactor.set();
			s.visible = false;
			add(s);
			docBadges.push(s);
		}
		return docBadges[idx];
	}

	function getUnderline(idx:Int):FlxSprite
	{
		while(docUnderlines.length <= idx)
		{
			var s:FlxSprite = new FlxSprite(0, 0);
			s.makeGraphic(8, 2, 0xFF5A4180);
			s.scrollFactor.set();
			s.visible = false;
			add(s);
			docUnderlines.push(s);
		}
		return docUnderlines[idx];
	}

	/** Sayfayi kaydir (dir=0 -> yenile). */
	function htmlScrollPage(dir:Int):Void
	{
		if(dir == 0)
		{
			loadHtmlPage();
			return;
		}

		var limit:Float = docContentH - docH();
		if(limit < 0) limit = 0;

		var prev:Float = htmlScroll;
		htmlScroll = FlxMath.bound(htmlScroll + dir * 120, 0, limit);
		if(prev != htmlScroll) FlxG.sound.play(Paths.sound('scrollMenu'));
		renderDoc(htmlScroll);
		updateScrollBar();
	}

	/** Sagdaki ince kaydirma cubugu. */
	function updateScrollBar():Void
	{
		if(scrollTrack == null || scrollThumb == null) return;

		var active:Bool = htmlModeActive();
		var limit:Float = docContentH - docH();
		var show:Bool = active && limit > 0;
		scrollTrack.visible = show;
		scrollThumb.visible = show;
		if(!show) return;

		var trackH:Float = docH();
		scrollTrack.setPosition(FlxG.width - 66, docY());
		scrollTrack.scale.set(1, trackH / 8);
		scrollTrack.updateHitbox();

		var thumbH:Float = trackH * (docH() / docContentH);
		if(thumbH < 30) thumbH = 30;
		var ratio:Float = (limit <= 0) ? 0 : (htmlScroll / limit);
		scrollThumb.setPosition(FlxG.width - 66, docY() + (trackH - thumbH) * ratio);
		scrollThumb.scale.set(1, thumbH / 8);
		scrollThumb.updateHitbox();
	}

	function ensureScrollBar():Void
	{
		if(scrollTrack == null)
		{
			scrollTrack = new FlxSprite(0, 0);
			scrollTrack.makeGraphic(8, 8, 0xFF2C2042);
			scrollTrack.scrollFactor.set();
			scrollTrack.visible = false;
			add(scrollTrack);
		}
		if(scrollThumb == null)
		{
			scrollThumb = new FlxSprite(0, 0);
			scrollThumb.makeGraphic(8, 8, 0xFF7850C8);
			scrollThumb.scrollFactor.set();
			scrollThumb.visible = false;
			add(scrollThumb);
		}
	}

	/** Sunucuya ulasilamazsa: oyun ici ozet dokumani. */
	function buildFallbackDoc():Void
	{
		doc = [];
		doc.push({kind: 'h1', text: 'MIO WEB'});
		doc.push({kind: 'p', text: Language.getPhrase('mio_web_html_offline',
			'Web sayfasi su an alinamadi; oyun ici ozet gosteriliyor.')});
		doc.push({kind: 'gap', text: ''});

		doc.push({kind: 'h2', text: Language.getPhrase('mio_web_profile_title', 'HESABIM')});
		var uname:String = backend.UserSession.username;
		var loggedIn:Bool = backend.UserSession.isLoggedIn && uname != null && uname.length > 0;
		if(loggedIn)
		{
			doc.push({kind: 'label', text: Language.getPhrase('mio_web_user_line', 'Kullanici: {1}', [uname])});
			doc.push({kind: 'label', text: Language.getPhrase('mio_web_points_line', 'Puan: {1}', [backend.UserSession.points])});
		}
		else
		{
			doc.push({kind: 'p', text: Language.getPhrase('mio_web_no_account', 'Henuz bir hesaba giris yapmadin.')});
			doc.push({kind: 'p', text: Language.getPhrase('mio_web_no_account2', 'Ana menude sag ustteki hesap yazisina bas -> GIRIS YAP.')});
		}

		doc.push({kind: 'gap', text: ''});
		doc.push({kind: 'h2', text: Language.getPhrase('mio_web_board_title', 'LIDERLIK TABLOSU')});
		if(board != null && board.length > 0)
		{
			var max:Int = board.length < 10 ? board.length : 10;
			for (i in 0...max)
			{
				var row:Dynamic = board[i];
				var nm:String = (row != null && row.username != null) ? Std.string(row.username) : '?';
				var pts:String = (row != null && row.points != null) ? Std.string(row.points) : '0';
				doc.push({kind: 'p', text: (i + 1) + '. ' + nm + '   ' + pts + ' P'});
			}
		}
		else
		{
			doc.push({kind: 'p', text: Language.getPhrase('mio_web_board_empty', 'Tabloda henuz kimse yok.')});
		}
	}

	// ------------------------------------------------------------------
	// icerik (HTML kartlarinin oyun ici karsiligi)
	// ------------------------------------------------------------------
	function addLine(text:String, ?size:Int = 17, ?color:Int = 0xFFFFFFFF):Void
	{
		lines.push(text);
		sizes.push(size);
		colors.push(color);
	}

	function buildLines():Void
	{
		lines = [];
		sizes = [];
		colors = [];
		claimRow = -1;

		var gold:Int = 0xFFFFD34D;
		var purple:Int = 0xFF9B6DFF;
		var muted:Int = 0xFFA99CC4;
		var green:Int = 0xFF5FE08A;
		var red:Int = 0xFFFF6B6B;
		var white:Int = 0xFFFFFFFF;

		switch (tabIds[tab])
		{
			case 'profile':
				addLine(Language.getPhrase('mio_web_profile_title', 'HESABIM'), 24, gold);

				if(!backend.UserSession.isLoggedIn || backend.UserSession.username == null)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_no_account', 'Henuz bir hesaba giris yapmadin.'), 19, white);
					addLine(Language.getPhrase('mio_web_no_account2', 'Ana menude sag ustteki hesap yazisina bas -> GIRIS YAP.'), 17, muted);
					addLine(Language.getPhrase('mio_web_no_account3', 'Giris yaptigin anda puanlar ve gunluk odul burada gorunur.'), 17, muted);
					addLine('');
					addLine(Language.getPhrase('mio_web_server_line', 'Sunucu: {1}', [serverUrl()]), 15, purple);
					return;
				}

				if(!profileReady)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_loading', 'Sunucuya baglaniliyor... (ilk acilista 1 dakika surebilir)'), 18, muted);
					return;
				}

				if(profileErr != null)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_error', 'Baglanti hatasi: {1}', [profileErr]), 18, red);
					addLine(Language.getPhrase('mio_web_retry', 'YENILE butonuna basip tekrar dene.'), 16, muted);
					return;
				}

				var uname:String = Std.string(profile.username);
				var pts:Int = (profile.points != null) ? Std.int(profile.points) : backend.UserSession.points;

				addLine(Language.getPhrase('mio_web_user_line', 'Kullanici: {1}', [uname]), 20, white);
				addLine(Language.getPhrase('mio_web_points_line', 'Puan: {1}', [pts]), 20, gold);
				addLine(Language.getPhrase('mio_web_songs_line', 'Sarkilar: {1}    En iyi skor: {2}', [
					(profile.songs_played != null) ? Std.string(profile.songs_played) : '0',
					(profile.best_score != null) ? Std.string(profile.best_score) : '0'
				]), 17, white);
				addLine(Language.getPhrase('mio_web_last_played_line', 'Son oynanan: {1}', [shortDate(profile.last_played)]), 16, muted);

				addLine('');
				addLine(Language.getPhrase('mio_web_daily', 'GUNLUK GIRIS ODULU'), 22, gold);

				var daily:Dynamic = profile.daily;
				if(daily == null)
					addLine(Language.getPhrase('mio_web_daily_na', 'Gunluk odul durumu alinamadi.'), 17, muted);
				else
				{
					var streak:Int = (daily.streak != null) ? Std.int(daily.streak) : 0;
					var claimable:Bool = (daily.can_claim == true);
					addLine(Language.getPhrase('mio_web_streak_line', 'Seri: {1} gun    Bugun: {2}', [
						streak,
						claimable ? Language.getPhrase('mio_web_claimable', 'ALINABILIR') : Language.getPhrase('mio_web_claimed', 'ALINDI')
					]), 18, claimable ? green : muted);
					if(daily.next_reward != null)
						addLine(Language.getPhrase('mio_web_next_reward', 'Siradaki odul: +{1} P', [Std.int(daily.next_reward)]), 17, white);

					if(claimable)
					{
						claimRow = lines.length;
						addLine('', 17, white); // butonun kapladigi satir
					}

					if(claimStatus != null && claimStatus.length > 0)
						addLine(claimStatus, 16, 0xFF5FE08A);
				}

			case 'board':
				addLine(Language.getPhrase('mio_web_board_title', 'LIDERLIK TABLOSU'), 24, gold);

				if(!boardReady)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_loading', 'Sunucuya baglaniliyor... (ilk acilista 1 dakika surebilir)'), 18, muted);
					return;
				}
				if(boardErr != null)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_error', 'Baglanti hatasi: {1}', [boardErr]), 18, red);
					return;
				}
				if(board == null || board.length == 0)
				{
					addLine('');
					addLine(Language.getPhrase('mio_web_board_empty', 'Tabloda henuz kimse yok.'), 18, muted);
					return;
				}

				addLine(lpad(Language.getPhrase('mio_web_rank', '#'), 4) + '  '
					+ rpad(Language.getPhrase('mio_web_name', 'OYUNCU'), 22)
					+ lpad(Language.getPhrase('mio_web_col_points', 'PUAN'), 10)
					+ lpad(Language.getPhrase('mio_web_col_songs', 'SARKI'), 10), 17, purple);

				var me:String = (backend.UserSession.username != null) ? backend.UserSession.username.toLowerCase() : '';
				for (row in board)
				{
					if(row == null) continue;
					var name:String = (row.username != null) ? Std.string(row.username) : '?';
					var isMe:Bool = (me.length > 0 && name.toLowerCase() == me);
					var rank:Int = (row.rank != null) ? Std.int(row.rank) : 0;
					var line:String = lpad(Std.string(rank), 4) + '  '
						+ rpad(cut(name, 21), 22)
						+ lpad(Std.string(row.points != null ? Std.int(row.points) : 0), 10)
						+ lpad(Std.string(row.songs_played != null ? Std.int(row.songs_played) : 0), 10);
					addLine(line, 17, isMe ? gold : white);
				}

			case 'quests':
				addLine(Language.getPhrase('mio_web_quests_title', 'GUNLUK GOREVLER'), 24, gold);
				addLine('');

				if(!profileReady)
				{
					addLine(Language.getPhrase('mio_web_loading', 'Sunucuya baglaniliyor... (ilk acilista 1 dakika surebilir)'), 18, muted);
					return;
				}
				if(profile == null || profile.quests == null || !Std.isOfType(profile.quests, Array))
				{
					addLine(Language.getPhrase('mio_web_no_account', 'Henuz bir hesaba giris yapmadin.'), 18, muted);
					addLine(Language.getPhrase('mio_web_daily_hint', 'Odulu oyundan al: ana menu > hesap ekrani > GUNLUK ODUL AL'), 15, muted);
					return;
				}

				var quests:Array<Dynamic> = cast profile.quests;
				if(quests.length == 0)
					addLine(Language.getPhrase('mio_web_quests_empty', 'Bugun icin gorev yok.'), 18, muted);

				for (q in quests)
				{
					if(q == null) continue;
					var done:Bool = (q.completed == true);
					var progress:Int = (q.progress != null) ? Std.int(q.progress) : 0;
					var goal:Int = (q.goal != null) ? Std.int(q.goal) : 1;
					var reward:Int = (q.reward != null) ? Std.int(q.reward) : 0;
					var mark:String = done ? '[x]' : '[ ]';
					addLine(mark + ' ' + Std.string(q.title), 18, done ? green : white);
					addLine(Language.getPhrase('mio_web_quest_progress', '      {1} / {2}    Odul: +{3} P', [progress, goal, reward]),
						15, done ? green : muted);
					addLine('');
				}

			case 'notes':
				addLine(Language.getPhrase('mio_web_notes_title', 'BILDIRIMLER'), 24, gold);
				addLine('');

				if(!profileReady)
				{
					addLine(Language.getPhrase('mio_web_loading', 'Sunucuya baglaniliyor... (ilk acilista 1 dakika surebilir)'), 18, muted);
					return;
				}
				if(profile == null || profile.notifications == null || !Std.isOfType(profile.notifications, Array))
				{
					addLine(Language.getPhrase('mio_web_no_account', 'Henuz bir hesaba giris yapmadin.'), 18, muted);
					return;
				}

				var notifs:Array<Dynamic> = cast profile.notifications;
				if(notifs.length == 0)
					addLine(Language.getPhrase('mio_web_notes_empty', 'Yeni bildirim yok.'), 18, muted);

				for (n in notifs)
				{
					if(n == null) continue;
					var action:String = (n.action != null) ? Std.string(n.action) : '';
					var amount:Int = (n.amount != null) ? Std.int(n.amount) : 0;
					var reason:String = (n.reason != null) ? Std.string(n.reason) : '';

					var head:String = shortDate(n.created_at) + '  ';
					if(action == 'send_message') head += Language.getPhrase('mio_web_note_msg', 'ADMIN MESAJI');
					else head += Language.getPhrase('mio_web_note_points', 'ADMIN GONDERDI') + '  ' + (amount >= 0 ? '+' : '') + amount + ' P';

					addLine(head, 17, (amount < 0) ? red : gold);
					if(reason.length > 0) addLine('      ' + cut(reason, 92), 16, white);
					addLine('');
				}
		}
	}

	static function cut(s:String, max:Int):String
	{
		if(s == null) return '';
		s = StringTools.replace(StringTools.replace(s, '\r', ''), '\n', ' ');
		return (s.length > max) ? s.substr(0, max - 3) + '...' : s;
	}

	static function rpad(s:String, n:Int):String
	{
		if(s == null) s = '';
		while(s.length < n) s += ' ';
		return s;
	}

	static function lpad(s:String, n:Int):String
	{
		if(s == null) s = '';
		while(s.length < n) s = ' ' + s;
		return s;
	}

	static function shortDate(v:Dynamic):String
	{
		if(v == null) return '-';
		var s:String = Std.string(v);
		if(s.length < 10) return s;
		// 2026-12-05T10:55:00Z -> 2026-12-05 10:55
		s = s.replace('T', ' ');
		if(s.length > 16) s = s.substr(0, 16);
		return s;
	}

	// ------------------------------------------------------------------
	// cizim / kaydirma
	// ------------------------------------------------------------------
	function refreshView(resetScroll:Bool = false):Void
	{
		buildLines();

		maxScroll = lines.length * LINE_H - contentH;
		if(maxScroll < 0) maxScroll = 0;
		if(resetScroll) scroll = 0;
		scroll = FlxMath.bound(scroll, 0, maxScroll);

		lastWindowStart = -1;
		fillWindow();

		// Web gorunumu acikken slotlar degil sayfa karti gorunsun
		if(htmlModeActive()) { renderDoc(htmlScroll); updateScrollBar(); }
	}

	function fillWindow():Void
	{
		var start:Int = Std.int(scroll / LINE_H);
		if(start < 0) start = 0;
		// kismi kaydirma icin bir satir yukari tasi
		var offset:Float = -(scroll - start * LINE_H);

		for (i in 0...slots.length)
		{
			var idx:Int = start + i;
			var slot:FlxText = slots[i];

			if(idx < lines.length)
			{
				slot.visible = true;
				slot.text = lines[idx];
				slot.y = contentY + (i * LINE_H) + offset;
				var sz:Int = sizes[idx];
				var col:Int = colors[idx];
				slot.setFormat(Paths.font("vcr-tr.ttf"), sz, col, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			}
			else
			{
				slot.visible = false;
			}
		}

		updateClaimButton();
	}

	/** "GUNLUK ODULU AL" butonunu icerik satirina hizalar (kaydirma ile birlikte). */
	function updateClaimButton():Void
	{
		if(claimBtnBg == null || claimBtnText == null) return;

		var show:Bool = (claimRow >= 0);
		if(show && claimStatus != null && claimStatus.length > 0) show = false;

		var showY:Float = -1000;
		if(show)
		{
			showY = contentY + ((claimRow - Std.int(scroll / LINE_H)) * LINE_H) - (scroll - Std.int(scroll / LINE_H) * LINE_H);
			if(showY < contentY - LINE_H || showY > contentY + contentH) show = false;
		}

		claimBtnBg.visible = show;
		claimBtnText.visible = show;
		if(show)
		{
			claimBtnBg.y = showY - 2;
			claimBtnText.y = showY + 8;
		}
	}

	/** Gunluk girisi odulunu alir (oyun ici "GUNLUK ODUL AL" butonu ile ayni uc). */
	function claimDaily():Void
	{
		if(claimingDaily) return;
		if(!backend.UserSession.isLoggedIn || backend.UserSession.username == null) return;

		claimingDaily = true;
		claimStatus = Language.getPhrase('mio_web_claiming', 'Gunluk odul kontrol ediliyor...');

		var uname:String = backend.UserSession.username;
		var uid:Int = backend.UserSession.userId;
		var url:String = serverUrl() + '/daily-claim';

		#if sys
		sys.thread.Thread.create(function() { doClaimDailyRequest(url, uname, uid); });
		#else
		doClaimDailyRequest(url, uname, uid);
		#end
	}

	function doClaimDailyRequest(url:String, uname:String, uid:Int):Void
	{
		var parsed:Dynamic = null;
		var errStr:String = null;
		try
		{
			var http:Http = new Http(url);
			http.cnxTimeout = 45;
			http.setHeader("Content-Type", "application/json");
			http.setPostData(Json.stringify({username: uname, user_id: uid}));
			var body:String = null;
			http.onData = function(d:String) body = d;
			http.onError = function(e:String) errStr = e;
			http.request(true);
			if(body != null) parsed = Json.parse(body);
		}
		catch(e:Dynamic) { errStr = Std.string(e); }

		dailyClaimResult = parsed;
		dailyClaimErr = errStr;
		hasDailyClaim = true;
	}

	function handleDailyClaim():Void
	{
		claimingDaily = false;

		var res:Dynamic = dailyClaimResult;
		if(res == null || res.success != true)
		{
			var msg:String = (res != null && res.error != null)
				? Std.string(res.error)
				: ((dailyClaimErr != null) ? dailyClaimErr : 'Gunluk odul alinamadi');
			claimStatus = Language.getPhrase('mio_web_claim_fail', 'Odul alinamadi: {1}', [msg]);
			FlxG.sound.play(Paths.sound('cancelMenu'));
			refreshView(false);
			return;
		}

		if(res.already_claimed == true)
		{
			var st:Int = (res.streak != null) ? Std.int(res.streak) : 1;
			claimStatus = Language.getPhrase('mio_web_claim_already', 'Bugunun odulu zaten alindi (Seri: {1}. gun)', [st]);
			FlxG.sound.play(Paths.sound('cancelMenu'));
			refreshView(false);
			return;
		}

		var reward:Int = (res.reward != null) ? Std.int(res.reward) : 0;
		var streak:Int = (res.streak != null) ? Std.int(res.streak) : 1;
		var srvPts:Int = (res.points != null) ? Std.int(res.points) : (backend.UserSession.points + reward);
		if(srvPts > backend.UserSession.points) backend.UserSession.points = srvPts;
		else if(reward > 0) backend.UserSession.addPoints(reward);

		claimStatus = Language.getPhrase('mio_web_claim_ok', 'Gunluk odul: +{1} Puan! ({2}. gun serisi)', [reward, streak]);
		FlxG.sound.play(Paths.sound('confirmMenu'));
		backend.AdminNotifications.checkNow();

		// Profil verisini tazele (odul alindi olarak gorunsun)
		profilePending = false;
		boardPending = false;
		fetchProfileOnly();
		refreshView(false);
	}

	/** Sadece profil verisini yeniler (odul aldiktan sonra). */
	function fetchProfileOnly():Void
	{
		var uname:String = backend.UserSession.username;
		var loggedIn:Bool = (backend.UserSession.isLoggedIn && uname != null && uname.length > 0);
		if(!loggedIn) return;

		profilePending = true;
		profileReady = false;
		dataApplied = false;
		#if sys
		sys.thread.Thread.create(function()
		{
			fetchProfileThread(loggedIn, uname);
		});
		#else
		fetchProfileThread(loggedIn, uname);
		#end
	}

	function selectTab(i:Int):Void
	{
		if(i < 0) i = tabNames.length - 1;
		if(i >= tabNames.length) i = 0;
		tab = i;
		claimStatus = '';
		FlxG.sound.play(Paths.sound('scrollMenu'));

		for (n in 0...tabBgs.length)
		{
			tabBgs[n].color = (n == tab) ? 0xFF7850C8 : 0xFF241A36;
			tabTexts[n].color = (n == tab) ? FlxColor.WHITE : 0xFFCBBEE6;
		}

		refreshView(true);
	}

	/**
	 * MW portalını GERÇEK WebView'de açar (Android).
	 * Hesap açıksa oturum çerezi önceden yazılır -> kullanıcı adı/şifre
	 * tekrar yazılmaz, sayfa "giriş yapılmış" olarak açılır.
	 * WebView yoksa (masaülo / JNI yok) eski oyun içi görünüm kalır.
	 */
	function openNativeWeb():Void
	{
		var url:String = serverUrl() + '/';
		if(!MioWebView.open(url))
		{
			// WebView kurulamadı: en azından sistem tarayıcısına düş
			CoolUtil.browserLoad(url);
			return;
		}
		nativeWeb = true;
		htmlRendered = false;   // geri dönünce oyun içi görünüm tazelensin
		// Isinma suresi: WebView'in gercekten gorunmesi bir kare gecikebilir.
		// Bu sure dolmadan "kapandi" karari VERILMEZ, yoksa MW acilir gibi
		// olup aninda kapaniyordu.
		nativeGrace = 0.75;
	}

	/** WebView kapatıldıysa (veya Android geri tuşu) oyun içi görünüme dön. */
	function syncNativeWeb():Void
	{
		if(!nativeWeb) return;
		if(!MioWebView.visible())
		{
			nativeWeb = false;
			htmlRendered = false;
		}
	}

	function closeWeb():Void
	{
		online = false;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		close();
	}

	override function close():Void
	{
		online = false;
		// Gerçek WebView açıksa mutlaka gizle, yoksa oyunun üstünde kalır
		if(nativeWeb)
		{
			nativeWeb = false;
			MioWebView.close();
		}
		super.close();
	}

	function isTouched(obj:FlxObject):Bool
	{
		if(obj == null || !obj.visible) return false;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(obj)) return true;
		for (touch in FlxG.touches.list)
			if(touch != null && touch.justPressed && touch.overlaps(obj)) return true;
		return false;
	}

	override function update(elapsed:Float)
	{
		if(nativeWeb)
		{
			// WebView oyunun uzerinde. Kapatma yollari:
			//  - Android geri tusu (BACK / ESC)
			//  - oyunun kendi GERI tusu (controller B / UI_BACK)
			//  - Java tarafi WebView'i gizlerse (site ici KAPAT vb.)
			var backPressed:Bool = false;
			#if android
			backPressed = FlxG.android.justReleased.BACK;
			#end
			var uiBack:Bool = controls.BACK;

			// Acilistan hemen sonra "gorunmuyor" demek yanlis olabilir: Java
			// tarafi gorunurlugu bir sonraki karede ayarliyor. Bu yuzden kisa
			// bir isinma suresi boyunca sadece kullanici girdisine bakilir.
			if(nativeGrace > 0) nativeGrace -= elapsed;
			var goneCheck:Bool = (nativeGrace <= 0) && !MioWebView.visible();

			if(backPressed || uiBack || goneCheck)
			{
				// Once WebView'i kapat, sonra substate'i
				MioWebView.close();
				nativeWeb = false;
				closeWeb();
			}
			super.update(elapsed);
			return;
		}
		super.update(elapsed);

		if(hasDailyClaim)
		{
			hasDailyClaim = false;
			handleDailyClaim();
		}

		// Veriler gelince (veya YENILE ile yeniden gelince) icerigi tazele
		if(!dataApplied && profileReady && boardReady)
		{
			dataApplied = true;
			refreshView(false);
		}

		if(profileReady || boardReady)
		{
			if(profilePending || boardPending)
				statusText.text = Language.getPhrase('mio_web_loading2', 'Bazi veriler hala yukleniyor...');
			else
				statusText.text = '';
		}
		if(htmlModeActive()) statusText.visible = false;

		// Kucuk bir gecikme: MW butonuna basilan dokunus bu ekrani hemen kapatmasin
		if(inputLock > 0)
			inputLock -= elapsed;

		// Thread'lerden veri geldikce ciz (gecikme olsa bile)
		// Sayfa indi ise icerigi ciz
		if(htmlLoaded && !htmlRendered)
		{
			htmlRendered = true;
			var limit:Float = docContentH - docH();
			htmlScroll = FlxMath.bound(htmlScroll, 0, limit < 0 ? 0 : limit);
			renderDoc(htmlScroll);
			updateScrollBar();
		}

		if(inputLock > 0)
			return;

		var webMode:Bool = htmlModeActive();

		// Butonlar
		if(isTouched(closeBtnBg) || isTouched(closeBtnText))
		{
			closeWeb();
			return;
		}
		if(isTouched(browserBtnBg) || isTouched(browserBtnText))
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			openNativeWeb();
			return;
		}
		if(isTouched(refreshBtnBg) || isTouched(refreshBtnText))
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			fetchAll();
			return;
		}

		if(claimBtnBg.visible && (isTouched(claimBtnBg) || isTouched(claimBtnText)))
		{
			claimDaily();
			return;
		}

		// Gercek sayfa modu: kaydirma
		if(webMode)
		{
			var limit:Float = docContentH - docH();
			if(limit < 0) limit = 0;

			// klavye / touchpad
			if(controls.UI_UP_P || controls.UI_UP) htmlScroll -= 22 * 60 * elapsed;
			if(controls.UI_DOWN_P || controls.UI_DOWN) htmlScroll += 22 * 60 * elapsed;
			if(controls.UI_LEFT_P) htmlScroll -= 160;
			if(controls.UI_RIGHT_P) htmlScroll += 160;
			if(controls.RESET) htmlScrollPage(0);

			// fare tekerlegi
			var wheel:Float = FlxG.mouse.wheel;
			if(wheel != 0) htmlScroll -= wheel * 60;

			// dokunarak / fareyle surukleyerek kaydir
			var dragY:Float = -1;
			var dragDelta:Float = 0;
			for (touch in FlxG.touches.list)
			{
				if(touch == null) continue;
				if(touch.justPressed && touch.screenY > docY() && touch.screenY < docY() + docH())
					dragY = touch.screenY;
				if(dragY >= 0 && touch.pressed) dragDelta += (touch.screenY - dragY);
			}
			if(FlxG.mouse.justPressed && FlxG.mouse.screenY > docY() && FlxG.mouse.screenY < docY() + docH())
				mioDragY = FlxG.mouse.screenY;
			if(!FlxG.mouse.pressed) mioDragY = -1;
			if(mioDragY >= 0 && FlxG.mouse.pressed) dragDelta += (FlxG.mouse.screenY - mioDragY);

			if(dragDelta != 0)
			{
				htmlScroll -= dragDelta;
				if(mioDragY >= 0) mioDragY = FlxG.mouse.screenY;
			}

			var clamped:Float = FlxMath.bound(htmlScroll, 0, limit);
			if(clamped != htmlScroll)
			{
				htmlScroll = clamped;
				renderDoc(htmlScroll);
				updateScrollBar();
			}
			else if(dragDelta != 0 || wheel != 0 || controls.UI_UP || controls.UI_DOWN || controls.UI_UP_P || controls.UI_DOWN_P)
			{
				renderDoc(htmlScroll);
				updateScrollBar();
			}

			// GERI -> kapat
			if(controls.BACK || (touchPad != null && touchPad.buttonB != null && touchPad.buttonB.justPressed))
			{
				closeWeb();
				return;
			}
			return;
		}

		// Sekmeler
		for (i in 0...tabBgs.length)
		{
			if(isTouched(tabBgs[i]))
			{
				selectTab(i);
				return;
			}
		}

		// Klavye
		if(controls.BACK || (touchPad != null && touchPad.buttonB.justPressed))
		{
			closeWeb();
			return;
		}
		if(controls.UI_LEFT_P) selectTab(tab - 1);
		if(controls.UI_RIGHT_P) selectTab(tab + 1);
		if(controls.RESET) fetchAll();

		if(controls.UI_UP_P) scroll -= LINE_H * 2;
		if(controls.UI_DOWN_P) scroll += LINE_H * 2;

		// Fare tekerlegi
		var wheel:Float = FlxG.mouse.wheel;
		if(wheel != 0) scroll -= wheel * LINE_H;

		// Dokunmatik / fare ile surukleme
		var dragY:Float = -1;
		var dragging:Bool = false;
		for (touch in FlxG.touches.list)
		{
			if(touch == null) continue;
			if(touch.justPressed)
			{
				dragActive = true;
				dragStartY = touch.screenY;
				dragStartScroll = scroll;
			}
			if(dragActive && touch.pressed)
			{
				dragging = true;
				dragY = touch.screenY;
			}
			if(touch.justReleased) dragActive = false;
		}
		if(FlxG.mouse.pressed)
		{
			if(!dragActive)
			{
				dragActive = true;
				dragStartY = FlxG.mouse.screenY;
				dragStartScroll = scroll;
			}
			dragging = true;
			dragY = FlxG.mouse.screenY;
		}
		else if(!dragging)
		{
			dragActive = false;
		}
		if(dragging && dragY >= 0) scroll = dragStartScroll + (dragStartY - dragY);

		if(scroll < 0) scroll = 0;
		if(scroll > maxScroll) scroll = maxScroll;

		var start:Int = Std.int(scroll / LINE_H);
		if(start != lastWindowStart)
		{
			lastWindowStart = start;
			fillWindow();
		}
		else
		{
			// yumusak kaydirma (kismi satir)
			var offset:Float = -(scroll - start * LINE_H);
			for (i in 0...slots.length)
				if(slots[i].visible) slots[i].y = contentY + (i * LINE_H) + offset;
			updateClaimButton();
		}
	}
}
