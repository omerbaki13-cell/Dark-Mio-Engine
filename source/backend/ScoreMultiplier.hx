package backend;

/**
 * VS PUAN ÇARPANI
 * ------------------------------------------------------------------
 * Kullanıcı isteği (VS maçlarında kazanılan puan):
 *
 *     İSABET ORANI        ÇARPAN
 *     70'in altı           1  (çarpan yok)
 *     70 - 74.99           2x
 *     75 - 79.99           5x
 *     80 - 84.99           8x
 *     85 - 89.99          10x
 *     90 - 100            10x
 *
 * NOT: 85-89 ile 90-100 ikisi de 10x çıktı. Kullanıcı "85 e 8" yazmış
 * olabilir (80-84 = 5x, 85-89 = 8x) ama yazdığı sıra net: 80 -> 5,
 * 85 -> 8, 90 ve 100 -> 10. Bu yüzden tablo BİREBİR yazıldığı gibi
 * uygulanır; değiştirmek istenirse tek yer burasıdır.
 * ------------------------------------------------------------------
 */
class ScoreMultiplier
{
	/** İsabet oranı (0..1) -> çarpan. */
	public static function forAccuracy(acc:Float):Int
	{
		if(Math.isNaN(acc)) return 1;
		var pct:Float = acc * 100;

		if(pct >= 90) return 10;
		if(pct >= 85) return 10;   // tabloda 85 -> 8 ise burayi 8 yap
		if(pct >= 80) return 8;
		if(pct >= 75) return 5;
		if(pct >= 70) return 2;
		return 1;                  // 70 altı: çarpma yok
	}

	/** Menü/ekranda gösterilecek kısa metin. */
	public static function describe(acc:Float):String
	{
		var m:Int = forAccuracy(acc);
		return (m <= 1) ? 'ÇARPAN YOK (%70 altı)' : 'x' + m;
	}
}
