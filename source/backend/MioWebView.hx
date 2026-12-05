package backend;

#if android
import lime.system.JNI;
#end

/**
 * MIO WEB VIEW KÖPRÜSÜ (Haxe tarafı)
 * ==================================================================
 * Android tarafındaki com.mio.engine.MioWebView sınıfını JNI ile
 * çağırır. Böylece MW butonuna basınca web sitesi GERÇEK bir
 * WebView'de açılır: CSS gradyanları, yuvarlak inputlar, renkli
 * butonlar — tarayıcıdaki görünümün aynısı.
 *
 * Otomatik giriş:
 *   Oyun hesabı FlxSave'de tutuluyor (backend.UserSession). Buradaki
 *   pushSession() o bilgiyi JSON olarak Java'ya geçirir; Java da
 *   sayfa yüklenmeden önce `mio_session` çerezini yazar. Site
 *   açılışta çerezi okuyup kullanıcıyı giriş yapmış sayar, yani
 *   kullanıcı adı/şifre tekrar yazılmaz.
 *
 *   Şifre hiçbir zaman Java'ya geçmez; yalnızca user_id/username/
 *   points taşınır.
 * ==================================================================
 */
class MioWebView
{
	public static var SITE:String = 'https://dark-mio-engine.onrender.com';

	#if android
	static var _create:Dynamic = null;
	static var _setSession:Dynamic = null;
	static var _show:Dynamic = null;
	static var _hide:Dynamic = null;
	static var _eval:Dynamic = null;
	static var _openUrl:Dynamic = null;
	static var _writeNow:Dynamic = null;
	static var _isVisible:Dynamic = null;
	static var _destroy:Dynamic = null;
	static var _inited:Bool = false;
	#end

	static function init():Void
	{
		#if android
		if(_inited) return;
		_inited = true;
		try
		{
			_create = JNI.createStaticMethod('com/mio/engine/MioWebView', 'ensureCreated',
				'(Landroid/content/Context;)V');
			_setSession = JNI.createStaticMethod('com/mio/engine/MioWebView', 'setSession',
				'(Ljava/lang/String;)V');
			_show = JNI.createStaticMethod('com/mio/engine/MioWebView', 'show', '(Ljava/lang/String;)V');
			_hide = JNI.createStaticMethod('com/mio/engine/MioWebView', 'hide', '()V');
			_eval = JNI.createStaticMethod('com/mio/engine/MioWebView', 'evalJS', '(Ljava/lang/String;)V');
			_openUrl = JNI.createStaticMethod('com/mio/engine/MioWebView', 'openUrl', '(Ljava/lang/String;)V');
			_writeNow = JNI.createStaticMethod('com/mio/engine/MioWebView', 'writeSessionNow',
				'(Ljava/lang/String;)V');
			_isVisible = JNI.createStaticMethod('com/mio/engine/MioWebView', 'isVisible', '()Z');
			_destroy = JNI.createStaticMethod('com/mio/engine/MioWebView', 'destroy', '()V');
		}
		catch(e:Dynamic)
		{
			trace('MioWebView JNI kurulamadi: ' + e);
		}
		#end
	}

	/** Android'de gerçek WebView var mı? (yoksa eski oyun içi görünüme düşeriz) */
	public static function available():Bool
	{
		#if android
		init();
		return _show != null;
		#else
		return false;
		#end
	}

	static function activityContext():Dynamic
	{
		#if android
		try
		{
			var getCtx:Dynamic = JNI.createStaticMethod('org/libsdl/app/SDLActivity', 'getContext',
				'()Landroid/content/Context;');
			return getCtx();
		}
		catch(e:Dynamic) {}
		try
		{
			return cast openfl.Lib.application.window;
		}
		catch(e:Dynamic) {}
		return null;
		#else
		return null;
		#end
	}

	/** Oyun hesabını çerez olarak Java'ya ver (şifre YOK). */
	public static function pushSession():Void
	{
		#if android
		init();
		if(_setSession == null) return;
		if(!UserSession.isLoggedIn || UserSession.username == null) return;

		var js:String = '{"user_id":' + UserSession.userId
			+ ',"username":"' + escapeJson(UserSession.username)
			+ '","points":' + UserSession.points + '}';
		try
		{
			if(_writeNow != null)
				_writeNow(js);
			else
				_setSession(js);
		}
		catch(e:Dynamic) trace('pushSession: ' + e);
		#end
	}

	static function escapeJson(v:String):String
	{
		var out:StringBuf = new StringBuf();
		for(i in 0...v.length)
		{
			var c:String = v.charAt(i);
			if(c == '"') out.add('\\"');
			else if(c == '\\') out.add('\\\\');
			else if(c == '\n') out.add(' ');
			else out.add(c);
		}
		return out.toString();
	}

	/**
	 * WebView'i aç. Önce hesap varsa oturum çerezini yaz, sonra göster.
	 * @return true -> gerçek WebView açıldı, false -> çağıran eski görünüme düşmeli
	 */
	public static function open(url:String = null):Bool
	{
		#if android
		init();
		if(_show == null) return false;

		var ctx:Dynamic = activityContext();
		if(ctx == null)
		{
			trace('MioWebView: activity context bulunamadi');
			return false;
		}

		try
		{
			_create(ctx);
		}
		catch(e:Dynamic)
		{
			trace('create: ' + e);
			return false;
		}

		// Otomatik giriş: hesap açıksa çerezi sayfa yüklenmeden yaz
		pushSession();

		try
		{
			_show(url != null ? url : SITE + '/');
		}
		catch(e:Dynamic)
		{
			trace('show: ' + e);
			return false;
		}
		return true;
		#else
		return false;
		#end
	}

	public static function close():Void
	{
		#if android
		init();
		if(_hide != null)
		{
			try
			{
				_hide();
			}
			catch(e:Dynamic) {}
		}
		#end
	}

	public static function visible():Bool
	{
		#if android
		init();
		if(_isVisible != null)
		{
			try
			{
				return cast _isVisible();
			}
			catch(e:Dynamic) {}
		}
		#end
		return false;
	}

	public static function run(js:String):Void
	{
		#if android
		init();
		if(_eval != null)
		{
			try
			{
				_eval(js);
			}
			catch(e:Dynamic) {}
		}
		#end
	}
}
