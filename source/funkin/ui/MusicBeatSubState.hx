package funkin.ui;

import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import funkin.Conductor;
import funkin.modding.events.ScriptEvent;
import funkin.modding.events.ScriptEventType as Event;
import funkin.ui.MusicBeatState.BeatScreen;

/** The native 0.9 substate base used by compiled mod screens. */
@:keep
class MusicBeatSubState extends FlxSubState
{
	public var leftWatermarkText:FlxText;
	public var rightWatermarkText:FlxText;
	public var conductorInUse(get, set):Conductor;
	var conductor:Conductor;
	function get_conductorInUse():Conductor return conductor == null ? Conductor.instance : conductor;
	function set_conductorInUse(value:Conductor):Conductor return conductor = value;
	public var controls(get, never):backend.Controls;
	function get_controls():backend.Controls return backend.Controls.instance;

	public function new(bgColor:FlxColor = FlxColor.TRANSPARENT)
	{
		super(bgColor);
		subStateOpened.add(onOpenSubStateComplete);
		subStateClosed.add(onCloseSubStateComplete);
	}

	override function create():Void
	{
		super.create();
		createWatermarkText();
		Conductor.beatHit.add(onBeat);
		Conductor.stepHit.add(onStep);
	}

	function createWatermarkText():Void
	{
		leftWatermarkText = BeatScreen.watermark(this, false, 0);
		rightWatermarkText = BeatScreen.watermark(this, true, 0);
	}

	override function destroy():Void
	{
		Conductor.beatHit.remove(onBeat);
		Conductor.stepHit.remove(onStep);
		super.destroy();
	}

	public function dispatchEvent(event:ScriptEvent, finish:Bool = true):Void
	{
		funkin.modding.module.ModuleHandler.callEvent(event);
		if(finish) event.finish();
	}

	function allow(event:ScriptEvent):Bool
	{
		dispatchEvent(event, false);
		var allowed = !event.eventCanceled;
		event.finish();
		return allowed;
	}

	function onBeat():Void beatHit();
	function onStep():Void stepHit();
	public function beatHit():Bool return timeEvent(Event.SONG_BEAT_HIT);
	public function stepHit():Bool return timeEvent(Event.SONG_STEP_HIT);
	function timeEvent(type:String):Bool
	{
		if(subState != null && !persistentUpdate) return false;
		return allow(new SongTimeScriptEvent(type, conductorInUse.currentBeat, conductorInUse.currentStep));
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		dispatchEvent(new UpdateScriptEvent(elapsed));
	}

	override function onFocus():Void
	{
		super.onFocus();
		dispatchEvent(new FocusScriptEvent(Event.FOCUS_GAINED));
	}

	override function onFocusLost():Void
	{
		super.onFocusLost();
		dispatchEvent(new FocusScriptEvent(Event.FOCUS_LOST));
	}

	override function startOutro(onComplete:Void->Void):Void
	{
		if(allow(new StateChangeScriptEvent(Event.STATE_CHANGE_BEGIN, null, true))) onComplete();
	}

	override public function openSubState(target:FlxSubState):Void
	{
		if(!allow(new SubStateScriptEvent(Event.SUBSTATE_OPEN_BEGIN, target, true))) return;
		super.openSubState(target);
	}
	override public function closeSubState():Void
	{
		if(allow(new SubStateScriptEvent(Event.SUBSTATE_CLOSE_BEGIN, subState, true))) super.closeSubState();
	}
	function onOpenSubStateComplete(target:FlxSubState):Void
		dispatchEvent(new SubStateScriptEvent(Event.SUBSTATE_OPEN_END, target, true));
	function onCloseSubStateComplete(target:FlxSubState):Void
		dispatchEvent(new SubStateScriptEvent(Event.SUBSTATE_CLOSE_END, target, true));

	public function refresh():Void backend.MusicBeatState.ZIndexSort.refresh(this);
	public function switchSubState(next:FlxSubState):Void
	{
		var parent = _parentState;
		close();
		if(parent != null) parent.openSubState(next);
	}
}
