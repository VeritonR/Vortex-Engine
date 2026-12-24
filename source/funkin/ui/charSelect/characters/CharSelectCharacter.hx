package funkin.ui.charSelect.characters;

import states.CharacterSelectState.CharSelectAtlas;
import states.CharacterSelectState.CharSelectSheet;

/**
 * V-Slice 0.9's player or girlfriend on Character Select, what the scripts of a player's file extend (its `characterData.scriptClass`,
 * `class NeneCharacterSelect extends CharSelectCharacter`). Here it's the engine's texture atlas of that menu, with 0.9's names:
 * the animations by 0.9's names (`CharacterAnimation`), the script's own `update()`, `draw()` and events, the atlas' `timeline`
 * as 0.9's atlas library has it (`timeline.getLayer('name').getFrameAtIndex(i).elements`), and `animation.curAnim.curFrame`
 * at the atlas' frame.
 */
class CharSelectCharacter extends CharSelectAtlas
{
	public var playerId:String = 'unknown';
	public var characterType:CharacterSelectType = CharacterSelectType.PLAYER;
	public var currentPath:String = '';

	/** If it's a girlfriend whose file asks for the music's visualizer (0.8's "visualizer"). */
	public var visualizer:Bool = false;

	var data:Dynamic;

	/**
	 * @param data 	Its `characterData` (`assetPath`, `animations`, `offsets`...).
	 */
	public function new(playerId:String, x:Float, y:Float, characterType:CharacterSelectType, data:Dynamic, visualizer:Bool = false)
	{
		this.playerId = playerId;
		this.characterType = characterType;
		this.data = data;
		this.visualizer = visualizer;
		var path:String = (data != null) ? backend.VSliceLayout.relative(backend.VSliceConvert.str(data.assetPath, ''),
			'gameplay/playable-characters/$playerId', true) : '';
		currentPath = path;
		super(x, y, path, null, (data != null) ? backend.VSliceConvert.list(data.animations) : null, characterType == CharacterSelectType.GF,
			(data != null && data.offsets != null) ? backend.VSliceConvert.pair(data.offsets, 0, 0) : null);
	}

	/**
	 * Plays one of its animations by 0.9's name (`CharacterAnimation.IDLE`...) or by the frame label of the atlas.
	 */
	public function playAnimation(name:String, force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		var role:String = CharSelectSheet.roleOf09(name, characterType == CharacterSelectType.GF);
		var played:String = (role != null && hasAnim(role)) ? role : name;
		if(!force && curAnim == played && !animFinished) return;
		if(playAnim(played, played == 'idle') && frame > 0) anim.curFrame = frame;
	}

	public function transitionIn():Void
	{
		visible = true;
		playAnimation(CharacterAnimation.SLIDEIN, true);
	}

	public function transitionOut(setVisible:Bool = false):Void
	{
		var role:String = CharSelectSheet.roleOf09(CharacterAnimation.SLIDEOUT, characterType == CharacterSelectType.GF);
		if(role == null || !playAnim(role)) visible = setVisible;
	}

	public function getAtlasSettings():Dynamic return {};

	// --------------------------------------------------------------------------------------
	// 0.9's atlas library, for the scripts that change the frames of its layers
	// --------------------------------------------------------------------------------------

	/**
	 * The timeline of the symbol that's playing, as 0.9's atlas library has it.
	 */
	public var timeline(get, never):AtlasTimeline;
	function get_timeline():AtlasTimeline
	{
		var symbol:flxanimate.animate.FlxSymbol = (anim != null) ? anim.curSymbol : null;
		// (an animation of a frame label plays a symbol the engine makes around the atlas' main one: the main one is what 0.9 has)
		var tries:Int = 0;
		while(symbol != null && symbol.name != null && StringTools.startsWith(symbol.name, '__label_') && tries++ < 4)
		{
			var inner:flxanimate.animate.FlxSymbol = null;
			try
			{
				var element:flxanimate.animate.FlxElement = symbol.timeline.get(0).get(0).getList()[0];
				if(element != null && element.symbol != null) inner = anim.symbolDictionary.get(element.symbol.name);
			}
			catch(e:Dynamic) {}
			if(inner == null) break;
			symbol = inner;
		}
		return (symbol != null && symbol.timeline != null) ? new AtlasTimeline(symbol.timeline) : null;
	}

	// True if the script has its own version of a function, after running it (the game calls these by itself)
	inline function scripted(name:String, ?args:Array<Dynamic>):Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.callOverride(this, name, args) #else false #end;

	// (flixel's animation is the atlas': its current frame, for the scripts that read it there)
	override function update(elapsed:Float):Void
	{
		if(scripted('update', [elapsed])) return;
		super.update(elapsed);
		syncFlixelAnimation();
	}

	override function draw():Void
	{
		if(scripted('draw')) return;
		super.draw();
	}

	override function destroy():Void
	{
		if(scripted('destroy')) return;
		super.destroy();
	}

	function syncFlixelAnimation():Void
	{
		if(anim == null || anim.curSymbol == null || frames == null || frames.frames.length < 1) return;
		var length:Int = Std.int(Math.max(anim.length, 1));
		var name:String = (curAnim != null) ? curAnim : 'atlas';
		var current:flixel.animation.FlxAnimation = animation.getByName(name);
		if(current == null || current.numFrames < length)
		{
			animation.add(name, [for (i in 0...length) 0], 0, false);
			current = animation.getByName(name);
		}
		if(animation.curAnim != current) animation.play(name, true);
		animation.curAnim.paused = true;
		animation.curAnim.curFrame = Std.int(Math.min(Math.max(anim.curFrame, 0), current.numFrames - 1));
	}

	// --------------------------------------------------------------------------------------
	// Script events, which the script's own versions get
	// --------------------------------------------------------------------------------------

	public function onScriptEvent(event:Dynamic):Void {}
	public function onCreate(event:Dynamic):Void {}
	public function onDestroy(event:Dynamic):Void {}
	public function onUpdate(event:Dynamic):Void {}
	public function onStepHit(event:Dynamic):Void {}
	public function onBeatHit(event:Dynamic):Void {}
	public function onCharacterSelect(event:Dynamic):Void {}
	public function onCharacterDeselect(event:Dynamic):Void {}
	public function onCharacterConfirm(event:Dynamic):Void {}

	public static function queryAssets(?type:Dynamic, ?playerId:String, ?characterType:Dynamic):Array<Dynamic> return [];
}

enum CharacterSelectType
{
	PLAYER;
	GF;
}

/**
 * A timeline of an atlas as V-Slice 0.9's atlas library has it (`getLayer()`), over the engine's.
 */
class AtlasTimeline
{
	var timeline:flxanimate.animate.FlxTimeline;

	public function new(timeline:flxanimate.animate.FlxTimeline)
	{
		this.timeline = timeline;
	}

	public function getLayer(name:String):AtlasLayer
	{
		var layer:flxanimate.animate.FlxLayer = timeline.get(name);
		return (layer != null) ? new AtlasLayer(layer) : null;
	}
}

class AtlasLayer
{
	var layer:flxanimate.animate.FlxLayer;

	public function new(layer:flxanimate.animate.FlxLayer)
	{
		this.layer = layer;
	}

	public function getFrameAtIndex(index:Int):AtlasFrame
	{
		var frame:flxanimate.animate.FlxKeyFrame = layer.get(index);
		return (frame != null) ? new AtlasFrame(frame) : null;
	}
}

class AtlasFrame
{
	public var index:Int = 0;
	public var elements:Array<AtlasElement> = [];

	public function new(frame:flxanimate.animate.FlxKeyFrame)
	{
		index = frame.index;
		for (element in frame.getList())
			elements.push(new AtlasElement(element));
	}
}

/**
 * An element of a frame. 0.9 makes it a symbol instance to change the frame it shows (`toSymbolInstance().firstFrame = 3`):
 * here it's already one, and its `firstFrame` is the element's.
 */
class AtlasElement
{
	var element:flxanimate.animate.FlxElement;

	public function new(element:flxanimate.animate.FlxElement)
	{
		this.element = element;
	}

	public function toSymbolInstance():AtlasElement return this;

	public var firstFrame(get, set):Int;
	function get_firstFrame():Int return (element.symbol != null) ? element.symbol.firstFrame : 0;
	function set_firstFrame(value:Int):Int
	{
		if(element.symbol != null) element.symbol.firstFrame = value;
		return value;
	}
}

/**
 * V-Slice 0.9's names of the animations of a character on Character Select (an `enum abstract` of texts there).
 */
class CharacterAnimation
{
	public static final IDLE:String = 'idle';
	public static final SELECT:String = 'select';
	public static final DESELECT:String = 'deselect';
	public static final DESELECT_HOLD:String = 'deselect-hold';
	public static final UNLOCK:String = 'unlock';
	public static final LOCKED:String = 'locked';
	public static final SLIDEIN:String = 'slideIn';
	public static final SLIDEIN_POINT:String = 'slideInPoint';
	public static final SLIDEOUT:String = 'slideOut';
}
