package funkin.play.cutscene;

import flixel.FlxSprite;
import flixel.util.FlxSignal;
import funkin.modding.events.ScriptEvent;
import funkin.play.cutscene.type.CutsceneType;

/**
 * V-Slice 0.9's cutscenes (ported from its `funkin.play.cutscene.Cutscene`): a group that plays something before, during or after a
 * song, started by a `CutsceneQueue` (`PlayState.instance.cutscenePlayer`). Mods make their own (`class X extends Cutscene`, with
 * `super('id')`), usually with a sequence of things to do at given times (`initializeSequence()`, `addSequenceEvent(time, f)`).
 *
 * What happens to it is told as events (`onCutsceneStart`, `onCutsceneEnd`...), to it and to every script of the song, like there.
 * Dialogues and videos of a queue are played by the engine's own (see `CutsceneQueue`).
 */
class Cutscene extends funkin.group.FunkinGroup<FlxSprite>
{
	/**
	 * The things to do at given times (`initializeSequence()` makes it; it ends the cutscene when its last one is done).
	 */
	public var sequence:CutsceneSequence = null;

	public var cutsceneId:String;

	/**
	 * Its layer on the song (a queue puts the ones it plays over everything, 1000).
	 */
	public var zIndex:Int = 0;

	public var playing:Bool = false;

	/**
	 * If it only plays on Story Mode (the default, like 0.9's).
	 */
	public var storyOnly:Bool = true;

	/**
	 * If it also plays when the song was opened from the chart editor.
	 */
	public var allowInCharting:Bool = false;

	/**
	 * If it's destroyed when it ends (otherwise it can be played again).
	 */
	public var destroyOnEnd:Bool = true;

	/**
	 * If it's being started again (`restartCutscene()`), while it's starting.
	 */
	public var restarting(default, null):Bool = false;

	public var onCutsceneStarted:FlxSignal = new FlxSignal();
	public var onCutscenePaused:FlxSignal = new FlxSignal();
	public var onCutsceneResumed:FlxSignal = new FlxSignal();
	public var onCutsceneRestarted:FlxSignal = new FlxSignal();
	public var onCutsceneSkipped:FlxSignal = new FlxSignal();
	public var onCutsceneEnded:FlxSignal = new FlxSignal();

	/**
	 * What's done when the key that goes on through a cutscene is pressed (after its `CUTSCENE_NEXT` event). On 0.9 it opens the pause
	 * menu; here the engine's own pause key already does that, so it's nothing unless a script gives it something to do.
	 */
	public var onCutsceneNextKey:Void->Void = null;

	/**
	 * What a scripted cutscene loads first (0.9 calls it to cache them). Nothing here: the engine loads things as they're used.
	 */
	public static function queryAssets(id:String, type:Dynamic):Array<Dynamic>
	{
		return [];
	}

	/**
	 * The cutscene of a script by the name of its class.
	 */
	public static function getScriptedCutscene(cutsceneClass:String):Cutscene
	{
		#if HSCRIPT_ALLOWED
		return backend.VSliceScripts.makeCutsceneScript(null, cutsceneClass);
		#else
		return null;
		#end
	}

	/**
	 * The name of the script class whose cutscene has that id (it says so on its constructor, `super('id')`), null if none does.
	 */
	public static function getScriptedCutsceneClass(id:String):String
	{
		#if HSCRIPT_ALLOWED
		var cutscene:Cutscene = backend.VSliceScripts.makeCutsceneScript(id);
		if(cutscene == null) return null;
		var script:hxc.HxcInstance = hxc.HxcRuntime.getInstance(cutscene);
		var name:String = (script != null) ? script.cls.name : null;
		cutscene.destroy();
		return name;
		#else
		return null;
		#end
	}

	public function new(cutsceneId:String)
	{
		super();
		playing = false;
		this.cutsceneId = cutsceneId;
	}

	// A function a script's cutscene has its own version of is done by it (which can still ask for this one, `super.thing()`)
	inline function byScript(name:String, ?args:Array<Dynamic>):Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.callOverride(this, name, args) #else false #end;

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// (the song's update reaches the cutscene it's playing, see VSliceScripts.dispatch(): this is for the others)
		if(!isPlayStateCurrentCutscene()) receive(new UpdateScriptEvent(elapsed));
	}

	var destroyed:Bool = false;
	override public function destroy():Void
	{
		if(destroyed) return;
		destroyed = true;

		receive(new ScriptEvent(funkin.modding.events.ScriptEventType.DESTROY));

		if(onCutsceneStarted != null) onCutsceneStarted.destroy();
		onCutsceneStarted = null;
		if(onCutscenePaused != null) onCutscenePaused.destroy();
		onCutscenePaused = null;
		if(onCutsceneResumed != null) onCutsceneResumed.destroy();
		onCutsceneResumed = null;
		if(onCutsceneRestarted != null) onCutsceneRestarted.destroy();
		onCutsceneRestarted = null;
		if(onCutsceneSkipped != null) onCutsceneSkipped.destroy();
		onCutsceneSkipped = null;
		if(onCutsceneEnded != null) onCutsceneEnded.destroy();
		onCutsceneEnded = null;

		playing = false;
		super.destroy();
	}

	/**
	 * If it can play now: not off Story Mode when it's only for it, not from the chart editor unless it's allowed there.
	 */
	public function mayPlayCutscene():Bool
	{
		#if HSCRIPT_ALLOWED
		if(byScript('mayPlayCutscene')) return backend.VSliceScripts.overrideResult == true;
		#end
		if(!allowInCharting && states.PlayState.chartingMode) return false;
		if(storyOnly && !states.PlayState.isStoryMode) return false;
		return true;
	}

	public function startCutscene():Void
	{
		if(destroyed || byScript('startCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_START, this, true));
	}

	public function cutsceneNext():Void
	{
		if(destroyed || byScript('cutsceneNext')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_NEXT, this, true));
	}

	/**
	 * If the key that goes on through it was pressed.
	 */
	public function checkCutsceneNextAction():Bool
	{
		#if HSCRIPT_ALLOWED
		if(byScript('checkCutsceneNextAction')) return backend.VSliceScripts.overrideResult == true;
		#end
		if(backend.Controls.instance != null && backend.Controls.instance.ACCEPT) return true;
		#if (mobile && FLX_TOUCH)
		if(FlxG.touches.justStarted().length > 0) return true;
		#end
		return false;
	}

	public function pauseCutscene():Void
	{
		if(destroyed || byScript('pauseCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_PAUSE, this, true));
	}

	public function resumeCutscene():Void
	{
		if(destroyed || byScript('resumeCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_RESUME, this, true));
	}

	public function skipCutscene():Void
	{
		if(destroyed || byScript('skipCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_SKIP, this, true));
	}

	public function restartCutscene():Void
	{
		if(destroyed || byScript('restartCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_RESTART, this, true));
	}

	public function endCutscene():Void
	{
		if(destroyed || byScript('endCutscene')) return;
		dispatchEvent(new CutsceneScriptEvent(funkin.modding.events.ScriptEventType.CUTSCENE_END, this, true));
	}

	/**
	 * Sends an event to every script of the song and to this cutscene.
	 */
	public function dispatchEvent(event:ScriptEvent, finish:Bool = true):Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.dispatch(event);
		#end
		receive(event);
		if(finish) event.finish();
	}

	/**
	 * The cutscene gets an event: its script's function for it (or this one's, when it has none), like 0.9's `ScriptEventDispatcher`.
	 */
	public function receive(event:ScriptEvent):Void
	{
		if(event == null || destroyed && event.type != funkin.modding.events.ScriptEventType.DESTROY) return;

		#if HSCRIPT_ALLOWED
		if(hxc.HxcRuntime.getInstance(this) != null)
		{
			backend.VSliceScripts.tellObject(this, event);
			return;
		}
		#end

		onScriptEvent(event);
		if(!event.shouldPropagate) return;
		switch(event.type)
		{
			case 'CUTSCENE_START': onCutsceneStart(cast event);
			case 'CUTSCENE_NEXT': onCutsceneNext(cast event);
			case 'CUTSCENE_PAUSE': onCutscenePause(cast event);
			case 'CUTSCENE_RESUME': onCutsceneResume(cast event);
			case 'CUTSCENE_SKIP': onCutsceneSkip(cast event);
			case 'CUTSCENE_RESTART': onCutsceneRestart(cast event);
			case 'CUTSCENE_END': onCutsceneEnd(cast event);
			case 'CREATE': onCreate(event);
			case 'UPDATE': onUpdate(cast event);
			case 'DESTROY': onDestroy(event);
			default:
		}
	}

	// If it's the one the song is playing (`PlayState.instance.cutscenePlayer.currentCutscene`)
	function isPlayStateCurrentCutscene():Bool
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		return facade != null && @:privateAccess facade._cutscenePlayer != null && @:privateAccess facade._cutscenePlayer.currentCutscene == this;
	}

	/**
	 * Gives an event to the things in it that are scripted classes too.
	 */
	function propagateEvent(event:ScriptEvent):Void
	{
		if(children == null) return;
		for (child in children.copy())
		{
			if(child == null || !child.exists) continue;
			if(Std.isOfType(child, Cutscene))
			{
				cast(child, Cutscene).receive(event);
				continue;
			}
			#if HSCRIPT_ALLOWED
			if(hxc.HxcRuntime.getInstance(child) != null) backend.VSliceScripts.tellObject(child, event);
			#end
		}
	}

	/**
	 * A video for a cutscene that has one as one of its parts. Whoever asked for it adds it (`add(video)`), puts it on a camera and
	 * starts it (`startPlayback()`). Null when videos can't be played or it couldn't be loaded.
	 */
	public function createPlatformVideo(assetPath:Dynamic, ?onFinished:Void->Void):funkin.graphics.video.platform.IPlatformVideo
	{
		#if hxvlc
		var video = new funkin.graphics.video.platform.NativeVideo();
		if(!video.loadAsset(assetPath, (onFinished != null) ? onFinished : function() {}))
		{
			trace('Failed to load the video $assetPath of the cutscene "$cutsceneId"');
			video.destroy();
			return null;
		}
		return video;
		#else
		return null;
		#end
	}

	public function initializeSequence(?events:Array<Dynamic>):Void
	{
		sequence = new CutsceneSequence(events);
		sequence.onComplete.add(function() endCutscene());
	}

	public function startSequence():Void
	{
		if(sequence != null) sequence.start();
	}

	/**
	 * @param time 	When, in seconds from the start of the sequence.
	 * @param force If it takes the place of another one at that same time (otherwise it isn't added).
	 */
	public function addSequenceEvent(time:Float, callback:Void->Void, force:Bool = false):Void
	{
		if(sequence != null) sequence.addEvent(time, callback, force);
	}

	public function mergeSequenceEvents(events:Array<Dynamic>, force:Bool = false):Void
	{
		if(sequence != null) sequence.addEvents(events, force);
	}

	public function removeSequenceEvent(time:Float):Void
	{
		if(sequence != null) sequence.removeEvent(time);
	}

	public function moveSequenceEventTimestamp(time:Float, newTime:Float, force:Bool = false):Void
	{
		if(sequence != null) sequence.moveEventTimestamp(time, newTime, force);
	}

	public function onCutsceneStart(event:CutsceneScriptEvent):Void
	{
		if(!mayPlayCutscene())
		{
			endCutscene();
			return;
		}

		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade != null) facade.gameplayState.enterCutscene();

		playing = true;
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(onCutsceneStarted != null) onCutsceneStarted.dispatch();
	}

	public function onCutsceneNext(event:CutsceneScriptEvent):Void
	{
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(onCutsceneNextKey != null) onCutsceneNextKey();
	}

	public function onCutscenePause(event:CutsceneScriptEvent):Void
	{
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(sequence != null) sequence.pause();
		if(onCutscenePaused != null) onCutscenePaused.dispatch();
	}

	public function onCutsceneResume(event:CutsceneScriptEvent):Void
	{
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(sequence != null) sequence.resume();
		if(onCutsceneResumed != null) onCutsceneResumed.dispatch();
	}

	public function onCutsceneSkip(event:CutsceneScriptEvent):Void
	{
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(onCutsceneSkipped != null) onCutsceneSkipped.dispatch();
		endCutscene();
	}

	public function onCutsceneRestart(event:CutsceneScriptEvent):Void
	{
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(onCutsceneRestarted != null) onCutsceneRestarted.dispatch();

		restarting = true;
		prepareRestart();
		startCutscene();
		restarting = false;
	}

	public function onCutsceneEnd(event:CutsceneScriptEvent):Void
	{
		playing = false;
		propagateEvent(event);
		if(event.eventCanceled) return;

		if(onCutsceneEnded != null) onCutsceneEnded.dispatch();
		release();
	}

	public function onScriptEvent(event:ScriptEvent):Void
	{
		propagateEvent(event);
	}

	public function onCreate(event:ScriptEvent):Void
	{
		propagateEvent(event);
	}

	public function onUpdate(event:UpdateScriptEvent):Void
	{
		if(sequence != null) sequence.update(event.elapsed);

		if(playing && checkCutsceneNextAction()) cutsceneNext();

		propagateEvent(event);
	}

	public function onDestroy(event:ScriptEvent):Void
	{
		propagateEvent(event);
	}

	/**
	 * What's done when it ends: destroyed, or (`destroyOnEnd = false`) made ready to be played again.
	 */
	public function release():Void
	{
		if(byScript('release')) return;
		playing = false;
		if(destroyOnEnd)
		{
			destroy();
			return;
		}
		clearSignalListeners();
		resetForReuse();
	}

	public function clearSignalListeners():Void
	{
		for (signal in [onCutsceneStarted, onCutscenePaused, onCutsceneResumed, onCutsceneRestarted, onCutsceneSkipped, onCutsceneEnded])
			if(signal != null) signal.removeAll();
	}

	override public function toString():String
	{
		return 'Cutscene($cutsceneId)';
	}

	public function getType():CutsceneType
	{
		#if HSCRIPT_ALLOWED
		if(byScript('getType') && backend.VSliceScripts.overrideResult != null) return backend.VSliceScripts.overrideResult;
		#end
		return CutsceneType.CUSTOM;
	}

	/**
	 * For the ones that can be played again (dialogues): what they do to be like new.
	 */
	public function resetForReuse():Void
	{
		if(byScript('resetForReuse')) return;
	}

	/**
	 * What it does before it's started again (`restartCutscene()`).
	 */
	public function prepareRestart():Void
	{
		if(byScript('prepareRestart')) return;
	}
}
