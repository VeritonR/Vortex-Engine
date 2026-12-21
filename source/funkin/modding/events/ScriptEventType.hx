package funkin.modding.events;

/**
 * Names of the events scripts receive. On V-Slice this is an enum of texts, here they're regular variables so scripts can read them.
 */
class ScriptEventType
{
	public static var CREATE:String = 'CREATE';
	public static var DESTROY:String = 'DESTROY';
	public static var ADDED:String = 'ADDED';
	public static var UPDATE:String = 'UPDATE';
	public static var PAUSE:String = 'PAUSE';
	public static var RESUME:String = 'RESUME';
	// (V-Slice's own names: scripts compare `event.type` with them as text too)
	public static var SONG_BEAT_HIT:String = 'SONG_BEAT_HIT';
	public static var SONG_STEP_HIT:String = 'SONG_STEP_HIT';
	public static var NOTE_INCOMING:String = 'NOTE_INCOMING';
	public static var NOTE_HIT:String = 'NOTE_HIT';
	public static var NOTE_MISS:String = 'NOTE_MISS';
	public static var NOTE_HOLD_HIT:String = 'NOTE_HOLD_HIT';
	public static var NOTE_HOLD_DROP:String = 'NOTE_HOLD_DROP';
	public static var NOTE_GHOST_MISS:String = 'NOTE_GHOST_MISS';
	public static var SONG_EVENT:String = 'SONG_EVENT';
	public static var CUSTOM_EVENT:String = 'CUSTOM_EVENT';
	public static var SONG_START:String = 'SONG_START';
	public static var SONG_END:String = 'SONG_END';
	public static var COUNTDOWN_START:String = 'COUNTDOWN_START';
	public static var COUNTDOWN_STEP:String = 'COUNTDOWN_STEP';
	public static var COUNTDOWN_END:String = 'COUNTDOWN_END';
	public static var GAME_OVER:String = 'GAME_OVER';
	public static var SONG_RETRY:String = 'SONG_RETRY';
	public static var SONG_LOADED:String = 'SONG_LOADED';
	public static var STATE_CHANGE_BEGIN:String = 'STATE_CHANGE_BEGIN';
	public static var STATE_CHANGE_END:String = 'STATE_CHANGE_END';
	public static var SUBSTATE_OPEN_BEGIN:String = 'SUBSTATE_OPEN_BEGIN';
	public static var SUBSTATE_OPEN_END:String = 'SUBSTATE_OPEN_END';
	public static var SUBSTATE_CLOSE_BEGIN:String = 'SUBSTATE_CLOSE_BEGIN';
	public static var SUBSTATE_CLOSE_END:String = 'SUBSTATE_CLOSE_END';
	public static var FOCUS_LOST:String = 'FOCUS_LOST';
	public static var FOCUS_GAINED:String = 'FOCUS_GAINED';
	public static var STATE_CREATE:String = 'STATE_CREATE';
	public static var KEY_DOWN:String = 'KEY_DOWN'; //(V-Slice has these two and never sends them either)
	public static var KEY_UP:String = 'KEY_UP';

	// Dialogues
	public static var DIALOGUE_START:String = 'DIALOGUE_START';
	public static var DIALOGUE_LINE:String = 'DIALOGUE_LINE';
	public static var DIALOGUE_COMPLETE_LINE:String = 'DIALOGUE_COMPLETE_LINE';
	public static var DIALOGUE_SKIP:String = 'DIALOGUE_SKIP';
	public static var DIALOGUE_END:String = 'DIALOGUE_END';
	public static var DIALOGUE_TYPING:String = 'DIALOGUE_TYPING'; //(0.9: a letter of the line was typed)
	public static var DIALOGUE_TYPING_COMPLETE:String = 'DIALOGUE_TYPING_COMPLETE'; //(0.9: the whole line is typed)

	// Cutscenes (0.9: funkin.play.cutscene.Cutscene, dialogues included; 0.9 sends these where 0.8 sent DIALOGUE_START/SKIP/END)
	public static var CUTSCENE_START:String = 'CUTSCENE_START';
	public static var CUTSCENE_NEXT:String = 'CUTSCENE_NEXT';
	public static var CUTSCENE_PAUSE:String = 'CUTSCENE_PAUSE';
	public static var CUTSCENE_RESUME:String = 'CUTSCENE_RESUME';
	public static var CUTSCENE_SKIP:String = 'CUTSCENE_SKIP';
	public static var CUTSCENE_RESTART:String = 'CUTSCENE_RESTART';
	public static var CUTSCENE_END:String = 'CUTSCENE_END';

	// A queue of cutscenes (0.9 Preview 5: funkin.play.cutscene.CutsceneQueue). Cancelable: the queue doesn't start, go on or end then
	public static var CUTSCENE_QUEUE_START:String = 'CUTSCENE_QUEUE_START';
	public static var CUTSCENE_QUEUE_CYCLE:String = 'CUTSCENE_QUEUE_CYCLE';
	public static var CUTSCENE_QUEUE_END:String = 'CUTSCENE_QUEUE_END';

	// The Freeplay menu and Character Select
	public static var CAPSULE_SELECTED:String = 'CAPSULE_SELECTED';
	public static var DIFFICULTY_SWITCH:String = 'DIFFICULTY_SWITCH';
	public static var SONG_SELECTED:String = 'SONG_SELECTED';
	public static var FREEPLAY_INTRO:String = 'FREEPLAY_INTRO';
	public static var FREEPLAY_OUTRO:String = 'FREEPLAY_OUTRO';
	public static var FREEPLAY_CLOSE:String = 'FREEPLAY_CLOSE';
	public static var FREEPLAY_NEW_RANK:String = 'FREEPLAY_NEW_RANK'; //(0.9: a song got a better rank, coming back from it)
	public static var FREEPLAY_RANK_SLAM:String = 'FREEPLAY_RANK_SLAM'; //(0.9: the new rank slams down on its capsule)
	public static var FREEPLAY_CAPSULE_SLAM:String = 'FREEPLAY_CAPSULE_SLAM'; //(0.9: the whole capsule slams down)
	public static var CHARACTER_SELECTED:String = 'CHARACTER_SELECTED';
	public static var CHARACTER_DESELECTED:String = 'CHARACTER_DESELECTED';
	public static var CHARACTER_CONFIRMED:String = 'CHARACTER_CONFIRMED';

	/**
	 * Function of a scripted class that receives each event.
	 */
	public static var callbacks:Map<String, String> = [
		'CREATE' => 'onCreate',
		'ADDED' => 'onAdd',
		'DESTROY' => 'onDestroy',
		'UPDATE' => 'onUpdate',
		'PAUSE' => 'onPause',
		'RESUME' => 'onResume',
		'SONG_BEAT_HIT' => 'onBeatHit',
		'SONG_STEP_HIT' => 'onStepHit',
		// (the names these had here before)
		'BEAT_HIT' => 'onBeatHit',
		'STEP_HIT' => 'onStepHit',
		'NOTE_INCOMING' => 'onNoteIncoming',
		'NOTE_HIT' => 'onNoteHit',
		'NOTE_MISS' => 'onNoteMiss',
		'NOTE_HOLD_HIT' => 'onNoteHoldHit',
		'NOTE_HOLD_DROP' => 'onNoteHoldDrop',
		'NOTE_GHOST_MISS' => 'onNoteGhostMiss',
		'SONG_EVENT' => 'onSongEvent',
		'CUSTOM_EVENT' => 'onCustomEvent',
		'SONG_START' => 'onSongStart',
		'SONG_END' => 'onSongEnd',
		'COUNTDOWN_START' => 'onCountdownStart',
		'COUNTDOWN_STEP' => 'onCountdownStep',
		'COUNTDOWN_END' => 'onCountdownEnd',
		'GAME_OVER' => 'onGameOver',
		'SONG_RETRY' => 'onSongRetry',
		'SONG_LOADED' => 'onSongLoaded',
		'STATE_CHANGE_BEGIN' => 'onStateChangeBegin',
		'STATE_CHANGE_END' => 'onStateChangeEnd',
		'SUBSTATE_OPEN_BEGIN' => 'onSubStateOpenBegin',
		'SUBSTATE_OPEN_END' => 'onSubStateOpenEnd',
		'SUBSTATE_CLOSE_BEGIN' => 'onSubStateCloseBegin',
		'SUBSTATE_CLOSE_END' => 'onSubStateCloseEnd',
		'STATE_CREATE' => 'onStateCreate',
		'FOCUS_LOST' => 'onFocusLost',
		'FOCUS_GAINED' => 'onFocusGained',
		'KEY_DOWN' => 'onKeyDown',
		'KEY_UP' => 'onKeyUp',
		'DIALOGUE_START' => 'onDialogueStart',
		'DIALOGUE_LINE' => 'onDialogueLine',
		'DIALOGUE_COMPLETE_LINE' => 'onDialogueCompleteLine',
		'DIALOGUE_SKIP' => 'onDialogueSkip',
		'DIALOGUE_END' => 'onDialogueEnd',
		'DIALOGUE_TYPING' => 'onDialogueTyping',
		'DIALOGUE_TYPING_COMPLETE' => 'onDialogueTypingComplete',
		'CUTSCENE_START' => 'onCutsceneStart',
		'CUTSCENE_NEXT' => 'onCutsceneNext',
		'CUTSCENE_PAUSE' => 'onCutscenePause',
		'CUTSCENE_RESUME' => 'onCutsceneResume',
		'CUTSCENE_SKIP' => 'onCutsceneSkip',
		'CUTSCENE_RESTART' => 'onCutsceneRestart',
		'CUTSCENE_END' => 'onCutsceneEnd',
		'CUTSCENE_QUEUE_START' => 'onCutsceneQueueStart',
		'CUTSCENE_QUEUE_CYCLE' => 'onCutsceneQueueCycled',
		'CUTSCENE_QUEUE_END' => 'onCutsceneQueueEnd',
		'CAPSULE_SELECTED' => 'onCapsuleSelected',
		'DIFFICULTY_SWITCH' => 'onDifficultySwitch',
		'SONG_SELECTED' => 'onSongSelected',
		'FREEPLAY_INTRO' => 'onFreeplayIntroDone',
		'FREEPLAY_OUTRO' => 'onFreeplayOutro',
		'FREEPLAY_CLOSE' => 'onFreeplayClose',
		'FREEPLAY_NEW_RANK' => 'onCapsuleNewRank',
		'FREEPLAY_RANK_SLAM' => 'onRankSlam',
		'FREEPLAY_CAPSULE_SLAM' => 'onCapsuleSlam',
		'CHARACTER_SELECTED' => 'onCharacterSelect',
		'CHARACTER_DESELECTED' => 'onCharacterDeselect',
		'CHARACTER_CONFIRMED' => 'onCharacterConfirm'
	];
}
