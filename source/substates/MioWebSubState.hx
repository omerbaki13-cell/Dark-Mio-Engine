package substates;

import haxe.Http;
import haxe.Json;
import flixel.FlxObject;
import backend.ServerConfig;
import backend.UserSession;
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
	var htmlPage:Int = 0;            // 0 = ana sayfa, sonrasi ayri sayfalar
	var htmlPages:Array<String> = []; // sayfa metinleri (satirlara bolunmus)
	var htmlTitles:Array<String> = [];
	var htmlUrl:String = '';
	var urlBarBg:FlxSprite;
	var urlBarText:FlxText;
	var pageBgs:Array<FlxSprite> = [];
	var pageTexts:Array<FlxText> = [];
	var pageFooter:FlxText;

	// In-game web portalini gosterecegimiz adres
	public function new()
	{
		super();
		online = true;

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
		logoText.setFormat(Paths.font("vcr.ttf"), 22, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		logoText.scrollFactor.set();
		add(logoText);

		titleText = new FlxText(110, 24, 700, 'MIO WEB', 30);
		titleText.setFormat(Paths.font("pixel-latin.ttf"), 30, 0xFFFFFFFF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		titleText.scrollFactor.set();
		add(titleText);

		subtitleText = new FlxText(112, 62, 760, Language.getPhrase('mio_web_subtitle', 'Hesabim, liderlik tablosu, gunluk odul ve gorevler'), 16);
		subtitleText.setFormat(Paths.font("pixel-latin.ttf"), 16, 0xFFA99CC4, LEFT);
		subtitleText.scrollFactor.set();
		add(subtitleText);

		// Ust sag butonlar
		refreshBtnBg = new FlxSprite(FlxG.width - 500, 34).makeGraphic(140, 44, 0xFF241A36);
		refreshBtnBg.scrollFactor.set();
		add(refreshBtnBg);
		refreshBtnText = new FlxText(FlxG.width - 500, 46, 140, Language.getPhrase('mio_web_refresh', 'YENILE'), 18);
		refreshBtnText.setFormat(Paths.font("pixel-latin.ttf"), 18, 0xFF9B6DFF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		refreshBtnText.scrollFactor.set();
		add(refreshBtnText);

		browserBtnBg = new FlxSprite(FlxG.width - 350, 34).makeGraphic(190, 44, 0xFF241A36);
		browserBtnBg.scrollFactor.set();
		add(browserBtnBg);
		browserBtnText = new FlxText(FlxG.width - 350, 46, 190, Language.getPhrase('mio_web_browser', 'TARAYICIDA AC'), 18);
		browserBtnText.setFormat(Paths.font("pixel-latin.ttf"), 18, 0xFFD9C9FF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		browserBtnText.scrollFactor.set();
		add(browserBtnText);

		closeBtnBg = new FlxSprite(FlxG.width - 148, 34).makeGraphic(114, 44, 0xFF43202C);
		closeBtnBg.scrollFactor.set();
		add(closeBtnBg);
		closeBtnText = new FlxText(FlxG.width - 148, 46, 114, 'KAPAT', 18);
		closeBtnText.setFormat(Paths.font("pixel-latin.ttf"), 18, 0xFFFF8A8A, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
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
			ttxt.setFormat(Paths.font("pixel-latin.ttf"), 18, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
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
			txt.setFormat(Paths.font("pixel-latin.ttf"), 17, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			txt.scrollFactor.set();
			add(txt);
			slots.push(txt);
		}

		statusText = new FlxText(contentX, contentY + contentH + 8, contentW, '', 15);
		statusText.setFormat(Paths.font("pixel-latin.ttf"), 15, 0xFFFFD34D, LEFT);
		statusText.scrollFactor.set();
		add(statusText);

		// Alt bilgi cubugu
		footerBar = new FlxSprite(0, FlxG.height - 56).makeGraphic(FlxG.width, 56, 0xFF1A1128);
		footerBar.scrollFactor.set();
		add(footerBar);

		hintText = new FlxText(34, FlxG.height - 40, FlxG.width - 68, Language.getPhrase('mio_web_hint',
			'YUKARI/ASAGI: Kaydir   |   SOL/SAG: Sekme   |   GERI: Kapat   |   SIFIRLA: Yenile'), 15);
		hintText.setFormat(Paths.font("pixel-latin.ttf"), 15, 0xFFA99CC4, LEFT);
		hintText.scrollFactor.set();
		add(hintText);

		claimBtnBg = new FlxSprite(contentX, 0).makeGraphic(360, 38, 0xFF3E5C27);
		claimBtnBg.scrollFactor.set();
		claimBtnBg.visible = false;
		add(claimBtnBg);

		claimBtnText = new FlxText(contentX, 0, 360, Language.getPhrase('mio_web_claim_btn', 'GUNLUK ODULU AL'), 17);
		claimBtnText.setFormat(Paths.font("pixel-latin.ttf"), 17, 0xFFDFFFD0, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		claimBtnText.scrollFactor.set();
		claimBtnText.visible = false;
		add(claimBtnText);

		// ---- gercek web sayfasi gorunumu icin adres cubugu ve sayfa kutulari ----
		urlBarBg = new FlxSprite(34, 124).makeGraphic(FlxG.width - 68, 40, 0xFF241A36);
		urlBarBg.scrollFactor.set();
		add(urlBarBg);

		urlBarText = new FlxText(46, 134, FlxG.width - 92, '', 15);
		urlBarText.setFormat(Paths.font("vcr.ttf"), 15, 0xFFB9A6E8, LEFT);
		urlBarText.scrollFactor.set();
		add(urlBarText);

		// Tek, tam boy sayfa karti (gercek web sayfasi gorunumu)
		var pageCardH:Int = Std.int(FlxG.height - 176 - 76);
		var card:FlxSprite = new FlxSprite(60, 176).makeGraphic(Std.int(FlxG.width - 120), pageCardH, 0xFF241A36);
		card.scrollFactor.set();
		card.visible = false;
		add(card);
		pageBgs.push(card);

		var txt:FlxText = new FlxText(78, 190, Std.int(FlxG.width - 156), '', 17);
		txt.setFormat(Paths.font("pixel-latin.ttf"), 17, 0xFFF2ECFF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		txt.scrollFactor.set();
		txt.visible = false;
		add(txt);
		pageTexts.push(txt);

		// Sayfa gostergesi (orn. SAYFA 1/3) + dokunma ipucu
		pageFooter = new FlxText(60, FlxG.height - 74, FlxG.width - 120, '', 15);
		pageFooter.setFormat(Paths.font("pixel-latin.ttf"), 15, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		pageFooter.scrollFactor.set();
		pageFooter.visible = false;
		add(pageFooter);

		addTouchPad('NONE', 'B');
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
		htmlRendered = false;
		htmlUrl = serverUrl() + '/';

		htmlPages = [Language.getPhrase('mio_web_html_loading', 'Mio Web sayfasi indiriliyor...')];
		htmlTitles = [''];
		htmlPage = 0;

		// Hemen "indiriliyor" gorunumu ciz
		renderHtmlPages();

		#if sys
		sys.thread.Thread.create(function() { doFetchHtml(); });
		#else
		doFetchHtml();
		#end
	}

	function doFetchHtml():Void
	{
		var body:String = null;
		var err:String = null;
		try
		{
			var http:Http = new Http(htmlUrl);
			http.cnxTimeout = 60;
			http.onData = function(d:String) body = d;
			http.onError = function(e:String) err = e;
			http.request(false);
		}
		catch(e:Dynamic) { err = Std.string(e); }

		htmlPage = 0;
		if(body != null)
		{
			buildHtmlPages(body);
			htmlLoaded = true;
		}
		else
		{
			buildFallbackPages();
			htmlLoaded = true;
		}
		htmlRendered = false; // update() yeni icerigi cizsin
		htmlLoading = false;
	}

	/** HTML -> sade metin sayfalari (CSS/JS temizlenir, sadece gorunen metin kalir). */
	function buildHtmlPages(html:String):Void
	{
		var out:String = (html == null) ? '' : html;

		// 1) style / script / yorum bloklarini tamamen sil
		out = stripBlocks(out, 'style');
		out = stripBlocks(out, 'script');
		out = stripBlocks(out, 'head');
		out = stripComments(out);
		out = ~/<meta[^>]*>/gi.replace(out, '');
		out = ~/<link[^>]*>/gi.replace(out, '');

		// 2) blok etiketlerini satir sonuna cevir
		out = ~/<\/(div|p|section|article|header|footer|li|tr|h1|h2|h3|h4|table|ul|form|button|label|span)>/gi.replace(out, '\n');
		out = ~/<br[ ]*[\/]?>/gi.replace(out, '\n');

		// 3) kalan tum etiketleri sil
		out = ~/<[^>]+>/g.replace(out, ' ');

		// 4) HTML entity'leri
		out = StringTools.replace(out, '&nbsp;', ' ');
		out = StringTools.replace(out, '&amp;', '&');
		out = StringTools.replace(out, '&lt;', '<');
		out = StringTools.replace(out, '&gt;', '>');
		out = StringTools.replace(out, '&quot;', '"');

		// 5) satirlari temizle
		var rawLines:Array<String> = out.split('\n');
		var clean:Array<String> = [];
		for (l in rawLines)
		{
			if(l == null) continue;
			var t:String = StringTools.replace(l, '\t', ' ');
			t = trimText(t);
			while(t.indexOf('  ') > -1) t = StringTools.replace(t, '  ', ' ');
			t = trimText(t);
			if(t.length == 0) continue;
			if(t.length > 150) continue; // CSS/JS artigi

			// stil/JS artigi satirlari
			if(t.indexOf('{') > -1 || t.indexOf('}') > -1) continue;
			if(t.indexOf('function(') > -1 || t.indexOf('document.') > -1) continue;
			if(t.indexOf('var(--') > -1 || t.indexOf('px') > -1 && t.indexOf(':') > -1 && t.indexOf(';') > -1) continue;
			if(t.startsWith('//') || t.startsWith('/*')) continue;

			t = sanitizeText(t);
			if(t.length == 0) continue;
			clean.push(t);
		}

		if(clean.length > 60) clean = clean.slice(0, 60);

		htmlPages = [];
		htmlTitles = [];

		if(clean.length < 3)
		{
			buildFallbackPages();
			return;
		}

		var perPage:Int = 12;
		var total:Int = clean.length;
		var pageCount:Int = Std.int(Math.ceil(total / perPage));
		if(pageCount < 1) pageCount = 1;
		if(pageCount > 5) pageCount = 5;

		var chunk:Int = Std.int(Math.ceil(total / pageCount));
		for (p in 0...pageCount)
		{
			var startIdx:Int = p * chunk;
			var endIdx:Int = startIdx + chunk;
			if(endIdx > total) endIdx = total;
			if(startIdx >= total) break;

			var pageLines:Array<String> = [];
			for (i in startIdx...endIdx) pageLines.push(clean[i]);

			htmlPages.push(pageLines.join('\n'));
			htmlTitles.push(Language.getPhrase('mio_web_page_n', 'SAYFA {1}/{2}', [p + 1, pageCount]));
		}

		// Web gorunumu acikken sayfa karti gercekten cizilsin
		if(htmlModeActive()) renderHtmlPages();
	}

	/** HTML okunamazsa oyun ici ozet metinleri gosterilir (bos ekran olmasin). */
	function buildFallbackPages():Void
	{
		htmlPages = [];
		htmlTitles = [];

		var fb:Array<String> = [];
		var uname:String = backend.UserSession.username;
		var loggedIn:Bool = backend.UserSession.isLoggedIn && uname != null && uname.length > 0;

		fb.push(Language.getPhrase('mio_web_profile_title', 'HESABIM'));
		if(loggedIn)
		{
			fb.push(Language.getPhrase('mio_web_user_line', 'Kullanici: {1}', [uname]));
			fb.push(Language.getPhrase('mio_web_points_line', 'Puan: {1}', [backend.UserSession.points]));
		}
		else
		{
			fb.push(Language.getPhrase('mio_web_no_account', 'Henuz bir hesaba giris yapmadin.'));
			fb.push(Language.getPhrase('mio_web_no_account2', 'Ana menude sag ustteki hesap yazisina bas -> GIRIS YAP.'));
		}

		fb.push('');
		fb.push(Language.getPhrase('mio_web_board_title', 'LIDERLIK TABLOSU'));
		if(board != null && board.length > 0)
		{
			var max:Int = board.length < 8 ? board.length : 8;
			for (i in 0...max)
			{
				var row:Dynamic = board[i];
				var nm:String = (row != null && row.username != null) ? Std.string(row.username) : '?';
				var pts:String = (row != null && row.points != null) ? Std.string(row.points) : '0';
				fb.push('   ' + (i + 1) + '. ' + nm + ' - ' + pts);
			}
		}
		else
		{
			fb.push('   ' + Language.getPhrase('mio_web_board_empty', 'Tabloda henuz kimse yok.'));
		}

		fb.push('');
		fb.push(Language.getPhrase('mio_web_html_offline', 'Web sayfasi su an alinamadi; ozet gosteriliyor.'));

		htmlPages.push(fb.join('\n'));
		htmlTitles.push(Language.getPhrase('mio_web_page_n', 'SAYFA {1}/{2}', [1, 1]));

		// Web gorunumu acikken sayfa karti gercekten cizilsin
		if(htmlModeActive()) renderHtmlPages();
	}

	/** Yazitipinde olmayan karakterleri (emoji vb.) atar; Turkce harfler korunur. */
	static function sanitizeText(v:String):String
	{
		if(v == null) return '';
		var buf:StringBuf = new StringBuf();
		for (i in 0...v.length)
		{
			var c:Int = v.charCodeAt(i);
			var keep:Bool = (c < 0x2000);
			if(!keep)
			{
				// tipografik isaretler
				if(c == 0x2013 || c == 0x2014 || c == 0x2026) keep = true;
				else if(c == 0x2018 || c == 0x2019 || c == 0x201C || c == 0x201D) keep = true;
			}
			if(keep) buf.add(String.fromCharCode(c));
		}
		return buf.toString();
	}

	/** Bas/son bosluklari temizler. */
	static function trimText(v:String):String
	{
		if(v == null) return '';
		var a:Int = 0;
		var b:Int = v.length;
		while(a < b && v.charCodeAt(a) <= 32) a++;
		while(b > a && v.charCodeAt(b - 1) <= 32) b--;
		return v.substring(a, b);
	}

	/** <tag ...> ... </tag> bloklarini (icleriyle birlikte) siler. */
	static function stripBlocks(src:String, tag:String):String
	{
		var out:String = src;
		var lower:String = out.toLowerCase();
		var openTag:String = '<' + tag;
		var closeTag:String = '</' + tag;

		var safety:Int = 0;
		while(safety++ < 40)
		{
			lower = out.toLowerCase();
			var a:Int = lower.indexOf(openTag);
			if(a < 0) break;

			var b:Int = lower.indexOf(closeTag);
			if(b < 0 || b < a)
			{
				out = out.substring(0, a) + out.substring(out.indexOf('>', a) + 1);
				continue;
			}
			var endB:Int = out.indexOf('>', b);
			if(endB < 0) endB = out.length - 1;
			out = out.substring(0, a) + out.substring(endB + 1);
		}
		return out;
	}

	/** HTML yorumlarini siler. */
	static function stripComments(src:String):String
	{
		var out:String = src;
		var safety:Int = 0;
		while(safety++ < 40)
		{
			var a:Int = out.indexOf('<!--');
			if(a < 0) break;
			var b:Int = out.indexOf('-->', a);
			if(b < 0) { out = out.substring(0, a); break; }
			out = out.substring(0, a) + out.substring(b + 3);
		}
		return out;
	}

	/** Web sayfasi gorunumu acik mi? */
	function htmlModeActive():Bool
	{
		return ClientPrefs.data.webPortalUrlBar && (htmlLoaded || htmlLoading);
	}

	/** Web sayfasini cizer (kartlar halinde). */
	function renderHtmlPages():Void
	{
		var active:Bool = htmlModeActive();

		if(urlBarBg != null) urlBarBg.visible = active;
		if(urlBarText != null)
		{
			urlBarText.visible = active;
			if(active)
			{
				var status:String = htmlLoading ? '  (yukleniyor...)' : '';
				urlBarText.text = htmlUrl + status;
			}
		}

		// Sekmeler ve icerik slotlari web modunda gizlenir
		for (t in tabBgs) t.visible = !active;
		for (t in tabTexts) t.visible = !active;
		for (slot in slots) if(active) slot.visible = false;
		if(panelBg != null) panelBg.visible = !active;
		if(statusText != null) statusText.visible = !active;
		if(claimBtnBg != null && active) claimBtnBg.visible = false;
		if(claimBtnText != null && active) claimBtnText.visible = false;

		var has:Bool = active && (htmlPages.length > 0);
		if(pageBgs.length > 0) pageBgs[0].visible = has;
		if(pageTexts.length > 0) pageTexts[0].visible = has;
		if(pageFooter != null) pageFooter.visible = has;

		if(has)
		{
			if(htmlLoading)
			{
				pageTexts[0].text = Language.getPhrase('mio_web_html_loading', 'Mio Web sayfasi indiriliyor...');
				if(pageFooter != null) pageFooter.text = htmlUrl;
			}
			else
			{
				if(htmlPage < 0) htmlPage = 0;
				if(htmlPage >= htmlPages.length) htmlPage = htmlPages.length - 1;
				pageTexts[0].text = htmlPages[htmlPage];
				if(pageFooter != null)
				{
					var title:String = (htmlPage < htmlTitles.length) ? htmlTitles[htmlPage] : '';
					pageFooter.text = title + Language.getPhrase('mio_web_html_hint', '   |   DOKUN / SOL-SAG: SONRAKI SAYFA   |   SIFIRLA: YENILE');
				}
			}
		}
	}

	/** Web gorunumunde sayfa degistir / yenile. */
	function htmlScrollPage(dir:Int):Void
	{
		if(dir == 0)
		{
			loadHtmlPage();
			return;
		}
		if(htmlPages.length == 0) return;
		var prev:Int = htmlPage;
		htmlPage = FlxMath.wrap(htmlPage + dir, 0, htmlPages.length - 1);
		if(prev != htmlPage) FlxG.sound.play(Paths.sound('scrollMenu'));

		// Ekrani yeniden kurmaya gerek yok: karti dogrudan tazele
		htmlRendered = true;
		renderHtmlPages();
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
		if(htmlModeActive()) renderHtmlPages();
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
				slot.setFormat(Paths.font("pixel-latin.ttf"), sz, col, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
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

	function closeWeb():Void
	{
		online = false;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		close();
	}

	override function close():Void
	{
		online = false;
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
		if(htmlLoaded && !htmlRendered)
		{
			htmlRendered = true;
			renderHtmlPages();
		}
		if(htmlLoading && pageTexts.length > 0 && pageTexts[0] != null && pageTexts[0].visible)
		{
			// indirme surerken alt yaziyi guncel tut
			if(pageFooter != null && !htmlLoaded) pageFooter.text = htmlUrl + '   (indiriliyor...)';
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
			var url:String = serverUrl();
			if(backend.UserSession.isLoggedIn && backend.UserSession.username != null && backend.UserSession.username.length > 0)
				url += '/?user=' + StringTools.urlEncode(backend.UserSession.username);
			CoolUtil.browserLoad(url);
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

		// Gercek web sayfasi modu: sayfa kartlarina dokununca ilerle
		if(webMode)
		{
			for (i in 0...pageBgs.length)
			{
				if(isTouched(pageBgs[i]) || isTouched(pageTexts[i]))
				{
					htmlScrollPage(1);
					return;
				}
			}

			if(controls.UI_LEFT_P || controls.UI_RIGHT_P) htmlScrollPage(1);
			if(controls.RESET) htmlScrollPage(0);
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
