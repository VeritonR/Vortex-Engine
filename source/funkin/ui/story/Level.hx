package funkin.ui.story;


/**
 * A week ("level") as V-Slice scripts know it, and what V-Slice's week scripts extend (`class MyLevel extends Level`): Story Mode asks
 * the week's script, if it has one, for its title, title graphic, song names, background, characters ("props") and if it's unlocked,
 * like V-Slice does (see `LevelScript`). What a script doesn't have its own version of is read from the level's file (`_data`).
 */
class Level extends funkin.modding.ScriptedBase
{
	public var id(default, null):String;

	/**
	 * The level's file, as it's written.
	 */
	public var _data:Dynamic = null;

	public function new(id:String, ?params:Dynamic)
	{
		this.id = id;
	}

	public function getSongs():Array<String>
	{
		return (_data != null && Std.isOfType(_data.songs, Array)) ? [for (song in (_data.songs:Array<Dynamic>)) Std.string(song)] : [];
	}

	public function getTitle():String
	{
		return (_data != null && _data.name != null) ? Std.string(_data.name) : id;
	}

	/**
	 * The title of the level on Freeplay's capsules ("capsule.name" of its file).
	 */
	public function getCapsuleTitle():String
	{
		return (_data != null && _data.capsule != null && _data.capsule.name != null) ? Std.string(_data.capsule.name) : null;
	}

	public function getCapsuleTitleOffsets():Array<Float>
	{
		return (_data != null && _data.capsule != null && Std.isOfType(_data.capsule.offsets, Array)) ? _data.capsule.offsets : [0.0, 0.0];
	}

	/**
	 * The title of the week on the Story Mode menu, from its file's "titleAsset".
	 */
	public function buildTitleGraphic():FlxSprite
	{
		var asset:String = (_data != null && _data.titleAsset != null) ? Std.string(_data.titleAsset) : null;
		// (0.9: a level with an empty one has no title, an empty picture)
		if(asset == '') return new FlxSprite().makeGraphic(1, 1, FlxColor.TRANSPARENT);
		return (asset != null) ? new FlxSprite().loadGraphic(funkin.Paths.image(asset)) : new FlxSprite();
	}

	/**
	 * The names of the songs, as the menu lists them: each song's name, from its metadata.
	 */
	public function getSongDisplayNames(?difficultyId:String):Array<String>
	{
		return [for (song in getSongs()) getSongDisplayName(song, difficultyId)];
	}

	// V-Slice's: the name of the song's default variation. Not the first one found (a mod's mix of a song of the base game, "Bopeebo
	// (Eighter Mix)", named the base game's song on its week)
	static function getSongDisplayName(songId:String, difficulty:String):String
	{
		#if MODS_ALLOWED
		var key:String = backend.Paths.formatToSongPath(songId);
		var anyName:String = null;
		for (mod in backend.PolymodCompat.songMods())
		{
			var song = @:privateAccess backend.PolymodCompat.getData(mod).songs.get(key);
			if(song == null) continue;
			for (variation in song.variations)
				if(variation.id == 'default' && variation.metadata != null && variation.metadata.songName != null)
					return Std.string(variation.metadata.songName);
			if(anyName == null) anyName = song.name;
		}
		// (the engine's own songs, which are Psych's: their name on the base game's weeks)
		for (week in backend.WeekData.weeksLoaded)
			if(week != null && (week.folder == null || week.folder.length < 1))
				for (entry in week.songs)
					if(entry != null && backend.Paths.formatToSongPath(Std.string(entry[0])) == key) return Std.string(entry[0]);
		if(anyName != null) return anyName;
		#end
		return 'Unknown';
	}

	public function isUnlocked():Bool return true;
	public function isVisible():Bool return (_data == null || _data.visible != false);

	/**
	 * The background behind the characters: an image ("background" is its path) or a color ("#F9CF51").
	 */
	public function buildBackground():FlxSprite
	{
		if(!isBackgroundSimple())
			return new FlxSprite().loadGraphic(funkin.Paths.image(Std.string(_data.background)));

		var result:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 400, FlxColor.WHITE);
		result.color = getBackgroundColor();
		return result;
	}

	public function isBackgroundSimple():Bool
	{
		var background:String = (_data != null && _data.background != null) ? Std.string(_data.background) : '#F9CF51';
		return background.startsWith('#');
	}

	public function getBackgroundColor():FlxColor
	{
		var background:String = (_data != null && _data.background != null) ? Std.string(_data.background) : '#F9CF51';
		var color:Null<FlxColor> = FlxColor.fromString(background);
		return (color != null) ? color : FlxColor.fromRGB(249, 207, 81);
	}

	public function getDifficulties():Array<String>
	{
		var songs:Array<String> = getSongs();
		if(songs.length < 1) return ['normal'];

		var song:funkin.play.song.Song = new funkin.play.song.Song(songs[0]);
		var difficulties:Array<String> = song.listDifficulties(null, ['default', 'erect']);
		for (other in songs.slice(1))
		{
			var otherSong:funkin.play.song.Song = new funkin.play.song.Song(other);
			difficulties = difficulties.filter((diff) -> otherSong.hasDifficulty(diff, null, ['default', 'erect']));
		}
		return (difficulties.length > 0) ? difficulties : ['normal'];
	}

	/**
	 * The characters over the background, from the file's "props" (one every quarter of the screen): the ones given are used again,
	 * so their animations don't start over.
	 */
	public function buildProps(?existingProps:Array<LevelProp>):Array<LevelProp>
	{
		var props:Array<LevelProp> = (existingProps == null) ? [] : existingProps.copy();
		var list:Array<Dynamic> = (_data != null && Std.isOfType(_data.props, Array)) ? [for (prop in (_data.props:Array<Dynamic>)) withDefaults(prop)] : [];

		for (index in list.length...props.length)
			if(props[index] != null) props[index].visible = false;

		for (index => propData in list)
		{
			var offsets:Array<Float> = (propData != null && Std.isOfType(propData.offsets, Array)) ? propData.offsets : [0, 0];
			var existing:LevelProp = props[index];
			if(existing != null)
			{
				existing.propData = propData;
				existing.visible = (propData != null && !existing.loadFailed);
				if(propData != null) existing.x = offsets[0] + FlxG.width * 0.25 * index;
			}
			else
			{
				var prop:LevelProp = LevelProp.build(propData);
				if(prop == null) continue;
				prop.x = offsets[0] + FlxG.width * 0.25 * index;
				props.push(prop);
			}
		}
		return props;
	}

	/**
	 * A level's file the way V-Slice's reader gives it (`LevelData`): its props with what they leave out filled in. Scripts copy
	 * a level's props to make their own (`new LevelProp(data)`), which went wrong with an animation that had no offsets.
	 */
	public static function dataWithDefaults(data:Dynamic):Dynamic
	{
		if(data == null || !Std.isOfType(data.props, Array)) return data;
		var copy:Dynamic = Reflect.copy(data);
		copy.props = [for (prop in (data.props:Array<Dynamic>)) withDefaults(prop)];
		if(copy.visible == null) copy.visible = true;
		return copy;
	}

	// What V-Slice's reader of the file fills in for what a prop leaves out (`LevelPropData`'s defaults)
	static function withDefaults(prop:Dynamic):Dynamic
	{
		if(prop == null) return null;
		var animations:Array<Dynamic> = Std.isOfType(prop.animations, Array) ? prop.animations : [];
		return {
			assetPath: (prop.assetPath != null) ? Std.string(prop.assetPath) : '',
			scale: (prop.scale != null) ? prop.scale : 1.0,
			alpha: (prop.alpha != null) ? prop.alpha : 1.0,
			isPixel: (prop.isPixel == true),
			danceEvery: (prop.danceEvery != null) ? prop.danceEvery : 1.0,
			offsets: Std.isOfType(prop.offsets, Array) ? prop.offsets : [0.0, 0.0],
			startingAnimation: (prop.startingAnimation != null) ? Std.string(prop.startingAnimation) : '',
			flipX: (prop.flipX == true),
			flipY: (prop.flipY == true),
			animations: [for (anim in animations) if(anim != null) {
				name: anim.name,
				prefix: anim.prefix,
				assetPath: anim.assetPath,
				offsets: Std.isOfType(anim.offsets, Array) ? anim.offsets : [0.0, 0.0],
				looped: (anim.looped == true),
				flipX: (anim.flipX == true),
				flipY: (anim.flipY == true),
				frameRate: (anim.frameRate != null) ? anim.frameRate : 24,
				frameIndices: anim.frameIndices,
				animType: anim.animType
			}]
		};
	}

	public function toString():String
	{
		return 'Level($id)';
	}
}

class ScriptedLevel extends Level {}

/**
 * A level for Story Mode: its script if the mod has one for it (`extends Level` with its id), the plain one otherwise. What's asked
 * of it goes to the script's own version first, like on V-Slice.
 */
class LevelScript
{
	public var level(default, null):Level;
	var script:Dynamic = null; //(hxc.HxcInstance)

	public function new(id:String, data:Dynamic)
	{
		#if HSCRIPT_ALLOWED
		for (cls in hxc.HxcRuntime.listSubclasses(Level))
		{
			var instance:hxc.HxcInstance = hxc.HxcRuntime.instantiate(cls, ['unknown']);
			if(instance == null || instance.base == null) continue;
			var found:Level = cast instance.base;
			if(found.id != id) continue;

			script = instance;
			level = found;
			break;
		}
		#end
		if(level == null) level = new Level(id);
		level._data = Level.dataWithDefaults(data);
	}

	public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if(args == null) args = [];
		try
		{
			#if HSCRIPT_ALLOWED
			if(script != null) return (script:hxc.HxcInstance).call(name, args);
			#end
			var func:Dynamic = Reflect.field(level, name);
			return Reflect.isFunction(func) ? Reflect.callMethod(level, func, args) : null;
		}
		catch(e:Dynamic)
		{
			trace('Level ${level.id}: $name failed, $e');
		}
		return null;
	}
}
