package funkin.ui.transition;

import flixel.FlxState;
import flixel.FlxSubState;

/**
 * V-Slice 0.9's way of going to another screen (`Transition.switchState(() -> new MyState(), {transition: Throbber})`), with the
 * files it needs loaded on the way. Here the screens change the engine's way, with its own transition: `None` skips it, and the
 * files are loaded when they're used (`assetQuery` isn't needed).
 */
class Transition
{
	/** What a screen that needs nothing loaded ahead gives as `assetQuery`. */
	public static final NO_ASSETS:Dynamic->Array<Dynamic> = function(_) return [];

	public static function isTransitionActive():Bool return false;
	public static function cancelActiveTransition():Void {}
	public static function queryAssets(type:Dynamic):Array<Dynamic> return [];

	/** Goes to another screen: `targetState` is it, or a function that makes it. */
	public static function switchState(targetState:Dynamic, ?params:Dynamic):Void
	{
		var state:FlxState = make(targetState);
		if(state == null) return;
		prepare(params, state);
		backend.MusicBeatState.switchState(state);
	}

	/** Opens a screen over the current one: `targetSubState` is it, or a function that makes it. */
	public static function openSubState(targetSubState:Dynamic, ?params:Dynamic):Void
	{
		var subState:FlxState = make(targetSubState);
		if(subState == null || !Std.isOfType(subState, FlxSubState)) return;
		prepare(params, subState);
		var host:FlxState = FlxG.state;
		while(host.subState != null) host = host.subState;
		host.openSubState(cast subState);
	}

	/** Opens a song: `playStateParams` are V-Slice's (`targetSong`, `targetDifficulty`, `targetVariation`...). */
	public static function openPlayState(playStateParams:Dynamic, ?transitionParams:Dynamic, asSubState:Bool = false, ?allowCustomTransitions:Bool = true):Void
	{
		var stopMusic:Bool = (transitionParams != null && transitionParams.shouldStopMusic == true);
		skipIfNone(transitionParams);
		states.LoadingState.loadPlayState(playStateParams, stopMusic, asSubState);
	}

	/**
	 * The transition of a song's loading screen by its name (`Song.getLoadingScreenType()`), like 0.9's: "funkay", "black",
	 * "throbber", "none", "sticker" (with the song's sticker pack), any other a scripted loading screen of that name. The engine
	 * opens songs with its own loading screen, which follows "black", "throbber" (see `states.LoadingState.darkScreen()`) and "none"
	 * (see `states.FreeplayStateVslice.startSong()`).
	 */
	public static function resolveSongTransition(requestedScreen:String, ?song:Dynamic, ?difficulty:String, ?variation:String, ?fadeIn:FadeType, ?fadeOut:FadeType):TransitionType
	{
		if(fadeIn == null) fadeIn = FadeType.None;
		if(fadeOut == null) fadeOut = FadeType.None;
		var name:String = (requestedScreen != null) ? StringTools.trim(requestedScreen) : '';
		return switch(name.toLowerCase())
		{
			case 'funkay' | 'funkayloadingstate' | 'loading' | 'loadingscreen': TransitionType.LoadingScreen(fadeIn, fadeOut);
			case 'black' | 'blackscreen' | 'default' | '': TransitionType.BlackScreen(fadeIn, fadeOut);
			case 'throbber' | 'blackwiththrobber': TransitionType.BlackWithThrobber(fadeIn, fadeOut);
			case 'none': TransitionType.None;
			case 'sticker':
				var pack:String = null;
				try
				{
					var songDifficulty:Dynamic = (song != null) ? song.getDifficulty(difficulty, variation) : null;
					if(songDifficulty != null) pack = songDifficulty.stickerPack;
				}
				catch(e:Dynamic) {}
				TransitionType.Sticker((pack != null) ? pack : 'default');
			default: TransitionType.Custom(name, fadeIn, fadeOut);
		}
	}

	// A screen from what scripts give: the screen, or a function that makes it (0.9's `NextState`)
	static function make(target:Dynamic):FlxState
	{
		if(target == null) return null;
		if(Reflect.isFunction(target)) target = Reflect.callMethod(null, target, []);
		return Std.isOfType(target, FlxState) ? cast target : null;
	}

	static function prepare(params:Dynamic, state:FlxState):Void
	{
		if(params == null) return;
		if(params.shouldStopMusic == true && FlxG.sound.music != null) FlxG.sound.music.stop();
		skipIfNone(params);
		var onConstruct:Dynamic = params.onConstruct;
		if(Reflect.isFunction(onConstruct)) onConstruct(state);
	}

	// (the transition `None`: straight to the screen)
	static function skipIfNone(params:Dynamic):Void
	{
		if(params == null || params.transition == null) return;
		var type:Dynamic = params.transition;
		if(Reflect.isEnumValue(type) && Type.enumConstructor(type) == 'None')
		{
			flixel.addons.transition.FlxTransitionableState.skipNextTransIn = true;
			flixel.addons.transition.FlxTransitionableState.skipNextTransOut = true;
		}
	}
}

/** The kinds of transitions of 0.9 (only `None` changes something here, see `Transition`). */
enum TransitionType
{
	LoadingScreen(fadeIn:FadeType, fadeOut:FadeType);
	BlackScreen(fadeIn:FadeType, fadeOut:FadeType);
	None;
	BlackWithThrobber(fadeIn:FadeType, fadeOut:FadeType);
	Throbber;
	Sticker(stickerPack:String);
	Custom(name:String, fadeIn:FadeType, fadeOut:FadeType);
}

enum TransitionTarget
{
	State(nextState:Dynamic);
	SubState(subState:Dynamic);
}

enum FadeType
{
	None;
	Fade(dir:String, ?duration:Float);
	DiamondTile;
	CircleTile;
	SquareTile;
}

/** The directions of a fade (0.9's `FadeDirection`). */
class FadeDirection
{
	public static final North:String = 'North';
	public static final NorthEast:String = 'NorthEast';
	public static final NorthWest:String = 'NorthWest';
	public static final South:String = 'South';
	public static final SouthEast:String = 'SouthEast';
	public static final SouthWest:String = 'SouthWest';
	public static final East:String = 'East';
	public static final West:String = 'West';
}
