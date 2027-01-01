package options;

import objects.AttachedText;
import objects.CheckboxThingie;

import options.Option.OptionType;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.math.FlxMath;

class GameplayChangersSubstate extends MusicBeatSubstate
{
	private var curSelected:Int = 0;
	private var optionsArray:Array<Dynamic> = [];

	private var grpOptions:FlxTypedGroup<Alphabet>;
	private var checkboxGroup:FlxTypedGroup<CheckboxThingie>;
	private var grpTexts:FlxTypedGroup<AttachedText>;

	private var modifiersBG:FlxSprite;
	private var bg:FlxSprite;
	private var isExiting:Bool = false;

	// The menu's resting place, for its slide in from the side
	private var menuX:Float = 640;

	// Where the selected row starts, and the size of its name and of its value
	static inline final ROW_X:Float = 670;
	static inline final NAME_SCALE:Float = 0.65;
	static inline final VALUE_SCALE:Float = 0.55;
	static inline final MIN_VALUE_SCALE:Float = 0.4;

	// Each row's value or checkbox, by the row
	private var rowValues:Array<AttachedText> = [];
	private var rowChecks:Array<CheckboxThingie> = [];

	private var curOption(get, never):GameplayOption;
	function get_curOption() return optionsArray[curSelected];

	function getOptions()
	{
		var goption:GameplayOption = new GameplayOption('Scroll Type', 'scrolltype', STRING, 'multiplicative', ["multiplicative", "constant"]);
		optionsArray.push(goption);

		var option:GameplayOption = new GameplayOption('Scroll Speed', 'scrollspeed', FLOAT, 1);
		option.scrollSpeed = 2.0;
		option.minValue = 0.35;
		option.changeValue = 0.05;
		option.decimals = 2;
		if (goption.getValue() != "constant")
		{
			option.displayFormat = '%vX';
			option.maxValue = 3;
		}
		else
		{
			option.displayFormat = "%v";
			option.maxValue = 6;
		}
		optionsArray.push(option);

		#if FLX_PITCH
		var option:GameplayOption = new GameplayOption('Song Speed', 'songspeed', FLOAT, 1);
		option.scrollSpeed = 1;
		option.minValue = 0.5;
		option.maxValue = 3.0;
		option.changeValue = 0.05;
		option.displayFormat = '%vX';
		option.decimals = 2;
		optionsArray.push(option);
		#end

		var option:GameplayOption = new GameplayOption('Health Gain', 'healthgain', FLOAT, 1);
		option.scrollSpeed = 2.5;
		option.minValue = 0;
		option.maxValue = 5;
		option.changeValue = 0.1;
		option.displayFormat = '%vX';
		optionsArray.push(option);

		var option:GameplayOption = new GameplayOption('Health Loss', 'healthloss', FLOAT, 1);
		option.scrollSpeed = 2.5;
		option.minValue = 0.5;
		option.maxValue = 5;
		option.changeValue = 0.1;
		option.displayFormat = '%vX';
		optionsArray.push(option);

		var option:GameplayOption = new GameplayOption('Health Drain', 'healthdrain', FLOAT, 0);
		option.scrollSpeed = 1.5;
		option.minValue = 0.0;
		option.maxValue = 2.0;
		option.changeValue = 0.05;
		option.decimals = 2;
		optionsArray.push(option);

		optionsArray.push(new GameplayOption('Opponent Play', 'playasopponent', BOOL, false));
		optionsArray.push(new GameplayOption('Ghost Notes', 'hiddennotes', BOOL, false));
		optionsArray.push(new GameplayOption('Miss Speed Up', 'speedmiss', BOOL, false));
		optionsArray.push(new GameplayOption('Instakill', 'instakill', BOOL, false));
		optionsArray.push(new GameplayOption('Only Sick', 'onlysick', BOOL, false));
		optionsArray.push(new GameplayOption('Random Chart', 'randomchart', BOOL, false));
		optionsArray.push(new GameplayOption('Scroll Invert', 'scrollswap', BOOL, false));
		optionsArray.push(new GameplayOption('Fade In', 'notefadein', BOOL, false));
		optionsArray.push(new GameplayOption('Fade Out', 'notefadeout', BOOL, false));
		optionsArray.push(new GameplayOption('Random Speed', 'randomspeed', BOOL, false));
		optionsArray.push(new GameplayOption('Practice Mode', 'practice', BOOL, false));
		optionsArray.push(new GameplayOption('Botplay', 'botplay', BOOL, false));
	}

	public function getOptionByName(name:String)
	{
		for(i in optionsArray)
		{
			var opt:GameplayOption = i;
			if (opt.name == name)
				return opt;
		}
		return null;
	}

	// (a window that's taller than the game: the panel from its top to its bottom)
	var tallMenu:backend.TallMenu = new backend.TallMenu();
	override function draw():Void
	{
		if(backend.GameScaleMode.menuPaddingY > 0) tallMenu.stretch(modifiersBG, backend.GameScaleMode.menuPaddingY);
		super.draw();
		tallMenu.back();
	}

	public function new()
	{
		super();
		
		bg = new backend.MenuSurface().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0;
		add(bg);
		FlxTween.tween(bg, {alpha: 0.6}, 0.5, {ease: FlxEase.quadInOut});

		modifiersBG = new FlxSprite(640, 0);
		modifiersBG.frames = Paths.getSparrowAtlas('freeplay/modifiers/modifiersBG');
		modifiersBG.animation.addByPrefix('animated', 'idle', 24, true);
		modifiersBG.animation.play('animated');
		modifiersBG.updateHitbox();
		modifiersBG.antialiasing = ClientPrefs.data.antialiasing;
		modifiersBG.scrollFactor.set();
		add(modifiersBG);

		// It slides in from the right
		FlxTween.tween(modifiersBG, {x: 0}, 0.5, {ease: FlxEase.quadInOut});
		FlxTween.tween(this, {menuX: 0}, 0.5, {ease: FlxEase.quadInOut});

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		grpTexts = new FlxTypedGroup<AttachedText>();
		add(grpTexts);

		checkboxGroup = new FlxTypedGroup<CheckboxThingie>();
		add(checkboxGroup);
		
		getOptions();

		for (i in 0...optionsArray.length)
		{
			var optionText:Alphabet = new Alphabet(0, 0, optionsArray[i].name, true);
			optionText.isMenuItem = false;
			optionText.setScale(NAME_SCALE);
			optionText.targetY = i;
			grpOptions.add(optionText);

			if(optionsArray[i].type == BOOL)
			{
				var checkbox:CheckboxThingie = new CheckboxThingie(0, 0, optionsArray[i].getValue() == true);
				checkbox.sprTracker = optionText;
				checkbox.scale.set(0.65, 0.65);
				checkbox.updateHitbox();
				checkbox.offsetX = optionText.width + 100;
				checkbox.offsetY = -20;
				checkbox.ID = i;
				checkboxGroup.add(checkbox);
				rowChecks[i] = checkbox;
			}
			else
			{
				var valueText:AttachedText = new AttachedText(Std.string(optionsArray[i].getValue()), optionText.width + 25, 0, true, VALUE_SCALE);
				valueText.sprTracker = optionText;
				valueText.copyAlpha = true;
				valueText.ID = i;
				grpTexts.add(valueText);
				optionsArray[i].setChild(valueText);
				rowValues[i] = valueText;
			}
			updateTextFrom(optionsArray[i]);
			fitRow(i);
		}

		changeSelection();
		reloadCheckboxes();
	}

	var nextAccept:Int = 5;
	var holdTime:Float = 0;
	var holdValue:Float = 0;
	override function update(elapsed:Float)
	{
		var lerpVal:Float = FlxMath.bound(elapsed * 9.6, 0, 1);
		

		for (num => item in grpOptions.members)
		{
			var targetY:Float = num - curSelected;
			var targetYPos:Float = (FlxG.height * 0.45) + (targetY * 130);

			var parabolaX:Float = (targetY * targetY) * 10;
			var targetXPos:Float = ROW_X + menuX + parabolaX;

			item.y = FlxMath.lerp(item.y, targetYPos, lerpVal);
			item.x = FlxMath.lerp(item.x, targetXPos, lerpVal);
		}

		for (checkbox in checkboxGroup)
		{
			if (checkbox.sprTracker != null)
			{
				checkbox.offsetX = checkbox.sprTracker.width + 150;
			}
		}

		if (isExiting)
		{
			super.update(elapsed);
			return;
		}

		if (controls.UI_UP_P)
			changeSelection(-1);

		if (controls.UI_DOWN_P)
			changeSelection(1);

		if (controls.BACK)
		{
			isExiting = true;
			ClientPrefs.saveSettings();
			FlxG.sound.play(Paths.sound('cancelMenu'));

			FlxTween.tween(bg, {alpha: 0}, 0.5, {ease: FlxEase.quadInOut});
			FlxTween.tween(modifiersBG, {x: 640}, 0.5, {ease: FlxEase.quadInOut});
			FlxTween.tween(this, {menuX: 640}, 0.5, {
				ease: FlxEase.quadInOut,
				onComplete: function(twn:FlxTween) {
					close();
				}
			});
		}

		if(nextAccept <= 0)
		{
			var usesCheckbox:Bool = (curOption.type == BOOL);
			if(usesCheckbox)
			{
				if(controls.ACCEPT)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'));
					curOption.setValue((curOption.getValue() == true) ? false : true);
					curOption.change();
					reloadCheckboxes();
				}
			}
			else
			{
				if(controls.UI_LEFT || controls.UI_RIGHT)
				{
					var pressed = (controls.UI_LEFT_P || controls.UI_RIGHT_P);
					if(holdTime > 0.5 || pressed)
					{
						if(pressed)
						{
							var add:Dynamic = null;
							if(curOption.type != STRING)
								add = controls.UI_LEFT ? -curOption.changeValue : curOption.changeValue;

							switch(curOption.type)
							{
								case INT, FLOAT, PERCENT:
									holdValue = curOption.getValue() + add;
									if(holdValue < curOption.minValue) holdValue = curOption.minValue;
									else if (holdValue > curOption.maxValue) holdValue = curOption.maxValue;

									switch(curOption.type)
									{
										case INT:
											holdValue = Math.round(holdValue);
											curOption.setValue(holdValue);

										case FLOAT, PERCENT:
											holdValue = FlxMath.roundDecimal(holdValue, curOption.decimals);
											curOption.setValue(holdValue);

										default:
									}

								case STRING:
									var num:Int = curOption.curOption;
									if(controls.UI_LEFT_P) --num;
									else num++;

									if(num < 0)
										num = curOption.options.length - 1;
									else if(num >= curOption.options.length)
										num = 0;

									curOption.curOption = num;
									curOption.setValue(curOption.options[num]);
									
									if (curOption.name == "Scroll Type")
									{
										var oOption:GameplayOption = getOptionByName("Scroll Speed");
										if (oOption != null)
										{
											if (curOption.getValue() == "constant")
											{
												oOption.displayFormat = "%v";
												oOption.maxValue = 6;
											}
											else
											{
												oOption.displayFormat = "%vX";
												oOption.maxValue = 3;
												if(oOption.getValue() > 3) oOption.setValue(3);
											}
											updateTextFrom(oOption);
										}
									}

								default:
							}
							updateTextFrom(curOption);
							curOption.change();
							FlxG.sound.play(Paths.sound('scrollMenu'));
						}
						else if(curOption.type != STRING)
						{
							holdValue = Math.max(curOption.minValue, Math.min(curOption.maxValue, holdValue + curOption.scrollSpeed * elapsed * (controls.UI_LEFT ? -1 : 1)));

							switch(curOption.type)
							{
								case INT:
									curOption.setValue(Math.round(holdValue));
								
								case FLOAT, PERCENT:
									var blah:Float = Math.max(curOption.minValue, Math.min(curOption.maxValue, holdValue + curOption.changeValue - (holdValue % curOption.changeValue)));
									curOption.setValue(FlxMath.roundDecimal(blah, curOption.decimals));

								default:
							}
							updateTextFrom(curOption);
							curOption.change();
						}
					}

					if(curOption.type != STRING)
						holdTime += elapsed;
				}
				else if(controls.UI_LEFT_R || controls.UI_RIGHT_R)
					clearHold();
			}

			if(controls.RESET)
			{
				for (i in 0...optionsArray.length)
				{
					var leOption:GameplayOption = optionsArray[i];
					leOption.setValue(leOption.defaultValue);
					if(leOption.type != BOOL)
					{
						if(leOption.type == STRING)
							leOption.curOption = leOption.options.indexOf(leOption.getValue());

						updateTextFrom(leOption);
					}

					if(leOption.name == 'Scroll Speed')
					{
						leOption.displayFormat = "%vX";
						leOption.maxValue = 3;
						if(leOption.getValue() > 3)
							leOption.setValue(3);

						updateTextFrom(leOption);
					}
					leOption.change();
				}
				FlxG.sound.play(Paths.sound('cancelMenu'));
				reloadCheckboxes();
			}
		}

		if(nextAccept > 0) {
			nextAccept -= 1;
		}
		super.update(elapsed);
	}

	function updateTextFrom(option:GameplayOption) {
		var text:String = option.displayFormat;
		var val:Dynamic = option.getValue();
		if(option.type == PERCENT) val *= 100;
		var def:Dynamic = option.defaultValue;
		option.text = text.replace('%v', val).replace('%d', def);

		var index:Int = optionsArray.indexOf(option);
		if(index > -1 && index < grpOptions.length) fitRow(index);
	}

	/**
	 * Makes a row smaller when its name and its value (or checkbox) don't fit between where it starts and the screen's right edge.
	 * In other languages some are longer ("Velocidade de Scroll" and its value went past the edge), and so are some values.
	 */
	function fitRow(index:Int):Void
	{
		var name:Alphabet = grpOptions.members[index];
		if(name == null) return;
		var value:AttachedText = rowValues[index];
		var check:CheckboxThingie = rowChecks[index];

		name.setScale(NAME_SCALE);
		if(value != null) value.setScale(VALUE_SCALE);

		// (the rows two away from the selected one go 40 pixels further right, on the menu's curve: they have to fit there too)
		var room:Float = FlxG.width - ROW_X - 55;
		if(value != null)
		{
			var fullHeight:Float = value.height;
			if(name.width + 25 + value.width > room)
			{
				// the value gets smaller first (down to 0.4), then both
				var valueScale:Float = Math.max(MIN_VALUE_SCALE, VALUE_SCALE * (room - 25 - name.width) / value.width);
				value.setScale(valueScale);
				if(name.width + 25 + value.width > room)
				{
					var fit:Float = (room - 25) / (name.width + value.width);
					name.setScale(NAME_SCALE * fit);
					value.setScale(valueScale * fit);
				}
			}
			value.offsetX = name.width + 25;
			// (a smaller value stays on the same line as the name, its bottom where the full size one has it)
			value.offsetY = fullHeight * (name.scale.y / NAME_SCALE) - value.height;
		}
		else if(check != null)
		{
			// (the checkbox goes 20 pixels after the name)
			var rest:Float = 20 + check.width;
			if(name.width + rest > room) name.setScale(NAME_SCALE * (room - rest) / name.width);
		}
	}

	function clearHold()
	{
		if(holdTime > 0.5)
			FlxG.sound.play(Paths.sound('scrollMenu'));

		holdTime = 0;
	}
	
	function changeSelection(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, optionsArray.length - 1);
		for (num => item in grpOptions.members)
		{
			item.targetY = num - curSelected;
			item.alpha = 0.6;
			if (item.targetY == 0)
				item.alpha = 1;
		}
		for (text in grpTexts)
		{
			text.alpha = 0.6;
			if(text.ID == curSelected)
				text.alpha = 1;
		}
		for (checkbox in checkboxGroup)
		{
			checkbox.alpha = 0.6;
			if(checkbox.ID == curSelected)
				checkbox.alpha = 1;
		}
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function reloadCheckboxes() {
		for (checkbox in checkboxGroup) {
			checkbox.daValue = (optionsArray[checkbox.ID].getValue() == true);
		}
	}
}

class GameplayOption
{
	private var child:Alphabet;
	public var text(get, set):String;
	public var onChange:Void->Void = null;
	public var type:OptionType = BOOL;

	public var showBoyfriend:Bool = false;
	public var scrollSpeed:Float = 50;

	private var variable:String = null;
	public var defaultValue:Dynamic = null;

	public var curOption:Int = 0;
	public var options:Array<String> = null;
	public var changeValue:Dynamic = 1;
	public var minValue:Dynamic = null;
	public var maxValue:Dynamic = null;
	public var decimals:Int = 1;

	public var displayFormat:String = '%v';
	public var name:String = 'Unknown';

	public function new(name:String, variable:String, type:OptionType, defaultValue:Dynamic = 'null variable value', ?options:Array<String> = null)
	{
		_name = name;
		this.name = Language.getPhrase('setting_$name', name);
		this.variable = variable;
		this.type = type;
		this.defaultValue = defaultValue;
		this.options = options;

		if(defaultValue == 'null variable value')
		{
			switch(type)
			{
				case BOOL:
					defaultValue = false;
				case INT, FLOAT:
					defaultValue = 0;
				case PERCENT:
					defaultValue = 1;
				case STRING:
					defaultValue = '';
					if(options.length > 0)
						defaultValue = options[0];

				default:
			}
		}

		if(getValue() == null)
			setValue(defaultValue);

		switch(type)
		{
			case STRING:
				var num:Int = options.indexOf(getValue());
				if(num > -1)
					curOption = num;

			case PERCENT:
				displayFormat = '%v%';
				changeValue = 0.01;
				minValue = 0;
				maxValue = 1;
				scrollSpeed = 0.5;
				decimals = 2;

			default:
		}
	}

	public function change()
	{
		if(onChange != null)
			onChange();
	}

	public function getValue():Dynamic
		return ClientPrefs.data.gameplaySettings.get(variable);

	public function setValue(value:Dynamic)
		ClientPrefs.data.gameplaySettings.set(variable, value);

	public function setChild(child:Alphabet)
		this.child = child;

	var _name:String = null;
	var _text:String = null;
	private function get_text()
		return _text;

	private function set_text(newValue:String = '')
	{
		if(child != null)
		{
			_text = newValue;
			child.text = Language.getPhrase('setting_$_name-$_text', _text);
			return _text;
		}
		return null;
	}
}