package states;

import openfl.text.TextField;
import openfl.text.TextFieldType;
import openfl.text.TextFormat;
import haxe.Http;
import haxe.Json;
import backend.UserSession;
import sys.thread.Thread;
import flixel.FlxObject;

enum LoginViewMode
{
	FORM;     // Giris / Kayit formu
	PROFILE;  // Isme tiklayinca acilan aktif hesap ozeti ("HESABIM" + HESAPLAR butonu)
	ACCOUNTS; // "HESAPLAR" bolumu (kayitli hesaplar listesi + hesap ekle/degistir/cikar)
}

class LoginState extends MusicBeatState
{
	// Hesap sunucusu (puan / liderlik / yonetim). PlayState'teki skor gonderimi de
	// bu adresi kullanir; tek yerden degistirmek icin public.
	public static var SERVER_URL:String = "https://dark-mio-engine.onrender.com";

	var usernameInput:TextField;
	var passwordInput:TextField;
	var statusText:FlxText;
	var isRegisterMode:Bool = false;
	var isLoading:Bool = false;
	var hasPendingResult:Bool = false;
	var pendingResultOk:Bool = false;
	var pendingResultText:String = null;
	var pendingResultErr:String = null;

	var viewMode:LoginViewMode = FORM;
	var wantLoginForm:Bool = false;
	var wantAccountsList:Bool = false;

	var cardX:Float = 0;
	var cardY:Float = 0;
	var cardW:Int = 600;
	var cardH:Int = 620;

	// Giris / Kayit form elemanlari
	var loginButton:FlxText;
	var loginBtnBg:FlxSprite;
	var switchModeText:FlxText;
	var skipText:FlxText;
	var titleText:FlxText;
	var subText:FlxText;
	var userLabel:FlxText;
	var passLabel:FlxText;

	// Profil & Hesaplar bolumu elemanlari
	var pointsText:FlxText;
	var accountsBtnBg:FlxSprite;
	var accountsBtnText:FlxText;
	var addAccountBtnBg:FlxSprite;
	var addAccountBtnText:FlxText;
	var dailyBtnBg:FlxSprite;
	var dailyBtnText:FlxText;
	var isClaimingDaily:Bool = false;
	var hasDailyResult:Bool = false;
	var dailyResultObj:Dynamic = null;
	var dailyResultErr:String = null;
	var sectionBoxBg:FlxSprite;
	var sectionHeaderText:FlxText;
	var lastAdminNoteText:FlxText;
	var lastObservedPoints:Int = -1;
	var lastObservedSummary:String = "";
	var accountRowBgs:Array<FlxSprite> = [];
	var accountRows:Array<FlxText> = [];
	var refreshText:FlxText;
	var logoutYesText:FlxText;

	// "PUANI YENILE": sunucudaki puanla yerel puani esitler
	var hasRefreshResult:Bool = false;
	var refreshResultOk:Bool = false;
	var refreshResultPoints:Int = 0;
	var refreshResultPushed:Int = 0;
	var refreshResultErr:String = null;
	var refreshPendingProfile:Dynamic = null;
	var refreshPendingUser:String = null;
	var refreshWasAuto:Bool = false;
	var isRefreshing:Bool = false;

	public function new(?forceLoginForm:Bool = false, ?openAccountsSection:Bool = false)
	{
		super();
		wantLoginForm = forceLoginForm == true;
		wantAccountsList = openAccountsSection == true;
	}

	override function create()
	{
		super.create();
		persistentUpdate = persistentDraw = true;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		add(bg);

		cardW = 600;
		cardH = 620;
		cardX = (FlxG.width - cardW) / 2;
		cardY = (FlxG.height - cardH) / 2;

		var card:FlxSprite = new FlxSprite(cardX, cardY).makeGraphic(cardW, cardH, FlxColor.fromRGB(30, 20, 45));
		add(card);

		titleText = new FlxText(cardX, cardY + 26, cardW, "GIRIS YAPIN", 40);
		titleText.setFormat(Paths.font("vcr.ttf"), 40, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(titleText);

		subText = new FlxText(cardX, cardY + 78, cardW, "Hesabina baglan", 20);
		subText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.GRAY, CENTER);
		add(subText);

		// --- Giris / Kayit formu ---
		userLabel = new FlxText(cardX + 50, cardY + 140, 500, "KULLANICI ADI", 16);
		userLabel.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT);
		add(userLabel);

		usernameInput = new TextField();
		usernameInput.type = TextFieldType.INPUT;
		usernameInput.x = ((openfl.Lib.current.stage.stageWidth - 1280 * (openfl.Lib.current.stage.stageHeight / 720)) / 2)
			+ (cardX + 50) * (openfl.Lib.current.stage.stageHeight / 720);
		usernameInput.scaleX = (openfl.Lib.current.stage.stageHeight / 720);
		usernameInput.scaleY = (openfl.Lib.current.stage.stageHeight / 720);
		usernameInput.y = 0.0 + (cardY + 165) * (openfl.Lib.current.stage.stageHeight / 720);
		usernameInput.width = 500;
		usernameInput.height = 40;
		usernameInput.background = true;
		usernameInput.backgroundColor = 0x323041;
		usernameInput.textColor = 0xFFFFFF;
		usernameInput.defaultTextFormat = new TextFormat(null, 20, 0xFFFFFF);
		FlxG.stage.addChild(usernameInput);

		passLabel = new FlxText(cardX + 50, cardY + 220, 500, "SIFRE", 16);
		passLabel.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT);
		add(passLabel);

		passwordInput = new TextField();
		passwordInput.type = TextFieldType.INPUT;
		passwordInput.displayAsPassword = true;
		passwordInput.x = ((openfl.Lib.current.stage.stageWidth - 1280 * (openfl.Lib.current.stage.stageHeight / 720)) / 2)
			+ (cardX + 50) * (openfl.Lib.current.stage.stageHeight / 720);
		passwordInput.scaleX = (openfl.Lib.current.stage.stageHeight / 720);
		passwordInput.scaleY = (openfl.Lib.current.stage.stageHeight / 720);
		passwordInput.y = 0.0 + (cardY + 245) * (openfl.Lib.current.stage.stageHeight / 720);
		passwordInput.width = 500;
		passwordInput.height = 40;
		passwordInput.background = true;
		passwordInput.backgroundColor = 0x323041;
		passwordInput.textColor = 0xFFFFFF;
		passwordInput.defaultTextFormat = new TextFormat(null, 20, 0xFFFFFF);
		FlxG.stage.addChild(passwordInput);

		loginBtnBg = new FlxSprite(cardX + 50, cardY + 310).makeGraphic(500, 58, FlxColor.fromRGB(120, 80, 200));
		add(loginBtnBg);

		loginButton = new FlxText(cardX + 50, cardY + 325, 500, "GIRIS YAP", 28);
		loginButton.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(loginButton);

		switchModeText = new FlxText(cardX, cardY + 440, cardW, "Hesabin yok mu? Kayit ol", 20);
		switchModeText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.fromRGB(180, 130, 255), CENTER);
		add(switchModeText);

		// --- Profil & Hesaplar bolumu ortak elemanlari ---
		pointsText = new FlxText(cardX, cardY + 122, cardW, "", 30);
		pointsText.setFormat(Paths.font("vcr.ttf"), 30, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(pointsText);

		// Profil ekraninda "HESAPLAR" bolumunu acan ana buton
		accountsBtnBg = new FlxSprite(cardX + 70, cardY + 186).makeGraphic(460, 52, FlxColor.fromRGB(120, 80, 200));
		add(accountsBtnBg);

		accountsBtnText = new FlxText(cardX + 70, cardY + 199, 460, "HESAPLAR", 24);
		accountsBtnText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(accountsBtnText);

		// Profil ekraninda dogrudan yeni hesap ekleme butonu
		addAccountBtnBg = new FlxSprite(cardX + 70, cardY + 248).makeGraphic(460, 44, FlxColor.fromRGB(52, 36, 78));
		add(addAccountBtnBg);

		addAccountBtnText = new FlxText(cardX + 70, cardY + 258, 460, "+ YENI HESAP EKLE", 20);
		addAccountBtnText.setFormat(Paths.font("vcr.ttf"), 20, 0xFF9B6DFF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(addAccountBtnText);

		// Gunluk Giris Odulu butonu (#4)
		dailyBtnBg = new FlxSprite(cardX + 70, cardY + 302).makeGraphic(460, 44, FlxColor.fromRGB(70, 52, 22));
		add(dailyBtnBg);

		dailyBtnText = new FlxText(cardX + 70, cardY + 312, 460, "GUNLUK ODUL AL (+PUAN)", 19);
		dailyBtnText.setFormat(Paths.font("vcr.ttf"), 19, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(dailyBtnText);

		lastAdminNoteText = new FlxText(cardX + 35, cardY + 354, cardW - 70, "", 15);
		lastAdminNoteText.setFormat(Paths.font("vcr.ttf"), 15, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(lastAdminNoteText);

		// Hesaplar bolumu liste kutusu ve basligi
		sectionBoxBg = new FlxSprite(cardX + 36, cardY + 148).makeGraphic(cardW - 72, 252, FlxColor.fromRGB(22, 14, 34));
		add(sectionBoxBg);

		sectionHeaderText = new FlxText(cardX + 50, cardY + 156, cardW - 100, "", 16);
		sectionHeaderText.setFormat(Paths.font("vcr.ttf"), 16, 0xFFB9A6E8, LEFT);
		add(sectionHeaderText);

		refreshText = new FlxText(cardX, cardY + 448, cardW, "PUANI YENILE", 24);
		refreshText.setFormat(Paths.font("vcr.ttf"), 24, 0xFF9B6DFF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(refreshText);

		logoutYesText = new FlxText(cardX, cardY + 498, cardW, "Cikis Yap", 24);
		logoutYesText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.RED, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(logoutYesText);

		statusText = new FlxText(cardX + 20, cardY + 390, cardW - 40, "", 18);
		statusText.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.RED, CENTER);
		add(statusText);

		skipText = new FlxText(cardX, cardY + 552, cardW, "Atla", 20);
		skipText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.GRAY, CENTER);
		add(skipText);

		// Baslangic gorunumunu belirle
		var hasAnyAccount:Bool = (backend.UserSession.isLoggedIn || backend.UserSession.accountCount() > 0);
		if(wantLoginForm || !hasAnyAccount)
		{
			showView(FORM);
		}
		else if(wantAccountsList || !backend.UserSession.isLoggedIn)
		{
			showView(ACCOUNTS);
			if(backend.UserSession.isLoggedIn) doRefreshPoints(true);
		}
		else
		{
			showView(PROFILE);
			doRefreshPoints(true);
		}
	}

	function clearAccountRows():Void
	{
		for(bg in accountRowBgs)
		{
			if(bg != null)
			{
				remove(bg, true);
				bg.destroy();
			}
		}
		accountRowBgs = [];

		for(r in accountRows)
		{
			if(r != null)
			{
				remove(r, true);
				r.destroy();
			}
		}
		accountRows = [];
	}

	function showView(mode:LoginViewMode):Void
	{
		viewMode = mode;
		clearAccountRows();

		var isForm:Bool = (mode == FORM);
		var isProfile:Bool = (mode == PROFILE);
		var isAccounts:Bool = (mode == ACCOUNTS);

		usernameInput.visible = isForm;
		passwordInput.visible = isForm;
		userLabel.visible = isForm;
		passLabel.visible = isForm;
		loginBtnBg.visible = isForm;
		loginButton.visible = isForm;
		switchModeText.visible = isForm;

		pointsText.visible = !isForm;
		accountsBtnBg.visible = isProfile;
		accountsBtnText.visible = isProfile;
		addAccountBtnBg.visible = isProfile;
		addAccountBtnText.visible = isProfile;
		dailyBtnBg.visible = isProfile && backend.UserSession.isLoggedIn;
		dailyBtnText.visible = isProfile && backend.UserSession.isLoggedIn;
		lastAdminNoteText.visible = isProfile;

		sectionBoxBg.visible = isAccounts;
		sectionHeaderText.visible = isAccounts;

		refreshText.visible = !isForm;
		logoutYesText.visible = !isForm && backend.UserSession.isLoggedIn;

		if(isForm)
		{
			titleText.text = isRegisterMode ? "KAYIT OL" : "GIRIS YAPIN";
			subText.text = "Hesabina baglan";
			loginButton.text = isRegisterMode ? "KAYIT OL" : "GIRIS YAP";
			switchModeText.text = isRegisterMode ? "Hesabin var mi? Giris yap" : "Hesabin yok mu? Kayit ol";
			statusText.y = cardY + 390;
			skipText.y = cardY + 495;
			skipText.text = (backend.UserSession.accountCount() > 0) ? "Hesaplar" : "Atla";
		}
		else if(isProfile)
		{
			var activeName:String = (backend.UserSession.username != null) ? backend.UserSession.username : "Giris Yapilmadi";
			var count:Int = backend.UserSession.accountCount();
			titleText.text = "HESABIM";
			subText.text = activeName + "  (aktif hesap)";
			pointsText.y = cardY + 124;
			accountsBtnText.text = "HESAPLAR (" + count + "/" + backend.UserSession.MAX_ACCOUNTS + ")";

			var canAddMore:Bool = (count < backend.UserSession.MAX_ACCOUNTS);
			addAccountBtnText.text = canAddMore ? "+ YENI HESAP EKLE" : "HESAPLAR DOLU - DEGISTIR";

			statusText.y = cardY + 382;
			refreshText.y = cardY + 422;
			logoutYesText.y = cardY + 472;
			logoutYesText.text = "Cikis Yap";
			skipText.y = cardY + 536;
			skipText.text = "Geri Don";
			updatePointsLabel();
		}
		else if(isAccounts)
		{
			titleText.text = "HESAPLAR";
			subText.text = "Hesap sec, degistir veya yeni hesap ekle";
			pointsText.y = cardY + 110;
			statusText.y = cardY + 412;
			refreshText.y = cardY + 450;
			logoutYesText.y = cardY + 498;
			logoutYesText.text = "Aktif Hesaptan Cikis Yap";
			skipText.y = cardY + 550;
			skipText.text = backend.UserSession.isLoggedIn ? "Hesabima Don" : "Ana Menu";
			renderAccounts();
		}
	}

	override function destroy()
	{
		clearAccountRows();

		if(usernameInput != null && usernameInput.parent != null) usernameInput.parent.removeChild(usernameInput);
		if(passwordInput != null && passwordInput.parent != null) passwordInput.parent.removeChild(passwordInput);
		super.destroy();
	}

	function isTouched(obj:FlxObject):Bool
	{
		if(obj == null || !obj.visible) return false;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(obj))
			return true;
		for (touch in FlxG.touches.list)
			if(touch.justPressed && touch.overlaps(obj))
				return true;
		return false;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if(hasPendingResult)
		{
			hasPendingResult = false;
			isLoading = false;
			handleResult(pendingResultOk, pendingResultText, pendingResultErr);
		}

		if(hasRefreshResult)
		{
			hasRefreshResult = false;
			isRefreshing = false;
			handleRefreshResult(refreshResultOk, refreshResultPoints, refreshResultPushed, refreshResultErr);
		}

		if(hasDailyResult)
		{
			hasDailyResult = false;
			isClaimingDaily = false;
			handleDailyResult(dailyResultObj, dailyResultErr);
		}

		// Arka planda admin puan/mesaj bildirimi gelirse ekrandaki etiketi aninda guncelle
		if(viewMode != FORM)
		{
			var curSummary:String = backend.AdminNotifications.latestSummaryFor(backend.UserSession.username);
			if(backend.UserSession.points != lastObservedPoints || curSummary != lastObservedSummary)
			{
				lastObservedPoints = backend.UserSession.points;
				lastObservedSummary = curSummary;
				if(viewMode == ACCOUNTS)
					renderAccounts();
				else
					updatePointsLabel();
			}
		}

		if(isLoading) return;

		if(viewMode == PROFILE)
		{
			if(isTouched(accountsBtnBg) || isTouched(accountsBtnText))
			{
				FlxG.sound.play(Paths.sound("scrollMenu"));
				statusText.text = "";
				showView(ACCOUNTS);
			}
			else if(isTouched(addAccountBtnBg) || isTouched(addAccountBtnText))
			{
				if(backend.UserSession.accountCount() < backend.UserSession.MAX_ACCOUNTS)
					addAnotherAccount();
				else
				{
					FlxG.sound.play(Paths.sound("scrollMenu"));
					statusText.text = "";
					showView(ACCOUNTS);
				}
			}
			else if(isTouched(dailyBtnBg) || isTouched(dailyBtnText))
			{
				doClaimDailyReward();
			}
			else if(isTouched(refreshText))
			{
				doRefreshPoints();
			}
			else if(isTouched(logoutYesText))
			{
				removeActiveAccount();
			}
			else if(isTouched(skipText) || controls.BACK)
			{
				FlxG.sound.play(Paths.sound("cancelMenu"));
				MusicBeatState.switchState(new MainMenuState());
			}
			return;
		}

		if(viewMode == ACCOUNTS)
		{
			var accounts:Array<Dynamic> = backend.UserSession.getAccounts();
			for(i in 0...accountRows.length)
			{
				var rowHit:Bool = isTouched(accountRows[i]) || (i < accountRowBgs.length && isTouched(accountRowBgs[i]));
				if(!rowHit) continue;
				if(i < accounts.length) trySwitchTo(Std.string(accounts[i].username));
				else addAnotherAccount();
				return;
			}

			if(isTouched(refreshText))
			{
				doRefreshPoints();
			}
			else if(isTouched(logoutYesText))
			{
				removeActiveAccount();
			}
			else if(isTouched(skipText) || controls.BACK)
			{
				FlxG.sound.play(Paths.sound("cancelMenu"));
				if(backend.UserSession.isLoggedIn)
				{
					statusText.text = "";
					showView(PROFILE);
				}
				else
				{
					MusicBeatState.switchState(new MainMenuState());
				}
			}
			return;
		}

		// FORM gorunumu
		if(isTouched(loginBtnBg) || isTouched(loginButton))
		{
			doSubmit();
		}
		else if(isTouched(switchModeText))
		{
			isRegisterMode = !isRegisterMode;
			titleText.text = isRegisterMode ? "KAYIT OL" : "GIRIS YAPIN";
			loginButton.text = isRegisterMode ? "KAYIT OL" : "GIRIS YAP";
			switchModeText.text = isRegisterMode ? "Hesabin var mi? Giris yap" : "Hesabin yok mu? Kayit ol";
			statusText.text = "";
			FlxG.sound.play(Paths.sound("scrollMenu"));
		}
		else if(isTouched(skipText) || controls.BACK)
		{
			FlxG.sound.play(Paths.sound("cancelMenu"));
			if(backend.UserSession.accountCount() > 0)
			{
				statusText.text = "";
				showView(ACCOUNTS);
			}
			else
			{
				MusicBeatState.switchState(new MainMenuState());
			}
		}
	}

	function handleResult(ok:Bool, data:String, err:String)
	{
		if(err != null)
		{
			statusText.color = FlxColor.RED;
			if(err == "AUTH_FAIL")
				statusText.text = isRegisterMode ? "Kayit basarisiz" : "Kullanici Adi Veya Sifre Yanlis";
			else if(err == "USER_EXISTS")
				statusText.text = "Bu kullanici adi zaten alinmis";
			else
				statusText.text = turkceHata(err);
			return;
		}

		try
		{
			var res:Dynamic = Json.parse(data);
			if(res.success == true)
			{
				// Hesabi cihazdaki Hesaplar bolumune ekler (en fazla 4) ve aktif yapar.
				// Puanlar hesap basina tutulur: hesap degistirince puan karismaz.
				var serverPoints:Int = 0;
				if(res.points != null) serverPoints = Std.int(res.points);
				else if(res.score != null) serverPoints = Std.int(res.score);
				var newId:Int = (res.user_id != null) ? Std.int(res.user_id) : -1;
				var loggedName:String = Std.string(res.username);
				UserSession.loginAccount(loggedName, newId, serverPoints);
				backend.AdminNotifications.checkNow();

				FlxG.sound.play(Paths.sound("confirmMenu"));
				usernameInput.text = "";
				passwordInput.text = "";
				statusText.color = FlxColor.GREEN;
				statusText.text = loggedName + " Hesaplar bolumune eklendi";
				showView(ACCOUNTS);
			}
			else
			{
				statusText.color = FlxColor.RED;
				statusText.text = (res.error != null) ? Std.string(res.error) : "Bir hata olustu";
			}
		}
		catch(e:Dynamic)
		{
			statusText.color = FlxColor.RED;
			statusText.text = "Sunucu hatasi";
		}
	}

	function updatePointsLabel():Void
	{
		if(pointsText == null) return;
		pointsText.text = "PUAN: " + backend.UserSession.points;
		if(viewMode == PROFILE && accountsBtnText != null)
		{
			accountsBtnText.text = "HESAPLAR (" + backend.UserSession.accountCount() + "/" + backend.UserSession.MAX_ACCOUNTS + ")";
			if(lastAdminNoteText != null)
			{
				var note:String = backend.AdminNotifications.latestSummaryFor(backend.UserSession.username);
				lastAdminNoteText.text = (note != null && note.length > 0)
					? objects.AdminNotificationPopup.sanitizeFontText(note)
					: "";
			}
		}
	}

	// ------------------------------------------------------------------
	// COKLU HESAP  (Hesaplar bolumu: en fazla 4 hesap, sifresiz gecis)
	// ------------------------------------------------------------------

	/** Hesaplar bolumundeki listeyi cizer: dolu satir = kayitli hesap, bos satir = "+ Yeni hesap ekle". */
	function renderAccounts():Void
	{
		if(viewMode != ACCOUNTS) return;

		clearAccountRows();

		var accounts:Array<Dynamic> = backend.UserSession.getAccounts();
		var active:String = backend.UserSession.username;
		sectionHeaderText.text = "KAYITLI HESAPLAR (" + accounts.length + "/" + backend.UserSession.MAX_ACCOUNTS + ")";

		var slotY:Float = cardY + 184;
		for(i in 0...backend.UserSession.MAX_ACCOUNTS)
		{
			var label:String = "";
			var color:Int = FlxColor.WHITE;
			var rowBgColor:Int = FlxColor.fromRGB(36, 25, 54);

			if(i < accounts.length)
			{
				var acc:Dynamic = accounts[i];
				var name:String = Std.string(acc.username);
				var pts:Int = (acc.points != null) ? Std.int(acc.points) : 0;
				var isActive:Bool = (active != null && backend.UserSession.isLoggedIn && name.toLowerCase() == active.toLowerCase());
				label = (isActive ? "> " : "  ") + name + "   " + pts + " P" + (isActive ? "  (aktif)" : "  [gec]");
				color = isActive ? 0xFFFFD34D : FlxColor.WHITE;
				if(isActive) rowBgColor = FlxColor.fromRGB(58, 40, 88);
			}
			else
			{
				label = "+ Yeni hesap ekle";
				color = 0xFF9B6DFF;
				rowBgColor = FlxColor.fromRGB(28, 19, 43);
			}

			var rowBg:FlxSprite = new FlxSprite(cardX + 50, slotY + i * 50).makeGraphic(cardW - 100, 42, rowBgColor);
			add(rowBg);
			accountRowBgs.push(rowBg);

			var row:FlxText = new FlxText(cardX + 60, slotY + i * 50 + 8, cardW - 120, label, 22);
			row.setFormat(Paths.font("vcr.ttf"), 22, color, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(row);
			accountRows.push(row);
		}

		logoutYesText.visible = backend.UserSession.isLoggedIn;
		updatePointsLabel();
	}

	/** Kayitli hesaba gec (puan o hesabin kendi puani). */
	function trySwitchTo(name:String):Void
	{
		var active:String = backend.UserSession.username;
		if(active != null && backend.UserSession.isLoggedIn && active.toLowerCase() == name.toLowerCase())
		{
			doRefreshPoints(); // zaten aktif hesap: puanini yenile
			return;
		}

		// Cikis yaptigimiz hesabin puani sunucuya da yazilsin
		pushPoints(active, backend.UserSession.userId, backend.UserSession.points);

		if(backend.UserSession.switchAccount(name))
		{
			FlxG.sound.play(Paths.sound("confirmMenu"));
			statusText.color = FlxColor.GREEN;
			statusText.text = name + " hesabina gecildi (" + backend.UserSession.points + " P)";
			renderAccounts();
			backend.AdminNotifications.checkNow();
			doRefreshPoints(true);
		}
	}

	/** Bos slota basildi: giris formunu ac (mevcut hesaplar korunur). */
	function addAnotherAccount():Void
	{
		FlxG.sound.play(Paths.sound("scrollMenu"));
		isRegisterMode = false;
		statusText.text = "";
		showView(FORM);
	}

	/** "Cikis Yap": aktif hesabi listeden cikarir (puani sunucuda kalir). */
	function removeActiveAccount():Void
	{
		var active:String = backend.UserSession.username;
		if(active == null) return;

		pushPoints(active, backend.UserSession.userId, backend.UserSession.points);
		backend.UserSession.removeAccount(active);
		FlxG.sound.play(Paths.sound("cancelMenu"));

		if(backend.UserSession.accountCount() > 0)
		{
			statusText.color = FlxColor.GRAY;
			statusText.text = active + " cikarildi (aktif: " + backend.UserSession.username + ")";
			showView(ACCOUNTS);
		}
		else
		{
			statusText.text = "";
			showView(FORM);
		}
	}

	/** Puanlari sunucuya yaz (arka planda, oyunu bekletmez). */
	function pushPoints(uname:String, uid:Int, pts:Int):Void
	{
		if(uname == null || uid < 0 || pts <= 0) return;
		Thread.create(function()
		{
			try
			{
				var up:Http = new Http(SERVER_URL + "/sync");
				up.cnxTimeout = 20;
				up.setHeader("Content-Type", "application/json");
				up.setPostData(Json.stringify({user_id: uid, points: pts, username: uname}));
				up.request(false);
			}
			catch(e:Dynamic) {}
		});
	}

	/**
	 * "PUANI YENILE"
	 * 1) Sunucudaki puani okur (kullanici adiyla; user_id degismis olabilir).
	 * 2) Sunucu daha yuksekse yerel puani yukseltir.
	 * 3) Yerel puan daha yuksekse aradaki farki /sync ile sunucuya tasir.
	 *    Puan asla azalmaz, iki taraf esitlenir.
	 */
	function doRefreshPoints(auto:Bool = false):Void
	{
		if(isRefreshing) return;
		if(!backend.UserSession.isLoggedIn || backend.UserSession.username == null) return;
		isRefreshing = true;
		refreshWasAuto = auto;
		if(refreshText != null) refreshText.color = FlxColor.GRAY;
		statusText.color = FlxColor.WHITE;
		statusText.text = "Puanlar sunucudan aliniyor...";

		// Admin bildirimlerini de aninda kontrol et
		backend.AdminNotifications.checkNow();

		var uname:String = backend.UserSession.username;
		var uid:Int = backend.UserSession.userId;
		var localPoints:Int = backend.UserSession.points;
		var sinceId:Int = backend.AdminNotifications.lastSeenIdFor(uname);

		Thread.create(function()
		{
			var ok:Bool = false;
			var serverPoints:Int = 0;
			var pushed:Int = 0;
			var err:String = null;
			var profileRes:Dynamic = null;

			try
			{
				var url:String = SERVER_URL + "/profile?username=" + StringTools.urlEncode(uname == null ? "" : uname)
					+ "&since_id=" + sinceId;
				var http:Http = new Http(url);
				http.cnxTimeout = 30;
				var body:String = null;
				http.onData = function(d:String) body = d;
				http.onError = function(e:String) err = e;
				http.request(false);

				if(body != null)
				{
					var res:Dynamic = Json.parse(body);
					if(res != null && res.success == true)
					{
						ok = true;
						profileRes = res;
						serverPoints = Std.int(res.points);
						if(res.user_id != null) uid = Std.int(res.user_id);
					}
					else if(res != null && res.error != null) err = Std.string(res.error);
				}
			}
			catch(e:Dynamic) { err = Std.string(e); }

			// Sunucudan gelen bildirim listesinde puan degisimi varsa yerel puani sunucuya geri ezme
			var hasAdminPointsChange:Bool = false;
			if(profileRes != null && profileRes.notifications != null && Std.isOfType(profileRes.notifications, Array))
			{
				var arr:Array<Dynamic> = cast profileRes.notifications;
				for(n in arr)
				{
					if(n != null && n.amount != null && Std.int(n.amount) != 0)
					{
						hasAdminPointsChange = true;
						break;
					}
				}
			}

			// Yerel puan daha yuksekse farki gonder (admin az once puan dusurmediyse)
			if(ok && !hasAdminPointsChange && localPoints > serverPoints && uid >= 0)
			{
				try
				{
					var up:Http = new Http(SERVER_URL + "/sync");
					up.cnxTimeout = 30;
					up.setHeader("Content-Type", "application/json");
					up.setPostData(Json.stringify({user_id: uid, points: localPoints, username: uname}));
					var upBody:String = null;
					up.onData = function(d:String) upBody = d;
					up.request(false);
					if(upBody != null)
					{
						var r:Dynamic = Json.parse(upBody);
						if(r != null && r.success == true)
						{
							serverPoints = Std.int(r.points);
							pushed = Std.int(r.added);
						}
					}
				}
				catch(e:Dynamic) {}
			}

			if(profileRes != null)
			{
				refreshPendingProfile = profileRes;
				refreshPendingUser = uname;
			}
			refreshResultOk = ok;
			refreshResultPoints = serverPoints;
			refreshResultPushed = pushed;
			refreshResultErr = err;
			hasRefreshResult = true;
		});
	}

	function handleRefreshResult(ok:Bool, serverPoints:Int, pushed:Int, err:String):Void
	{
		if(refreshText != null) refreshText.color = 0xFF9B6DFF;

		var prof:Dynamic = refreshPendingProfile;
		var profUser:String = refreshPendingUser;
		refreshPendingProfile = null;
		refreshPendingUser = null;

		if(!ok)
		{
			if(refreshWasAuto)
			{
				statusText.color = FlxColor.GRAY;
				statusText.text = "Cevrimdisi - puanlar cihazda sakli";
			}
			else
			{
				statusText.color = FlxColor.RED;
				statusText.text = turkceHata(err == null ? "Baglanti hatasi" : err);
			}
			updatePointsLabel();
			return;
		}

		if(prof != null && profUser != null)
		{
			backend.AdminNotifications.ingestProfileResponse(profUser, prof);
			if(dailyBtnText != null && prof.daily != null)
			{
				if(prof.daily.claimed_today == true)
				{
					var ds:Int = (prof.daily.streak != null) ? Std.int(prof.daily.streak) : 1;
					dailyBtnText.text = "BUGUN ALINDI (" + ds + ". GUN SERISI)";
				}
				else
				{
					var nr:Int = (prof.daily.next_reward != null) ? Std.int(prof.daily.next_reward) : 5;
					var ns:Int = (prof.daily.next_streak != null) ? Std.int(prof.daily.next_streak) : 1;
					dailyBtnText.text = "GUNLUK ODUL AL (+" + nr + " P | " + ns + ". GUN)";
				}
			}
		}

		var local:Int = backend.UserSession.points;
		if(serverPoints > local)
		{
			backend.UserSession.points = serverPoints;
			statusText.color = FlxColor.GREEN;
			statusText.text = "+" + (serverPoints - local) + " puan guncellendi";
		}
		else if(pushed > 0)
		{
			statusText.color = FlxColor.GREEN;
			statusText.text = pushed + " puan sunucuya gonderildi";
		}
		else
		{
			statusText.color = FlxColor.GRAY;
			statusText.text = "Puanlar guncel (" + local + ")";
		}
		if(viewMode == ACCOUNTS) renderAccounts();
		else updatePointsLabel();
	}

	function turkceHata(err:String):String
	{
		if(err == "Blocked" || err == "Timeout" || err == "Eof")
			return "Sunucu yanit vermedi. Biraz bekleyip tekrar dene";
		if(err.indexOf("Http Error #5") == 0)
			return "Sunucu hatasi, biraz sonra tekrar dene";
		if(err.indexOf("Http Error #400") == 0)
			return "Gecersiz istek";
		if(err.indexOf("SSL") != -1 || err.indexOf("ertificate") != -1)
			return "Guvenli baglanti kurulamadi";
		if(err.indexOf("Failed") != -1 || err.indexOf("resolve") != -1)
			return "Internet baglantisi yok";
		return "Baglanti hatasi: " + err;
	}

	function doSubmit()
	{
		var username:String = usernameInput.text.trim();
		var password:String = passwordInput.text.trim();

		if(username.length < 1 || password.length < 1)
		{
			statusText.color = FlxColor.RED;
			statusText.text = "Kullanici adi ve sifre gerekli!";
			return;
		}

		isLoading = true;
		statusText.color = FlxColor.WHITE;
		statusText.text = "Sunucu uyaniyor, 1 dk surebilir...";

		var endpoint:String = isRegisterMode ? "/register" : "/login";
		Thread.create(function()
		{
			var resultText:String = null;
			var resultOk:Bool = false;
			var resultErr:String = null;
			var tries:Int = 0;

			while(tries < 2)
			{
				tries++;
				resultText = null; resultOk = false; resultErr = null;
				var statusCode:Int = 0;

				var http:Http = new Http(SERVER_URL + endpoint);
				http.cnxTimeout = 90;
				http.setHeader("Content-Type", "application/json");
				http.setPostData(Json.stringify({username: username, password: password}));

				http.onStatus = function(st:Int) { statusCode = st; }
				http.onData = function(d:String) { resultOk = true; resultText = d; }
				http.onError = function(e:String)
				{
					if(statusCode == 401 || statusCode == 404) resultErr = "AUTH_FAIL";
					else if(statusCode == 409) resultErr = "USER_EXISTS";
					else resultErr = e;
				}

				try { http.request(true); }
				catch(e:Dynamic) { resultErr = Std.string(e); }

				if(resultErr != "Blocked") break;
			}

			pendingResultOk = resultOk;
			pendingResultText = resultText;
			pendingResultErr = resultErr;
			hasPendingResult = true;
		});
	}

	function doClaimDailyReward():Void
	{
		if(isClaimingDaily) return;
		if(!backend.UserSession.isLoggedIn || backend.UserSession.username == null) return;

		isClaimingDaily = true;
		statusText.color = FlxColor.YELLOW;
		statusText.text = "Gunluk odul kontrol ediliyor...";

		var uname:String = backend.UserSession.username;
		var uid:Int = backend.UserSession.userId;

		Thread.create(function()
		{
			var parsed:Dynamic = null;
			var errStr:String = null;
			try
			{
				var http:Http = new Http(SERVER_URL + "/daily-claim");
				http.cnxTimeout = 30;
				http.setHeader("Content-Type", "application/json");
				http.setPostData(Json.stringify({username: uname, user_id: uid}));
				var body:String = null;
				http.onData = function(d:String) body = d;
				http.onError = function(e:String) errStr = e;
				http.request(true);
				if(body != null) parsed = Json.parse(body);
			}
			catch(e:Dynamic) { errStr = Std.string(e); }

			dailyResultObj = parsed;
			dailyResultErr = errStr;
			hasDailyResult = true;
		});
	}

	function handleDailyResult(res:Dynamic, err:String):Void
	{
		if(res == null || res.success != true)
		{
			statusText.color = FlxColor.RED;
			statusText.text = (res != null && res.error != null)
				? objects.AdminNotificationPopup.sanitizeFontText(Std.string(res.error))
				: "Gunluk odul alinamadi";
			return;
		}

		if(res.already_claimed == true)
		{
			var st:Int = (res.streak != null) ? Std.int(res.streak) : 1;
			statusText.color = FlxColor.GRAY;
			statusText.text = "Bugunun odulu zaten alindi (Seri: " + st + ". gun)";
			if(dailyBtnText != null) dailyBtnText.text = "BUGUN ALINDI (" + st + ". GUN SERISI)";
			return;
		}

		var reward:Int = (res.reward != null) ? Std.int(res.reward) : 0;
		var streak:Int = (res.streak != null) ? Std.int(res.streak) : 1;
		var srvPts:Int = (res.points != null) ? Std.int(res.points) : (backend.UserSession.points + reward);
		if(srvPts > backend.UserSession.points) backend.UserSession.points = srvPts;
		else if(reward > 0) backend.UserSession.addPoints(reward);

		FlxG.sound.play(Paths.sound("confirmMenu"));
		statusText.color = FlxColor.GREEN;
		statusText.text = "Gunluk odul: +" + reward + " Puan! (" + streak + ". gun serisi)";
		if(dailyBtnText != null) dailyBtnText.text = "BUGUN ALINDI (" + streak + ". GUN SERISI)";
		updatePointsLabel();
		backend.AdminNotifications.checkNow();
	}
}
