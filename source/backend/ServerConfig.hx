package backend;

/**
 * Hesap sunucusu (puan / liderlik / yonetim) adresi icin TEK kaynak.
 * Baska paketlerden statik alan okumak yerine buradan alinir.
 */
class ServerConfig
{
	public static var URL:String = "https://dark-mio-engine.onrender.com";

	/** Sondaki '/' karakterleri temizlenmis adres. */
	public static function base():String
	{
		var url:String = URL;
		if(url == null || url.length == 0) url = "https://dark-mio-engine.onrender.com";
		while(url.endsWith('/')) url = url.substring(0, url.length - 1);
		return url;
	}
}
