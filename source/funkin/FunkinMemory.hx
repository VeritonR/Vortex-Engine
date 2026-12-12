package funkin;

/**
 * V-Slice's cache. Loading something through `funkin.Paths` already keeps it for the song, which is all scripts ask of this.
 */
class FunkinMemory
{
	// (V-Slice's `Paths.image()` and `Paths.sound()` give the path of the file, and that's what these take there. The ones scripts
	// get here give the image or the sound itself, already loaded: there's nothing left to do with one of those)
	public static function cacheTexture(key:Dynamic):Void
	{
		if(Std.isOfType(key, String) && key.length > 0 && inSong()) Paths.image(stripPath(key, 'images/'));
	}

	/*
	 * Loading ahead of time is for the songs: what's cached there doesn't freeze them later. V-Slice's modules ask for it on their
	 * `onCreate()`, which V-Slice calls once, when the game opens. Here modules are made again for every menu and told about it each time,
	 * so a mod's module loading its characters' sheets (a mod's Girlfriend: four of 8192 x 4096, 512 MB) did it every time Freeplay was
	 * opened, for nothing (the menu clears the images it doesn't use): seconds on a computer, more on a phone. On the menus it's skipped,
	 * the song asks again when its modules are made for it.
	 */
	static inline function inSong():Bool
		return Std.isOfType(FlxG.state, states.PlayState);

	public static function permanentCacheTexture(key:Dynamic):Void
	{
		cacheTexture(key);
	}

	public static function cacheSound(key:Dynamic):Void
	{
		if(Std.isOfType(key, String) && key.length > 0 && inSong()) Paths.sound(stripPath(key, 'sounds/'));
	}

	public static function permanentCacheSound(key:Dynamic):Void
	{
		cacheSound(key);
	}

	/**
	 * Loads the pictures and the sounds of a note style (`NoteStyleRegistry.instance.fetchEntry(id)`), the way V-Slice's does.
	 */
	public static function cacheNoteStyle(style:funkin.play.notes.notestyle.NoteStyle):Void
	{
		if(style == null) return;

		for (path in [style.getNoteAssetPath(), style.legacyHoldNoteAssetPath(), style.getStrumlineAssetPath(), style.getSplashAssetPath()])
			if(path != null) cacheTexture(path);
		for (direction in 0...4)
			cacheTexture(style.getHoldCoverDirectionAssetPath(direction));

		for (step in ['TWO', 'ONE', 'GO'])
			cacheTexture(style.buildCountdownSpritePath(step));
		for (step in ['THREE', 'TWO', 'ONE', 'GO'])
			cacheSound(style.getCountdownSoundPath(step, true));

		for (rating in ['sick', 'good', 'bad', 'shit'])
			cacheTexture(style.buildJudgementSpritePath(rating));
		for (digit in 0...10)
			cacheTexture(style.buildComboNumSpritePath(digit));
	}

	/**
	 * If an image is loaded. V-Slice's scripts give it the path of the file (`Paths.image('thing')` there), the ones here can also give
	 * the image itself (what `Paths.image()` gives here, loaded already).
	 */
	public static function isTextureCached(key:Dynamic):Bool
	{
		if(key == null) return false;
		if(Std.isOfType(key, flixel.graphics.FlxGraphic)) return (cast key:flixel.graphics.FlxGraphic).bitmap != null;
		if(!Std.isOfType(key, String)) return false;

		var path:String = key;
		if(FlxG.bitmap.get(path) != null) return true;
		return backend.Paths.currentTrackedAssets.exists('images/' + stripPath(path, 'images/') + '.png');
	}

	/*
	 * V-Slice keeps what the last song and this one loaded, and these let go of what neither uses. Here the engine already lets go of what
	 * the screen before loaded, when a new one opens; what these do is the same for what's still kept and nothing shows: images that no
	 * sprite draws and that weren't asked for on this screen, sounds that weren't either. Nothing that's on screen is taken away.
	 */
	public static function purgeCache(?callGarbageCollector:Bool = false):Void
	{
		preparePurgeTextureCache();
		purgeTextureCache();
		preparePurgeSoundCache();
		purgeSoundCache();
		if(callGarbageCollector) openfl.system.System.gc();
	}

	// (V-Slice decides there what will be let go and lets go of it in the next one: both are the second here)
	/**
	 * The image that was loaded from that path, null if it wasn't (V-Slice's).
	 */
	public static function getCachedGraphic(path:String):flixel.graphics.FlxGraphic
	{
		if(path == null) return null;
		var found:flixel.graphics.FlxGraphic = FlxG.bitmap.get(path);
		if(found == null) found = backend.Paths.currentTrackedAssets.get(path);
		return found;
	}

	// (V-Slice's first loading of its menus' images: the engine loads them with the menus)
	public static function initialCache():Void {}

	public static function preparePurgeTextureCache():Void {}
	public static function preparePurgeSoundCache():Void {}

	public static function purgeTextureCache():Void
	{
		dropImages(null);
	}

	public static function purgeSoundCache():Void
	{
		var used:Map<String, Bool> = [for (key in backend.Paths.localTrackedAssets) key => true];
		for (key in [for (key in backend.Paths.currentTrackedSounds.keys()) key])
		{
			if(used.exists(key) || backend.Paths.dumpExclusions.contains(key)) continue;
			openfl.Assets.cache.clear(key);
			backend.Paths.currentTrackedSounds.remove(key);
		}
	}

	/**
	 * Lets go of Freeplay's images that nothing draws, and of the sounds nothing uses (V-Slice's own clears them when Freeplay is left).
	 */
	public static function clearFreeplay():Void
	{
		dropImages('freeplay');
		purgeSoundCache();
	}

	public static function clearStickers():Void
	{
		dropImages('stickers');
	}

	// The images that no sprite draws, aren't kept on purpose and weren't asked for on this screen. Only the ones with that in their name, if given
	@:access(backend.Paths)
	@:access(flixel.system.frontEnds.BitmapFrontEnd._cache)
	static function dropImages(word:String):Void
	{
		var used:Map<String, Bool> = [for (key in backend.Paths.localTrackedAssets) key => true];
		var names:haxe.ds.ObjectMap<flixel.graphics.FlxGraphic, String> = new haxe.ds.ObjectMap();
		for (name => image in backend.Paths.currentTrackedAssets) if(image != null) names.set(image, name);
		for (key in [for (key in FlxG.bitmap._cache.keys()) key])
		{
			if(word != null && !key.contains(word)) continue;
			if(key.contains('fonts') || backend.Paths.dumpExclusions.contains(key)) continue;

			var graphic:flixel.graphics.FlxGraphic = FlxG.bitmap.get(key);
			if(graphic == null || graphic.persist || graphic.useCount > 0) continue;

			var tracked:String = names.get(graphic);
			if(tracked != null && used.exists(tracked)) continue;
			if(tracked == null && word == null) continue; //(images the engine made itself, not loaded from a file)

			if(tracked != null) backend.Paths.currentTrackedAssets.remove(tracked);
			backend.Paths.destroyGraphic(graphic);
		}
	}

	// These are given whole paths on V-Slice ("shared:assets/shared/images/thing.png")
	static function stripPath(key:String, folder:String):String
	{
		if(key == null) return '';

		var colon:Int = key.indexOf(':');
		if(colon > -1) key = key.substr(colon + 1);

		var position:Int = key.indexOf(folder);
		if(position > -1) key = key.substr(position + folder.length);

		var dot:Int = key.lastIndexOf('.');
		return (dot > key.lastIndexOf('/')) ? key.substr(0, dot) : key;
	}
}
