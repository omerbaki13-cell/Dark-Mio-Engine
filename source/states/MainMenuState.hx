package states;

import flixel.FlxObject;
import flixel.effects.FlxFlicker;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;

enum MainMenuColumn {
	LEFT;
	CENTER;
	RIGHT;
}

class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '1.0.4'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;
	public static var curColumn:MainMenuColumn = CENTER;
	var allowMouse:Bool = true; //Turn this off to block mouse movement in menus

	var menuItems:FlxTypedGroup<FlxSprite>;
	var leftItem:FlxSprite;
	var rightItem:FlxSprite;

	//Centered/Text options
	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		#if MODS_ALLOWED 'mods', #end
		'credits'
	];

	var leftOption:String = #if ACHIEVEMENTS_ALLOWED 'achievements' #else null #end;
	var rightOption:String = 'options';

	var bg:FlxSprite;
	var magenta:FlxSprite;
	var camFollow:FlxObject;

	// ---- "Mio Menu" (klasik 3 sutunlu tema) ----
	var isMioMenu:Bool = false;
	var mioItems:Array<FlxText> = [];
	var mioBaseNames:Array<String> = [];
	var mioOptionList:Array<String> = [];
	var mioDescList:Array<String> = [];
	var mioDescText:FlxText;
	var mioDescBox:FlxSprite;
	var mioSelected:Int = 0;
	var mioLabel:FlxText;

	var mwBtnBg:FlxSprite;
	var mwBtnBorder:FlxSprite;
	var mwBtnText:FlxText;
	var mwBtnSubText:FlxText;
	// ONLINE butonu (MW'nin hemen ustunde)
	var onlineBtnBg:FlxSprite;
	var onlineBtnBorder:FlxSprite;
	var onlineBtnText:FlxText;
	var onlineBtnSubText:FlxText;
var loginIndicator:FlxText;
var recordsBtn:FlxText;

// Ana ekran tasarimi (Orijinal / Mio Menu) icin dogrudan ana menu butonu
var styleBtnBg:FlxSprite;
var styleBtnBorder:FlxSprite;
var styleBtnText:FlxText;
var styleBtnSubText:FlxText;
var styleBtnLock:Float = 0;
var lastLoginIndicatorText:String = null;

function updateLoginIndicatorText()
{
if(loginIndicator == null) return;

var playerName:String = (backend.UserSession.isLoggedIn && backend.UserSession.username != null)
? backend.UserSession.username
: "Giris Yapilmadi";
var totalPoints:Int = backend.UserSession.points;

var matchCount:Int = backend.MatchRecords.getMatches().length;
var pendingSync:Int = backend.MatchRecords.pendingCount();
var newText:String = playerName + "\n" + Language.getPhrase('account_points', 'Puanlar: {1}', [totalPoints])
+ "\n" + Language.getPhrase('match_summary', 'Maç: {1} | Bekleyen: {2}', [matchCount, pendingSync]);

// Son maçta kaç puan alındı? (hangi maçtan geldiği de görünsün)
var lastMatch:Dynamic = backend.MatchRecords.lastMatch();
if(lastMatch != null && lastMatch.points != null && Std.int(lastMatch.points) > 0)
{
newText += "\n" + Language.getPhrase('match_last_points', 'Son maç: +{1} ({2})', [Std.int(lastMatch.points), Std.string(lastMatch.song)]);
}
if(newText == lastLoginIndicatorText) return; // her frame'de gereksiz güncelleme yapma
lastLoginIndicatorText = newText;

loginIndicator.text = newText;
// Metin degisince hitbox'i YENILE, yoksa dokunma alani eski genislikte kalir
loginIndicator.updateHitbox();
loginIndicator.x = FlxG.width - loginIndicator.width - 15;
}

function isTouched(obj:FlxObject):Bool
{
if(obj == null) return false;

if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(obj))
return true;

for (touch in FlxG.touches.list)
if(touch.justPressed && touch.overlaps(obj))
return true;

return false;
}

function checkLoginIndicatorTouch():Bool
{
// Yazı artik gorunmuyor (kalici banner onun yerini aldi); dokunma da yok.
if(loginIndicator == null || !loginIndicator.visible) return false;

if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(loginIndicator))
return true;

for (touch in FlxG.touches.list)
if(touch.justPressed && touch.overlaps(loginIndicator))
return true;

return false;
}

	static var showOutdatedWarning:Bool = true;
	override function create()
	{
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;

		var yScroll:Float = 0.25;
		bg = new FlxSprite(-80).loadGraphic(Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0, yScroll);
		bg.setGraphicSize(Std.int(bg.width * 1.175));
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		magenta = new FlxSprite(-80).loadGraphic(Paths.image('menuDesat'));
		magenta.antialiasing = ClientPrefs.data.antialiasing;
		magenta.scrollFactor.set(0, yScroll);
		magenta.setGraphicSize(Std.int(magenta.width * 1.175));
		magenta.updateHitbox();
		magenta.screenCenter();
		magenta.visible = false;
		magenta.color = 0xFFfd719b;
		add(magenta);

		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		for (num => option in optionShit)
		{
			var item:FlxSprite = createMenuItem(option, 0, (num * 140) + 90);
			item.y += (4 - optionShit.length) * 70; // Offsets for when you have anything other than 4 items
			item.screenCenter(X);
		}

		if (leftOption != null)
			leftItem = createMenuItem(leftOption, 60, 490);
		if (rightOption != null)
		{
			rightItem = createMenuItem(rightOption, FlxG.width - 60, 490);
			rightItem.x -= rightItem.width;
		}

		var psychVer:FlxText = new FlxText(12, FlxG.height - 44, 0, "Psych Engine v" + psychEngineVersion, 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat(Paths.font("vcr-tr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(psychVer);
		var fnfVer:FlxText = new FlxText(12, FlxG.height - 24, 0, "Friday Night Funkin' v" + Application.current.meta.get('version'), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat(Paths.font("vcr-tr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(fnfVer);

		// Derleme damgasi: hangi APK'nin kurulu oldugu buradan gorunur
		var buildStamp:FlxText = new FlxText(12, FlxG.height - 64, 0,
			"Mio Build: " + Std.string(Application.current.meta.get('version')), 12);
		buildStamp.scrollFactor.set();
		buildStamp.setFormat(Paths.font("vcr-tr.ttf"), 14, 0xFFFFD34D, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(buildStamp);

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && ClientPrefs.data.checkForUpdates && substates.OutdatedSubState.updateVersion != psychEngineVersion) {
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
		}
		#end

		FlxG.camera.follow(camFollow, null, 0.15);

		// GENISLIK 0: FlxText kendi metin genisligine gore kutu olusturur.
// Eskiden 500 veriliyordu; gorunen metin ~234 px oldugu halde tiklama
// alani 500 px idi, yani ekranin ORTASINA dogru 345 px'lik GORUNMEZ bir
// tuzak vardi. Kullanici "baska bir yere dokununca girdi ekranina
// gidiyor" diyordu - sebep buydu.
loginIndicator = new FlxText(0, 15, 0, '', 20);
loginIndicator.setFormat(Paths.font("vcr-tr.ttf"), 20, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
loginIndicator.scrollFactor.set();
loginIndicator.updateHitbox();
loginIndicator.x = FlxG.width - loginIndicator.width - 15;
updateLoginIndicatorText();

// KALICI BILDIRIM BANNERI bu yazinin YERINE geciyor (avatar'li kutu).
// Kullanici acikca boyle istedi: "Bundan onceki Puanlar yazili olanin
// yerine gececek". Ikisi ayni anda durursa ust sag ustuste biner.
loginIndicator.visible = false;
add(loginIndicator);

// Maç Kayıtları butonu (sol üst)
recordsBtn = new FlxText(15, 15, 0, Language.getPhrase('match_records_button', 'MAC KAYITLARI [TAB]'), 20);
recordsBtn.setFormat(Paths.font("vcr-tr.ttf"), 20, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
recordsBtn.scrollFactor.set();
add(recordsBtn);

// Sol orta "MW" (Mio Web - Onrender) butonu
mwBtnBorder = new FlxSprite(118, 228).makeGraphic(126, 98, 0xFFFFD34D);
mwBtnBorder.scrollFactor.set();
add(mwBtnBorder);

mwBtnBg = new FlxSprite(122, 232).makeGraphic(118, 90, 0xFF1E142D);
mwBtnBg.scrollFactor.set();
add(mwBtnBg);

mwBtnText = new FlxText(122, 240, 118, 'MW', 44);
mwBtnText.setFormat(Paths.font("vcr-tr.ttf"), 44, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
mwBtnText.borderSize = 2.5;
mwBtnText.scrollFactor.set();
add(mwBtnText);

mwBtnSubText = new FlxText(122, 292, 118, 'WEB', 15);
mwBtnSubText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFD9C9FF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
mwBtnSubText.scrollFactor.set();
add(mwBtnSubText);

// Sol orta "ONLINE" butonu - MW'nin hemen USTUNDE.
// Icinde: Bota Karsi Oyna (Kolay/Iyi/Zor/Imkansiz) + Arkadaslar (oda kodu)
onlineBtnBorder = new FlxSprite(118, 228).makeGraphic(126, 98, 0xFF66E0FF);
onlineBtnBorder.scrollFactor.set();
add(onlineBtnBorder);

onlineBtnBg = new FlxSprite(122, 232).makeGraphic(118, 90, 0xFF1E142D);
onlineBtnBg.scrollFactor.set();
add(onlineBtnBg);

onlineBtnText = new FlxText(122, 240, 118, 'ON', 40);
onlineBtnText.setFormat(Paths.font("vcr-tr.ttf"), 40, 0xFF66E0FF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
onlineBtnText.borderSize = 2.5;
onlineBtnText.scrollFactor.set();
add(onlineBtnText);

onlineBtnSubText = new FlxText(122, 288, 118, 'ONLINE', 14);
onlineBtnSubText.setFormat(Paths.font("vcr-tr.ttf"), 14, 0xFFD9C9FF, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
onlineBtnSubText.scrollFactor.set();
add(onlineBtnSubText);

// ---- ANA EKRAN TASARIMI BUTONU KALDIRILDI ----
// Kullanici: "Mio Menu (yeni yaptigin menu) de ortada olacak" -> menude
// tasarim degistirme butonu istemiyor. Ayar zaten duruyor:
//   Ayarlar > Ana Ekran Tasarimi
// Buradaki dort sprite ARTIK OLUSTURULMUYOR; bosuna cizilmiyor.
// layoutSideButtons() tasarim butonu icin null kontrolu yapiyor.

layoutSideButtons();

isMioMenu = (ClientPrefs.data.mainMenuStyle == 'Mio Menu');
// Mio Menu temasinda tasarim butonunu panel üstüne ayrica koyuyoruz
if(styleBtnBorder != null) styleBtnBorder.visible = false;   // menuden kaldirildi (Ayarlar > Ana Ekran Tasarimi)
if(styleBtnBg != null) styleBtnBg.visible = false;   // menuden kaldirildi (Ayarlar > Ana Ekran Tasarimi)
if(styleBtnText != null) styleBtnText.visible = false;   // menuden kaldirildi (Ayarlar > Ana Ekran Tasarimi)
if(styleBtnSubText != null) styleBtnSubText.visible = false;   // menuden kaldirildi (Ayarlar > Ana Ekran Tasarimi)
if(isMioMenu) buildMioMenu();
else changeItem();

addTouchPad('NONE', 'E');
	}

	/**
	 * "Mio Menu" temasi: Klasik Psych Engine menusundeki gibi uc dikey panel.
	 *  - Sol koyu panel: HIKAYE MODU / | SERBEST OYUN / MODLAR / BASARIMLAR / YAPIMCILAR / AYARLAR
	 *  - Orta panel: arka plan (daha acik)
	 *  - Sag koyu panel: secili ogenin aciklamasi
	 * Orijinal menu sprite'lari gizlenir; MW / HESAP / MAC KAYITLARI butonlari aynen kalir.
	 */
	function buildMioMenu()
	{
		// Orijinal menu ogesi sprite'larini gizle
		if(menuItems != null)
		{
			for(memb in menuItems.members)
			{
				memb.visible = false;
				memb.animation.play('idle');
				memb.centerOffsets();
			}
		}
		if(leftItem != null) leftItem.visible = false;
		if(rightItem != null) rightItem.visible = false;

		// Arka plani klasik temaya cevir (pembe/mor desature arka plan + panel perdesi)
		if(magenta != null)
		{
			magenta.visible = true;
			magenta.color = 0xFFfd719b;
		}
		if(bg != null) bg.color = 0xFF8A8A8A;

		// Panel perdesi (tum ekrani kaplayan koyu katman; paneller bunun uzerine cizilir)
		var shadeWidth:Float = FlxG.width / 3;
		// NOT: paneller bg + magenta'nin hemen ustune eklenir (insert), boylece
		// MW / HESAP / MAC KAYITLARI butonlari panellerin ONUNDE kalir.
		var layer:Int = 0;
		for (member in members)
		{
			if(member != bg && member != magenta && member != menuItems && member != camFollow) layer++;
		}

		var leftPanel:FlxSprite = new FlxSprite(0, 0).makeGraphic(Std.int(shadeWidth), FlxG.height, 0xFF120C1C);
		leftPanel.alpha = 0.62;
		leftPanel.scrollFactor.set();
		insert(layer++, leftPanel);

		var rightPanel:FlxSprite = new FlxSprite(FlxG.width - shadeWidth, 0).makeGraphic(Std.int(shadeWidth), FlxG.height, 0xFF120C1C);
		rightPanel.alpha = 0.74;
		rightPanel.scrollFactor.set();
		insert(layer++, rightPanel);

		// Ust ve alt koyu seritler (basliklar daha rahat okunsun)
		var topStrip:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, 54, 0xFF0B0712);
		topStrip.alpha = 0.55;
		topStrip.scrollFactor.set();
		insert(layer++, topStrip);

		var botStrip:FlxSprite = new FlxSprite(0, FlxG.height - 46).makeGraphic(FlxG.width, 46, 0xFF0B0712);
		botStrip.alpha = 0.55;
		botStrip.scrollFactor.set();
		insert(layer++, botStrip);

		// "MW" ve tasarim butonlari: tek kaynaktan yerlestir (cakisma olmasin).
		// Tasarim butonu Mio Menu'de de gorunur kalsin ki kullanici geri donebilsin.
		if(styleBtnBorder != null) styleBtnBorder.visible = false;
		if(styleBtnBg != null) styleBtnBg.visible = false;
		if(styleBtnText != null) styleBtnText.visible = false;
		if(styleBtnSubText != null) styleBtnSubText.visible = false;
		layoutSideButtons();

		// Sol sutun basligi
		var leftTitle:FlxText = new FlxText(28, 74, Std.int(shadeWidth - 40), 'MIO ENGINE', 18);
		leftTitle.setFormat(Paths.font("vcr-tr.ttf"), 18, 0xFFFFD34D, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		leftTitle.scrollFactor.set();
		add(leftTitle);

		mioOptionList = ['story_mode', 'freeplay'];
		#if MODS_ALLOWED mioOptionList.push('mods'); #end
		mioOptionList.push('credits');
		mioOptionList.push('options');

		// Klasik Turkce basliklar (ekran goruntusundeki gibi)
		var labels:Array<String> = [
			Language.getPhrase('mio_menu_story', 'HIKAYE MODU'),
			Language.getPhrase('mio_menu_freeplay', 'SERBEST OYUN')
		];
		#if MODS_ALLOWED labels.push(Language.getPhrase('mio_menu_mods', 'MODLAR')); #end
		labels.push(Language.getPhrase('mio_menu_credits', 'YAPIMCILAR'));
		labels.push(Language.getPhrase('mio_menu_options', 'AYARLAR'));

		// Ayni sirada "BASARIMLAR" da listeye eklenir (varsa)
		#if ACHIEVEMENTS_ALLOWED
		mioOptionList.insert(mioOptionList.length - 2, 'achievements');
		labels.insert(labels.length - 2, Language.getPhrase('mio_menu_achievements', 'BASARIMLAR'));
		#end

		mioDescList = [
			Language.getPhrase('mio_menu_desc_story', 'Hikaye Modu,\nSarkilari Sirayla\nOynayabilecegin\nAna Moddur.'),
			Language.getPhrase('mio_menu_desc_freeplay', 'Serbest Mod,\nIstediginiz\nSarkilari Buradan\nOynayabilirsiniz.')
		];
		#if MODS_ALLOWED mioDescList.push(Language.getPhrase('mio_menu_desc_mods', 'Modlar,\nIndirdiginiz\nModlari Buradan\nAcabilirsiniz.')); #end
		mioDescList.push(Language.getPhrase('mio_menu_desc_credits', 'Yapimcilar,\nOyunun Yapiminda\nEmeği Gecenler\nBurada.'));
		mioDescList.push(Language.getPhrase('mio_menu_desc_options', 'Ayarlar,\nOyun Ve Gorsel\nAyarlarini Buradan\nDegistirebilirsiniz.'));
		#if ACHIEVEMENTS_ALLOWED
		mioDescList.insert(mioDescList.length - 2, Language.getPhrase('mio_menu_desc_achievements', 'Basarimlar,\nKazandiginiz\nBasarimlari Burada\nGorebilirsiniz.'));
		#end

		// DIKEY ORTALAMA: kullanici "Mio Menu ortada olacak" dedi.
		// Liste eskiden y=140'ta basliyordu ve ekranin UST yarisinda kaliyordu.
		//
		// SINIRLAR: ustte MIO ENGINE basligi (y~74), altta MW butonu (H-268).
		// Sadece ekran merkezine ortalamak 6 ogeli listede MW butonunun
		// ustune biniyordu. Bu yuzden kullanilabilir BOSLUGUN ortasina
		// yerlestiriliyor: baslik alti ile MW ustu arasinda tam orta.
		var stepY:Float = 52;
		var menuH:Float = stepY * (labels.length - 1);
		var headerY:Float = 74;                       // "MIO ENGINE" basligi
		var availTop:Float = headerY + 46;            // baslik + pay
		var availBottom:Float = (FlxG.height - 268) - 32;   // MW ustu - pay
		var availH:Float = availBottom - availTop;
		var startY:Float = availTop + Math.max(0, (availH - menuH) * 0.5);
		for (i in 0...labels.length)
		{
			var txt:FlxText = new FlxText(30, startY + stepY * i, Std.int(shadeWidth - 46), labels[i], 24);
			// VCR zaten kalin bir piksel yazitipi: outline harfleri boguyor
			txt.setFormat(Paths.font("vcr-tr.ttf"), 24, 0xFFEDE6FF, LEFT);
			txt.scrollFactor.set();
			add(txt);
			mioItems.push(txt);
			mioBaseNames.push(labels[i]);
		}

		// Sag sutun basligi + aciklamanin arkasina koyu kutu (okunurluk)
		var rightTitle:FlxText = new FlxText(FlxG.width - shadeWidth + 18, 74, Std.int(shadeWidth - 36), Language.getPhrase('mio_menu_right_title', 'BILGI'), 16);
		rightTitle.setFormat(Paths.font("vcr-tr.ttf"), 16, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		rightTitle.scrollFactor.set();
		add(rightTitle);

		mioDescBox = new FlxSprite(FlxG.width - shadeWidth + 10, 0).makeGraphic(Std.int(shadeWidth - 20), 230, 0xFF0B0712);
		mioDescBox.alpha = 0.85;
		mioDescBox.scrollFactor.set();
		add(mioDescBox);

		// Sag sutun: secili ogenin aciklamasi
		mioDescText = new FlxText(FlxG.width - shadeWidth + 18, 0, Std.int(shadeWidth - 36), '', 22);
		mioDescText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFF2ECFF, CENTER);
		mioDescText.scrollFactor.set();
		add(mioDescText);

		// Alt bilgi: tema adi
		mioLabel = new FlxText(0, FlxG.height - 34, FlxG.width, Language.getPhrase('mio_menu_theme', '(Klasik Tema)'), 16);
		mioLabel.setFormat(Paths.font("vcr-tr.ttf"), 16, 0xFFFFD34D, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		mioLabel.scrollFactor.set();
		add(mioLabel);

		mioSelected = 0;
		refreshMioMenu();
	}

	/** "Mio Menu" temasinda secili ogeyi (buyuk + | isareti) ve aciklamayi gunceller. */
	function refreshMioMenu(sound:Bool = false)
	{
		if(mioItems == null || mioItems.length == 0) return;

		// Sağ sütun açıklaması ve arka planı her zaman önde dursun
		if(mioDescBox != null) remove(mioDescBox, false);
		if(mioDescText != null) remove(mioDescText, false);

		for (i in 0...mioItems.length)
		{
			var item:FlxText = mioItems[i];
			if(item == null) continue;

			var baseName:String = (i < mioBaseNames.length) ? mioBaseNames[i] : Std.string(item.text);

			// her ogenin dikey merkezi sabit kalsin (secili oge buyuse de kaymasin)
			var centerY:Float = item.y + item.height * 0.5;

			if(i == mioSelected)
			{
				item.text = '| ' + baseName;
				item.size = 30;
				item.color = FlxColor.WHITE;
				item.alpha = 1;
			}
			else
			{
				item.text = baseName;
				item.size = 24;
				item.color = 0xFFE6DDF5;
				item.alpha = 0.85;
			}
			item.updateHitbox();
			item.y = centerY - item.height * 0.5;
		}

		if(mioDescBox != null) add(mioDescBox);
		if(mioDescText != null) add(mioDescText);

		if(mioDescText != null && mioDescList != null && mioSelected < mioDescList.length)
		{
			mioDescText.text = mioDescList[mioSelected];
			mioDescText.setFormat(Paths.font("vcr-tr.ttf"), 15, 0xFFF2ECFF, CENTER);
			mioDescText.updateHitbox();
			mioDescText.screenCenter(Y);
			mioDescText.y -= 10;

			if(mioDescBox != null)
			{
				mioDescBox.y = mioDescText.y - 16;
				mioDescBox.x = FlxG.width - (FlxG.width / 3) + 10;
				mioDescBox.scale.set(1, (mioDescText.height + 32) / 230);
				mioDescBox.updateHitbox();
			}
		}

		if(sound) FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	/** "Mio Menu" temasinda klavye / dokunmatik / fare ile gezinme. */
	function updateMioMenu()
	{
		if(mioItems == null || mioItems.length == 0) return;

		var changed:Bool = false;
		if(controls.UI_UP_P)
		{
			mioSelected = FlxMath.wrap(mioSelected - 1, 0, mioItems.length - 1);
			changed = true;
		}
		if(controls.UI_DOWN_P)
		{
			mioSelected = FlxMath.wrap(mioSelected + 1, 0, mioItems.length - 1);
			changed = true;
		}

		// Fare / dokunmatik: uzerine gelince sec, dokununca ac
		for (i in 0...mioItems.length)
		{
			var item:FlxText = mioItems[i];
			if(item == null) continue;

			if(FlxG.mouse.overlaps(item) || anyTouchOverlaps(item))
			{
				if(mioSelected != i)
				{
					mioSelected = i;
					changed = true;
				}
				if(isTouched(item))
				{
					refreshMioMenu();
					acceptMioMenu();
					return;
				}
			}
		}

		if(changed) refreshMioMenu(true);

		if(controls.ACCEPT || touchPad.buttonA.justPressed)
		{
			acceptMioMenu();
			return;
		}
	}

	function anyTouchOverlaps(obj:FlxObject):Bool
	{
		for (touch in FlxG.touches.list)
			if(touch != null && touch.overlaps(obj)) return true;
		return false;
	}

	// Mio Web acikken ana menu girdisini kilitle (ayni dokunusla tekrar acilmasin)
	var webOpen:Bool = false;
	var inputLock:Float = 0;

	/** Ana ekran tasarimi butonunun yazisini guncel ayara gore tazeler. */
	/**
	 * MW ve "ANA EKRAN TASARIMI" butonlarini sol alt koseye yerlestirir.
	 * Eskiden SABIT koordinat (y=228 / y=344) kullaniliyordu; Orijinal temada
	 * bu degerler degismedigi icin butonlar ekranin ustunde, klasik menu
	 * ogelerinin uzerine biniyordu (ekran goruntusundeki dagink gorunum).
	 * Artik ikisi de ekran yuksekligine gore konumlaniyor ve ust uste binmiyor.
	 */
	function layoutSideButtons():Void
	{
		// sidebar_layout_v3: bu metin APK icinde aranir. Derleyici kullanilmayan
		// degiskeni eledigi icin metin GERCEKTEN kullaniliyor.
		var layoutTag:String = 'sidebar_layout_v3';
		if(layoutTag == '') trace(layoutTag);

		// TASARIM BUTONU KALDIRILDI: menude artik ANA EKRAN TASARIMI yok.
		// Ayar Ayarlar menusunde duruyor. MW butonu eskiden onun altindaydi;
		// simdi onun yerine (H-268) geciyor ki bosluk kalmasin.
		var mwY:Float = FlxG.height - 268;
		if(mwBtnBorder != null) mwBtnBorder.setPosition(28, mwY);
		if(mwBtnBg != null) mwBtnBg.setPosition(32, mwY + 4);
		if(mwBtnText != null) mwBtnText.setPosition(32, mwY + 12);
		if(mwBtnSubText != null) mwBtnSubText.setPosition(32, mwY + 66);

		// ONLINE butonu MW'nin YANINDA (sagda). UST USTE koymak menunun
		// son ogeleriyle cakisiyordu: menu 420'ye kadar iniyor, MW ustune
		// konan buton 334'te basliyordu. Yan yana koyunca cakisma kalmiyor.
		var onlX:Float = 174;
		if(onlineBtnBorder != null) onlineBtnBorder.setPosition(onlX, mwY);
		if(onlineBtnBg != null) onlineBtnBg.setPosition(onlX + 4, mwY + 4);
		if(onlineBtnText != null) onlineBtnText.setPosition(onlX + 4, mwY + 12);
		if(onlineBtnSubText != null) onlineBtnSubText.setPosition(onlX + 4, mwY + 66);
	}

	/** Ayarlari diske yazar (tasarim secimi kalici olsun). */
	function saveSettingsSafe():Void
	{
		try { backend.ClientPrefs.saveSettings(); } catch(e:Dynamic) {}
	}

	/** Orijinal <-> Mio Menu arasinda gecis yapar ve menuyu yeniden yukler. */
	function toggleMainMenuStyle():Void
	{
		var next:String = (ClientPrefs.data.mainMenuStyle == 'Mio Menu') ? 'Orijinal' : 'Mio Menu';
		ClientPrefs.data.mainMenuStyle = next;
		saveSettingsSafe();
		FlxG.sound.play(Paths.sound('confirmMenu'));
		// Menuye uygulanmasi icin ana menuyu bastan kur
		MusicBeatState.switchState(new MainMenuState());
	}

	/** MW butonu: Mio Web (HTML) portalini oyunun ICINDEN acar. */
	function openMioWeb()
	{
		// Kilit takili kaldiysa ac: substate kapanmis ya da WebView kapatilmis
		// olabilir. Aksi halde MW butonu "ikinci kez calismiyor" gorunuyordu.
		if(webOpen && (subState == null || !substates.MioWebSubState.online))
			webOpen = false;
		if(webOpen) return;

		webOpen = true;
		inputLock = 0.35;

		// WebView gercekten acilamazsa kilit takili kalmasin: substate
		// kendini kapatirsa update() zaten webOpen'i temizliyor, ama burada
		// da bir guvenlik suresi birakiyoruz.
		openSubState(new substates.MioWebSubState());
	}

	/** "Mio Menu" temasinda bir oge secildiginde ilgili ekrana gider. */
	function acceptMioMenu()
	{
		if(mioSelected < 0 || mioSelected >= mioOptionList.length) return;
		var option:String = mioOptionList[mioSelected];

		selectedSomethin = true;
		FlxG.mouse.visible = false;
		FlxG.sound.play(Paths.sound('confirmMenu'));

		switch (option)
		{
			case 'story_mode':
				MusicBeatState.switchState(new StoryMenuState());
			case 'freeplay':
				MusicBeatState.switchState(new FreeplayState());

			#if MODS_ALLOWED
			case 'mods':
				MusicBeatState.switchState(new ModsMenuState());
			#end

			#if ACHIEVEMENTS_ALLOWED
			case 'achievements':
				MusicBeatState.switchState(new AchievementsMenuState());
			#end

			case 'credits':
				MusicBeatState.switchState(new CreditsState());

			case 'options':
				MusicBeatState.switchState(new OptionsState());
				OptionsState.onPlayState = false;
				if (PlayState.SONG != null)
				{
					PlayState.SONG.arrowSkin = null;
					PlayState.SONG.splashSkin = null;
					PlayState.stageUI = 'normal';
				}

			default:
				selectedSomethin = false;
		}
	}

	function createMenuItem(name:String, x:Float, y:Float):FlxSprite
	{
		var menuItem:FlxSprite = new FlxSprite(x, y);
		menuItem.frames = Paths.getSparrowAtlas('mainmenu/menu_$name');
		menuItem.animation.addByPrefix('idle', '$name idle', 24, true);
		menuItem.animation.addByPrefix('selected', '$name selected', 24, true);
		menuItem.animation.play('idle');
		menuItem.updateHitbox();
		
		menuItem.antialiasing = ClientPrefs.data.antialiasing;
		menuItem.scrollFactor.set();
		menuItems.add(menuItem);
		return menuItem;
	}

	var selectedSomethin:Bool = false;

	var timeNotMoving:Float = 0;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		// Maçtan / şarkıdan dönüldüğünde puanlar anında güncellensin
		updateLoginIndicatorText();

		// Maç kayıtlarını render + Supabase tarafına gönder
		backend.MatchRecords.tick();

		// Mio Web alt ekrani kapandiysa kisa bir girdi kilidi uygula
		if(webOpen && subState == null)
		{
			webOpen = false;
			inputLock = 0.25;
		}
		if(inputLock > 0) inputLock -= elapsed;

		if (!selectedSomethin && subState == null && inputLock <= 0)
		{
			if(checkLoginIndicatorTouch())
			{
				selectedSomethin = true;
				FlxG.sound.play(Paths.sound('confirmMenu'));
				MusicBeatState.switchState(new states.LoginState());
				return;
			}

			// Maç kayıtları ekranı
			if(recordsBtn != null)
			{
				var overRecords:Bool = FlxG.mouse.overlaps(recordsBtn);
				recordsBtn.color = overRecords ? 0xFFFFD34D : FlxColor.WHITE;

				if(isTouched(recordsBtn) || FlxG.keys.justPressed.TAB)
				{
					selectedSomethin = true;
					FlxG.mouse.visible = false;
					FlxG.sound.play(Paths.sound('confirmMenu'));
					MusicBeatState.switchState(new MatchRecordsState());
					return;
				}
			}

			// ONLINE butonu -> Bota Karsi / Arkadaslar menusu
			if(onlineBtnBorder != null)
			{
				var overOn:Bool = FlxG.mouse.overlaps(onlineBtnBorder);
				onlineBtnBg.color = overOn ? 0xFF342250 : 0xFFFFFFFF;
				onlineBtnText.color = overOn ? FlxColor.WHITE : 0xFF66E0FF;

				if(isTouched(onlineBtnBorder) || isTouched(onlineBtnBg) || isTouched(onlineBtnText))
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
					openSubState(new substates.OnlineMenuSubState());
					return;
				}
			}

			// MW butonu -> Mio Web (HTML) portalini OYUNUN ICINDEN acar
			if(mwBtnBorder != null)
			{
				var overMw:Bool = FlxG.mouse.overlaps(mwBtnBorder);
				mwBtnBg.color = overMw ? 0xFF342250 : 0xFFFFFFFF;
				mwBtnText.color = overMw ? FlxColor.WHITE : 0xFFFFD34D;

				if(isTouched(mwBtnBorder) || isTouched(mwBtnBg) || isTouched(mwBtnText))
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
					openMioWeb();
					return;
				}
			}

			if(styleBtnLock > 0) styleBtnLock -= elapsed;

			if(isMioMenu)
			{
				updateMioMenu();
				if(selectedSomethin) return;
			}
			else
			{
				if (controls.UI_UP_P)
					changeItem(-1);

				if (controls.UI_DOWN_P)
					changeItem(1);
			}

			var allowMouse:Bool = allowMouse;
			if (isMioMenu) allowMouse = false; // Mio Menu'de fare ile gezinme updateMioMenu() icinde
			if (allowMouse && ((FlxG.mouse.deltaScreenX != 0 && FlxG.mouse.deltaScreenY != 0) || FlxG.mouse.justPressed)) //FlxG.mouse.deltaScreenX/Y checks is more accurate than FlxG.mouse.justMoved
			{
				allowMouse = false;
				FlxG.mouse.visible = true;
				timeNotMoving = 0;

				var selectedItem:FlxSprite;
				switch(curColumn)
				{
					case CENTER:
						selectedItem = menuItems.members[curSelected];
					case LEFT:
						selectedItem = leftItem;
					case RIGHT:
						selectedItem = rightItem;
				}

				if(leftItem != null && FlxG.mouse.overlaps(leftItem))
				{
					allowMouse = true;
					if(selectedItem != leftItem)
					{
						curColumn = LEFT;
						changeItem();
					}
				}
				else if(rightItem != null && FlxG.mouse.overlaps(rightItem))
				{
					allowMouse = true;
					if(selectedItem != rightItem)
					{
						curColumn = RIGHT;
						changeItem();
					}
				}
				else
				{
					var dist:Float = -1;
					var distItem:Int = -1;
					for (i in 0...optionShit.length)
					{
						var memb:FlxSprite = menuItems.members[i];
						if(FlxG.mouse.overlaps(memb))
						{
							var distance:Float = Math.sqrt(Math.pow(memb.getGraphicMidpoint().x - FlxG.mouse.screenX, 2) + Math.pow(memb.getGraphicMidpoint().y - FlxG.mouse.screenY, 2));
							if (dist < 0 || distance < dist)
							{
								dist = distance;
								distItem = i;
								allowMouse = true;
							}
						}
					}

					if(distItem != -1 && selectedItem != menuItems.members[distItem])
					{
						curColumn = CENTER;
						curSelected = distItem;
						changeItem();
					}
				}
			}
			else if(!isMioMenu)
			{
				timeNotMoving += elapsed;
				if(timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			if(!isMioMenu) switch(curColumn)
			{
				case CENTER:
					if(controls.UI_LEFT_P && leftOption != null)
					{
						curColumn = LEFT;
						changeItem();
					}
					else if(controls.UI_RIGHT_P && rightOption != null)
					{
						curColumn = RIGHT;
						changeItem();
					}

				case LEFT:
					if(controls.UI_RIGHT_P)
					{
						curColumn = CENTER;
						changeItem();
					}

				case RIGHT:
					if(controls.UI_LEFT_P)
					{
						curColumn = CENTER;
						changeItem();
					}
			}

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if (!isMioMenu && (controls.ACCEPT || (FlxG.mouse.overlaps(menuItems, FlxG.camera) && FlxG.mouse.justPressed && allowMouse)))
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				selectedSomethin = true;
				FlxG.mouse.visible = false;

				if (ClientPrefs.data.flashing)
					FlxFlicker.flicker(magenta, 1.1, 0.15, false);

				var item:FlxSprite;
				var option:String;
				switch(curColumn)
				{
					case CENTER:
						option = optionShit[curSelected];
						item = menuItems.members[curSelected];

					case LEFT:
						option = leftOption;
						item = leftItem;

					case RIGHT:
						option = rightOption;
						item = rightItem;
				}

				FlxFlicker.flicker(item, 1, 0.06, false, false, function(flick:FlxFlicker)
				{
					switch (option)
					{
						case 'story_mode':
							MusicBeatState.switchState(new StoryMenuState());
						case 'freeplay':
							MusicBeatState.switchState(new FreeplayState());

						#if MODS_ALLOWED
						case 'mods':
							MusicBeatState.switchState(new ModsMenuState());
						#end

						#if ACHIEVEMENTS_ALLOWED
						case 'achievements':
							MusicBeatState.switchState(new AchievementsMenuState());
						#end

						case 'credits':
							MusicBeatState.switchState(new CreditsState());
						case 'options':
							MusicBeatState.switchState(new OptionsState());
							OptionsState.onPlayState = false;
							if (PlayState.SONG != null)
							{
								PlayState.SONG.arrowSkin = null;
								PlayState.SONG.splashSkin = null;
								PlayState.stageUI = 'normal';
							}
						case 'donate':
							CoolUtil.browserLoad('https://ninja-muffin24.itch.io/funkin');
							selectedSomethin = false;
							item.visible = true;
						default:
							trace('Menu Item ${option} doesn\'t do anything');
							selectedSomethin = false;
							item.visible = true;
					}
				});
				
				for (memb in menuItems)
				{
					if(memb == item)
						continue;

					FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
				}
			}
			else if (controls.justPressed('debug_1') || touchPad.buttonE.justPressed)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
		}

		super.update(elapsed);
	}

	function changeItem(change:Int = 0)
	{
		if(isMioMenu)
		{
			if(change != 0 && mioItems.length > 0)
			{
				mioSelected = FlxMath.wrap(mioSelected + change, 0, mioItems.length - 1);
				refreshMioMenu(true);
			}
			return;
		}

		if(change != 0) curColumn = CENTER;
		curSelected = FlxMath.wrap(curSelected + change, 0, optionShit.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'));

		for (item in menuItems)
		{
			item.animation.play('idle');
			item.centerOffsets();
		}

		var selectedItem:FlxSprite;
		switch(curColumn)
		{
			case CENTER:
				selectedItem = menuItems.members[curSelected];
			case LEFT:
				selectedItem = leftItem;
			case RIGHT:
				selectedItem = rightItem;
		}
		selectedItem.animation.play('selected');
		selectedItem.centerOffsets();
		camFollow.y = selectedItem.getGraphicMidpoint().y;
	}
}
