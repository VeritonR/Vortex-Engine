package cutscenes;

import flixel.addons.text.FlxTypeText;
import flixel.group.FlxSpriteGroup;
import haxe.Json;

enum ConversationState
{
	START;
	OPENING; //the box is showing up
	SPEAKING; //the text is being typed
	IDLE; //waiting for the player
	ENDING;
	DONE;
}

/**
 * V-Slice's dialogues: a conversation ("data/dialogue/conversations") is a list of lines, each said by a speaker
 * ("data/dialogue/speakers") inside of a box ("data/dialogue/boxes"), over a backdrop and with its own music.
 *
 * ACCEPT finishes the line being typed or goes to the next one, BACK skips the whole conversation.
 */
class VSliceConversation extends FlxSpriteGroup
{
	public var id(default, null):String;
	public var state(default, null):ConversationState = START;

	/**
	 * Called when the conversation is over, by reaching its end or by being skipped.
	 */
	public var completeCallback:Void->Void = null;

	// (0.9's: a dialogue is a cutscene there, these are told when it starts, is skipped, started over and ended)
	public var onCutsceneStarted:flixel.util.FlxSignal = new flixel.util.FlxSignal();
	public var onCutscenePaused:flixel.util.FlxSignal = new flixel.util.FlxSignal();
	public var onCutsceneResumed:flixel.util.FlxSignal = new flixel.util.FlxSignal();
	public var onCutsceneRestarted:flixel.util.FlxSignal = new flixel.util.FlxSignal();
	public var onCutsceneSkipped:flixel.util.FlxSignal = new flixel.util.FlxSignal();
	public var onCutsceneEnded:flixel.util.FlxSignal = new flixel.util.FlxSignal();

	var data:Dynamic;
	var entries:Array<Dynamic>;
	var curEntry:Int = 0;
	var curLine:Int = 0;

	var music:FlxSound = null;
	var backdrop:FlxSprite = null;
	var speaker:VSliceSpeaker = null;
	var box:VSliceDialogueBox = null;
	var outroTween:FlxTween = null;

	// What V-Slice's conversation lets its scripts see (Whitty's dialogue box plays a sound of its own for each speaker)
	public var currentSpeaker(get, never):VSliceSpeaker;
	function get_currentSpeaker():VSliceSpeaker return speaker;
	public var currentDialogueBox(get, never):VSliceDialogueBox;
	function get_currentDialogueBox():VSliceDialogueBox return box;
	public var currentDialogueEntry(get, never):Int;
	function get_currentDialogueEntry():Int return curEntry;
	public var currentDialogueLine(get, never):Int;
	function get_currentDialogueLine():Int return curLine;
	public var currentDialogueEntryCount(get, never):Int;
	function get_currentDialogueEntryCount():Int return entries.length;
	public var currentDialogueLineCount(get, never):Int;
	function get_currentDialogueLineCount():Int return lines.length;
	/** The conversation's file (`_data.dialogue[i].speaker`...). */
	public var _data(get, never):Dynamic;
	function get__data():Dynamic return data;

	// the ones that were already shown, they come back as the conversation goes from one to another
	var speakers:Map<String, VSliceSpeaker> = [];
	var boxes:Map<String, VSliceDialogueBox> = [];

	/**
	 * The file of something of a dialogue, null if it doesn't exist or can't be read.
	 */
	public static function loadData(folder:String, id:String):Dynamic
	{
		if(id == null || id.length < 1) return null;

		try
		{
			var raw:String = Paths.getTextFromFile('data/dialogue/$folder/$id.json');
			if(raw == null) return null;
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1); //UTF-8 BOM

			try
			{
				return Json.parse(raw);
			}
			catch(e:Dynamic)
			{
				return tjson.TJSON.parse(raw); //more forgiving with hand written files
			}
		}
		catch(e:Dynamic)
		{
			trace('Could not read the dialogue file "$folder/$id": $e');
		}
		return null;
	}

	/**
	 * Makes a conversation out of its file, null if there's no such conversation.
	 */
	public static function load(id:String):VSliceConversation
	{
		#if HSCRIPT_ALLOWED
		// (a conversation of a script, the one that says it's this one: like on V-Slice, it's that one, doing what it has its own
		// version of, like stopping the music when a speaker shows up)
		var scripted:VSliceConversation = backend.VSliceScripts.makeConversationScript(id);
		if(scripted != null && scripted.data != null && scripted.entries.length > 0) return scripted;
		#end

		var data:Dynamic = loadData('conversations', id);
		if(data == null || !Std.isOfType(data.dialogue, Array)) return null;
		return new VSliceConversation(id, data);
	}

	function new(id:String, data:Dynamic)
	{
		super();
		this.id = id;
		this.data = data;
		entries = (data != null && Std.isOfType(data.dialogue, Array)) ? data.dialogue : [];
		scrollFactor.set();
	}

	override public function toString():String
	{
		return 'Conversation($id)';
	}

	// A function the conversation's script has its own version of is done by it (which can still ask for this one, `super.thing()`)
	inline function byScript(name:String, ?args:Array<Dynamic>):Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.callOverride(this, name, args) #else false #end;

	// ------------------------------------------------------------------------------------------
	// Flow
	// ------------------------------------------------------------------------------------------

	var entry(get, never):Dynamic;
	function get_entry():Dynamic
		return (curEntry >= 0 && curEntry < entries.length) ? entries[curEntry] : null;

	var lines(get, never):Array<Dynamic>;
	function get_lines():Array<Dynamic>
		return (entry != null && Std.isOfType(entry.text, Array)) ? entry.text : [];

	var line(get, never):String;
	function get_line():String
		return (curLine < lines.length && lines[curLine] != null) ? Std.string(lines[curLine]) : '';

	// Tells V-Slice scripts about what the dialogue is doing or about to do, returns true if one of them said not to
	function tellScripts(type:String, cancelable:Bool):Bool
	{
		#if HSCRIPT_ALLOWED
		var event:funkin.modding.events.ScriptEvent = null;
		if(type.startsWith('CUTSCENE_')) event = new funkin.modding.events.ScriptEvent.CutsceneScriptEvent(type, this, cancelable);
		else
		{
			event = new funkin.modding.events.ScriptEvent.DialogueScriptEvent(type, this, state == SPEAKING, cancelable);
		}
		backend.VSliceScripts.dispatch(event);
		// (its own script, when it isn't the song's dialogue, which gets everything already: see VSliceScripts.dispatch())
		if(states.PlayState.instance == null || states.PlayState.instance.conversation != this) backend.VSliceScripts.tellObject(this, event);
		// (and the box's script, a box of a script being one of the dialogue's own: V-Slice tells it too)
		for (shown in boxes) backend.VSliceScripts.tellObject(shown, event);
		return event.eventCanceled;
		#else
		return false;
		#end
	}

	// The dialogue is over: scripts are told right away, before it fades out (the base game's songs start their countdown on this)
	function end():Void
	{
		if(state == ENDING || state == DONE) return;

		state = ENDING;
		tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_END, false);
	}

	public function start():Void
	{
		if(state != START) return;
		if(byScript('startConversation')) return;
		if(tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_START, true)) return;
		// (0.9's name for it: the dialogue is a cutscene there)
		if(tellScripts(funkin.modding.events.ScriptEventType.CUTSCENE_START, true)) return;
		if(onCutsceneStarted != null) onCutsceneStarted.dispatch();

		curEntry = 0;
		curLine = 0;

		if(entries.length < 1)
		{
			finish();
			return;
		}

		if(!byScript('setupMusic')) setupMusic();
		if(!byScript('setupBackdrop')) setupBackdrop();

		state = OPENING;
		showBox();
	}

	/**
	 * What the confirm key does.
	 */
	public function advance():Void
	{
		switch(state)
		{
			case START: start();
			case OPENING, SPEAKING:
				if(!tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_COMPLETE_LINE, true) && box != null) box.skip();
			case IDLE:
				if(!tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_LINE, true)) nextLine();
			case ENDING: finish();
			default:
		}
	}

	/**
	 * Ends the conversation right where it is.
	 */
	public function skip():Void
	{
		if(state == DONE || state == ENDING) return;
		if(tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_SKIP, true)) return;
		if(tellScripts(funkin.modding.events.ScriptEventType.CUTSCENE_SKIP, true)) return;
		if(onCutsceneSkipped != null) onCutsceneSkipped.dispatch();
		end();
	}

	// (V-Slice's names for these, which its pause menu uses)
	public function skipConversation():Void skip();

	/**
	 * Goes back to the first line (the pause menu's "Restart Dialogue").
	 */
	public function resetConversation():Void
	{
		if(state == DONE || state == ENDING || state == START) return;
		if(tellScripts(funkin.modding.events.ScriptEventType.CUTSCENE_RESTART, true)) return;
		if(onCutsceneRestarted != null) onCutsceneRestarted.dispatch();
		curEntry = 0;
		curLine = 0;
		state = OPENING;
		showBox();
	}

	function nextLine():Void
	{
		curLine++;
		if(curLine < lines.length)
		{
			// another line of the same speaker, typed after what's already there
			state = SPEAKING;
			if(box != null) box.appendText(line, typingSounds(), typingVolume());
			else state = IDLE;
			return;
		}

		curLine = 0;
		curEntry++;
		if(curEntry >= entries.length)
		{
			end();
			return;
		}

		state = OPENING;
		showBox();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		switch(state)
		{
			case OPENING:
				// On V-Slice this is meant to wait for the box to finish showing up, but the way it checks that never makes it wait.
				// Dialogues are made around that: boxes whose animation loops would never get to say anything
				state = SPEAKING;
				showSpeaker();
				if(box != null) box.setText(line, typingSounds(), typingVolume());
				else state = IDLE;

			case ENDING:
				if(outroTween == null && !startOutro()) return; //it's over, and gone

			default:
		}

		if(state == DONE) return;

		var controls:Controls = Controls.instance;
		if(controls.BACK && state != ENDING) skip();
		else if(controls.ACCEPT) advance();
	}

	// Returns false if the conversation ended right away
	function startOutro():Bool
	{
		var outro:Dynamic = data.outro;
		var fadeTime:Float = (outro != null && outro.type == 'fade') ? ((outro.fadeTime != null) ? outro.fadeTime : 1) : 0;
		if(fadeTime <= 0)
		{
			finish();
			return false;
		}

		if(box != null) box.stopTyping();

		// in steps, like the pixel art it usually goes with
		outroTween = FlxTween.tween(this, {alpha: 0}, fadeTime, {
			ease: function(t:Float) return Math.floor(t * 8) / 8,
			onComplete: function(_) finish()
		});
		if(music != null) FlxTween.tween(music, {volume: 0}, fadeTime);
		return true;
	}

	function finish():Void
	{
		if(state == DONE) return;
		state = DONE;

		if(outroTween != null) outroTween.cancel();
		outroTween = null;

		if(music != null)
		{
			FlxTween.cancelTweensOf(music);
			funkin.audio.FunkinSound.dispose(music); //(not destroyed directly: the game still has it on its list of sounds)
			music = null;
		}
		if(box != null) box.stopTyping();

		visible = false;
		active = false;

		// (0.9: the dialogue is over, fade and all)
		tellScripts(funkin.modding.events.ScriptEventType.CUTSCENE_END, false);
		if(onCutsceneEnded != null) onCutsceneEnded.dispatch();

		// whoever started it takes it from here, getting rid of it included
		if(completeCallback != null) completeCallback();
	}

	override function destroy():Void
	{
		if(outroTween != null) outroTween.cancel();
		outroTween = null;

		if(music != null)
		{
			FlxTween.cancelTweensOf(music);
			music.stop();
		}
		music = null;

		// the ones that aren't being shown aren't inside of the group to be destroyed with it
		for (other in speakers)
			if(other != speaker) other.destroy();
		for (other in boxes)
			if(other != box) other.destroy();
		speakers.clear();
		boxes.clear();

		for (signal in [onCutsceneStarted, onCutscenePaused, onCutsceneResumed, onCutsceneRestarted, onCutsceneSkipped, onCutsceneEnded])
			if(signal != null) signal.destroy();
		onCutsceneStarted = onCutscenePaused = onCutsceneResumed = onCutsceneRestarted = onCutsceneSkipped = onCutsceneEnded = null;

		super.destroy();
	}

	// ------------------------------------------------------------------------------------------
	// What's on the screen
	// ------------------------------------------------------------------------------------------

	function setupMusic():Void
	{
		var info:Dynamic = data.music;
		if(info == null || info.asset == null || info.asset == '') return;

		// (0.9's are the folder of the music, "gameplay/dialogue/conversations/thorns/lunchbox-scary", 0.8's a file of "music/")
		var track:funkin.assets.Paths.AssetPath = funkin.assets.Paths.music(info.asset).audio();
		var sound:openfl.media.Sound = track.exists() ? track.toSound() : findSound('music', info.asset);
		if(sound == null) return;

		var fadeTime:Float = (info.fadeTime != null) ? info.fadeTime : 0;
		var volume:Float = (info.volume != null) ? info.volume : 1; //(0.9: how loud it gets)
		music = FlxG.sound.load(sound, (fadeTime > 0) ? 0 : volume, true);
		music.play();
		if(fadeTime > 0) FlxTween.tween(music, {volume: volume}, fadeTime);
	}

	function setupBackdrop():Void
	{
		var info:Dynamic = data.backdrop;
		if(info == null || info.type != 'solid') return;

		var color:Null<FlxColor> = (info.color != null) ? backend.CoolUtil.parseColor(info.color) : null;
		if(color == null) color = 0x80000000;

		backdrop = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		backdrop.scale.set(FlxG.width, FlxG.height);
		backdrop.updateHitbox();
		backdrop.color = color.to24Bit();
		backdrop.alpha = color.alphaFloat;

		var fadeTime:Float = (info.fadeTime != null) ? info.fadeTime : 0;
		if(fadeTime > 0)
		{
			var target:Float = backdrop.alpha;
			backdrop.alpha = 0;
			FlxTween.tween(backdrop, {alpha: target}, fadeTime, {ease: function(t:Float) return Math.floor(t * 10) / 10});
		}
		layout();
	}

	// The box of the line about to be said, playing the animation the line asks for
	function showBox():Void
	{
		if(!byScript('showCurrentDialogueBox')) showCurrentDialogueBox();
		if(box != null) box.clearText();
		if(!byScript('playDialogueBoxAnimation')) playDialogueBoxAnimation();
	}

	function playDialogueBoxAnimation():Void
	{
		if(box != null && entry != null && entry.boxAnimation != null) box.playAnimation(entry.boxAnimation);
	}

	function showCurrentDialogueBox():Void
	{
		var boxId:String = (entry.box != null) ? entry.box : '';
		if(box == null || box.id != boxId)
		{
			var next:VSliceDialogueBox = boxes.get(boxId);
			if(next == null)
			{
				#if HSCRIPT_ALLOWED
				// (a box of a script, the one that says it's this box: like on V-Slice, it's that one instead of the file's own)
				next = backend.VSliceScripts.makeDialogueBoxScript(boxId);
				if(next != null)
				{
					next.build();
					backend.VSliceScripts.tellObject(next, new funkin.modding.events.ScriptEvent(funkin.modding.events.ScriptEventType.CREATE));
				}
				#end
				var boxData:Dynamic = (next == null) ? loadData('boxes', boxId) : null;
				if(next == null && boxData != null) next = new VSliceDialogueBox(boxId, boxData);
				if(next != null)
				{
					next.typingCompleteCallback = onTypingComplete;
					next.typingCallback = onTyping;
					boxes.set(boxId, next);
				}
				else trace('The dialogue box "$boxId" of the conversation "$id" does not exist');
			}

			if(box != null) box.stopTyping();
			box = next;
			layout();
		}
	}

	function showSpeaker():Void
	{
		if(!byScript('showCurrentSpeaker')) showCurrentSpeaker();
		if(!byScript('playSpeakerAnimation')) playSpeakerAnimation();
	}

	function playSpeakerAnimation():Void
	{
		if(speaker != null && entry != null && entry.speakerAnimation != null) speaker.playAnimation(entry.speakerAnimation);
	}

	function showCurrentSpeaker():Void
	{
		var speakerId:String = (entry.speaker != null) ? entry.speaker : '';
		if(speaker == null || speaker.id != speakerId)
		{
			var next:VSliceSpeaker = speakers.get(speakerId);
			if(next == null)
			{
				var speakerData:Dynamic = loadData('speakers', speakerId);
				if(speakerData != null)
				{
					next = new VSliceSpeaker(speakerId, speakerData);
					speakers.set(speakerId, next);
				}
				else trace('The speaker "$speakerId" of the conversation "$id" does not exist');
			}

			speaker = next;
			layout();
		}
	}

	function onTypingComplete():Void
	{
		if(state != SPEAKING) return;
		// (0.9: the line is typed)
		tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_TYPING_COMPLETE, false);
		if(state != SPEAKING) return;
		state = IDLE;

		// (0.9: a line that goes on by itself once it's typed, from its line `autoAdvanceFromLine` on)
		if(entry != null && entry.autoAdvance == true)
		{
			var from:Int = (entry.autoAdvanceFromLine != null) ? Std.int(entry.autoAdvanceFromLine) : 0;
			if(curLine >= from) advance();
		}
	}

	// (0.9: a letter of the line was typed)
	function onTyping():Void
	{
		if(state == SPEAKING) tellScripts(funkin.modding.events.ScriptEventType.DIALOGUE_TYPING, false);
	}

	/**
	 * How loud the sounds of the letters of this line are (0.9's `typingVolume` of a line, 0.6 when it has none).
	 */
	function typingVolume():Float
	{
		return (entry != null && entry.typingVolume != null) ? entry.typingVolume : 0.6;
	}

	/**
	 * The sounds played as this line is typed (0.9's `sounds` of a line, "gameplay/dialogue/boxes/roses/click", which is the old
	 * "pixelText", when it has none). An empty list types it in silence.
	 */
	public static final DEFAULT_TYPING_SOUND:Array<String> = ['gameplay/dialogue/boxes/roses/click'];

	function typingSounds():Array<String>
	{
		var sounds:Dynamic = (entry != null) ? entry.sounds : null;
		if(!Std.isOfType(sounds, Array)) return DEFAULT_TYPING_SOUND.copy();
		return [for (sound in (sounds:Array<Dynamic>)) if(sound != null) Std.string(sound)];
	}

	// Puts what's being shown on the group in its order: backdrop, speaker and box
	function layout():Void
	{
		for (member in members.copy())
			if(member != null) remove(member, true);

		if(backdrop != null) add(backdrop);
		if(speaker != null && speaker.usable) add(speaker);
		if(box != null) add(box);
	}

	// A sound of the mod or of the game, the ones of the base game's weeks are only found by themselves during those weeks
	@:allow(cutscenes.VSliceDialogueBox)
	static function findSound(folder:String, key:String):openfl.media.Sound
	{
		var colon:Int = key.indexOf(':');
		if(colon > -1) key = key.substr(colon + 1);

		var file:String = '$folder/$key.${Paths.SOUND_EXT}';
		if(Paths.fileExists(file, SOUND)) return Paths.returnSound('$folder/$key');

		#if sys
		if(sys.FileSystem.exists('assets') && sys.FileSystem.isDirectory('assets'))
			for (level in sys.FileSystem.readDirectory('assets'))
				if(sys.FileSystem.exists('assets/$level/$file'))
					return Paths.returnSound('$folder/$key', level, false);
		#end

		trace('The sound "$folder/$key" of a dialogue was not found');
		return null;
	}
}

/**
 * The box a line of dialogue is typed in: an animated sprite and the text over it.
 */
class VSliceDialogueBox extends FlxSpriteGroup
{
	public var id(default, null):String;
	public var typingCompleteCallback:Void->Void = null;

	/**
	 * Told for each letter typed (0.9's `typingCallback`).
	 */
	public var typingCallback:Void->Void = null;
	var typedLength:Int = 0;

	var data:Dynamic;
	var boxSprite:FlxSprite = null;
	var textDisplay:FlxTypeText;
	var animOffsetMap:Map<String, Array<Float>> = [];
	var baseX:Float = 0;
	var baseY:Float = 0;

	/**
	 * The box's file, as V-Slice's scripts know it (`_data.text.width`...).
	 */
	public var _data(get, never):Dynamic;
	function get__data():Dynamic return data;

	/**
	 * V-Slice's names for where the box is: its file's offsets, and the ones of the animation being played.
	 */
	public var globalOffsets(get, never):Array<Float>;
	function get_globalOffsets():Array<Float> return (data != null) ? pair(data.offsets) : [0, 0];
	public var animOffsets(get, never):Array<Float>;
	function get_animOffsets():Array<Float>
	{
		var current:String = getCurrentAnimation();
		var offsets:Array<Float> = (current != null) ? animOffsetMap.get(current) : null;
		return (offsets != null) ? [offsets[0], offsets[1]] : [0, 0];
	}

	public function new(id:String, data:Dynamic, build:Bool = true)
	{
		super();
		this.id = id;
		this.data = data;
		scrollFactor.set();
		if(build) this.build();
	}

	/**
	 * Makes the box out of its file: its picture and its text. A box made by a script is made when it's first shown, its script's
	 * own `loadSpritesheet()` and `loadText()` doing their part when it has them.
	 */
	public function build():Void
	{
		if(data == null) return;

		// Everything is placed from the middle of the screen, like on V-Slice
		var offsets:Array<Float> = pair(data.offsets);
		baseX = FlxG.width / 2 + offsets[0];
		baseY = FlxG.height / 2 + offsets[1];
		setPosition(baseX, baseY);

		if(!byScript('loadSpritesheet')) loadBox();
		if(!byScript('loadText')) loadText();
	}

	// A function the box's script has its own version of is done by it (which can still ask for this one, `super.thing()`)
	inline function byScript(name:String, ?args:Array<Dynamic>):Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.callOverride(this, name, args) #else false #end;

	override function update(elapsed:Float):Void
	{
		// (the sounds of the text, given by a script: anything that isn't a sound would close the game when the next letter is typed)
		if(textDisplay != null && textDisplay.sounds != null)
		{
			var sounds:Array<Dynamic> = textDisplay.sounds;
			if(Lambda.exists(sounds, (sound) -> !Std.isOfType(sound, flixel.sound.FlxSound)))
			{
				var kept:Array<flixel.sound.FlxSound> = [for (sound in sounds) if(Std.isOfType(sound, flixel.sound.FlxSound)) sound];
				textDisplay.sounds = (kept.length > 0) ? kept : null;
			}
		}
		super.update(elapsed);
		// (each letter typed, for 0.9's DIALOGUE_TYPING)
		if(typingCallback != null && textDisplay != null)
		{
			var typed:Int = textDisplay.text.length;
			if(typed > typedLength) typingCallback();
			typedLength = typed;
		}
		// (a box of a script is told about every frame, like on V-Slice)
		#if HSCRIPT_ALLOWED
		if(hxc.HxcRuntime.getInstance(this) != null) backend.VSliceScripts.tellObject(this, new funkin.modding.events.ScriptEvent.UpdateScriptEvent(elapsed));
		#end
	}

	// (V-Slice's name for loadBox(), which scripts call as `super.loadSpritesheet()`)
	function loadSpritesheet():Void loadBox();

	@:allow(cutscenes.VSliceSpeaker)
	static function pair(value:Dynamic):Array<Float>
	{
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		return [(list.length > 0 && list[0] != null) ? list[0] : 0, (list.length > 1 && list[1] != null) ? list[1] : 0];
	}

	// "shared:dialogue/thing" -> "dialogue/thing"
	@:allow(cutscenes.VSliceSpeaker)
	static function stripLibrary(path:String):String
	{
		if(path == null) return '';

		var colon:Int = path.indexOf(':');
		return (colon > -1) ? path.substr(colon + 1) : path;
	}

	// The animations of a box or a speaker, with the offsets each one has
	@:allow(cutscenes.VSliceSpeaker)
	static function addAnimations(sprite:FlxSprite, animations:Dynamic, offsets:Map<String, Array<Float>>):Void
	{
		if(!Std.isOfType(animations, Array)) return;

		var list:Array<Dynamic> = animations;
		for (anim in list)
		{
			if(anim == null || anim.name == null) continue;

			var name:String = anim.name;
			var prefix:String = (anim.prefix != null) ? anim.prefix : name;
			var frameRate:Float = (anim.frameRate != null) ? anim.frameRate : 24;
			var looped:Bool = (anim.looped == true);
			var flipX:Bool = (anim.flipX == true);
			var flipY:Bool = (anim.flipY == true);

			var indices:Array<Int> = Std.isOfType(anim.frameIndices, Array) ? anim.frameIndices : null;
			if(indices != null && indices.length > 0) sprite.animation.addByIndices(name, prefix, indices, '', frameRate, looped, flipX, flipY);
			else sprite.animation.addByPrefix(name, prefix, frameRate, looped, flipX, flipY);

			offsets.set(name, pair(anim.offsets));
		}
	}

	// The animation with a name, or the closest thing to it there is: "talk-angry" falls back to "talk", then to "idle"
	@:allow(cutscenes.VSliceSpeaker)
	static function findAnimation(sprite:FlxSprite, name:String):String
	{
		if(sprite == null || sprite.frames == null || name == null) return null;

		while(true)
		{
			if(sprite.animation.exists(name)) return name;

			var dash:Int = name.lastIndexOf('-');
			if(dash > 0) name = name.substr(0, dash);
			else if(name != 'idle') name = 'idle';
			else return null;
		}
	}

	function loadBox():Void
	{
		var path:String = stripLibrary(data.assetPath);
		if(!Paths.fileExists('images/$path.png', IMAGE))
		{
			trace('The image "$path" of the dialogue box "$id" was not found');
			return;
		}

		boxSprite = new FlxSprite();
		boxSprite.frames = Paths.getSparrowAtlas(path);
		boxSprite.antialiasing = (ClientPrefs.data.antialiasing && data.isPixel != true);
		boxSprite.flipX = (data.flipX == true);
		boxSprite.flipY = (data.flipY == true);

		var size:Float = (data.scale != null) ? data.scale : 1;
		boxSprite.scale.set(size, size);
		boxSprite.updateHitbox();

		addAnimations(boxSprite, data.animations, animOffsetMap);
		// (V-Slice tells the box when an animation of it ends: a script plays the next one, the box's "idle" after its "enter")
		boxSprite.animation.finishCallback = function(name:String) byScript('onAnimationFinished', [name]);
		add(boxSprite);
	}

	// (nothing by default: what a script does when an animation of the box ends)
	function onAnimationFinished(name:String):Void {}

	function loadText():Void
	{
		var info:Dynamic = (data.text != null) ? data.text : {};
		var offsets:Array<Float> = pair(info.offsets);
		var size:Int = (info.size != null) ? info.size : 32;
		var color:Null<FlxColor> = (info.color != null) ? backend.CoolUtil.parseColor(info.color) : null;
		var shadowColor:Null<FlxColor> = (info.shadowColor != null) ? backend.CoolUtil.parseColor(info.shadowColor) : null;
		var shadowWidth:Float = (info.shadowWidth != null) ? info.shadowWidth : 0;

		textDisplay = new FlxTypeText(offsets[0], offsets[1], (info.width != null) ? info.width : 300, '', size);
		textDisplay.setFormat(findFont(info.fontFamily), size, (color != null) ? color : FlxColor.BLACK, LEFT, SHADOW, (shadowColor != null) ? shadowColor : FlxColor.TRANSPARENT);
		textDisplay.borderSize = shadowWidth;
		textDisplay.antialiasing = (ClientPrefs.data.antialiasing && data.isPixel != true);
		textDisplay.completeCallback = onTypingComplete;
		setTypingSounds(VSliceConversation.DEFAULT_TYPING_SOUND);

		add(textDisplay);
	}

	// Boxes name their font the way the system does ("Pixel Arial 11 Bold"), the game has them as files
	static function findFont(family:String):String
	{
		if(family == null || family.length < 1) return Paths.font('vcr.ttf');

		for (extension in ['', '.ttf', '.otf'])
		{
			var path:String = Paths.font(family + extension);
			#if sys
			if(sys.FileSystem.exists(path) && !sys.FileSystem.isDirectory(path)) return path;
			#end
		}

		if(family.toLowerCase().contains('pixel')) return Paths.font('pixel-latin.ttf');
		return family; //one the system has, if it does
	}

	function onTypingComplete():Void
	{
		if(typingCompleteCallback != null) typingCompleteCallback();
	}

	var typingSounds:Array<flixel.sound.FlxSound> = [];
	var typingSoundPaths:String = null;

	/**
	 * The sounds of the letters being typed ("gameplay/dialogue/boxes/roses/click"), at 60% volume like on V-Slice 0.9. None for an
	 * empty list.
	 */
	public function setTypingSounds(soundPaths:Array<String>, ?volume:Float):Void
	{
		if(textDisplay == null || soundPaths == null) return;
		if(volume == null) volume = 0.6;
		var key:String = soundPaths.join('|') + '@' + volume;
		if(key == typingSoundPaths && textDisplay.sounds == cast typingSounds) return; //(the same ones, already loaded)
		clearTypingSounds();

		typingSoundPaths = key;
		for (path in soundPaths)
		{
			if(path == null || path.length < 1) continue;
			var sound:openfl.media.Sound = VSliceConversation.findSound('sounds', path);
			if(sound != null) typingSounds.push(FlxG.sound.load(sound, volume));
		}
		// (FlxTypeText plays one of the list for each letter, and an empty list would close the game)
		textDisplay.sounds = (typingSounds.length > 0) ? typingSounds : null;
	}

	function clearTypingSounds():Void
	{
		for (sound in typingSounds)
		{
			if(sound == null) continue;
			FlxG.sound.list.remove(sound, true);
			sound.destroy();
		}
		typingSounds = [];
		typingSoundPaths = null;
	}

	override function destroy():Void
	{
		clearTypingSounds();
		super.destroy();
	}

	/**
	 * Types a line on the box. `soundPaths` are the sounds of its letters (the ones it has when not given).
	 */
	public function setText(text:String, ?soundPaths:Array<String>, ?typingVolume:Float):Void
	{
		if(byScript('setText', [text, soundPaths, typingVolume]) || textDisplay == null) return;
		setTypingSounds(soundPaths, typingVolume);
		textDisplay.prefix = '';
		textDisplay.resetText(text);
		textDisplay.start(null, true);
	}

	/**
	 * Types something after what's already on the box.
	 */
	public function appendText(text:String, ?soundPaths:Array<String>, ?typingVolume:Float):Void
	{
		if(byScript('appendText', [text, soundPaths, typingVolume]) || textDisplay == null) return;
		setTypingSounds(soundPaths, typingVolume);
		textDisplay.prefix = textDisplay.text;
		textDisplay.resetText(text);
		textDisplay.start();
	}

	public function clearText():Void
	{
		if(textDisplay == null) return;
		textDisplay.prefix = '';
		textDisplay.resetText('');
	}

	/**
	 * Shows the rest of the line right away.
	 */
	public function skip():Void
	{
		if(byScript('skip') || textDisplay == null) return;
		textDisplay.skip();
	}

	public function stopTyping():Void
	{
		if(textDisplay != null) textDisplay.paused = true;
	}

	public function playAnimation(name:String, restart:Bool = false, reversed:Bool = false):Void
	{
		if(byScript('playAnimation', [name, restart, reversed])) return;
		var found:String = findAnimation(boxSprite, name);
		if(found == null) return;

		// (`reversed`, V-Slice's: backwards from the last frame)
		boxSprite.animation.play(found, restart, reversed);

		var offsets:Array<Float> = animOffsetMap.get(found);
		setPosition(baseX + ((offsets != null) ? offsets[0] : 0), baseY + ((offsets != null) ? offsets[1] : 0));
	}

	public function getCurrentAnimation():String
	{
		return (boxSprite != null && boxSprite.animation.curAnim != null) ? boxSprite.animation.curAnim.name : '';
	}

	public function isAnimationFinished():Bool
	{
		return boxSprite == null || boxSprite.animation.curAnim == null || boxSprite.animation.curAnim.finished;
	}
}

/**
 * Who's saying a line of dialogue: a portrait with an animation for each mood.
 */
class VSliceSpeaker extends FlxSprite
{
	public var id(default, null):String;

	var data:Dynamic;
	var animOffsetMap:Map<String, Array<Float>> = [];
	var baseX:Float = 0;
	var baseY:Float = 0;

	public function new(id:String, data:Dynamic)
	{
		super();
		this.id = id;
		this.data = data;
		scrollFactor.set();

		var path:String = VSliceDialogueBox.stripLibrary(data.assetPath);
		if(!Paths.fileExists('images/$path.png', IMAGE))
		{
			trace('The image "$path" of the speaker "$id" was not found');
			return;
		}

		frames = Paths.getSparrowAtlas(path);
		antialiasing = (ClientPrefs.data.antialiasing && data.isPixel != true);
		flipX = (data.flipX == true);
		flipY = (data.flipY == true);

		// On the middle of the screen with its original size, then moved by its offsets and only then scaled: the order V-Slice does it in
		screenCenter();
		var offsets:Array<Float> = VSliceDialogueBox.pair(data.offsets);
		baseX = x + offsets[0];
		baseY = y + offsets[1];
		setPosition(baseX, baseY);

		var size:Float = (data.scale != null) ? data.scale : 1;
		scale.set(size, size);
		updateHitbox();

		VSliceDialogueBox.addAnimations(this, data.animations, animOffsetMap);
	}

	/**
	 * V-Slice's names for where the speaker is: its file's offsets, and the ones of the animation being played.
	 */
	public var globalOffsets(get, never):Array<Float>;
	function get_globalOffsets():Array<Float> return (data != null) ? VSliceDialogueBox.pair(data.offsets) : [0, 0];
	public var animOffsets(get, never):Array<Float>;
	function get_animOffsets():Array<Float>
	{
		var offsets:Array<Float> = (animation.curAnim != null) ? animOffsetMap.get(animation.curAnim.name) : null;
		return (offsets != null) ? [offsets[0], offsets[1]] : [0, 0];
	}

	/**
	 * Puts the speaker where an animation of it goes.
	 */
	public function applyAnimationOffsets(name:String):Void
	{
		var offsets:Array<Float> = animOffsetMap.get(name);
		setPosition(baseX + ((offsets != null) ? offsets[0] : 0), baseY + ((offsets != null) ? offsets[1] : 0));
	}

	/**
	 * If its image was found.
	 */
	public var usable(get, never):Bool;
	function get_usable():Bool
		return frames != null;

	public function playAnimation(name:String, restart:Bool = false):Void
	{
		var found:String = VSliceDialogueBox.findAnimation(this, name);
		if(found == null) return;

		animation.play(found, restart);

		var offsets:Array<Float> = animOffsetMap.get(found);
		setPosition(baseX + ((offsets != null) ? offsets[0] : 0), baseY + ((offsets != null) ? offsets[1] : 0));
	}
}
