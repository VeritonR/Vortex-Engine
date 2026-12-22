package objects;

import backend.animation.PsychAnimationController;
import shaders.RGBPalette;
import flixel.system.FlxAssets.FlxShader;

typedef RGB = {
	r:Null<Int>,
	g:Null<Int>,
	b:Null<Int>
}

typedef NoteSplashAnim = {
	name:String,
	noteData:Int,
	prefix:String,
	indices:Array<Int>,
	offsets:Array<Float>,
	fps:Array<Int>
}

typedef NoteSplashConfig = {
	animations:Map<String, NoteSplashAnim>,
	scale:Float,
	allowRGB:Bool,
	allowPixel:Bool,
	rgb:Array<Null<RGB>>,
	?vslice:VSliceSplash
}

/**
 * The splashes of a V-Slice note style (see `funkin.play.notes.notestyle.NoteStyle.getSplashTexture()`): they go where V-Slice puts
 * them, from the corner of the receptor and by the style's offsets, centered by a part of their own size.
 */
typedef VSliceSplash = {
	offsetX:Float,
	offsetY:Float,
	width:Float,
	height:Float,
	pixel:Bool,
	alpha:Float
}

class NoteSplash extends FlxSprite
{
	public var rgbShader:PixelSplashShaderRef;
	public var texture:String;
	var requestedTexture:String = null;
	var resolvedTexture:String = null;
	public var config(default, set):NoteSplashConfig;
	public var babyArrow:StrumNote;
	public var noteData:Int = 0;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var inEditor:Bool = false;

	var spawned:Bool = false;
	var laneScale:Float = 1;

	/**
	 * A splash only there to have its image loaded (PlayState makes one, nearly see-through): it's gone once it was drawn, like
	 * Psych 0.7's, whose animation ended. Older mods' scripts go through every splash and make them visible (Mario Madness, on each
	 * "Sick!"): this one stayed on the corner of the screen.
	 */
	public var onlyToLoad:Bool = false;
	var noteDataMap:Map<Int, String> = new Map();

	public static var defaultNoteSplash(default, never):String = "noteSplashes/noteSplashes";
	public static var configs:Map<String, NoteSplashConfig> = new Map();

	public function new(?x:Float = 0, ?y:Float = 0, ?splash:String)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		rgbShader = new PixelSplashShaderRef();
		shader = rgbShader.shader;

		loadSplash(splash);
	}

	public var maxAnims(default, set):Int = 0;
	public function loadSplash(?splash:String)
	{
		config = null;
		maxAnims = 0;

		if(splash == null)
		{
			splash = defaultSplashTexture();
			if (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) splash = PlayState.SONG.splashSkin;
		}

		requestedTexture = splash;

		texture = splash;
		frames = Paths.getSparrowAtlas(texture);
		if (frames == null)
		{
			texture = defaultNoteSplash + getSplashSkinPostfix();
			frames = Paths.getSparrowAtlas(texture);
			if (frames == null)
			{
				texture = defaultNoteSplash;
				frames = Paths.getSparrowAtlas(texture);
			}
		}
		
		resolvedTexture = texture;
		var path:String = 'images/$texture';
		if (configs.exists(path))
		{
			this.config = configs.get(path);
			for (anim in this.config.animations)
			{
				if (anim.noteData % 4 == 0)
					maxAnims++;
			}
			return;
		}
		else if (Paths.fileExists('$path.json', TEXT))
		{
			var data:Dynamic = null;
			try data = haxe.Json.parse(Paths.getTextFromFile('$path.json')) catch (e:Dynamic) trace('Could not read "$path.json": $e');
			if (data != null)
			{
				var tempConfig:NoteSplashConfig = configOf(data);
				for (anim in tempConfig.animations)
					if (anim.noteData % 4 == 0)
						maxAnims++;

				this.config = tempConfig;
				configs.set(path, this.config);
				return;
			}
		}

		// Splashes with no json
		var tempConfig:NoteSplashConfig = createConfig();
		var anim:String = 'note splash';
		var fps:Array<Null<Int>> = [22, 26];
		var offsets:Array<Array<Float>> = [[0, 0]];
		if (Paths.fileExists('$path.txt', TEXT)) // Backwards compatibility with 0.7 splash txts
		{
			var configFile:Array<String> = CoolUtil.listFromString(Paths.getTextFromFile('$path.txt'));
			if (configFile.length > 0)
			{
				anim = configFile[0];
				if (configFile.length > 1)
				{
					var framerates:Array<String> = configFile[1].split(' ');
					fps = [Std.parseInt(framerates[0]), Std.parseInt(framerates[1])];
					if (fps[0] == null) fps[0] = 22;
					if (fps[1] == null) fps[1] = 26;

					if (configFile.length > 2)
					{
						offsets = [];
						for (i in 2...configFile.length)
						{
							if (configFile[i].trim() != '')
							{
								var animOffs:Array<String> = configFile[i].split(' ');
								var x:Float = Std.parseFloat(animOffs[0]);
								var y:Float = Std.parseFloat(animOffs[1]);
								if (Math.isNaN(x)) x = 0;
								if (Math.isNaN(y)) y = 0;
								offsets.push([x, y]);
							}
						}
					}
				}
			}
		}

		// (splashes made for "Psych Engine Extra Keys": colored already, one set for each column's letter, "note splash A 1"... see
		// backend.ExtraKeys.letterOf(). They're played by `spawnSplashNote()` by their names, "letter A 1")
		if (!checkForAnim('$anim ${Note.colArray[0]} 1') && checkForAnim('$anim A 1'))
		{
			tempConfig.allowRGB = false;
			var id:Int = 0;
			for (code in 'A'.code...('R'.code + 1))
			{
				var letter:String = String.fromCharCode(code);
				var num:Int = 1;
				while (checkForAnim('$anim $letter $num'))
				{
					addAnimationToConfig(tempConfig, 1, 'letter $letter $num', '$anim $letter $num', fps, offsets[0], [], -1000 - id++);
					num++;
				}
			}
			this.config = tempConfig;
			configs.set(path, this.config);
			return;
		}

		// (splashes colored already, like the ones of 0.6 and older: the RGB shader would color them over their own colors)
		if (psychlua.LegacyCompat.isColoredSkin(texture, [for (color in Note.colArray) '$anim $color 1']))
			tempConfig.allowRGB = false;

		var failedToFind:Bool = false;
		while (true)
		{
			for (v in Note.colArray)
			{
				if (!checkForAnim('$anim $v ${maxAnims+1}'))
				{
					failedToFind = true;
					break;
				}
			}
			if (failedToFind) break;
			maxAnims++;
		}

		for (animNum in 0...maxAnims)
		{
			for (i => col in Note.colArray)
			{
				var data:Int = i % Note.colArray.length + (animNum * Note.colArray.length);
				var name:String = animNum > 0 ? '$col' + (animNum + 1) : col;
				var offset:Array<Float> = offsets[FlxMath.wrap(data, 0, Std.int(offsets.length-1))];
				addAnimationToConfig(tempConfig, 1, name, '$anim $col ${animNum + 1}', fps, offset.copy(), [], data);
			}
		}

		this.config = tempConfig;
		configs.set(path, this.config);
	}

	public function spawnSplashNote(?x:Float = 0, ?y:Float = 0, ?noteData:Int = 0, ?note:Note, ?randomize:Bool = true, ?splashTexture:String)
	{
		if (note != null && note.noteSplashData.disabled)
			return;

		aliveTime = 0;

		if (!inEditor)
		{
			var loadedTexture:String = defaultSplashTexture();
			if (note != null && note.noteSplashData.texture != null && note.noteSplashData.texture.length > 0) loadedTexture = note.noteSplashData.texture;
			else if (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) loadedTexture = PlayState.SONG.splashSkin;
			if (splashTexture != null) loadedTexture = splashTexture;

		// if (texture != loadedTexture) loadSplash(loadedTexture);

		if (texture != loadedTexture)
			{
				if (requestedTexture != loadedTexture
					|| resolvedTexture != texture
					|| frames == null)
				{
					loadSplash(loadedTexture);
				}
			}
		}

		setPosition(x, y);

		if (babyArrow != null)
			setPosition(babyArrow.psychX - Note.swagWidth * 0.95, babyArrow.psychY - Note.swagWidth); // To prevent it from being misplaced for one game tick

		// (the colors are the column's, the animation the one of its arrow: they're not the same with more or fewer than 4 arrows)
		var colorColumn:Int = (note != null) ? note.noteData : noteData % Note.colArray.length;
		if (note != null)
			noteData = backend.ExtraKeys.animShape(note.noteData);

		if (randomize && maxAnims > 1)
			noteData = noteData % Note.colArray.length + (FlxG.random.int(0, maxAnims - 1) * Note.colArray.length);

		this.noteData = noteData;
		var anim:String = playDefaultAnim();
		if (anim == null)
		{
			// (splashes made for "Psych Engine Extra Keys": the ones of the column's letter)
			var letter:String = backend.ExtraKeys.letterOf(colorColumn);
			var count:Int = 0;
			while (letter != null && animation.exists('letter $letter ${count + 1}')) count++;
			if (count > 0)
			{
				anim = 'letter $letter ${randomize ? FlxG.random.int(1, count) : 1}';
				animation.play(anim, true);
			}
		}
		var nextScale = inEditor ? 1.0 : backend.ExtraKeys.scale();
		if(laneScale != nextScale)
		{
			scale.set(scale.x * nextScale / laneScale, scale.y * nextScale / laneScale);
			laneScale = nextScale;
		}

		var tempShader:RGBPalette = null;
		if (config.allowRGB)
		{
			Note.initializeGlobalRGBShader(colorColumn);
			if (inEditor || (note == null || note.noteSplashData.useRGBShader) && (PlayState.SONG == null || !PlayState.SONG.disableNoteRGB))
			{
				tempShader = new RGBPalette();
				// If Note RGB is enabled:
				if ((note == null || !note.noteSplashData.useGlobalShader) || inEditor)
				{
					var colors = config.rgb;
					if (colors != null)
					{
						for (i in 0...colors.length)
						{
							if (i > 2) break;

							var arr:Array<FlxColor> = backend.ExtraKeys.rgbOf(colorColumn, PlayState.isPixelStage);

							var rgb = colors[i];
							if (rgb == null)
							{
								if (i == 0) tempShader.r = arr[0];
								else if (i == 1) tempShader.g = arr[1];
								else if (i == 2) tempShader.b = arr[2];
								continue;
							}

							var r:Null<Int> = rgb.r; 
							var g:Null<Int> = rgb.g;
							var b:Null<Int> = rgb.b;

							if (r == null || Math.isNaN(r) || r < 0) r = arr[0];
							if (g == null || Math.isNaN(g) || g < 0) g = arr[1];
							if (b == null || Math.isNaN(b) || b < 0) b = arr[2];

							var color:FlxColor = FlxColor.fromRGB(r, g, b);
							if (i == 0) tempShader.r = color;
							else if (i == 1) tempShader.g = color;
							else if (i == 2) tempShader.b = color;
						}
					}
					else tempShader.copyValues(Note.globalRgbShaders[colorColumn]);

					if (note != null)
					{
						if (note.noteSplashData.r != -1) tempShader.r = note.noteSplashData.r;
						if (note.noteSplashData.g != -1) tempShader.g = note.noteSplashData.g;
						if (note.noteSplashData.b != -1) tempShader.b = note.noteSplashData.b;
					}
				}
				else tempShader.copyValues(Note.globalRgbShaders[colorColumn]);
			}
		}
		rgbShader.copyValues(tempShader);
		if (!config.allowPixel) rgbShader.pixelAmount = 1;
		else if (PlayState.isPixelStage) rgbShader.pixelAmount = 6;

		offset.set(10, 10);
		var conf:NoteSplashAnim = config.animations.get(anim);
		var offsets:Array<Float> = [0, 0];
		if (conf != null) offsets = conf.offsets;
		if (offsets != null)
		{
			offset.x += offsets[0];
			offset.y += offsets[1];
		}
		scalePlacementOffset();

		animation.finishCallback = function(name:String) {
			kill();
			spawned = false;
		}

		alpha = ClientPrefs.data.splashAlpha;
		if (note != null) alpha = note.noteSplashData.a;

		antialiasing = ClientPrefs.data.antialiasing;
		if (note != null) antialiasing = note.noteSplashData.antialiasing;
		if (PlayState.isPixelStage && config.allowPixel) antialiasing = false;

		if (config.vslice != null)
		{
			alpha *= config.vslice.alpha;
			if (config.vslice.pixel) antialiasing = false;
			placeVSlice();
		}

		var minFps:Int = 22;
		var maxFps:Int = 26;
		if (conf != null)
		{
			minFps = conf.fps[0];
			if (minFps < 0) minFps = 0;

			maxFps = conf.fps[1];
			if (maxFps < 0) maxFps = 0;
		}

		if (animation.curAnim != null)
			animation.curAnim.frameRate = FlxG.random.int(minFps, maxFps);

		spawned = true;
	}
	
	public function playDefaultAnim()
	{
		var anim:String = noteDataMap.get(noteData);
		if (anim != null && animation.exists(anim))
			animation.play(anim, true);

		return anim;
	}

	function checkForAnim(anim:String)
	{
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, anim); // adds valid frames to animFrames

		return animFrames.length > 0;
	}

	var aliveTime:Float = 0;
	static var buggedKillTime:Float = 0.5; //automatically kills note splashes if they break to prevent it from flooding your HUD
	override function draw()
	{
		// (the side's look: a V-Slice script hid or faded its splashes, see objects.StrumGroup)
		var side:Float = StrumGroup.drawsAs(babyArrow, true);
		if(side == 1) super.draw();
		else if(side > 0)
		{
			var own:Float = alpha;
			alpha = own * side;
			super.draw();
			alpha = own;
		}
		if(onlyToLoad)
		{
			onlyToLoad = false;
			kill();
		}
	}

	override function update(elapsed:Float)
	{
		if (spawned)
		{
			aliveTime += elapsed;
			if (animation.curAnim == null && aliveTime >= buggedKillTime)
			{
				kill();
				spawned = false;
			}
		}

		if (babyArrow != null)
		{
			if (config != null && config.vslice != null) placeVSlice();
			else
			{
				if (copyX)
					x = babyArrow.psychX - Note.swagWidth * 0.95;

				if (copyY)
					y = babyArrow.psychY - Note.swagWidth;
			}
		}
		super.update(elapsed);
	}

	// Where V-Slice puts a splash of a note style: from its receptor's corner (`Strumline.playNoteSplash()`, `NoteSplash.play()`)
	function placeVSlice():Void
	{
		var style:VSliceSplash = config.vslice;
		if (babyArrow != null)
		{
			if (copyX) x = babyArrow.x + style.offsetX * scale.x;
			if (copyY) y = babyArrow.y - funkin.play.notes.Strumline.INITIAL_OFFSET * laneScale + style.offsetY * scale.y;
		}
		offset.set(style.width * 0.3, style.height * 0.3);
		scalePlacementOffset();
	}

	// Flixel scales the picture about its origin. Scale the distance from that origin to the skin's anchor too.
	inline function scalePlacementOffset():Void
	{
		if(laneScale != 1)
			offset.set(origin.x + (offset.x - origin.x) * laneScale, origin.y + (offset.y - origin.y) * laneScale);
	}

	public static function getSplashSkinPostfix()
	{
		var skin:String = '';
		if (ClientPrefs.data.splashSkin != ClientPrefs.defaultData.splashSkin)
			skin = '-' + ClientPrefs.data.splashSkin.trim().toLowerCase().replace(' ', '-');
		return skin;
	}

	// The splashes' skin when nothing asks for another: a mod for 0.6 or older can have it where those had it (images/noteSplashes.png)
	static function defaultSplashTexture():String
	{
		var oldSplash:String = psychlua.LegacyCompat.oldNoteSplash();
		return (oldSplash != null) ? oldSplash : defaultNoteSplash + getSplashSkinPostfix();
	}

	/** What a splash's .json says, with what it doesn't have (one without "fps" or "offsets" closed the game). */
	public static function configOf(data:Dynamic):NoteSplashConfig
	{
		var config:NoteSplashConfig = {
			animations: new Map(),
			scale: (data.scale != null) ? data.scale : 1,
			allowRGB: data.allowRGB == true,
			allowPixel: data.allowPixel == true,
			rgb: data.rgb
		}
		if (data.animations != null)
			for (key in Reflect.fields(data.animations))
			{
				var anim:Dynamic = Reflect.field(data.animations, key);
				if (anim == null) continue;
				if (anim.name == null) anim.name = key;
				if (anim.noteData == null) anim.noteData = 0;
				if (anim.prefix == null) anim.prefix = '';
				if (anim.offsets == null || anim.offsets.length < 2) anim.offsets = [0, 0];
				if (anim.fps == null || anim.fps.length < 2) anim.fps = [22, 26];
				config.animations.set(key, anim);
			}
		return config;
	}

	public static function createConfig():NoteSplashConfig
	{
		return {
			animations: new Map(),
			scale: 1,
			allowRGB: true,
			allowPixel: true,
			rgb: null
		}
	}

	public static function addAnimationToConfig(config:NoteSplashConfig, scale:Float, name:String, prefix:String, fps:Array<Int>, offsets:Array<Float>, indices:Array<Int>, noteData:Int):NoteSplashConfig
	{
		if (config == null) config = createConfig();

		config.animations.set(name, {name: name, noteData: noteData, prefix: prefix, indices: indices, offsets: offsets, fps: fps});
		config.scale = scale;
		return config;
	}

	function set_config(value:NoteSplashConfig):NoteSplashConfig 
	{
		if (value == null) value = createConfig();

		@:privateAccess
		animation.clearAnimations();
		noteDataMap.clear();

		for (i in value.animations)
		{
			var key:String = i.name;
			if (i.prefix.length > 0 && key != null && key.length > 0)
			{
				if (i.indices != null && i.indices.length > 0)
					animation.addByIndices(key, i.prefix, i.indices, "", i.fps[1], false);
				else
					animation.addByPrefix(key, i.prefix, i.fps[1], false);

				noteDataMap.set(i.noteData, key);
			}
		}

		scale.set(value.scale, value.scale);
		laneScale = 1;
		return config = value;
	}

	function set_maxAnims(value:Int)
	{
		if (value > 0)
			noteData = Std.int(FlxMath.wrap(noteData, 0, (value * Note.colArray.length) - 1));
		else
			noteData = 0;

		return maxAnims = value;
	}
}

class PixelSplashShaderRef 
{
	public var shader:PixelSplashShader = new PixelSplashShader();
	public var enabled(default, set):Bool = true;
	public var pixelAmount(default, set):Float = 1;

	public function copyValues(tempShader:RGBPalette)
	{
		if (tempShader != null)
		{
			for (i in 0...3)
			{
				shader.r.value[i] = tempShader.shader.r.value[i];
				shader.g.value[i] = tempShader.shader.g.value[i];
				shader.b.value[i] = tempShader.shader.b.value[i];
			}
			shader.mult.value[0] = tempShader.shader.mult.value[0];
		}
		else enabled = false;
	}

	public function set_enabled(value:Bool)
	{
		enabled = value;
		shader.mult.value = [value ? 1 : 0];
		return value;
	}

	public function set_pixelAmount(value:Float)
	{
		pixelAmount = value;
		shader.uBlocksize.value = [value, value];
		return value;
	}

	public function reset()
	{
		shader.r.value = [0, 0, 0];
		shader.g.value = [0, 0, 0];
		shader.b.value = [0, 0, 0];
	}

	public function new()
	{
		reset();
		enabled = true;

		if (!PlayState.isPixelStage) pixelAmount = 1;
		else pixelAmount = PlayState.daPixelZoom;
		//trace('Created shader ' + Conductor.songPosition);
	}
}

class PixelSplashShader extends FlxShader
{
	@:glFragmentHeader('
		#pragma header

		uniform vec3 r;
		uniform vec3 g;
		uniform vec3 b;
		uniform float mult;
		uniform vec2 uBlocksize;

		vec4 flixel_texture2DCustom(sampler2D bitmap, vec2 coord) {
			vec2 blocks = openfl_TextureSize / uBlocksize;
			vec4 color = flixel_texture2D(bitmap, floor(coord * blocks) / blocks);
			if (!hasTransform) {
				return color;
			}

			if (color.a == 0.0 || mult == 0.0) {
				return color * openfl_Alphav;
			}

			vec4 newColor = color;
			newColor.rgb = min(color.r * r + color.g * g + color.b * b, vec3(1.0));
			newColor.a = color.a;

			color = mix(color, newColor, mult);

			if (color.a > 0.0) {
				return vec4(color.rgb, color.a);
			}
			return vec4(0.0, 0.0, 0.0, 0.0);
		}')

	@:glFragmentSource('
		#pragma header

		void main() {
			gl_FragColor = flixel_texture2DCustom(bitmap, openfl_TextureCoordv);
		}')

	public function new()
	{
		super();
	}
}
