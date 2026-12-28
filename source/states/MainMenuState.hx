package states;

import flixel.effects.FlxFlicker;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;
import options.OptionsMenu;

// A button around the disc (MainMenuState.placeOnWheel()): its own size, the width of the picture it shows, how much it's shrunk to
// fit, the size its place gives it, how many times that a script made it, and where it was put
private typedef WheelLook = {width:Float, height:Float, shown:Float, fit:Float, base:Float, scaleX:Float, scaleY:Float, x:Float, y:Float};

enum MainMenuColumn {
	LEFT;
	CENTER;
	RIGHT;
	CLOSE;
}

/**
 * The main menu: the buttons around a disc that turns (objects.MenuWheel), with the achievements, the options and the X that closes
 * the game on the top right. With the Main Menu Style option on Classic it's Psych Engine's: the list in the middle, the
 * achievements on the bottom left, the options on the bottom right.
 */
class MainMenuState extends MusicBeatState implements psychlua.StateScripts.NamedObjects
{
	public static var psychEngineVersion:String = '1.0.4';
	public static var vSliceVersion:String = '0.9 Preview #5';
	public static var vortexEngineVersion:String = '1.8.1'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;

	// (V-Slice's name for it: the option the menu opens on)
	public static var rememberedSelectedIndex(get, set):Int;
	static function get_rememberedSelectedIndex():Int return curSelected;
	static function set_rememberedSelectedIndex(value:Int):Int return curSelected = value;
	public static var curColumn:MainMenuColumn = CENTER;

	var allowMouse:Bool = true; //Turn this off to block mouse movement in menus

	var menuItems:MainMenuItemList;
	var leftItem:FlxSprite;
	var rightItem:FlxSprite;
	var closeItem:FlxSprite;

	//Centered/Text options
	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		'online',
		'gallery',
		#if MODS_ALLOWED 'mods', #end
		'credits'
	];

	var leftOption:String = #if ACHIEVEMENTS_ALLOWED 'achievements' #else null #end;
	var rightOption:String = 'options';

	var galleryUnlocked:Bool = true;

	/**
	 * What V-Slice's main menu has, for the scripts of its mods that change it: its backgrounds (`bg` is its first member) and the
	 * screen it goes to (`startExitState()`). This menu is the engine's own: those backgrounds are there but aren't seen, the
	 * options the mods add to the list (`menuItems.addItem()`) are kept out of it, and its options stay where they are.
	 */
	public var bg:FlxSprite;
	public var magenta:FlxSprite;

	var menuBG:FlxSprite;
	var menuFlash:FlxSprite;

	// The Christmas theme, in December (backend.Seasonal): `images/snowbg.png` over the background (the gifts in the snow, drawn
	// to fit `menuBG`) and snow falling (objects.MenuSnow)
	var snowBG:FlxSprite;
	var snow:objects.MenuSnow;

	/**
	 * The texts on the bottom corners of the screen, with the names V-Slice gives them: its mods write on them.
	 */
	public var leftWatermarkText:FlxText;
	public var rightWatermarkText:FlxText;

	// (above the text V-Slice's mods write on, which they make taller)
	var vortexVer:FlxText;
	var vsliceVer:FlxText;
	//var psychVer:FlxText;

	// The disc the buttons go around, null with the Classic style
	public var wheel:objects.MenuWheel;
	var style:String;
	// The size of each button on the disc: its own, and what it was last given (a script or a layout may make it bigger)
	var wheelLooks:Map<FlxSprite, WheelLook> = [];
	// The button the disc turns to: not the one the mouse is only over, which would go away from it
	var wheelSelected:Int = 0;
	var listSeen:Bool = true;

	// The list doesn't fit on the screen: it goes up and down with the selected option, the background a little with it
	var menuScroll:Float = 0;
	var itemsBaseY:Array<Float> = [];
	// Where each option of the list was last put, and the ones a script moved since (`freeplay.x = 100;`): those stay where it put them
	var placedAt:Map<FlxSprite, Array<Float>> = [];
	var movedX:Map<FlxSprite, Bool> = [];
	var movedY:Map<FlxSprite, Bool> = [];
	var itemsScroll:Float = 0;
	var bgScroll:Float = 0.25;
	var bgBaseY:Float = 0;

	// (the Widescreen option: the size the menu was laid out on, to place its things again when the window changes size)
	var wideMenu:Bool = false;
	var laidWidth:Float = 0;
	var laidHeight:Float = 0;

	// The size the menu is laid out on: its camera's, the whole window with the Widescreen option (backend.GameScaleMode.widenMenu())
	var screenWidth(get, never):Float;
	function get_screenWidth():Float return (FlxG.camera != null) ? FlxG.camera.width : FlxG.width;
	var screenHeight(get, never):Float;
	function get_screenHeight():Float return (FlxG.camera != null) ? FlxG.camera.height : FlxG.height;

	#if HSCRIPT_ALLOWED
	override function destroy()
	{
		backend.VSliceScripts.endMenu(this);
		super.destroy();
	}
	#end

	public var uiStateMachine:funkin.ui.UIStateMachine = new funkin.ui.UIStateMachine();

	/**
	 * Opens a prompt over the menu (V-Slice's), calling `onClose` when it closes.
	 */
	public function openPrompt(prompt:flixel.FlxSubState, onClose:Void->Void):Void
	{
		uiStateMachine.transition(funkin.ui.UIStateMachine.UIState.Interacting);
		persistentUpdate = false;
		prompt.closeCallback = function() if(onClose != null) onClose();
		openSubState(prompt);
	}

	override function create()
	{
		PlayState.isStoryMode = false;
		// (the menu music's beats, not the ones of the last song played)
		Conductor.bpmChangeMap = [];
		Conductor.bpm = TitleState.menuMusicBPM;

		// (like V-Slice: entering while the screen fades in, which still takes keys)
		uiStateMachine.transition(funkin.ui.UIStateMachine.UIState.EnteringMainMenu);
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence(Language.getPhrase('discord_main_menu', 'In the Main Menu'), null, 'menu');
		#end

		persistentUpdate = persistentDraw = true;
		backend.UpdateChecker.start();

		// (the menu's music, if something stopped it: a mod's button that fades it out on its way to its own menu, left halfway)
		if (FlxG.sound.music == null || !FlxG.sound.music.playing)
			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);

		// (the Widescreen option: the menu covers the whole window, its things placed on the camera's size, see screenWidth)
		var wide:Bool = backend.GameScaleMode.widenMenu(FlxG.camera);
		wideMenu = wide;


		// (V-Slice's two backgrounds, for its scripts: the engine's are menuBG and menuFlash. With a picture of their own, since
		// scripts look at it: Spooky Mix reads `magenta.graphic.key` on every frame, which failing every frame left phones at 3 FPS)
		bg = new FlxSprite().makeGraphic(1, 1, 0x00000000);
		bg.visible = false;
		add(bg);
		magenta = new FlxSprite().makeGraphic(1, 1, 0x00000000);
		magenta.visible = false;

		menuBG = makeBackground('menuBG', wide);
		add(menuBG);

		menuFlash = makeBackground('menuDesat', wide);
		menuFlash.visible = false;
		menuFlash.color = 0xFFfd719b;
		add(menuFlash);
		bgBaseY = menuBG.y;

		style = ClientPrefs.data.mainMenuStyle;
		menusFrom = ClientPrefs.data.menusFrom;
		if (style != 'Classic')
		{
			wheel = new objects.MenuWheel(screenHeight);
			add(wheel);
		}

		if (backend.Seasonal.christmas)
		{
			// (the gifts are drawn for the engine's own background: not over one a mod put in its place)
			if (!backend.Seasonal.modHasImage('images/menuBG.png'))
			{
				snowBG = makeBackground('snowbg', wide);
				add(snowBG);
			}
			snow = new objects.MenuSnow(screenWidth, screenHeight);
			add(snow);
		}

		menuItems = new MainMenuItemList(this);
		add(menuItems);

		// Uncomment this if you want the gallery to unlock only after the player finishes Week 1.
		//galleryUnlocked = (Highscore.getWeekScore('week1', 0) > 0 || Highscore.getWeekScore('week1', 1) > 0 || Highscore.getWeekScore('week1', 2) > 0);

		for (option in optionShit)
			menuItems.add(makeOptionSprite(option, 0, 0));
		layoutOptions();

		var cornerY:Float = screenHeight - 300;
		if (leftOption != null)
		{
			leftItem = makeOptionSprite(leftOption, 60, cornerY);
			add(leftItem);
		}
		if (rightOption != null)
		{
			rightItem = makeOptionSprite(rightOption, 0, cornerY);
			rightItem.x = screenWidth - 60 - rightItem.width;
			add(rightItem);
		}
		closeItem = makeOptionSprite('close', 0, 20);
		closeItem.x = screenWidth - 20 - closeItem.width;
		add(closeItem);
		if (wheel != null) placeCorners();

		vortexVer = makeVersionText("Vortex Engine v" + vortexEngineVersion  + " + PE: 1.0.4", screenHeight - 74);
		vsliceVer = makeVersionText("V-Slice v" + vSliceVersion, screenHeight - 94);
		//psychVer = makeVersionText("Psych Engine v" + psychEngineVersion, screenHeight - 54);
		// Empty until a V-Slice mod writes on it (see cleanWatermark())
		leftWatermarkText = makeVersionText("", screenHeight - 34);

		// Empty until a V-Slice mod writes on it (its name and version, usually)
		rightWatermarkText = new FlxText(0, screenHeight - 34, screenWidth - 12, "", 14);
		rightWatermarkText.scrollFactor.set();
		rightWatermarkText.antialiasing = ClientPrefs.data.antialiasing;
		rightWatermarkText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(rightWatermarkText);

		#if HSCRIPT_ALLOWED
		// The modules of V-Slice mods that do things on the main menu
		if (!psychlua.StateScripts.plain)
		{
			backend.VSliceScripts.startMenu(this, true, true);
			backend.VSliceScripts.menuOpened(this);
		}
		#end

		if (curColumn == LEFT && leftItem == null) curColumn = CENTER;
		changeItem();
		menuScroll = scrollTarget();
		turnWheel(true);
		placeScrolled();
		laidWidth = screenWidth;
		laidHeight = screenHeight;

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end
	}

	function makeBackground(image:String, wide:Bool):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		sprite.scrollFactor.set();
		if (wide)
			backend.GameScaleMode.cover(sprite, FlxG.camera, 1.175, 60);
		else
		{
			sprite.setGraphicSize(Std.int(sprite.width * 1.175));
			sprite.updateHitbox();
		}
		sprite.x = backend.MenuPicture.placeX(sprite, screenWidth / 2, screenWidth);
		sprite.y = (screenHeight - sprite.height) / 2;
		return sprite;
	}

	function makeVersionText(text:String, y:Float):FlxText
	{
		var version:FlxText = new FlxText(12, y, 0, text, 14);
		version.scrollFactor.set();
		version.antialiasing = ClientPrefs.data.antialiasing;
		version.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(version);
		return version;
	}

	function makeOptionSprite(name:String, x:Float, y:Float):FlxSprite
	{
		var menuItem:FlxSprite = new FlxSprite(x, y);
		// (a mod's button can be only a picture, "menu_freeplay.png" with no .xml: see objects.ImageButtonFrames)
		var image:String = 'mainmenu/menu_$name';
		var plain:flixel.graphics.frames.FlxAtlasFrames = objects.ImageButtonFrames.hasAtlas(image) ? null : objects.ImageButtonFrames.make(image, name);
		menuItem.frames = (plain != null) ? plain : Paths.getSparrowAtlas(image);
		menuItem.animation.addByPrefix('idle', '$name idle', 24, true);
		menuItem.animation.addByPrefix('selected', '$name selected', 24, true);
		menuItem.animation.play('idle');
		menuItem.updateHitbox();

		menuItem.antialiasing = ClientPrefs.data.antialiasing;
		menuItem.scrollFactor.set();
		if (name == 'gallery' && !galleryUnlocked) menuItem.color = 0xFF444444;
		return menuItem;
	}

	/**
	 * Opens the options menu right on top of this one, with this menu right where it was when it's left.
	 */
	function openOptions():Void
	{
		selectedSomethin = true;
		OptionsState.onPlayState = false;

		#if HSCRIPT_ALLOWED
		// (a mod changes the options' screen or has its own: that screen is opened, not the menu alone over this one)
		if (psychlua.StateScripts.hasFiles('OptionsState', false))
		{
			FlxTransitionableState.skipNextTransIn = true; //(the screen is black already)
			MusicBeatState.switchState(new OptionsState());
			return;
		}
		#end

		var menu:OptionsMenu = new OptionsMenu(false, true);
		menu.onClosed = optionsClosed;
		openSubState(menu);
		// (from black, like a screen that was switched to: the options don't take keys until it's over)
		menu.openSubState(new CustomFadeTransition(0.5, true));
	}

	var menusFrom:String;

	function optionsClosed():Void
	{
		if (style != ClientPrefs.data.mainMenuStyle || menusFrom != ClientPrefs.data.menusFrom)
		{
			// (the Main Menu Style or the Menus From option was changed: made again with it)
			MusicBeatState.switchState(new MainMenuState());
			return;
		}

		// the menu as it was before the options were picked (the other items faded out with them)
		menuFlash.visible = false;
		for (memb in allItems())
		{
			FlxTween.cancelTweensOf(memb);
			memb.alpha = 1;
			memb.visible = isOn(memb);
		}
		selectedSomethin = false;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence(Language.getPhrase('discord_main_menu', 'In the Main Menu'), null, 'menu');
		#end
	}

	var selectedSomethin:Bool = false;

	var timeNotMoving:Float = 0;
	override function update(elapsed:Float)
	{
		if (wideMenu && (screenWidth != laidWidth || screenHeight != laidHeight)) followWindow();
		checkTurnedOff();

		// (the beats of the menu's music, like V-Slice's main menu has: its mods' modules bop things with them)
		if (FlxG.sound.music != null && FlxG.sound.music.playing) Conductor.songPosition = FlxG.sound.music.time;

		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		// a new version came out (the menu waits under the message, which puts this back when it's closed)
		if (!selectedSomethin && subState == null && backend.UpdateChecker.shouldWarn())
		{
			persistentUpdate = false;
			openSubState(new substates.OutdatedSubState());
		}

		if (!selectedSomethin && subState == null && menuItems.enabled && !menuItems.busy && uiStateMachine.canInteract())
		{
			if (wheel != null) wheelKeys();
			else
			{
				if (controls.UI_UP_P)
				{
					if (curColumn == RIGHT && isOn(closeItem)) selectColumn(CLOSE);
					else changeItem(-1);
				}

				if (controls.UI_DOWN_P)
				{
					if (curColumn == CLOSE && isOn(rightItem)) selectColumn(RIGHT);
					else changeItem(1);
				}
			}

			var allowMouse:Bool = allowMouse;
			if (allowMouse && ((FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0) || FlxG.mouse.justPressed)) //FlxG.mouse.deltaScreenX/Y checks is more accurate than FlxG.mouse.justMoved
			{
				allowMouse = false;
				FlxG.mouse.visible = true;
				timeNotMoving = 0;

				var selectedItem:FlxSprite = columnItem(curColumn);

				var corner:Null<MainMenuColumn> = null;
				if (isOver(closeItem)) corner = CLOSE;
				else if (isOver(leftItem)) corner = LEFT;
				else if (isOver(rightItem)) corner = RIGHT;

				if (corner != null)
				{
					allowMouse = true;
					if (selectedItem != columnItem(corner)) selectColumn(corner);
				}
				else
				{
					var dist:Float = -1;
					var distItem:Int = -1;
					for (i in 0...optionShit.length)
					{
						var memb:FlxSprite = menuItems.members[i];
						if (isOver(memb))
						{
							var middle:FlxPoint = memb.getGraphicMidpoint();
							var distance:Float = Math.sqrt(Math.pow(middle.x + shownBy.x - FlxG.mouse.screenX, 2) + Math.pow(middle.y + shownBy.y - FlxG.mouse.screenY, 2));
							middle.put();
							if (dist < 0 || distance < dist)
							{
								dist = distance;
								distItem = i;
								allowMouse = true;
							}
						}
					}

					if (distItem != -1 && selectedItem != menuItems.members[distItem])
					{
						curColumn = CENTER;
						curSelected = distItem;
						changeItem(0, false, false);
					}
				}
			}
			else
			{
				timeNotMoving += elapsed;
				if (timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			if (wheel == null) switch (curColumn)
			{
				case CENTER:
					if (controls.UI_LEFT_P && isOn(leftItem)) selectColumn(LEFT);
					else if (controls.UI_RIGHT_P && isOn(rightItem)) selectColumn(RIGHT);
					else if (controls.UI_RIGHT_P && isOn(closeItem)) selectColumn(CLOSE);

				case LEFT:
					if (controls.UI_RIGHT_P) selectColumn(CENTER);

				case RIGHT:
					if (controls.UI_LEFT_P) selectColumn(CENTER);

				case CLOSE:
					if (controls.UI_LEFT_P) selectColumn(CENTER);
			}

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			// (not on the frame BACK already left the menu)
			if (!selectedSomethin && (controls.ACCEPT || (FlxG.mouse.justPressed && allowMouse)))
				selectOption();

			#if desktop
			if (!selectedSomethin && controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.menuUpdate(elapsed);
		#end
		if (wheel != null)
		{
			// (a mod that hides the list to put its own there doesn't want the disc either)
			if (listSeen != menuItems.visible) wheel.visible = listSeen = menuItems.visible;
			wheel.picked = selectedSomethin;
		}
		super.update(elapsed);

		// (as the camera following the selected option did on Psych, at its speed)
		menuScroll = FlxMath.lerp(scrollTarget(), menuScroll, Math.exp(-elapsed * 9.6));
		placeScrolled();
		placeVersionTexts();
	}

	function selectOption():Void
	{
		var option:String;
		var item:FlxSprite;
		switch (curColumn)
		{
			case CENTER:
				option = optionShit[curSelected];
				item = menuItems.members[curSelected];
				if (!isOn(item)) return;
				turnWheel();
				// (one a mod added, or one of the engine's a mod gave something else to do: it does what its script says)
				var given:Dynamic = engineCallbacks.get(engineOptionName(curSelected));
				if (option.startsWith(SCRIPT_OPTION) || given != null)
				{
					pickScriptOption(item, given);
					return;
				}
			case LEFT:
				option = leftOption;
				item = leftItem;
			case RIGHT:
				option = rightOption;
				item = rightItem;
			case CLOSE:
				option = 'close';
				item = closeItem;
		}
		if (!isOn(item)) return;

		if (option == 'gallery' && !galleryUnlocked)
		{
			FlxG.sound.play(Paths.sound('lockedElementInteract'));
			FlxG.camera.shake(0.005, 0.1);
			return;
		}

		FlxG.mouse.visible = false;
		if (option == 'options')
		{
			// (the options open right over the menu, like the other items: the item flickers, the screen fades to black and the options
			// come in from it. They opened at once, with the key or the click that picked them still held, which could change a setting)
			FlxG.sound.play(Paths.sound('confirmMenu'));
			selectedSomethin = true;
			if (ClientPrefs.data.flashing)
				FlxFlicker.flicker(menuFlash, 1.1, 0.15, false);
			FlxFlicker.flicker(item, 1, 0.06, true, false, function(flick:FlxFlicker)
			{
				CustomFadeTransition.finishCallback = openOptions;
				openSubState(new CustomFadeTransition(0.5, false));
			});
			for (memb in allItems())
			{
				if (memb == item) continue;
				FlxTween.cancelTweensOf(memb);
				FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
			}
			return;
		}

		FlxG.sound.play(Paths.sound('confirmMenu'));
		selectedSomethin = true;

		if (ClientPrefs.data.flashing && option != 'close')
			FlxFlicker.flicker(menuFlash, 1.1, 0.15, false);

		FlxFlicker.flicker(item, (option == 'close') ? 0.5 : 1, 0.06, false, false, function(flick:FlxFlicker)
		{
			switch (option)
			{
				case 'story_mode':
					MusicBeatState.switchState(new StoryMenuState());
				case 'freeplay':
					if (ClientPrefs.data.freeplayStyle == 'V-Slice')
					{
						var freeplayMenu = new states.FreeplayStateVslice();
						#if HSCRIPT_ALLOWED
						freeplayMenu.pickPlayer(); //(modules ask who it's for)
						if (backend.VSliceScripts.askFreeplay(freeplayMenu))
						{
							// (a mod's own Freeplay is on its way. If it isn't, the menu goes on)
							FlxTimer.wait(1.5, backToMenu);
							return;
						}
						#end
						MusicBeatState.switchState(freeplayMenu);
					}
					else
						MusicBeatState.switchState(new states.FreeplayState());
				case 'online':
					MusicBeatState.switchState(new states.MultiplayerMenuState());
				case 'gallery':
					MusicBeatState.switchState(new GalleryState());

				#if MODS_ALLOWED
				case 'mods':
					MusicBeatState.switchState(new ModsMenuState());
				#end

				#if ACHIEVEMENTS_ALLOWED
				case 'achievements':
					MusicBeatState.switchState(new AchievementsMenuState());
				#end

				case 'credits':
					MusicBeatState.switchState(new CreditsState());
				case 'close':
					backend.Native.AppExit.exit();
				default:
					trace('Menu Item ${option} doesn\'t do anything');
					selectedSomethin = false;
					item.visible = true;
			}
		});

		for (memb in allItems())
		{
			if (memb == item) continue;
			FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
		}
	}

	function backToMenu():Void
	{
		selectedSomethin = false;
		for (memb in allItems())
		{
			FlxTween.cancelTweensOf(memb);
			memb.alpha = 1;
			memb.visible = isOn(memb);
		}
	}

	function allItems():Array<FlxSprite>
	{
		var items:Array<FlxSprite> = [for (memb in menuItems.members) if (memb != null) memb];
		for (corner in [leftItem, rightItem, closeItem])
			if (corner != null) items.push(corner);
		return items;
	}

	function columnItem(column:MainMenuColumn):FlxSprite
	{
		return switch (column)
		{
			case CENTER: menuItems.members[curSelected];
			case LEFT: leftItem;
			case RIGHT: rightItem;
			case CLOSE: closeItem;
		}
	}

	function selectColumn(column:MainMenuColumn):Void
	{
		curColumn = column;
		changeItem();
	}

	// Where the list should be for the selected option to be in sight (the camera's spot on Psych)
	function scrollTarget():Float
	{
		if (itemsScroll <= 0) return 0;
		var item:FlxSprite = menuItems.members[curSelected];
		if (item == null) return 0;
		var lift:Float = (shownCount > 4) ? shownCount * 8 : 0;
		return (itemsBaseY[curSelected] + item.height / 2) - lift - screenHeight / 2;
	}

	function placeScrolled():Void
	{
		for (i in 0...optionShit.length)
		{
			var item:FlxSprite = menuItems.members[i];
			if (item == null || i >= itemsBaseY.length) continue;
			if (wheel != null)
			{
				placeOnWheel(i, item);
				continue;
			}
			var last:Array<Float> = placedAt.get(item);
			if (last == null) placedAt.set(item, last = [Math.NaN, Math.NaN]);
			else
			{
				if (item.x != last[0]) movedX.set(item, true);
				if (item.y != last[1]) movedY.set(item, true);
			}
			if (!movedX.exists(item)) item.x = (screenWidth - item.width) / 2;
			if (!movedY.exists(item)) item.y = itemsBaseY[i] - menuScroll * itemsScroll;
			last[0] = item.x;
			last[1] = item.y;
		}
		for (layer in [menuBG, menuFlash, snowBG])
			if (layer != null) layer.y = bgBaseY - menuScroll * bgScroll;
	}

	// Where a button goes around the disc, bigger the nearer it is to the front. What a script or a layout does to it is kept: a place
	// it's put on stays, and a size is times the one it has here
	function placeOnWheel(index:Int, item:FlxSprite):Void
	{
		var look:WheelLook = wheelLooks.get(item);
		if (look == null)
		{
			var width:Float = item.width / Math.abs(item.scale.x);
			look = {width: width, height: item.height / Math.abs(item.scale.y), shown: item.frameWidth, fit: Math.min(1, 760 / width),
				base: 1, scaleX: 1, scaleY: 1, x: Math.NaN, y: Math.NaN};
			wheelLooks.set(item, look);
		}
		else
		{
			if (item.x != look.x) movedX.set(item, true);
			if (item.y != look.y) movedY.set(item, true);
		}

		// (one that was given a place doesn't change size as the others go round)
		var distance:Float = wheel.distanceTo(wheelPlaces[index]);
		var own:Bool = movedX.exists(item) || movedY.exists(item);
		var size:Float = own ? ((curColumn == CENTER && index == curSelected) ? 0 : 1) : distance;
		var base:Float = objects.MenuWheel.sizeAt(size) * look.fit;

		if (item.scale.x != look.scaleX * look.base || item.scale.y != look.scaleY * look.base)
		{
			look.scaleX = item.scale.x / look.base;
			look.scaleY = item.scale.y / look.base;
		}
		if (base != look.base)
		{
			look.base = base;
			item.scale.set(look.scaleX * base, look.scaleY * base);
			item.width = look.width * Math.abs(item.scale.x);
			item.height = look.height * Math.abs(item.scale.y);
			centerItem(item);
		}

		// (the picture of a selected button is wider: it starts at the same place)
		if (!movedX.exists(item)) item.x = wheel.edgeX(distance) + (look.shown * Math.abs(item.scale.x) - item.width) / 2;
		if (!movedY.exists(item)) item.y = wheel.middleY(distance) - item.height / 2;
		look.x = item.x;
		look.y = item.y;
	}

	// The picture of a button on the middle of it, whichever size it has now
	function centerItem(item:FlxSprite):Void
	{
		item.centerOffsets();
		if (wheel == null) return;
		item.centerOrigin();
		var look:WheelLook = wheelLooks.get(item);
		if (look != null) look.shown = item.frameWidth;
	}

	// The three on the top right, in a row: the options first, so that right goes to them as it does on the Classic style
	function placeCorners():Void
	{
		var right:Float = screenWidth - 20;
		for (item in [closeItem, leftItem, rightItem])
		{
			if (item == null) continue;
			if (item != closeItem)
			{
				item.scale.set(0.5, 0.5);
				item.updateHitbox();
			}
			item.setPosition(right - item.width, 78 - item.height / 2);
			right = item.x - 20;
		}
	}

	/** If a button is one of those that go around the disc, by the name it has for the scripts and the layouts. */
	public function isOnWheel(name:String):Bool
	{
		if (wheel == null) return false;
		for (option in optionShit)
			if (option != null && (option == name || (option.startsWith(SCRIPT_OPTION) && option.substr(SCRIPT_OPTION.length) == name))) return true;
		return false;
	}

	/** A button a layout had put somewhere isn't placed by it anymore: it goes back to its place on the list. */
	public function letGo(item:FlxSprite):Void
	{
		movedX.remove(item);
		movedY.remove(item);
		var last:Array<Float> = placedAt.get(item);
		if (last != null)
		{
			last[0] = item.x;
			last[1] = item.y;
		}
		var look:WheelLook = wheelLooks.get(item);
		if (look != null)
		{
			look.x = item.x;
			look.y = item.y;
		}
	}

	var shownBy:FlxPoint = FlxPoint.get();

	// How far from its place a layout draws a button, in `shownBy`. False: it isn't drawn
	function findShown(item:FlxSprite):Bool
	{
		if (backend.MenuLayout.pointFor(item, 0, 0, shownBy) == null) return false;
		shownBy.negate();
		return true;
	}

	// If the mouse is on a button, where it's seen
	function isOver(item:FlxSprite):Bool
	{
		if (!isOn(item) || !findShown(item)) return false;
		if (shownBy.x == 0 && shownBy.y == 0) return FlxG.mouse.overlaps(item);
		var x:Float = item.x;
		var y:Float = item.y;
		item.setPosition(x + shownBy.x, y + shownBy.y);
		var over:Bool = FlxG.mouse.overlaps(item);
		item.setPosition(x, y);
		return over;
	}

	// The disc turns to the selected button
	function turnWheel(now:Bool = false):Void
	{
		if (wheel == null) return;
		wheelSelected = curSelected;
		wheel.turnTo(wheelPlaces[wheelSelected], shownCount, now);
	}

	// Up and down (and the mouse's wheel) go round the disc, right goes to the three on the top right, one by one, and left comes back
	function wheelKeys():Void
	{
		var corners:Array<MainMenuColumn> = [for (column in [RIGHT, LEFT, CLOSE]) if (isOn(columnItem(column))) column];
		var corner:Int = corners.indexOf(curColumn);

		if (controls.UI_RIGHT_P && corner < corners.length - 1) selectColumn(corners[corner + 1]);
		else if (controls.UI_LEFT_P && corner >= 0) selectColumn((corner > 0) ? corners[corner - 1] : CENTER);
		else if (controls.UI_DOWN_P)
		{
			if (corner >= 0) selectColumn(CENTER);
			else changeItem(1);
		}
		else if (controls.UI_UP_P)
		{
			if (corner < 0) changeItem(-1);
		}
		else if (allowMouse && FlxG.mouse.wheel != 0) changeItem((FlxG.mouse.wheel > 0) ? -1 : 1);
	}

	override function beatHit():Void
	{
		super.beatHit();
		if (wheel != null) wheel.beat();
	}

	/**
	 * The buttons by their names, for the screen's scripts: `freeplay.x = 100;`, `story_mode.y = 20;`, `credits.visible = false;`,
	 * and `options`, `achievements` and `close` for the ones in the corners. A button of the list moved by a script stays there.
	 * `freeplay.active = false;` turns one off (see checkTurnedOff()).
	 */
	public function scriptObjects():Map<String, Dynamic>
	{
		var objects:Map<String, Dynamic> = [];
		for (num => option in optionShit)
		{
			var item:FlxSprite = menuItems.members[num];
			if (item == null || option == null) continue;
			var name:String = option.startsWith(SCRIPT_OPTION) ? option.substr(SCRIPT_OPTION.length) : option;
			if (!objects.exists(name)) objects.set(name, item);
		}
		if (leftItem != null && leftOption != null) objects.set(leftOption, leftItem);
		if (rightItem != null && rightOption != null) objects.set(rightOption, rightItem);
		if (closeItem != null) objects.set('close', closeItem);
		return objects;
	}

	// V-Slice's mods add lines to `leftWatermarkText` (and move it up for them): it stays on the screen, with the engine's own
	// versions above it
	function placeVersionTexts():Void
	{
		if (leftWatermarkText == null || vortexVer == null || vsliceVer == null) return;

		var bottom:Float = screenHeight - 14;
		cleanWatermark();
		if (leftWatermarkText.y + leftWatermarkText.height > bottom) leftWatermarkText.y = bottom - leftWatermarkText.height;
		var top:Float = (leftWatermarkText.text.length > 0) ? leftWatermarkText.y : bottom;
		//psychVer.y = leftWatermarkText.y - 20;
		vortexVer.y = stackCornerTexts(top) - 20;
		vsliceVer.y = vortexVer.y - 20;
	}

	// On V-Slice that text is the game's version, so the mods that write on it put the version again on a line of its own ("Friday Night
	// Funkin': 0.8.0"). Here the version has its own text (vsliceVer): that line is left out
	var cleanedText:String = '';

	function cleanWatermark():Void
	{
		var text:String = leftWatermarkText.text;
		if (text == cleanedText) return;

		var version:EReg = new EReg("^\\s*(friday night funkin'?|fnf|v-?slice)?\\s*[:-]?\\s*v?" + EReg.escape(funkin.util.Constants.VERSION) + "\\s*$", 'i');
		var lines:Array<String> = text.split('\n');
		var kept:Array<String> = lines.filter(function(line) return !version.match(line));
		// (a mod that adds its line to the version finds nothing before it)
		while (kept.length > 0 && kept[0].trim().length == 0) kept.shift();
		if (kept.length < lines.length)
		{
			var before:Float = leftWatermarkText.height;
			leftWatermarkText.text = kept.join('\n');
			leftWatermarkText.y += before - leftWatermarkText.height;
		}
		cleanedText = leftWatermarkText.text;
	}

	// The texts mods add of their own on that corner (their name and version), each on a spot that doesn't look at the others': with
	// more than one mod they were all over each other. They go one over another, from the lowest one, between the text V-Slice's mods
	// write on and the engine's versions
	var cornerTexts:Array<{text:FlxText, own:Float, placed:Float}> = [];
	var seenTexts:Array<FlxText> = [];

	function stackCornerTexts(top:Float):Float
	{
		for (member in members)
		{
			if (member == null || !Std.isOfType(member, FlxText)) continue;
			var text:FlxText = cast member;
			if (seenTexts.contains(text)) continue;
			seenTexts.push(text);
			if (text == leftWatermarkText || text == rightWatermarkText || text == vortexVer || text == vsliceVer) continue;

			var fromLeft:Bool = text.autoSize || text.alignment == LEFT;
			if (fromLeft && text.x < 60 && text.scrollFactor.y == 0 && text.height < 60 && text.y < screenHeight && text.y + text.height > screenHeight - 94)
				cornerTexts.push({text: text, own: text.y, placed: text.y});
		}
		if (cornerTexts.length == 0) return top;

		// (one its script moves later is the script's)
		cornerTexts = cornerTexts.filter(function(corner) return members.contains(corner.text) && Math.abs(corner.text.y - corner.placed) < 0.01);
		haxe.ds.ArraySort.sort(cornerTexts, function(a, b) return (a.own == b.own) ? 0 : ((a.own > b.own) ? -1 : 1));
		for (corner in cornerTexts)
		{
			if (!corner.text.exists || !corner.text.visible) continue;
			top -= corner.text.height;
			corner.text.y = corner.placed = top;
		}
		return top;
	}

	/**
	 * Leaves the menu for another screen (V-Slice's, which its mods' scripts call to open one of their own).
	 */
	public function startExitState(nextState:flixel.FlxState):Void
	{
		if (nextState == null) return;
		selectedSomethin = true;
		MusicBeatState.switchState(nextState);
	}

	function changeItem(change:Int = 0, silent:Bool = false, turn:Bool = true)
	{
		if (change != 0) curColumn = CENTER;
		var count:Int = optionShit.length;
		curSelected = FlxMath.wrap(curSelected + change, 0, count - 1);
		// (past the buttons scripts turned off, the way it was going: story mode goes down to what comes after freeplay)
		var step:Int = (change < 0) ? -1 : 1;
		var tries:Int = 0;
		while (!isOn(menuItems.members[curSelected]) && tries < count)
		{
			curSelected = FlxMath.wrap(curSelected + step, 0, count - 1);
			tries++;
		}
		if (!silent) FlxG.sound.play(Paths.sound('scrollMenu'));

		for (item in allItems())
		{
			item.animation.play('idle');
			centerItem(item);
		}
		if (turn && curColumn == CENTER) turnWheel();

		var selectedItem:FlxSprite = columnItem(curColumn);
		if (!isOn(selectedItem))
		{
			curColumn = CENTER;
			selectedItem = menuItems.members[curSelected];
		}
		selectedItem.animation.play('selected');
		centerItem(selectedItem);
		if (menuItems != null) menuItems.onChange.dispatch(selectedItem);
	}

	// ------------------------------------------------------------------------------------------
	// Options V-Slice mods add (`menuItems.addItem('gallery', item)`, `createMenuItem()`): they go on the list after the engine's,
	// and do what their scripts say when they're picked (`callback`), like on V-Slice. On phones they're touched like the others
	// ------------------------------------------------------------------------------------------

	static inline final SCRIPT_OPTION:String = 'mod:';

	/**
	 * Puts an option a mod made on the list (or in the place of the one of that name it added before).
	 */
	public function addScriptOption(name:String, item:FlxSprite):Void
	{
		if (name == null || item == null || menuItems == null) return;

		var key:String = SCRIPT_OPTION + name;
		item.scrollFactor.set();
		item.antialiasing = ClientPrefs.data.antialiasing;
		if (item.animation.curAnim == null && item.animation.exists('idle')) item.animation.play('idle');
		item.updateHitbox();

		var index:Int = optionShit.indexOf(key);
		if (index > -1)
		{
			var old:FlxSprite = menuItems.members[index];
			menuItems.members[index] = item;
			if (old != null && old != item) old.destroy();
		}
		else
		{
			optionShit.push(key);
			menuItems.add(item);
		}
		layoutOptions();
		for (num => memb in menuItems.members)
		{
			if (memb == null) continue;
			memb.animation.play((curColumn == CENTER && num == curSelected) ? 'selected' : 'idle');
			centerItem(memb);
		}
		placeScrolled();
	}

	// The window changed size with the Widescreen option (the camera follows it, see backend.GameScaleMode.widenMenu()): what's
	// anchored to the right and to the bottom goes to the new edges, the backgrounds cover it again and the list stays in the middle.
	// Moved by how much the size changed, so what a mod's script moved stays where it put it, relative to those edges
	function followWindow():Void
	{
		var moveX:Float = screenWidth - laidWidth;
		var moveY:Float = screenHeight - laidHeight;
		laidWidth = screenWidth;
		laidHeight = screenHeight;

		for (item in [rightItem, closeItem]) if (item != null) item.x += moveX;
		if (wheel != null)
		{
			if (leftItem != null) leftItem.x += moveX;
			wheel.setArea(screenHeight);
		}
		else for (item in [leftItem, rightItem]) if (item != null) item.y += moveY;
		for (text in [vsliceVer, vortexVer, leftWatermarkText, rightWatermarkText]) if (text != null) text.y += moveY;
		if (rightWatermarkText != null) rightWatermarkText.fieldWidth = screenWidth - 12;

		for (layer in [menuBG, menuFlash, snowBG])
		{
			if (layer == null) continue;
			backend.GameScaleMode.cover(layer, FlxG.camera, 1.175, 60);
			layer.x = backend.MenuPicture.placeX(layer, screenWidth / 2, screenWidth);
		}
		if (menuBG != null) bgBaseY = (screenHeight - menuBG.height) / 2;
		if (snow != null) snow.setArea(screenWidth, screenHeight);

		layoutOptions();
		placeScrolled();
	}

	// The place of each button around the disc, without the ones that are off
	var wheelPlaces:Array<Int> = [];

	// Where each option of the list goes, for how many there are (the list scrolls once they don't fit)
	function layoutOptions():Void
	{
		var count:Int = 0;
		for (num in 0...optionShit.length)
			if (isOn(menuItems.members[num])) count++;
		shownCount = count;
		bgScroll = Math.max(0.25 - (0.05 * (count - 4)), 0.1);
		itemsScroll = (count < 5) ? 0 : (count - 4) * 0.135;

		var top:Float = (screenHeight - FlxG.height) / 2;
		var offset:Float = 108 - (Math.max(count, 4) - 4) * 80;
		itemsBaseY = [];
		wheelPlaces = [];
		var place:Int = 0;
		for (num in 0...optionShit.length)
		{
			var item:FlxSprite = menuItems.members[num];
			if (item != null) item.ID = num;
			itemsBaseY.push(top + (place * 140) + offset);
			wheelPlaces.push(place);
			if (isOn(item)) place++;
		}
		if (wheel != null) wheel.turnTo(wheelPlaces[wheelSelected], shownCount);
	}

	// ------------------------------------------------------------------------------------------
	// Buttons a script turns off (`freeplay.active = false;`, and back on with `true`): one that's off isn't seen and can't be
	// picked, by the keys, the mouse or a touch, and the list closes up without it (story mode goes straight to what came after
	// freeplay). The same for the ones in the corners: `options`, `achievements`, `close`
	// ------------------------------------------------------------------------------------------

	// The buttons of the list that are on (what the list is laid out for)
	var shownCount:Int = 0;
	// Which buttons were on, the list's and then the three in the corners, the last time it was looked at
	var wasOn:Array<Bool> = [];
	var checkedOnce:Bool = false;

	inline function isOn(item:FlxSprite):Bool return item != null && item.active;

	function checkTurnedOff():Void
	{
		var listCount:Int = menuItems.members.length;
		var changed:Bool = false;
		if (wasOn.length != listCount + 3)
		{
			// (a button starts on: one a script turns off before the menu is first seen is hidden right away)
			wasOn = [for (i in 0...listCount + 3) true];
			changed = true;
		}
		for (num in 0...listCount)
			if (seenOn(num, menuItems.members[num])) changed = true;
		if (seenOn(listCount, leftItem)) changed = true;
		if (seenOn(listCount + 1, rightItem)) changed = true;
		if (seenOn(listCount + 2, closeItem)) changed = true;

		if (changed)
		{
			layoutOptions();
			if (!isOn(columnItem(curColumn)) || !isOn(menuItems.members[curSelected])) changeItem(0, true);
			// (turned off as the menu opened: it's laid out without them at once, not scrolling to its place)
			if (!checkedOnce)
			{
				menuScroll = scrollTarget();
				turnWheel(true);
			}
			placeScrolled();
		}
		checkedOnce = true;
	}

	// If a button was turned off or on since the last time, which shows or hides it
	function seenOn(index:Int, item:FlxSprite):Bool
	{
		if (item == null) return false;
		var on:Bool = item.active;
		if (wasOn[index] == on) return false;
		wasOn[index] = on;
		item.visible = on;
		return true;
	}

	// An option of a mod was picked: it flickers and then does what its script says, right away if it's `fireInstantly`
	function pickScriptOption(item:FlxSprite, ?given:Dynamic):Void
	{
		if (item == null || Reflect.field(item, 'available') == false) return;

		var callback:Dynamic = (given != null) ? given : Reflect.field(item, 'callback');
		menuItems.onAcceptPress.dispatch(item);
		FlxG.sound.play(Paths.sound('confirmMenu'));
		if (Reflect.field(item, 'fireInstantly') == true)
		{
			callScriptOption(callback);
			return;
		}

		menuItems.busy = true;
		if (ClientPrefs.data.flashing) FlxFlicker.flicker(menuFlash, 1.1, 0.15, false);
		FlxFlicker.flicker(item, 1, 0.06, true, false, function(_)
		{
			menuItems.busy = false;
			callScriptOption(callback);
		});
	}

	function callScriptOption(callback:Dynamic):Void
	{
		if (callback == null || !Reflect.isFunction(callback)) return;
		try
		{
			Reflect.callMethod(null, callback, []);
		}
		catch (e:Dynamic)
		{
			trace('A main menu option of a mod failed: $e');
		}
	}

	/**
	 * V-Slice's: makes an option out of the "(name) idle" and "(name) selected" frames of a sprite sheet and adds it to the list.
	 */
	public function createMenuItem(name:String, atlas:String, callback:Void->Void, fireInstantly:Bool = false):Void
	{
		var item:funkin.ui.AtlasMenuItem = new funkin.ui.AtlasMenuItem(0, 0, name, Paths.getSparrowAtlas(atlas), callback);
		item.fireInstantly = fireInstantly;
		menuItems.addItem(name, item);
	}

	/**
	 * If the menu takes keys and touches now (V-Slice's).
	 */
	public var canInteract(get, never):Bool;
	function get_canInteract():Bool return !selectedSomethin && subState == null && menuItems.enabled && !menuItems.busy && uiStateMachine.canInteract();

	// (like V-Slice: a screen opened over the menu leaves it able to take keys again when it's closed, but not its fade in)
	override function closeSubState():Void
	{
		if (!Std.isOfType(subState, flixel.addons.transition.Transition)) uiStateMachine.transition(funkin.ui.UIStateMachine.UIState.Idle);
		super.closeSubState();
	}

	// (V-Slice's names of the engine's options, for the scripts that look them up: `menuItems.getItem('credits')`)
	public function engineOptionName(index:Int):String
	{
		var option:String = optionShit[index];
		if (option == null) return null;
		if (option.startsWith(SCRIPT_OPTION)) return option.substr(SCRIPT_OPTION.length);
		return (option == 'story_mode') ? 'storymode' : option;
	}

	public function selectCenter(index:Int):Void
	{
		if (index < 0 || index >= optionShit.length) return;
		curColumn = CENTER;
		curSelected = index;
		changeItem();
	}

	public function acceptFromScript():Void
	{
		if (!selectedSomethin && subState == null) selectOption();
	}

	/**
	 * What scripts gave the engine's options to do instead of their own (`menuItems.resetItem('credits', 'credits', callback)`), by
	 * V-Slice's name of the option.
	 */
	public var engineCallbacks(default, null):Map<String, Dynamic> = [];

	public var centerIndex(get, never):Int;
	function get_centerIndex():Int return curSelected;
	public var optionCount(get, never):Int;
	function get_optionCount():Int return optionShit.length;
}

/**
 * The list of the main menu's options, with what V-Slice's has (`MenuTypedList`) for its mods' scripts: they add options to it
 * (`addItem()`), look them up by name, select and pick them, and turn the list off while they show something of their own.
 */
class MainMenuItemList extends FlxTypedGroup<FlxSprite>
{
	var state:MainMenuState;

	/**
	 * The options mods added, by their names.
	 */
	public var scriptItems(default, null):Map<String, FlxSprite> = [];

	/** False: the menu doesn't take keys or touches (a script is showing something of its own). */
	public var enabled:Bool = true;
	/** While an option that was picked flickers. */
	public var busy:Bool = false;
	public var wrapMode:Dynamic = null;

	public var onChange(default, null):flixel.util.FlxSignal.FlxTypedSignal<FlxSprite->Void> = new flixel.util.FlxSignal.FlxTypedSignal<FlxSprite->Void>();
	public var onAcceptPress(default, null):flixel.util.FlxSignal.FlxTypedSignal<FlxSprite->Void> = new flixel.util.FlxSignal.FlxTypedSignal<FlxSprite->Void>();

	public function new(state:MainMenuState)
	{
		super();
		this.state = state;
	}

	public function addItem(name:String, item:FlxSprite):FlxSprite
	{
		if (name == null || item == null) return item;
		scriptItems.set(name, item);
		state.addScriptOption(name, item);
		return item;
	}

	/**
	 * Every option by its name: the engine's with V-Slice's names ("storymode", "freeplay", "mods", "credits"...) and the mods' ones.
	 */
	public var byName(get, never):Map<String, FlxSprite>;
	function get_byName():Map<String, FlxSprite>
	{
		var found:Map<String, FlxSprite> = [];
		for (num => item in members)
		{
			var name:String = state.engineOptionName(num);
			if (name != null && item != null) found.set(name, item);
		}
		return found;
	}

	public function has(name:String):Bool return byName.exists(name);
	public function getItem(name:String):FlxSprite return byName.get(name);

	/**
	 * Another name and what it does for a mod's option (V-Slice's).
	 */
	public function resetItem(oldName:String, newName:String, ?callback:Void->Void):FlxSprite
	{
		var item:FlxSprite = scriptItems.get(oldName);
		if (item == null)
		{
			// (one of the engine's: it keeps its look, and does what the script says from now on)
			item = byName.get(oldName);
			if (item != null && callback != null) state.engineCallbacks.set(oldName, callback);
			return item;
		}
		scriptItems.remove(oldName);
		scriptItems.set(newName, item);
		Reflect.setField(item, 'name', newName);
		if (callback != null) Reflect.setField(item, 'callback', callback);
		return item;
	}

	public var selectedIndex(get, set):Int;
	function get_selectedIndex():Int return state.centerIndex;
	function set_selectedIndex(value:Int):Int
	{
		state.selectCenter(value);
		return value;
	}

	public var selectedItem(get, never):FlxSprite;
	function get_selectedItem():FlxSprite return members[state.centerIndex];

	public function selectItem(index:Int):Void state.selectCenter(index);

	/** Picks the selected option, as ENTER does. */
	public function accept():Void state.acceptFromScript();
}
