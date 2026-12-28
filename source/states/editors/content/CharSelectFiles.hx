package states.editors.content;

import backend.OrderedJson;
import backend.PlayableCharacters;
import backend.VSliceConvert;

/**
 * What the Character Select editor makes of the files of a player, apart from what it shows:
 *
 * - A new player, empty, a copy of another one, or made from a Psych character (`newPlayer()`).
 * - Old files' "vortexSheet" made into V-Slice 0.9's "characterData" (`upgradeSheets()`).
 * - The "_merge" file a mod gives an existing player with (`mergeOperations()`, `readMerge()`).
 * - A V-Slice copy of a Psych character (`vsliceCharacter()`).
 * - What works where: Vortex Engine, V-Slice 0.8 and V-Slice 0.9 (`check()`).
 */
class CharSelectFiles
{
	/** V-Slice 0.9's names of the animations of a player on Character Select, the ones the menu plays. */
	public static final PLAYER_ANIMS:Array<String> = ['idle', 'select', 'deselect', 'slideIn', 'slideOut'];
	/** ...and of its girlfriend. */
	public static final GF_ANIMS:Array<String> = ['idle', 'select', 'deselect'];
	/** ...and of a Freeplay DJ (V-Slice 0.9's `FreeplayDJ` and the base game's Boyfriend). */
	public static final DJ_ANIMS:Array<String> = ['intro', 'idle', 'confirm', 'fistPump', 'fistPumpIntro', 'loss', 'cartoon', 'charSelect',
		'idleEasterEgg', 'newUnlock', 'fistPumpLost', 'fistPumpLostIntro'];

	// The roles of an old "vortexSheet" ("start", "loop"...) and the names 0.9 gives those animations
	static final OLD_ROLES:Map<String, String> = ['start' => 'slideIn', 'loop' => 'idle', 'confirm' => 'select', 'cancel' => 'deselect', 'leave' => 'slideOut'];

	/** The order V-Slice's files have the fields of an animation and of a "characterData" in. */
	public static final ANIM_ORDER:Array<String> = ['name', 'prefix', 'assetPath', 'offsets', 'looped', 'frameRate', 'frameIndices', 'flipX', 'flipY'];
	public static final ART_ORDER:Array<String> = ['assetPath', 'renderType', 'animations', 'offsets'];

	static inline function orderAnim(object:Dynamic):Dynamic
		return OrderedJson.ordered(object, ANIM_ORDER);

	static inline function orderArt(object:Dynamic):Dynamic
		return OrderedJson.ordered(object, ART_ORDER);

	/** The places on the grid, from the middle out: a new player gets the first one nobody has (on the next page once this one is full). */
	static final FREE_ORDER:Array<Int> = [4, 3, 5, 1, 7, 0, 2, 6, 8];

	// ------------------------------------------------------------------------------------------
	// A new player
	// ------------------------------------------------------------------------------------------

	/**
	 * The file of a new player.
	 *
	 * @param from      'empty', 'copy' (of `copyOf`, the data of another player's file) or 'psych' (made from the Psych character `character`).
	 * @param extra     What only Vortex reads ("data/vortex/players"), filled in here: the scale of the character's spritesheet,
	 *                  and who plays the songs.
	 * @param readCharacter Gives the text of a Psych character's file (with the mod it's from as the current one), null if there's none.
	 * @return The data, or a string saying what went wrong.
	 */
	public static function newPlayer(id:String, name:String, from:String, copyOf:Dynamic, character:String, extra:Dynamic,
		readCharacter:String->String):Dynamic
	{
		var data:Dynamic = null;
		if(from == 'copy' && copyOf != null)
		{
			data = OrderedJson.parse(OrderedJson.stringify(copyOf)); //(its own copy, with the fields in the same order)
			data.name = name;
			data.ownedChars = []; //(two players owning a character would fight over its songs)
			if(data.charSelect == null) data.charSelect = {};
			data.charSelect.position = freePlace();
			return data;
		}

		data = OrderedJson.parse('{"version": "1.0.0", "name": "", "ownedChars": [], "showUnownedChars": false, "unlocked": true, "charSelect": {}}');
		data.name = name;
		data.charSelect.position = freePlace();
		if(from != 'psych') return data;

		// made from a Psych character: its image is its spritesheet on Character Select, the menu's animations taken from its own
		if(character == null || character.trim().length < 1) return 'Write the name of the Psych character (its file in "characters").';
		character = character.trim();
		var text:String = readCharacter(character);
		if(text == null) return 'The character "$character" was not found (characters/$character.json).';
		var psych:Dynamic = null;
		try
		{
			psych = haxe.Json.parse(text);
		}
		catch(e:Dynamic)
		{
			return 'Could not read characters/$character.json: $e';
		}

		var image:String = VSliceConvert.str(psych.image, '').split(',')[0].trim();
		if(image.length < 1) return 'The character "$character" has no image.';
		var anims:Array<Dynamic> = VSliceConvert.list(psych.animations);
		function find(names:Array<String>):Dynamic
		{
			for (name in names)
				for (anim in anims)
					if(VSliceConvert.str(anim.anim, '') == name && VSliceConvert.str(anim.name, '').length > 0)
						return anim;
			return null;
		}
		var idle:Dynamic = find(['idle', 'danceLeft', 'danceRight']);
		if(idle == null && anims.length > 0) idle = anims[0];
		var picks:Array<Array<Dynamic>> = [
			['idle', idle, true],
			['select', find(['hey', 'singUP', 'cheer']), false],
			['deselect', find(['singDOWNmiss', 'singDOWN', 'singLEFTmiss']), false],
			['slideIn', idle, false],
			['slideOut', idle, false]
		];
		var list:Array<Dynamic> = [];
		for (pick in picks)
		{
			var anim:Dynamic = (pick[1] != null) ? pick[1] : idle;
			if(anim == null) continue;
			var made:Dynamic = orderAnim({name: pick[0], prefix: VSliceConvert.str(anim.name, ''), frameRate: Std.int(VSliceConvert.num(anim.fps, 24))});
			if(pick[2] == true) made.looped = true;
			var indices:Array<Dynamic> = VSliceConvert.list(anim.indices);
			if(indices.length > 0) made.frameIndices = [for (i in indices) Std.int(i)];
			// (turned the way it is when it's played: Psych turns the player's character around, a "flip_x" one back to how it's drawn)
			if(psych.flip_x != true) made.flipX = true;
			// (its offsets on Psych, in pixels of the screen like 0.9's: up and to the left)
			var offsets:Array<Float> = VSliceConvert.pair(anim.offsets, 0, 0);
			if(offsets[0] != 0 || offsets[1] != 0) made.offsets = [offsets[0], offsets[1]];
			list.push(made);
		}

		var scale:Float = VSliceConvert.num(psych.scale, 1);
		// (where Boyfriend stands on the menu: the middle of its platform, the feet at the bottom of the screen)
		var size:Array<Float> = frameSize(image, (idle != null) ? VSliceConvert.str(idle.name, '') : null);
		data.charSelect.characterData = orderArt({
			assetPath: image,
			renderType: 'sparrow',
			animations: list,
			offsets: [Math.round(560 - size[0] * scale / 2), Math.round(700 - size[1] * scale)]
		});
		data.version = '1.1.0';
		data.ownedChars = [character];
		if(scale != 1) extra.playerScale = scale;
		extra.character = character;
		return data;
	}

	// The size of the first frame of an animation of a spritesheet (its whole one: frameWidth), 400x400 when it can't be read
	static function frameSize(image:String, prefix:String):Array<Float>
	{
		var text:String = Paths.getTextFromFile('images/$image.xml');
		if(text == null) return [400, 400];
		try
		{
			for (element in Xml.parse(text).firstElement().elementsNamed('SubTexture'))
			{
				var name:String = element.get('name');
				if(prefix != null && prefix.length > 0 && (name == null || !name.startsWith(prefix))) continue;
				var width:Float = Std.parseFloat(element.exists('frameWidth') ? element.get('frameWidth') : element.get('width'));
				var height:Float = Std.parseFloat(element.exists('frameHeight') ? element.get('frameHeight') : element.get('height'));
				if(!Math.isNaN(width) && !Math.isNaN(height)) return [width, height];
			}
		}
		catch(e:Dynamic) {}
		return [400, 400];
	}

	public static function freePlace():Int
	{
		var taken:Array<Int> = [for (player in PlayableCharacters.list()) player.position];
		for (page in 0...Std.int(states.CharacterSelectState.MAX_SLOTS / FREE_ORDER.length))
			for (place in FREE_ORDER)
				if(!taken.contains(place + page * FREE_ORDER.length)) return place + page * FREE_ORDER.length;
		return 4;
	}

	public static function validId(id:String):Bool
		return id != null && ~/^[a-z0-9][a-z0-9_-]*$/.match(id);

	// ------------------------------------------------------------------------------------------
	// Old files
	// ------------------------------------------------------------------------------------------

	/**
	 * Makes the "vortexSheet" of the player and of its girlfriend (Vortex's spritesheets before V-Slice 0.9 had them) into 0.9's
	 * "characterData", the scale going into `extra`. True if there was one.
	 */
	public static function upgradeSheets(data:Dynamic, extra:Dynamic):Bool
	{
		var changed:Bool = false;
		if(data == null || data.charSelect == null) return false;
		for (owner in [data.charSelect, data.charSelect.gf])
		{
			if(owner == null || owner.vortexSheet == null) continue;
			var sheet:Dynamic = PlayableCharacters.validSheet(owner.vortexSheet);
			Reflect.deleteField(owner, 'vortexSheet');
			changed = true;
			if(sheet == null || owner.characterData != null) continue;

			var gf:Bool = (owner != data.charSelect);
			var fps:Int = Std.int(VSliceConvert.num(sheet.fps, 24));
			var anims:Array<Dynamic> = [];
			for (role => name in OLD_ROLES)
			{
				var prefix:String = (sheet.animations != null) ? VSliceConvert.str(Reflect.field(sheet.animations, role), '') : '';
				if(prefix.length < 1 || (gf && !GF_ANIMS.contains(name))) continue;
				var anim:Dynamic = orderAnim({name: name, prefix: prefix, frameRate: fps});
				if(name == 'idle') anim.looped = true;
				anims.push(anim);
			}
			// (in the order the editor shows them)
			var order:Array<String> = gf ? GF_ANIMS : PLAYER_ANIMS;
			anims.sort(function(a, b) return order.indexOf(a.name) - order.indexOf(b.name));
			owner.characterData = orderArt({
				assetPath: VSliceConvert.str(sheet.assetPath, ''),
				renderType: 'sparrow',
				animations: anims,
				offsets: VSliceConvert.pair(sheet.offsets, 0, 0)
			});
			var scale:Float = VSliceConvert.num(sheet.scale, 1);
			if(scale != 1) Reflect.setField(extra, gf ? 'gfScale' : 'playerScale', scale);
		}
		return changed;
	}

	/**
	 * If the player's file uses what only V-Slice 0.9 has ("characterData"): such a file says it's version 1.1.0, which 0.8 doesn't load.
	 */
	public static function needs09(data:Dynamic):Bool
	{
		if(data == null || data.charSelect == null) return false;
		return data.charSelect.characterData != null || (data.charSelect.gf != null && data.charSelect.gf.characterData != null)
			|| data.charSelect.pixelIconOffsets != null;
	}

	// ------------------------------------------------------------------------------------------
	// "_merge"
	// ------------------------------------------------------------------------------------------

	/**
	 * The operations of the "_merge/data/players/(player).json" of a mod: the characters it gives the player, a new name and place.
	 */
	public static function mergeOperations(owned:Array<String>, name:String, position:Null<Int>):Array<Dynamic>
	{
		var list:Array<Dynamic> = [];
		var order:Array<String> = ['op', 'path', 'value'];
		for (character in owned) list.push(OrderedJson.ordered({op: 'add', path: '/ownedChars/-', value: character}, order));
		if(name != null && name.length > 0) list.push(OrderedJson.ordered({op: 'replace', path: '/name', value: name}, order));
		if(position != null) list.push(OrderedJson.ordered({op: 'replace', path: '/charSelect/position', value: position}, order));
		return list;
	}

	/**
	 * What a "_merge" file of a player does, as `mergeOperations()` takes it (what else it has is left out).
	 */
	public static function readMerge(text:String):{owned:Array<String>, name:String, position:Null<Int>, others:Int}
	{
		var found = {owned: [], name: null, position: null, others: 0};
		var list:Array<Dynamic> = null;
		try
		{
			var parsed:Dynamic = haxe.Json.parse(text);
			if(Std.isOfType(parsed, Array)) list = parsed;
		}
		catch(e:Dynamic) {}
		if(list == null) return found;

		for (operation in list)
		{
			var op:String = VSliceConvert.str(operation.op, '');
			var path:String = VSliceConvert.str(operation.path, '');
			if(op == 'add' && (path == '/ownedChars/-' || path == '$.ownedChars')) found.owned.push(Std.string(operation.value));
			else if(op == 'replace' && path == '/name') found.name = Std.string(operation.value);
			else if(op == 'replace' && path == '/charSelect/position') found.position = Std.int(VSliceConvert.num(operation.value, 0));
			else found.others++;
		}
		return found;
	}

	// ------------------------------------------------------------------------------------------
	// A V-Slice copy of a Psych character
	// ------------------------------------------------------------------------------------------

	/**
	 * A V-Slice character ("data/characters/(id).json") out of a Psych one, the other way around from `VSliceConvert.convertCharacter()`
	 * (made back into a Psych one, it's the same). Only spritesheet characters: a string says what went wrong.
	 *
	 * @param prefixesOf Gives the prefixes an image's .xml has (for characters on several spritesheets: which animation is on which).
	 */
	public static function vsliceCharacter(psych:Dynamic, name:String, prefixesOf:String->Array<String>):Dynamic
	{
		if(psych == null) return 'There is no character.';
		var images:Array<String> = [for (image in VSliceConvert.str(psych.image, '').split(',')) if(image.trim().length > 0) image.trim()];
		if(images.length < 1) return 'The character has no image.';
		if(psych.vsliceAtlas == true || prefixesOf(images[0]) == null) return 'Only spritesheet characters (an image with its .xml) can be copied.';

		var scale:Float = VSliceConvert.num(psych.scale, 1);
		var position:Array<Float> = VSliceConvert.pair(psych.position, 0, 0);
		var multi:Bool = images.length > 1;
		var lists:Array<Array<String>> = multi ? [for (image in images) { var found = prefixesOf(image); (found != null) ? found : []; }] : null;

		var anims:Array<Dynamic> = [];
		for (anim in VSliceConvert.list(psych.animations))
		{
			var animName:String = VSliceConvert.str(anim.anim, '');
			var prefix:String = VSliceConvert.str(anim.name, '');
			if(animName.length < 1 || prefix.length < 1) continue;
			var offsets:Array<Float> = VSliceConvert.pair(anim.offsets, 0, 0);
			// (V-Slice scales them with the character and adds the character's own offsets, see `convertCharacter()`)
			var made:Dynamic = orderAnim({
				name: animName,
				prefix: prefix,
				offsets: [round(offsets[0] / scale + position[0]), round(offsets[1] / scale + position[1])],
				looped: (anim.loop == true),
				frameRate: Std.int(VSliceConvert.num(anim.fps, 24))
			});
			var indices:Array<Dynamic> = VSliceConvert.list(anim.indices);
			if(indices.length > 0) made.frameIndices = [for (i in indices) Std.int(i)];
			if(anim.flipX == true) made.flipX = true;
			if(anim.flipY == true) made.flipY = true;
			if(multi)
				for (i in 0...images.length)
					if(lists[i].indexOf(prefix) > -1 || [for (one in lists[i]) if(one.startsWith(prefix)) one].length > 0)
					{
						made.assetPath = images[i];
						break;
					}
			anims.push(made);
		}

		var camera:Array<Float> = VSliceConvert.pair(psych.camera_position, 0, 0);
		var icon:String = VSliceConvert.str(psych.healthicon, name);
		var pixel:Bool = (psych.no_antialiasing == true);
		var hasIdle:Bool = [for (anim in anims) if(anim.name == 'idle') anim].length > 0;
		var data:Dynamic = OrderedJson.parse('{"version": "1.0.0"}');
		data.name = name;
		data.renderType = multi ? 'multisparrow' : 'sparrow';
		data.assetPath = images[0];
		data.scale = scale;
		data.offsets = position;
		data.cameraOffsets = [-camera[0], camera[1]]; //(made for the player's side: Psych has its X the other way around there)
		data.isPixel = pixel;
		data.flipX = (psych.flip_x == true);
		data.danceEvery = VSliceConvert.num(psych.danceEvery, 1);
		data.singTime = round(VSliceConvert.num(psych.sing_duration, 4) * 1.1);
		data.startingAnimation = hasIdle ? 'idle' : 'danceRight';
		data.healthIcon = OrderedJson.ordered({id: icon, isPixel: pixel}, ['id', 'isPixel']);
		data.animations = anims;
		return data;
	}

	static inline function round(value:Float):Float
		return Math.round(value * 1000) / 1000;

	// ------------------------------------------------------------------------------------------
	// What works where
	// ------------------------------------------------------------------------------------------

	/**
	 * What a player has and lacks, for Vortex Engine, V-Slice 0.8 and V-Slice 0.9. Each line is
	 * `{what, vortex, v08, v09, why}`, the three being "OK", "NO" or "--" (not needed).
	 *
	 * @param exists Says if a file of the game's folders is there ("images/x.png"), with the player's mod as the current one.
	 */
	public static function check(id:String, data:Dynamic, extra:Dynamic, mainCharacter:String, exists:String->Bool, merges:Array<String>):Array<CheckLine>
	{
		var lines:Array<CheckLine> = [];
		inline function line(what:String, vortex:String, v08:String, v09:String, why:String)
			lines.push({what: what, vortex: vortex, v08: v08, v09: v09, why: why});

		var newFormat:Bool = needs09(data);
		line('Player file', 'OK', newFormat ? 'NO' : 'OK', 'OK', newFormat
			? 'It uses what V-Slice 0.9 added (a spritesheet or another atlas on Character Select): 0.8 doesn\'t load it at all.'
			: 'V-Slice 0.8\'s format, which 0.9 loads too.');

		var owned:Array<Dynamic> = VSliceConvert.list(data.ownedChars);
		line('Characters it owns', 'OK', owned.length > 0 ? 'OK' : 'NO', owned.length > 0 ? 'OK' : 'NO', owned.length > 0
			? 'Its songs: the ones whose player is ' + owned.join(', ') + '.'
			: 'None: V-Slice shows it no songs of its own (Vortex plays the others with its character).');

		line('Who plays the songs', (mainCharacter != null) ? 'OK' : 'NO', '--', '--', (mainCharacter != null)
			? 'On songs not made for it, Vortex swaps Boyfriend for "$mainCharacter". V-Slice plays only songs made for it.'
			: 'No character was found to play the songs ("$id-playable", "$id", the ones it owns, or the one picked on the Player tab).');

		for (gf in [false, true])
		{
			var owner:Dynamic = gf ? ((data.charSelect != null) ? data.charSelect.gf : null) : data.charSelect;
			var who:String = gf ? 'Girlfriend' : 'Player on Character Select';
			var art:Dynamic = (owner != null && Reflect.isObject(owner.characterData)) ? owner.characterData : null;
			var type:String = (art != null) ? VSliceConvert.str(art.renderType, 'animateatlas') : 'animateatlas';
			if(art != null && type == 'sparrow')
			{
				var path:String = VSliceConvert.stripLibrary(VSliceConvert.str(art.assetPath, ''));
				var image:Bool = path.length > 0 && exists('images/$path.png');
				var xml:Bool = path.length > 0 && exists('images/$path.xml');
				var anims:Int = [for (anim in VSliceConvert.list(art.animations)) if(VSliceConvert.str(anim.prefix, '').length > 0) anim].length;
				var ok:String = (image && xml && anims > 0) ? 'OK' : 'NO';
				line('$who (spritesheet)', ok, 'NO', ok, !image ? 'images/$path.png is missing.' : (!xml ? 'images/$path.xml is missing.'
					: (anims < 1 ? 'No animation has a prefix.' : '$anims animations. V-Slice 0.8 only shows texture atlases here.')));
				var scale:Float = VSliceConvert.num(Reflect.field(extra, gf ? 'gfScale' : 'playerScale'), 1);
				if(scale != 1) line('$who\'s size', 'OK', '--', 'NO', 'V-Slice has no size for it: "Copy at this size" makes the image that big.');
				continue;
			}
			if(gf && owner == null)
			{
				line(who, 'OK', 'OK', 'OK', 'None: nobody sits with it.');
				continue;
			}
			var atlas:String = (art != null) ? VSliceConvert.stripLibrary(VSliceConvert.str(art.assetPath, '')) : '';
			if(atlas.length < 1) atlas = gf ? VSliceConvert.stripLibrary(VSliceConvert.str(owner.assetPath, '')) : 'charSelect/${id}Chill';
			var found:Bool = atlas.length > 0 && exists('images/$atlas/Animation.json');
			var ok:String = found ? 'OK' : 'NO';
			line('$who (texture atlas)', ok, (art != null) ? 'NO' : ok, ok, found ? 'images/$atlas' : 'No texture atlas at images/$atlas.');
		}

		var nametag:Bool = exists('images/charSelect/' + ((id == PlayableCharacters.DEFAULT) ? 'boyfriend' : id) + 'Nametag.png');
		var nametag09:Bool = exists('images/ui/character-select/characters/nametag-$id.png');
		line('Name on Character Select', (nametag || nametag09) ? 'OK' : 'NO', nametag ? 'OK' : 'NO', nametag09 ? 'OK' : 'NO',
			'images/charSelect/${id}Nametag.png (Vortex and 0.8), images/ui/character-select/characters/nametag-$id.png (0.9).');

		var icon:Bool = exists('images/freeplay/icons/${id}pixel.png');
		line('Pixel icon', icon ? 'OK' : '--', icon ? 'OK' : 'NO', icon ? 'OK' : 'NO', icon
			? 'images/freeplay/icons/${id}pixel.png' : 'None (the Icon tab makes one): Vortex shows the health icon, V-Slice nothing.');

		var dj:Dynamic = data.freeplayDJ;
		if(dj == null) line('Freeplay DJ', '--', 'NO', 'NO', 'None: Vortex shows no DJ, V-Slice needs one on its Freeplay.');
		else
		{
			var type:String = VSliceConvert.str(dj.renderType, 'animateatlas');
			var path:String = VSliceConvert.stripLibrary(VSliceConvert.str(dj.assetPath, ''));
			var found:Bool = (type == 'sparrow') ? exists('images/$path.png') : exists('images/$path/Animation.json');
			var ok:String = found ? 'OK' : 'NO';
			line('Freeplay DJ (' + ((type == 'sparrow') ? 'spritesheet' : 'texture atlas') + ')', ok, (type == 'sparrow') ? 'NO' : ok, ok,
				found ? 'images/$path' : 'Nothing at images/$path.');
		}

		if(Reflect.isObject(extra.freeplayCard) && Reflect.fields(extra.freeplayCard).length > 0)
			line('Card behind the DJ', 'OK', '--', '--', 'Its texts, colors and image are only for Vortex: on V-Slice a card like that is a script.');

		line('Results screen', (data.results != null) ? 'OK' : '--', (data.results != null) ? 'OK' : 'NO', (data.results != null) ? 'OK' : 'NO',
			(data.results != null) ? 'Its own animations for each rank.' : 'None: Vortex shows Boyfriend\'s, V-Slice needs them.');

		if(merges.length > 0) line('Changed by mods', 'OK', 'OK', 'OK', '"_merge" files of: ' + merges.join(', ') + '.');
		return lines;
	}
}

typedef CheckLine =
{
	var what:String;
	var vortex:String;
	var v08:String;
	var v09:String;
	var why:String;
}
