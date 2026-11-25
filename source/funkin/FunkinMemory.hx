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

		for (path in [style.getNoteAssetPath(), style.getHoldNoteAssetPath(), style.getStrumlineAssetPath(), style.getSplashAssetPath()])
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

	public static function isTextureCached(key:String):Bool return true;
	// (what was loaded for a song is let go by the engine when it's left: there's nothing for scripts to empty)
	public static function purgeCache(?callGarbageCollector:Bool):Void {}
	public static function preparePurgeTextureCache():Void {}
	public static function purgeTextureCache():Void {}
	public static function preparePurgeSoundCache():Void {}
	public static function purgeSoundCache():Void {}
	public static function clearFreeplay():Void {}
	public static function clearStickers():Void {}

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
