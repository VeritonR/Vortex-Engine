package funkin.modding.events;

import funkin.data.song.SongData.SongEventData;
import funkin.data.song.SongData.SongNoteData;
import funkin.play.notes.NoteSprite;

// The events V-Slice scripts receive, same classes and fields as V-Slice's.
// They're made by `backend.VSliceScripts` out of what happens on Psych's PlayState.

class ScriptEvent
{
	public var cancelable(default, null):Bool;
	public var type(default, null):String;
	public var shouldPropagate(default, null):Bool = true;
	public var eventCanceled(default, null):Bool = false;

	public function new(type:String, cancelable:Bool = false)
	{
		this.type = type;
		this.cancelable = cancelable;
	}

	public function cancelEvent():Void
	{
		if(cancelable) eventCanceled = true;
	}

	public function cancel():Void
	{
		cancelEvent();
	}

	public function stopPropagation():Void
	{
		shouldPropagate = false;
	}

	// (0.9 keeps its events to use again, and its scripts give them back with this: the engine makes a new one each time)
	public function finish():Void {}

	public function toString():String
	{
		return 'ScriptEvent(type=$type, cancelable=$cancelable)';
	}
}

class NoteScriptEvent extends ScriptEvent
{
	public var note(default, null):NoteSprite;
	public var comboCount(default, null):Int;
	public var playSound:Bool = true;
	public var healthChange:Float;

	public function new(type:String, note:NoteSprite, healthChange:Float, comboCount:Int = 0, cancelable:Bool = false)
	{
		super(type, cancelable);
		this.note = note;
		this.comboCount = comboCount;
		this.healthChange = healthChange;
	}
}

class HitNoteScriptEvent extends NoteScriptEvent
{
	public var judgement:String;
	public var score:Float;
	public var isComboBreak:Bool = false;
	public var hitDiff:Float = 0;
	public var doesNotesplash:Bool = false;

	public function new(note:NoteSprite, healthChange:Float, score:Float, judgement:String, isComboBreak:Bool, comboCount:Int = 0, hitDiff:Float = 0, doesNotesplash:Bool = false)
	{
		super(ScriptEventType.NOTE_HIT, note, healthChange, comboCount, true);
		this.score = score;
		this.judgement = judgement;
		this.isComboBreak = isComboBreak;
		this.doesNotesplash = doesNotesplash;
		this.hitDiff = hitDiff;
	}
}

class GhostMissNoteScriptEvent extends ScriptEvent
{
	public var dir(default, null):Int;
	public var hasPossibleNotes(default, null):Bool;
	public var healthChange:Float;
	public var scoreChange:Float;
	public var playSound:Bool = true;
	public var playAnim:Bool = true;

	public function new(dir:Int, hasPossibleNotes:Bool, healthChange:Float, scoreChange:Float)
	{
		super(ScriptEventType.NOTE_GHOST_MISS, true);
		this.dir = dir;
		this.hasPossibleNotes = hasPossibleNotes;
		this.healthChange = healthChange;
		this.scoreChange = scoreChange;
	}
}

class HoldNoteScriptEvent extends NoteScriptEvent
{
	public var holdNote:NoteSprite;
	public var score:Float;
	public var isComboBreak:Bool = false;
	public var hitDiff:Float = 0;
	public var doesNotesplash:Bool = false;

	public function new(type:String, holdNote:NoteSprite, healthChange:Float, score:Float, isComboBreak:Bool, comboCount:Int = 0, cancelable:Bool = false)
	{
		super(type, null, healthChange, comboCount, true);
		this.holdNote = holdNote;
		this.score = score;
		this.isComboBreak = isComboBreak;
	}
}

class SongEventScriptEvent extends ScriptEvent
{
	public var eventData(default, null):SongEventData;

	public function new(eventData:SongEventData)
	{
		super(ScriptEventType.SONG_EVENT, true);
		this.eventData = eventData;
	}
}

class UpdateScriptEvent extends ScriptEvent
{
	public var elapsed(default, null):Float;

	public function new(elapsed:Float)
	{
		super(ScriptEventType.UPDATE, false);
		this.elapsed = elapsed;
	}
}

class SongTimeScriptEvent extends ScriptEvent
{
	public var beat(default, null):Int;
	public var step(default, null):Int;

	public function new(type:String, beat:Int, step:Int)
	{
		super(type, true);
		this.beat = beat;
		this.step = step;
	}
}

class CountdownScriptEvent extends ScriptEvent
{
	/**
	 * "BEFORE", "THREE", "TWO", "ONE", "GO" or "AFTER".
	 */
	public var step(default, null):String;

	public function new(type:String, step:String, cancelable:Bool = true)
	{
		super(type, cancelable);
		this.step = step;
	}
}

class SongLoadScriptEvent extends ScriptEvent
{
	public var notes:Array<SongNoteData>;
	public var events:Array<SongEventData>;
	public var id(default, null):String;
	public var difficulty(default, null):String;

	public function new(id:String, difficulty:String, notes:Array<SongNoteData>, events:Array<SongEventData>)
	{
		super(ScriptEventType.SONG_LOADED, false);
		this.id = id;
		this.difficulty = difficulty;
		this.notes = notes;
		this.events = events;
	}
}

class SongRetryEvent extends ScriptEvent
{
	public var difficulty(default, null):String;

	public function new(difficulty:String)
	{
		super(ScriptEventType.SONG_RETRY, false);
		this.difficulty = difficulty;
	}
}

/**
 * A state or a substate being opened or closed. Here it's only sent for the menus V-Slice mods change, like the results screen.
 */
class StateChangeScriptEvent extends ScriptEvent
{
	public var targetState(default, null):Dynamic;

	public function new(type:String, targetState:Dynamic, cancelable:Bool = false)
	{
		super(type, cancelable);
		this.targetState = targetState;
	}
}

class SubStateScriptEvent extends StateChangeScriptEvent {}

/**
 * Something about a song of the Freeplay menu: it was moved to, its difficulty was changed or it was picked to be played.
 */
class CapsuleScriptEvent extends ScriptEvent
{
	/**
	 * The song's capsule on the list, its `freeplayData` has what's known about the song (null for "Random").
	 */
	public var capsule(default, null):Dynamic;
	public var difficultyId(default, null):String;
	public var variationId(default, null):String;

	/**
	 * The rank the song just got (0.9's events of a new rank: one of the names of `ScoringRank`), null for the others.
	 */
	public var rank(default, null):String;

	public function new(type:String, capsule:Dynamic, difficultyId:String, variationId:String, ?rank:String)
	{
		super(type, false);
		this.capsule = capsule;
		this.difficultyId = difficultyId;
		this.variationId = variationId;
		this.rank = rank;
	}
}

class FreeplayScriptEvent extends ScriptEvent
{
	public function new(type:String)
	{
		super(type, false);
	}
}

class CharacterSelectScriptEvent extends ScriptEvent
{
	public var characterId(default, null):String;

	public function new(type:String, characterId:String)
	{
		super(type, false);
		this.characterId = characterId;
	}
}

/**
 * What's going on with a dialogue: it started, the next line was asked for, the line being typed was asked to be shown whole,
 * the whole thing was skipped, or it ended. The ones that are something being asked for can be cancelled.
 */
class DialogueScriptEvent extends ScriptEvent
{
	public var conversation(default, null):Dynamic;

	/**
	 * 0.9's: if the line was still being typed when this happened.
	 */
	public var typing:Bool = false;

	/**
	 * Made like on V-Slice 0.9 (`typing`, then `cancelable`). A 0.8 script gave `cancelable` third: see the constructor
	 * VSliceScripts puts for its scripts, which looks at the mod's api_version.
	 */
	public function new(type:String, conversation:Dynamic, ?typing:Null<Bool>, ?cancelable:Null<Bool>)
	{
		super(type, cancelable != false);
		this.conversation = conversation;
		this.typing = typing == true;
	}

	override public function toString():String
		return 'DialogueScriptEvent(type=$type, conversation=$conversation, typing=$typing)';
}

/**
 * V-Slice 0.9's: something happened to a cutscene (`funkin.play.cutscene.Cutscene`): it started, was paused, skipped, restarted or ended.
 */
class CutsceneScriptEvent extends ScriptEvent
{
	public var cutscene(default, null):Dynamic;

	public function new(type:String, cutscene:Dynamic, cancelable:Bool = true)
	{
		super(type, cancelable);
		this.cutscene = cutscene;
	}

	override public function toString():String
		return 'CutsceneScriptEvent(type=$type, cutscene=$cutscene)';
}

/**
 * What happens to a queue of cutscenes (0.9 Preview 5): it starts, goes to its next cutscene or ends. Canceling it stops that.
 */
class CutsceneQueueScriptEvent extends ScriptEvent
{
	public var queue(default, null):funkin.play.cutscene.CutsceneQueue;

	public function new(type:String, queue:funkin.play.cutscene.CutsceneQueue, cancelable:Bool = true)
	{
		super(type, cancelable);
		this.queue = queue;
	}

	override public function toString():String
		return 'CutsceneQueueScriptEvent(type=$type, cutscene=$queue)';
}

class FocusScriptEvent extends ScriptEvent
{
	public function new(type:String)
	{
		super(type, false);
	}
}

class KeyboardInputScriptEvent extends ScriptEvent
{
	public var event(default, null):openfl.events.KeyboardEvent;

	public function new(type:String, event:openfl.events.KeyboardEvent)
	{
		super(type, false);
		this.event = event;
	}
}

class PauseScriptEvent extends ScriptEvent
{
	public var gitaroo:Bool;

	public function new(gitaroo:Bool)
	{
		super(ScriptEventType.PAUSE, true);
		this.gitaroo = gitaroo;
	}
}

/**
 * V-Slice 0.9's custom event, as it goes on (see `funkin.play.event.CustomSongEvent`): sent to `onCustomEvent()` every frame
 * while it lasts, from `isFirst` to `isLast`.
 */
class CustomEventScriptEvent extends ScriptEvent
{
	public var eventData(default, null):SongEventData;
	public var name(default, null):String;
	public var progress(default, null):Float;
	public var eased(default, null):Float;
	public var elapsedMs(default, null):Float;
	public var durationMs(default, null):Float;
	public var isFirst(default, null):Bool;
	public var isLast(default, null):Bool;
	public var isReplay(default, null):Bool;

	public function new(eventData:SongEventData, progress:Float, eased:Float, elapsedMs:Float, durationMs:Float, isFirst:Bool, isLast:Bool, isReplay:Bool)
	{
		super(ScriptEventType.CUSTOM_EVENT, false);
		this.eventData = eventData;
		this.name = funkin.play.event.CustomSongEvent.nameOf(eventData);
		this.progress = progress;
		this.eased = eased;
		this.elapsedMs = elapsedMs;
		this.durationMs = durationMs;
		this.isFirst = isFirst;
		this.isLast = isLast;
		this.isReplay = isReplay;
	}

	/** The event's easing for some other progress. */
	public function ease(value:Float):Float
		return funkin.play.event.CustomSongEvent.easeOf(eventData)(Math.min(1, Math.max(0, value)));

	/** Puts a sprite's animation on the frame of how long the event has gone on. True when it got to its end (not looped). */
	public function seekAnimation(sprite:flixel.FlxSprite):Bool
	{
		var anim:flixel.animation.FlxAnimation = (sprite != null && sprite.animation != null) ? sprite.animation.curAnim : null;
		if(anim == null || anim.numFrames <= 0) return false;
		var frame:Int = Std.int(elapsedMs / 1000 * anim.frameRate);
		if(!anim.looped && frame >= anim.numFrames)
		{
			anim.finish();
			return true;
		}
		anim.curFrame = anim.looped ? frame % anim.numFrames : frame;
		return false;
	}

	override public function toString():String
		return 'CustomEventScriptEvent(name=$name, progress=$progress, replay=$isReplay)';
}
