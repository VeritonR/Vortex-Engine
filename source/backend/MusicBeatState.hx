package backend;

import flixel.FlxState;
import backend.PsychCamera;

class MusicBeatState extends FlxState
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

	private var curSection:Int = 0;
	private var stepsToDo:Int = 0;

	private var curStep:Int = 0;
	private var curBeat:Int = 0;

	private var curDecStep:Float = 0;
	private var curDecBeat:Float = 0;
	public var controls(get, never):Controls;
	private function get_controls()
	{
		return Controls.instance;
	}

	var _psychCameraInitialized:Bool = false;

	public var variables:Map<String, Dynamic> = new Map<String, Dynamic>();
	public static function getVariables()
		return getState().variables;

	/**
	 * Older versions kept what Lua made (`modchartSprites`, `modchartTexts`) apart from the variables of `setVar()`, and scripts
	 * gave a sprite and a variable the same tag (a video's sprite and the video). The objects put in those maps (see
	 * `psychlua.LegacyCompat.VariablesView`) stay in `variables`, where Lua's functions find them; a variable given the same tag is
	 * kept here, where `getVar()` finds it.
	 */
	public var legacyObjects:Map<String, Dynamic> = [];
	public var legacyVariables:Map<String, Dynamic> = [];

	/**
	 * `setVar()`: a variable, apart from the sprite of the same tag an older version's script put in `modchartSprites`.
	 */
	public static function setVariable(name:String, value:Dynamic):Void
	{
		var state:MusicBeatState = getState();
		if(state.legacyObjects.exists(name))
		{
			var object:Dynamic = state.legacyObjects.get(name);
			if(state.variables.get(name) == object && value != object)
			{
				state.legacyVariables.set(name, value);
				return;
			}
			state.legacyObjects.remove(name);
		}
		state.legacyVariables.remove(name);
		state.variables.set(name, value);
	}

	/**
	 * `getVar()`: a variable, the one of a tag that's also an older version's sprite (see `setVariable()`).
	 */
	public static function getVariable(name:String):Dynamic
	{
		var state:MusicBeatState = getState();
		if(state.legacyVariables.exists(name)) return state.legacyVariables.get(name);
		return state.variables.get(name);
	}

	/**
	 * `removeVar()`: takes a variable away. False if there was none.
	 */
	public static function removeVariable(name:String):Bool
	{
		var state:MusicBeatState = getState();
		if(state.legacyVariables.remove(name)) return true;
		return state.variables.remove(name);
	}

	override function create() {
		var skip:Bool = FlxTransitionableState.skipNextTransOut;
		#if MODS_ALLOWED Mods.updatedOnState = false; #end

		if(!_psychCameraInitialized) initPsychCamera();

		super.create();

		if(!skip) {
			openSubState(new CustomFadeTransition(0.5, true));
		}
		FlxTransitionableState.skipNextTransOut = false;
		timePassedOnState = 0;
	}

	public function initPsychCamera():PsychCamera
	{
		var camera = new PsychCamera();
		FlxG.cameras.reset(camera);
		FlxG.cameras.setDefaultDrawTarget(camera, true);
		_psychCameraInitialized = true;
		//trace('initialized psych camera ' + Sys.cpuTime());
		return camera;
	}

	#if HSCRIPT_ALLOWED
	// The modules of V-Slice mods are told about every menu on V-Slice. The ones here either do that their own way (the main menu,
	// Freeplay, the credits, the results) or are only opened, updated and closed for them, which is done from here
	var _menuScripts:Int = 0; //0: not looked at yet, 1: running, -1: not one of those menus, 2: given by the menu before (see below)

	/**
	 * This state was made by a script of a mod and opened from a menu that had the mods' modules running: they go on here
	 * (see `VSliceScripts.endMenu()`), told it's open on its first update.
	 */
	public function takeMenuScripts():Void
		_menuScripts = 2;

	/**
	 * Loads the mods' scripts while the menu is being made, for the things of it that are made by script classes (V-Slice 0.9's
	 * Character Select characters). They're told the menu is open on its first update, like always.
	 */
	function startMenuScriptsNow():Void
	{
		if(_menuScripts != 0 || states.LoadingState.isBusy() || !runsMenuScripts()) return;
		backend.VSliceScripts.startMenu(this, true, true);
		_menuScripts = 2;
	}

	function runsMenuScripts():Bool
	{
		return Std.isOfType(this, states.TitleState) || Std.isOfType(this, states.StoryMenuState) || Std.isOfType(this, states.FreeplayState)
			|| Std.isOfType(this, states.CharacterSelectState) || Std.isOfType(this, options.OptionsState)
			|| Std.isOfType(this, funkin.ui.options.OptionsState); //(V-Slice's options menu, where the mods' settings are)
	}

	#end

	override function destroy()
	{
		#if HSCRIPT_ALLOWED
		if(_menuScripts >= 1) backend.VSliceScripts.endMenu(this);
		_menuScripts = -1;
		#end
		super.destroy();
		funkin.mobile.ui.StateTouchParts.removeCamera(camControls);
		camControls = null;
	}

	public static var timePassedOnState:Float = 0;
	override function update(elapsed:Float)
	{
		#if HSCRIPT_ALLOWED
		if(states.LoadingState.isBusy())
		{
			// a song is being loaded behind the menu: its scripts wait, they'd get in the way of the loading
		}
		else if(_menuScripts == 0)
		{
			// (on its first update, when the menu is done making its things)
			_menuScripts = runsMenuScripts() ? 1 : -1;
			if(_menuScripts == 1)
			{
				backend.VSliceScripts.startMenu(this, true, true);
				backend.VSliceScripts.menuOpened(this);
			}
		}
		else if(_menuScripts == 2)
		{
			_menuScripts = 1;
			backend.VSliceScripts.menuOpened(this);
		}
		else if(_menuScripts == 1)
		{
			var began:Float = backend.FrameProfile.enabled ? haxe.Timer.stamp() : 0;
			backend.VSliceScripts.menuUpdate(elapsed);
			backend.FrameProfile.since('    modules of the menu', began);
		}
		#end

		//everyStep();
		var oldStep:Int = curStep;
		timePassedOnState += elapsed;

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

		if(FlxG.save.data != null) FlxG.save.data.fullscreen = FlxG.fullscreen;
		MenuMusic.watch(this);
		
		stagesFunc(function(stage:BaseStage) {
			stage.update(elapsed);
		});

		var timedMembers = backend.FrameProfile.updateMembers(cast this, elapsed); //(only on a test run that measures, like in PlayState)
		super.update(elapsed);
		backend.FrameProfile.restore(timedMembers);
	}

	override function draw():Void
	{
		if(!backend.FrameProfile.drawMembers(this)) super.draw();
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

		var lastSection = curSection;
		var position = SectionTiming.atStep(curStep);
		curSection = position.section;
		stepsToDo = position.end;
		if(curSection > lastSection) sectionHit();
	}

	private function updateBeat():Void
	{
		curBeat = Math.floor(curStep / 4);
		curDecBeat = curDecStep/4;
	}

	private function updateCurStep():Void
	{
		// Choose the tempo at the song time, then apply the input offset.
		var change = Conductor.changeAtTime(Conductor.songPosition);
		var time = Conductor.songPosition - ClientPrefs.data.noteOffset;
		var firstStep = change == null ? 0 : change.stepTime;
		var steps = change == null ? time / Conductor.stepCrochet : (time - change.songTime) / change.stepCrochet;
		curDecStep = firstStep + steps;
		curStep = firstStep + Math.floor(steps);
	}

	/**
	 * If a screen was asked for already and is on its way (its transition playing): the ones asked for after it are left out until it
	 * opens. A mod whose animation ends on the way (SKYREBORN's gallery button, with ESC pressed while it fades) asked for a second one,
	 * and the game went to two screens at once (the first one's leftovers on the second, or a crash).
	 */
	public static var switching(default, null):Bool = false;
	static var watchingSwitches:Bool = false;
	static var switchAskedAt:Float = 0;

	static function startSwitch():Bool
	{
		if(!watchingSwitches)
		{
			watchingSwitches = true;
			// (cleared before the new screen is made: one that sends somewhere else right away when it opens still can)
			FlxG.signals.preStateCreate.add(function(_)
			{
				switching = false;
				// (the fade that was leaving was cut by a script that opened another screen: where it was going to stayed, and the next
				// fade, even the one of a screen that opens, went there)
				CustomFadeTransition.finishCallback = null;
			});
		}
		// (one that never opened, its transition cut by something else, doesn't keep every screen out after it)
		var now:Float = haxe.Timer.stamp();
		if(switching && now - switchAskedAt < 3) return false;
		switching = true;
		switchAskedAt = now;
		return true;
	}

	@:keep public static function switchStateByName(name:String, ?args:Array<Dynamic>):Bool
	{
		var next = psychlua.StateScripts.makeState(name, args);
		if(next == null) throw 'Unknown menu "$name"';
		switchState(next);
		return true;
	}

	override function startOutro(onOutroComplete:()->Void):Void
	{
		// (`FlxG.switchState()` comes through here)
		#if HSCRIPT_ALLOWED if(backend.VSliceScripts.holdsScreen()) return; #end
		super.startOutro(onOutroComplete);
	}

	public static function switchState(nextState:FlxState = null) {
		#if HSCRIPT_ALLOWED if(backend.VSliceScripts.holdsScreen()) return; #end
		if(nextState == null) nextState = FlxG.state;
		if(!startSwitch())
		{
			backend.StepLog.add('Switching to ' + Type.getClassName(Type.getClass(nextState)) + ' was asked for while another screen was on its way: left out');
			return;
		}
		// (the Freeplay the player picked in the options: mods' own pause menus and Lua's exitSong() ask for Psych's one. Before
		// looking for a mod's own menu: the one it has for that Freeplay was missed when coming back from a song)
		if(nextState != null && Type.getClass(nextState) == states.FreeplayState && states.FreeplayState.vsliceInstead())
			nextState = new states.FreeplayStateVslice();
		#if HSCRIPT_ALLOWED
		if(nextState != FlxG.state) nextState = psychlua.StateScripts.menuFor(nextState);
		#end
		if(nextState == FlxG.state)
		{
			switching = false; //(resetState() asks for itself)
			resetState();
			return;
		}

		if(FlxTransitionableState.skipNextTransIn) FlxG.switchState(nextState);
		else startTransition(nextState);
		FlxTransitionableState.skipNextTransIn = false;
		backend.StepLog.add('Switching to ' + Type.getClassName(Type.getClass(nextState)) + ' was asked for');
	}

	public static function resetState() {
		if(!startSwitch()) return;
		#if HSCRIPT_ALLOWED
		// Psych rebuilds PlayState for a retry; V-Slice keeps it and its modules in the song.
		var play = funkin.play.PlayState.instance;
		if(play != null && FlxG.state == states.PlayState.instance) @:privateAccess play.restarting = true;
		#end
		if(FlxTransitionableState.skipNextTransIn) FlxG.resetState();
		else startTransition();
		FlxTransitionableState.skipNextTransIn = false;
	}

	// Custom made Trans in
	public static function startTransition(nextState:FlxState = null)
	{
		if(nextState == null)
			nextState = FlxG.state;

		FlxG.state.openSubState(new CustomFadeTransition(0.5, false));
		if(nextState == FlxG.state)
			CustomFadeTransition.finishCallback = function() FlxG.resetState();
		else
			CustomFadeTransition.finishCallback = function()
			{
				backend.StepLog.add('Leaving ' + Type.getClassName(Type.getClass(FlxG.state)) + ' for ' + Type.getClassName(Type.getClass(nextState)));
				FlxG.switchState(nextState);
			};
	}

	public static function getState():MusicBeatState {
		return cast (FlxG.state, MusicBeatState);
	}

	public function stepHit():Void
	{
		stagesFunc(function(stage:BaseStage) {
			stage.curStep = curStep;
			stage.curDecStep = curDecStep;
			stage.stepHit();
		});

		if(psychlua.StateScripts.hasScripts)
		{
			psychlua.StateScripts.set('curStep', curStep);
			psychlua.StateScripts.call('onStepHit');
		}

		if (curStep % 4 == 0)
			beatHit();
	}

	public var stages:Array<BaseStage> = [];
	public function beatHit():Void
	{
		//trace('Beat: ' + curBeat);
		if(psychlua.StateScripts.hasScripts)
		{
			psychlua.StateScripts.set('curBeat', curBeat);
			psychlua.StateScripts.call('onBeatHit');
		}
		stagesFunc(function(stage:BaseStage) {
			stage.curBeat = curBeat;
			stage.curDecBeat = curDecBeat;
			stage.beatHit();
		});
	}

	public function sectionHit():Void
	{
		//trace('Section: ' + curSection + ', Beat: ' + curBeat + ', Step: ' + curStep);
		stagesFunc(function(stage:BaseStage) {
			stage.curSection = curSection;
			stage.sectionHit();
		});
	}

	function stagesFunc(func:BaseStage->Void)
	{
		for (stage in stages)
			if(stage != null && stage.exists && stage.active)
				func(stage);
	}

	function getBeatsOnSection():Float return SectionTiming.beats(curSection);
}

/**
 * V-Slice's `refresh()` of its states: what's on one sorted by `zIndex` (0 for what has none), keeping the order things were added in
 * among the ones with the same one. Scripts call it after giving their things a layer.
 */
class ZIndexSort
{
	public static function refresh(group:flixel.group.FlxGroup):Void
	{
		if(group == null || group.members == null || group.members.length < 2) return;

		var order:Array<flixel.FlxBasic> = group.members.copy();
		var layers:haxe.ds.ObjectMap<flixel.FlxBasic, Float> = new haxe.ds.ObjectMap();
		for (member in order) if(member != null) layers.set(member, layerOf(member));
		haxe.ds.ArraySort.sort(order, function(a:flixel.FlxBasic, b:flixel.FlxBasic):Int
		{
			var layerA:Float = (a != null) ? layers.get(a) : 0;
			var layerB:Float = (b != null) ? layers.get(b) : 0;
			return (layerA < layerB) ? -1 : ((layerA > layerB) ? 1 : 0);
		});
		for (i in 0...order.length) group.members[i] = order[i];
	}

	static function layerOf(object:flixel.FlxBasic):Float
	{
		var value:Dynamic = null;
		try
		{
			#if HSCRIPT_ALLOWED
			value = hxc.HxcRuntime.getValue(object, 'zIndex');
			#else
			value = Reflect.getProperty(object, 'zIndex');
			#end
		}
		catch(e:Dynamic) {}
		return (Std.isOfType(value, Float) || Std.isOfType(value, Int)) ? value : 0;
	}
}

// Both the gameplay state and substates follow the same variable-length chart sections.
// Each state retains its own counters and dispatches its own sectionHit callbacks.
class SectionTiming
{
	public static function beats(index:Int):Float
	{
		var song = PlayState.SONG;
		if(song == null || song.notes == null || song.notes[index] == null) return 4;
		var value:Null<Float> = song.notes[index].sectionBeats;
		return value == null ? 4 : value;
	}

	public static function atStep(step:Int):{section:Int, end:Int}
	{
		var index = 0;
		var end = 0;
		var notes = PlayState.SONG.notes;
		for(i in 0...notes.length)
		{
			if(notes[i] == null) continue;
			end += Math.round(beats(index) * 4);
			if(end > step) break;
			index++;
		}
		return {section:index, end:end};
	}
}
