package funkin.play.character;

import funkin.modding.events.ScriptEvent;
import objects.Character;

#if HSCRIPT_ALLOWED
import hxc.HxcRuntime.IHxcMixin;
#end

/**
 * What V-Slice character scripts extend. Characters here are Psych's own `objects.Character`:
 * a script whose id is the one of a character on the song gets attached to it, so inside of the script `this` is the Psych character
 * (which knows the names V-Slice gives to the most common things, like `playAnimation()`).
 *
 * An object of this class goes along with each of those scripts, with what V-Slice's characters have and Psych's don't:
 * it's where `super.onNoteHit(event)` and the like end up at.
 */
class BaseCharacter extends funkin.modding.ScriptedBase #if HSCRIPT_ALLOWED implements IHxcMixin #end
{
	public var characterId(default, null):String;

	/**
	 * The Psych character the script is attached to, null on the objects that are only made to read the script's id.
	 */
	public var character(default, null):Character = null;

	/**
	 * If the character was let to sing the note that's being hit.
	 * V-Slice's characters do it on their `onNoteHit()`, which scripts skip (by not calling `super.onNoteHit(event)`) when they want something else.
	 */
	public var sang:Bool = false;

	// The same for the note that's being missed
	public var missed:Bool = false;

	/**
	 * Animations (by how their names start) that can be played over one that asked not to be interrupted, scripts add theirs when they're made.
	 * The ones of the character the script is attached to are what counts, these are passed on to it.
	 */
	public var ignoreExclusionPref:Array<String> = ['sing'];

	public function new(id:String, ?renderType:Dynamic)
	{
		characterId = id;
	}

	// (V-Slice's is a getter, which compiled scripts call)
	@:keep public function get_characterId():String return characterId;

	// What a V-Slice character is, for the compiled scripts (.cppia) that extend these classes: their `this` is this object, which
	// passes it on to the character. Script files don't go through these: their `this` is the character itself, and what they call on
	// `super` is the character's first. What a compiled `super.dance()` reaches is the character's own (`VSliceScripts.runOwn()`), the
	// one the engine plays when the script doesn't have its own
	public var characterType(get, never):CharacterType;
	function get_characterType():CharacterType
		return CharacterTypeName.of((character != null) ? character.characterType : null);

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'playAnimation', () -> character.playAnimation(name, restart, ignoreOther, reversed));
	}

	// (`dir` is V-Slice's NoteDirection, a number: a compiled class that replaces this function reads its arguments laid out
	// like V-Slice's, and a direction kept as an object here moved the others)
	public function playSingAnimation(dir:Int, miss:Bool = false, ?suffix:String = ''):Void
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'playSingAnimation', () -> character.playSingAnimation(dir, miss, suffix));
	}

	public function dance(forceRestart:Bool = false):Void
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'dance', () -> character.dance(forceRestart));
	}

	public function getCurrentAnimation():String return (character != null) ? character.getCurrentAnimation() : '';
	public function hasAnimation(name:String):Bool return character != null && character.hasAnimation(name);
	public function isAnimationFinished():Bool return character == null || character.isAnimationFinished();
	public function resetCharacter(resetCamera:Bool = true):Void if(character != null) character.resetCharacter(resetCamera);
	public function updateHitbox():Void
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'updateHitbox', () -> character.updateHitbox());
	}
	public function resetCameraFocusPoint():Void if(character != null) character.resetCameraFocusPoint();
	public function initHealthIcon(isOpponent:Bool):Void if(character != null) character.initHealthIcon(isOpponent);
	public function setPosition(x:Float = 0, y:Float = 0):Void if(character != null) character.setPosition(x, y);

	public var holdTimer(get, set):Float;
	function get_holdTimer():Float return (character != null) ? character.holdTimer : 0;
	function set_holdTimer(value:Float):Float return (character != null) ? character.holdTimer = value : value;

	public var idleSuffix(get, set):String;
	function get_idleSuffix():String return (character != null) ? character.idleSuffix : '';
	function set_idleSuffix(value:String):String return (character != null) ? character.idleSuffix = value : value;

	public var canPlayOtherAnims(get, set):Bool;
	function get_canPlayOtherAnims():Bool return character == null || character.canPlayOtherAnims;
	function set_canPlayOtherAnims(value:Bool):Bool return (character != null) ? character.canPlayOtherAnims = value : value;

	public var originalPosition(get, never):flixel.math.FlxPoint;
	function get_originalPosition():flixel.math.FlxPoint return (character != null) ? character.originalPosition : null;
	public var cameraFocusPoint(get, never):flixel.math.FlxPoint;
	function get_cameraFocusPoint():flixel.math.FlxPoint return (character != null) ? character.cameraFocusPoint : null;
	public var globalOffsets(get, set):Array<Float>;
	function get_globalOffsets():Array<Float> return (character != null) ? character.globalOffsets : [0.0, 0.0];
	function set_globalOffsets(value:Array<Float>):Array<Float> return (character != null) ? character.globalOffsets = value : value;

	public var x(get, set):Float;
	function get_x():Float return (character != null) ? character.x : 0;
	function set_x(value:Float):Float
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_x', () -> character.x = value);
		return value;
	}
	public var y(get, set):Float;
	function get_y():Float return (character != null) ? character.y : 0;
	function set_y(value:Float):Float
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_y', () -> character.y = value);
		return value;
	}
	public var alpha(get, set):Float;
	function get_alpha():Float return (character != null) ? character.alpha : 1;
	function set_alpha(value:Float):Float
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_alpha', () -> character.alpha = value);
		return value;
	}
	public var visible(get, set):Bool;
	function get_visible():Bool return character != null && character.visible;
	function set_visible(value:Bool):Bool
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_visible', () -> character.visible = value);
		return value;
	}
	public var angle(get, set):Float;
	function get_angle():Float return (character != null) ? character.angle : 0;
	function set_angle(value:Float):Float
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_angle', () -> character.angle = value);
		return value;
	}
	public var color(get, set):flixel.util.FlxColor;
	function get_color():flixel.util.FlxColor return (character != null) ? character.color : flixel.util.FlxColor.WHITE;
	function set_color(value:flixel.util.FlxColor):flixel.util.FlxColor
	{
		if(character != null) backend.VSliceScripts.runOwn(character, 'set_color', () -> character.color = value);
		return value;
	}
	public var flipX(get, set):Bool;
	function get_flipX():Bool return character != null && character.flipX;
	function set_flipX(value:Bool):Bool return (character != null) ? character.flipX = value : value;
	public var flipY(get, set):Bool;
	function get_flipY():Bool return character != null && character.flipY;
	function set_flipY(value:Bool):Bool return (character != null) ? character.flipY = value : value;
	public var zIndex(get, set):Null<Int>;
	function get_zIndex():Null<Int> return (character != null) ? character.zIndex : 0;
	function set_zIndex(value:Null<Int>):Null<Int> return (character != null) ? character.zIndex = value : value;
	public var width(get, never):Float;
	function get_width():Float return (character != null) ? character.width : 0;
	public var height(get, never):Float;
	function get_height():Float return (character != null) ? character.height : 0;
	public var scale(get, never):flixel.math.FlxPoint;
	function get_scale():flixel.math.FlxPoint return (character != null) ? character.scale : null;
	public var scrollFactor(get, never):flixel.math.FlxPoint;
	function get_scrollFactor():flixel.math.FlxPoint return (character != null) ? character.scrollFactor : null;
	public var origin(get, never):flixel.math.FlxPoint;
	function get_origin():flixel.math.FlxPoint return (character != null) ? character.origin : null;
	public var cameras(get, set):Array<flixel.FlxCamera>;
	function get_cameras():Array<flixel.FlxCamera> return (character != null) ? character.cameras : null;
	function set_cameras(value:Array<flixel.FlxCamera>):Array<flixel.FlxCamera> return (character != null) ? character.cameras = value : value;

	public function attachTo(target:Dynamic):Void
	{
		character = Std.downcast(target, Character);
	}

	/**
	 * The V-Slice character that's this character for compiled scripts (see `CppiaScripts.scriptValue()`): its script's object when it
	 * has one (a compiled character is its own), or one made for it that passes everything on to it.
	 */
	public static function of(char:Character):BaseCharacter
	{
		if(char == null) return null;
		#if HSCRIPT_ALLOWED
		var script:hxc.HxcInstance = hxc.HxcRuntime.getInstance(char);
		if(script != null && Std.isOfType(script.mixin, BaseCharacter)) return script.mixin;
		var made:BaseCharacter = hxc.HxcRuntime.getExtra(char, STAND_IN);
		if(made == null || made.character != char)
		{
			made = new BaseCharacter(char.curCharacter);
			made.character = char;
			hxc.HxcRuntime.setExtra(char, STAND_IN, made);
		}
		return made;
		#else
		var made:BaseCharacter = new BaseCharacter(char.curCharacter);
		made.character = char;
		return made;
		#end
	}
	static inline final STAND_IN:String = ' vslice character';

	/**
	 * Called when the character is put on the stage.
	 */
	public function onAdd(event:ScriptEvent):Void {}

	override public function onNoteHit(event:HitNoteScriptEvent):Void
	{
		sang = true;

		// Another script telling the character about a hit (VS Vamp's own scoring calls the player's hits off and has Boyfriend sing them
		// with `getPlayer().onNoteHit(event)`): it sings it, like V-Slice's characters always do here. When it's the engine telling
		// it, PlayState has to know, see `VSliceScripts.singNow()`
		#if HSCRIPT_ALLOWED
		if(character == null) return;
		if(backend.VSliceScripts.isBeingTold(character))
		{
			backend.VSliceScripts.singNow(character, event);
			return;
		}
		#end
		singHit(character, event);
	}

	/**
	 * What V-Slice's characters do on `onNoteHit()`: the one on the note's side sings it (with its note kind's suffix). For the
	 * characters scripts tell about a hit themselves, with a script of their own or not (see `objects.Character.onNoteHit()`).
	 */
	public static function singHit(character:Character, event:HitNoteScriptEvent):Void
	{
		if(character == null || event == null || event.eventCanceled || event.note == null) return;

		var data = event.note.noteData;
		var player:Bool = data.getMustHitNote();
		if((player && character.characterType == 'bf') || (!player && character.characterType == 'dad'))
		{
			#if HSCRIPT_ALLOWED
			var kind = (data.kind != null && data.kind.length > 0) ? backend.VSliceScripts.getNoteKind(data.kind) : null;
			if(kind != null && kind.noanim) return;
			character.playSingAnimation(data.getDirection(), false, (kind != null) ? kind.suffix : '');
			#else
			character.playSingAnimation(data.getDirection(), false);
			#end
			character.holdTimer = 0;
		}
	}

	override public function onNoteMiss(event:NoteScriptEvent):Void
	{
		missed = true;
		#if HSCRIPT_ALLOWED
		if(character != null && backend.VSliceScripts.isBeingTold(character)) backend.VSliceScripts.singNow(character, event, true);
		#end
	}

	/**
	 * Sings a note of the chart (0.9): the character on the note's side, with its note kind's suffix, like on a hit.
	 */
	public function playNoteSingAnimation(noteData:funkin.data.song.SongData.SongNoteData, ?judgement:String, comboCount:Int = 0):Void
	{
		if(character == null || noteData == null) return;
		var player:Bool = noteData.getMustHitNote();
		if(!((player && character.characterType == 'bf') || (!player && character.characterType == 'dad'))) return;
		#if HSCRIPT_ALLOWED
		var kind = (noteData.kind != null && noteData.kind.length > 0) ? backend.VSliceScripts.getNoteKind(noteData.kind) : null;
		if(kind != null && kind.noanim) return;
		character.playSingAnimation(noteData.getDirection(), false, (kind != null) ? kind.suffix : '');
		#else
		character.playSingAnimation(noteData.getDirection(), false);
		#end
		character.holdTimer = 0;
	}

	/**
	 * The picture Discord shows for the character (0.9): its file's "discordRPCImage", or its health icon's.
	 */
	public function getDiscordRPCImage():String
	{
		return (character != null) ? 'icon-' + character.healthIcon : 'icon-face';
	}

	/**
	 * Called with each frame of the character's animations, for the ones that aren't texture atlases.
	 */
	public function onAnimationFrame(name:String = '', frameNumber:Int = -1, frameIndex:Int = -1):Void {}

	public function onAnimationFinished(name:String = ''):Void {}

	/**
	 * If the player is holding a note's key (V-Slice's): characters keep singing while it's held.
	 */
	@:access(states.PlayState)
	public function isHoldingNote(player:Int = 1):Bool
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null || player != 1 || game.keysArray == null) return false;
		for (key in game.keysArray)
			if(game.controls.pressed(key)) return true;
		return false;
	}

	/**
	 * If the player just pressed a note's key (V-Slice's).
	 */
	@:access(states.PlayState)
	public function justPressedNote(player:Int = 1):Bool
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null || player != 1 || game.keysArray == null) return false;
		for (key in game.keysArray)
			if(game.controls.justPressed(key)) return true;
		return false;
	}

	// What the character's file says (V-Slice's `_data`), as scripts read it
	function data():Dynamic
	{
		#if HSCRIPT_ALLOWED
		if(character != null) return hxc.HxcRuntime.readMember(character, '_data');
		#end
		return null;
	}

	/**
	 * What a texture atlas character's file says about its atlas ("atlasSettings": `swfMode`, `cacheOnLoad`...), V-Slice's.
	 */
	public function getAtlasSettings():Dynamic
	{
		var settings:Dynamic = (data() != null) ? data().atlasSettings : null;
		return (settings != null) ? settings : {};
	}

	/**
	 * The elements a symbol of a texture atlas character has on its first frame (V-Slice 0.8's, from flixel-animate): scripts hide them
	 * or move them (`visible`, `matrix`). A mod's stage puts its own speaker on GF's this way. Empty for a character that isn't one.
	 */
	public function getSymbolElements(symbol:String):Array<flxanimate.animate.FlxElement>
	{
		var elements:Array<flxanimate.animate.FlxElement> = [];
		var atlas:flxanimate.FlxAnimate = (character != null && character.isAnimateAtlas) ? character.atlas : null;
		if(atlas == null || atlas.anim == null || atlas.anim.symbolDictionary == null) return elements;

		var item:flxanimate.animate.FlxSymbol = atlas.anim.symbolDictionary.get(symbol);
		if(item == null) throw 'Symbol not found in atlas: $symbol';
		for (layer in item.timeline.getList())
		{
			var frame:flxanimate.animate.FlxKeyFrame = (layer != null) ? layer.get(0) : null;
			if(frame != null) for (element in frame.getList()) if(element != null) elements.push(element);
		}
		return elements;
	}

	/**
	 * Draws another image in the place of a texture atlas character's symbol (V-Slice 0.8's): the image takes the place of each
	 * picture the symbol has, and with `adjustScale` it's made the size the picture was. Without an image, nothing is drawn there.
	 */
	public function replaceSymbolGraphic(symbol:String, ?graphic:flixel.system.FlxAssets.FlxGraphicAsset, ?adjustScale:Bool = true):Void
	{
		var atlas:flxanimate.FlxAnimate = (character != null && character.isAnimateAtlas) ? character.atlas : null;
		if(atlas == null || atlas.frames == null) return;

		var image:flixel.graphics.FlxGraphic = (graphic != null) ? FlxG.bitmap.add(graphic) : null;
		var name:String = (image != null) ? 'vortex replaced: ' + image.key : 'vortex replaced: nothing';
		var frame:flixel.graphics.frames.FlxFrame = atlas.frames.getByName(name);
		if(frame == null && image != null)
		{
			frame = image.imageFrame.frame.copyTo(new flixel.graphics.frames.FlxFrame(image));
			frame.name = name;
			atlas.frames.pushFrame(frame);
		}
		for (element in getSymbolElements(symbol))
		{
			if(element.bitmap == null) continue; //(only the pictures, like V-Slice's atlas instances)
			var before:flixel.graphics.frames.FlxFrame = atlas.frames.getByName(element.bitmap);
			if(adjustScale && before != null && frame != null && frame.sourceSize.x > 0 && frame.sourceSize.y > 0)
			{
				var scaleX:Float = before.sourceSize.x / frame.sourceSize.x;
				var scaleY:Float = before.sourceSize.y / frame.sourceSize.y;
				element.matrix.a *= scaleX;
				element.matrix.b *= scaleX;
				element.matrix.c *= scaleY;
				element.matrix.d *= scaleY;
			}
			if(frame != null) element.bitmap = name;
			else element.visible = false;
		}
	}

	public function getDeathCameraZoom():Float
	{
		var death:Dynamic = (data() != null) ? data().death : null;
		return (death != null && death.cameraZoom != null) ? death.cameraZoom : 1.0;
	}

	public function getDeathPreTransitionDelay():Float
	{
		var death:Dynamic = (data() != null) ? data().death : null;
		return (death != null && death.preTransitionDelay != null) ? death.preTransitionDelay : 0.0;
	}

	/**
	 * Fields that are this class' to its scripts even though the engine's character has some of the same name (see `HxcInstance.mixinOwns()`).
	 */
	@:keep public static final MIXIN_OWN:Array<String> = ['animOffsets', 'offset'];

	/**
	 * The character's offset the way V-Slice has it, without the animation's (see `objects.Character.vsliceOffset`): a character that
	 * floats by moving it every frame keeps the offsets of the poses it sings.
	 */
	public var offset(get, set):flixel.math.FlxPoint;
	@:keep function get_offset():flixel.math.FlxPoint
		return (character != null) ? character.vsliceOffset : null;
	@:keep function set_offset(value:flixel.math.FlxPoint):flixel.math.FlxPoint
	{
		if(character != null && value != null) character.vsliceOffset.set(value.x, value.y);
		return value;
	}

	/**
	 * V-Slice's offsets of the animation being played, which its characters' scripts set (`animOffsets = [0, 0]`). Here the character's
	 * animations keep their own offsets (the engine's `animOffsets`, all of them by name), this is only kept for the scripts.
	 */
	public var animOffsets:Array<Float> = [0, 0];

	public var characterCameraOffsets(get, never):Array<Float>;
	function get_characterCameraOffsets():Array<Float>
	{
		var offsets:Dynamic = (data() != null) ? data().cameraOffsets : null;
		return (offsets != null) ? offsets : [0.0, 0.0];
	}

	/**
	 * The numbers of the character's animations named that way followed by one ("combo50", "drop10"...), smallest first.
	 */
	public function findCountAnimations(prefix:String):Array<Int>
	{
		var result:Array<Int> = [];
		if(character == null || character.animOffsets == null) return result;
		for (name in character.animOffsets.keys())
		{
			if(!StringTools.startsWith(name, prefix)) continue;
			var count:Null<Int> = Std.parseInt(name.substr(prefix.length));
			if(count != null && !result.contains(count)) result.push(count);
		}
		result.sort((a, b) -> a - b);
		return result;
	}

	public function playComboAnimation(comboCount:Int):Void
	{
		if(character != null && character.hasAnimation('combo$comboCount')) character.playAnim('combo$comboCount', true);
	}

	// (the highest "drop" animation the combo that was lost reaches)
	public function playComboDropAnimation(comboCount:Int):Void
	{
		var drop:String = null;
		for (count in findCountAnimations('drop'))
			if(comboCount >= count) drop = 'drop$count';
		if(drop != null && character != null) character.playAnim(drop, true);
	}

	public function getDeathCameraOffsets():Array<Float>
	{
		var death:Dynamic = (data() != null) ? data().death : null;
		return (death != null && death.cameraOffsets != null) ? death.cameraOffsets : [0.0, 0.0];
	}
	public function getDeathQuote():String return null;
}

// (V-Slice's are made with the character's id only: the compiled scripts that extend them pass that one)
class SparrowCharacter extends BaseCharacter { public function new(id:String) super(id, 'sparrow'); }
class MultiSparrowCharacter extends BaseCharacter { public function new(id:String) super(id, 'multisparrow'); }
class PackerCharacter extends BaseCharacter { public function new(id:String) super(id, 'packer'); }
class AnimateAtlasCharacter extends BaseCharacter { public function new(id:String) super(id, 'animateatlas'); }
class MultiAnimateAtlasCharacter extends BaseCharacter { public function new(id:String) super(id, 'multianimateatlas'); }

/**
 * On V-Slice this is a script of the base game (Pico as the player, with his own game over) that mods extend for their own Picos.
 * Here it's a regular character, the game over stays being the engine's.
 */
class PicoPlayerBaseCharacter extends MultiAnimateAtlasCharacter {}

/**
 * Which place a character takes on a song, V-Slice's: what compiled scripts (.cppia) get (hxcpp only makes these of an enum).
 * Script files get `CharacterTypeName`'s instead: the names the engine's characters keep it as (`objects.Character.characterType`,
 * "bf"), which is what they compare them with.
 */
enum CharacterType
{
	BF;
	DAD;
	GF;
	OTHER;
}

class CharacterTypeName
{
	public static var BF:String = 'bf';
	public static var DAD:String = 'dad';
	public static var GF:String = 'gf';
	public static var OTHER:String = 'other';

	public static function of(name:String):CharacterType
	{
		return switch(name)
		{
			case 'bf': CharacterType.BF;
			case 'dad': CharacterType.DAD;
			case 'gf': CharacterType.GF;
			default: CharacterType.OTHER;
		}
	}
}
