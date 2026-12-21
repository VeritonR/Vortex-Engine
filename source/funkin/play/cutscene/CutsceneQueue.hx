package funkin.play.cutscene;

import flixel.util.FlxSignal;
import funkin.modding.events.ScriptEvent;
import funkin.modding.events.ScriptEvent.CutsceneQueueScriptEvent;
import funkin.modding.events.ScriptEventType;
import funkin.play.cutscene.type.CutsceneType;

/**
 * V-Slice 0.9's list of cutscenes played one after the other (ported from its `CutsceneQueue`). Songs make one and give it to the
 * song's `cutscenePlayer`, to play before the countdown or after the song (`setAutoPlayQueue(queue, SongState.Starting)`), or now
 * (`playQueue(queue)`):
 *
 *     var queue = new CutsceneQueue('rosesIntro');
 *     queue.queueCutscene('roses', CutsceneType.CONVERSATION);
 *     PlayState.instance.cutscenePlayer.setAutoPlayQueue(queue, SongState.Starting);
 *
 * A dialogue is the engine's (`cutscenes.VSliceConversation`) and a video is played like `VideoCutscene.play()` does: each one goes in
 * the list as a cutscene that plays it (`ConversationCutscene`, `VideoQueueCutscene`), so the list's signals and order are 0.9's.
 */
class CutsceneQueue implements funkin.modding.IScriptedClass.ICutsceneQueueScriptedClass
{
	/**
	 * The player playing it (set by its `playQueue()`, `playCutscene()`...): what happens to it then goes to the song's scripts first,
	 * which can cancel it (0.9 Preview 5). Without one only the queue is told.
	 */
	public var parent:CutscenePlayer = null;

	public var id:String;

	public var cutsceneList:Array<Cutscene> = [];

	public var currentCutscene(get, never):Cutscene;
	function get_currentCutscene():Cutscene
		return (currentCutsceneIndex >= 0 && currentCutsceneIndex < cutsceneList.length) ? cutsceneList[currentCutsceneIndex] : null;

	public var playing:Bool = false;
	var ended:Bool = false;

	public var currentCutsceneIndex:Int = -1;

	public var onCutsceneQueueStarted:FlxSignal = new FlxSignal();
	public var onCutsceneQueueCycle:FlxSignal = new FlxSignal();
	public var onCutsceneQueueEnded:FlxSignal = new FlxSignal();

	/**
	 * What the cutscenes load first (0.9 calls it to cache them). Nothing here: the engine loads things as they're used.
	 */
	public static function queryAssets(type:Dynamic, cutsceneId:String, ?cutsceneType:Dynamic):Array<Dynamic>
	{
		return [];
	}

	public function new(?id:String)
	{
		this.id = id;
		playing = false;
	}

	/**
	 * Tells everyone about something that happens to it (its player's song first, when it has one), then finishes the event.
	 */
	public function dispatchEvent(event:ScriptEvent, finish:Bool = true):Void
	{
		if(parent != null)
		{
			parent.dispatchEvent(event, finish);
			return;
		}
		receive(event);
		if(finish) event.finish();
	}

	/**
	 * The queue gets an event: its script's function for it (or this one's, when it has none), like 0.9's `ScriptEventDispatcher`.
	 */
	public function receive(event:ScriptEvent):Void
	{
		if(event == null) return;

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
			case 'CUTSCENE_QUEUE_START': onCutsceneQueueStart(cast event);
			case 'CUTSCENE_QUEUE_CYCLE': onCutsceneQueueCycled(cast event);
			case 'CUTSCENE_QUEUE_END': onCutsceneQueueEnd(cast event);
			case 'CREATE': onCreate(event);
			case 'UPDATE': onUpdate(cast event);
			case 'DESTROY': onDestroy(event);
			default:
		}
	}

	/**
	 * Starts it (scripts can cancel `onCutsceneQueueStart`).
	 */
	public function startQueue():Void
		dispatchEvent(new CutsceneQueueScriptEvent(ScriptEventType.CUTSCENE_QUEUE_START, this, true));

	/**
	 * Goes to its next cutscene, or ends when it was the last (scripts can cancel `onCutsceneQueueCycled`).
	 */
	public function cycleQueue():Void
		dispatchEvent(new CutsceneQueueScriptEvent(ScriptEventType.CUTSCENE_QUEUE_CYCLE, this, true));

	/**
	 * Ends it now, the cutscene playing is skipped (scripts can cancel `onCutsceneQueueEnd`).
	 */
	public function endQueue():Void
		dispatchEvent(new CutsceneQueueScriptEvent(ScriptEventType.CUTSCENE_QUEUE_END, this, true));

	public function onCutsceneQueueStart(event:CutsceneQueueScriptEvent):Void
	{
		if(event.eventCanceled || cutsceneList.length == 0) return;

		var player:CutscenePlayer = currentPlayer();
		if(player != null && player.currentCutsceneQueue != this) player.currentCutsceneQueue = this;

		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade != null) facade.gameplayState.enterCutscene();

		playing = true;
		ended = false;
		if(onCutsceneQueueStarted != null) onCutsceneQueueStarted.dispatch();

		currentCutsceneIndex = 0;
		playCurrentCutscene();
	}

	public function onCutsceneQueueCycled(event:CutsceneQueueScriptEvent):Void
	{
		if(event.eventCanceled || ended) return;

		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		var last:Cutscene = currentCutscene;
		if(facade != null && last != null) facade.remove(last);

		currentCutsceneIndex++;
		if(currentCutsceneIndex >= cutsceneList.length)
		{
			endQueue();
			return;
		}

		playCurrentCutscene();
		if(onCutsceneQueueCycle != null) onCutsceneQueueCycle.dispatch();
	}

	public function onCutsceneQueueEnd(event:CutsceneQueueScriptEvent):Void
	{
		if(event.eventCanceled) return;
		finishQueue();
	}

	public function onScriptEvent(event:ScriptEvent):Void {}
	public function onCreate(event:ScriptEvent):Void {}
	public function onDestroy(event:ScriptEvent):Void {}
	public function onUpdate(event:funkin.modding.events.ScriptEvent.UpdateScriptEvent):Void {}

	static function currentPlayer():CutscenePlayer
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		return (facade != null) ? facade.cutscenePlayer : null;
	}

	/**
	 * Adds a cutscene to the end of the list.
	 * @param id 	The id of the cutscene: what a script's cutscene says it is (`super('id')`), the file of the dialogue, or a name for the video.
	 * @param type 	`CutsceneType.CUSTOM` (the default), `VIDEO` or `CONVERSATION`.
	 * @param params `{storyOnly: (true by default), allowInCharting: (false), videoAsset: (the video, for a VIDEO)}`
	 */
	public function queueCutscene(id:String, ?cutsceneType:Dynamic, ?params:Dynamic):Void
	{
		var cutscene:Cutscene = null;
		switch(typeName(cutsceneType))
		{
			case 'VIDEO':
				var videoAsset:Dynamic = (params != null) ? params.videoAsset : null;
				if(videoAsset == null) throw 'Cutscene Queue: Video asset is null.';
				cutscene = new VideoQueueCutscene(id, videoAsset);
			case 'CONVERSATION':
				cutscene = new ConversationCutscene(id);
			default:
				#if HSCRIPT_ALLOWED
				cutscene = backend.VSliceScripts.makeCutsceneScript(id);
				#end
		}
		if(cutscene == null) throw 'Cutscene Queue: Could not queue cutscene with id $id';

		cutscene.storyOnly = (params != null && params.storyOnly != null) ? params.storyOnly == true : true;
		cutscene.allowInCharting = (params != null && params.allowInCharting != null) ? params.allowInCharting == true : false;
		cutsceneList.push(cutscene);
	}

	// The name of a kind of cutscene (scripts give 0.9's enum, or its name)
	public static function typeName(cutsceneType:Dynamic):String
	{
		if(cutsceneType == null) return 'CUSTOM';
		if(Std.isOfType(cutsceneType, String)) return (cast cutsceneType:String).toUpperCase();
		try
		{
			return Type.enumConstructor(cutsceneType);
		}
		catch(e:Dynamic)
		{
			return Std.string(cutsceneType).toUpperCase();
		}
	}

	function playCurrentCutscene():Void
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade == null) return;

		var next:Cutscene = currentCutscene;
		if(next == null || !next.mayPlayCutscene())
		{
			cycleQueue();
			return;
		}

		if(next.getType() != CutsceneType.CUSTOM && facade.camCutscene != null) next.cameras = [facade.camCutscene];

		next.receive(new ScriptEvent(funkin.modding.events.ScriptEventType.CREATE));

		next.onCutsceneEnded.add(cycleQueue);
		next.zIndex = 1000;
		facade.add(next);
		facade.refresh();

		next.startCutscene();
	}

	/**
	 * If any of its cutscenes would play now (one only for Story Mode doesn't on Freeplay).
	 */
	public function hasPlayableCutscenes():Bool
	{
		for (cutscene in cutsceneList)
			if(cutscene != null && cutscene.mayPlayCutscene()) return true;
		return false;
	}

	// Ends it, without asking anyone (leaving the song does this)
	@:allow(funkin.play.cutscene.CutscenePlayer)
	function finishQueue():Void
	{
		if(ended) return;
		ended = true;

		var cutscene:Cutscene = currentCutscene;
		if(cutscene != null)
		{
			if(cutscene.onCutsceneEnded != null) cutscene.onCutsceneEnded.remove(cycleQueue);
			var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
			if(facade != null) facade.remove(cutscene);
			if(cutscene.playing) cutscene.skipCutscene();
		}

		playing = false;
		if(onCutsceneQueueEnded != null) onCutsceneQueueEnded.dispatch();
		destroy();
	}

	public function destroy():Void
	{
		if(onCutsceneQueueStarted != null) onCutsceneQueueStarted.destroy();
		onCutsceneQueueStarted = null;
		if(onCutsceneQueueCycle != null) onCutsceneQueueCycle.destroy();
		onCutsceneQueueCycle = null;
		if(onCutsceneQueueEnded != null) onCutsceneQueueEnded.destroy();
		onCutsceneQueueEnded = null;
	}

	public function toString():String
	{
		return 'CutsceneQueue($id)';
	}
}

/**
 * A dialogue in a queue: the engine's (`states.PlayState.startConversation`), and when it's over the queue goes on. The dialogue tells
 * the scripts about itself (0.9's events of a dialogue, `onCutsceneStart`, `onDialogueLine`...): this only plays it.
 */
class ConversationCutscene extends Cutscene
{
	/**
	 * The dialogue on the screen, null before it starts and after it ends.
	 */
	public var conversation(default, null):cutscenes.VSliceConversation = null;

	public function new(id:String)
	{
		super(id);
	}

	// (what happens to it is told by the dialogue itself, to everyone: this only does its part)
	override public function dispatchEvent(event:ScriptEvent, finish:Bool = true):Void
	{
		receive(event);
	}

	override public function onCutsceneStart(event:CutsceneScriptEvent):Void
	{
		super.onCutsceneStart(event);
		if(!playing || event.eventCanceled) return;

		var game:states.PlayState = states.PlayState.instance;
		if(game == null || !game.startConversation(cutsceneId, onConversationEnded))
		{
			#if HSCRIPT_ALLOWED
			backend.VSliceScripts.warn('The dialogue "$cutsceneId" was not found or could not be read, it was skipped');
			#end
			endCutscene();
			return;
		}
		conversation = game.conversation;
		// (started over from the pause menu: the dialogue says so, this is the one on the queue's list)
		if(conversation != null && conversation.onCutsceneRestarted != null)
			conversation.onCutsceneRestarted.add(function() if(onCutsceneRestarted != null) onCutsceneRestarted.dispatch());
	}

	function onConversationEnded():Void
	{
		conversation = null;
		if(playing) endCutscene();
	}

	override public function onCutsceneEnd(event:CutsceneScriptEvent):Void
	{
		// (ended before the dialogue was over: skipped)
		var game:states.PlayState = states.PlayState.instance;
		if(conversation != null && game != null && game.conversation == conversation)
		{
			@:privateAccess game.removeConversation();
			game.inCutscene = false;
		}
		conversation = null;
		super.onCutsceneEnd(event);
	}

	override public function getType():CutsceneType return CutsceneType.CONVERSATION;

	override public function toString():String return 'Conversation($cutsceneId)';
}

/**
 * A video in a queue, played like `VideoCutscene.play()` does; when it's over the queue goes on.
 */
class VideoQueueCutscene extends Cutscene
{
	public var videoAsset:Dynamic;

	public function new(id:String, videoAsset:Dynamic)
	{
		super(id);
		this.videoAsset = videoAsset;
	}

	override public function onCutsceneStart(event:CutsceneScriptEvent):Void
	{
		super.onCutsceneStart(event);
		if(!playing || event.eventCanceled) return;
		VideoCutscene.play(videoAsset, 'STARTING', onVideoEnded);
	}

	function onVideoEnded():Void
	{
		if(playing) endCutscene();
	}

	override public function onCutscenePause(event:CutsceneScriptEvent):Void
	{
		super.onCutscenePause(event);
		if(!event.eventCanceled) VideoCutscene.pauseVideo();
	}

	override public function onCutsceneResume(event:CutsceneScriptEvent):Void
	{
		super.onCutsceneResume(event);
		if(!event.eventCanceled) VideoCutscene.resumeVideo();
	}

	override public function prepareRestart():Void
	{
		stopVideo();
	}

	override public function onCutsceneEnd(event:CutsceneScriptEvent):Void
	{
		// (ended before the video was over: skipped)
		stopVideo();
		super.onCutsceneEnd(event);
	}

	function stopVideo():Void
	{
		if(!VideoCutscene.isPlaying()) return;
		VideoCutscene.destroyVideo();
		var game:states.PlayState = states.PlayState.instance;
		if(game != null) @:privateAccess game.canPause = true;
	}

	override public function getType():CutsceneType return CutsceneType.VIDEO;

	override public function toString():String return 'VideoCutscene($cutsceneId)';
}
