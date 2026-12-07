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
	// Ortak sarki/zorluk (host belirler, ikisi de ayni sarkiyi oynar)
	public static var song:String = null;
	public static var diff:Int = 0;
	public static var bothReady:Bool = false;
	// Karakterler: herkes kendi karakterini bildirir, rakip onu gorur.
	public static var hostChar:String = null;
	public static var guestChar:String = null;
	/** Karsi tarafin karakteri (SOL/dad tarafinda cizilir). */
	public static var opponentCharacter:String = null;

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

	/** Host sarkiyi/zorlugu sunucuya yazar (iki taraf ayni sarkiyi oynasin). */
	public static function sendConfig(songName:String, difficulty:Int, character:String = null):Void
	{
		if(roomCode == null) return;
		if(isHost)
		{
			song = songName;
			diff = difficulty;
		}
		Thread.create(function() {
			try
			{
				post('/room/' + roomCode + '/config',
					{user: me(), song: isHost ? songName : null, diff: isHost ? difficulty : 0, character: character}, null);
			}
			catch(e:Dynamic) {}
		});
	}

	/** Hazir isareti. Ikisi de hazir olunca sunucu start_at verir. */
	public static function sendReady(ready:Bool = true):Void
	{
		if(roomCode == null) return;
		Thread.create(function() {
			try
			{
				post('/room/' + roomCode + '/ready', {user: me(), ready: ready}, function(r:Dynamic) {
					if(r == null) return;
					lockSet(function() {
						bothReady = (r.both_ready == true);
						if(r.song != null) song = Std.string(r.song);
						var d:Null<Int> = Std.parseInt(Std.string(r.diff));
						if(d != null) diff = d;
						if(r.start_at != null)
						{
							var sa:Null<Float> = Std.parseFloat(Std.string(r.start_at));
							if(sa != null) startAt = sa;
						}
					});
				});
			}
			catch(e:Dynamic) {}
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

	/**
	 * SENKRON oda okuma. PlayState karakterleri yuklerken (loading ekraninda,
	 * oyun karesi baslamadan) karsi tarafin karakterini bilmemiz gerekiyor.
	 * poll() thread acip hemen doner -> o anda opponentCharacter HENUZ BOS
	 * olur. Bu yuzden karakterden ONCE burada kisa bir blokajli okuma yapilir.
	 * Ag hatasinda sessizce doner; oyunu asla kilitlemez (8 sn tavan).
	 */
	public static function fetchOpponentCharacter():String
	{
		if(roomCode == null) return null;
		if(opponentCharacter != null && opponentCharacter.length > 0) return opponentCharacter;
		try
		{
			var url:String = BASE + '/room/' + roomCode;
			var http:Http = new Http(url);
			http.cnxTimeout = 8;
			var data:String = null;
			http.onData = function(d:String) data = d;
			try { http.request(false); } catch(e:Dynamic) { return null; }
			if(data == null || data.length == 0) return null;
			var r:Dynamic = null;
			try { r = Json.parse(data); } catch(e:Dynamic) { return null; }
			if(r == null) return null;
			var theirs:Dynamic = isHost ? r.guest_char : r.host_char;
			if(theirs != null && Std.string(theirs).length > 0)
				opponentCharacter = Std.string(theirs);
		}
		catch(e:Dynamic) {}
		return opponentCharacter;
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

	/** Son poll denemesinin durumu (lobide hata gostermek icin). */
	public static var lastPollOk:Bool = false;
	static var pollTimer:Float = 0;

	/**
	 * Rakibin durumunu okur. onceki surumde bu fonksiyon HIC CAGRILMIYORDU;
	 * lobide kalan oyuncu "rakip bekleniyor" yazisinda takiliyordu.
	 *
	 * @param force true ise busy kilidi yok sayilir (ilk okuma icin).
	 */
	public static function poll(force:Bool = false):Void
	{
		if(roomCode == null) return;
		if(busy && !force) return;
		busy = true;
		Thread.create(function() {
			try
			{
				get('/room/' + roomCode, function(r:Dynamic) {
					if(r == null) return;
					lockSet(function() {
						if(r.guest != null) guestName = Std.string(r.guest);
						if(!isHost && r.host != null) guestName = Std.string(r.host);
						// DIKKAT: statik platformlarda Int null OLAMAZ. Bu yuzden
						// parseInt sonucu Null<Int> olarak tutulup kontrol edilir.
						var theirs:Null<Int> = isHost
							? Std.parseInt(Std.string(r.guest_score))
							: Std.parseInt(Std.string(r.host_score));
						if(theirs != null) opponentScore = theirs;
						opponentDone = (r.finished == true);
						ready = (r.host != null && r.guest != null);
						lastPollOk = true;
						if(r.song != null) song = Std.string(r.song);
						var d:Null<Int> = Std.parseInt(Std.string(r.diff));
						if(d != null) diff = d;
						// Rakibin karakterini al (ben host isem misafirin, degilsem hostun)
						var theirsChar:Dynamic = isHost ? r.guest_char : r.host_char;
						if(theirsChar != null && Std.string(theirsChar).length > 0)
							opponentCharacter = Std.string(theirsChar);
						bothReady = (r.host_ready == true && r.guest_ready == true);
						if(r.start_at != null)
						{
							var sa:Null<Float> = Std.parseFloat(Std.string(r.start_at));
							if(sa != null) startAt = sa;
						}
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
		song = null;
		diff = 0;
		bothReady = false;
		hostChar = null;
		guestChar = null;
		opponentCharacter = null;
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
