package options;

import objects.Character;
import flixel.FlxG;
import openfl.filters.ShaderFilter;

class GraphicsSettingsSubState extends BaseOptionsMenu
{
	var antialiasingOption:Int;
	var boyfriend:Character = null;
	
	// =======================================================
	// THE SHARPNESS SHADER
	// =======================================================
	public static var globalSharpenShader:SharpenShader = new SharpenShader();
	public static var globalSharpenFilter:ShaderFilter = new ShaderFilter(globalSharpenShader);

	public function new()
	{
		title = Language.getPhrase('graphics_menu', 'Graphics Settings');
		rpcTitle = 'Graphics Settings Menu'; //for Discord Rich Presence

		// =======================================================================
		// MODO JANELA E EFEITO DE NITIDEZ
		// =======================================================================
		#if !mobile //(a phone's game is always the whole screen, and Sharpness and Supersampling draw it all again: too much for its graphics card)
		var option:Option = new Option('Window Mode',
			'Choose how the game is displayed on your monitor.',
			'windowMode',
			STRING,
			['Windowed', 'Fullscreen']);
		option.onChange = onChangeWindowMode;
		addOption(option);

		var option:Option = new Option('Sharpness',
			'Increases image sharpness to remove bluriness on fullscreen.\n(0% is disabled)',
			'sharpness',
			INT);
		option.minValue = 0;
		option.maxValue = 100;
		option.displayFormat = '%v%';
		option.onChange = onChangeSharpness;
		addOption(option);

		var option:Option = new Option('Supersampling',
			'Draws the game bigger than the screen and shrinks it, like DSR:
smoother edges and no shimmering. Heavier on the graphics card.',
			'supersampling',
			STRING,
			['Off', '1.5x', '2x']);
		option.onChange = function() backend.Supersampling.apply(ClientPrefs.data.supersampling);
		addOption(option);
		#end

		var option:Option = new Option('Widescreen',
			"Songs and menus fill the whole screen when it's wider (ultrawide) or taller (4:3)
than 16:9, instead of having bars. On wide ones the opponent's notes go to the left
edge, like on V-Slice. Some stages weren't made to be seen past 16:9 and may look cut.",
			'wideScreen',
			BOOL);
		addOption(option);
		// =======================================================================

		var option:Option = new Option('Low Quality', //Name
			'If checked, disables some background details,\ndecreases loading times and improves performance.', //Description
			'lowQuality', //Save data variable name
			BOOL); //Variable type
		addOption(option);

		var option:Option = new Option('Anti-Aliasing',
			'If unchecked, disables anti-aliasing, increases performance\nat the cost of sharper visuals.',
			'antialiasing',
			BOOL);
		option.onChange = onChangeAntiAliasing; //Changing onChange is only needed if you want to make a special interaction after it changes the value
		addOption(option);
		antialiasingOption = optionsArray.length-1;

		// (two settings in one: `shaders`, which scripts read as on or off, and `shaderResolution`)
		var option:Option = new Option('Shaders', //Name
			"The visual effects of songs and mods. Off: none. Full: as they were made.
Half: the ones over the whole screen are drawn at half its size. A bit softer and much faster on phones and weak graphics cards.", //Description
			'shaders',
			STRING,
			['Off'].concat(backend.FilterResolution.CHOICES));
		option.getValue = function():Dynamic return ClientPrefs.data.shaders ? ClientPrefs.data.shaderResolution : 'Off';
		option.setValue = function(value:Dynamic):Dynamic
		{
			ClientPrefs.data.shaders = (value != 'Off');
			if(value != 'Off') ClientPrefs.data.shaderResolution = value;
			return value;
		};
		option.defaultValue = ClientPrefs.defaultData.shaderResolution;
		option.curOption = option.options.indexOf(option.getValue());
		addOption(option);

		var option:Option = new Option('Texture Quality',
			"Half: big images (characters, stages) are drawn from textures of half their size.
Less video memory and faster on weak phones and graphics cards, a bit less sharp.
Applies to the images loaded from then on.",
			'textureQuality',
			STRING,
			backend.TextureQuality.OPTIONS);
		addOption(option);

		var option:Option = new Option('GPU Caching', //Name
			"If checked, allows the GPU to be used for caching textures, decreasing RAM usage.\nDon't turn this on if you have a shitty Graphics Card.", //Description
			'cacheOnGPU',
			BOOL);
		addOption(option);

		var option:Option = new Option('Stream Audio',
			"If checked, songs and the menu music play straight from their files instead of being
loaded whole first: songs start faster and use about 10 MB less RAM for each minute
of each track. Turn it off if the audio of a song stutters.",
			'streamAudio',
			BOOL);
		addOption(option);

		#if !html5
		var option:Option = new Option('Framerate',
			"The most pictures a second the game makes. A higher one feels more responsive, a lower one
is easier on weak computers, on the battery and on the heat of a phone.",
			'framerate',
			INT);
		addOption(option);

		option.minValue = 30;
		option.maxValue = 320;
		option.defaultValue = ClientPrefs.defaultFramerate();
		option.displayFormat = '%v FPS';
		option.onChange = onChangeFramerate;
		#end

		#if (windows && cpp)
		var option:Option = new Option('VSync',
			"Shows each picture when the screen is ready for it: no lines cutting the image and even movement,
with a bit more delay on the keys. The Framerate doesn't go past the screen's.
Adaptive turns it off while the game can't keep up.",
			'vsyncMode',
			STRING,
			['Off', 'On', 'Adaptive']);
		option.getValue = function():Dynamic return switch(ClientPrefs.data.vsyncMode)
		{
			case 1: 'On';
			case -1: 'Adaptive';
			default: 'Off';
		};
		option.setValue = function(value:Dynamic):Dynamic
		{
			ClientPrefs.data.vsyncMode = (value == 'On') ? 1 : ((value == 'Adaptive') ? -1 : 0);
			return value;
		};
		option.curOption = option.options.indexOf(option.getValue());
		option.onChange = function()
		{
			var wanted:Int = ClientPrefs.data.vsyncMode;
			ClientPrefs.data.vsyncMode = funkin.Preferences.applyVSync(wanted);
			option.curOption = option.options.indexOf(option.getValue());
			if(ClientPrefs.data.vsyncMode != wanted)
				Option.warn(Language.getPhrase('vsync_refused', "The graphics card's own settings (the NVIDIA or AMD panel) don't let the game change its VSync."));
			ClientPrefs.applyFramerate();
		};
		addOption(option);
		#end

		super();
	}

	// =======================================================================
	// APLICADOR DO MODO JANELA CORRIGIDO (SEM BUG DE ENCOLHER)
	// =======================================================================
	function onChangeWindowMode()
	{
		ClientPrefs.applyWindowMode(ClientPrefs.data.windowMode);
	}

	// =======================================================================
	// THE SHARPNESS FILTER
	// =======================================================================
	function onChangeSharpness()
	{
		applySharpness(ClientPrefs.data.sharpness);
	}

	static var listeningToResizes:Bool = false;

	public static function applySharpness(value:Int)
	{
		if (FlxG.game == null) return;

		// The filter works on the game as the window shows it, so a pixel is one of the window's (not of the game's 1280x720):
		// kept up to date when the window or the game change size
		if (!listeningToResizes)
		{
			listeningToResizes = true;
			FlxG.signals.gameResized.add(function(_, _) updateSharpnessSize());
		}
		updateSharpnessSize();
		if (value > 0) globalSharpenShader.amount.value = [value / 100.0];

		// Only this one is added or taken out, the game can have others. They're read from flixel's own list: the game sprite's
		// `filters` gives copies of them, where this one is never found (each change added another one on top of the others)
		@:privateAccess var current:Array<openfl.filters.BitmapFilter> = FlxG.game._filters;
		FlxG.game.setFilters(withEngineFilters(current, value)); //(VortexGame, in Main.hx, does it too, for the mods' filters)
	}

	/**
	 * A list of filters for the whole game with the Sharpness option's at its end, if it's on (null when there's none):
	 * the mods' filters go on the game through this (see VortexGame, in Main.hx), so theirs don't take it out.
	 */
	public static function withEngineFilters(given:Array<openfl.filters.BitmapFilter>, ?sharpness:Null<Int>):Array<openfl.filters.BitmapFilter>
	{
		if (sharpness == null) sharpness = (ClientPrefs.data != null && ClientPrefs.data.sharpness != null) ? ClientPrefs.data.sharpness : 0;
		var filters:Array<openfl.filters.BitmapFilter> = [];
		if (given != null)
			for (filter in given)
				if (filter != null && !isSharpenFilter(filter))
					filters.push(filter);
		if (sharpness > 0) filters.push(globalSharpenFilter);
		return (filters.length > 0) ? filters : null;
	}

	/**
	 * If a filter on the game is one of the engine's own options (Sharpness), kept with the Shaders option off.
	 */
	public static function isEngineFilter(filter:openfl.filters.BitmapFilter):Bool return isSharpenFilter(filter);

	static function isSharpenFilter(filter:openfl.filters.BitmapFilter):Bool
	{
		var shaderFilter:ShaderFilter = Std.downcast(filter, ShaderFilter);
		return filter == globalSharpenFilter || (shaderFilter != null && shaderFilter.shader == globalSharpenShader);
	}

	static function updateSharpnessSize()
	{
		var width:Float = (FlxG.scaleMode != null) ? FlxG.scaleMode.gameSize.x : FlxG.width;
		var height:Float = (FlxG.scaleMode != null) ? FlxG.scaleMode.gameSize.y : FlxG.height;
		globalSharpenShader.res.value = [Math.max(1.0, width), Math.max(1.0, height)];
	}
	// =======================================================================

	function onChangeAntiAliasing()
	{
		for (sprite in members)
		{
			var sprite:FlxSprite = cast sprite;
			if(sprite != null && (sprite is FlxSprite) && !(sprite is FlxText)) {
				sprite.antialiasing = ClientPrefs.data.antialiasing; //(what's drawn follows it by itself when it's turned off)
			}
		}
	}

	function onChangeFramerate()
	{
		ClientPrefs.data.unlockedFramerate = false;
		ClientPrefs.applyFramerate();
	}

	override function changeSelection(change:Int = 0)
	{
		super.changeSelection(change);
		// (only made to be shown: the options menu reads the settings from here without opening it, and he was loaded each time)
		if(boyfriend == null && antialiasingOption == curSelected)
		{
			boyfriend = new Character(840, 170, 'bf', true);
			boyfriend.setGraphicSize(Std.int(boyfriend.width * 0.75));
			boyfriend.updateHitbox();
			boyfriend.dance();
			boyfriend.animation.finishCallback = function (name:String) boyfriend.dance();
			insert(1, boyfriend);
		}
		if(boyfriend != null) boyfriend.visible = (antialiasingOption == curSelected);
	}
}

// =======================================================================
// O SHADER DE NITIDEZ CORRIGIDO
// =======================================================================
class SharpenShader extends flixel.system.FlxAssets.FlxShader
{
	@:glFragmentSource('
		#pragma header

		uniform float amount;
		uniform vec2 res;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			// (one pixel of the picture the filter gets, as OpenFL gives its size: "res" only without it)
			vec2 step = 1.0 / ((openfl_TextureSize.x > 0.0) ? openfl_TextureSize : res);

			vec4 color = texture2D(bitmap, uv);
			vec4 up    = texture2D(bitmap, uv + vec2(0.0, -step.y));
			vec4 down  = texture2D(bitmap, uv + vec2(0.0, step.y));
			vec4 left  = texture2D(bitmap, uv + vec2(-step.x, 0.0));
			vec4 right = texture2D(bitmap, uv + vec2(step.x, 0.0));

			// (the colors only: see-through edges keep their transparency, and the colors are premultiplied so none goes past it)
			vec3 sharp = color.rgb + (color.rgb * 4.0 - (up.rgb + down.rgb + left.rgb + right.rgb)) * amount;
			gl_FragColor = vec4(clamp(sharp, 0.0, color.a), color.a);
		}
	')
	public function new()
	{
		super();
		this.amount.value = [0.0];
		this.res.value = [1280.0, 720.0];
	}
}