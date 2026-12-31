package backend;

import backend.Song;

typedef PlayableCharacter =
{
	var id:String;
	var name:String;
	var ownedChars:Array<String>; //Characters of the charts that belong to this player: "pico-playable", "pico-christmas"...
	var showUnownedChars:Bool; //If songs whose player character belongs to nobody also show up for this player
	var unlocked:Bool;
	var position:Int; //Slot wanted on the Character Select grid, 0 to 8 (from 9 on: the next pages)
	var gfAsset:String; //Image folder of who's sitting with the player on Character Select, null for nobody
	@:optional var playerSheet:Dynamic; //Vortex: a spritesheet for the player on Character Select instead of its texture atlas ("charSelect.vortexSheet")
	@:optional var gfSheet:Dynamic; //Vortex: the same for the girlfriend ("charSelect.gf.vortexSheet")
	@:optional var playerAtlas:String; //V-Slice 0.9: the texture atlas of the player on Character Select ("charSelect.characterData.assetPath" or "charSelect.assetPath")
	@:optional var playerAtlasAnims:Array<Dynamic>; //V-Slice 0.9: its animations ("characterData.animations"), the frame labels of the atlas when empty
	@:optional var playerOffsets:Array<Float>; //V-Slice 0.9: where it's moved from its place ("characterData.offsets")
	@:optional var gfAtlasAnims:Array<Dynamic>; //V-Slice 0.9: the same for the girlfriend
	@:optional var gfOffsets:Array<Float>;
	@:optional var playerScript:String; //V-Slice 0.9: the script class of the player on Character Select ("characterData.scriptClass")
	@:optional var gfScript:String; //V-Slice 0.9: the same for the girlfriend
	@:optional var playerArtData:Dynamic; //V-Slice 0.9: the player's "characterData", what its script is made with
	@:optional var gfArtData:Dynamic; //V-Slice 0.9: the girlfriend's
	@:optional var pixelIconOffsets:Array<Float>; //V-Slice 0.9: where its pixel icon on the grid is moved
	var freeplayStyle:String; //Look of the V-Slice Freeplay menu ("data/ui/freeplay/styles"), null for the default one
	var freeplayDJ:Dynamic; //"freeplayDJ" of the player's file as it is: who's on the turntable of the V-Slice Freeplay menu, null for nobody
	var results:Dynamic; //"results" of the player's file as it is: what the results screen shows and plays for each rank, null for nothing
	var stickerPack:String; //Stickers of the transition back to the menus ("data/stickerpacks"), null for the default ones
	var mod:String; //Mod folder it comes from, empty for the base game
	@:optional var character:String; //Vortex: the character that plays songs not made for it, from "data/vortex/players/(id).json" (see `getMainCharacter()`)
	@:optional var card:Dynamic; //Vortex: the card behind its Freeplay DJ, "freeplayCard" of the same file (see `FreeplayBackingCard`)
}

typedef CharSelectArt =
{
	var atlas:String;
	var anims:Array<Dynamic>;
	var offsets:Array<Float>;
	var sheet:Dynamic;
	@:optional var script:String;
	@:optional var data:Dynamic;
}

typedef PlayerOverride =
{
	var character:String;
	var mod:String; //Mod folder that has the character's files, null to look for it like any other character
}

/**
 * The characters that can be picked on Character Select, same idea as V-Slice's player registry.
 *
 * They come from the "data/players/(id).json" files of the base game and of the enabled mods (V-Slice format).
 *
 * What only Vortex Engine uses goes in a file of its own, "data/vortex/players/(id).json", because V-Slice doesn't load a player's
 * file with anything it doesn't know in it (its parser is told not to let unknown fields through):
 *
 *     {"character": "my-character", "playerScale": 0.8, "gfScale": 1}
 *
 * `character` is who plays the songs that weren't made for the player, `playerScale` and `gfScale` the size of their spritesheets
 * on Character Select (V-Slice has no size for them: the editor can make a copy of a sheet at its size instead).
 *
 * The picked one is saved on `ClientPrefs.data.playerSkin`, empty meaning the default one.
 */
class PlayableCharacters
{
	public static inline final DEFAULT:String = 'bf';

	static var players:Array<PlayableCharacter> = null;
	static var owners:Map<String, String> = []; //Character -> id of the player that owns it
	static var files:Map<String, String> = []; //Id -> the file it was read from
	static var scriptUnlocks:Map<String, Bool> = []; //Id -> what the player's script answered, and what its file has is in `fileUnlocks`
	static var fileUnlocks:Map<String, Bool> = [];

	/**
	 * What the scripts of the mods say about who is unlocked (V-Slice's `isUnlocked()`), over what the players' files have. It's kept
	 * for when the files are read again, which the menus do with no scripts asked: a player unlocked by its script was locked again.
	 */
	public static function setScriptUnlocks(unlocks:Map<String, Bool>):Void
	{
		scriptUnlocks = unlocks;
		for (player in list()) applyUnlock(player);
		for (id => unlocked in unlocks) if(!unlocked) funkin.save.Save.instance.addCharacterLocked(id);
	}

	/**
	 * If a player was unlocked by playing and Character Select didn't show it yet: V-Slice opens its padlock there, and Freeplay says there's
	 * someone new. Not the ones that come unlocked, which V-Slice would do it for too: with a few mods it'd be one padlock after the other.
	 */
	public static function isNew(player:PlayableCharacter):Bool
	{
		if(player == null || !player.unlocked || player.id == getCurrent().id) return false;
		if(comesUnlocked(player) && !funkin.save.Save.instance.wasCharacterLocked(player.id)) return false;
		return !funkin.data.freeplay.player.PlayerRegistry.instance.isCharacterSeen(player.id);
	}

	/**
	 * The ids of the players that are new (see `isNew()`).
	 */
	public static function listNew():Array<String>
	{
		return [for (player in list()) if(isNew(player)) player.id];
	}

	static function applyUnlock(player:PlayableCharacter):Void
	{
		player.unlocked = scriptUnlocks.exists(player.id) ? scriptUnlocks.get(player.id) : comesUnlocked(player);
	}

	/**
	 * If a player can be picked with nothing to do for it. V-Slice's releases are made with `UNLOCK_EVERYTHING`, which shows every player
	 * whatever `"unlocked"` its file has: mods come out with a `false` nobody noticed, and theirs could never be picked here. It counts
	 * when a script of the player says when it opens, and on the engine's own mods.
	 */
	static function comesUnlocked(player:PlayableCharacter):Bool
	{
		if(fileUnlocks.get(player.id) == true) return true;
		#if MODS_ALLOWED
		return !scriptUnlocks.exists(player.id) && PolymodCompat.isPolymod(player.mod);
		#else
		return false;
		#end
	}

	/**
	 * If the file of a player has it unlocked, whatever its script says.
	 */
	public static function isUnlockedByFile(id:String):Bool
	{
		list();
		return fileUnlocks.get(id) == true;
	}

	/**
	 * Where the file of a player is (its "data/players/(id).json"), null for one that has none (the default Boyfriend, made by the game).
	 */
	public static function getFile(id:String):String
	{
		if(players == null) reload();
		return files.get(id);
	}

	/**
	 * Forgets the loaded players, they're read again the next time they're needed.
	 */
	public static function clearCache():Void
	{
		players = null;
	}

	public static function list():Array<PlayableCharacter>
	{
		if(players == null) reload();
		return players;
	}

	public static function get(id:String):PlayableCharacter
	{
		for (player in list())
			if(player.id == id)
				return player;
		return null;
	}

	/**
	 * The player picked on Character Select, never null.
	 */
	public static function getCurrent():PlayableCharacter
	{
		var saved:String = ClientPrefs.data.playerSkin;
		if(saved == null || saved.length < 1 || saved == 'default') saved = DEFAULT;

		var player:PlayableCharacter = get(saved);

		// saves from before the players existed have a character's name there
		if(player == null && owners.exists(saved)) player = get(owners.get(saved));
		if(player == null) player = get(DEFAULT);
		return player;
	}

	public static function select(id:String):Void
	{
		ClientPrefs.data.playerSkin = (id == null || id == DEFAULT) ? '' : id;
	}

	/**
	 * How many players can be picked, Character Select is only worth opening with more than one.
	 */
	public static function countUnlocked():Int
	{
		var count:Int = 0;
		for (player in list())
			if(player.unlocked)
				count++;
		return count;
	}

	public static function isCharacterOwned(char:String):Bool
	{
		list();
		return owners.exists(char);
	}

	/**
	 * The player a character of a chart belongs to, null if it belongs to nobody.
	 */
	public static function getOwner(char:String):PlayableCharacter
	{
		list();
		return owners.exists(char) ? get(owners.get(char)) : get(char);
	}

	/**
	 * If a chart whose player is this character should be available for the given player.
	 */
	public static function shouldShowCharacter(player:PlayableCharacter, char:String):Bool
	{
		if(player.ownedChars.contains(char)) return true;
		return player.showUnownedChars && !isCharacterOwned(char);
	}

	/**
	 * The character that should replace the chart's player, null to keep it.
	 *
	 * Songs from V-Slice mods already have a chart made for the picked player, on the others the player's sprite is swapped.
	 */
	public static function getOverride(song:SwagSong):PlayerOverride
	{
		var player:PlayableCharacter = getCurrent();
		if(player.id == DEFAULT || song == null) return null;
		if(song.vslice != null || player.ownedChars.contains(song.player1)) return null;

		var character:String = getMainCharacter(player);
		return (character != null) ? {character: character, mod: getCharacterMod(player, character)} : null;
	}

	/**
	 * The character a player uses on songs that weren't made for it.
	 */
	public static function getMainCharacter(player:PlayableCharacter):String
	{
		var candidates:Array<String> = [player.id + '-playable', player.id + '-player', player.id].concat(player.ownedChars);
		if(player.character != null && player.character.length > 0) candidates.unshift(player.character);
		for (character in candidates)
			if(characterExists(player, character))
				return character;
		return null;
	}

	static function characterExists(player:PlayableCharacter, character:String):Bool
	{
		#if MODS_ALLOWED
		if(getCharacterMod(player, character) != null) return true;
		return FileSystem.exists(Paths.getSharedPath('characters/$character.json'));
		#else
		return openfl.utils.Assets.exists(Paths.getSharedPath('characters/$character.json'));
		#end
	}

	// Looks on the player's own mod first, then on the main mods folder and on every other mod like the skins always did
	public static function getCharacterMod(player:PlayableCharacter, character:String):String
	{
		#if MODS_ALLOWED
		function hasCharacter(mod:String):Bool
		{
			return FileSystem.exists(Paths.mods('$mod/characters/$character.json')) || PolymodCompat.findFile(mod, 'data/characters/$character.json') != null;
		}

		if(player.mod != null && player.mod.length > 0 && hasCharacter(player.mod)) return player.mod;
		if(FileSystem.exists(Paths.mods('characters/$character.json'))) return '';

		for (mod in Mods.getModDirectories())
			if(hasCharacter(mod))
				return mod;
		#end
		return null;
	}

	/**
	 * Reads every player again.
	 */
	public static function reload():Void
	{
		players = [];
		owners = [];
		files = [];

		#if MODS_ALLOWED
		// Players, later folders replace the ones with the same id. A mod made for V-Slice 0.9 has them in
		// "gameplay/playable-characters/<id>/<id>.json", the 0.8 ones in "data/players/" (see VSliceLayout)
		var folders:Array<Array<String>> = [[Paths.getSharedPath(''), ''], [Paths.mods(''), '']];
		for (mod in Mods.parseList().enabled)
			folders.push([Paths.mods('$mod/'), mod]);

		for (entry in folders)
		{
			var root:String = entry[0];
			for (id in VSliceLayout.listIds(root, 'data/players'))
			{
				var path:String = root + 'data/players/$id.json';
				if(!FileSystem.exists(path)) path = root + '${VSliceLayout.dataFolder('data/players').now}/$id/$id.json';
				if(!FileSystem.exists(path)) continue;

				var player:PlayableCharacter = parsePlayer(id, path, entry[1], root);
				if(player == null) continue;

				var old:PlayableCharacter = get(player.id);
				if(old != null) players.remove(old);
				players.push(player);
				files.set(player.id, path);
			}
		}
		#end

		// There must always be a default one
		if(get(DEFAULT) == null)
		{
			players.unshift({
				id: DEFAULT,
				name: 'Boyfriend',
				ownedChars: ['bf', 'bf-car', 'bf-christmas', 'bf-pixel', 'bf-holding-gf', 'bf-dark'],
				showUnownedChars: true,
				unlocked: true,
				position: 4,
				gfAsset: 'charSelect/gfChill',
				freeplayStyle: null,
				freeplayDJ: null,
				results: null,
				stickerPack: null,
				mod: ''
			});
		}

		fileUnlocks = [for (player in players) player.id => player.unlocked];
		for (player in players) applyUnlock(player);

		for (player in players)
			for (character in player.ownedChars)
				if(!owners.exists(character))
					owners.set(character, player.id);
	}

	#if MODS_ALLOWED
	/**
	 * What only Vortex Engine reads of a player, "data/vortex/players/(id).json" next to its mod's "data" (see the top). Null without one.
	 */
	public static function vortexFile(root:String, id:String):Dynamic
	{
		var path:String = root + 'data/vortex/players/$id.json';
		if(!FileSystem.exists(path)) return null;
		try
		{
			var raw:String = File.getContent(path);
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
			var data:Dynamic = haxe.Json.parse(raw);
			return Reflect.isObject(data) ? data : null;
		}
		catch(e:Dynamic)
		{
			trace('Could not read "$path": $e');
		}
		return null;
	}

	static function parsePlayer(id:String, path:String, mod:String, ?root:String):PlayableCharacter
	{
		try
		{
			var extra:Dynamic = (root != null) ? vortexFile(root, id) : null;
			var raw:String = File.getContent(path);
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);

			// V-Slice mods give their characters to a player by adding them to its file, with a file of their "_merge" folder
			raw = PolymodMerge.apply('data/players/$id.json', raw);
			return fromData(id, haxe.Json.parse(raw), mod, extra);
		}
		catch(e:Dynamic)
		{
			trace('Could not read the player file "$path": $e');
		}
		return null;
	}
	#end

	/**
	 * A player out of the data of its file (and of its "data/vortex/players" one, `extra`): what the editor shows of a player it's
	 * making, before it's saved.
	 */
	public static function fromData(id:String, data:Dynamic, mod:String, ?extra:Dynamic):PlayableCharacter
	{
		{
			var charSelect:Dynamic = data.charSelect;
			var gfAsset:String = null;
			if(charSelect != null && charSelect.gf != null) gfAsset = VSliceConvert.str(charSelect.gf.assetPath, null);
			if(gfAsset != null) gfAsset = VSliceConvert.stripLibrary(gfAsset);

			// V-Slice 0.9 (player 1.1.0): the art of each one in "characterData", a texture atlas or a spritesheet
			var playerArt:CharSelectArt = (charSelect != null) ? charSelectArt(charSelect, id, mod) : null;
			var gfArt:CharSelectArt = (charSelect != null && charSelect.gf != null) ? charSelectArt(charSelect.gf, id, mod) : null;
			if(extra != null && playerArt != null && playerArt.sheet != null && extra.playerScale != null) playerArt.sheet.scale = VSliceConvert.num(extra.playerScale, 1);
			if(extra != null && gfArt != null && gfArt.sheet != null && extra.gfScale != null) gfArt.sheet.scale = VSliceConvert.num(extra.gfScale, 1);
			if(gfArt != null && gfArt.atlas != null) gfAsset = gfArt.atlas;

			return {
				id: id,
				name: VSliceConvert.str(data.name, id),
				ownedChars: [for (character in VSliceConvert.list(data.ownedChars)) Std.string(character)],
				showUnownedChars: (data.showUnownedChars == true),
				unlocked: (data.unlocked != false),
				position: (charSelect != null) ? Std.int(VSliceConvert.num(charSelect.position, 0)) : 0,
				gfAsset: (gfAsset != null && gfAsset.length > 0) ? gfAsset : null,
				playerSheet: (charSelect != null && validSheet(charSelect.vortexSheet) != null) ? validSheet(charSelect.vortexSheet) : ((playerArt != null) ? playerArt.sheet : null),
				gfSheet: (charSelect != null && charSelect.gf != null && validSheet(charSelect.gf.vortexSheet) != null) ? validSheet(charSelect.gf.vortexSheet) : ((gfArt != null) ? gfArt.sheet : null),
				playerAtlas: (playerArt != null) ? playerArt.atlas : null,
				playerAtlasAnims: (playerArt != null) ? playerArt.anims : null,
				playerOffsets: (playerArt != null) ? playerArt.offsets : null,
				gfAtlasAnims: (gfArt != null) ? gfArt.anims : null,
				gfOffsets: (gfArt != null) ? gfArt.offsets : null,
				playerScript: (playerArt != null) ? playerArt.script : null,
				gfScript: (gfArt != null) ? gfArt.script : null,
				playerArtData: (playerArt != null) ? playerArt.data : null,
				gfArtData: (gfArt != null) ? gfArt.data : null,
				pixelIconOffsets: (charSelect != null && charSelect.pixelIconOffsets != null) ? VSliceConvert.pair(charSelect.pixelIconOffsets, 0, 0) : null,
				freeplayStyle: VSliceConvert.str(data.freeplayStyle, null),
				freeplayDJ: data.freeplayDJ,
				results: data.results,
				stickerPack: VSliceConvert.str(data.stickerPack, null),
				mod: mod,
				character: (extra != null) ? VSliceConvert.str(extra.character, null) : null,
				card: (extra != null && Reflect.isObject(extra.freeplayCard)) ? extra.freeplayCard : null
			};
		}
	}

	/**
	 * The Character Select art of a player (its "charSelect") or of its girlfriend ("charSelect.gf") as V-Slice 0.9 has it: the
	 * "assetPath" of its "characterData" (or of itself), drawn as its "renderType" says (a texture atlas when it doesn't). A spritesheet
	 * is given as `playerSheet` takes it, with 0.9's animations. Null when it has none (the files of before 0.9: the usual places).
	 */
	public static function charSelectArt(owner:Dynamic, id:String, mod:String):CharSelectArt
	{
		if(owner == null || !Reflect.isObject(owner)) return null;
		var data:Dynamic = Reflect.isObject(owner.characterData) ? owner.characterData : null;
		var path:String = (data != null) ? VSliceConvert.str(data.assetPath, '') : '';
		if(path.length < 1) path = VSliceConvert.str(owner.assetPath, '');
		if(data == null && (path.length < 1 || owner.animInfoPath != null)) return null; //(0.8's "gf.assetPath": as before)
		if(path.length < 1) return null;
		var type:String = (data != null) ? VSliceConvert.str(data.renderType, 'animateatlas') : 'animateatlas';
		path = FreeplayData.withMod(mod, () -> VSliceLayout.relative(path, 'gameplay/playable-characters/$id', type == 'animateatlas'));

		var anims:Array<Dynamic> = (data != null) ? VSliceConvert.list(data.animations) : [];
		var offsets:Array<Float> = (data != null) ? VSliceConvert.pair(data.offsets, 0, 0) : [0, 0];
		var script:String = (data != null) ? VSliceConvert.str(data.scriptClass, '').trim() : '';
		if(type != 'animateatlas')
			return {atlas: null, anims: anims, offsets: offsets, sheet: {assetPath: path, offsets: offsets, fps: 24, animationList: anims}};
		return {atlas: path, anims: anims, offsets: offsets, sheet: null, script: (script.length > 0) ? script : null, data: data};
	}

	/**
	 * A Character Select spritesheet of a player's file (see `playerSheet`), null if it doesn't have one with an image.
	 */
	public static function validSheet(sheet:Dynamic):Dynamic
	{
		if(sheet == null || !Reflect.isObject(sheet)) return null;
		var path:String = VSliceConvert.str(sheet.assetPath, '');
		return (path.length > 0) ? sheet : null;
	}
}
