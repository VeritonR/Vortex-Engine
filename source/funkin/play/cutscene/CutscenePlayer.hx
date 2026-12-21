package funkin.play.cutscene;

import funkin.play.song.Song.SongState;

/**
 * V-Slice 0.9's player of a song's cutscenes (`PlayState.instance.cutscenePlayer`, ported from its `CutscenePlayer`). It has the
 * queue played before the countdown (`SongState.Starting`) and the one played when the song ends (`SongState.Ending`), each once, and
 * plays other queues, dialogues, videos and scripts' cutscenes when it's asked.
 *
 * On a retry the one before the countdown doesn't play again (0.9 keeps it played, its song isn't made again on a retry).
 */
class CutscenePlayer
{
	public static final SONG_STATE_WHITELIST:Array<String> = [SongState.Starting, SongState.Ending];

	public var autoPlayQueues:Map<String, CutsceneQueue> = [];

	/**
	 * If each of the two still plays when its time comes.
	 */
	public var autoPlayStatuses:Map<String, Bool> = [];

	public var skipQueued:Bool = false;

	public var currentCutsceneQueue:CutsceneQueue = null;

	public var currentCutscene(get, never):Cutscene;
	function get_currentCutscene():Cutscene return (currentCutsceneQueue != null) ? currentCutsceneQueue.currentCutscene : null;

	public var playing(get, never):Bool;
	function get_playing():Bool return currentCutsceneQueue != null && currentCutsceneQueue.playing;

	public function new()
	{
		for (songState in SONG_STATE_WHITELIST)
			autoPlayStatuses.set(songState, true);

		// (the song was started over: on 0.9 the song isn't made again, and its queue was played already)
		if(states.PlayState.seenCutscene) autoPlayStatuses.set(SongState.Starting, false);
	}

	/**
	 * The queue played when the song gets there: `SongState.Starting` (before the countdown) or `SongState.Ending` (when it ends).
	 */
	public function setAutoPlayQueue(queue:CutsceneQueue, state:String):Void
	{
		if(queue == null || !SONG_STATE_WHITELIST.contains(state)) return;
		autoPlayQueues.set(state, queue);
	}

	public function canPlayQueue(state:String):Bool
	{
		if(autoPlayStatuses.get(state) != true) return false;
		var queue:CutsceneQueue = autoPlayQueues.get(state);
		return queue != null && queue.hasPlayableCutscenes();
	}

	public function startAutoPlayQueue(state:String, ?finishCallback:Void->Void):Void
	{
		if(!canPlayQueue(state)) return;

		if(currentCutsceneQueue != null && playing)
		{
			currentCutsceneQueue.endQueue();
			currentCutsceneQueue = null;
		}

		var queue:CutsceneQueue = autoPlayQueues.get(state);
		autoPlayStatuses.set(state, false);
		if(queue == null)
		{
			if(finishCallback != null) finishCallback();
			return;
		}

		var callback:Void->Void = (finishCallback != null) ? finishCallback : onCutsceneFinish;
		var finished:Bool = false;
		queue.onCutsceneQueueEnded.add(function()
		{
			if(finished) return;
			finished = true;
			autoPlayStatuses.set(state, false);
			callback();
		});

		currentCutsceneQueue = queue;
		queue.startQueue();
	}

	/**
	 * Plays a queue now.
	 * @param force If the one playing is ended for it.
	 */
	public function playQueue(queue:CutsceneQueue, ?finishCallback:Void->Void, force:Bool = false):Void
	{
		if(queue == null) return;
		if(currentCutsceneQueue != null && playing && force)
		{
			currentCutsceneQueue.endQueue();
			currentCutsceneQueue = null;
		}
		play(queue, finishCallback);
	}

	/**
	 * Plays a script's cutscene now (`super('id')`).
	 */
	public function playCutscene(id:String, ?finishCallback:Void->Void, force:Bool = false):Void
	{
		endIfForced(force);
		var queue:CutsceneQueue = new CutsceneQueue(id);
		queue.queueCutscene(id, funkin.play.cutscene.type.CutsceneType.CUSTOM);
		play(queue, finishCallback);
	}

	public function playVideoCutscene(id:String, assetPath:Dynamic, ?finishCallback:Void->Void, force:Bool = false):Void
	{
		endIfForced(force);
		var queue:CutsceneQueue = new CutsceneQueue(id);
		queue.queueCutscene(id, funkin.play.cutscene.type.CutsceneType.VIDEO, {videoAsset: assetPath});
		play(queue, finishCallback);
	}

	public function playConversation(id:String, ?finishCallback:Void->Void, force:Bool = false):Void
	{
		endIfForced(force);
		var queue:CutsceneQueue = new CutsceneQueue(id);
		queue.queueCutscene(id, funkin.play.cutscene.type.CutsceneType.CONVERSATION);
		play(queue, finishCallback);
	}

	function endIfForced(force:Bool):Void
	{
		if(currentCutsceneQueue == null || !force || !playing) return;
		currentCutsceneQueue.endQueue();
		currentCutsceneQueue = null;
	}

	function play(queue:CutsceneQueue, ?finishCallback:Void->Void):Void
	{
		// (0.9 Preview 5: the queues it's asked to play tell the song's scripts about themselves first)
		queue.parent = this;
		queue.onCutsceneQueueEnded.add((finishCallback != null) ? finishCallback : onCutsceneFinish);
		currentCutsceneQueue = queue;
		queue.startQueue();
	}

	// What's done after a queue that wasn't given anything to do at its end: the countdown, if the song didn't start; its end, if it's ending
	static function onCutsceneFinish():Void
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade == null) return;

		switch(new funkin.play.song.Song.SongStateMachine().currentStateId)
		{
			case 'Idle': facade.startCountdown();
			case 'Ending': facade.endSong(true);
			default:
		}
	}

	public function queueSkip():Void skipQueued = true;

	public function processQueuedSkip():Void
	{
		if(!skipQueued) return;
		skipQueued = false;
		skipCutscene();
	}

	public function pauseCutscene():Void
	{
		if(currentCutscene != null) currentCutscene.pauseCutscene();
	}

	public function resumeCutscene():Void
	{
		if(currentCutscene != null) currentCutscene.resumeCutscene();
	}

	public function skipCutscene():Void
	{
		var queue:CutsceneQueue = currentCutsceneQueue;
		var cutscene:Cutscene = currentCutscene;
		if(queue == null || cutscene == null) return;

		cutscene.skipCutscene();
		if(queue.playing) queue.endQueue();
	}

	public function restartCutscene():Void
	{
		if(currentCutscene != null) currentCutscene.restartCutscene();
	}

	/**
	 * Ends whatever is playing, for the end of the song (nothing it would do then is done).
	 */
	public function destroy():Void
	{
		var queue:CutsceneQueue = currentCutsceneQueue;
		currentCutsceneQueue = null;
		if(queue != null && queue.playing)
		{
			if(queue.onCutsceneQueueEnded != null) queue.onCutsceneQueueEnded.removeAll();
			// (the song is left: scripts can't keep it going)
			queue.finishQueue();
		}
		autoPlayQueues.clear();
	}

	/**
	 * Tells the song's scripts about something that happens to a queue or a cutscene (modules, the song, the stage... can cancel it),
	 * then the queue itself (0.9 Preview 5's `CutscenePlayer.dispatchEvent`).
	 */
	public function dispatchEvent(event:funkin.modding.events.ScriptEvent, finish:Bool = true):Void
	{
		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.active) backend.VSliceScripts.dispatch(event);
		else
		#end
		callEvent(event);
		if(finish) event.finish();
	}

	/**
	 * The queue the event is about (or the one playing) gets it.
	 */
	public function callEvent(event:funkin.modding.events.ScriptEvent):Void
	{
		var queue:CutsceneQueue = Std.isOfType(event, funkin.modding.events.ScriptEvent.CutsceneQueueScriptEvent)
			? cast(event, funkin.modding.events.ScriptEvent.CutsceneQueueScriptEvent).queue : currentCutsceneQueue;
		if(queue != null) queue.receive(event);
	}
}
