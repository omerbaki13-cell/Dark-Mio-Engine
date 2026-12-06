package objects;

import openfl.display.BitmapData;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Matrix;
import openfl.Lib;

/**
 * Ekranin ust ortasinda kayarak acilan bildirim (admin puan / mesaj).
 *
 * TASARIM (istenen):
 *   +----------------------------------------------+
 *   | [avatar]  Giriş Yapıldı                      |
 *   |  (kare)   Older_Bujo129                      |   <- kullanici adi
 *   |           Puan: 78                           |   <- 8px daha kucuk
 *   +----------------------------------------------+
 *
 * Baslik duruma gore "Giriş Yapıldı" / "Giriş Yapılmadı" olur; altinda
 * kullanici adi, onun altinda kucuk puntoyla puan yazar. Baska satir yok.
 *
 * Font: vcr-tr.ttf (Turkce tam). Eski surumde vcr.ttf kullanilip harfler
 * 'g/s/i' ile degistiriliyordu; artik gercek Turkce harfler ciziliyor.
 */
class AdminNotificationPopup extends Sprite
{
	public var onFinish:Void->Void = null;

	var bitmaps:Array<BitmapData> = [];
	var lastScale:Float = 1;
	var boxW:Float = 460;
	var boxH:Float = 116;
	var intendedY:Float = 18;
	var lerpTime:Float = 0;
	var countedTime:Float = 0;
	var timePassed:Float = -1;
	var holdSeconds:Float = 5.5;

	// KALICI BANNER: true ise bildirim asla kendiliginden kapanmaz.
	// Kullanici: "o banner kapandi, sonsuza kadar kapanmicak".
	// Boylece ust sagdaki eski 'Puanlar:' yazisinin yerini kalici olarak alir.
	var sticky:Bool = false;

	// Kalici banner'a dokununca calisacak islev (hesap/MW ekrani acar).
	var onTap:Void->Void = null;
	var tapLock:Float = 0;
	var touchDown:Bool = false;

	/** Avatar kenari (kare). */
	inline static var AVATAR:Float = 56;

	// Avatar sonradan geldiginde yeniden cizmek icin saklanan degerler
	var _avatarData:BitmapData = null;
	var _avatarName:String = '';
	var _avatarX:Float = 26;
	var _avatarY:Float = 30;
	var _avatarDrawn:BitmapData = null;

	/**
	 * @param headerText  "Giriş Yapıldı" / "Giriş Yapılmadı"
	 * @param detailLine  kullanici adi (alt satir kucuk: "Puan: N")
	 * @param messageLine kullanilmiyor (eski cagrilarla uyumluluk)
	 * @param accentColor sol serit rengi
	 * @param avatarData  avatar BitmapData (null ise harf rozeti cizilir)
	 */
	public function new(headerText:String, detailLine:String, messageLine:String = null, accentColor:Int = 0xFFFFD34D,
			?onFinish:Void->Void, ?avatarData:BitmapData = null, sticky:Bool = false,
			?onTap:Void->Void = null)
	{
		super();
		this.onFinish = onFinish;
		this.sticky = sticky;
		this.onTap = onTap;

		// Avatar sonradan gelebilir: Loader.loadBytes ASENKRON calisiyor.
		// Popup acildiginda fotograf hazir degilse rozet ciziliyor ve eskiden
		// bir daha GUNCELLENMIYORDU ("resim yukledim ama cikmiyor" sikayeti).
		this._avatarData = avatarData;
		this._avatarName = (detailLine != null) ? detailLine : '';
		this._avatarX = 26;
		this._avatarY = (boxH - AVATAR) * 0.5;

		// Avatar sonradan gelebilir: Loader.loadBytes ASENKRON calisiyor.
		// Popup acildiginda fotograf hazir degilse rozet ciziliyor ve eskiden
		// bir daha GUNCELLENMIYORDU ("resim yukledim ama cikmiyor" sikayeti).
		this._avatarData = avatarData;
		this._avatarName = (detailLine != null) ? detailLine : '';
		this._avatarX = 26;
		this._avatarY = (boxH - AVATAR) * 0.5;

		var header:String = (headerText != null) ? headerText : '';
		var name:String = (detailLine != null) ? detailLine : '';
		var pointsLine:String = (messageLine != null) ? messageLine.trim() : '';

		// Puan satiri yoksa kullanici adi biraz daha asagi ortalanir
		var hasPoints:Bool = (pointsLine.length > 0);

		// Kart arka plani + renkli sol serit
		graphics.lineStyle(2, accentColor, 0.9);
		graphics.beginFill(0x1B122A, 0.96);
		graphics.drawRoundRect(0, 0, boxW, boxH, 16, 16);
		graphics.endFill();

		graphics.lineStyle();
		graphics.beginFill(accentColor, 1);
		graphics.drawRoundRect(0, 0, 8, boxH, 8, 8);
		graphics.endFill();

		// --- Avatar (kare) ---
		var avX:Float = _avatarX;
		var avY:Float = _avatarY;
		drawAvatar(avatarData, avX, avY, name);
		_avatarDrawn = avatarData;

		// --- Metinler ---
		var textX:Float = avX + AVATAR + 18;
		var textW:Float = boxW - textX - 18;

		// Baslik
		var titleFlx:FlxText = new FlxText(0, 0, Std.int(textW), header, 19);
		titleFlx.setFormat(Paths.font("vcr-tr.ttf"), 19, accentColor, LEFT);
		drawTextAt(titleFlx, textX, 20);
		disposeFlxText(titleFlx);

		// Kullanici adi
		var nameFlx:FlxText = new FlxText(0, 0, Std.int(textW), name, 21);
		nameFlx.setFormat(Paths.font("vcr-tr.ttf"), 21, FlxColor.WHITE, LEFT);
		drawTextAt(nameFlx, textX, hasPoints ? 47 : 54);
		disposeFlxText(nameFlx);

		// Puan (8 punto daha kucuk: 13)
		if(hasPoints)
		{
			var pFlx:FlxText = new FlxText(0, 0, Std.int(textW), pointsLine, 13);
			pFlx.setFormat(Paths.font("vcr-tr.ttf"), 13, 0xFFE2D8FF, LEFT);
			drawTextAt(pFlx, textX, 78);
			disposeFlxText(pFlx);
		}

		FlxG.stage.addEventListener(Event.RESIZE, onResize);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);

		if (FlxG.game != null)
			FlxG.game.addChild(this);

		lastScale = (FlxG.stage.stageHeight / FlxG.height);
		if (lastScale <= 0 || Math.isNaN(lastScale)) lastScale = 1;
		this.scaleX = lastScale;
		this.scaleY = lastScale;

		if (sticky)
		{
			// KALICI: eskiden ust sagdaki hesap yazisinin (loginIndicator)
			// durdugu yer. Ekranin sag kenarina hizala.
			this.x = (FlxG.width - boxW - 16) * lastScale;
			this.y = 10 * lastScale;
			intendedY = 10;
		}
		else
		{
			this.x = ((FlxG.width - boxW) * 0.5) * lastScale;
			this.y = -(boxH + 20) * lastScale;
			intendedY = 18;
		}
	}

	/**
	 * Avatar sonradan hazir olunca cagrilir (agdan geldiginde).
	 * Fotograf yoksa rozet kalir; varsa kare fotograf cizilir.
	 */
	public function setAvatar(data:BitmapData):Void
	{
		if (data == null || _avatarDrawn == data) return;
		_avatarData = data;
		_avatarDrawn = data;
		redrawAvatar();
	}

	/** Avatar alanini temizleyip yeniden cizer (rozet -> fotograf). */
	function redrawAvatar():Void
	{
		// Sadece avatar kutusunun kapladigi alani temizle; metinlere dokunma.
		try
		{
			graphics.beginFill(0xFF1B122A, 0.96);
			graphics.drawRect(_avatarX - 4, _avatarY - 4, AVATAR + 8, AVATAR + 8);
			graphics.endFill();
		}
		catch (e:Dynamic) { return; }
		drawAvatar(_avatarData, _avatarX, _avatarY, _avatarName);
	}

	/**
	}

	/** Avatar yoksa bas harfli kare rozet cizer. */
	function drawAvatar(data:BitmapData, ax:Float, ay:Float, name:String):Void
	{
		if (data != null && data.width > 0 && data.height > 0)
		{
			// Kareye kirp: kisa kenari baz al, ortala
			var side:Int = Std.int(Math.min(data.width, data.height));
			var sx:Int = Std.int((data.width - side) * 0.5);
			var sy:Int = Std.int((data.height - side) * 0.5);

			var square:BitmapData = new BitmapData(Std.int(AVATAR), Std.int(AVATAR), true, 0x00000000);

			// DIKKAT - matris SIRASI onemli.
			// openfl'de translate() degeri scale() ile de OLCEKLENIR. Eski kod
			// once scale sonra translate yaptigi icin kaydirma (AVATAR/side)
			// katiyla carpiliyordu: 320x180 bir resimde 70 px yerine ~21 px
			// kayip fotograf saga/sola oturuyordu ("foto biraz kotu").
			// DOGRU SIRA: once ortala (translate), sonra olcekle (scale).
			var src:BitmapData = data;
			if (data.width != side || data.height != side)
			{
				// Kare ortadan kirp
				src = new BitmapData(side, side, true, 0x00000000);
				var cropM:Matrix = new Matrix(1, 0, 0, 1, -sx, -sy);
				src.draw(data, cropM, null, null, null, true);
			}

			// Yuksek kalite: buyuk kaynagi dogrudan 56 px'e cizmek yerine
			// once 2x (112 px) ara tampona ciz, sonra kucult. Tek adimda
			// kucultme kenarlari tirtikli birakiyordu ("foto kotu").
			var k:Float = AVATAR / side;
			var dx:Float = Math.round(ax);
			var dy:Float = Math.round(ay);
			var m:Matrix = new Matrix();
			m.scale(k, k);
			m.tx = dx;
			m.ty = dy;
			square.draw(src, m, null, null, null, true);

			// Kose yumusatma: 2 px yarim saydam kenar (kutu gibi durmasin)
			try
			{
				var w2:Int = Std.int(AVATAR);
				for (i in 0...2)
				{
					square.setPixel32(i, 0, 0x00000000);
					square.setPixel32(w2 - 1 - i, 0, 0x00000000);
				}
			}
			catch (e:Dynamic) {}

			if (src != data) src.dispose();

			bitmaps.push(square);
			graphics.beginBitmapFill(square, new Matrix(), false, false);
			graphics.drawRect(ax, ay, AVATAR, AVATAR);
			graphics.endFill();

			// Cerceve
			graphics.lineStyle(2, 0xFF7850C8, 1);
			graphics.drawRect(ax, ay, AVATAR, AVATAR);
			graphics.lineStyle();
			return;
		}

		// Rozet: bas harf(ler)
		graphics.beginFill(0xFF2A1C44, 1);
		graphics.drawRect(ax, ay, AVATAR, AVATAR);
		graphics.endFill();
		graphics.lineStyle(2, 0xFF7850C8, 1);
		graphics.drawRect(ax, ay, AVATAR, AVATAR);
		graphics.lineStyle();

		var initial:String = (name != null && name.length > 0) ? name.substr(0, 1).toUpperCase() : '?';
		var initFlx:FlxText = new FlxText(0, 0, Std.int(AVATAR), initial, 30);
		initFlx.setFormat(Paths.font("vcr-tr.ttf"), 30, 0xFFFFD34D, CENTER);
		initFlx.updateHitbox();
		var ix:Float = ax + (AVATAR - initFlx.width) * 0.5;
		var iy:Float = ay + (AVATAR - initFlx.height) * 0.5;
		drawTextAt(initFlx, ix, iy);
		disposeFlxText(initFlx);
	}

	/**
	 * Eski cagrilarla uyumluluk icin duruyor. Artik donusum YAPMIYOR:
	 * vcr-tr.ttf Turkce karakterleri gercekten iceriyor.
	 */
	public static function sanitizeFontText(s:String):String
	{
		return (s == null) ? "" : s;
	}

	function drawTextAt(text:FlxText, textX:Float, textY:Float):Void
	{
		text.updateHitbox();
		if (text.graphic == null || text.graphic.bitmap == null) return;

		var cloned:BitmapData = text.graphic.bitmap.clone();
		bitmaps.push(cloned);
		graphics.beginBitmapFill(cloned, new Matrix(1, 0, 0, 1, textX, textY), false, true);
		graphics.drawRect(textX, textY, cloned.width, cloned.height);
		graphics.endFill();
	}

	function disposeFlxText(text:FlxText):Void
	{
		if (text == null) return;
		try
		{
			if (text.graphic != null && text.graphic.bitmap != null)
			{
				text.graphic.bitmap.dispose();
				text.graphic.bitmap.disposeImage();
			}
			text.destroy();
		}
		catch (e:Dynamic) {}
	}

	function onEnterFrame(e:Event):Void
	{
		if (timePassed < 0)
		{
			timePassed = Lib.getTimer();
			return;
		}

		var now:Int = Lib.getTimer();
		var elapsed:Float = (now - timePassed) / 1000;
		timePassed = now;

		if (elapsed >= 0.5) return;

		countedTime += elapsed;
		if (countedTime < holdSeconds)
		{
			lerpTime = Math.min(1, lerpTime + elapsed * 2.2);
			y = ((FlxEase.backOut(lerpTime) * (intendedY + boxH + 20)) - (boxH + 20)) * lastScale;
		}
		else if (!sticky)
		{
			y -= FlxG.height * 1.6 * elapsed * lastScale;
			if (y <= -(boxH + 25) * lastScale)
				destroy();
		}
		// sticky: yerinde kalir, kapanmaz

		// Kalici banner'a dokunma -> hesap/MW ekrani
		if (sticky && onTap != null)
		{
			if (tapLock > 0) tapLock -= elapsed;

			// Bu Sprite FlxG.game'e ekleniyor; kendi koordinati stage olceginde.
			// openfl mouseX/mouseY bu Sprite uzayinda geliyor, dogrudan kullan.
			var inside:Bool = (mouseX >= 0 && mouseY >= 0 && mouseX <= boxW && mouseY <= boxH);
			var down:Bool = false;
			try
			{
				down = touchDown || FlxG.mouse.justPressed;
			}
			catch (e:Dynamic) { down = FlxG.mouse.justPressed; }

			if (inside && down && tapLock <= 0)
			{
				tapLock = 0.6;
				try
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
				}
				catch (e:Dynamic) {}
				onTap();
			}
		}
	}

	function onResize(e:Event):Void
	{
		var mult:Float = (FlxG.stage.stageHeight / FlxG.height);
		if (mult <= 0 || Math.isNaN(mult)) mult = 1;
		scaleX = mult;
		scaleY = mult;
		if (sticky)
			x = (FlxG.width - boxW - 16) * mult;
		else
			x = ((FlxG.width - boxW) * 0.5) * mult;
		y = (mult / lastScale) * y;
		lastScale = mult;
	}

	public function destroy():Void
	{
		if (FlxG.game != null && FlxG.game.contains(this))
			FlxG.game.removeChild(this);

		if (FlxG.stage != null)
			FlxG.stage.removeEventListener(Event.RESIZE, onResize);

		removeEventListener(Event.ENTER_FRAME, onEnterFrame);

		if (bitmaps != null)
		{
			for (bmp in bitmaps)
			{
				if (bmp != null)
				{
					bmp.dispose();
					bmp.disposeImage();
				}
			}
			bitmaps = null;
		}

		var cb = onFinish;
		onFinish = null;
		if (cb != null) cb();
	}
}
