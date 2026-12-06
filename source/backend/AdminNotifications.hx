package backend;

import flixel.util.FlxSave;
import openfl.display.BitmapData;
import haxe.Http;
import haxe.Json;
import objects.AdminNotificationPopup;
import sys.thread.Thread;

/**
 * ADMIN BILDIRIM VE PUAN TAKIP SISTEMI
 * ------------------------------------------------------------------
 * Yonetim panelinden (server/web/admin.html) veya API'den oyuncuya:
 *   1) Puan gonderildiginde (veya dusuruldugunde) -> "ADMIN GONDERDI" + puan sayisi
 *      + mesaj varsa mesaj bildirimi gosterir ve yerel puani da senkronize eder.
 *   2) Puan eklemeden sadece mesaj bildirimi gonderildiginde -> "ADMIN MESAJI"
 *      + mesaji gosterir.
 *
 * Cift katmanli okuma:
 *   - 1. katman: Supabase `public.player_notifications` view'u (Render sunucusu
 *     uykuda veya eski surumde olsa bile aninda calisir).
 *   - 2. katman: Hesap sunucusu `GET /notifications` veya `GET /profile` yaniti.
 *
 * Gorulmus bildirim ID'leri hesap basina `MioEngine/mio_notifications` icinde
 * saklanir; ayni bildirim tekrar tekrar gosterilmez.
 * ------------------------------------------------------------------
 */
class AdminNotifications
{
	public static var POLL_INTERVAL_SECONDS:Float = 10.0;
	public static var SERVER_URL:String = "https://dark-mio-engine.onrender.com";

	static var _save:FlxSave = null;
	static var _loaded:Bool = false;

	// Hesap basina son gorulen bildirim ID'si: { "older_bujo": 17, ... }
	static var _lastSeenByUser:Dynamic = null;
	// Hesap basina gecmis bildirimler (son 20 adet, Hesaplar ekraninda da gorulebilir)
	static var _historyByUser:Dynamic = null;
	// Ilk kez acilan bir hesapta aylar onceki tum eski loglari yuzune carpmamak icin:
	// Ilk sorguda sadece son 1 bildirimi gosterir (yeni gonderilmisse gorunsun) veya isaretler.
	static var _initializedUsers:Array<String> = [];

	static var _polling:Bool = false;
	static var _nextPollAt:Float = 0;
	static var _incoming:Array<Dynamic> = [];
	static var _displayQueue:Array<Dynamic> = [];
	static var _activePopup:AdminNotificationPopup = null;

	#if sys
	static var _mutex = new sys.thread.Mutex();
	static function lock() _mutex.acquire();
	static function unlock() _mutex.release();
	#else
	static function lock() {}
	static function unlock() {}
	#end

	static function nowMs():Float
	{
		#if !js
		try { return openfl.Lib.getTimer(); } catch (e:Dynamic) {}
		#end
		return 0;
	}

	static function ensure():Void
	{
		if (_loaded) return;
		_loaded = true;

		_save = new FlxSave();
		_save.bind("mio_notifications", "MioEngine");

		var d:Dynamic = _save.data;
		if (d.lastSeenByUser != null) _lastSeenByUser = d.lastSeenByUser;
		if (_lastSeenByUser == null) _lastSeenByUser = {};

		if (d.historyByUser != null) _historyByUser = d.historyByUser;
		if (_historyByUser == null) _historyByUser = {};

		if (d.initializedUsers != null) _initializedUsers = d.initializedUsers;
		if (_initializedUsers == null) _initializedUsers = [];
	}

	static function flush():Void
	{
		if (_save == null) return;
		var d:Dynamic = _save.data;
		d.lastSeenByUser = _lastSeenByUser;
		d.historyByUser = _historyByUser;
		d.initializedUsers = _initializedUsers;
		_save.flush();
	}

	static function userKey(username:String):String
	{
		if (username == null) return "";
		return username.trim().toLowerCase();
	}

	public static function lastSeenIdFor(username:String):Int
	{
		ensure();
		var key:String = userKey(username);
		if (key.length == 0 || _lastSeenByUser == null) return 0;
		var val:Dynamic = Reflect.field(_lastSeenByUser, key);
		return (val != null) ? Std.int(val) : 0;
	}

	static function setLastSeenIdFor(username:String, id:Int):Void
	{
		var key:String = userKey(username);
		if (key.length == 0 || id <= 0) return;
		var cur:Int = lastSeenIdFor(username);
		if (id > cur)
		{
			Reflect.setField(_lastSeenByUser, key, id);
		}
	}

	/** Aktif kullanicinin aldigi son bildirim metni (Hesaplar ekraninda gostermek icin). */
	public static function latestSummaryFor(username:String):String
	{
		ensure();
		var key:String = userKey(username);
		if (key.length == 0 || _historyByUser == null) return null;
		var list:Array<Dynamic> = Reflect.field(_historyByUser, key);
		if (list == null || list.length == 0) return null;
		var item:Dynamic = list[0];
		if (item == null) return null;
		return formatSingleLine(item);
	}

	static function pushHistory(username:String, item:Dynamic):Void
	{
		var key:String = userKey(username);
		if (key.length == 0) return;
		var list:Array<Dynamic> = Reflect.field(_historyByUser, key);
		if (list == null) list = [];

		// Ayni id varsa ekleme
		var nid:Int = (item.id != null) ? Std.int(item.id) : 0;
		for (existing in list)
		{
			if (existing != null && existing.id != null && Std.int(existing.id) == nid && nid > 0)
				return;
		}

		list.unshift(item);
		while (list.length > 20) list.pop();
		Reflect.setField(_historyByUser, key, list);
	}

	public static function formatSingleLine(item:Dynamic):String
	{
		if (item == null) return "";
		var action:String = (item.action != null) ? Std.string(item.action) : "";
		var amount:Int = (item.amount != null) ? Std.int(item.amount) : 0;
		var reason:String = (item.reason != null) ? Std.string(item.reason).trim() : "";

		if (action == "send_message" || amount == 0)
		{
			return "Admin Mesaji: " + (reason.length > 0 ? reason : "(mesaj)");
		}
		var sign:String = (amount > 0) ? "+" : "";
		var base:String = "Admin gonderdi: " + sign + amount + " Puan";
		if (reason.length > 0) base += " - " + reason;
		return base;
	}

	/** Hemen simdi bildirim kontrolu baslatir (orn. giris yapinca veya Puani Yenile'de). */
	public static function checkNow():Void
	{
		ensure();
		_nextPollAt = 0;
		startPollIfNeeded();
	}

	/** Her frame MusicBeatState icinden cagirilir; oyunu asla dondurmaz. */
	public static function tick():Void
	{
		ensure();

		// 1) Arka plan thread'inden gelen sonuclari isle
		var batch:Array<Dynamic> = null;
		lock();
		if (_incoming.length > 0)
		{
			batch = _incoming.copy();
			_incoming = [];
		}
		unlock();

		if (batch != null)
		{
			for (pack in batch)
				processFetchedBatch(pack);
		}

		// 2) Kuyrukta gosterilecek bildirim varsa ve ekranda popup yoksa siradakini ac
		if (_activePopup == null && _displayQueue.length > 0 && FlxG.game != null)
		{
			var nextItem:Dynamic = _displayQueue.shift();
			showPopupFor(nextItem);
		}

		// 2b) KALICI BANNER: SADECE ana menude. Baska ekranlarda kaldirilir.
		if (FlxG.game != null) syncPersistentBanner();

		// 3) Zamani geldiyse arka planda yeni bildirimleri sorgula
		startPollIfNeeded();
	}

	static function startPollIfNeeded():Void
	{
		if (_polling) return;
		if (!backend.UserSession.isLoggedIn || backend.UserSession.username == null) return;

		var now:Float = nowMs();
		if (_nextPollAt > 0 && now < _nextPollAt) return;

		_polling = true;
		_nextPollAt = now + POLL_INTERVAL_SECONDS * 1000.0;

		var uname:String = backend.UserSession.username;
		var uid:Int = backend.UserSession.userId;
		var sinceId:Int = lastSeenIdFor(uname);

		Thread.create(function()
		{
			var rows:Array<Dynamic> = null;
			var serverPoints:Null<Int> = null;

			// 1. Katman: Supabase `player_notifications` view'undan dogrudan oku (hizli, uykuya girmez)
			rows = fetchFromSupabase(uname, sinceId);

			// Puan degisikligi varsa veya Supabase donmediyse sunucudan da profil / bildirim oku
			var hasPointsChange:Bool = false;
			if (rows != null)
			{
				for (r in rows)
				{
					if (r != null && r.amount != null && Std.int(r.amount) != 0)
					{
						hasPointsChange = true;
						break;
					}
				}
			}

			if (rows == null || hasPointsChange)
			{
				var srv:Dynamic = fetchFromServer(uname, uid, sinceId);
				if (srv != null)
				{
					if (srv.points != null) serverPoints = Std.int(srv.points);
					if ((rows == null || rows.length == 0) && srv.notifications != null)
						rows = srv.notifications;
				}
			}

			if (rows != null || serverPoints != null)
			{
				lock();
				_incoming.push({
					username: uname,
					rows: rows != null ? rows : [],
					serverPoints: serverPoints
				});
				unlock();
			}

			_polling = false;
		});
	}

	static function fetchFromSupabase(uname:String, sinceId:Int):Array<Dynamic>
	{
		try
		{
			// MatchRecords ayarlari yuklensin
			backend.MatchRecords.isSupabaseConfigured();
			var baseUrl:String = backend.MatchRecords.SUPABASE_URL;
			var anonKey:String = backend.MatchRecords.SUPABASE_ANON_KEY;
			if (baseUrl == null || anonKey == null || baseUrl.length < 10 || anonKey.length < 10)
				return null;
			if (baseUrl.indexOf("YOUR_PROJECT") != -1)
				return null;

			var url:String = baseUrl + "/rest/v1/player_notifications"
				+ "?select=id,action,target_user_id,target_username,amount,reason,created_at"
				+ "&target_username=ilike." + StringTools.urlEncode(uname)
				+ (sinceId > 0 ? "&id=gt." + sinceId : "")
				+ "&order=id.desc&limit=15";

			var statusCode:Int = 0;
			var body:String = null;
			var http:Http = new Http(url);
			http.cnxTimeout = 12;
			http.setHeader("apikey", anonKey);
			http.setHeader("Authorization", "Bearer " + anonKey);
			http.setHeader("Accept", "application/json");
			http.onStatus = function(st:Int) { statusCode = st; };
			http.onData = function(d:String) { body = d; };
			http.request(false);

			if (statusCode >= 200 && statusCode < 300 && body != null)
			{
				var parsed:Dynamic = Json.parse(body);
				if (Std.isOfType(parsed, Array))
					return cast parsed;
			}
		}
		catch (e:Dynamic) {}
		return null;
	}

	static function fetchFromServer(uname:String, uid:Int, sinceId:Int):Dynamic
	{
		try
		{
			var url:String = SERVER_URL + "/profile?username=" + StringTools.urlEncode(uname)
				+ "&since_id=" + sinceId;
			var body:String = null;
			var http:Http = new Http(url);
			http.cnxTimeout = 20;
			http.setHeader("Accept", "application/json");
			http.onData = function(d:String) { body = d; };
			http.request(false);

			if (body != null)
			{
				var res:Dynamic = Json.parse(body);
				if (res != null && res.success == true)
				{
					return {
						points: res.points != null ? Std.int(res.points) : null,
						notifications: res.notifications
					};
				}
			}
		}
		catch (e:Dynamic) {}
		return null;
	}

	/** LoginState gibi baska bir yerden `/profile` okundugunda bildirimleri de besleyebilir. */
	public static function ingestProfileResponse(uname:String, res:Dynamic):Void
	{
		if (uname == null || res == null) return;
		ensure();
		var notes:Array<Dynamic> = (res.notifications != null && Std.isOfType(res.notifications, Array))
			? cast res.notifications
			: null;
		if (notes == null) return;
		processFetchedBatch({
			username: uname,
			rows: notes,
			serverPoints: (res.points != null) ? Std.int(res.points) : null
		});
	}

	static function processFetchedBatch(pack:Dynamic):Void
	{
		if (pack == null || pack.username == null) return;
		var uname:String = Std.string(pack.username);
		var key:String = userKey(uname);
		if (key.length == 0) return;

		// Aktif kullanici degistiyse yalnizca aktif kullaniciysa ekranda goster
		var isCurrentActive:Bool = (backend.UserSession.isLoggedIn
			&& backend.UserSession.username != null
			&& userKey(backend.UserSession.username) == key);

		var rows:Array<Dynamic> = (pack.rows != null) ? cast pack.rows : [];
		var prevSeen:Int = lastSeenIdFor(uname);
		var firstTimeForUser:Bool = !_initializedUsers.contains(key) && prevSeen == 0;

		if (firstTimeForUser)
			_initializedUsers.push(key);

		if (rows.length == 0)
		{
			flush();
			return;
		}

		// Eskiden yeniye sirala ki bildirimler dogru sirayla gosterilsin
		var sorted:Array<Dynamic> = rows.copy();
		sorted.sort(function(a:Dynamic, b:Dynamic):Int {
			var ida:Int = (a != null && a.id != null) ? Std.int(a.id) : 0;
			var idb:Int = (b != null && b.id != null) ? Std.int(b.id) : 0;
			return ida - idb;
		});

		var newOnes:Array<Dynamic> = [];
		var maxId:Int = prevSeen;
		for (r in sorted)
		{
			if (r == null || r.id == null) continue;
			var rid:Int = Std.int(r.id);
			if (rid > maxId) maxId = rid;
			if (rid > prevSeen) newOnes.push(r);
		}

		if (newOnes.length == 0)
		{
			flush();
			return;
		}

		// Ilk kurulumda gecmisteki yuzlerce eski logu ust uste acmamak icin:
		// Sadece en son bildirimi gecmise kaydet; son 2 dakika icinde gonderilmisse popup olarak da goster.
		if (firstTimeForUser && prevSeen == 0)
		{
			var latest:Dynamic = newOnes[newOnes.length - 1];
			pushHistory(uname, latest);
			setLastSeenIdFor(uname, maxId);
			if (isCurrentActive && isRecentTimestamp(latest.created_at))
			{
				enqueueDisplay(latest);
				applyPointsDeltaIfNeeded(pack.serverPoints, latest);
			}
			flush();
			return;
		}

		var totalAddedDelta:Int = 0;
		for (item in newOnes)
		{
			pushHistory(uname, item);
			if (isCurrentActive)
			{
				enqueueDisplay(item);
				var amt:Int = (item.amount != null) ? Std.int(item.amount) : 0;
				if (amt != 0) totalAddedDelta += amt;
			}
		}

		setLastSeenIdFor(uname, maxId);

		// Puan degisikligi geldiyse kullanicinin oyun ici puanini guncelle
		if (isCurrentActive)
		{
			if (pack.serverPoints != null)
			{
				var srvPts:Int = Std.int(pack.serverPoints);
				// Admin puan eklediyse veya dusurduyse sunucu puani gercek degerdir
				if (totalAddedDelta != 0 || srvPts > backend.UserSession.points)
					backend.UserSession.points = srvPts;
			}
			else if (totalAddedDelta != 0)
			{
				var updated:Int = Std.int(Math.max(0, backend.UserSession.points + totalAddedDelta));
				backend.UserSession.points = updated;
			}
		}

		flush();
	}

	static function applyPointsDeltaIfNeeded(serverPoints:Dynamic, item:Dynamic):Void
	{
		if (serverPoints != null)
		{
			var srvPts:Int = Std.int(serverPoints);
			if (srvPts > backend.UserSession.points)
				backend.UserSession.points = srvPts;
		}
	}

	static function isRecentTimestamp(createdAt:Dynamic):Bool
	{
		// Sunucu saati UTC ISO doner ("2026-12-01T14:27:44Z" veya "2026-12-01 14:27:44+00").
		// Date.fromString() yerel saat dilimini baz aldigi icin UTC farkini da hesaba katalim:
		if (createdAt == null) return false;
		try
		{
			var s:String = Std.string(createdAt).trim();
			if (s.length < 19) return false;
			var y:Null<Int> = Std.parseInt(s.substr(0, 4));
			var mo:Null<Int> = Std.parseInt(s.substr(5, 2));
			var d:Null<Int> = Std.parseInt(s.substr(8, 2));
			var h:Null<Int> = Std.parseInt(s.substr(11, 2));
			var mi:Null<Int> = Std.parseInt(s.substr(14, 2));
			var se:Null<Int> = Std.parseInt(s.substr(17, 2));
			if (y == null || mo == null || d == null || h == null || mi == null || se == null)
				return false;

			// DateTools/UTC -> epoch ms (Meeus/Howard civil-from-days formulu, saat diliminden bagimsiz)
			var yr:Int = y - (mo <= 2 ? 1 : 0);
			var era:Int = Std.int((yr >= 0 ? yr : yr - 399) / 400);
			var yoe:Int = yr - era * 400;
			var mp:Int = mo + (mo > 2 ? -3 : 9);
			var doy:Int = Std.int((153 * mp + 2) / 5) + d - 1;
			var doe:Int = yoe * 365 + Std.int(yoe / 4) - Std.int(yoe / 100) + doy;
			var days:Float = era * 146097.0 + doe - 719468.0;
			var utcMs:Float = ((days * 86400.0) + h * 3600.0 + mi * 60.0 + se) * 1000.0;

			var diffSec:Float = Math.abs(Date.now().getTime() - utcMs) / 1000.0;
			// Ilk kez giris yapildiginda son 10 dakika icinde gonderilmis bir bildirim varsa goster
			return diffSec <= 600;
		}
		catch (e:Dynamic) {}
		return false;
	}

	static function enqueueDisplay(item:Dynamic):Void
	{
		if (item == null) return;
		var nid:Int = (item.id != null) ? Std.int(item.id) : 0;
		if (nid > 0)
		{
			for (q in _displayQueue)
				if (q != null && q.id != null && Std.int(q.id) == nid) return;
		}
		_displayQueue.push(item);
	}

	/**
	 * Kalici banner SADECE ana menude gorunsun.
	 *
	 * Banner FlxG.game'e ekleniyor, yani her ekranin USTUNDE ciziliyordu;
	 * kullanici sarki seciminde de gordu ("sadece ana ekranda gozukcek").
	 * Her karede cagrilir: ana menu degilse kaldirilir, ana menudeyse geri
	 * getirilir.
	 */
	public static function syncPersistentBanner():Void
	{
		var onMainMenu:Bool = false;
		try
		{
			onMainMenu = Std.isOfType(FlxG.state, states.MainMenuState);
		}
		catch (e:Dynamic) { onMainMenu = false; }

		if (onMainMenu)
		{
			if (_activePopup == null && backend.UserSession.isLoggedIn)
				showPersistentBanner();
		}
		else if (_activePopup != null)
		{
			// Ana menu disinda: kalici banneri kaldir (diger bildirimler kalabilir)
			var p = _activePopup;
			_activePopup = null;
			try
			{
				p.destroy();
			}
			catch (e:Dynamic) {}
		}
	}

	/**
	 * KALICI HESAP BANNERI.
	 *
	 * Giris yapilmissa ust sagda avatar + isim + puan gosteren kutuyu acar.
	 * Bu banner KAPANMAZ: eski "Puanlar: N" yazisinin yerini kalici olarak
	 * alir (kullanici istegi). Ana menu her kuruldugunda cagrilir.
	 */
	/**
	 * Banner'a dokunuldugunda: HESAPLAR ekrani (hesap degistirme / cikis yap).
	 *
	 * NOT: ilk denemede MioWebSubState (MW web sayfasi) aciliyordu; kullanici
	 * "burasi degil, hesap degistirme / cikis yapma olan yer" dedi. Dogru ekran
	 * LoginState: icinde HESAPLAR listesi, hesap ekle/degistir ve Cikis Yap var.
	 */
	public static function openAccountScreen():Void
	{
		try
		{
			if (FlxG.state == null) return;
			MusicBeatState.switchState(new states.LoginState());
		}
		catch (e:Dynamic)
		{
			trace('openAccountScreen: ' + e);
		}
	}

	public static function showPersistentBanner():Void
	{
		if (!backend.UserSession.isLoggedIn) return;
		var name:String = backend.UserSession.username;
		if (name == null || name.length == 0) return;

		// Zaten aciksa tekrar acma (ekranin ustune ikinci kutu binmesin)
		if (_activePopup != null) return;
		if (FlxG.game == null) return;

		var pointsLine:String = "Puan: " + backend.UserSession.points;
		var cachedAvatar:BitmapData = backend.Avatars.cached(name);

		// Banner'a dokununca hesap/MW ekrani acilsin (kullanici istegi:
		// "dokununca hesaplar, puan, yenile ... yeri ciksin")
		var popup:AdminNotificationPopup = new AdminNotificationPopup(
			"Giriş Yapıldı", name, pointsLine, 0xFF6BFF9B, function()
		{
			_activePopup = null;
		}, cachedAvatar, true, openAccountScreen);

		_activePopup = popup;

		// Avatar sonradan geldiyse yeniden ciz
		if (cachedAvatar == null)
		{
			backend.Avatars.fetch(name, function(bmp:BitmapData)
			{
				if (bmp != null && _activePopup == popup) popup.setAvatar(bmp);
			});
		}
	}

	static function showPopupFor(item:Dynamic):Void
	{
		var action:String = (item.action != null) ? Std.string(item.action) : "";
		var amount:Int = (item.amount != null) ? Std.int(item.amount) : 0;
		var reason:String = (item.reason != null) ? Std.string(item.reason).trim() : "";

		// Baslik: duruma gore "Giris Yapildi" / "Giris Yapilmadi"
		// Iki alt satir: kullanici adi, altinda kucuk punto puan. Baska satir yok.
		var header:String = "";
		var name:String = backend.UserSession.username;
		var pointsLine:String = "";
		var color:Int = 0xFFFFD34D;

		if (name == null || name.length == 0)
		{
			header = "Giriş Yapılmadı";
			name = "Hesabına giriş yap";
			pointsLine = "";
			color = 0xFFFF6B6B;
		}
		else
		{
			header = "Giriş Yapıldı";
			pointsLine = "Puan: " + backend.UserSession.points;
			color = 0xFF6BFF9B;

			// Admin puan gonderiminde rengi vurgula
			if (amount > 0) color = 0xFFFFD34D;
			else if (amount < 0) color = 0xFFFF6B6B;
		}

		try
		{
			FlxG.sound.play(Paths.sound("confirmMenu"), 0.75);
		}
		catch (e:Dynamic) {}

		// Avatar: hesabin fotografi varsa isim yaninda kare olarak cizilir.
		// ONEMLI: cached() sadece onbellege BAKAR, yukleme baslatmaz. Eski kod
		// bu yuzden fotografi olan kullanicida bile rozet ciziyordu ("resim
		// yukledim ama cikmiyor"). Burada load/fetch ile yuklemeyi baslatiyoruz
		// ve fotograf gelince popup'i yeniden ciziyoruz.
		var cachedAvatar:BitmapData = backend.Avatars.cached(name);

		// KALICI BANNER: kullanici avatar'li bannerin kapanmasini istemiyor.
		// "o banner kapandi, sonsuza kadar kapanmicak" - ust sagdaki eski
		// hesap yazisinin (loginIndicator) YERINE gececek.
		var popup:AdminNotificationPopup = new AdminNotificationPopup(header, name, pointsLine, color, function()
		{
			_activePopup = null;
		}, cachedAvatar, true);
		_activePopup = popup;

		if (cachedAvatar == null)
		{
			backend.Avatars.fetch(name, function(bmp:BitmapData)
			{
				if (bmp != null && _activePopup == popup) popup.setAvatar(bmp);
			});
		}
	}
}
