package substates;

import backend.BotDuel;
import backend.Matchmaking;
import backend.UserSession;

/**
 * MAÇ SONUCU
 * ------------------------------------------------------------------
 * VS maçı (bot veya arkadaş) bitince açılır: kim kazandı, skorlar ne,
 * yeni puan ne oldu. "DEVAM" ile ana menüye döner.
 * ------------------------------------------------------------------
 */
class MatchResultSubState extends MusicBeatSubstate
{
	static inline var GOLD:Int = 0xFFFFD34D;
	static inline var GREEN:Int = 0xFF8CFF8C;
	static inline var RED:Int = 0xFFFF6E6E;
	static inline var CYAN:Int = 0xFF66E0FF;
	static inline var DIM:Int = 0xFF9A90B8;

	var playerScore:Int;
	var rivalScore:Int;
	var rivalName:String;
	var won:Bool;
	var drawn:Bool;
	var accuracy:Float = 0;

	var panel:FlxSprite;
	var title:FlxText;
	var nameLine:FlxText;
	var scores:FlxText;
	var detail:FlxText;
	var contTxt:FlxText;

	var lock:Float = 0.6;

	public function new(playerScore:Int, rivalScore:Int, rivalName:String, accuracy:Float = 0)
	{
		super();
		controls.isInSubstate = true;

		this.playerScore = playerScore;
		this.rivalScore = rivalScore;
		this.rivalName = (rivalName == null || rivalName.length == 0) ? 'RAKİP' : rivalName;
		this.won = playerScore > rivalScore;
		this.drawn = playerScore == rivalScore;
		this.accuracy = accuracy;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.88;
		bg.scrollFactor.set();
		add(bg);

		panel = new FlxSprite(240, 130).makeGraphic(800, 460, 0xFF140E22);
		panel.alpha = 0.95;
		panel.scrollFactor.set();
		add(panel);

		var edge:FlxSprite = new FlxSprite(240, 130).makeGraphic(800, 5, won ? GREEN : (drawn ? GOLD : RED));
		edge.scrollFactor.set();
		add(edge);

		title = new FlxText(240, 168, 800, drawn ? 'BERABERE' : (won ? 'KAZANDIN!' : 'KAYBETTİN'), 56);
		title.setFormat(Paths.font('vcr-tr.ttf'), 56, won ? GREEN : (drawn ? GOLD : RED),
			CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 3;
		title.scrollFactor.set();
		add(title);

		// iki sütun: SEN ve rakip
		nameLine = new FlxText(240, 262, 800, '', 22);
		nameLine.setFormat(Paths.font('vcr-tr.ttf'), 22, DIM, CENTER);
		nameLine.scrollFactor.set();
		add(nameLine);
		nameLine.text = 'SEN' + '          vs          ' + rivalName.toUpperCase();

		scores = new FlxText(240, 300, 800, '', 64);
		scores.setFormat(Paths.font('vcr-tr.ttf'), 64, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		scores.borderSize = 4;
		scores.scrollFactor.set();
		add(scores);
		scores.text = playerScore + '   -   ' + rivalScore;

		detail = new FlxText(240, 392, 800, '', 22);
		detail.setFormat(Paths.font('vcr-tr.ttf'), 22, CYAN, CENTER);
		detail.scrollFactor.set();
		add(detail);

		var lines:Array<String> = [];
		if(BotDuel.totalNotes > 0)
			lines.push('BOT ZORLUĞU: ' + BotDuel.label(BotDuel.difficulty));
		// Isabet oranina gore carpan (kullanici tablosu)
		lines.push('ÇARPAN: ' + backend.ScoreMultiplier.describe(accuracy));
		detail.text = lines.join('     |     ');

		contTxt = new FlxText(240, 512, 800, 'DEVAM  ->', 30);
		contTxt.setFormat(Paths.font('vcr-tr.ttf'), 30, GOLD, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		contTxt.borderSize = 2;
		contTxt.scrollFactor.set();
		add(contTxt);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(lock > 0) { lock -= elapsed; return; }

		var go:Bool = controls.ACCEPT || controls.BACK;
		if(TouchUtil.justPressed && TouchUtil.overlapsComplex(contTxt)) go = true;
		if(FlxG.mouse.justPressed && FlxG.mouse.overlaps(contTxt)) go = true;

		// Rakip HUD'unu ve mac durumunu temizle
		BotDuel.resetSession();
		Matchmaking.leave();

		if(go) close();
	}

	override function close()
	{
		super.close();
		FlxG.sound.play(Paths.sound('confirmMenu'));
		// ONEMLI: odadan CIK. Cikmazsak roomCode kalici olur; bir sonraki
		// oyun "online mac" sanilir ve rakibin skoru eski odadan gelir
		// (kullanici: "diger cihaz oynayamiyo, freeplayde oynaniyo gibi").
		try { backend.Matchmaking.leave(); } catch(e:Dynamic) {}
		try { backend.BotDuel.resetSession(); } catch(e:Dynamic) {}
		// Sonuc ekrani kapandiginda ana menuye don
		MusicBeatState.switchState(new states.MainMenuState());
	}
}
