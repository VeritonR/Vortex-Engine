package backend;

import flixel.FlxSubState;

class MusicBeatSubstate extends FlxSubState
{
	/**
	 * Sorts what's on the state by `zIndex` again (V-Slice's), for scripts that give their things a layer.
	 */
	public function refresh():Void backend.MusicBeatState.ZIndexSort.refresh(this);

	/**
	 * V-Slice's: the conductor this state goes by (the game's own unless a script gives it another). Scripts of states made by
	 * mods use it, some through its getter (`get_conductorInUse().update()`, SKYREBORN's gallery).
	 */
	@:keep public var conductorInUse(get, set):funkin.Conductor;
	var _conductorInUse:funkin.Conductor = null;
	@:keep public function get_conductorInUse():funkin.Conductor
		return (_conductorInUse != null) ? _conductorInUse : funkin.Conductor.instance;
	@:keep public function set_conductorInUse(value:funkin.Conductor):funkin.Conductor
		return _conductorInUse = value;

	// V-Slice's touch controls of its states (scripts and its classes for phones use them): see funkin.mobile.ui.StateTouchParts
	public var hitbox:Null<funkin.mobile.ui.FunkinHitbox>;
	public var backButton:Null<funkin.mobile.ui.FunkinBackButton>;
	public var camControls:Null<funkin.graphics.FunkinCamera>;

	public function addHitbox(visible:Bool = true, initInput:Bool = true, ?schemeOverride:String, ?directionsOverride:Array<Int>,
			?colorsOverride:Array<flixel.util.FlxColor>):Void
	{
		camControls = funkin.mobile.ui.StateTouchParts.camera(camControls);
		hitbox = funkin.mobile.ui.StateTouchParts.hitbox(this, hitbox, camControls, visible, initInput, schemeOverride, directionsOverride, colorsOverride);
	}

	public function addBackButton(?xPos:Float = 0, ?yPos:Float = 0, ?color:flixel.util.FlxColor = flixel.util.FlxColor.WHITE,
			?confirmCallback:Void->Void = null, ?restOpacity:Float = 0.3, ?instant:Bool = false):Void
	{
		camControls = funkin.mobile.ui.StateTouchParts.camera(camControls);
		backButton = funkin.mobile.ui.StateTouchParts.backButton(this, backButton, camControls, xPos, yPos, color, confirmCallback, restOpacity, instant);
	}

	public function new()
	{
		super();
	}

	override function destroy()
	{
		super.destroy();
		funkin.mobile.ui.StateTouchParts.removeCamera(camControls);
		camControls = null;
	}

	private var curSection:Int = 0;
	private var stepsToDo:Int = 0;

	private var lastBeat:Float = 0;
	private var lastStep:Float = 0;

	private var curStep:Int = 0;
	private var curBeat:Int = 0;

	private var curDecStep:Float = 0;
	private var curDecBeat:Float = 0;
	private var controls(get, never):Controls;

	inline function get_controls():Controls
		return Controls.instance;

	override function update(elapsed:Float)
	{
		//everyStep();
		if(!persistentUpdate) MusicBeatState.timePassedOnState += elapsed;
		var oldStep:Int = curStep;

		updateCurStep();
		updateBeat();

		if (oldStep != curStep)
		{
			if(curStep > 0)
			{
				stepHit();
				#if HSCRIPT_ALLOWED backend.VSliceScripts.menuStep(this, curBeat, curStep); #end
			}

			if(PlayState.SONG != null)
			{
				if (oldStep < curStep)
					updateSection();
				else
					rollbackSection();
			}
		}

		var timedMembers = backend.FrameProfile.updateMembers(cast this, elapsed); //(only on a test run that measures, like in PlayState)
		super.update(elapsed);
		backend.FrameProfile.restore(timedMembers);
	}

	private function updateSection():Void
	{
		if(stepsToDo < 1) stepsToDo = Math.round(getBeatsOnSection() * 4);
		while(curStep >= stepsToDo)
		{
			curSection++;
			var beats:Float = getBeatsOnSection();
			stepsToDo += Math.round(beats * 4);
			sectionHit();
		}
	}

	private function rollbackSection():Void
	{
		if(curStep < 0) return;

		var lastSection:Int = curSection;
		curSection = 0;
		stepsToDo = 0;
		for (i in 0...PlayState.SONG.notes.length)
		{
			if (PlayState.SONG.notes[i] != null)
			{
				stepsToDo += Math.round(getBeatsOnSection() * 4);
				if(stepsToDo > curStep) break;
				
				curSection++;
			}
		}

		if(curSection > lastSection) sectionHit();
	}

	private function updateBeat():Void
	{
		curBeat = Math.floor(curStep / 4);
		curDecBeat = curDecStep/4;
	}

	private function updateCurStep():Void
	{
		var lastChange = Conductor.getBPMFromSeconds(Conductor.songPosition);

		var shit = ((Conductor.songPosition - ClientPrefs.data.noteOffset) - lastChange.songTime) / lastChange.stepCrochet;
		curDecStep = lastChange.stepTime + shit;
		curStep = lastChange.stepTime + Math.floor(shit);
	}

	public function stepHit():Void
	{
		if (curStep % 4 == 0)
			beatHit();
	}

	public function beatHit():Void
	{
		//do literally nothing dumbass
	}
	
	public function sectionHit():Void
	{
		//yep, you guessed it, nothing again, dumbass
	}
	
	function getBeatsOnSection()
	{
		var val:Null<Float> = 4;
		if(PlayState.SONG != null && PlayState.SONG.notes[curSection] != null) val = PlayState.SONG.notes[curSection].sectionBeats;
		return val == null ? 4 : val;
	}
}
