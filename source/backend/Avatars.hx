package backend;

import openfl.display.BitmapData;
import openfl.display.Loader;
import openfl.display.LoaderInfo;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.ByteArray;
import haxe.io.Bytes;
import haxe.crypto.Base64;
import haxe.Http;
import haxe.Json;

/**
 * PROFİL FOTOĞRAFLARI (avatar)
 * ==================================================================
 * Web sitesinden yüklenen kare fotoğraf oyunda isim yanında gösterilir.
 *
 * Akış:
 *   1) webUpload  -> site fotoğrafı Supabase'e (users.avatar) yazar
 *   2) /profile   -> oyun avatar alanını JSON içinde alır
 *   3) load()     -> base64'ü çözüp BitmapData'ya çevirir, önbelleğe alır
 *
 * Fotoğraf yoksa null döner; çağıran taraf baş harfli rozet çizer.
 * Önbellek kullanıcı adına göre tutulur (aynı hesap tekrar sorgulanmaz).
 * ==================================================================
 */
class Avatars
{
	// kullanici adi (kucuk harf) -> BitmapData
	static var _cache:Map<String, BitmapData> = new Map();
	// kullanici adi (kucuk harf) -> yukleniyor mu
	static var _loading:Map<String, Bool> = new Map();

	static function key(username:String):String
	{
		return (username == null) ? '' : username.toLowerCase();
	}

	/** Önbellekteki avatar (yüklenmediyse null). */
	public static function cached(username:String):BitmapData
	{
		if (username == null) return null;
		var v:BitmapData = _cache.get(key(username));
		return v;
	}

	/** Avatar verisi hazır mı (yükleme denemesi bitti mi). */
	public static function isReady(username:String):Bool
	{
		var k:String = key(username);
		return _cache.exists(k) && !_loading.exists(k);
	}

	/**
	 * data:image/png;base64,... biçimindeki metni BitmapData'ya çevirir.
	 * @param dataUri sunucudan gelen avatar alanı
	 * @param username önbellek anahtarı
	 * @param onReady sonuç hazır olunca çağrılır (null olabilir)
	 */
	public static function load(dataUri:String, username:String, ?onReady:BitmapData->Void):Void
	{
		if (username == null) return;
		var k:String = key(username);

		if (_cache.exists(k))
		{
			if (onReady != null) onReady(_cache.get(k));
			return;
		}
		if (dataUri == null || dataUri.length < 32)
		{
			// Fotograf yok. Kalici olarak "yok" damgasi BASMIYORUZ: kullanici
			// sonradan siteye fotograf yukleyebilir. Sadece bilgi veriyoruz.
			if (onReady != null) onReady(null);
			return;
		}
		if (_loading.exists(k)) return;   // zaten yükleniyor

		_loading.set(k, true);
		_apply(dataUri, k, onReady);
	}

	/** Sunucudan avatar alanını çekip yükler (profil JSON'u avatar içermiyorsa). */
	public static function fetch(username:String, ?onReady:BitmapData->Void):Void
	{
		if (username == null) return;
		var k:String = key(username);
		if (_cache.exists(k) || _loading.exists(k))
		{
			if (onReady != null) onReady(cached(username));
			return;
		}

		_loading.set(k, true);

		var doRequest = function() {
			var body:String = null;
			var err:String = null;
			try
			{
				var url:String = ServerConfig.base() + '/avatar?username=' + StringTools.urlEncode(username);
				var http:Http = new Http(url);
				http.cnxTimeout = 25;
				http.onData = function(d:String) body = d;
				http.onError = function(e:String) err = e;
				http.request(false);
			}
			catch (e:Dynamic) { err = Std.string(e); }

			if (body != null)
			{
				try
				{
					var parsed:Dynamic = Json.parse(body);
					if (parsed != null && parsed.avatar != null)
					{
						_apply(Std.string(parsed.avatar), k, onReady);
						return;
					}
				}
				catch (e:Dynamic) {}
			}

			// BULUNAMADI: "yok" olarak onbellege YAZMIYORUZ. Kullanici sonradan
			// fotoğraf yukleyebilir; kalici null yazarsak bir daha hic sormayiz
			// ve fotograf asla gorunmez. Sadece _loading temizlenir.
			_loading.remove(k);
			if (onReady != null) onReady(null);
		};

		#if sys
		sys.thread.Thread.create(doRequest);
		#else
		doRequest();
		#end
	}

	static function _apply(dataUri:String, k:String, onReady:BitmapData->Void):Void
	{
		try
		{
			var comma:Int = dataUri.indexOf(',');
			if (comma < 0) throw 'gecersiz data uri';
			var b64:String = dataUri.substr(comma + 1);

			var raw:Bytes = Base64.decode(b64);
			var ba:ByteArray = ByteArray.fromBytes(raw);

			var loader:Loader = new Loader();
			loader.contentLoaderInfo.addEventListener(Event.COMPLETE, function(e:Event) {
				try
				{
					var info:LoaderInfo = cast e.target;
					var bmp:BitmapData = new BitmapData(info.width, info.height, true, 0x00000000);
					bmp.draw(cast info.content);
					_cache.set(k, bmp);
					_loading.remove(k);
					if (onReady != null) onReady(bmp);
				}
				catch (err:Dynamic)
				{
					_cache.set(k, null);
					_loading.remove(k);
					if (onReady != null) onReady(null);
				}
			});

			loader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent) {
				_cache.set(k, null);
				_loading.remove(k);
				if (onReady != null) onReady(null);
			});

			loader.loadBytes(ba);
		}
		catch (e:Dynamic)
		{
			_cache.set(k, null);
			_loading.remove(k);
			if (onReady != null) onReady(null);
		}
	}

	/** Çıkışta çağrılabilir. */
	public static function clear():Void
	{
		for (v in _cache)
		{
			if (v != null)
			{
				try { v.dispose(); v.disposeImage(); } catch (e:Dynamic) {}
			}
		}
		_cache = new Map();
		_loading = new Map();
	}
}
