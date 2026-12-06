package backend;

/**
 * BOT RAKİP
 * ------------------------------------------------------------------
 * Kullanıcı isteği: "Bot seçilen zorluğa göre oynayacak, bazen kazanacak
 * bazen kaybedecek."
 *
 * Bot, şarkının GERÇEK notalarını bilir (toplam nota sayısı, süre). Her
 * nota için bir isabet olasılığı hesaplar ve o nota için bir puan üretir.
 * Böylece skoru şarkıyla birlikte doğal biçimde yükselir; sabit bir sayı
 * yazmıyoruz.
 *
 * Zorluklar:
 *   Kolay     -> isabet %62, nota başına ortalama ~250 puan
 *   İyi       -> isabet %80, ~290
 *   Zor       -> isabet %92, ~320
 *   İmkansız  -> isabet %99, ~345  (botplay seviyesi)
 */
class BotDuel
{
	public static var difficulty:String = 'iyi';

	/**
	 * VS macinda SOL tarafta (dad) gorunecek RAKIP karakteri.
	 * null/bos ise sarkinin kendi player2'si kullanilir.
	 * Kullanici: "birisi rakip birisi bf olcak" -> boylece iki taraf
	 * farkli karakter olur ve birbirine karsi oynuyor gorunur.
	 */
	public static var opponentCharacter:String = null;

	public static function setOpponent(name:String):Void
	{
		opponentCharacter = (name != null && name.length > 0) ? name : null;
	}
	public static var active:Bool = false;

	/** Şarkıdaki toplam normal nota sayısı */
	public static var totalNotes:Int = 0;
	/** Botun şu ana kadar puanladığı nota sayısı */
	public static var notesDone:Int = 0;
	/** Botun canlı skoru */
	public static var score:Int = 0;
	public static var misses:Int = 0;
	public static var done:Bool = false;

	static var hitChance:Float = 0.80;
	static var avgPerNote:Float = 290;

	public static function difficulties():Array<String>
		return ['kolay', 'iyi', 'zor', 'imkansiz'];

	/** Menüde gösterilecek Türkçe ad. */
	public static function label(d:String):String
	{
		return switch(d)
		{
			case 'kolay': 'KOLAY';
			case 'zor': 'ZOR';
			case 'imkansiz': 'İMKANSIZ';
			default: 'İYİ';
		}
	}

	/** Zorluğa göre parametreleri kurar. */
	public static function configure(d:String):Void
	{
		difficulty = d;
		switch(d)
		{
			case 'kolay':
				hitChance = 0.62;
				avgPerNote = 250;
			case 'zor':
				hitChance = 0.92;
				avgPerNote = 320;
			case 'imkansiz':
				hitChance = 0.99;
				avgPerNote = 345;
			default: // iyi
				hitChance = 0.80;
				avgPerNote = 290;
		}
	}

	/** Yeni maç için sıfırlar. */
	public static function reset(total:Int):Void
	{
		active = true;
		totalNotes = Std.int(Math.max(1, total));
		notesDone = 0;
		score = 0;
		misses = 0;
		done = false;
	}

	/**
	 * Botu bir adım ilerletir. `playerNotesDone` oyuncunun o ana kadar
	 * puanladığı nota sayısıdır; bot ondan geri kalmaz (aynı tempoda oynar).
	 */
	public static function tick(playerNotesDone:Int):Void
	{
		if(!active || done) return;

		// Bot, oyuncuyla aynı hızda ilerler (oyuncu 3 nota vurduysa bot da
		// 3 notayı denemiş olur). Böylece skorlar yan yana anlamlı olur.
		var target:Int = Std.int(Math.min(totalNotes, playerNotesDone));
		while(notesDone < target)
		{
			notesDone++;
			if(Math.random() <= hitChance)
				score += Std.int(avgPerNote * (0.85 + Math.random() * 0.3));
			else
				misses++;
		}

		if(notesDone >= totalNotes)
		{
			done = true;
			active = false;
		}
	}

	/** Oyuncu kazandı mı? */
	public static function playerWins(playerScore:Int):Bool
		return playerScore > score;

	public static function resetSession():Void
	{
		active = false;
		totalNotes = 0;
		notesDone = 0;
		score = 0;
		misses = 0;
		done = false;
	}
}
