package backend;

import lime.ui.Window;

/**
 * The size of the window is the player's. A mod can change it for a song, and puts it back when the song ends, but to 1280x720, the
 * size V-Slice opens with: a window made wider lost its size there. Some do it at the end of every song, also the ones of other mods.
 *
 * Out of a song, a script that asks for 1280x720 gets the size (and the place) the player had. During one, and for any other size, the
 * window does what the script says. Called by lime's window (see `backend.macro.LibraryHooks`).
 */
class WindowKeeper
{
	static inline final WIDTH:Int = 1280;
	static inline final HEIGHT:Int = 720;

	/** If the player changed its size after a script did (or none did). */
	public static var playerResized(default, null):Bool = true;

	static var before:{x:Int, y:Int, width:Int, height:Int} = null; //(what the player had, while it's a script's)
	static var asked:{width:Int, height:Int} = null;
	static var engine:Bool = false;
	static var keeping:Bool = false;
	static var listening:Bool = false;

	/** What the engine itself does to the window. */
	public static function free(action:Void->Void):Void
	{
		var was:Bool = engine;
		engine = true;
		try { action(); }
		catch(e:Dynamic) { engine = was; throw e; }
		engine = was;
		before = null;
		playerResized = true;
	}

	static function inSong():Bool
	{
		var song = states.PlayState.instance;
		return song != null && FlxG.state == song && !song.endingSong;
	}

	/** If the window takes the size it's asked for. */
	public static function resizing(window:Window, width:Int, height:Int):Bool
	{
		if(FlxG.game == null || FlxG.stage == null || window != FlxG.stage.window) return true;
		if(!listening)
		{
			listening = true;
			window.onResize.add(resized);
		}
		if(engine)
		{
			asked = {width: width, height: height};
			return true;
		}

		if(width == WIDTH && height == HEIGHT && !inSong())
		{
			var place = before;
			before = null;
			playerResized = true;
			if(!keeping)
			{
				keeping = true;
				FlxG.signals.preDraw.addOnce(kept);
			}
			if(place != null && !window.fullscreen) free(function() {
				window.resize(place.width, place.height);
				window.move(place.x, place.y);
			});
			return false;
		}

		if(before == null) before = {x: window.x, y: window.y, width: window.width, height: window.height};
		playerResized = false;
		asked = {width: width, height: height};
		return true;
	}

	/** If the window goes where it's asked to: not the script's centering of the size it didn't get. */
	public static function moving(window:Window):Bool
		return engine || !keeping || FlxG.stage == null || window != FlxG.stage.window;

	// (a script can have told the stage its size by itself too: it's measured again, and everything placed on it)
	static function kept():Void
	{
		keeping = false;
		@:privateAccess FlxG.stage.__resize();
	}

	// (the system says so for the sizes asked for too)
	static function resized(width:Int, height:Int):Void
	{
		if(asked != null && Math.abs(asked.width - width) <= 2 && Math.abs(asked.height - height) <= 2) return;
		asked = null;
		before = null;
		playerResized = true;
	}
}
