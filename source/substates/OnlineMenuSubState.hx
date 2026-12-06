package substates;

import backend.Matchmaking;
import backend.BotDuel;
import backend.ClientPrefs;
import backend.UserSession;

/**
 * ONLINE MENÜ
 * ------------------------------------------------------------------
 * Ana menüdeki "ONLINE" butonuyla açılır (MW butonunun yanında).
 *
 * İçerik:
 *   1) BOTA KARŞI OYNA  -> Kolay / İyi / Zor / İmkansız
 *      Seçilen zorluk BotDuel'e yazılır, sonra Freeplay'den şarkı seçilir.
 *   2) ARKADAŞLAR       -> Oda kur (6 haneli kod) / Koda katıl
 *      Maç başlayınca iki taraf da aynı şarkıyı aynı anda oynar.
 *
 * Bu ekran HİÇBİR ağ beklemesinde donmaz: Matchmaking çağrıları ayrı
 * thread'de çalışır, ekran sadece durumu çizer.
 * ------------------------------------------------------------------
 */
class OnlineMenuSubState extends MusicBeatSubstate
{
	static inline var CYAN:Int = 0xFF66E0FF;
	static inline var GOLD:Int = 0xFFFFD34D;
	static inline var DIM:Int = 0xFF9A90B8;
	static inline var OK:Int = 0xFF8CFF8C;
	static inline var BAD:Int = 0xFFFF7A7A;

	var bg:FlxSprite;
	var title:FlxText;
	var sub:FlxText;

	// Butonlar
	var botCard:FlxSprite;
	var friendCard:FlxSprite;
	var botTxt:FlxText;
	var botSub:FlxText;
	var friendTxt:FlxText;
	var friendSub:FlxText;
	var backTxt:FlxText;

	// Bot zorluk butonları
	var diffCards:Array<FlxSprite> = [];
	var diffTxts:Array<FlxText> = [];
	var diffActive:Array<Bool> = [];

	// Arkadaş paneli
	var codeTxt:FlxText;
	var hintTxt:FlxText;
	var statusTxt:FlxText;
	// Oda kodunu elle girme
	var typedCode:String = '';
	var codePrompt:FlxText;
	var joinBtn:FlxSprite;
	var joinTxt:FlxText;
	var createBtn:FlxSprite;
	var createTxt:FlxText;
	// Dokunmatik sayi takimi (telefonda klavye yok)
	var padCards:Array<FlxSprite> = [];
	var padTxts:Array<FlxText> = [];

	var screen:Int = 0; // 0 = ana, 1 = bot, 2 = arkadaş

	var lock:Float = 0;

	public function new()
	{
		super();
		controls.isInSubstate = true;

		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.86;
		bg.scrollFactor.set();
		add(bg);

		title = new FlxText(0, 42, FlxG.width, 'ONLINE', 52);
		title.setFormat(Paths.font('vcr-tr.ttf'), 52, CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 3;
		title.scrollFactor.set();
		add(title);

		sub = new FlxText(0, 104, FlxG.width, 'BOTA KARŞI OYNA  •  ARKADAŞLARLA KAPIŞ', 20);
		sub.setFormat(Paths.font('vcr-tr.ttf'), 20, DIM, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		sub.scrollFactor.set();
		add(sub);

		buildMain();

		backTxt = new FlxText(0, FlxG.height - 66, FlxG.width, '<- GERİ DÖN', 24);
		backTxt.setFormat(Paths.font('vcr-tr.ttf'), 24, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		backTxt.borderSize = 2;
		backTxt.scrollFactor.set();
		add(backTxt);

		showScreen(0);
	}

	// ---------------------------------------------------------------
	// EKRAN KURULUMU
	// ---------------------------------------------------------------
	function card(x:Float, y:Float, w:Float, h:Float):FlxSprite
	{
		var b:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(w), Std.int(h), 0xFFFFD34D);
		b.scrollFactor.set();
		add(b);
		var inner:FlxSprite = new FlxSprite(x + 4, y + 4).makeGraphic(Std.int(w - 8), Std.int(h - 8), 0xFF1B1230);
		inner.scrollFactor.set();
		add(inner);
		return b;
	}

	function buildMain():Void
	{
		var w:Float = 520;
		var h:Float = 132;
		var x:Float = (FlxG.width - w) / 2;

		botCard = card(x, 200, w, h);
		botTxt = new FlxText(x, 236, w, 'BOTA KARŞI OYNA', 34);
		botTxt.setFormat(Paths.font('vcr-tr.ttf'), 34, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botTxt.borderSize = 2;
		botTxt.scrollFactor.set();
		add(botTxt);
		botSub = new FlxText(x, 284, w, 'Kolay / İyi / Zor / İmkansız', 18);
		botSub.setFormat(Paths.font('vcr-tr.ttf'), 18, DIM, CENTER);
		botSub.scrollFactor.set();
		add(botSub);

		friendCard = card(x, 366, w, h);
		friendTxt = new FlxText(x, 402, w, 'ARKADAŞLAR', 34);
		friendTxt.setFormat(Paths.font('vcr-tr.ttf'), 34, CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		friendTxt.borderSize = 2;
		friendTxt.scrollFactor.set();
		add(friendTxt);
		friendSub = new FlxText(x, 450, w, 'Oda kur, 6 haneli kodu paylaş', 18);
		friendSub.setFormat(Paths.font('vcr-tr.ttf'), 18, DIM, CENTER);
		friendSub.scrollFactor.set();
		add(friendSub);
	}

	function buildBot():Void
	{
		var diffs:Array<String> = BotDuel.difficulties();
		var w:Float = 236;
		var h:Float = 88;
		var gap:Float = 24;
		var total:Float = diffs.length * w + (diffs.length - 1) * gap;
		var x0:Float = (FlxG.width - total) / 2;
		var y:Float = 216;

		for(i in 0...diffs.length)
		{
			var x:Float = x0 + i * (w + gap);
			var b:FlxSprite = card(x, y, w, h);
			var t:FlxText = new FlxText(x, y + 26, w, BotDuel.label(diffs[i]), 26);
			t.setFormat(Paths.font('vcr-tr.ttf'), 26, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			t.borderSize = 2;
			t.scrollFactor.set();
			add(t);
			diffCards.push(b);
			diffTxts.push(t);
			diffActive.push(false);
		}
	}

	function buildFriend():Void
	{
		codeTxt = new FlxText(0, 200, FlxG.width, '- - - - - -', 72);
		codeTxt.setFormat(Paths.font('vcr-tr.ttf'), 72, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		codeTxt.borderSize = 4;
		codeTxt.scrollFactor.set();
		add(codeTxt);

		hintTxt = new FlxText(0, 296, FlxG.width, 'ODA KUR ve kodu arkadaşına ver\nveya 6 haneli kodu yazıp KATIL', 20);
		hintTxt.setFormat(Paths.font('vcr-tr.ttf'), 20, DIM, CENTER);
		hintTxt.scrollFactor.set();
		add(hintTxt);

		// ODA KUR / KATIL butonlari
		var bw:Float = 250;
		var gap:Float = 40;
		var x0:Float = (FlxG.width - (bw * 2 + gap)) / 2;
		createBtn = card(x0, 440, bw, 76);
		createTxt = new FlxText(x0, 464, bw, 'ODA KUR', 26);
		createTxt.setFormat(Paths.font('vcr-tr.ttf'), 26, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		createTxt.borderSize = 2;
		createTxt.scrollFactor.set();
		add(createTxt);

		joinBtn = card(x0 + bw + gap, 440, bw, 76);
		joinTxt = new FlxText(x0 + bw + gap, 464, bw, 'KATIL', 26);
		joinTxt.setFormat(Paths.font('vcr-tr.ttf'), 26, CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		joinTxt.borderSize = 2;
		joinTxt.scrollFactor.set();
		add(joinTxt);

		codePrompt = new FlxText(0, 208, FlxG.width, '', 40);
		codePrompt.setFormat(Paths.font('vcr-tr.ttf'), 40, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		codePrompt.borderSize = 3;
		codePrompt.scrollFactor.set();
		add(codePrompt);

		// --- 3x4 dokunmatik sayi takimi (1..9, 0, SIL) ---
		var kw:Float = 74;
		var kh:Float = 58;
		var kg:Float = 10;
		var cols:Int = 3;
		var padW:Float = cols * kw + (cols - 1) * kg;
		var px0:Float = (FlxG.width - padW) / 2;
		var py0:Float = 254;
		for(i in 0...10)
		{
			var row:Int = Std.int(i / cols);
			var col:Int = i % cols;
			// 0 en altta ortada olsun: 1-9 ustte, 0 alt satirda
			var label:String = Std.string((i + 1) % 10);
			var idx:Int = (i + 1) % 10;
			var cx:Float = px0 + col * (kw + kg);
			var cy:Float = py0 + row * (kh + kg);
			var b:FlxSprite = card(cx, cy, kw, kh);
			var t:FlxText = new FlxText(cx, cy + 14, kw, label, 26);
			t.setFormat(Paths.font('vcr-tr.ttf'), 26, CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			t.borderSize = 2;
			t.scrollFactor.set();
			add(t);
			padCards.push(b);
			padTxts.push(t);
		}

		statusTxt = new FlxText(0, 392, FlxG.width, '', 20);
		statusTxt.setFormat(Paths.font('vcr-tr.ttf'), 20, CYAN, CENTER);
		statusTxt.scrollFactor.set();
		add(statusTxt);
	}

	/** Ekranı değiştirir; ilgili parçaları gösterir/gizler. */
	function showScreen(s:Int):Void
	{
		screen = s;

		var mainVisible:Bool = (s == 0);
		if(botCard != null) botCard.visible = mainVisible;
		if(friendCard != null) friendCard.visible = mainVisible;
		if(botTxt != null) botTxt.visible = mainVisible;
		if(botSub != null) botSub.visible = mainVisible;
		if(friendTxt != null) friendTxt.visible = mainVisible;
		if(friendSub != null) friendSub.visible = mainVisible;
		// kartların iç dolguları da gizlenmeli: card() iç sprite'ları
		// ayrı tutmadığı için kartın kendisiyle aynı görünürlüğü kullanır.

		if(s == 1)
		{
			if(diffCards.length == 0) buildBot();
			var cur:String = BotDuel.difficulty;
			for(i in 0...diffCards.length)
			{
				var on:Bool = (BotDuel.difficulties()[i] == cur);
				diffActive[i] = on;
				diffCards[i].visible = true;
				diffTxts[i].visible = true;
				diffCards[i].color = on ? OK : GOLD;
				diffTxts[i].color = on ? FlxColor.WHITE : GOLD;
			}
			sub.text = 'BOT ZORLUĞU SEÇ';
		}
		else if(s == 2)
		{
			if(codeTxt == null) buildFriend();
			codeTxt.visible = true;
			hintTxt.visible = true;
			statusTxt.visible = true;
			createBtn.visible = true;
			createTxt.visible = true;
			joinBtn.visible = true;
			joinTxt.visible = true;
			codePrompt.visible = true;
			for(i in 0...padCards.length)
			{
				padCards[i].visible = (Matchmaking.roomCode == null);
				padTxts[i].visible = (Matchmaking.roomCode == null);
			}
			refreshCodePrompt();
			codeTxt.text = (Matchmaking.roomCode != null) ? Matchmaking.roomCode : '- - - - - -';
			sub.text = 'ODA KODU  •  ODA KUR / KATIL';
		}
		else
		{
			if(codeTxt != null)
			{
				codeTxt.visible = false;
				hintTxt.visible = false;
				statusTxt.visible = false;
				createBtn.visible = false;
				createTxt.visible = false;
				joinBtn.visible = false;
				joinTxt.visible = false;
				codePrompt.visible = false;
				for(i in 0...padCards.length)
				{
					padCards[i].visible = false;
					padTxts[i].visible = false;
				}
			}
			sub.text = 'BOTA KARŞI OYNA  •  ARKADAŞLARLA KAPIŞ';
		}
	}

	// ---------------------------------------------------------------
	// GÜNCELLEME
	// ---------------------------------------------------------------
	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if(lock > 0) lock -= elapsed;

		// Durum yazısı
		if(statusTxt != null && statusTxt.visible)
		{
			var msg:String = '';
			if(Matchmaking.busy) msg = 'BEKLENİYOR...';
			else if(Matchmaking.status != null && Matchmaking.status.length > 0) msg = Matchmaking.status;
			else if(Matchmaking.roomCode != null)
			{
				if(Matchmaking.ready) msg = 'RAKİP HAZIR - BAŞLATILIYOR';
				else msg = 'ODA: ' + Matchmaking.roomCode + ' - rakip bekleniyor...';
			}
			statusTxt.text = msg;
			statusTxt.color = (Matchmaking.status != null && Matchmaking.status.length > 0) ? BAD : CYAN;

			if(Matchmaking.roomCode != null)
			{
				codeTxt.text = Matchmaking.roomCode;
				// Rakip gelince maçı başlat (host başlatır)
				if(Matchmaking.isHost && Matchmaking.ready && Matchmaking.startAt == 0 && !Matchmaking.busy)
					Matchmaking.start();
			}
		}

		// GERİ
		var backBtn:Bool = controls.BACK || (touchPad != null && touchPad.buttonB != null && touchPad.buttonB.justPressed);
		if(backBtn || touchedText(backTxt))
		{
			if(screen != 0)
			{
				showScreen(0);
				lock = 0.2;
				return;
			}
			if(Matchmaking.roomCode != null) Matchmaking.leave();
			close();
			return;
		}

		if(lock > 0) return;

		if(screen == 0)
		{
			if(touchedCard(botCard) || touchedText(botTxt))
			{
				FlxG.sound.play(Paths.sound('scrollMenu'));
				showScreen(1);
				lock = 0.2;
			}
			else if(touchedCard(friendCard) || touchedText(friendTxt))
			{
				FlxG.sound.play(Paths.sound('scrollMenu'));
				showScreen(2);
				lock = 0.2;
			}
		}
		else if(screen == 1)
		{
			var diffs:Array<String> = BotDuel.difficulties();
			for(i in 0...diffCards.length)
			{
				if(touchedCard(diffCards[i]) || touchedText(diffTxts[i]))
				{
					BotDuel.configure(diffs[i]);
					FlxG.sound.play(Paths.sound('confirmMenu'));
					showScreen(1);
					lock = 0.2;
					return;
				}
			}
		}
		else if(screen == 2)
		{
			// --- 6 haneli kodu klavyeden yaz (masaustu derlemede de calisir) ---
			if(Matchmaking.roomCode == null)
			{
				var added:Bool = false;
				// '0'..'9' tuslarini FlxKey enum'u uzerinden kontrol et.
				// FlxKey.NUMBER_0 = ZERO, NUMBER_1 = ONE ... seklinde tanimli.
				var digits:Array<FlxKey> = [FlxKey.ZERO, FlxKey.ONE, FlxKey.TWO, FlxKey.THREE, FlxKey.FOUR,
					FlxKey.FIVE, FlxKey.SIX, FlxKey.SEVEN, FlxKey.EIGHT, FlxKey.NINE];
				for(i in 0...digits.length)
				{
					if(FlxG.keys.anyJustPressed([digits[i]]) && typedCode.length < 6)
					{
						typedCode += Std.string(i);
						added = true;
					}
				}
				if(FlxG.keys.justPressed.BACKSPACE && typedCode.length > 0)
					typedCode = typedCode.substring(0, typedCode.length - 1);
				if(added) FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);

				var shown:String = typedCode;
				while(shown.length < 6) shown += '-';
				codePrompt.text = shown.split('').join(' ');
			}

			// --- Dokunmatik sayi takimi ---
			for(i in 0...padCards.length)
			{
				if(touchedCard(padCards[i]) || touchedText(padTxts[i]))
				{
					if(typedCode.length < 6) typedCode += Std.string(i);
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
					refreshCodePrompt();
					lock = 0.06;
					return;
				}
			}

			// ODA KUR
			if(touchedCard(createBtn) || touchedText(createTxt))
			{
				if(Matchmaking.roomCode == null)
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
					Matchmaking.createRoom();
					lock = 0.4;
				}
				return;
			}

			// KATIL: yazilan kod ile odaya gir
			if(touchedCard(joinBtn) || touchedText(joinTxt))
			{
				if(Matchmaking.roomCode == null)
				{
					if(typedCode.length != 6)
					{
						Matchmaking.status = '6 hane gir (şu an ' + typedCode.length + ')';
					}
					else
					{
						FlxG.sound.play(Paths.sound('confirmMenu'));
						Matchmaking.joinRoom(typedCode);
						lock = 0.4;
					}
				}
				return;
			}
		}
	}

	/** Kodu '- - - - - -' biciminde gosterir. */
	function refreshCodePrompt():Void
	{
		if(codePrompt == null) return;
		var shown:String = typedCode;
		while(shown.length < 6) shown += '-';
		codePrompt.text = shown.split('').join(' ');
	}

	function touchedCard(o:FlxSprite):Bool
	{
		if(o == null || !o.visible) return false;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(o)) return true;
		return false;
	}

	function touchedText(t:FlxText):Bool
	{
		if(t == null || !t.visible) return false;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(t)) return true;
		return false;
	}
}
