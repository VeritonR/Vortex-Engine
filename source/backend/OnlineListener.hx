package backend;

#if sys
import sys.net.Host;
import sys.net.Socket;

/**
 * Where the host waits for the other player (see NetworkManager.hostServer()): the port on IPv4 and on IPv6 at once.
 *
 * A tunnel (Pinggy, bore, ngrok...) is a program on the host's PC that passes the other player on to "localhost" on the port.
 * Windows' `ssh` (the one Pinggy uses) takes "localhost" as IPv6 (`::1`) and never tries IPv4 after it, so with IPv4 only
 * the tunnel took the other player and dropped them two seconds later, while the host kept waiting.
 */
#if cpp
@:build(backend.macro.NativeCode.include(['backend/native/vortex_net.cpp']))
#end
class OnlineListener
{
	// (how many can be knocking while one is being checked: whatever knocks first may be a bot, see NetworkManager.hostServer())
	static inline var BACKLOG:Int = 8;

	public static function resolveHost(address:String):Host
	{
		#if (cpp && windows && scriptable)
		// A numeric IPv6 address needs no IPv4 lookup. The scriptable Windows
		// build can fault in hxcpp's IPv6 copy before Socket.connect runs.
		if(address.indexOf(':') >= 0)
		{
			var bytes = haxe.io.Bytes.alloc(16).getData();
			var parsed:Bool = untyped __cpp__('vortex_net::parse6({0}, {1})', address, bytes);
			if(!parsed) throw 'Invalid IPv6 address';
			var host = new Host("0.0.0.0");
			@:privateAccess host.host = address;
			@:privateAccess host.ipv6 = bytes;
			return host;
		}
		#end
		return new Host(address);
	}

	var v4:Socket;
	var v6:Socket = null;

	/** Throws if the port can't be used (another program has it). IPv6 is only tried: a PC without it still hosts. */
	public function new(port:Int)
	{
		v4 = new Socket();
		v4.bind(new Host("0.0.0.0"), port);
		v4.listen(BACKLOG);
		#if cpp
		var socket:Socket = new Socket();
		var ok:Bool = false;
		try {
			var wrapper:Dynamic = @:privateAccess socket.__s;
			ok = untyped __cpp__('vortex_net::listen6({0}, {1}, {2})', wrapper, port, BACKLOG);
		} catch(e:Dynamic) {}
		if (ok) v6 = socket;
		else closeQuietly(socket);
		#end
	}

	/** Also on IPv6 (for tunnels whose program uses "localhost"). */
	public var onIPv6(get, never):Bool;
	function get_onIPv6():Bool return v6 != null;

	/**
	 * The next one who knocks, or null if nobody did in `timeout` seconds. Throws once closed.
	 */
	public function accept(timeout:Float):Socket
	{
		if (closed) throw 'closed';
		var waiting:Array<Socket> = [v4];
		if (v6 != null) waiting.push(v6);
		var ready:Array<Socket> = Socket.select(waiting, [], [], timeout).read;
		if (ready == null || ready.length == 0) return null;
		if (ready[0] == v4) return v4.accept();
		#if cpp
		var client:Socket = new Socket();
		var ok:Bool = untyped __cpp__('vortex_net::accept6({0}, {1})', @:privateAccess v6.__s, @:privateAccess client.__s);
		if (ok) return client;
		closeQuietly(client);
		#end
		return null;
	}

	/**
	 * This PC's address on the internet in IPv6 (what the other player types to join it directly), or null without one.
	 * Nothing is sent to find it out.
	 */
	public static function publicIPv6():String
	{
		#if cpp
		try {
			var address:String = untyped __cpp__('vortex_net::publicIPv6()');
			if (address != null && address.length > 0) return address;
		} catch(e:Dynamic) {}
		#end
		return null;
	}

	var closed:Bool = false;

	/** (only once: the game's thread closes it when hosting is cancelled, and the waiting one too) */
	public function close()
	{
		if (closed) return;
		closed = true;
		closeQuietly(v4);
		closeQuietly(v6);
	}

	static function closeQuietly(socket:Socket)
	{
		if (socket == null) return;
		try { socket.close(); } catch(e:Dynamic) {}
	}
}
#end
