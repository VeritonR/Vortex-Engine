package funkin.ui.transition.progress;

import flixel.group.FlxSpriteGroup;
import flixel.util.FlxColor;
import funkin.data.loading.LoadingCharacterData;
import funkin.graphics.FunkinSprite;
import openfl.utils.Assets as OpenFlAssets;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * What V-Slice 0.9's loading screen has on its corner: a microphone's stand that shows up as things are loaded, and a character
 * running over it, a different one each time (the base game's two and the ones of the mods, see `getCharacterEntries()`).
 */
class FunkinProgressBar extends FlxSpriteGroup
{
	public static final CHARACTER_PATH:String = 'ui/loading/characters/';
	/** Where the base game's are. */
	public static final BASE_FOLDER:String = 'assets/shared/images/';
	static final BASE_CHARACTERS:Array<String> = ['bf', 'gf'];
	/** The engine's own one, its mascot. */
	static final ENGINE_CHARACTER:String = 'vex';

	public static final BAR_PAD:Int = 16;
	/** Seconds the bar takes to go from empty to full. */
	public static final FILL_TIME:Float = 0.35;

	public var character:FunkinLoadingCharacter;
	public var micStand:FunkinSprite;
	/** What covers the stand, and goes to the right of it. */
	public var bar:FunkinSprite;

	public var barTargetX:Float = 0;
	public var targetProgress(default, null):Float = 0;
	public var displayProgress(default, null):Float = 0;
	public var isFilled(get, never):Bool;
	function get_isFilled():Bool return displayProgress >= 1;

	var barStartX:Float = 0;
	var placedOn:String = null;

	public function new()
	{
		super();
		micStand = new FunkinSprite();
		bar = new FunkinSprite();
		character = new FunkinLoadingCharacter();
	}

	public static function queryAssets(type:Dynamic):Array<Dynamic> return [];

	public function build():Void
	{
		micStand.loadTexture('ui/loading/mic-stand');
		micStand.scale.set(0.34, 0.34);
		micStand.updateHitbox();
		add(micStand);

		bar.makeSolidColor(Std.int(micStand.width) + BAR_PAD, Std.int(micStand.height) + BAR_PAD, FlxColor.BLACK);
		bar.alpha = 0.9;
		add(bar);

		loadCharacter();
		place();
	}

	/** Picks one of the characters, by their weights. */
	public function loadCharacter():Void
	{
		var entries:Array<CharacterEntry> = getCharacterEntries();
		if(entries.length < 1) return;

		var entry:CharacterEntry = FlxG.random.getObject(entries, [for (entry in entries) entry.data.weight]);
		if(entry == null) return;
		character.loadCharacter(entry.data, entry.path, entry.modId);
		if(!members.contains(character)) add(character);
	}

	// Against the corner of what its camera shows (the whole window with the Widescreen option)
	function place():Void
	{
		var screen:flixel.FlxCamera = camera;
		placedOn = screen.width + 'x' + screen.height;
		micStand.x = x + screen.width - (micStand.width + 45);
		micStand.y = y + screen.height - (micStand.height + 30);
		barStartX = micStand.x;
		bar.y = micStand.y;
		character.placeOn(screen.width, screen.height, x, y);
		moveBar();
	}

	function moveBar():Void
	{
		barTargetX = barStartX + (bar.width - BAR_PAD) * displayProgress;
		bar.x = barTargetX;
	}

	public function updateProgress(loaded:Int, total:Int):Void
	{
		if(total > 0) setProgress(loaded / total);
	}

	/** How much is loaded, from 0 to 1. It doesn't go back. */
	public function setProgress(progress:Float):Void
		targetProgress = Math.max(targetProgress, FlxMath.bound(progress, 0, 1));

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if(placedOn != null && placedOn != camera.width + 'x' + camera.height) place();
		if(displayProgress >= targetProgress) return;

		var eased:Float = funkin.util.MathUtil.smoothLerpPrecision(displayProgress, targetProgress, elapsed, 0.2);
		displayProgress = Math.min(targetProgress, Math.max(eased, displayProgress + elapsed / FILL_TIME));
		moveBar();
	}

	// ------------------------------------------------------------------------------------------
	// The characters
	// ------------------------------------------------------------------------------------------

	/**
	 * The base game's characters and the mods': every V-Slice mod turned on, like on V-Slice, and of the Psych ones the song's and the
	 * global ones, as with the rest of their files. A mod's file by the name of one that's there already goes in its place.
	 * The engine's own one isn't on V-Slice: it's left out when mods changed both of the base game's, to have only theirs.
	 */
	public static function getCharacterEntries():Array<CharacterEntry>
	{
		var entries:Array<CharacterEntry> = [];
		function put(path:String, place:String, modId:String):Void
		{
			var data:LoadingCharacterData = parseEntry(textOf(place + '.json'), place);
			for (entry in entries)
			{
				if(entry.path != path) continue;
				if(data != null) entry.data = data;
				entry.places.push(place);
				entry.modId = modId;
				return;
			}
			if(data != null) entries.push({path: path, data: data, modId: modId, places: [place]});
		}

		for (name in BASE_CHARACTERS.concat([ENGINE_CHARACTER])) put('$CHARACTER_PATH$name/$name', '$BASE_FOLDER$CHARACTER_PATH$name/$name', '');

		#if MODS_ALLOWED
		function look(folder:String, inside:String, modId:String, depth:Int):Void
		{
			if(depth > 3 || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return;
			for (file in FileSystem.readDirectory(folder))
			{
				if(FileSystem.isDirectory(folder + file)) look('$folder$file/', '$inside$file/', modId, depth + 1);
				else if(file.toLowerCase().endsWith('.json'))
				{
					var name:String = file.substr(0, file.length - 5);
					put(inside + name, folder + name, modId);
				}
			}
		}

		var psych:Array<String> = backend.Mods.getGlobalMods().copy();
		if(backend.Mods.currentModDirectory != null) psych.push(backend.Mods.currentModDirectory);
		look(backend.Paths.mods('images/$CHARACTER_PATH'), CHARACTER_PATH, '', 0);
		// (the first of the list goes over the others, as everywhere)
		var enabled:Array<String> = backend.Mods.parseList().enabled.copy();
		enabled.reverse();
		for (mod in enabled)
		{
			var vslice:Bool = backend.PolymodCompat.isPolymod(mod);
			if(!vslice && !psych.contains(mod)) continue;
			var roots:Array<String> = vslice ? ['', 'images/', 'shared/images/'] : ['images/'];
			for (root in roots)
				look(backend.Paths.mods('$mod/$root$CHARACTER_PATH'), CHARACTER_PATH, mod, 0);
		}
		#end

		function changed(name:String):Bool
		{
			for (entry in entries) if(entry.path == '$CHARACTER_PATH$name/$name') return entry.places.length > 1;
			return false;
		}
		if(changed('bf') && changed('gf') && !changed(ENGINE_CHARACTER))
			entries = entries.filter(entry -> entry.path != '$CHARACTER_PATH$ENGINE_CHARACTER/$ENGINE_CHARACTER');
		return entries;
	}

	// The character's file, null for one that isn't (the ones of a texture atlas are on the same folders) or that has a mistake
	static function parseEntry(text:String, path:String):LoadingCharacterData
	{
		if(text == null) return null;
		var read:Dynamic = null;
		try
		{
			read = haxe.Json.parse(text);
		}
		catch(e:Dynamic)
		{
			trace('Loading screen: "$path.json" has a mistake: $e');
			return null;
		}
		if(read == null || (read.offsets == null && read.scale == null && read.weight == null)) return null;

		var offsets:Array<Dynamic> = Std.isOfType(read.offsets, Array) ? read.offsets : [];
		function number(value:Dynamic, otherwise:Float):Float return Std.isOfType(value, Float) ? value : otherwise;
		return {
			offsets: [number(offsets[0], 40), number(offsets[1], 105)],
			scale: number(read.scale, 1),
			weight: Math.max(0, number(read.weight, 400)),
			renderType: (read.renderType != null) ? Std.string(read.renderType).toLowerCase() : null,
			atlasSettings: read.atlasSettings,
			isPixel: read.isPixel == true
		};
	}

	/** One of a character's files, from the last mod that has it ("bf" + ".png"). A picture can be the phones' ".astc" or a ".dds". */
	public static function pieceOf(places:Array<String>, ending:String):String
	{
		var ends:Array<String> = (ending == '.png') ? ['.png', '.astc', '.dds'] : [ending];
		var i:Int = places.length;
		while(--i >= 0)
		{
			for (end in ends)
				if(isThere(places[i] + end)) return places[i] + end;
		}
		return null;
	}

	static function isThere(file:String):Bool
		return #if sys FileSystem.exists(file) || #end OpenFlAssets.exists(file);

	public static function textOf(file:String):String
	{
		if(file == null) return null;
		#if sys
		if(FileSystem.exists(file)) return File.getContent(file);
		#end
		return OpenFlAssets.exists(file, TEXT) ? OpenFlAssets.getText(file) : null;
	}
}

/** One of the characters: `places` is where its files are, without the extension, a mod's over the ones before it. */
typedef CharacterEntry =
{
	var path:String;
	var data:LoadingCharacterData;
	var modId:String;
	@:optional var places:Array<String>;
}
