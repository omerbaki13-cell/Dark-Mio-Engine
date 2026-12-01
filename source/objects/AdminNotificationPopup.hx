package objects;

import openfl.display.BitmapData;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Matrix;
import openfl.Lib;

/**
 * Ekranin ust ortasinda kayarak acilan admin puan / mesaj bildirimi.
 * OpenFL Sprite olarak FlxG.game icine eklenir; boylece ekran (state)
 * degisse bile bildirim kaybolmaz ve hem masaustu hem mobilde gorunur.
 */
class AdminNotificationPopup extends Sprite
{
	public var onFinish:Void->Void = null;

	var bitmaps:Array<BitmapData> = [];
	var lastScale:Float = 1;
	var boxW:Float = 520;
	var boxH:Float = 116;
	var intendedY:Float = 18;
	var lerpTime:Float = 0;
	var countedTime:Float = 0;
	var timePassed:Float = -1;
	var holdSeconds:Float = 5.5;

	public function new(headerText:String, detailLine:String, messageLine:String = null, accentColor:Int = 0xFFFFD34D, ?onFinish:Void->Void)
	{
		super();
		this.onFinish = onFinish;

		var hasMessage:Bool = (messageLine != null && messageLine.trim().length > 0);
		boxH = hasMessage ? 132 : 98;

		// Kart arka plani + renkli sol / ust serit
		graphics.lineStyle(2, accentColor, 0.9);
		graphics.beginFill(0x1B122A, 0.96);
		graphics.drawRoundRect(0, 0, boxW, boxH, 16, 16);
		graphics.endFill();

		graphics.lineStyle();
		graphics.beginFill(accentColor, 1);
		graphics.drawRoundRect(0, 0, 8, boxH, 8, 8);
		graphics.endFill();

		// Baslik (orn. "ADMIN GONDERDI" / "ADMIN BILDIRIMI")
		var titleFlx:FlxText = new FlxText(0, 0, Std.int(boxW - 36), sanitizeFontText(headerText), 18);
		titleFlx.setFormat(Paths.font("vcr.ttf"), 18, accentColor, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		drawTextAt(titleFlx, 22, 14);
		disposeFlxText(titleFlx);

		// Ana satir (orn. "+50 Puan" veya mesaj)
		var mainFlx:FlxText = new FlxText(0, 0, Std.int(boxW - 36), sanitizeFontText(detailLine), 22);
		mainFlx.setFormat(Paths.font("vcr.ttf"), 22, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		drawTextAt(mainFlx, 22, 42);
		disposeFlxText(mainFlx);

		// Mesaj satiri varsa ekle
		if (hasMessage)
		{
			var cleanMsg:String = messageLine.trim();
			if (cleanMsg.length > 95) cleanMsg = cleanMsg.substr(0, 92) + "...";
			var msgFlx:FlxText = new FlxText(0, 0, Std.int(boxW - 36), sanitizeFontText("Mesaj: " + cleanMsg), 17);
			msgFlx.setFormat(Paths.font("vcr.ttf"), 17, 0xFFE2D8FF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			drawTextAt(msgFlx, 22, 76);
			disposeFlxText(msgFlx);
		}

		FlxG.stage.addEventListener(Event.RESIZE, onResize);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);

		if (FlxG.game != null)
			FlxG.game.addChild(this);

		lastScale = (FlxG.stage.stageHeight / FlxG.height);
		if (lastScale <= 0 || Math.isNaN(lastScale)) lastScale = 1;
		this.scaleX = lastScale;
		this.scaleY = lastScale;
		this.x = ((FlxG.width - boxW) * 0.5) * lastScale;
		this.y = -(boxH + 20) * lastScale;
	}

	/** vcr.ttf icinde olmayan Turkce harfleri okunakli karsiliklarina cevirir. */
	public static function sanitizeFontText(s:String):String
	{
		if (s == null) return "";
		var out:String = s;
		out = StringTools.replace(out, "ğ", "g");
		out = StringTools.replace(out, "Ğ", "G");
		out = StringTools.replace(out, "ı", "i");
		out = StringTools.replace(out, "İ", "I");
		out = StringTools.replace(out, "ş", "s");
		out = StringTools.replace(out, "Ş", "S");
		return out;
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
		else
		{
			y -= FlxG.height * 1.6 * elapsed * lastScale;
			if (y <= -(boxH + 25) * lastScale)
				destroy();
		}
	}

	function onResize(e:Event):Void
	{
		var mult:Float = (FlxG.stage.stageHeight / FlxG.height);
		if (mult <= 0 || Math.isNaN(mult)) mult = 1;
		scaleX = mult;
		scaleY = mult;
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
