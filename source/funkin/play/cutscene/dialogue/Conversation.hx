package funkin.play.cutscene.dialogue;

/**
 * What V-Slice's dialogue scripts extend: the engine's own conversation (`cutscenes.VSliceConversation`) for the one with that id,
 * with the script doing what it has its own version of (`showCurrentSpeaker()`, `setupMusic()`...) and hearing what happens on it
 * (`onDialogueLine()`...). V-Slice uses the script's conversation instead of the file's own when there's one for the id.
 */
class Conversation extends cutscenes.VSliceConversation
{
	public function new(id:String, ?params:Dynamic)
	{
		super(id, cutscenes.VSliceConversation.loadData('conversations', id));
	}

	override public function toString():String
	{
		return 'Conversation($id)';
	}

	// V-Slice's names for what the engine's does
	public function startConversation():Void start();
	public function advanceConversation():Void advance();
	//(skipConversation() and resetConversation() are the engine's own, see VSliceConversation)
	public function endOutro():Void @:privateAccess finish();
	public function refresh():Void {}

	public function pause():Void
	{
		active = false;
		pauseMusic();
	}

	public function resume():Void
	{
		active = true;
		resumeMusic();
	}

	public function pauseMusic():Void
	{
		if(music != null) music.pause();
	}

	public function resumeMusic():Void
	{
		if(music != null) music.resume();
	}

	// What scripts replace, which the engine's flow already does (an event a script cancels stops it)
	public function onCreate(event:Dynamic):Void {}
	public function onDestroy(event:Dynamic):Void {}
	public function onUpdate(event:Dynamic):Void {}
	public function onScriptEvent(event:Dynamic):Void {}
	public function onDialogueStart(event:Dynamic):Void {}
	public function onDialogueLine(event:Dynamic):Void {}
	public function onDialogueCompleteLine(event:Dynamic):Void {}
	public function onDialogueSkip(event:Dynamic):Void {}
	public function onDialogueEnd(event:Dynamic):Void {}
	// (0.9's)
	public function onDialogueTyping(event:Dynamic):Void {}
	public function onDialogueTypingComplete(event:Dynamic):Void {}
	public function onCutsceneStart(event:Dynamic):Void {}
	public function onCutsceneNext(event:Dynamic):Void {}
	public function onCutscenePause(event:Dynamic):Void {}
	public function onCutsceneResume(event:Dynamic):Void {}
	public function onCutsceneSkip(event:Dynamic):Void {}
	public function onCutsceneRestart(event:Dynamic):Void {}
	public function onCutsceneEnd(event:Dynamic):Void {}
}

class ScriptedConversation extends Conversation {}

/**
 * The steps a dialogue goes through.
 */
class ConversationState
{
	public static var Start:String = 'Start';
	public static var Opening:String = 'Opening';
	public static var Speaking:String = 'Speaking';
	public static var Idle:String = 'Idle';
	public static var Ending:String = 'Ending';
}
