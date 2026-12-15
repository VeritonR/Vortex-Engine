package funkin.ui;

import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import funkin.Conductor;
import funkin.modding.events.ScriptEvent;
import funkin.modding.events.ScriptEventType as Event;
import flixel.FlxState;

/** The native 0.9 state base used by compiled mod screens. */
@:keep
class MusicBeatState extends flixel.addons.transition.FlxTransitionableState
{
	public var leftWatermarkText:FlxText;
	public var rightWatermarkText:FlxText;
	public var conductorInUse(get, set):Conductor;
	var conductor:Conductor;
	function get_conductorInUse():Conductor return conductor == null ? Conductor.instance : conductor;
	function set_conductorInUse(value:Conductor):Conductor return conductor = value;
	public var controls(get, never):backend.Controls;
	function get_controls():backend.Controls return backend.Controls.instance;

	public function new()
	{
		super();
		subStateOpened.add(onOpenSubStateComplete);
		subStateClosed.add(onCloseSubStateComplete);
	}

	override function create():Void
	{
		super.create();
		createWatermarkText();
		Conductor.beatHit.add(onBeat);
		Conductor.stepHit.add(onStep);
		dispatchEvent(new ScriptEvent(Event.STATE_CREATE));
	}

	function createWatermarkText():Void
	{
		leftWatermarkText = BeatScreen.watermark(this, false, FullScreenScaleMode.gameNotchSize.x);
		rightWatermarkText = BeatScreen.watermark(this, true, -FullScreenScaleMode.gameNotchSize.x);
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
		if(funkin.util.FlxStateUtil.cancelTransitionAtTop(this))
		{
			flixel.addons.transition.FlxTransitionableState.skipNextTransIn = false;
			flixel.addons.transition.FlxTransitionableState.skipNextTransOut = false;
		}
		if(funkin.util.FlxStateUtil.hasSubState(this, true))
		{
			funkin.util.FlxStateUtil.openSubStateAtTop(target, this);
			return;
		}
		super.openSubState(target);
	}
	override public function closeSubState():Void
	{
		if(allow(new SubStateScriptEvent(Event.SUBSTATE_CLOSE_BEGIN, subState, true))) super.closeSubState();
	}
	function onOpenSubStateComplete(target:FlxSubState):Void
		dispatchEvent(new SubStateScriptEvent(Event.SUBSTATE_OPEN_END, target, false));
	function onCloseSubStateComplete(target:FlxSubState):Void
		dispatchEvent(new SubStateScriptEvent(Event.SUBSTATE_CLOSE_END, target, false));

	public function refresh():Void backend.MusicBeatState.ZIndexSort.refresh(this);
	public var default_trans_isTransitioning = false;
	override public function transitionIn():Void
	{
		default_trans_isTransitioning = hasTransIn;
		super.transitionIn();
	}
	override public function transitionOut(?onComplete:Void->Void):Void
	{
		default_trans_isTransitioning = hasTransOut;
		super.transitionOut(onComplete);
	}
	override function finishTransIn():Void
	{
		if(funkin.util.FlxStateUtil.hasSubState(this)) funkin.util.FlxStateUtil.closeTransitionAtTop(this);
		else super.finishTransIn();
		default_trans_isTransitioning = false;
	}
	override function finishTransOut():Void
	{
		super.finishTransOut();
		default_trans_isTransitioning = false;
	}
}

class BeatScreen
{
	public static function watermark(screen:FlxState, right:Bool, x:Float):FlxText
	{
		var text = new FlxText(x, FlxG.height - 18, FlxG.width, '', 12);
		#if HSCRIPT_ALLOWED hxc.HxcRuntime.setExtra(text, 'zIndex', 100000); #end
		text.scrollFactor.set(0, 0);
		text.setFormat(funkin.assets.Paths.font('ui/fonts/VCR OSD Mono'), 16, FlxColor.WHITE,
			right ? RIGHT : LEFT, OUTLINE, FlxColor.BLACK);
		screen.add(text);
		return text;
	}
}
