package substates;

import flixel.FlxObject;
import backend.Matchmaking;
import backend.BotDuel;
import backend.ClientPrefs;
import backend.UserSession;

/**
 * ONLINE MENÜ  (v2 - yeniden yazıldı)
 * ------------------------------------------------------------------
 * SORUNLAR (kullanıcı ekran görüntüsüyle bildirdi):
 *   1) Sayı takımı, KATIL/ODA KUR butonları ve ipucu yazısı ÜST ÜSTE
 *      biniyordu: pad y=254..410, butonlar y=440, ama ipucu y=296 ve
 *      oda kodu y=200 AYNI alanda; ayrıca ipucu "ODA KUR" metnini
 *      içerdiği için butonların arkasında da okunuyordu.
 *   2) "0 tuşu bozuk": satır/kolon hesabı yanlıştı (i/3, i%3), 0 alt
 *      satırın ORTASINA değil başına düşüyordu.
 *   3) Zorluk seçince hiçbir şey olmuyordu: ekran sadece rengi
 *      değiştiriyor, maça girmiyordu.
 *
 * YENİ AKIŞ (tek net yol):
 *   [ANA] BOTA KARŞI OYNA | ARKADAŞLAR
 *   [BOT] 4 zorluk -> sec -> SARKI SEC -> oyun (bot rakip)
 *   [ARKADAŞ] ODA KUR / KOD GİR -> LOBİ -> iki taraf hazır -> KURULUM
 *   [KURULUM] sarki sec + zorluk + [GAMEPLAY CHANGERS] -> HAZIRIM
 *   [MAÇ] skorlar
 *
 * Her ekranın kendi Y düzeni var; hiçbir öğe başka ekranla paylaşmıyor.
 * ------------------------------------------------------------------
 */
class OnlineMenuSubState extends MusicBeatSubstate
{
	static inline var CYAN:Int = 0xFF66E0FF;
	static inline var GOLD:Int = 0xFFFFD34D;
	static inline var DIM:Int = 0xFF9A90B8;
	static inline var OK:Int = 0xFF8CFF8C;
	static inline var BAD:Int = 0xFFFF7A7A;
	static inline var PANEL:Int = 0xFF140E22;

	// 0=ana 1=bot 2=arkadas 3=lobi 4=kurulum 5=mac
	var screen:Int = 0;

	var bg:FlxSprite;
	var title:FlxText;
	var sub:FlxText;
	var backTxt:FlxText;

	// Ana ekran
	var botCard:FlxSprite; var botTxt:FlxText; var botSub:FlxText;
	var friendCard:FlxSprite; var friendTxt:FlxText; var friendSub:FlxText;

	// Bot ekranı
	var diffCards:Array<FlxSprite> = [];
	var diffTxts:Array<FlxText> = [];
	var diffNote:FlxText;

	// Arkadaş ekranı
	var codePrompt:FlxText;
	var typedCode:String = '';
	var padCards:Array<FlxSprite> = [];
	var padTxts:Array<FlxText> = [];
	var createBtn:FlxSprite; var createTxt:FlxText;
	var joinBtn:FlxSprite; var joinTxt:FlxText;
	var delBtn:FlxSprite; var delTxt:FlxText;
	var statusTxt:FlxText;

	// Lobi
	var lobbyCode:FlxText;
	var lobbyInfo:FlxText;
	var lobbyHint:FlxText;

	// Kurulum
	var setSong:FlxText;
	var setDiff:FlxText;
	// Karakter secimi: biri BF biri RAKIP olacak (birbirine karsi)
	var setChar:FlxText;
	var VS_CHARS:Array<String> = [];
	var charIdx:Int = 0;
	var readyBtn:FlxSprite; var readyTxt:FlxText;
	var gcBtn:FlxSprite; var gcTxt:FlxText;

	var songNames:Array<String> = [];
	var songIdx:Int = 0;
	var diffIdx:Int = 0;
	var diffs:Array<String> = [];

	var lock:Float = 0;
	var pollTimer:Float = 0;

	public function new()
	{
		super();
		controls.isInSubstate = true;

		// Mobilde B tusu = geri. Ekranin altindaki <- GERI DON de calisir.
		addTouchPad('NONE', 'B');

		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.90;
		bg.scrollFactor.set();
		add(bg);

		// Panel: içeriği menü yazılarından ayırır (okunurluk)
		var panel:FlxSprite = new FlxSprite(210, 26).makeGraphic(860, 660, PANEL);
		panel.alpha = 0.93;
		panel.scrollFactor.set();
		add(panel);
		var edge:FlxSprite = new FlxSprite(210, 26).makeGraphic(860, 4, 0xFF66E0FF);
		edge.scrollFactor.set();
		add(edge);

		title = new FlxText(210, 44, 860, 'ONLINE', 46);
		title.setFormat(Paths.font('vcr-tr.ttf'), 46, CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 3;
		title.scrollFactor.set();
		add(title);

		sub = new FlxText(210, 100, 860, '', 20);
		sub.setFormat(Paths.font('vcr-tr.ttf'), 20, DIM, CENTER);
		sub.scrollFactor.set();
		add(sub);

		backTxt = new FlxText(210, 646, 860, '<- GERİ DÖN', 24);
		backTxt.setFormat(Paths.font('vcr-tr.ttf'), 24, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		backTxt.borderSize = 2;
		backTxt.scrollFactor.set();
		add(backTxt);

		buildMain();
		buildBot();
		buildFriend();
		buildLobby();
		buildSetup();

		showScreen(0);
	}

	// ===============================================================
	// YARDIMCILAR
	// ===============================================================
	/** Kenarlıklı kart çizer ve KENARLIĞI döndürür (iç dolgu ayrı eklenir). */
	function card(x:Float, y:Float, w:Float, h:Float):FlxSprite
	{
		var b:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(w), Std.int(h), GOLD);
		b.scrollFactor.set();
		add(b);
		var inner:FlxSprite = new FlxSprite(x + 4, y + 4).makeGraphic(Std.int(w - 8), Std.int(h - 8), 0xFF1B1230);
		inner.scrollFactor.set();
		inner.visible = b.visible;   // kartla birlikte gizlenir
		add(inner);
		hides.push({outer: b, inner: inner});
		return b;
	}

	/** Gizlenmesi gereken kart çiftleri (dış + iç sprite). */
	var hides:Array<{outer:FlxSprite, inner:FlxSprite}> = [];

	function txt(x:Float, y:Float, w:Float, s:String, size:Int, color:Int):FlxText
	{
		var t:FlxText = new FlxText(x, y, w, s, size);
		t.setFormat(Paths.font('vcr-tr.ttf'), size, color, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		t.borderSize = 2;
		t.scrollFactor.set();
		add(t);
		return t;
	}

	// ===============================================================
	// EKRANLAR
	// ===============================================================
	function buildMain():Void
	{
		var w:Float = 560;
		var h:Float = 150;
		var x:Float = 210 + (860 - w) / 2;

		botCard = card(x, 190, w, h);
		botTxt = txt(x, 226, w, 'BOTA KARŞI OYNA', 34, GOLD);
		botSub = txt(x, 282, w, 'Kolay / İyi / Zor / İmkansız', 18, DIM);

		friendCard = card(x, 380, w, h);
		friendTxt = txt(x, 416, w, 'ARKADAŞLAR', 34, CYAN);
		friendSub = txt(x, 472, w, 'Oda kur veya koda katıl', 18, DIM);
	}

	function buildBot():Void
	{
		diffs = BotDuel.difficulties();
		var w:Float = 186;
		var h:Float = 96;
		var gap:Float = 14;
		var total:Float = diffs.length * w + (diffs.length - 1) * gap;
		var x0:Float = 210 + (860 - total) / 2;
		var y:Float = 200;

		for(i in 0...diffs.length)
		{
			var x:Float = x0 + i * (w + gap);
			diffCards.push(card(x, y, w, h));
			diffTxts.push(txt(x, y + 22, w, BotDuel.label(diffs[i]), 24, GOLD));
		}
		diffNote = txt(210, 330, 860, '', 19, DIM);
	}

	function buildFriend():Void
	{
		// 1) Kod göstergesi
		codePrompt = txt(210, 150, 860, '', 46, GOLD);
		codePrompt.size = 46;

		// 2) Sayı takımı: 1-9 üstte (3x3), 0 ALT SATIRIN ORTASINDA
		var kw:Float = 92;
		var kh:Float = 64;
		var kg:Float = 12;
		var padW:Float = 3 * kw + 2 * kg;
		var px0:Float = 210 + (860 - padW) / 2;
		var py0:Float = 214;

		for(n in 0...9) // 1..9
		{
			var row:Int = Std.int(n / 3);
			var col:Int = n % 3;
			var cx:Float = px0 + col * (kw + kg);
			var cy:Float = py0 + row * (kh + kg);
			padCards.push(card(cx, cy, kw, kh));
			padTxts.push(txt(cx, cy + 16, kw, Std.string(n + 1), 28, CYAN));
		}
		// 0 -> alt satır, ORTA sütun
		var zx:Float = px0 + (kw + kg);
		var zy:Float = py0 + 3 * (kh + kg);
		padCards.push(card(zx, zy, kw, kh));
		padTxts.push(txt(zx, zy + 16, kw, '0', 28, CYAN));

		// 3) SİL butonu (0'ın solunda)
		delBtn = card(px0, zy, kw, kh);
		delTxt = txt(px0, zy + 18, kw, 'SİL', 22, BAD);

		// 4) ODA KUR / KATIL (en altta, ayrı satır)
		var bw:Float = 300;
		var bg2:Float = 20;
		var bx0:Float = 210 + (860 - (bw * 2 + bg2)) / 2;
		createBtn = card(bx0, 530, bw, 74);
		createTxt = txt(bx0, 552, bw, 'ODA KUR', 26, GOLD);
		joinBtn = card(bx0 + bw + bg2, 530, bw, 74);
		joinTxt = txt(bx0 + bw + bg2, 552, bw, 'KATIL', 26, CYAN);

		// 5) Durum (en üstte, kodu gösteren satırın üstünde)
		statusTxt = txt(210, 150, 860, '', 19, CYAN);
		codePrompt.y = 182;
	}

	function buildLobby():Void
	{
		lobbyCode = txt(210, 190, 860, '', 68, GOLD);
		lobbyInfo = txt(210, 300, 860, '', 22, CYAN);
		lobbyHint = txt(210, 356, 860, 'Arkadaşın kodu girip katılınca maç başlar', 19, DIM);
	}

	function buildSetup():Void
	{
		setSong = txt(210, 168, 860, '', 28, FlxColor.WHITE);
		setDiff = txt(210, 212, 860, '', 24, CYAN);
		setChar = txt(210, 252, 860, '', 24, 0xFFFF9CE0);
		txt(210, 292, 860, 'DOKUN ile değiştir', 16, DIM);

		// VS icin uygun karakterler (bf ve rakip karakterleri)
		VS_CHARS = ['bf', 'dad', 'pico', 'spooky', 'monster', 'senpai', 'spirit',
			'tankman', 'nene', 'darnell', 'mom', 'parents-christmas', 'monster-christmas'];

		var bw:Float = 300;
		var bg2:Float = 20;
		var bx0:Float = 210 + (860 - (bw * 2 + bg2)) / 2;
		gcBtn = card(bx0, 340, bw, 74);
		gcTxt = txt(bx0, 362, bw, 'GAMEPLAY CHANGERS', 20, GOLD);
		readyBtn = card(bx0 + bw + bg2, 340, bw, 74);
		readyTxt = txt(bx0 + bw + bg2, 362, bw, 'HAZIRIM', 26, OK);
	}

	// ===============================================================
	// GÖRÜNÜRLÜK
	// ===============================================================
	function allHidden():Void
	{
		for(h in hides)
		{
			h.outer.visible = false;
			h.inner.visible = false;
		}
		var texts:Array<FlxText> = [botTxt, botSub, friendTxt, friendSub, diffNote,
			codePrompt, statusTxt, lobbyCode, lobbyInfo, lobbyHint,
			setSong, setDiff, setChar, gcTxt, readyTxt, delTxt];
		for(t in texts) if(t != null) t.visible = false;
		for(t in diffTxts) t.visible = false;
		for(t in padTxts) t.visible = false;
	}

	/** Kart + iç dolgusunu birlikte gösterir. */
	function showCard(outer:FlxSprite):Void
	{
		if(outer == null) return;
		outer.visible = true;
		for(h in hides) if(h.outer == outer) h.inner.visible = true;
	}

	function showScreen(s:Int):Void
	{
		screen = s;
		allHidden();

		if(s == 0)
		{
			sub.text = 'BOTA KARŞI OYNA  •  ARKADAŞLARLA KAPIŞ';
			showCard(botCard); botTxt.visible = true; botSub.visible = true;
			showCard(friendCard); friendTxt.visible = true; friendSub.visible = true;
		}
		else if(s == 1)
		{
			sub.text = 'BOT ZORLUĞU SEÇ';
			var cur:String = BotDuel.difficulty;
			for(i in 0...diffCards.length)
			{
				showCard(diffCards[i]);
				diffTxts[i].visible = true;
				var on:Bool = (diffs[i] == cur);
				diffCards[i].color = on ? OK : GOLD;
				diffTxts[i].color = on ? FlxColor.WHITE : GOLD;
			}
			diffNote.visible = true;
			diffNote.text = 'Seçtikten sonra şarkı seçip maça girersin';
		}
		else if(s == 2)
		{
			sub.text = 'ODA KUR  veya  6 HANELİ KODU GİR';
			codePrompt.visible = true;
			statusTxt.visible = true;
			for(i in 0...padCards.length) { showCard(padCards[i]); padTxts[i].visible = true; }
			showCard(delBtn); delTxt.visible = true;
			showCard(createBtn); createTxt.visible = true;
			showCard(joinBtn); joinTxt.visible = true;
			refreshCode();
		}
		else if(s == 3)
		{
			sub.text = 'ODA HAZIR';
			lobbyCode.visible = true;
			lobbyInfo.visible = true;
			lobbyHint.visible = true;
		}
		else if(s == 4)
		{
			sub.text = 'MAÇ KURULUMU';
			setSong.visible = true;
			setDiff.visible = true;
			setChar.visible = true;
			showCard(gcBtn); gcTxt.visible = true;
			showCard(readyBtn); readyTxt.visible = true;
			refreshSetup();
		}

		// Geri butonu: maç ekranında yok
		backTxt.visible = (s != 5);
		backTxt.text = (s == 0) ? '<- GERİ DÖN' : (s == 4 ? '<- LOBİ' : '<- GERİ');
	}

	// ===============================================================
	// İÇERİK TAZELEME
	// ===============================================================
	function refreshCode():Void
	{
		var shown:String = typedCode;
		while(shown.length < 6) shown += '-';
		codePrompt.text = shown.split('').join('  ');
	}

	function loadSongList():Void
	{
		songNames = [];
		try
		{
			backend.WeekData.reloadWeekFiles(false);
			for(wi in 0...backend.WeekData.weeksList.length)
			{
				var w = backend.WeekData.weeksLoaded.get(backend.WeekData.weeksList[wi]);
				if(w == null || w.songs == null) continue;
				for(s in w.songs)
				{
					if(s == null || s[0] == null) continue;
					songNames.push(Std.string(s[0]));
				}
			}
		}
		catch(e:Dynamic) {}
		if(songNames.length == 0) songNames = ['Bopeebo'];
		if(songIdx >= songNames.length) songIdx = 0;
	}

	function refreshSetup():Void
	{
		if(songNames.length == 0) loadSongList();
		setSong.text = 'ŞARKI:  ' + songNames[songIdx];
		// Zorluk: Easy / Normal / Hard
		var dl:Array<String> = backend.Difficulty.defaultList;
		if(dl == null || dl.length == 0) dl = ['Normal'];
		if(diffIdx >= dl.length) diffIdx = 0;
		setDiff.text = 'ZORLUK:  ' + dl[diffIdx];

		// Karakter: sen BF'sin, karsi taraf secili karakter olacak
		if(charIdx >= VS_CHARS.length) charIdx = 0;
		setChar.text = 'KARAKTERİN: bf     vs     RAKİP: ' + VS_CHARS[charIdx];

		// KONUK: host'un sectigi sarkiyi/zorlugu gorur, degistiremez.
		// "Bekleniyor" gostergesi sart; yoksa ekran donuk sanilir.
		if(Matchmaking.roomCode != null && !Matchmaking.isHost)
		{
			if(Matchmaking.song != null)
			{
				setSong.text = 'ŞARKI:  ' + Matchmaking.song + '   (host seçti)';
				setDiff.text = 'ZORLUK:  ' + backend.Difficulty.getString(Matchmaking.diff, true);
			}
			else
			{
				setSong.text = 'ŞARKI:  host bekleniyor...';
				setDiff.text = 'ZORLUK:  host bekleniyor...';
			}
		}
	}

	// ===============================================================
	// GÜNCELLEME
	// ===============================================================
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(lock > 0) lock -= elapsed;

		// ---- durum satırı (arkadaş ekranı) ----
		if(screen == 2 && statusTxt != null && statusTxt.visible)
		{
			var msg:String = '';
			var col:Int = CYAN;
			if(Matchmaking.busy) msg = 'BEKLENİYOR...';
			else if(Matchmaking.status != null && Matchmaking.status.length > 0) { msg = Matchmaking.status; col = BAD; }
			statusTxt.text = msg;
			statusTxt.color = col;
		}

		// ---- lobi: rakip gelince kuruluma geç ----
		if(screen == 3)
		{
			lobbyCode.text = (Matchmaking.roomCode != null) ? Matchmaking.roomCode : '------';

			// RAKIP KONTROLU: bu satirlar YOKTU. Host sunucuya hic sormuyordu,
			// bu yuzden rakip katilsa bile "rakip bekleniyor" da kaliyordu.
			pollTimer += elapsed;
			if(pollTimer >= 1.0)
			{
				pollTimer = 0;
				Matchmaking.poll(true);
			}

			if(Matchmaking.ready)
			{
				lobbyInfo.text = 'RAKİP GELDİ: ' + (Matchmaking.guestName != null ? Matchmaking.guestName : '?');
				lobbyInfo.color = OK;
				if(lock <= 0)
				{
					showScreen(4);
					lock = 0.3;
				}
			}
			else if(Matchmaking.busy)
			{
				lobbyInfo.text = 'RAKİP BEKLENİYOR...';
				lobbyInfo.color = CYAN;
			}
			else
			{
				// Hata varsa goster (sessizce beklemek teshis edilemez)
				var err:String = (Matchmaking.status != null && Matchmaking.status.length > 0)
					? Matchmaking.status : 'RAKİP BEKLENİYOR...';
				lobbyInfo.text = err;
				lobbyInfo.color = (Matchmaking.status != null && Matchmaking.status.length > 0) ? BAD : CYAN;
			}
			// Odadan düşersek geri dön
			if(Matchmaking.roomCode == null)
			{
				showScreen(2);
				lock = 0.3;
			}
		}

		// ---- oda kurulunca / katılınca lobiye geç ----
		if(screen == 2 && Matchmaking.roomCode != null && lock <= 0)
		{
			showScreen(3);
			lock = 0.3;
			return;
		}

		// ---- GERİ ----
		var backBtn:Bool = controls.BACK || (touchPad != null && touchPad.buttonB != null && touchPad.buttonB.justPressed);
		if(backBtn || touched(backTxt))
		{
			if(lock > 0) return;
			if(screen == 4)
			{
				showScreen(3);
				lock = 0.25;
				return;
			}
			if(screen == 3 || screen == 2)
			{
				if(Matchmaking.roomCode != null) Matchmaking.leave();
				showScreen(0);
				lock = 0.25;
				return;
			}
			if(screen == 1)
			{
				showScreen(0);
				lock = 0.25;
				return;
			}
			if(Matchmaking.roomCode != null) Matchmaking.leave();
			close();
			return;
		}

		if(lock > 0) return;

		if(screen == 0)
		{
			if(touched(botCard) || touched(botTxt))
			{
				sound('scrollMenu');
				showScreen(1);
				lock = 0.2;
			}
			else if(touched(friendCard) || touched(friendTxt))
			{
				sound('scrollMenu');
				showScreen(2);
				lock = 0.2;
			}
		}
		else if(screen == 1)
		{
			// ZORLUK SEÇ -> doğruca şarkı seçimine git
			for(i in 0...diffCards.length)
			{
				if(touched(diffCards[i]) || touched(diffTxts[i]))
				{
					BotDuel.configure(diffs[i]);
					BotDuel.resetSession();
					BotDuel.active = true;
					sound('confirmMenu');
					goBotSongSelect();
					return;
				}
			}
		}
		else if(screen == 2)
		{
			for(i in 0...padCards.length)
			{
				if(touched(padCards[i]))
				{
					if(typedCode.length < 6) typedCode += (i < 9) ? Std.string(i + 1) : '0';
					sound('scrollMenu');
					refreshCode();
					lock = 0.05;
					return;
				}
			}
			if(touched(delBtn) || touched(delTxt))
			{
				if(typedCode.length > 0) typedCode = typedCode.substring(0, typedCode.length - 1);
				sound('scrollMenu');
				refreshCode();
				lock = 0.05;
				return;
			}
			if(touched(createBtn) || touched(createTxt))
			{
				if(Matchmaking.roomCode == null)
				{
					sound('confirmMenu');
					Matchmaking.createRoom();
					lock = 0.5;
				}
				return;
			}
			if(touched(joinBtn) || touched(joinTxt))
			{
				if(Matchmaking.roomCode == null)
				{
					if(typedCode.length != 6) Matchmaking.status = '6 hane gir (şu an ' + typedCode.length + ')';
					else
					{
						sound('confirmMenu');
						Matchmaking.joinRoom(typedCode);
						lock = 0.5;
					}
				}
				return;
			}
		}
		else if(screen == 4)
		{
			// Arkadas macinda: sarki/zorluk senkronu + iki taraf hazir kontrolu
			if(Matchmaking.roomCode != null)
			{
				pollTimer += elapsed;
				if(pollTimer >= 1.0)
				{
					pollTimer = 0;
					Matchmaking.poll(true);
				}

				// Konuk, host'un sectigi sarkiyi gorur (secMEZ)
				if(!Matchmaking.isHost && Matchmaking.song != null)
				{
					setSong.text = 'ŞARKI:  ' + Matchmaking.song;
					setDiff.text = 'ZORLUK:  ' + backend.Difficulty.getString(Matchmaking.diff, true);
				}

				// Ikisi de hazir -> mac basla
				if(Matchmaking.bothReady && Matchmaking.startAt > 0 && lock <= 0)
				{
					lock = 99;
					startMatchSynced();
					return;
				}
			}

			var dl:Array<String> = backend.Difficulty.defaultList;
			if(dl == null || dl.length == 0) dl = ['Normal'];

			// AYARLARI SADECE ODAYI KURAN YAPAR.
			// Kullanici: "ayarlari sadece odayi kuran ayarlayabilsin".
			// Konukta sarki/zorluk satirlari DOKUNULAMAZ (sunucu zaten
			// konugun song/diff gonderimini yok sayiyor; bu ikinci kat).
			var canEdit:Bool = (Matchmaking.roomCode == null) || Matchmaking.isHost;

			if(canEdit && touched(setSong))
			{
				sound('scrollMenu');
				songIdx = (songIdx + 1) % Std.int(Math.max(1, songNames.length));
				refreshSetup();
				lock = 0.06;
			}
			else if(canEdit && touched(setDiff))
			{
				sound('scrollMenu');
				diffIdx = (diffIdx + 1) % Std.int(Math.max(1, dl.length));
				refreshSetup();
				lock = 0.06;
			}
			else if(touched(setChar))
			{
				sound('scrollMenu');
				charIdx = (charIdx + 1) % Std.int(Math.max(1, VS_CHARS.length));
				refreshSetup();
				lock = 0.06;
			}
			else if(touched(gcBtn) || touched(gcTxt))
			{
				sound('scrollMenu');
				openSubState(new options.GameplayChangersSubstate());
				lock = 0.3;
			}
			else if(touched(readyBtn) || touched(readyTxt))
			{
				sound('confirmMenu');
				if(Matchmaking.roomCode != null)
				{
					// ARKADAS MACI: host sarki/zorlugu sunucuya yazar, sonra
					// iki taraf da hazir isareti gonderir. Ikisi hazir olunca
					// sunucu start_at verir -> AYNI sarki oynanir.
					var myOpp:String = VS_CHARS[charIdx];
					// ONLINE'da bu karakter SENIN avatarın; karsi cihaz onu
					// SOL tarafta gorur. Bu yuzden yerel BotDuel'e YAZILMAZ
					// (yazilirsa kendi karakterin rakibe atanir).
					if(Matchmaking.isHost)
						Matchmaking.sendConfig(songNames[songIdx], diffIdx, myOpp);
					else
						Matchmaking.sendConfig('', 0, myOpp);   // konuk sadece karakterini bildirir
					Matchmaking.sendReady(true);
					readyTxt.text = 'BEKLENİYOR...';
					lock = 0.5;
				}
				else
				{
					BotDuel.configure(BotDuel.difficulty);
					startMatch(songNames[songIdx], diffIdx);
				}
			}
		}
	}

	// ===============================================================
	// MAÇ BAŞLATMA
	// ===============================================================
	/** Bot maçı: seçilen şarkı + zorluk ile oyunu başlatır. */
	function goBotSongSelect():Void
	{
		BotDuel.active = true;
		// Freeplay'i BOT MODUNDA ac: sarki secimi orada yapiliyor,
		// secince PlayState bot rakip aktifken basliyor.
		states.FreeplayState.botMatchPending = true;
		MusicBeatState.switchState(new states.FreeplayState());
	}

	/**
	 * ARKADAS MACI: sunucudan gelen ORTAK sarki/zorluk ile baslar.
	 * Boylece iki cihaz da ayni sarkiyi, ayni zorlukta oynar.
	 */
	function startMatchSynced():Void
	{
		var songName:String = Matchmaking.song;
		if(songName == null || songName.length == 0)
		{
			Matchmaking.status = 'Sarki bilgisi gelmedi';
			return;
		}
		startMatch(songName, Matchmaking.diff);
	}

	/** Kurulum ekranından maçı başlatır (bot veya arkadaş). */
	function startMatch(songName:String, diff:Int):Void
	{
		var songLower:String = Paths.formatToSongPath(songName);
		try
		{
			backend.Song.loadFromJson(backend.Highscore.formatSong(songLower, diff), songLower);
		}
		catch(e:Dynamic)
		{
			Matchmaking.status = 'Şarkı yüklenemedi: ' + songLower;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}

		states.PlayState.isStoryMode = false;
		states.PlayState.storyDifficulty = diff;
		BotDuel.resetSession();
		if(Matchmaking.roomCode == null) BotDuel.active = true;
		else BotDuel.active = false;

		close();
		states.LoadingState.loadAndSwitchState(new states.PlayState());
	}

	// ===============================================================
	function sound(s:String):Void
	{
		try { FlxG.sound.play(Paths.sound(s)); } catch(e:Dynamic) {}
	}

	/**
	 * Dokunma/fare tespiti. Projedeki TouchUtil kullanilir: mobilde de
	 * calisir (FlxG.touches.justStarted() gibi uydurma API'ler YOK).
	 */
	function touched(o:FlxObject):Bool
	{
		if(o == null || !o.visible) return false;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(o)) return true;
		if(TouchUtil.justPressed && TouchUtil.overlapsComplex(o)) return true;
		return false;
	}
}
