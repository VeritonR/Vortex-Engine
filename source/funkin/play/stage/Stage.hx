package funkin.play.stage;

import flixel.FlxBasic;
import objects.Character;

#if HSCRIPT_ALLOWED
import hxc.HxcRuntime;
#end

/**
 * The stage as V-Slice scripts know it, and what V-Slice stage scripts extend.
 * The stage itself is still made by Psych out of the mod's stage file, this only gives its things the names scripts look for.
 */
@:access(states.PlayState)
class Stage extends funkin.modding.ScriptedBase
{
	/**
	 * What a stage's scripts load first (0.9 calls it to cache them, a script's own calls this one and adds its things). Nothing
	 * here: the engine loads things as they're used.
	 */
	public static function queryAssets(type:Dynamic, entryId:String, ?params:Dynamic):Array<Dynamic> return [];

	public var id(default, null):String;

	/**
	 * The name the stage's file gives it ("Unknown" without one), like V-Slice's: scripts check it to know they're on their stage
	 * (an event that changes the colors of a stage's things only does it on that one).
	 */
	public var stageName(get, never):String;
	function get_stageName():String
	{
		var name:Dynamic = (_data != null) ? Reflect.field(_data, 'name') : null;
		return (name != null) ? Std.string(name) : 'Unknown';
	}

	/**
	 * V-Slice's picture its stage scripts mask characters with (they make and give it themselves).
	 */
	public var maskTexture:openfl.display.BitmapData = null;

	/**
	 * V-Slice 0.9's: the point its stage scripts move the stage's sprites from instead of the camera's scroll (a "virtual camera"),
	 * stored for them. The engine's sprites follow the camera as usual.
	 */
	public var vcamPoint:Null<flixel.math.FlxPoint> = null;

	/**
	 * V-Slice 0.9's: the song's events, for the stage's scripts (set when the song starts, like `PlayState.songEvents`).
	 */
	public var songEvents:Null<Array<funkin.data.song.SongData.SongEventData>> = null;

	/**
	 * V-Slice 0.9's: called by its camera editor to reset what the events did (the engine has no such editor).
	 */
	public function onEventReset():Void {}

	/**
	 * The characters by their kind ("bf", "dad" and "gf").
	 */
	/**
	 * V-Slice's map of the stage's characters, which is how its stage knows who the song's ones are: scripts that swap a character put
	 * the new one there themselves (`characters.set('dad', newDad)`), and that one sings the notes from then on (see `StageCharacters`).
	 */
	public var characters(get, null):StageCharacters;
	// (made the first time it's asked for: the stages of scripts are made without the constructor. Not a `Map`: one of strings is
	// a `StringMap` once built, whose `set()` can't be told about anything)
	function get_characters():StageCharacters
	{
		if(characters == null) characters = new StageCharacters(this);
		return characters;
	}

	// Layers of the stage file's things, what scripts add goes behind the ones with a bigger layer
	var layers:Array<{object:FlxBasic, zIndex:Float}> = null;
	var characterLayers:Map<String, Float> = ['gf' => 100, 'dad' => 200, 'bf' => 300];

	var game(get, never):states.PlayState;
	inline function get_game():states.PlayState
		return states.PlayState.instance;

	public function new(id:String, ?params:Dynamic)
	{
		this.id = id;
	}

	// (the engine's own changes to `characters`, which aren't a script's swap)
	var settingCharacter:Bool = false;

	// A script put a character in the place of the song's one of a kind on the map (`characters.set('dad', newDad)`). On V-Slice that
	// makes it the one who sings the notes, the side's icon and what `getDad()` gives: here it's made the song's, where and how the script
	// left it. A mod's character changer did that: the new character only danced, the old one (hidden) sang, and an event that faded
	// out the new Boyfriend faded out the old one
	function characterSetByScript(kind:String, character:Character):Void
	{
		if(settingCharacter || game == null || character == null || !isSongKind(kind) || groupOf(kind) == null) return;
		if(songCharacter(kind) == character) return;

		var x:Float = character.x;
		var y:Float = character.y;
		var scaleX:Float = character.scale.x;
		var scaleY:Float = character.scale.y;
		var flipX:Bool = character.flipX;
		var visible:Bool = character.visible;
		var alpha:Float = character.alpha;
		var animation:String = character.getAnimationName();

		replaceSongCharacter(character, kind);

		character.scale.set(scaleX, scaleY);
		character.flipX = flipX;
		character.setPosition(x, y);
		character.homePosition = FlxPoint.get(x, y);
		character.visible = visible;
		character.alpha = alpha;
		if(animation != null && animation.length > 0 && character.hasAnimation(animation)) character.playAnim(animation, true);
	}

	// ------------------------------------------------------------------------------------------
	// Stages other than the song's (V-Slice scripts change the stage in the middle of a song)
	// ------------------------------------------------------------------------------------------

	/**
	 * What the stage's file has, with the default values of what it leaves out (V-Slice's `_data`: `props`, `directory`, `cameraZoom`...).
	 */
	public var _data(get, never):Dynamic;
	var __data:Dynamic = null;
	function get__data():Dynamic
	{
		if(__data == null) __data = funkin.data.stage.StageRegistry.instance.parseEntryData(id);
		return __data;
	}

	public var alive(default, null):Bool = true;
	// (V-Slice's stage is a sprite group, which has flixel's `health`: stage scripts read it as theirs, IndieCross' Hall)
	public var health:Float = 1;

	// The sprites this stage made when it was built while a song was going on (the song's own stage has them made by PlayState)
	var builtProps:Array<FlxBasic> = null;

	/**
	 * If this is the stage the song was started with, which PlayState makes out of the stage's file (see `backend.VSliceScripts`).
	 */
	@:allow(backend.VSliceScripts)
	var madeForSong:Bool = false;

	// If this is the stage PlayState made for the song, instead of one built after
	inline function isSongStage():Bool return builtProps == null;

	/**
	 * V-Slice's group contains the props, script additions and characters in draw order.
	 * Objects added to PlayState itself are not stage children, even on the game camera.
	 */
	public var group(get, never):StagePropList;
	function get_group():StagePropList
	{
		var list:Array<FlxBasic> = [];
		if(alive && game != null && game.members != null)
		{
			var props = new haxe.ds.ObjectMap<FlxBasic, Bool>();
			for(prop in stageProps()) props.set(prop, true);
			var bf = getBoyfriend();
			var dad = getDad();
			var gf = getGirlfriend();
			for(member in allMembers())
			{
				if(member == null || isSongGroup(member)) continue;
				if(!owns(member) && !props.exists(member) && member != bf && member != dad && member != gf) continue;
				if(Std.isOfType(member, FlxSprite) && !isLiveSprite(member)) continue;
				list.push(member);
			}
		}
		return new StagePropList(list, this);
	}

	// Stage changes can hand the characters to the next stage. Only the
	// file's props are unconditionally removed during teardown.
	function stageProps():Array<FlxBasic>
	{
		var list:Array<FlxBasic> = [];
		if(!isSongStage())
		{
			for (prop in builtProps)
				if(prop != null) list.push(prop);
		}
		else if(game != null)
		{
			for (name in propNames())
			{
				var prop:Dynamic = getNamedProp(name);
				if(Std.isOfType(prop, FlxBasic) && !list.contains(prop)) list.push(prop);
			}
		}
		return list;
	}

	// Names of the sprites of the stage's file
	// (read once: the stage's `group` and `members` ask for them each time a script does, and the file was read each time)
	var fileProps:Array<String> = null;
	var filePropsOf:String = null;

	function propNames():Array<String>
	{
		if(fileProps != null && filePropsOf == id) return fileProps;
		var names:Array<String> = [];
		try
		{
			var file:Dynamic = stageFile();
			var objects:Array<Dynamic> = (file != null && file.vslice != null) ? file.objects : null;
			if(objects != null)
				for (object in objects)
					if(object != null && object.name != null && !backend.StageData.reservedNames.contains(Std.string(object.name)))
						names.push(Std.string(object.name));
			fileProps = names;
			filePropsOf = id;
		}
		catch(e:Dynamic) {}
		return names;
	}

	// The stage's file as the engine reads it. One put in place of the song's can be any of the base game's in V-Slice's own format
	function stageFile():Dynamic
	{
		#if MODS_ALLOWED
		if(!madeForSong)
		{
			var file:Dynamic = backend.PolymodCompat.getStageFile(id);
			if(file != null) return file;
		}
		#end
		return backend.StageData.getStageFile(id);
	}

	/**
	 * Makes the stage's sprites, when it's not the one the song started with: on the stage's file's places and layers, with the
	 * characters' places, the camera's zoom and its offsets of this stage. The characters themselves are the scripts' to change.
	 */
	function buildOtherStage():Void
	{
		if(game == null || builtProps != null) return;
		builtProps = [];

		var file:Dynamic = stageFile();
		if(file == null)
		{
			trace('The stage "$id" does not exist');
			return;
		}

		// the characters' groups go where the new stage's file puts them, among its sprites (the old stage's are gone by now)
		var place:Int = -1;
		for (group in [game.gfGroup, game.dadGroup, game.boyfriendGroup])
		{
			var index:Int = game.members.indexOf(group);
			if(index > -1 && (place < 0 || index < place)) place = index;
		}
		for (group in [game.gfGroup, game.dadGroup, game.boyfriendGroup])
			game.remove(group, true);

		var made:FlxTypedGroup<FlxBasic> = new FlxTypedGroup<FlxBasic>();
		var hideGirlfriend:Bool = (file.hide_girlfriend == true);
		var objects:Array<Dynamic> = file.objects;
		var list:Map<String, FlxSprite> = [];
		if(objects != null && objects.length > 0)
			list = backend.StageData.addObjectsToState(objects, hideGirlfriend ? null : game.gfGroup, game.dadGroup, game.boyfriendGroup, made);
		else
		{
			if(!hideGirlfriend) made.add(game.gfGroup);
			made.add(game.dadGroup);
			made.add(game.boyfriendGroup);
		}
		if(!made.members.contains(game.gfGroup)) made.add(game.gfGroup); //(hidden, but still where its character is kept)
		game.gfGroup.visible = !hideGirlfriend;

		if(place < 0) place = game.members.length;
		for (object in made.members.copy())
		{
			made.remove(object, true);
			game.insert(place++, object);
			if(object != game.gfGroup && object != game.dadGroup && object != game.boyfriendGroup) builtProps.push(object);
		}

		for (name => sprite in list)
			if(!backend.StageData.reservedNames.contains(name))
				game.variables.set(name, sprite);
		if(file.vslice != null && objects != null) game.setupVSliceProps(objects, list);

		// where the characters stand, and how much they move with the camera
		game.boyfriendGroup.setPosition(file.boyfriend[0], file.boyfriend[1]);
		game.dadGroup.setPosition(file.opponent[0], file.opponent[1]);
		game.gfGroup.setPosition(file.girlfriend[0], file.girlfriend[1]);
		if(file.vslice != null && file.vslice.characters != null)
		{
			var places:Dynamic = file.vslice.characters;
			game.vsliceStagePlaces = places;
			game.boyfriendGroup.scrollFactor.set(places.bf.scroll[0], places.bf.scroll[1]);
			game.dadGroup.scrollFactor.set(places.dad.scroll[0], places.dad.scroll[1]);
			if(file.vslice.gfScroll != null) game.gfGroup.scrollFactor.set(file.vslice.gfScroll[0], file.vslice.gfScroll[1]);
		}

		// the camera
		game.defaultCamZoom = file.defaultZoom;
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade != null) facade.stageZoom = file.defaultZoom;
		game.boyfriendCameraOffset = (file.camera_boyfriend != null) ? file.camera_boyfriend : [0, 0];
		game.opponentCameraOffset = (file.camera_opponent != null) ? file.camera_opponent : [0, 0];
		game.girlfriendCameraOffset = (file.camera_girlfriend != null) ? file.camera_girlfriend : [0, 0];
		if(file.camera_speed != null) game.cameraSpeed = file.camera_speed;

		layers = null;
	}

	/**
	 * On V-Slice this is what makes the stage's sprites, scripts override it to add their own after calling `super.buildStage()`.
	 * Here it's called when the stage and the characters already exist.
	 *
	 * V-Slice puts each sprite of the stage's file on the stage with `addProp()`, which scripts replace to do things to them as they come
	 * (a shader for everything, a blend mode for the lights...): a script that has its own is given each of those sprites here.
	 */
	public function buildStage():Void
	{
		// a stage other than the one PlayState made for the song (even of the same id: a script going back to the song's stage
		// after taking it off makes it again), that a script is putting in its place
		if(game != null && !madeForSong) buildOtherStage();

		// (the sprites of the file get their layers right away, like V-Slice's props have their zIndex from when they're made: Vs
		// Impostor's airship makes copies of its clouds with the zIndex of the clouds, read right after this. Without it they had none,
		// and went on top of everything)
		if(layers == null && game != null) loadLayers();

		#if HSCRIPT_ALLOWED
		var script = HxcRuntime.getInstance(this);
		if(script == null || game == null || !script.hasMethod('addProp')) return;

		var names:Array<String> = propNames();

		announcingProps = true;
		for (name in names)
		{
			var prop:Dynamic = getNamedProp(name);
			if(Std.isOfType(prop, FlxBasic)) HxcRuntime.call(this, 'addProp', [prop, name]);
		}
		announcingProps = false;
		#end
	}

	// While the sprites the stage already has are being given to the script's `addProp()`: its `super.addProp()` has nothing left to add
	var announcingProps:Bool = false;

	/**
	 * The images of the stage's props, as V-Slice gives them ("assets/shared/images/thing.png"). Scripted stages add theirs.
	 */
	public function fetchAssetPaths():Array<String>
	{
		var result:Array<String> = [];
		var props:Array<Dynamic> = (_data != null && Std.isOfType(_data.props, Array)) ? _data.props : [];
		for (prop in props)
		{
			if(prop == null || prop.assetPath == null) continue;
			var path:String = Std.string(prop.assetPath);
			if(path.startsWith('#')) continue; //(a color, not an image)
			var atlas:Bool = (prop.animType != null && Std.string(prop.animType).toLowerCase() == 'animateatlas');
			result.push(funkin.Paths.file('images/' + backend.VSliceLayout.relative(path, 'gameplay/stages/$id', atlas) + '.png'));
		}
		return result;
	}

	/**
	 * V-Slice's map of the stage's sprites by their name (`currentStage.namedProps.exists('thing')`): here they're the song's
	 * variables, the same ones `getNamedProp()` finds.
	 */
	public var namedProps(get, never):NamedProps;
	function get_namedProps():NamedProps return new NamedProps(this);

	/**
	 * A sprite of the stage file by its name.
	 */
	public function getNamedProp(name:String):Dynamic
	{
		if(game == null) return null;

		var prop:Dynamic = game.variables.get(name);
		if(prop == null) prop = game.getLuaObject(name);
		#if HSCRIPT_ALLOWED
		// what a script named on another stage isn't this one's, like on V-Slice, where each stage has its own names
		if(prop != null && !Std.isOfType(prop, String))
		{
			var owner:Dynamic = HxcRuntime.getExtra(prop, NAMED_ON);
			if(owner != null && owner != this) return null;
		}
		if(prop == null) prop = enginePiece(name);
		#end
		return prop;
	}

	#if HSCRIPT_ALLOWED
	// The names of V-Slice's stage -> the sprites of the engine's own version of it (see `PolymodCompat.ENGINE_OWN_STAGES`), which have
	// none: the song of a mod that plays on one asked for its tree by name, got nothing, and its script stopped there
	var enginePieces:Map<String, FlxSprite> = null;
	var engineImages:Array<{name:String, image:String}> = null;
	var engineLooked:Int = -1;

	function enginePiece(name:String):FlxSprite
	{
		if(name == null || game == null || game.isVSliceStage || !isSongStage()) return null;
		if(engineImages == null)
		{
			engineImages = backend.PolymodCompat.baseStageProps(backend.VSliceConvert.vsliceStageName(states.PlayState.curStage));
			enginePieces = [];
		}
		// (again when the song has more things: some of the stage's are added after the characters)
		if(engineImages.length > 0 && !enginePieces.exists(name) && engineLooked != game.members.length)
		{
			engineLooked = game.members.length;
			var used:Array<FlxSprite> = [for (sprite in enginePieces) sprite];
			for (piece in engineImages)
			{
				if(enginePieces.exists(piece.name)) continue;
				var sprite:FlxSprite = spriteWithImage(piece.image, game.members, used);
				if(sprite == null) continue;
				used.push(sprite);
				enginePieces.set(piece.name, sprite);
			}
		}
		var found:FlxSprite = enginePieces.get(name);
		return (found != null && found.exists && found.scale != null) ? found : null;
	}

	static function spriteWithImage(image:String, members:Array<FlxBasic>, used:Array<FlxSprite>):FlxSprite
	{
		for (member in members)
		{
			if(member == null) continue;
			if(Std.isOfType(member, flixel.group.FlxGroup))
			{
				var inside:FlxSprite = spriteWithImage(image, cast (cast member : flixel.group.FlxGroup).members, used);
				if(inside != null) return inside;
				continue;
			}
			if(!Std.isOfType(member, FlxSprite) || Std.isOfType(member, Character)) continue;
			var sprite:FlxSprite = cast member;
			if(sprite.graphic == null || used.contains(sprite)) continue;
			var key:String = Std.string(sprite.graphic.assetsKey != null ? sprite.graphic.assetsKey : sprite.graphic.key);
			if(('/' + haxe.io.Path.withoutExtension(key)).endsWith('/images/' + image)) return sprite;
		}
		return null;
	}
	#end

	// The stage a script gave something its name on (`namedProps.set()`, `addProp()`). The names are kept with the song's
	// (`variables`), which every stage of the song shares: on V-Slice they're the stage's own. Vs Impostor's stage changer
	// destroyed what the new stage had for "bfGhost", which was its double note trails' one from the first stage
	@:allow(funkin.play.stage.NamedProps)
	static inline final NAMED_ON:String = '__namedOnStage';

	function claimName(prop:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		if(prop != null && !Std.isOfType(prop, String) && !Std.isOfType(prop, Float) && !Std.isOfType(prop, Bool))
			HxcRuntime.setExtra(prop, NAMED_ON, this);
		#end
	}

	/**
	 * Tells the stage about the characters of the song, once they and the scripts made for them exist.
	 * On V-Slice it's the stage that puts the characters on their places, with `addCharacter()`: stage scripts override it to do things to them.
	 */
	// (the stage was put in the order of its layers once it had its characters, see `add()`)
	var charactersSetUp:Bool = false;

	public function setupCharacters():Void
	{
		if(game == null) return;
		if(layers == null) loadLayers();

		var list:Array<Character> = [game.gf, game.dad, game.boyfriend];
		var types:Array<String> = ['gf', 'dad', 'bf'];
		for (index => character in list)
		{
			if(character == null || list.indexOf(character) != index) continue;

			character.characterType = types[index];
			character.zIndex = Std.int(characterLayers.get(types[index]));
			character.homePosition = FlxPoint.get(character.x, character.y);
			character.resetStageCameraFocus();

			#if HSCRIPT_ALLOWED
			HxcRuntime.call(this, 'addCharacter', [character, types[index]]);
			#else
			addCharacter(character, types[index]);
			#end
		}

		// then everything is put in the order of its layer, like V-Slice does once it has the characters: stage scripts give what they
		// add its layer after adding it (Vs Impostor's falling buildings on Ejected were in front of the characters)
		addedSinceSort = []; //(on V-Slice these were on the stage before the characters)
		refresh();
		charactersSetUp = true;
	}

	/**
	 * Called with each character of the song. A character made by a script (`CharacterDataParser.fetchCharacter()`)
	 * is put on the stage where the song's character of that kind is.
	 */
	/**
	 * The characters scripts made and put on the stage, besides the three of the song. The game treats them like those:
	 * they dance to the beat and sing the notes of the side they're on (see `backend.VSliceScripts`).
	 */
	public var extraCharacters(get, never):Array<Character>;
	var addedCharacters:Array<Character> = []; //(the ones given to `addCharacter()`)
	function get_extraCharacters():Array<Character>
	{
		// V-Slice tells who's on `characters` about the song, and nobody else: scripts put them there themselves
		// (`stage.characters.set('pet', pet)`), or add one and give the place back to the song's (Hazier River's trails on Headache
		// keep the pose they're given, they sang every note here)
		var list:Array<Character> = [];
		for (kind => character in characters)
		{
			if(character == null || songTypeOf(character) != null || list.contains(character)) continue;
			// (one the song's character was swapped from is still there when the swap wasn't a script's)
			if(isSongKind(kind) && !addedCharacters.contains(character)) continue;
			list.push(character);
		}
		return list;
	}

	static inline function isSongKind(kind:String):Bool
		return kind == 'bf' || kind == 'dad' || kind == 'gf';

	public function addCharacter(character:Character, charType:String):Void
	{
		if(character == null) return;
		// (compiled scripts give V-Slice's `CharacterType`, which comes as its name: "BF")
		charType = (charType == null) ? 'other' : charType.toLowerCase();

		character.characterType = charType;
		if(isSongKind(charType)) character.name = charType; //(stage scripts tell the characters apart by it)
		settingCharacter = true;
		characters.set(isSongKind(charType) ? charType : character.characterId, character); //(the others by their name, like V-Slice's)
		settingCharacter = false;
		giveCameras(character);
		// (the health icon becomes the one of the character that's added as the player or the opponent, like on V-Slice: mods add
		// the characters of their "Change Character" events ahead of time and give the song's ones back after, counting on it)
		if(charType == 'bf') character.initHealthIcon(false);
		else if(charType == 'dad') character.initHealthIcon(true);
		if(game == null || (songTypeOf(character) != null && inItsGroup(character)))
		{
			#if HSCRIPT_ALLOWED
			backend.VSliceScripts.characterAdded(character);
			#end
			return;
		}

		// The song's character of that kind was taken off the stage (`remove()`) or killed (`kill()`): this one is the song's now.
		// It's how the mods' "Change Character" events work, they take one out and add another
		var current:Character = songCharacter(charType);
		if(groupOf(charType) != null && (current == null || !inItsGroup(current) || !current.exists))
		{
			replaceSongCharacter(character, charType);
			return;
		}

		var group:FlxSpriteGroup = switch(charType)
		{
			case 'bf': game.boyfriendGroup;
			case 'gf': game.gfGroup;
			default: game.dadGroup;
		}

		// the player's side faces the other way, which characters only find out when they're made
		if(charType == 'bf' && !character.isPlayer) character.setPlayerSide(true);

		if(group != null)
		{
			character.setPosition(group.x, group.y);
			game.startCharacterPos(character, charType == 'dad');
			character.scrollFactor.copyFrom(group.scrollFactor);
		}

		if(layers == null) loadLayers();
		if(characterLayers.exists(charType)) character.zIndex = Std.int(characterLayers.get(charType));
		character.homePosition = FlxPoint.get(character.x, character.y);
		character.resetStageCameraFocus();
		character.dance();
		add(character);
		if(!addedCharacters.contains(character)) addedCharacters.push(character);

		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.characterAdded(character);
		#end
	}

	// The group the song's character of a kind is kept in, null for the kinds that aren't one of the three
	function groupOf(charType:String):FlxSpriteGroup
	{
		if(game == null) return null;
		return switch(charType)
		{
			case 'bf': game.boyfriendGroup;
			case 'gf': game.gfGroup;
			case 'dad': game.dadGroup;
			default: null;
		}
	}

	function songCharacter(charType:String):Character
	{
		if(game == null) return null;
		return switch(charType)
		{
			case 'bf': game.boyfriend;
			case 'gf': game.gf;
			case 'dad': game.dad;
			default: null;
		}
	}

	// Which of the song's three a character is ("bf", "dad" or "gf"), null if it's none of them
	function songTypeOf(character:FlxBasic):String
	{
		if(game == null || character == null) return null;
		if(character == game.boyfriend) return 'bf';
		if(character == game.dad) return 'dad';
		if(character == game.gf) return 'gf';
		return null;
	}

	function inItsGroup(character:FlxBasic):Bool
	{
		var group:FlxSpriteGroup = groupOf(songTypeOf(character));
		return group != null && group.members.contains(cast character);
	}

	// One of the song's characters that's put on the stage again (scripts take one out and put it back to change its layer:
	// `remove(char)` and then `insert(index, char)`): it goes back into its group, which is what has its place and its layer here
	function backIntoGroup(object:FlxBasic):Void
	{
		var group:FlxSpriteGroup = groupOf(songTypeOf(object));
		if(group == null || group.members.contains(cast object)) return;

		game.remove(object, true);
		var sprite:flixel.FlxSprite = cast object;
		var x:Float = sprite.x;
		var y:Float = sprite.y;
		group.add(sprite);
		if(takenOut.remove(object)) sprite.setPosition(x, y); //(see `takeOut()`)
	}

	// The song's characters that were taken off the stage and are where they were on it
	var takenOut:Array<FlxBasic> = [];

	// Takes a character out of its group, leaving it at the place it was. Flixel's groups take their own place off of what leaves
	// them, and on V-Slice a character that's out of the stage is still where it stood: "Change Character" events give the new one the
	// place of the one they took out (`newCharacter.x = oldCharacter.x`), which put it away from its place by where the stage has it
	function takeOut(group:FlxSpriteGroup, character:flixel.FlxSprite):Void
	{
		var x:Float = character.x;
		var y:Float = character.y;
		group.remove(character, true);
		character.setPosition(x, y);
		if(!takenOut.contains(character)) takenOut.push(character);
	}

	// Makes a character the song's one of a kind: on its place, with the notes, the camera and the icon of that side
	function replaceSongCharacter(character:Character, charType:String):Void
	{
		var group:FlxSpriteGroup = groupOf(charType);
		var old:Character = songCharacter(charType);
		if(old != null && old != character && group.members.contains(old)) takeOut(group, old);

		// (from wherever a script had it waiting)
		game.remove(character, true);
		addedCharacters.remove(character);
		if(layers != null)
			for (entry in layers)
				if(entry.object == character)
				{
					layers.remove(entry);
					break;
				}

		if(charType == 'bf' && !character.isPlayer) character.setPlayerSide(true);

		// (who it is first: where it's put depends on that)
		switch(charType)
		{
			case 'bf': game.boyfriend = character;
			case 'gf': game.gf = character;
			default: game.dad = character;
		}
		#if HSCRIPT_ALLOWED
		if(old != null && old != character) backend.VSliceScripts.characterRemoved(old);
		#end

		character.scrollFactor.copyFrom(group.scrollFactor);
		character.setPosition(0, 0);
		// (its size is measured on its idle, like when it was first placed: one taken off the stage in the middle of another pose, a
		// bigger picture of another of its sheets, was measured on that one and stood almost 300 pixels too high when it came back,
		// YOURSELF's opponent after turning small and back)
		var idleName:String = (character.danceIdle ? 'danceLeft' : 'idle') + character.idleSuffix;
		if(character.isVSlice && !character.hasAnimation(idleName)) idleName = 'danceLeft' + character.idleSuffix;
		if(character.hasAnimation(idleName)) character.playAnim(idleName, true);
		game.startCharacterPos(character, charType == 'dad');
		if(!group.members.contains(character)) group.add(character);
		takenOut.remove(character);

		if(layers == null) loadLayers();
		if(characterLayers.exists(charType)) character.zIndex = Std.int(characterLayers.get(charType));
		character.homePosition = FlxPoint.get(character.x, character.y);
		character.resetStageCameraFocus();
		character.dance();

		// the side's icon is the character's, like V-Slice's own `addCharacter()` leaves it
		if(charType == 'bf' && game.iconP1 != null) game.iconP1.changeIcon(character.healthIcon);
		if(charType == 'dad' && game.iconP2 != null) game.iconP2.changeIcon(character.healthIcon);
		if(charType != 'gf') game.reloadHealthBarColors();

		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.characterAdded(character);
		#end
	}

	// Where the stage's file puts each character (their feet, on V-Slice stages)
	public function getBoyfriendPosition():FlxPoint
		return (game != null && game.boyfriendGroup != null) ? new FlxPoint(game.boyfriendGroup.x, game.boyfriendGroup.y) : new FlxPoint();
	public function getDadPosition():FlxPoint
		return (game != null && game.dadGroup != null) ? new FlxPoint(game.dadGroup.x, game.dadGroup.y) : new FlxPoint();
	public function getGirlfriendPosition():FlxPoint
		return (game != null && game.gfGroup != null) ? new FlxPoint(game.gfGroup.x, game.gfGroup.y) : new FlxPoint();

	// `pop`: the character is taken off the stage too, like on V-Slice (out of its group here, put back by adding it again):
	// YOURSELF's song has no Girlfriend this way (`getGirlfriend(true)`)
	public function getBoyfriend(?pop:Bool):Character return popped(onStage('bf', (game != null) ? game.boyfriend : null), pop);
	public function getPlayer(?pop:Bool):Character return getBoyfriend(pop);
	public function getDad(?pop:Bool):Character return popped(onStage('dad', (game != null) ? game.dad : null), pop);
	public function getOpponent(?pop:Bool):Character return getDad(pop);
	public function getGirlfriend(?pop:Bool):Character return popped(onStage('gf', (game != null) ? game.gf : null), pop);

	// V-Slice's stage only has the characters it was given (`addCharacter()`): one a script puts in place of the song's has none until
	// the script adds them. Mods' stage changers look for the old characters on the new stage and destroy what they find, which was
	// the character the song had: a character kept to come back later (`revive()`) came back destroyed, Release's opponents
	function onStage(kind:String, character:Character):Character
		return (madeForSong || characters.exists(kind)) ? character : null;

	function popped(character:Character, pop:Null<Bool>):Character
	{
		if(pop == true && character != null) remove(character);
		return character;
	}

	/**
	 * Tells the characters of the stage's script about something: Dad, Boyfriend, Girlfriend, then the others (V-Slice's order).
	 */
	public function dispatchToCharacters(event:funkin.modding.events.ScriptEvent):Void
	{
		for (id in ['dad', 'bf', 'gf']) dispatchToCharacter(id, event);
	}

	public function dispatchToCharacter(characterId:String, event:funkin.modding.events.ScriptEvent):Void
	{
		var character:Character = getCharacter(characterId);
		if(character != null) funkin.modding.events.ScriptEventDispatcher.callEvent(character, event);
	}

	public function getCharacter(id:String):Character
	{
		return switch(id)
		{
			case 'bf', 'boyfriend', 'player': getBoyfriend();
			case 'dad', 'opponent': getDad();
			case 'gf', 'girlfriend': getGirlfriend();
			default: characters.get(id); //(the ones scripts put there themselves, like V-Slice's)
		}
	}

	// (the song's characters are inside of a group each here: to scripts they're on the stage themselves, where their groups are)
	// The stage is part of PlayState here: what's on the stage is what PlayState has on the game's camera, without the HUD and
	// what scripts put on the other cameras (a black screen for a cutscene), which on V-Slice are PlayState's and not the stage's
	public var members(get, never):Array<FlxBasic>;
	function get_members():Array<FlxBasic>
	{
		if(game == null) return [];
		// V-Slice's stage is a group of sprites, so everything on it has what a sprite has: scripts that darken everything on the stage
		// set `color` on each (2hot's cans). Here they're the song's things on the game's camera, so the ones that aren't sprites (the point
		// the camera follows, objects of other mods' scripts) and the song's own groups (the ratings, on that camera with "Ratings on the
		// game") are left out: they're the song's on V-Slice. So are sprites that were destroyed, which a script can't do anything with: a
		// module that keeps one of its sprites and adds it to every song adds it again when the song is restarted (here the song is
		// made again, and what it had is destroyed with it), and setting a destroyed text's color stops the script with an error
		return [for (member in allMembers()) if(member != null && isLiveSprite(member) && !isSongGroup(member) && onGameCamera(member)) member];
	}

	/**
	 * V-Slice's stage is a group of sprites with a place of its own, 0, 0 when it's made: moving it moves everything on it, like
	 * scripts that shake the whole stage (`IntervalShake.shake(currentStage, ...)`). Here what's on it (`members`, the characters
	 * too) is moved by as much as it's moved.
	 */
	public var x(default, set):Float = 0;
	function set_x(value:Float):Float
	{
		var by:Float = value - x;
		if(by != 0) for (member in members) moveMember(member, by, 0);
		return x = value;
	}

	public var y(default, set):Float = 0;
	function set_y(value:Float):Float
	{
		var by:Float = value - y;
		if(by != 0) for (member in members) moveMember(member, 0, by);
		return y = value;
	}

	static function moveMember(member:FlxBasic, byX:Float, byY:Float):Void
	{
		var object:flixel.FlxObject = Std.downcast(member, flixel.FlxObject);
		if(object == null) return;
		object.x += byX;
		object.y += byY;
	}

	/**
	 * How wide and tall what's on the stage is, from the left of what's the most to the left to the right of what's the most to the
	 * right (V-Slice's group's size: shaking the stage moves it by a part of it).
	 */
	public var width(get, never):Float;
	function get_width():Float return span(true);

	public var height(get, never):Float;
	function get_height():Float return span(false);

	function span(across:Bool):Float
	{
		var start:Float = Math.POSITIVE_INFINITY;
		var end:Float = Math.NEGATIVE_INFINITY;
		for (member in members)
		{
			var object:flixel.FlxObject = Std.downcast(member, flixel.FlxObject);
			if(object == null) continue;
			var from:Float = across ? object.x : object.y;
			start = Math.min(start, from);
			end = Math.max(end, from + (across ? object.width : object.height));
		}
		return (end > start) ? end - start : 0;
	}

	// (a sprite that was destroyed has no `scale` anymore, every other one has one. Not `colorTransform`: flixel 6 keeps it)
	static function isLiveSprite(member:FlxBasic):Bool
	{
		var sprite:FlxSprite = Std.downcast(member, FlxSprite);
		return sprite != null && sprite.scale != null;
	}

	function isSongGroup(member:FlxBasic):Bool
		return member == game.camFollow || member == game.comboGroup || member == game.uiGroup || member == game.noteGroup;

	/**
	 * V-Slice's stage is a group the song updates on every frame, and stage scripts override this to do something each frame
	 * (Sonic.exe's Fatality closes its error popups when they're clicked). What's on the stage is updated by the song itself.
	 */
	public function update(elapsed:Float):Void {}

	// V-Slice's stage is a group: its scripts go through what's on it (Sonic.exe's stage lights darken everything but the characters)
	public function forEach(func:Dynamic->Void, recurse:Bool = false):Void
		for (member in members) if(member != null) func(member);
	public function forEachAlive(func:Dynamic->Void, recurse:Bool = false):Void
		for (member in members) if(member != null && member.exists && member.alive) func(member);
	public function forEachExists(func:Dynamic->Void, recurse:Bool = false):Void
		for (member in members) if(member != null && member.exists) func(member);
	public function forEachDead(func:Dynamic->Void, recurse:Bool = false):Void
		for (member in members) if(member != null && !member.alive) func(member);
	public function forEachOfType(type:Dynamic, func:Dynamic->Void, recurse:Bool = false):Void
		for (member in members) if(member != null && Std.isOfType(member, type)) func(member);

	function onGameCamera(member:FlxBasic):Bool
	{
		var cameras:Array<FlxCamera> = null;
		try
		{
			cameras = member.cameras;
		}
		catch(e:Dynamic) {}
		return cameras == null || cameras.contains(game.camGame) || (_cameras != null && cameras == _cameras);
	}

	/**
	 * The cameras the stage is drawn on (V-Slice's stage is a group of sprites: giving it cameras gives them to everything on it, the
	 * characters too, and to what's added to it later). Sonic.exe's Yourself draws the stage on two cameras of its own, side by side:
	 * they were black, the stage was only on the game's camera.
	 */
	public var cameras(get, set):Array<FlxCamera>;
	var _cameras:Array<FlxCamera> = null;
	function get_cameras():Array<FlxCamera>
	{
		if(_cameras != null) return _cameras;
		return (game != null) ? [game.camGame] : [FlxG.camera];
	}
	function set_cameras(value:Array<FlxCamera>):Array<FlxCamera>
	{
		if(game != null && value != _cameras)
			for (member in members) member.cameras = (value != null) ? value : [game.camGame];
		return _cameras = value;
	}

	public var camera(get, set):FlxCamera;
	function get_camera():FlxCamera
	{
		var list:Array<FlxCamera> = cameras;
		return (list != null && list.length > 0) ? list[0] : FlxG.camera;
	}
	function set_camera(value:FlxCamera):FlxCamera
	{
		cameras = (value != null) ? [value] : null;
		return value;
	}

	// (what's added to the stage gets its cameras, like on V-Slice's group, when a script gave it some)
	function giveCameras(object:FlxBasic):Void
	{
		if(_cameras != null && object != null) object.cameras = _cameras;
	}

	function allMembers():Array<FlxBasic>
	{
		var list:Array<FlxBasic> = game.members;
		var copied:Bool = false;
		for (charType in ['gf', 'dad', 'bf'])
		{
			var group:FlxSpriteGroup = groupOf(charType);
			var character:Character = songCharacter(charType);
			var index:Int = (group != null) ? list.indexOf(group) : -1;
			if(index < 0 || character == null || !group.members.contains(character)) continue;

			if(!copied)
			{
				list = list.copy();
				copied = true;
			}
			list[index] = character;
		}
		return list;
	}

	// The layer something has: `zIndex` is a variable of everything on V-Slice, here only some classes have it and scripts keep it on the side for the rest
	static function getLayer(object:FlxBasic):Null<Float>
	{
		var value:Dynamic = null;
		#if HSCRIPT_ALLOWED
		value = HxcRuntime.getValue(object, 'zIndex');
		#else
		try
		{
			value = Reflect.getProperty(object, 'zIndex');
		}
		catch(e:Dynamic) {}
		#end
		return Std.isOfType(value, Float) ? value : null;
	}

	// The characters and the sprites of the stage file, with the layers the file gives them
	function loadLayers():Void
	{
		layers = [];
		if(game == null) return;

		var gfLayer:Float = 100;
		var dadLayer:Float = 200;
		var bfLayer:Float = 300;

		var data:Dynamic = null;
		try
		{
			var file:Dynamic = stageFile();
			data = (file != null && file.vslice != null) ? file.vslice.layers : null;
		}
		catch(e:Dynamic) {}

		if(data != null)
		{
			if(data.gf != null) gfLayer = data.gf;
			if(data.dad != null) dadLayer = data.dad;
			if(data.boyfriend != null) bfLayer = data.boyfriend;

			if(data.props != null)
			{
				for (name in Reflect.fields(data.props))
				{
					var prop:Dynamic = getNamedProp(name);
					if(!Std.isOfType(prop, FlxBasic)) continue;

					var layer:Float = Reflect.field(data.props, name);
					layers.push({object: prop, zIndex: layer});

					// Scripts read it from the prop itself, to put their own things right behind or in front of it
					// (`thing.zIndex = getNamedProp('santa').zIndex - 1`): without it that's the layer -1, behind the whole stage
					#if HSCRIPT_ALLOWED
					if(HxcRuntime.getValue(prop, 'zIndex') == null || HxcRuntime.getValue(prop, 'zIndex') == 0)
					{
						if(HxcRuntime.hasNativeField(prop, 'zIndex')) Reflect.setProperty(prop, 'zIndex', Std.int(layer));
						else HxcRuntime.setExtra(prop, 'zIndex', layer);
					}
					#end
				}
			}
		}

		if(game.gfGroup != null) layers.push({object: game.gfGroup, zIndex: gfLayer});
		if(game.dadGroup != null) layers.push({object: game.dadGroup, zIndex: dadLayer});
		if(game.boyfriendGroup != null) layers.push({object: game.boyfriendGroup, zIndex: bfLayer});

		characterLayers.set('gf', gfLayer);
		characterLayers.set('dad', dadLayer);
		characterLayers.set('bf', bfLayer);

		// The characters have their layer from here on: stage scripts sort everything before the stage is told about its characters,
		// and they'd all be on the layer 0 for it, behind the whole stage
		var names:Array<String> = ['gf', 'dad', 'bf'];
		for (index => character in [game.gf, game.dad, game.boyfriend])
			if(character != null && character.zIndex == 0) character.zIndex = Std.int(characterLayers.get(names[index]));
	}

	/**
	 * Adds something to the stage. Things with a `zIndex` go behind what has a bigger one, like on V-Slice, the rest go in front of everything.
	 */
	/**
	 * If something was put on the stage by a script (`add()`): it's under all of the HUD, whatever its layer (see hudStart()).
	 */
	public function owns(object:FlxBasic):Bool
		return object != null && addedToStage.exists(object);
	var addedToStage:haxe.ds.ObjectMap<FlxBasic, Bool> = new haxe.ds.ObjectMap();

	// What was added since everything was last sorted: on V-Slice it's at the end of the stage until then, which puts it in front
	// of what's on the same layer (Vs Impostor's pets, on the layer of the player)
	var addedSinceSort:Array<FlxBasic> = [];

	public function add(object:FlxBasic):FlxBasic
	{
		if(game == null || object == null) return object;
		addedToStage.set(object, true);
		giveCameras(object);
		if(songTypeOf(object) != null)
		{
			backIntoGroup(object);
			return object;
		}
		if(!game.members.contains(object) && !addedSinceSort.contains(object)) addedSinceSort.push(object);

		var layer:Null<Float> = getLayer(object);
		var hud:Int = hudStart();
		// Once the stage has its characters it was put in order once, like on V-Slice: from then on what's added goes in front of the stage,
		// like on V-Slice's group, and it's put in the order of its layer when something asks for it (`refresh()`). Scripts give it its
		// layer after adding it: a character a stage script added at the countdown was put by its layer then (none yet, behind everything),
		// and stayed behind the Girlfriend it's in front of on V-Slice
		if(layer == null || charactersSetUp) return (hud > -1) ? game.insert(hud, object) : game.add(object);

		if(layers == null) loadLayers();

		// right behind the first thing that's on a layer above it
		var position:Int = -1;
		for (entry in layers)
		{
			if(entry.zIndex <= layer) continue;

			var index:Int = game.members.indexOf(entry.object);
			if(index > -1 && (position < 0 || index < position)) position = index;
		}
		// (an object added twice is on the list once: twice, sorting the layers took the place of something else, Vs Impostor's stage
		// changer adds its pet twice and the opponent went off the screen)
		var listed:Bool = false;
		for (entry in layers)
			if(entry.object == object)
			{
				entry.zIndex = layer;
				listed = true;
				break;
			}
		if(!listed) layers.push({object: object, zIndex: layer});
		if(game.members.contains(object)) return object;

		if(hud > -1 && (position < 0 || position > hud)) position = hud;
		if(position > -1) game.insert(position, object);
		else game.add(object);
		return object;
	}

	/*
	 * Where the song's HUD starts on the screen's list (the ratings, the health bar, the notes). V-Slice's stage is one group under all
	 * of it: what's added to the stage is never drawn over the notes, whatever its layer, even on the HUD's camera. It went after
	 * them here (QT Rewired's cutscene videos at the end of Obliterated Erect covered the notes, which are on top on V-Slice).
	 */
	function hudStart():Int
	{
		var first:Int = -1;
		for (part in [game.comboGroup, game.uiGroup, game.noteGroup])
		{
			var index:Int = (part != null) ? game.members.indexOf(part) : -1;
			if(index > -1 && (first < 0 || index < first)) first = index;
		}
		return first;
	}

	public function remove(object:FlxBasic, splice:Bool = false):FlxBasic
	{
		if(object == null) return null;
		addedToStage.remove(object);
		// one of the song's characters: out of its group, which stays where it is for whoever comes next (see `addCharacter()`)
		if(songTypeOf(object) != null && inItsGroup(object))
		{
			takeOut(groupOf(songTypeOf(object)), cast object);
			return object;
		}

		addedSinceSort.remove(object);
		if(layers != null)
			for (entry in layers)
				if(entry.object == object)
				{
					layers.remove(entry);
					break;
				}
		return (game != null) ? game.remove(object, splice) : object;
	}

	public function insert(position:Int, object:FlxBasic):FlxBasic
	{
		if(game == null || object == null) return object;
		addedToStage.set(object, true);
		giveCameras(object);
		if(songTypeOf(object) != null)
		{
			backIntoGroup(object);
			return object;
		}
		return game.insert(gamePosition(position), object);
	}

	// Where a place of `members` (which only has what's on the stage, scripts find their places in it) is in PlayState's own list:
	// right where the thing at that place is, after the last one for a place past the end
	function gamePosition(position:Int):Int
	{
		var list:Array<FlxBasic> = members;
		if(list.length < 1) return game.members.length;
		if(position < 0) position = 0;

		var after:Bool = position >= list.length;
		var index:Int = game.members.indexOf(gameObjectOf(list[after ? list.length - 1 : position]));
		if(index < 0) return game.members.length;
		return after ? index + 1 : index;
	}

	// What's in PlayState's list for something of `members`: a song's character is there as its group
	function gameObjectOf(member:FlxBasic):FlxBasic
	{
		var type:String = songTypeOf(member);
		return (type != null && inItsGroup(member)) ? groupOf(type) : member;
	}

	// The layer something is on right now: scripts change it and ask for everything to be sorted again
	function currentLayer(object:FlxBasic, known:Float):Float
	{
		// the characters are inside of a group each, which is what's on the stage
		for (group in [game.gfGroup, game.dadGroup, game.boyfriendGroup])
		{
			if(group != object || group == null) continue;

			for (member in group.members)
			{
				// (0 is a character nothing gave a layer to yet)
				var character:objects.Character = Std.downcast(member, objects.Character);
				if(character != null && character.visible && character.zIndex != 0) return character.zIndex;
			}
			// (no one's shown: the song's own, that a script can move to another layer while it's hidden and show after. A webcam that
			// comes in front of the player stayed behind them)
			for (character in [game.gf, game.dad, game.boyfriend])
				if(character != null && character.zIndex != 0 && group.members.contains(character)) return character.zIndex;
			return known;
		}

		var layer:Null<Float> = getLayer(object);
		return (layer != null) ? layer : known;
	}

	/**
	 * Sorts what's on the stage by layer again, for the scripts that change the `zIndex` of something that's already on it.
	 * Only what has a layer moves, and only to the places things with a layer take: the rest stays where it was put.
	 */
	public function refresh():Void
	{
		if(game == null) return;
		if(layers == null) loadLayers();

		// things that were given a layer after being added. Only the stage's own, like V-Slice's, which sorts its group: what a script
		// put on the song's screen itself (a mod's hold covers over the notes) stays where it put it, it was taken under the notes.
		// One with no layer is on 0, where V-Slice has everything to start with (a group, which has no `zIndex` here: the houses a
		// stage script put behind its characters were in front of them)
		for (member in game.members)
		{
			if(member == null || !owns(member)) continue;

			var known:Bool = false;
			for (entry in layers)
				if(entry.object == member)
				{
					known = true;
					break;
				}
			if(!known)
			{
				var layer:Null<Float> = getLayer(member);
				layers.push({object: member, zIndex: (layer != null) ? layer : 0});
			}
		}

		var added:Array<FlxBasic> = addedSinceSort;
		addedSinceSort = [];

		var sorted:Array<{object:FlxBasic, zIndex:Float, index:Int, order:Int}> = [];
		var seen:Array<FlxBasic> = [];
		for (entry in layers)
		{
			var index:Int = game.members.indexOf(entry.object);
			if(index < 0 || seen.contains(entry.object)) continue; //(each one once: twice, it took two places and pushed something out)
			seen.push(entry.object);

			entry.zIndex = currentLayer(entry.object, entry.zIndex);
			var addedAt:Int = added.indexOf(entry.object);
			sorted.push({object: entry.object, zIndex: entry.zIndex, index: index, order: (addedAt > -1) ? game.members.length + addedAt : index});
		}
		if(sorted.length < 2) return;

		// (what's under the HUD and what's over it are sorted apart: the stage is under all of the HUD on V-Slice, see hudStart())
		var hud:Int = hudStart();
		for (part in [[for (entry in sorted) if(hud < 0 || entry.index < hud) entry], [for (entry in sorted) if(hud > -1 && entry.index >= hud) entry]])
		{
			if(part.length < 2) continue;
			var places:Array<Int> = [for (entry in part) entry.index];
			places.sort((a, b) -> a - b);

			// (the ones on the same layer keep the order they had, what was just added last)
			part.sort(function(a, b)
			{
				if(a.zIndex != b.zIndex) return (a.zIndex < b.zIndex) ? -1 : 1;
				return a.order - b.order;
			});

			for (i => entry in part)
				game.members[places[i]] = entry.object;
		}
	}

	/**
	 * Adds something to the stage under a name, for `getNamedProp()` to find it.
	 */
	public function addProp(prop:FlxBasic, ?name:String):Void
	{
		if(prop == null || announcingProps) return;

		if(name != null && game != null)
		{
			game.variables.set(name, prop);
			claimName(prop);
			#if HSCRIPT_ALLOWED
			HxcRuntime.setExtra(prop, 'name', name);
			#end
		}
		add(prop);
	}

	// (the ones that dance are told about the beat by the engine when they come from the stage's file, a script's own does it itself)
	public function addBopper(bopper:FlxBasic, ?name:String):Void
	{
		addProp(bopper, name);
	}

	/**
	 * Gives a shader to everything the stage has: its sprites and the characters.
	 */
	public function setShader(shader:Dynamic):Void
	{
		if(game == null) return;

		for (member in game.members)
		{
			var sprite:FlxSprite = Std.downcast(member, FlxSprite);
			if(sprite != null && sprite.alive && sprite.cameras.contains(game.camGame) && !Std.isOfType(sprite, flixel.group.FlxSpriteGroup)) sprite.shader = shader;
		}
		for (character in [getBoyfriend(), getDad(), getGirlfriend()])
			if(character != null) character.shader = shader;
	}

	public var camZoom(get, never):Float;
	function get_camZoom():Float return (game != null) ? game.defaultCamZoom : 1;

	/**
	 * Puts the characters back where the stage has them.
	 */
	public function resetStage():Void
	{
		for (character in [getBoyfriend(), getDad(), getGirlfriend()])
			if(character != null)
			{
				character.resetCharacter(false);
				character.resetStageCameraFocus();
			}
	}

	/**
	 * Stops the animations of everything on the stage, the characters too, like V-Slice's (mods do it around their cutscenes).
	 */
	public function pause():Void forEachAnimated(true);

	public function resume():Void forEachAnimated(false);

	function forEachAnimated(stop:Bool):Void
	{
		if(layers == null) return;

		var pending:Array<FlxBasic> = [for (entry in layers) entry.object];
		while(pending.length > 0)
		{
			var object:FlxBasic = pending.shift();
			if(object == null || !object.alive) continue;

			if(Std.isOfType(object, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
				for (member in (cast object:flixel.group.FlxSpriteGroup).members) pending.push(member);
			else if(Std.isOfType(object, flixel.group.FlxGroup.FlxTypedGroup))
				for (member in (cast object:flixel.group.FlxGroup).members) pending.push(member);
			else if(Std.isOfType(object, FlxSprite))
			{
				var sprite:FlxSprite = cast object;
				if(sprite.animation == null) continue;
				if(stop) sprite.animation.pause();
				else sprite.animation.resume();
			}
		}
	}

	// On V-Slice the stage is a group of sprites, killed when the song is left: scripts replace these to clean up after themselves
	/**
	 * Takes the stage's sprites off (a script changing the stage): they're gone for good, a stage is built again if it comes back.
	 */
	public function kill():Void
	{
		alive = false;
		if(game == null) return;

		for (prop in stageProps())
		{
			if(prop == null) continue;
			prop.kill();
			game.remove(prop, true);
		}
		if(builtProps != null) builtProps = [];

		// what scripts put on it (`add()`), inside of V-Slice's stage too: a stage changer's pet and copies of the characters stayed on
		// the screen over the next stage, which gets its own
		for (object in [for (added in addedToStage.keys()) added])
		{
			if(object == null || songTypeOf(object) != null) continue;
			if(Std.isOfType(object, Character) && keepingCharacters) continue;
			object.kill();
			game.remove(object, true);
		}
		addedToStage.clear();

		// and its characters, which are inside of V-Slice's stage: killed with it, not destroyed (mods keep them to bring back with
		// `revive()`). The new stage's `addCharacter()` gives their places to the next ones. Not when the engine changes the stage
		// itself (the chart's "Change Stage"), which hands these same characters to the new one
		if(!keepingCharacters)
		{
			for (character in [getBoyfriend(), getDad(), getGirlfriend()].concat(addedCharacters))
				if(character != null && character.exists) character.kill();
		}
	}

	@:allow(backend.VSliceScripts)
	static var keepingCharacters:Bool = false;

	public function revive():Void alive = true;
	public function draw():Void {}

	public function toString():String
	{
		return 'Stage($id)';
	}
}

class ScriptedStage extends Stage {}

/**
 * The stage's `characters` (V-Slice's map of them): a map like any other, which also tells the stage when a script puts a character in
 * the place of the song's player, opponent or girlfriend.
 */
@:access(funkin.play.stage.Stage)
class StageCharacters implements haxe.Constraints.IMap<String, Character>
{
	var stage:Stage;
	var map:haxe.ds.StringMap<Character> = new haxe.ds.StringMap();

	public function new(stage:Stage) this.stage = stage;

	public function get(k:String):Null<Character> return map.get(k);
	public function set(k:String, v:Character):Void
	{
		map.set(k, v);
		stage.characterSetByScript(k, v);
	}
	public function exists(k:String):Bool return map.exists(k);
	public function remove(k:String):Bool return map.remove(k);
	public function keys():Iterator<String> return map.keys();
	public function iterator():Iterator<Character> return map.iterator();
	public function keyValueIterator():KeyValueIterator<String, Character> return map.keyValueIterator();
	public function copy():haxe.Constraints.IMap<String, Character> return map.copy();
	public function toString():String return map.toString();
	public function clear():Void map.clear();
}

/**
 * The sprites of a stage, for scripts: `for (sprite in stage.group)`, `length`, `members` and `remove()`.
 */
/**
 * The stage's sprites by their name, as a map for scripts (see `Stage.namedProps`).
 */
@:keep
class NamedProps
{
	var stage:Stage;

	public function new(stage:Stage) this.stage = stage;

	public function exists(name:String):Bool return stage.getNamedProp(name) != null;
	public function get(name:String):Dynamic return stage.getNamedProp(name);

	public function set(name:String, prop:Dynamic):Void
	{
		@:privateAccess
		if(stage.game != null)
		{
			stage.game.variables.set(name, prop);
			stage.claimName(prop);
		}
	}

	public function remove(name:String):Bool
	{
		@:privateAccess
		return exists(name) && stage.game.variables.remove(name);
	}

	public function keys():Iterator<String>
	{
		@:privateAccess
		var names:Array<String> = stage.propNames().copy();
		@:privateAccess
		if(stage.game != null)
			for (name => value in stage.game.variables)
				if(Std.isOfType(value, flixel.FlxBasic) && !names.contains(name)) names.push(name);
		return names.iterator();
	}

	public function iterator():Iterator<Dynamic>
	{
		return [for (name in keys()) if(get(name) != null) get(name)].iterator();
	}

	public function keyValueIterator():KeyValueIterator<String, Dynamic>
	{
		return [for (name in keys()) if(get(name) != null) {key: name, value: get(name)}].iterator();
	}
}

@:keep
class StagePropList
{
	final stage:Stage;
	public var members:Array<FlxBasic>;
	public var length(get, never):Int;
	function get_length():Int return members.length;

	public function new(members:Array<FlxBasic>, stage:Stage)
	{
		this.members = members;
		this.stage = stage;
	}

	public function iterator():Iterator<FlxBasic> return members.copy().iterator();

	public function forEach(func:FlxBasic->Void, recurse:Bool = false):Void
	{
		for (member in members.copy())
			if(member != null)
				func(member);
	}

	public function remove(object:FlxBasic, splice:Bool = false):FlxBasic
	{
		if(members.remove(object)) stage.remove(object, splice);
		return object;
	}
}
