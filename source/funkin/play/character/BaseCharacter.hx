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
	 * If the character was told to sing the note that's being hit.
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

	public function attachTo(target:Dynamic):Void
	{
		character = Std.downcast(target, Character);
	}

	/**
	 * Called when the character is put on the stage.
	 */
	public function onAdd(event:ScriptEvent):Void {}

	override public function onNoteHit(event:HitNoteScriptEvent):Void
	{
		sang = true;

		// Another script telling the character about a hit (VS Vamp's own scoring calls the player's hits off and has Boyfriend sing them
		// with `getPlayer().onNoteHit(event)`): it sings it now, like V-Slice's characters always do here. When it's the engine telling
		// it, PlayState has it sing after, see `VSliceScripts.letToSing()`
		#if HSCRIPT_ALLOWED
		if(character == null || backend.VSliceScripts.isBeingTold(character)) return;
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
	@:keep public static final MIXIN_OWN:Array<String> = ['animOffsets'];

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

class SparrowCharacter extends BaseCharacter {}
class MultiSparrowCharacter extends BaseCharacter {}
class PackerCharacter extends BaseCharacter {}
class AnimateAtlasCharacter extends BaseCharacter {}
class MultiAnimateAtlasCharacter extends BaseCharacter {}

/**
 * On V-Slice this is a script of the base game (Pico as the player, with his own game over) that mods extend for their own Picos.
 * Here it's a regular character, the game over stays being the engine's.
 */
class PicoPlayerBaseCharacter extends MultiAnimateAtlasCharacter {}

/**
 * Which place a character takes on a song.
 */
class CharacterType
{
	public static var BF:String = 'bf';
	public static var DAD:String = 'dad';
	public static var GF:String = 'gf';
	public static var OTHER:String = 'other';
}
