package funkin.play.character;

import objects.Character;

/**
 * What V-Slice scripts get as the `animation` of a character that's a texture atlas.
 *
 * On V-Slice a texture atlas character's animations are in its `animation` like anyone else's, and scripts check them there
 * (`gf.animation.getNameList().contains('singLEFT')`, the MCM mod's "both-sing" notes). Here they're the atlas', and the character's
 * own `animation` is empty: this answers for them.
 */
@:keep
class AtlasCharacterAnimation
{
	var character:Character;

	public function new(character:Character)
	{
		this.character = character;
	}

	// "animation.onFrameChange.add(...)", "animation.onFinish.add(...)": the same signals as the character's own animations would give
	public var onFrameChange(get, never):Dynamic;
	function get_onFrameChange():Dynamic
		return backend.VSliceScripts.getAnimationSignal(character.animation, 'onFrameChange');

	public var onFinish(get, never):Dynamic;
	function get_onFinish():Dynamic
		return backend.VSliceScripts.getAnimationSignal(character.animation, 'onFinish');

	public var onLoop(get, never):Dynamic;
	function get_onLoop():Dynamic
		return backend.VSliceScripts.getAnimationSignal(character.animation, 'onLoop');

	// "animation.finishCallback = function(name) {...}", "animation.callback = ...": flixel's older way, one function at a time, still
	// there on V-Slice's. They were lost here: a mod's Boyfriend turns the keys off until his animation ends, and it never did
	public var finishCallback(get, set):Dynamic;
	function get_finishCallback():Dynamic
		return character.animation.finishCallback;
	function set_finishCallback(value:Dynamic):Dynamic
	{
		character.animation.finishCallback = value;
		if(value != null) onFinish; //(the atlas tells about its animations from now on)
		return value;
	}

	public var callback(get, set):Dynamic;
	function get_callback():Dynamic
		return character.animation.callback;
	function set_callback(value:Dynamic):Dynamic
	{
		character.animation.callback = value;
		if(value != null) onFrameChange;
		return value;
	}

	public function getNameList():Array<String>
		return character.listAnimations();

	public function exists(name:String):Bool
		return character.hasAnimation(name);

	public function getByName(name:String):Dynamic
		return exists(name) ? new AtlasCharacterAnimationState(character, name) : null;

	public function play(name:String, force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		// (the animation as it is: on V-Slice `animation.play()` doesn't go through the character's `playAnimation()`, which scripts
		// replace. Spooky's wet Sky got wet when its stage played its "drenched" this way to have it loaded early)
		if(exists(name)) character.playAnimDirect(name, force, reversed, frame);
	}

	public function pause():Void
	{
		if(character.atlas != null) character.atlas.anim.pause();
	}

	public function resume():Void
	{
		if(character.atlas != null) character.atlas.anim.resume();
	}

	public function stop():Void
	{
		pause();
	}

	public function finish():Void
	{
		character.finishAnimation();
	}

	public var name(get, never):String;
	function get_name():String
		return character.getAnimationName();

	public var finished(get, never):Bool;
	function get_finished():Bool
		return character.isAnimationFinished();

	public var paused(get, set):Bool;
	function get_paused():Bool
		return character.animPaused;
	function set_paused(value:Bool):Bool
		return character.animPaused = value;

	public var frameIndex(get, set):Int;
	function get_frameIndex():Int
		return (character.atlas != null) ? character.atlas.anim.curFrame : 0;
	function set_frameIndex(value:Int):Int
	{
		if(character.atlas != null) character.atlas.anim.curFrame = value;
		return value;
	}

	public var curAnim(get, never):Dynamic;
	function get_curAnim():Dynamic
	{
		var current:String = character.getAnimationName();
		return (current != null && current.length > 0) ? new AtlasCharacterAnimationState(character, current) : null;
	}
}

/**
 * One animation of a texture atlas character, as `animation.curAnim` / `animation.getByName()` give it to scripts.
 */
@:keep
class AtlasCharacterAnimationState
{
	var character:Character;

	public var name(default, null):String;

	public function new(character:Character, name:String)
	{
		this.character = character;
		this.name = name;
	}

	inline function isCurrent():Bool
		return character.getAnimationName() == name;

	public var finished(get, never):Bool;
	function get_finished():Bool
		return !isCurrent() || character.isAnimationFinished();

	public var paused(get, set):Bool;
	function get_paused():Bool
		return isCurrent() && character.animPaused;
	function set_paused(value:Bool):Bool
	{
		if(isCurrent()) character.animPaused = value;
		return value;
	}

	public var curFrame(get, set):Int;
	function get_curFrame():Int
		return (isCurrent() && character.atlas != null) ? character.atlas.anim.curFrame : 0;
	function set_curFrame(value:Int):Int
	{
		if(isCurrent() && character.atlas != null) character.atlas.anim.curFrame = value;
		return value;
	}

	public var numFrames(get, never):Int;
	function get_numFrames():Int
		return (isCurrent() && character.atlas != null) ? character.atlas.anim.length : 0;

	public function restart():Void
		character.playAnim(name, true);

	// (flixel's own, which scripts hold an animation with: QT Rewired's robot waits on the first frame of its entrance until its cue)
	public function pause():Void
	{
		if(isCurrent()) character.animPaused = true;
	}

	public function resume():Void
	{
		if(isCurrent()) character.animPaused = false;
	}

	public function stop():Void
		pause();

	public function play(force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
		character.playAnimDirect(name, force, reversed, frame);

	public function finish():Void
	{
		if(isCurrent()) character.finishAnimation();
	}

	// The rest of flixel's: a missing one reads as nothing, without an error, and the script quietly does the wrong thing

	public var frameRate(get, set):Float;
	function get_frameRate():Float return (character.atlas != null && character.atlas.anim != null) ? character.atlas.anim.framerate : 0;
	function set_frameRate(value:Float):Float
	{
		if(value > 0 && character.atlas != null && character.atlas.anim != null) character.atlas.anim.framerate = value;
		return value;
	}

	public var frameDuration(get, set):Float;
	function get_frameDuration():Float return (frameRate > 0) ? 1 / frameRate : 0;
	function set_frameDuration(value:Float):Float
	{
		if(value > 0) frameRate = 1 / value;
		return value;
	}

	public var delay(get, set):Float;
	function get_delay():Float return frameDuration;
	function set_delay(value:Float):Float return frameDuration = value;

	public var frames(get, never):Int;
	function get_frames():Int return numFrames;

	public var curIndex(get, set):Int;
	function get_curIndex():Int return curFrame;
	function set_curIndex(value:Int):Int return curFrame = value;

	// FlxAnimate plays the registered instance itself. Edit that instance so getByName()
	// also works before play(), without changing the loop of another pose.
	function loopInstance()
	{
		if(character.atlas == null) return null;
		if(isCurrent()) return character.atlas.anim.curInstance;
		var target = @:privateAccess character.animationAtlases.get(name);
		if(target == null) target = character.mainAtlas ?? character.atlas;
		return target.anim.getByName(name)?.instance;
	}

	public var looped(get, set):Bool;
	function get_looped():Bool
		return loopInstance()?.symbol?.loop == flxanimate.data.AnimationData.Loop.Loop;
	function set_looped(value:Bool):Bool
	{
		var instance = loopInstance();
		if(instance != null && instance.symbol != null)
			instance.symbol.loop = value ? flxanimate.data.AnimationData.Loop.Loop : flxanimate.data.AnimationData.Loop.PlayOnce;
		return value;
	}

	public var reversed(default, null):Bool = false;
	public var loopPoint:Int = 0;
	public var flipX:Bool = false;
	public var flipY:Bool = false;

	public function reset():Void
	{
		if(!isCurrent()) return;
		curFrame = 0;
		pause();
	}
}
