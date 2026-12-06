package backend;

import haxe.Http;
import haxe.Json;
import sys.thread.Thread;
import sys.thread.Lock;
import sys.thread.Mutex;

/**
 * ONLINE MAÇ SİSTEMİ
 * ------------------------------------------------------------------
 * İki mod:
 *   1) BOTA KARŞI OYNA  -> sunucu gerekmez, tamamen cihazda çalışır (BotDuel).
 *   2) ARKADAŞLAR       -> oda kodu ile eşleşme (bu sınıf).
 *
 * AKIŞ (arkadaş maçı):
 *   A) createRoom()  -> sunucudan 6 haneli kod alır (POST /room)
 *   B) joinRoom(kod) -> odaya girer (POST /room/:kod/join)
 *   C) hazır olunca  -> start() (POST /room/:kod/start)  her iki istemci de
 *                       aynı start_at zaman damgasını alır
 *   D) oyun sırasında -> sendScore() (POST /room/:kod/score), poll() ile
 *                       rakibin skoru okunur (GET /room/:kod)
 *
 * TASARIM NOTU: Tüm HTTP çağrıları ayrı bir thread'de yapılır; oyun karesi
 * ASLA ağ beklemez. Sonuçlar kilit altında paylaşılan alanlara yazılır.
 */
class Matchmaking
{
	// ---------------- YAPILANDIRMA ----------------
	static var BASE(get, never):String;
	static function get_BASE():String return ServerConfig.base();

	/** Oda sunucusu hazır mı? (ağ hatasında false kalır) */
	public static var reachable:Bool = false;
	public static var lastError:String = null;

	// ---------------- OTURUM DURUMU ----------------
	public static var roomCode:String = null;      // 6 hane
	public static var isHost:Bool = false;
	public static var guestName:String = null;     // rakip adı
	public static var ready:Bool = false;          // rakip katıldı mı
	public static var startAt:Float = 0;           // sunucu zamanı (ms) -> oyun başlangıcı
	public static var opponentScore:Int = 0;       // rakibin canlı skoru
	public static var opponentMisses:Int = 0;
	public static var opponentDone:Bool = false;
	public static var finished:Bool = false;

	/** Ağ işlemi sürüyor mu (buton kilidi için) */
	public static var busy:Bool = false;
	/** Son işlemin sonucu: null -> henüz yok, '' -> başarılı, aksi halde hata */
	public static var status:String = null;

	static var mutex:Mutex = new Mutex();

	// ---------------- YARDIMCILAR ----------------
	static function me():String
	{
		var n:String = UserSession.username;
		if(n == null || n.length == 0) n = 'oyuncu';
		return n;
	}

	/** Ağ işini arka planda çalıştırır. */
	static function async(task:Void->Void):Void
	{
		if(busy) return;
		busy = true;
		status = null;
		Thread.create(function() {
			// DIKKAT: Haxe'te "finally" YOKTUR; bayrak her yolda temizlenmeli
			// yoksa buton sonsuza kadar "mesgul" kalir.
			try
			{
				task();
			}
			catch(e:Dynamic)
			{
				lockSet(function() {
					status = Std.string(e);
					lastError = Std.string(e);
				});
			}
			lockSet(function() busy = false);
		});
	}

	inline static function lockSet(fn:Void->Void):Void
	{
		mutex.acquire();
		try { fn(); } catch(e:Dynamic) {}
		mutex.release();
	}

	static function post(path:String, payload:Dynamic, cb:Dynamic->Void):Void
	{
		var url:String = BASE + path;
		var body:String = Json.stringify(payload);
		var http:Http = new Http(url);
		http.cnxTimeout = 12;
		http.setHeader('Content-Type', 'application/json');
		http.setPostData(body);

		var code:Int = 0;
		var data:String = null;
		var err:String = null;
		http.onStatus = function(st:Int) code = st;
		http.onData = function(d:String) data = d;
		http.onError = function(e:String) err = e;

		try
		{
			http.request(true);
		}
		catch(e:Dynamic)
		{
			err = Std.string(e);
		}

		if(err != null && (data == null || data.length == 0))
		{
			lockSet(function() status = 'sunucuya ulaşılamadı: ' + err);
			return;
		}
		if(code != 200 && code != 201)
		{
			lockSet(function() status = 'sunucu hatası (' + code + ')');
			return;
		}

		var parsed:Dynamic = null;
		try
		{
			parsed = Json.parse(data);
		}
		catch(e:Dynamic) {}
		if(cb != null) cb(parsed);
	}

	static function get(path:String, cb:Dynamic->Void):Void
	{
		var url:String = BASE + path;
		var http:Http = new Http(url);
		http.cnxTimeout = 12;

		var code:Int = 0;
		var data:String = null;
		var err:String = null;
		http.onStatus = function(st:Int) code = st;
		http.onData = function(d:String) data = d;
		http.onError = function(e:String) err = e;

		try
		{
			http.request(false);
		}
		catch(e:Dynamic)
		{
			err = Std.string(e);
		}

		if(err != null && (data == null || data.length == 0))
		{
			lockSet(function() status = 'sunucuya ulaşılamadı: ' + err);
			return;
		}
		var parsed:Dynamic = null;
		try
		{
			parsed = Json.parse(data);
		}
		catch(e:Dynamic) {}
		if(cb != null) cb(parsed);
	}

	// ---------------- DIŞ API ----------------
	/** Sunucunun ayakta olup olmadığını yoklar. */
	public static function ping():Void
	{
		async(function() {
			get('/health', function(r:Dynamic) {
				lockSet(function() {
					reachable = (r != null);
					if(reachable) status = '';
				});
			});
		});
	}

	/** Yeni oda kurar, 6 haneli kod alır. */
	public static function createRoom():Void
	{
		async(function() {
			post('/room', {user: me()}, function(r:Dynamic) {
				lockSet(function() {
					if(r != null && r.code != null)
					{
						roomCode = Std.string(r.code);
						isHost = true;
						ready = false;
						status = '';
					}
					else status = 'oda kurulamadı';
				});
			});
		});
	}

	/** Var olan odaya katılır. */
	public static function joinRoom(code:String):Void
	{
		if(code == null || code.length != 6)
		{
			status = 'oda kodu 6 haneli olmalı';
			return;
		}
		async(function() {
			post('/room/' + code + '/join', {user: me()}, function(r:Dynamic) {
				lockSet(function() {
					if(r != null && r.ok == true)
					{
						roomCode = code;
						isHost = false;
						ready = true;
						guestName = (r.host != null) ? Std.string(r.host) : null;
						status = '';
					}
					else status = (r != null && r.error != null) ? Std.string(r.error) : 'odaya katılınamadı';
				});
			});
		});
	}

	/** Maçı başlatır; sunucu iki tarafa da aynı start zamanını verir. */
	public static function start():Void
	{
		if(roomCode == null) return;
		async(function() {
			post('/room/' + roomCode + '/start', {user: me()}, function(r:Dynamic) {
				lockSet(function() {
					if(r != null && r.start_at != null)
					{
						startAt = Std.parseFloat(Std.string(r.start_at));
						status = '';
					}
					else status = 'maç başlatılamadı';
				});
			});
		});
	}

	/** Canlı skoru gönderir (oyun sırasında periyodik). */
	public static function sendScore(score:Int, misses:Int, done:Bool = false):Void
	{
		if(roomCode == null || busy) return;
		busy = true;
		Thread.create(function() {
			try
			{
				post('/room/' + roomCode + '/score', {user: me(), score: score, misses: misses, done: done}, null);
			}
			catch(e:Dynamic) {}
			lockSet(function() busy = false);
		});
	}

	/** Rakibin durumunu okur. */
	public static function poll():Void
	{
		if(roomCode == null || busy) return;
		busy = true;
		Thread.create(function() {
			try
			{
				get('/room/' + roomCode, function(r:Dynamic) {
					if(r == null) return;
					lockSet(function() {
						if(r.guest != null) guestName = Std.string(r.guest);
						if(!isHost && r.host != null) guestName = Std.string(r.host);
						if(r.host_score != null || r.guest_score != null)
						{
							var mine:Int = isHost ? Std.parseInt(Std.string(r.host_score)) : Std.parseInt(Std.string(r.guest_score));
							var theirs:Int = isHost ? Std.parseInt(Std.string(r.guest_score)) : Std.parseInt(Std.string(r.host_score));
							opponentScore = (theirs == null) ? 0 : theirs;
							opponentDone = (r.finished == true);
						}
						ready = (r.host != null && r.guest != null);
					});
				});
			}
			catch(e:Dynamic) {}
			lockSet(function() busy = false);
		});
	}

	/** Odadan ayrılır / durumu sıfırlar. */
	public static function leave():Void
	{
		var code:String = roomCode;
		roomCode = null;
		isHost = false;
		ready = false;
		startAt = 0;
		opponentScore = 0;
		opponentMisses = 0;
		opponentDone = false;
		finished = false;
		status = null;
		guestName = null;
		if(code != null)
		{
			Thread.create(function() {
				try
				{
					post('/room/' + code + '/leave', {user: me()}, null);
				}
				catch(e:Dynamic) {}
			});
		}
	}

	/** 6 haneli rastgele kod üretir (sunucu yoksa yerel deneme için). */
	public static function randomCode():String
	{
		var s:String = '';
		for(i in 0...6) s += Std.string(Std.random(10));
		return s;
	}
}
