package states;

import backend.PlayableCharacters;
import funkin.modding.events.ScriptEvent.CharacterSelectScriptEvent;
import funkin.modding.events.ScriptEventType;

import flixel.FlxObject;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flxanimate.data.AnimationData.Loop;

import objects.Character;
import objects.HealthIcon;

import openfl.display.BlendMode;
import openfl.display.BitmapData;
import openfl.display.OpenGLRenderer;
import openfl.filters.DropShadowFilter;
import shaders.VSliceShaders.MosaicEffect;

/**
 * Character Select, based on the V-Slice one.
 *
 * The characters come from `PlayableCharacters`: the "data/players" files of the base game and of the mods.
 * Each one is placed on a slot of the 3x3 grid. With more than nine (or a "position" past 8) the grid has more pages below,
 * like V-Slice 0.9's: moving down from the last row goes to the next one.
 *
 * Art used by a player with the id "pico", all optional:
 * - `images/charSelect/picoChill/`: texture atlas with the frame labels "idle", "slidein", "slideout", "select" and "deselect"
 * - `images/charSelect/picoNametag.png`
 * - `images/freeplay/icons/picopixel.png` (+ .xml with "idle" and "confirm")
 * Without them it shows the player's character itself, no nametag and the character's health icon.
 */
class CharacterSelectState extends MusicBeatState
{
	/** How many slots a page of the grid has, and each of its rows (V-Slice 0.9's names). */
	public static final SLOTS_PER_PAGE:Int = 9;
	public static final SLOTS_PER_ROW:Int = 3;

	/** The last slot a player can ask for (a mod with a huge "position" would make hundreds of empty pages). */
	public static final MAX_SLOTS:Int = SLOTS_PER_PAGE * 30;

	// Where the grid is (its first icon, inside of the 1280x720 screen) and how far its icons are from each other
	public static final GRID_X:Float = 450;
	public static final GRID_Y:Float = 135;
	public static final ICON_SPREAD_X:Float = 107;
	public static final ICON_SPREAD_Y:Float = 105;

	static inline final DEFAULT_SLOT:Int = 4;
	static inline final LOCKED:String = 'locked';

	// The slots of every page, one after the other
	var slots:Array<PlayableCharacter> = [for (i in 0...SLOTS_PER_PAGE) null];
	var cursorX:Int = 0; //(on its page: -1 to 1)
	var cursorY:Int = 0;
	var curSlot:Int = -1;

	/** How many slots there are, always whole pages. */
	public var totalSlots(get, never):Int;
	function get_totalSlots():Int return slots.length;

	/** The slot that's selected. Scripts can set it to go to another one. */
	public var currentSelection(get, set):Int;
	function get_currentSelection():Int return curSlot;
	function set_currentSelection(value:Int):Int
	{
		if(value < 0 || value >= slots.length) return curSlot;
		goToSlot(value);
		return value;
	}

	/** V-Slice 0.9's name of `curChar`. */
	public var currentCharacterId(get, never):String;
	function get_currentCharacterId():String return curChar;

	/** The page that's shown, the first one is 0. */
	public var curPage(get, never):Int;
	function get_curPage():Int return (curSlot < 0) ? 0 : Std.int(curSlot / SLOTS_PER_PAGE);

	// How far the grid is from where it was made: its pages scrolling, and it sliding in and out
	var pageScroll:Float = 0;
	var gridSlide:Float = 300;
	var gridMoved:Float = 0;
	var gridFade:shaders.VSliceShaders.GridFade;

	/** If the mouse picks characters too. A script with its own use for the mouse turns it off. */
	public var allowMouse:Bool = true;
	var mouseStill:Float = 0;

	// The slots of who was just unlocked: they have a padlock, which opens by itself when the menu does (see `updateUnlock()`)
	var locksToUnlock:Array<Int> = [];
	var unlockStep:Int = -1;
	var unlockTime:Float = 0;
	var openingLock:UnlockingLock;
	var staticSound:FlxSound;

	var allowInput:Bool = false;
	var pressedSelect:Bool = false;
	var leaving:Bool = false;
	var selectTimer:FlxTimer = new FlxTimer();
	var deselectTimer:FlxTimer = new FlxTimer();

	// Who's on the stage
	var previewGroup:FlxTypedGroup<FlxSprite>;
	var gfGroup:FlxTypedGroup<FlxSprite>;
	var previews:Map<String, FlxSprite> = [];
	var gfSprites:Map<String, FlxSprite> = [];
	var curPreview:FlxSprite;
	var curGF:FlxSprite;

	/**
	 * V-Slice's names: the id of the player that's selected ("locked" for an unavailable slot) and Girlfriend on the side,
	 * whose `danceEvery` scripts change (how many beats between her bops, 2 by default).
	 */
	public var curChar(get, never):String;
	function get_curChar():String
	{
		var player:PlayableCharacter = playerAt(curSlot);
		return (player != null && player.unlocked) ? player.id : LOCKED;
	}

	// Who a slot shows: nobody while its padlock isn't open
	function playerAt(slot:Int):PlayableCharacter
	{
		if(slot < 0 || slot >= slots.length || locksToUnlock.contains(slot)) return null;
		return slots[slot];
	}

	public var gfChill(default, null):CharSelectGFProxy = null;
	var gfDanceEvery:Int = 2;

	/**
	 * The player that's shown, V-Slice's `playerChill`.
	 */
	public var playerChill(get, never):FlxSprite;
	function get_playerChill():FlxSprite return curPreview;

	// V-Slice opens its intro over the menu first, and scripts wait for it to close (`subStateClosed.addOnce(...)`) to add their things:
	// here there's no intro, the menu tells them on its first frame
	var introClosed:Bool = false;

	// Interface
	var barthing:FlxAnimate;
	var curtains:FlxSprite;
	var stageFloor:FlxSprite;
	var stagePadding:Int = 0;
	var dipshitBlur:FlxSprite;
	var dipshitBacking:FlxSprite;
	var chooseDipshit:FlxSprite;
	var nametag:FlxSprite;
	var mosaic:MosaicEffect;
	var mosaicTime:Float = -1;
	var mosaicStep:Int = -1;
	var nametagY:Float = 100;
	var icons:Array<FlxSprite> = [];

	var cursor:FlxSprite;
	var cursorLightBlue:FlxSprite;
	var cursorDarkBlue:FlxSprite;
	var cursorConfirmed:FlxSprite;
	var cursorDenied:FlxSprite;

	var camFollow:FlxObject;
	var autoFollow:Bool = false;

	var cutoutSize:Float = Math.max(0, (FlxG.width - 1280) / 2);

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		gfChill = new CharSelectGFProxy(this);

		// done here instead of on super.create(), otherwise the camera that's following things would get replaced
		initPsychCamera();
		backend.GameScaleMode.centerMenu(FlxG.camera);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence(Language.getPhrase('discord_char_select', 'Picking a Character'), null, 'menu');
		#end

		loadPlayers();
		locksToUnlock = [for (i in 0...slots.length) if(PlayableCharacters.isNew(slots[i])) i];
		#if HSCRIPT_ALLOWED
		// (the players whose characters here are made by a script of their mod need the scripts before they're made)
		for (player in slots)
			if(player != null && (player.playerScript != null || player.gfScript != null))
			{
				startMenuScriptsNow();
				break;
			}
		#end

		// The speakers end before the curtains do. Continue the dark stage floor
		// behind them even when the camera pans to the outermost slots.
		stageFloor = new backend.MenuSurface().makeGraphic(1, 1, 0xFF102827);
		stageFloor.scale.set(FlxG.width, FlxG.height);
		stageFloor.updateHitbox();
		stageFloor.scrollFactor.set();
		stageFloor.visible = false;
		add(stageFloor);

		// (the dark above the stage, on a window that's taller than the game)
		stageTop = new backend.MenuSurface().makeGraphic(1, 1, FlxColor.BLACK);
		stageTop.scrollFactor.set();
		stageTop.visible = false;
		add(stageTop);

		var bg:FlxSprite = new FlxSprite(cutoutSize - 153, -140).loadGraphic(Paths.image('charSelect/charSelectBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0.1, 0.1);
		add(bg);

		var crowd:FlxAnimate = makeAtlas(cutoutSize, 0, 'charSelect/crowd');
		crowd.scrollFactor.set(0.3, 0.3);
		add(crowd);

		add(makeAtlas(cutoutSize - 2, 1, 'charSelect/charSelectStage'));

		curtains = new FlxSprite(cutoutSize - 212, -99).loadGraphic(Paths.image('charSelect/curtains'));
		curtains.antialiasing = ClientPrefs.data.antialiasing;
		curtains.scrollFactor.set(1.4, 1.4);
		add(curtains);

		barthing = makeAtlas(0, 0, 'charSelect/barThing');
		barthing.blend = BlendMode.MULTIPLY;
		barthing.scale.x = 2.5;
		barthing.scrollFactor.set();
		add(barthing);

		for (position in [[800, 250], [180, 240]])
		{
			var charLight:FlxSprite = new FlxSprite(cutoutSize + position[0], position[1]).loadGraphic(Paths.image('charSelect/charLight'));
			charLight.antialiasing = ClientPrefs.data.antialiasing;
			add(charLight);
		}

		gfGroup = gfChill; //(the group of the Girlfriends is her on the screen, where scripts put things behind her)
		add(gfGroup);
		previewGroup = new FlxTypedGroup<FlxSprite>();
		add(previewGroup);

		var speakers:FlxAnimate = makeAtlas(cutoutSize - 10, 0, 'charSelect/charSelectSpeakers');
		speakers.scrollFactor.set(1.8, 1.8);
		speakers.scale.set(1.05, 1.05);
		add(speakers);

		var fgBlur:FlxSprite = new FlxSprite(cutoutSize - 125, 170).loadGraphic(Paths.image('charSelect/foregroundBlur'));
		fgBlur.antialiasing = ClientPrefs.data.antialiasing;
		fgBlur.blend = BlendMode.MULTIPLY;
		add(fgBlur);

		dipshitBlur = new FlxSprite(cutoutSize + 419, -65);
		dipshitBlur.frames = Paths.getSparrowAtlas('charSelect/dipshitBlur');
		dipshitBlur.animation.addByPrefix('idle', 'CHOOSE vertical offset instance 1', 24, true);
		dipshitBlur.animation.play('idle');
		dipshitBlur.blend = BlendMode.ADD;
		add(dipshitBlur);

		dipshitBacking = new FlxSprite(cutoutSize + 423, -17);
		dipshitBacking.frames = Paths.getSparrowAtlas('charSelect/dipshitBacking');
		dipshitBacking.animation.addByPrefix('idle', 'CHOOSE horizontal offset instance 1', 24, true);
		dipshitBacking.animation.play('idle');
		dipshitBacking.blend = BlendMode.ADD;
		add(dipshitBacking);

		chooseDipshit = new FlxSprite(cutoutSize + 426, -13).loadGraphic(Paths.image('charSelect/chooseDipshit'));
		add(chooseDipshit);

		nametag = new FlxSprite();
		if(ClientPrefs.data.shaders) mosaic = new MosaicEffect();
		add(nametag);

		for (sprite in [dipshitBlur, dipshitBacking, chooseDipshit, nametag])
		{
			sprite.antialiasing = ClientPrefs.data.antialiasing;
			sprite.scrollFactor.set();
		}

		createCursor();
		createIcons();

		// Everything slides into place
		barthing.y += 80;
		FlxTween.tween(barthing, {y: barthing.y - 80}, 1.3, {ease: FlxEase.expoOut});
		dipshitBacking.y += 210;
		FlxTween.tween(dipshitBacking, {y: dipshitBacking.y - 210}, 1.1, {ease: FlxEase.expoOut});
		chooseDipshit.y += 200;
		FlxTween.tween(chooseDipshit, {y: chooseDipshit.y - 200}, 1, {ease: FlxEase.expoOut});
		dipshitBlur.y += 220;
		FlxTween.tween(dipshitBlur, {y: dipshitBlur.y - 220}, 1.2, {ease: FlxEase.expoOut});
		nametagY += 200;
		FlxTween.num(nametagY, nametagY - 200, 1, {ease: FlxEase.expoOut}, slideNametag);
		FlxTween.num(300, 0, 1, {ease: FlxEase.expoOut}, slideGrid);

		camFollow = new FlxObject(0, 0, 1, 1);
		camFollow.screenCenter();
		camFollow.y -= 150;
		add(camFollow);
		FlxG.camera.follow(camFollow, LOCKON, 1);
		FlxG.camera.snapToTarget();
		FlxTween.tween(camFollow, {y: camFollow.y + 150}, 1.5, {ease: FlxEase.expoOut, onComplete: function(_)
		{
			autoFollow = true;
			FlxG.camera.followLerp = 0.05;
		}});

		// the music's tempo, the idles and the cursor follow it
		Conductor.bpmChangeMap = [];
		Conductor.bpm = 90;
		staticSound = FlxG.sound.load(Paths.sound('static loop'), 0.6, true);
		if(locksToUnlock.length > 0) prepareUnlock();
		else FlxG.sound.playMusic(Paths.music('stayFunky'), 1);

		// Starts on the character that's currently picked
		var startSlot:Int = slots.indexOf(PlayableCharacters.getCurrent());
		if(startSlot < 0) startSlot = (slots[DEFAULT_SLOT] != null) ? DEFAULT_SLOT : 0;
		goToSlot(startSlot, false);
		pageScroll = pageY();
		updateGrid(0);
		updateCursor(0, true);

		super.create();
		#if desktop
		if((slots.contains(null) || locksToUnlock.length > 0) && !previews.exists(LOCKED)) readLockedArt();
		#end

		if(unlockStep < 0) new FlxTimer().start(0.5, function(_) allowInput = true);
	}

	// ------------------------------------------------------------------------------------------
	// Opening padlocks, V-Slice 0.9's `checkForUnlocks()` and `playUnlockAnimation()` with its times (in frames of the padlock's animation)
	// ------------------------------------------------------------------------------------------

	// (everything it shows is loaded with the menu, not in the middle of it)
	function prepareUnlock():Void
	{
		unlockStep = 0;
		if(FlxG.sound.music != null) FlxG.sound.music.stop(); //the menu's starts at the end
		Conductor.songPosition = 0;

		openingLock = new UnlockingLock();
		openingLock.visible = false;
		openingLock.scrollFactor.set();
		Paths.sound('CS_unlock');
		for (slot in locksToUnlock)
		{
			getPreview(slots[slot]);
			getGF(slots[slot]);
		}
		#if !desktop getPreview(null); #end
	}

	function updateUnlock(elapsed:Float):Void
	{
		unlockTime += elapsed;
		var frame:Int = Std.int(unlockTime * 24);
		var slot:Int = locksToUnlock[0];
		switch(unlockStep)
		{
			case 0: //a moment for everything to be in its place
				if(unlockTime >= 2) goToUnlock();

			case 1:
				if(unlockTime < 0.5) return;
				var lock:FlxSprite = icons[slot];
				openingLock.setSlot(slot, lock.x, lock.y);
				openingLock.playAnim('unlock');
				insert(members.indexOf(lock), openingLock);
				lock.visible = false;
				openingLock.visible = true;
				nextUnlockStep();

			case 2:
				if(frame < 2) return;
				FlxG.sound.play(Paths.sound('CS_unlock'), 0.7);
				unlockStep = 3;

			case 3:
				if(frame < 38) return;
				playPreviewAnim(curPreview, 'death');
				unlockStep = 4;

			case 4:
				if(frame < 38 + 34) return;
				openLock(slot);
				nextUnlockStep();

			case 5:
				if(locksToUnlock.length < 1)
				{
					unlockStep = -1;
					allowInput = true;
					FlxG.sound.playMusic(Paths.music('stayFunky'), 1);
					return;
				}
				// (the next one waits for this one to be done showing up)
				var atlas:CharSelectSprite = Std.isOfType(curPreview, CharSelectSprite) ? cast curPreview : null;
				if((atlas != null && atlas.curAnim == 'unlock') ? unlockTime > 5 : unlockTime > 1) goToUnlock();
		}
	}

	inline function nextUnlockStep():Void
	{
		unlockStep++;
		unlockTime = 0;
	}

	function goToUnlock():Void
	{
		goToSlot(locksToUnlock[0]);
		FlxG.sound.play(Paths.sound('CS_select'), 0.7);
		unlockStep = 1;
		unlockTime = 0;
	}

	// The padlock is gone: who was behind it takes the place of the one of the padlocks, which keeps fading over them
	function openLock(slot:Int):Void
	{
		var player:PlayableCharacter = slots[slot];
		locksToUnlock.remove(slot);
		FlxG.camera.flash(FlxColor.WHITE, 0.1);

		remove(openingLock, true);
		openingLock.visible = false;
		var lock:FlxSprite = icons[slot];
		var icon:FlxSprite = makeIcon(slot);
		icon.y += gridMoved;
		icons[slot] = icon;
		replace(lock, icon);
		lock.destroy();
		startIconBop(slot);

		var locked:FlxSprite = curPreview;
		curPreview = getPreview(player);
		if(locked != null)
		{
			previewGroup.remove(locked, true);
			previewGroup.add(locked);
			var fading:CharSelectSprite = Std.isOfType(locked, CharSelectSprite) ? cast locked : null;
			if(fading == null || fading.curAnim != 'death') locked.visible = false;
		}
		if(curPreview != null)
		{
			curPreview.visible = true;
			curPreview.alpha = 1;
			if(!playPreviewAnim(curPreview, 'unlock') && !playPreviewAnim(curPreview, 'slidein')) playPreviewAnim(curPreview, 'idle');
		}
		showGF(player);
		showNametag(player, true);
		updateStatic();

		funkin.save.Save.instance.addCharacterSeen(player.id);
		dispatchCharacterEvent(ScriptEventType.CHARACTER_SELECTED);
	}

	// How its icon shows up: a list of sizes, one for each frame (V-Slice's file)
	static inline final ICON_BOP_INFO:String = 'images/charSelect/iconBopInfo/iconBopInfo.txt';
	var iconBop:Array<Float> = [];
	var iconBopSlot:Int = -1;
	var iconBopTime:Float = 0;

	function startIconBop(slot:Int):Void
	{
		if(!Paths.fileExists(ICON_BOP_INFO, TEXT)) return;
		iconBop = [];
		for (line in CoolUtil.listFromString(Paths.getTextFromFile(ICON_BOP_INFO)))
		{
			var size:Float = Std.parseFloat(line.split(' ')[3]);
			if(!Math.isNaN(size)) iconBop.push(size);
		}
		iconBopSlot = slot;
		iconBopTime = 0;
	}

	// The static of the one of the padlocks, heard while it's on the screen
	function updateStatic():Void
	{
		if(staticSound == null) return;
		if(curChar != LOCKED || leaving) staticSound.stop();
		else if(!staticSound.playing) staticSound.play();
	}

	#if desktop
	static inline final LOCKED_ART:String = 'images/charSelect/lockedChill/spritemap1.png';
	var lockedArt:sys.thread.Deque<Null<backend.PngDecoder.PngPixels>> = null;
	var lockedFile:String = null;

	/**
	 * The one of the padlocks is a picture of 8192x2639: reading it stopped the game for more than half a second as the mouse went over
	 * the first padlock. A thread reads it as the menu opens. (Not on phones: a finger only goes to the icon it touches, and it's 86 MB.)
	 */
	function readLockedArt():Void
	{
		if(Paths.currentTrackedAssets.exists(LOCKED_ART)) return;
		var file:String = Paths.getPath(LOCKED_ART, IMAGE);
		if(!FileSystem.exists(file) || backend.AstcDecoder.isAstc(file) || backend.DdsDecoder.isDds(file)) return;

		lockedFile = file;
		var result = lockedArt = new sys.thread.Deque();
		sys.thread.Thread.create(function()
		{
			var png:backend.PngDecoder.PngPixels = null;
			try png = backend.PngDecoder.decode(File.getBytes(file)) catch(e:Dynamic) {}
			if(png != null) result.add(png);
		});
	}

	function takeLockedArt():Void
	{
		if(lockedArt == null) return;
		var png = lockedArt.pop(false);
		if(png == null) return;
		lockedArt = null;
		// (someone got to a padlock first: it was read then)
		if(!Paths.currentTrackedAssets.exists(LOCKED_ART)) Paths.cacheBitmap(LOCKED_ART, null, backend.PngDecoder.toBitmapData(png), true, lockedFile);
	}
	#end

	// Each player asks for a slot, if it's taken it goes to the next free one (V-Slice 0.9's: past the last one there's another page)
	function loadPlayers()
	{
		PlayableCharacters.clearCache();
		for (player in PlayableCharacters.list())
		{
			if(!player.unlocked) continue;

			var slot:Int = Std.int(FlxMath.bound(player.position, 0, MAX_SLOTS - 1));
			while(slot < slots.length && slots[slot] != null) slot++;
			while(slots.length <= slot)
				for (i in 0...SLOTS_PER_PAGE) slots.push(null);
			slots[slot] = player;
		}
	}

	function makeAtlas(x:Float, y:Float, key:String):FlxAnimate
	{
		var atlas:FlxAnimate = new FlxAnimate(x, y);
		atlas.antialiasing = ClientPrefs.data.antialiasing;
		try
		{
			Paths.loadAnimateAtlas(atlas, key);
			atlas.anim.play('');
		}
		catch(e:Dynamic)
		{
			trace('Could not load the atlas "$key": $e');
		}
		return atlas;
	}

	// Runs a function with the player's mod as the current one, so its files are found
	function withPlayerMod(player:PlayableCharacter, func:Void->Void)
	{
		var lastMod:String = Mods.currentModDirectory;
		if(player != null && player.mod != null && player.mod.length > 0) Mods.currentModDirectory = player.mod;

		try
		{
			func();
		}
		catch(e:Dynamic)
		{
			trace('Error loading the Character Select art of "${(player != null) ? player.id : LOCKED}": $e');
		}
		Mods.currentModDirectory = lastMod;
	}

	// ------------------------------------------------------------------------------------------
	// Cursor and icons
	// ------------------------------------------------------------------------------------------

	function createCursor()
	{
		cursorDarkBlue = new FlxSprite().loadGraphic(Paths.image('charSelect/charSelector'));
		cursorDarkBlue.color = 0xFF3C74F7;
		cursorDarkBlue.blend = BlendMode.SCREEN;

		cursorLightBlue = new FlxSprite().loadGraphic(Paths.image('charSelect/charSelector'));
		cursorLightBlue.color = 0xFF3EBBFF;
		cursorLightBlue.blend = BlendMode.SCREEN;

		cursor = new FlxSprite().loadGraphic(Paths.image('charSelect/charSelector'));
		cursor.color = 0xFFFFFF00;
		FlxTween.color(cursor, 0.2, 0xFFFFFF00, 0xFFFFCC00, {type: PINGPONG});

		cursorConfirmed = new FlxSprite();
		cursorConfirmed.frames = Paths.getSparrowAtlas('charSelect/charSelectorConfirm');
		cursorConfirmed.animation.addByPrefix('idle', 'cursor ACCEPTED instance 1', 24, true);
		cursorConfirmed.visible = false;

		cursorDenied = new FlxSprite();
		cursorDenied.frames = Paths.getSparrowAtlas('charSelect/charSelectorDenied');
		cursorDenied.animation.addByPrefix('idle', 'cursor DENIED instance 1', 24, false);
		cursorDenied.animation.finishCallback = function(_) cursorDenied.visible = false;
		cursorDenied.visible = false;

		for (sprite in [cursorDarkBlue, cursorLightBlue, cursor, cursorConfirmed, cursorDenied])
		{
			sprite.antialiasing = ClientPrefs.data.antialiasing;
			sprite.scrollFactor.set();
			add(sprite);
		}
	}

	function updateCursor(elapsed:Float, snap:Bool = false)
	{
		var targetX:Float = (110 * cursorX) + (FlxG.width / 2) - cursor.width / 2 - 16;
		var targetY:Float = (110 * cursorY) + (FlxG.height / 2) - cursor.height / 2 - 51;

		if(snap)
		{
			for (sprite in [cursor, cursorLightBlue, cursorDarkBlue])
				sprite.setPosition(targetX, targetY);
		}
		else
		{
			// each one trails behind the one before
			cursor.x = FlxMath.lerp(targetX, cursor.x, Math.exp(-elapsed * 46));
			cursor.y = FlxMath.lerp(targetY, cursor.y, Math.exp(-elapsed * 46));
			cursorLightBlue.x = FlxMath.lerp(cursor.x, cursorLightBlue.x, Math.exp(-elapsed * 23));
			cursorLightBlue.y = FlxMath.lerp(cursor.y, cursorLightBlue.y, Math.exp(-elapsed * 23));
			cursorDarkBlue.x = FlxMath.lerp(targetX, cursorDarkBlue.x, Math.exp(-elapsed * 11.5));
			cursorDarkBlue.y = FlxMath.lerp(targetY, cursorDarkBlue.y, Math.exp(-elapsed * 11.5));
		}

		cursorConfirmed.setPosition(cursor.x - 2, cursor.y - 4);
		cursorDenied.setPosition(cursor.x - 2, cursor.y - 4);
	}

	function setCursorConfirmed(confirmed:Bool)
	{
		cursorConfirmed.visible = confirmed;
		if(confirmed) cursorConfirmed.animation.play('idle', true);
		cursor.visible = cursorLightBlue.visible = cursorDarkBlue.visible = !confirmed;
	}

	function createIcons()
	{
		if(slots.length > SLOTS_PER_PAGE && ClientPrefs.data.shaders) gridFade = new shaders.VSliceShaders.GridFade(90, 133, 477, 520);
		for (i in 0...slots.length)
		{
			icons.push(makeIcon(i));
			add(icons[i]);
		}
	}

	// The icon of a slot, on its place of the grid
	function makeIcon(slot:Int):FlxSprite
	{
		var player:PlayableCharacter = playerAt(slot);
		var icon:FlxSprite = null;
		if(player != null) withPlayerMod(player, function() icon = makePlayerIcon(player));
		if(icon == null) icon = makeLock(slot);
		else if(player.pixelIconOffsets != null && Std.isOfType(icon, CharSelectIcon))
		{
			// (V-Slice 0.9's "pixelIconOffsets" of the player's file)
			icon.offset.x -= player.pixelIconOffsets[0];
			icon.offset.y -= player.pixelIconOffsets[1];
		}

		icon.x += cutoutSize + GRID_X + (slot % SLOTS_PER_ROW) * ICON_SPREAD_X;
		icon.y += GRID_Y + Math.floor(slot / SLOTS_PER_ROW) * ICON_SPREAD_Y;
		icon.scrollFactor.set();
		if(gridFade != null) icon.shader = gridFade;
		icon.ID = (player != null) ? 0 : 1; //same as V-Slice: 0 is a character, 1 a lock
		return icon;
	}

	// (moved by the tweens themselves: the screen isn't updated while it fades in, and they stayed at the bottom until the fade was over)
	function slideGrid(value:Float):Void
	{
		gridSlide = value;
		updateGrid(0);
	}

	function slideNametag(value:Float):Void
	{
		nametagY = value;
		nametag.setPosition(cutoutSize + 1008 - nametag.width / 2, nametagY - nametag.height / 2);
	}

	// Where the grid scrolls to for the page that's selected
	inline function pageY():Float
		return -curPage * ICON_SPREAD_Y * (SLOTS_PER_PAGE / SLOTS_PER_ROW);

	/**
	 * Scrolls the grid to its page (V-Slice 0.9's `IconGroup`). The rows next to it are seen fading behind the texts of the menu,
	 * so that it's known there are more. The icons are moved by what the grid moved: what scripts did to them stays.
	 */
	function updateGrid(elapsed:Float):Void
	{
		pageScroll = funkin.util.MathUtil.smoothLerpPrecision(pageScroll, pageY(), elapsed, 0.1);
		if(Math.abs(pageScroll - pageY()) < 0.1) pageScroll = pageY();

		var moved:Float = pageScroll + gridSlide - gridMoved;
		gridMoved += moved;
		if(moved != 0) for (icon in icons) icon.y += moved;
		if(slots.length <= SLOTS_PER_PAGE) return;

		if(gridFade != null) gridFade.moveTo(gridSlide);
		for (index => icon in icons)
		{
			var row:Int = Std.int(index / SLOTS_PER_ROW);
			var onPage:Bool = Std.int(index / SLOTS_PER_PAGE) == curPage;
			// (the middle of its row, on the scrolled grid: the page goes from 199 to 409)
			var middle:Float = GRID_Y + 64 + row * ICON_SPREAD_Y + pageScroll;
			icon.visible = icon.active = middle > 26 && middle < 584;
			if(!icon.visible) continue;
			if(onPage) icon.alpha = 1;
			else if(gridFade != null) icon.alpha = 0.5;
			else icon.alpha = 0.35 * FlxMath.bound(1 - Math.max(199 - middle, middle - 409) / 150, 0, 1); //(no shader to cut it)
		}
	}

	/**
	 * The pixel icon of a player, the way V-Slice finds it (`PixelatedIcon.setCharacter()`): "freeplay/icons/(id)pixel", or the
	 * id without its last "-parts" ("bf-holiday" uses "bfpixel" if there's no "bf-holidaypixel"). Null if there's none.
	 */
	public static function pixelIconKey(id:String):String
	{
		if(id == null) return null;
		var parts:Array<String> = id.split('-');
		var name:String = '';
		var found:String = null;
		for (i in 0...parts.length)
		{
			name += parts[i];
			if(Paths.fileExists('images/freeplay/icons/${name}pixel.png', IMAGE)) found = name;
			if(i < parts.length - 1) name += '-';
		}
		return (found != null) ? 'freeplay/icons/${found}pixel' : null;
	}

	/**
	 * A pixel icon as the grid shows it, from its picture and, for an animated one, its .xml ("idle", "confirm" and "confirm-hold",
	 * like the base game's). Also how the Character Select editor shows one that isn't saved yet.
	 */
	public static function makePixelIcon(graphic:flixel.graphics.FlxGraphic, xml:String):FlxSprite
	{
		var icon:FlxSprite = new CharSelectIcon();
		if(xml != null)
		{
			icon.frames = flixel.graphics.frames.FlxAtlasFrames.fromSparrow(graphic, xml);
			icon.animation.addByPrefix('idle', 'idle0', 10, true);
			icon.animation.addByPrefix('confirm', 'confirm0', 10, false);
			icon.animation.addByPrefix('confirm-hold', 'confirm-hold0', 10, true);
			// (as on V-Slice: after "confirm" it holds the last pose, with its own animation if it has one)
			icon.animation.finishCallback = function(name:String)
			{
				if(name == 'confirm' && icon.animation.exists('confirm-hold')) icon.animation.play('confirm-hold');
			};
			if(icon.animation.exists('idle')) icon.animation.play('idle');
		}
		else icon.loadGraphic(graphic);

		icon.antialiasing = false;
		icon.setGraphicSize(128, 128);
		icon.updateHitbox();
		icon.scale.set(2, 2);
		return icon;
	}

	public static function makePlayerIcon(player:PlayableCharacter):FlxSprite
	{
		// Pixel icon, the same ones V-Slice uses on Freeplay
		var key:String = pixelIconKey(player.id);
		if(key != null)
		{
			var xml:String = Paths.fileExists('images/$key.xml', TEXT) ? Paths.getTextFromFile('images/$key.xml') : null;
			return makePixelIcon(Paths.image(key), xml);
		}

		// Health icon of its character as a replacement
		var character:String = PlayableCharacters.getMainCharacter(player);
		var healthIcon:HealthIcon = new HealthIcon(getHealthIconName(player, (character != null) ? character : player.id), true);
		healthIcon.setMenuScale(0.65);
		healthIcon.updateHitbox();
		healthIcon.x = (128 - healthIcon.width) / 2;
		healthIcon.y = (128 - healthIcon.height) / 2;
		return healthIcon;
	}

	public static function getHealthIconName(player:PlayableCharacter, character:String):String
	{
		var icon:String = 'face';
		var lastMod:String = Mods.currentModDirectory;
		var characterMod:String = PlayableCharacters.getCharacterMod(player, character);
		if(characterMod != null) Mods.currentModDirectory = characterMod;

		try
		{
			#if MODS_ALLOWED
			var vslice:Dynamic = PolymodCompat.getCharacterFile(character, true);
			if(vslice != null) icon = vslice.healthicon;
			else
			#end
			{
				var raw:String = Paths.getTextFromFile('characters/$character.json');
				if(raw != null) icon = haxe.Json.parse(raw).healthicon;
			}
		}
		catch(e:Dynamic) {}

		Mods.currentModDirectory = lastMod;
		return (icon != null) ? icon : 'face';
	}

	public static function makeLock(slot:Int):FlxSprite
	{
		// (V-Slice 0.9's colors past the first page: back from the last one, and so on)
		var index:Int = slot % (SLOTS_PER_PAGE * 2);
		if(index >= SLOTS_PER_PAGE) index = SLOTS_PER_PAGE * 2 - 1 - index;
		var lockIndex:Int = (index >= 4) ? index - 2 : Std.int(Math.min(index + 1, 3));

		var lock:FlxSprite = new FlxSprite(3, -2);
		lock.frames = Paths.getSparrowAtlas('charSelect/locks');
		lock.animation.addByIndices('idle', 'LOCK FULL $lockIndex instance 1', [0], '', 24);
		lock.animation.addByIndices('selected', 'LOCK FULL $lockIndex instance 1', [3, 4, 5], '', 24, false);
		lock.animation.addByIndices('clicked', 'LOCK FULL $lockIndex instance 1', [9, 10, 11, 12, 13, 14, 15], '', 24, false);
		lock.animation.play('idle');
		lock.antialiasing = ClientPrefs.data.antialiasing;
		return lock;
	}

	function updateIcons(elapsed:Float)
	{
		var bop:Float = 0;
		if(iconBopSlot >= 0)
		{
			var frame:Int = Std.int((iconBopTime += elapsed) * 24);
			if(frame < iconBop.length) bop = iconBop[frame] - iconBop[iconBop.length - 1];
			else iconBopSlot = -1;
		}

		for (index => icon in icons)
		{
			if(!icon.visible) continue; //(on a page that isn't shown)
			var selected:Bool = (index == curSlot);
			if(icon.ID == 1) //lock
			{
				var anim:String = icon.animation.name;
				if(!selected) icon.animation.play('idle');
				else if(anim == 'idle') icon.animation.play('selected');
				continue;
			}

			if(Std.isOfType(icon, HealthIcon)) continue;

			icon.scale.set(selected ? 2.6 : 2, selected ? 2.6 : 2);
			if(index == iconBopSlot) icon.scale.add(bop, bop);
			if(Std.isOfType(icon, CharSelectIcon)) cast(icon, CharSelectIcon).outlined = selected;
			if(icon.animation.exists('confirm'))
			{
				if(selected && pressedSelect && icon.animation.name == 'idle') icon.animation.play('confirm');
				else if(!(selected && pressedSelect) && icon.animation.name != 'idle') icon.animation.play('idle');
			}
		}
	}

	// ------------------------------------------------------------------------------------------
	// Characters on the stage
	// ------------------------------------------------------------------------------------------

	function getPreview(player:PlayableCharacter):FlxSprite
	{
		var key:String = (player != null) ? player.id : LOCKED;
		if(previews.exists(key)) return previews.get(key);

		var preview:FlxSprite = null;
		withPlayerMod(player, function()
		{
			// (a script class of its own, V-Slice 0.9's "characterData.scriptClass")
			if(player != null && player.playerScript != null)
				preview = backend.VSliceScripts.makeCharSelectCharacter(player.playerScript, player.id, cutoutSize, 0, false, player.playerArtData, onPreviewAnimFinished);
			if(preview != null) return;

			if(player != null && player.playerSheet != null)
				preview = CharSelectSheet.make(cutoutSize, 0, player.playerSheet, CharSelectSheet.PLAYER_ROLES, onPreviewAnimFinished);
			if(preview != null) return;

			// (its texture atlas: where its file says (0.9), the usual place, or 0.9's usual place)
			var atlasKeys:Array<String> = ['charSelect/${key}Chill', 'ui/character-select/characters/$key'];
			if(player != null && player.playerAtlas != null) atlasKeys.unshift(player.playerAtlas);
			for (atlasKey in atlasKeys)
			{
				if(!Paths.fileExists('images/$atlasKey/Animation.json', TEXT)) continue;
				preview = new CharSelectAtlas(cutoutSize, 0, atlasKey, onPreviewAnimFinished,
					(player != null) ? player.playerAtlasAnims : null, false, (player != null) ? player.playerOffsets : null);
				return;
			}
			if(player != null) preview = makeCharacterPreview(player);
		});

		if(preview != null)
		{
			preview.visible = false;
			previewGroup.add(preview);
		}
		previews.set(key, preview);
		return preview;
	}

	// For players without a texture atlas made for this menu: the character they play as
	function makeCharacterPreview(player:PlayableCharacter):FlxSprite
	{
		var character:String = PlayableCharacters.getMainCharacter(player);
		if(character == null) character = player.id;

		var lastMod:String = Mods.currentModDirectory;
		var characterMod:String = PlayableCharacters.getCharacterMod(player, character);
		if(characterMod != null) Mods.currentModDirectory = characterMod;

		var x:Float = chooseDipshit.x + chooseDipshit.width - 25;
		var y:Float = FlxG.height * 0.15 + 125;

		var preview:Character = new Character(x, y, character, true);
		preview.dance();

		Mods.currentModDirectory = lastMod;
		return preview;
	}

	function getGF(player:PlayableCharacter):FlxSprite
	{
		if(player == null || (player.gfAsset == null && player.gfSheet == null)) return null;
		var cacheKey:String = (player.gfScript != null) ? 'script:' + player.id : ((player.gfSheet != null) ? 'sheet:' + player.id : player.gfAsset);
		if(gfSprites.exists(cacheKey)) return gfSprites.get(cacheKey);

		var gf:FlxSprite = null;
		withPlayerMod(player, function()
		{
			var key:String = player.gfAsset;
			if(player.gfScript != null)
				gf = backend.VSliceScripts.makeCharSelectCharacter(player.gfScript, player.id, cutoutSize, 0, true, player.gfArtData, onGFAnimFinished);
			if(gf == null && player.gfSheet != null)
				gf = CharSelectSheet.make(cutoutSize, 0, player.gfSheet, CharSelectSheet.GF_ROLES, onGFAnimFinished);
			if(gf != null || key == null) {}
			else if(Paths.fileExists('images/$key/Animation.json', TEXT))
				gf = new CharSelectAtlas(cutoutSize, 0, key, onGFAnimFinished, player.gfAtlasAnims, true, player.gfOffsets);
			else
			{
				// spritesheet with the same name inside the folder
				var sheet:String = key + '/' + key.substr(key.lastIndexOf('/') + 1);
				if(Paths.fileExists('images/$sheet.png', IMAGE))
				{
					gf = new FlxSprite(cutoutSize, 260);
					gf.frames = Paths.getSparrowAtlas(sheet);
					gf.animation.addByPrefix('idle', 'idle', 12, false);
					gf.animation.play('idle');
					gf.antialiasing = ClientPrefs.data.antialiasing;
				}
			}
		});

		if(gf != null)
		{
			gf.visible = false;
			gfGroup.add(gf);
		}
		gfSprites.set(cacheKey, gf);
		return gf;
	}

	// Returns false if the sprite isn't an atlas or doesn't have that animation
	function playPreviewAnim(sprite:FlxSprite, name:String, looped:Bool = false):Bool
	{
		if(sprite == null || !Std.isOfType(sprite, CharSelectSprite)) return false;
		var animated:CharSelectSprite = cast sprite;
		return animated.playAnim(name, looped);
	}

	function onPreviewAnimFinished(atlas:CharSelectSprite, name:String)
	{
		var sprite:FlxSprite = cast atlas;
		switch(name)
		{
			case 'slidein':
				if(!atlas.playAnim('slidein idle point')) atlas.playAnim('idle');
			case 'slidein idle point', 'cannot select Label', 'unlock':
				atlas.playAnim('idle');
			case 'deselect':
				if(!atlas.playAnim('deselect loop start')) atlas.playAnim('idle');
			case 'slideout', 'death':
				if(sprite != curPreview) sprite.visible = false;
			case 'idle':
				if(sprite == previews.get(LOCKED)) atlas.playAnim('idle'); //Mr. Static doesn't wait for the beat
		}
	}

	function onGFAnimFinished(atlas:CharSelectSprite, name:String)
	{
		if(name == 'deselect') atlas.playAnim('idle');
	}

	function goToSlot(slot:Int, playSlide:Bool = true)
	{
		if(slot == curSlot) return;
		cursorX = (slot % SLOTS_PER_ROW) - 1;
		cursorY = Std.int((slot % SLOTS_PER_PAGE) / SLOTS_PER_ROW) - 1;

		var previousId:String = curChar;
		curSlot = slot;
		var player:PlayableCharacter = playerAt(slot);

		// Who was there leaves
		var lastPreview:FlxSprite = curPreview;
		curPreview = getPreview(player);
		if(lastPreview != null && lastPreview != curPreview)
		{
			FlxTween.cancelTweensOf(lastPreview);
			if(!playSlide) lastPreview.visible = false;
			else if(!playPreviewAnim(lastPreview, 'slideout'))
			{
				if(Std.isOfType(lastPreview, CharSelectAtlas)) lastPreview.visible = false;
				else FlxTween.tween(lastPreview, {alpha: 0}, 0.15, {onComplete: function(_) if(lastPreview != curPreview) lastPreview.visible = false});
			}
		}

		// And the new one comes in
		if(curPreview != null)
		{
			FlxTween.cancelTweensOf(curPreview);
			curPreview.visible = true;
			curPreview.alpha = 1;
			if(!playPreviewAnim(curPreview, playSlide ? 'slidein' : 'idle') && !playPreviewAnim(curPreview, 'idle') && playSlide)
			{
				curPreview.alpha = 0;
				FlxTween.tween(curPreview, {alpha: 1}, 0.25, {ease: FlxEase.cubeOut});
			}
		}

		showGF(player);
		updateStatic();

		if(player != null && player.unlocked && curPreview != null)
			funkin.save.Save.instance.addCharacterSeen(player.id);
		if(playSlide && curChar != previousId) dispatchCharacterEvent(ScriptEventType.CHARACTER_SELECTED);

		showNametag(player, playSlide && curChar != previousId);
	}

	function showGF(player:PlayableCharacter):Void
	{
		var lastGF:FlxSprite = curGF;
		curGF = getGF(player);
		if(lastGF != null && lastGF != curGF) lastGF.visible = false;
		if(curGF != null)
		{
			curGF.visible = true;
			if(lastGF != curGF) playPreviewAnim(curGF, 'idle');
		}
	}

	function showNametag(player:PlayableCharacter, animated:Bool):Void
	{
		var graphic:FlxGraphic = null;
		withPlayerMod(player, function() graphic = getNametag(player));
		nametag.visible = (graphic != null);
		nametag.shader = null;
		mosaicTime = -1;
		mosaicStep = -1;
		if(graphic != null)
		{
			nametag.loadGraphic(graphic);
			nametag.scale.set(1, 1);
			nametag.updateHitbox();
			nametag.scale.set(0.77, 0.77);
			if(animated && mosaic != null && nametag.width > 1)
			{
				mosaicTime = 0;
				updateMosaic(0);
			}
		}
	}

	// V-Slice's two Nametag sequences meet at 2/30 s. A single clock lets a
	// second selection restart the effect without timers changing the new card.
	function updateMosaic(elapsed:Float):Void
	{
		if(mosaicTime < 0) return;
		mosaicTime += elapsed;
		var step = Std.int(mosaicTime * 30);
		if(step == mosaicStep) return;
		mosaicStep = step;
		nametag.shader = mosaic;
		switch(step)
		{
			case 0, 4: mosaic.setBlockSize(nametag.width / 10, nametag.height / 10);
			case 1: mosaic.setBlockSize(nametag.width / 73, nametag.height / 6);
			case 2: mosaic.setBlockSize(1, 1);
			case 3: mosaic.setBlockSize(nametag.width / 27, nametag.height / 26);
			default:
				mosaic.setBlockSize(1, 1);
				nametag.shader = null;
				mosaicTime = -1;
		}
	}

	public static function getNametag(player:PlayableCharacter):FlxGraphic
	{
		var key:String = nametagKey(player);
		return (key != null) ? Paths.image(key) : null;
	}

	/**
	 * Where the name card of a player is (null: it has none): "charSelect/(id)Nametag" (V-Slice 0.8, "boyfriendNametag" for bf),
	 * or "ui/character-select/characters/nametag-(id)" (V-Slice 0.9's).
	 */
	public static function nametagKey(player:PlayableCharacter):String
	{
		var id:String = (player != null) ? player.id : 'locked';
		var keys:Array<String> = ['charSelect/' + ((id == PlayableCharacters.DEFAULT) ? 'boyfriend' : id) + 'Nametag', 'ui/character-select/characters/nametag-$id'];
		for (key in keys) if(Paths.fileExists('images/$key.png', IMAGE)) return key;
		return null;
	}

	// ------------------------------------------------------------------------------------------

	var holdTimers:Array<Float> = [0, 0, 0, 0]; //left, down, up, right
	var stageTall:Int = 0;
	var stageTop:FlxSprite;
	override function draw():Void
	{
		var pad = backend.GameScaleMode.menuPadding;
		var tall = backend.GameScaleMode.menuPaddingY;
		if(stagePadding != pad || stageTall != tall)
		{
			stagePadding = pad;
			stageTall = tall;
			stageFloor.visible = pad > 0 || tall > 0;
			stageTop.visible = tall > 0;
			stageTop.scale.set(FlxG.width, tall + FlxG.height / 2);
			stageTop.updateHitbox();
			stageTop.y = -tall;
			// (up from where they end, on the stage. They move a bit more than the camera)
			curtains.scale.y = (tall > 0) ? 1 + tall / Math.max(1, curtains.frameHeight) : 1;
			curtains.origin.y = (tall > 0) ? curtains.frameHeight : curtains.frameHeight / 2;
			// Keep the centre fixed and allow for parallax at both ends of the grid.
			curtains.scale.x = Math.max(1, (FlxG.width + 2 * pad + 48) / Math.max(1, curtains.frameWidth));
			barthing.x = -pad;
		}
		super.draw();
	}

	override function update(elapsed:Float)
	{
		// (with no music yet while padlocks open, everyone keeps dancing to its tempo)
		if(unlockStep >= 0) Conductor.songPosition += elapsed * 1000;
		else if(FlxG.sound.music != null) Conductor.songPosition = FlxG.sound.music.time;

		if(!introClosed)
		{
			introClosed = true;
			subStateClosed.dispatch(null);
		}

		super.update(elapsed);
		updateMosaic(elapsed);
		#if desktop takeLockedArt(); #end

		if(unlockStep >= 0) updateUnlock(elapsed);
		if(allowInput && !leaving)
		{
			if(!pressedSelect)
			{
				var moved:Bool = false;
				var held:Array<Bool> = [controls.UI_LEFT, controls.UI_DOWN, controls.UI_UP, controls.UI_RIGHT];
				var pressed:Array<Bool> = [controls.UI_LEFT_P, controls.UI_DOWN_P, controls.UI_UP_P, controls.UI_RIGHT_P];
				for (i in 0...4)
				{
					holdTimers[i] = held[i] ? holdTimers[i] + elapsed : 0;
					if(pressed[i])
					{
						moveCursor(i);
						moved = true;
					}
				}
				if(moved) FlxG.sound.play(Paths.sound('CS_select'), 0.7);

				if(controls.BACK) exit(false);
				else if(controls.ACCEPT) confirm();
				else updateMouse(elapsed);
			}
			else if(controls.BACK || (usingMouse() && FlxG.mouse.justPressedRight)) deselect();
		}

		updateGrid(elapsed);
		updateIcons(elapsed);
		updateCursor(elapsed);

		slideNametag(nametagY);

		if(autoFollow && !leaving)
		{
			camFollow.screenCenter();
			camFollow.x += cursorX * 10;
			camFollow.y += cursorY * 10;
		}

		// Characters used as preview keep dancing
		var char:Character = Std.downcast(curPreview, Character);
		if(char != null && char.isAnimationFinished()) char.dance();

		#if desktop
		if (allowInput && !leaving && !pressedSelect && controls.justPressed('debug_1'))
		{
			leaving = true;
			FlxG.mouse.visible = false;
			MusicBeatState.switchState(new states.editors.CharSelectEditorState());
		}
		#end
	}

	// (a finger moves the mouse as well, but it's a touch: see onTouchTap())
	inline function usingMouse():Bool
		return #if mobile false #else allowMouse && !backend.TouchControls.mouseIsTouch && (backend.TouchControls.points.length == 0 || backend.TouchControls.fromMouse) #end;

	/**
	 * Pointing at an icon goes to it and clicking it confirms. A click on the icons seen of another page goes to that page, and so
	 * does the wheel. The right button goes back.
	 */
	function updateMouse(elapsed:Float):Void
	{
		if(!usingMouse()) return;

		var mouse = FlxG.mouse;
		var moved:Bool = mouse.deltaScreenX != 0 || mouse.deltaScreenY != 0;
		if(moved || mouse.justPressed || mouse.wheel != 0)
		{
			mouse.visible = true;
			mouseStill = 0;
		}
		else if((mouseStill += elapsed) > 2) mouse.visible = false;

		if(mouse.justPressedRight)
		{
			exit(false);
			return;
		}

		if(mouse.wheel != 0)
		{
			var slot:Int = curSlot + ((mouse.wheel > 0) ? -SLOTS_PER_PAGE : SLOTS_PER_PAGE);
			if(slot >= 0 && slot < slots.length) pickSlot(slot);
			return;
		}

		if(!moved && !mouse.justPressed) return;
		var slot:Int = slotAt(mouse.gameX, mouse.gameY);
		if(slot < 0) return;

		var onPage:Bool = Std.int(slot / SLOTS_PER_PAGE) == curPage;
		if(onPage || mouse.justPressed) pickSlot(slot);
		if(onPage && mouse.justPressed) confirm();
	}

	/**
	 * A finger touched the screen (called by `backend.TouchControls`), like on V-Slice: on an icon it goes to it, on the one that's
	 * selected or on the character it confirms, and once confirmed any touch takes it back.
	 */
	public function onTouchTap(x:Float, y:Float):Bool
	{
		if(!allowInput || leaving) return true;
		if(pressedSelect)
		{
			deselect();
			return true;
		}

		var slot:Int = slotAt(x, y);
		if(slot >= 0 && slot != curSlot) pickSlot(slot);
		else if(slot >= 0 || (x >= FlxG.width * 0.65 && x <= FlxG.width * 0.65 + 300 && y >= FlxG.height * 0.2 && y <= FlxG.height * 0.2 + 500))
			confirm();
		return true;
	}

	function pickSlot(slot:Int):Void
	{
		if(slot == curSlot) return;
		cursorDenied.visible = false;
		goToSlot(slot);
		FlxG.sound.play(Paths.sound('CS_select'), 0.7);
	}

	/**
	 * The slot whose icon is at a point of the screen, -1 if there's none. Each one takes its whole place on the grid, whatever the
	 * size of its icon, so there are no gaps between them.
	 */
	public function slotAt(x:Float, y:Float):Int
	{
		for (index => icon in icons)
		{
			if(!icon.visible) continue; //(on a page that isn't shown)
			if(Math.abs(x - (icon.x + icon.width / 2)) <= ICON_SPREAD_X / 2 && Math.abs(y - (icon.y + icon.height / 2)) <= ICON_SPREAD_Y / 2)
				return index;
		}
		return -1;
	}

	function moveCursor(direction:Int)
	{
		// (sideways it stays on its row, up and down it goes through the rows of every page)
		var column:Int = curSlot % SLOTS_PER_ROW;
		var row:Int = Std.int(curSlot / SLOTS_PER_ROW);
		switch(direction)
		{
			case 0: column--;
			case 1: row++;
			case 2: row--;
			case 3: column++;
		}
		column = FlxMath.wrap(column, 0, SLOTS_PER_ROW - 1);
		row = FlxMath.wrap(row, 0, Std.int(slots.length / SLOTS_PER_ROW) - 1);

		cursorDenied.visible = false;
		goToSlot(row * SLOTS_PER_ROW + column);
	}

	// Holding a direction keeps moving the cursor to the music
	override function stepHit()
	{
		super.stepHit();
		if(!allowInput || pressedSelect || leaving) return;

		var moved:Bool = false;
		for (i in 0...4)
		{
			if(holdTimers[i] < 0.5) continue;

			moveCursor(i);
			moved = true;
		}
		if(moved) FlxG.sound.play(Paths.sound('CS_select'), 0.7);
	}

	override function beatHit()
	{
		super.beatHit();

		// the idles are a single bop, repeated to the music
		for (sprite in [curPreview, curGF])
		{
			if(sprite == null) continue;

			var atlas:CharSelectSprite = Std.isOfType(sprite, CharSelectSprite) ? cast sprite : null;
			if(atlas != null)
			{
				if(atlas.curAnim == 'idle' && atlas.animFinished && (sprite != curGF || curBeat % Std.int(Math.max(1, gfDanceEvery)) == 0))
					atlas.playAnim('idle');
			}
			else if(sprite == curGF && curBeat % Std.int(Math.max(1, gfDanceEvery)) == 0)
				sprite.animation.play('idle', true);
		}
	}

	function dispatchCharacterEvent(type:String):Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.dispatchToMenu(new CharacterSelectScriptEvent(type, curChar), [playerChill, curGF]);
		#end
	}

	function confirm()
	{
		var player:PlayableCharacter = playerAt(curSlot);
		if(player == null)
		{
			// Nobody there
			playPreviewAnim(curPreview, 'cannot select Label');
			FlxG.sound.play(Paths.sound('CS_locked'));
			if(icons[curSlot].animation.exists('clicked')) icons[curSlot].animation.play('clicked', true);

			cursorDenied.visible = true;
			cursorDenied.animation.play('idle', true);
			return;
		}

		setCursorConfirmed(true);
		FlxG.sound.play(Paths.sound('CS_confirm'), 0.5);
		dispatchCharacterEvent(ScriptEventType.CHARACTER_CONFIRMED);
		pressedSelect = true;

		FlxTween.cancelTweensOf(FlxG.sound.music);
		FlxTween.tween(FlxG.sound.music, {pitch: 0.1}, 1, {ease: FlxEase.quadInOut});
		FlxTween.tween(FlxG.sound.music, {volume: 0}, 1.5, {ease: FlxEase.quadInOut});

		playPreviewAnim(curPreview, 'select');
		playPreviewAnim(curGF, 'confirm', true);

		selectTimer.start(1.5, function(_) exit(true));
	}

	function deselect()
	{
		selectTimer.cancel();
		setCursorConfirmed(false);
		dispatchCharacterEvent(ScriptEventType.CHARACTER_DESELECTED);
		pressedSelect = false;
		FlxG.sound.play(Paths.sound('cancelMenu'));

		FlxTween.cancelTweensOf(FlxG.sound.music);
		FlxTween.tween(FlxG.sound.music, {pitch: 1, volume: 1}, 1, {ease: FlxEase.quartInOut});

		if(!playPreviewAnim(curPreview, 'deselect')) playPreviewAnim(curPreview, 'idle');
		if(!playPreviewAnim(curGF, 'deselect')) playPreviewAnim(curGF, 'idle');

		// back to dancing once the music is back to normal, like on V-Slice ("deselect loop start" goes on until then)
		deselectTimer.start(1, function(_)
		{
			var atlas:CharSelectSprite = Std.isOfType(curPreview, CharSelectSprite) ? cast curPreview : null;
			if(atlas == null || (atlas.curAnim != 'deselect' && atlas.curAnim != 'deselect loop start')) return;

			atlas.playAnim('idle');
			playPreviewAnim(curGF, 'idle');
		});
	}

	function exit(saveSelection:Bool)
	{
		if(leaving) return;
		leaving = true;
		autoFollow = false;
		FlxG.mouse.visible = false;
		updateStatic();

		if(saveSelection && slots[curSlot] != null)
		{
			PlayableCharacters.select(slots[curSlot].id);
			ClientPrefs.saveSettings();
		}
		else
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			FlxTween.cancelTweensOf(FlxG.sound.music);
			FlxTween.tween(FlxG.sound.music, {volume: 0}, 0.7, {ease: FlxEase.quadInOut});
		}

		for (sprite in [cursor, cursorLightBlue, cursorDarkBlue, cursorConfirmed])
			FlxTween.tween(sprite, {alpha: 0}, 0.8, {ease: FlxEase.expoOut});

		FlxTween.tween(barthing, {y: barthing.y + 80}, 0.8, {ease: FlxEase.backIn});
		FlxTween.num(nametagY, nametagY + 80, 0.8, {ease: FlxEase.backIn}, slideNametag);
		FlxTween.tween(dipshitBacking, {y: dipshitBacking.y + 210}, 0.8, {ease: FlxEase.backIn});
		FlxTween.tween(chooseDipshit, {y: chooseDipshit.y + 200}, 0.8, {ease: FlxEase.backIn});
		FlxTween.tween(dipshitBlur, {y: dipshitBlur.y + 220}, 0.8, {ease: FlxEase.backIn});
		FlxTween.num(gridSlide, gridSlide + 300, 0.8, {ease: FlxEase.backIn}, slideGrid);

		FlxG.camera.followLerp = 1;
		FlxTween.cancelTweensOf(camFollow);
		FlxTween.tween(camFollow, {y: camFollow.y - 150}, 0.8, {ease: FlxEase.backIn});
		FlxG.camera.fade(FlxColor.BLACK, 0.8, false);

		new FlxTimer().start(0.8, function(_)
		{
			// the sound object keeps its pitch between songs
			FlxTween.cancelTweensOf(FlxG.sound.music);
			FlxG.sound.music.pitch = 1;
			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);

			FlxTransitionableState.skipNextTransIn = true;
			if(ClientPrefs.data.freeplayStyle == 'V-Slice')
			{
				FreeplayStateVslice.fromCharSelect = true;
				MusicBeatState.switchState(new FreeplayStateVslice());
			}
			else
				MusicBeatState.switchState(new FreeplayState());
		});
	}
}

/**
 * Texture atlas whose animations are the frame labels of its main timeline, like the Character Select ones from V-Slice.
 */
class CharSelectAtlas extends FlxAnimate implements CharSelectSprite
{
	public var curAnim(default, null):String = null;
	public var animFinished(default, null):Bool = true;

	var onFinish:CharSelectSprite->String->Void;

	/**
	 * @param anims 	V-Slice 0.9's animations of it (`{name: "slideIn", prefix: "my slide in label"}`), when its file has them: each one
	 * 					is played where the frame label of the same name in 0.9's usual ones would be (see `CharSelectSheet.NAMES_09`).
	 * @param gf 		If it's a girlfriend (for the names of 0.9's animations).
	 * @param offsets 	Where it's moved from its place (0.9's "offsets").
	 */
	public function new(x:Float, y:Float, key:String, ?onFinish:CharSelectSprite->String->Void, ?anims:Array<Dynamic>, gf:Bool = false, ?offsets:Array<Float>)
	{
		super(x, y);
		this.onFinish = onFinish;
		antialiasing = ClientPrefs.data.antialiasing;

		Paths.loadAnimateAtlas(this, key);
		stageAroundOrigin = true; //(V-Slice's Character Select atlases are all placed by their files: see PsychFlxAnimate)
		if(anim.curSymbol != null)
		{
			var labels:Array<String> = anim.curSymbol.getFrameLabelNames();
			for (label in labels)
				addAnimByFrameLabel(label, label);

			if(anims != null) for (data in anims)
			{
				var role:String = CharSelectSheet.roleOf09(backend.VSliceConvert.str(data.name, ''), gf);
				var prefix:String = backend.VSliceConvert.str(data.prefix, '');
				if(role != null && labels.contains(prefix)) addAnimByFrameLabel(role, prefix);
			}
		}
		if(offsets != null)
		{
			this.x += offsets[0];
			this.y += offsets[1];
		}
	}

	public function hasAnim(name:String):Bool
	{
		@:privateAccess
		return anim.animsMap.exists(name);
	}

	public function playAnim(name:String, looped:Bool = false):Bool
	{
		if(!hasAnim(name)) return false;

		anim.play(name, true);
		anim.loopType = looped ? Loop : PlayOnce;
		curAnim = name;
		animFinished = false;

		// animations can change after the sprite's update, without this the next draw would use what was left from the last one
		anim.update(0);
		return true;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if(!animFinished && curAnim != null && anim.finished)
		{
			animFinished = true;
			if(onFinish != null) onFinish(this, curAnim);
		}
	}
}

/**
 * A padlock opening: V-Slice's texture atlas of them, which has its colored parts painted with the color of the slot.
 */
class UnlockingLock extends CharSelectAtlas
{
	static final COLORS:Array<FlxColor> = [0xFF31F2A5, 0xFF20ECCD, 0xFF24D9E8, 0xFF20ECCD, 0xFF20C8D4, 0xFF209BDD, 0xFF209BDD, 0xFF2362C9, 0xFF243FB9];

	public function new()
	{
		super(0, 0, 'charSelect/lock');
	}

	/**
	 * @param x 	Where the padlock of the slot is (`CharacterSelectState.makeLock()`).
	 */
	@:access(flxanimate.animate.FlxLayer)
	public function setSlot(slot:Int, x:Float, y:Float):Void
	{
		setPosition(x - 3 - 230, y + 2 - 110); //(how V-Slice places the atlas, from where its sheet is)

		// (V-Slice 0.9's colors past the first page: back from the last one, and so on)
		var index:Int = slot % (COLORS.length * 2);
		var color:FlxColor = COLORS[(index < COLORS.length) ? index : COLORS.length * 2 - 1 - index];
		var paint = new flxanimate.effects.FlxAdvanced(new openfl.geom.ColorTransform(0, 0, 0, 1, color.red, color.green, color.blue, 0));
		for (symbol in anim.symbolDictionary)
			for (layer in symbol.timeline.getList())
				if(layer.name == 'color' && layer._keyframes != null) for (keyFrame in layer._keyframes) keyFrame.colorEffect = paint;
	}
}

/**
 * What Character Select plays animations on: a texture atlas (`CharSelectAtlas`) or a spritesheet (`CharSelectSheet`).
 */
interface CharSelectSprite
{
	public var curAnim(default, null):String;
	public var animFinished(default, null):Bool;
	public function hasAnim(name:String):Bool;
	public function playAnim(name:String, looped:Bool = false):Bool;
}

/**
 * Vortex only: a player (or its girlfriend) on Character Select from a spritesheet instead of a texture atlas
 * ("charSelect.vortexSheet" and "charSelect.gf.vortexSheet" of the player's file), with the name of each animation chosen in it:
 *
 *     "vortexSheet": {"assetPath": "charSelect/bfSheet", "scale": 1, "offsets": [0, 0], "fps": 24,
 *         "animations": {"start": "bf slide in", "loop": "bf idle", "confirm": "bf select", "cancel": "bf deselect", "leave": "bf slide out"}}
 *
 * Each is played where V-Slice plays its frame label: start = "slidein", loop = "idle", confirm = "select" (the girlfriend's "confirm"),
 * cancel = "deselect", leave = "slideout". V-Slice doesn't know the field: there the texture atlas of the usual place is used.
 */
class CharSelectSheet extends FlxSprite implements CharSelectSprite
{
	public static final PLAYER_ROLES:Array<Array<String>> = [['start', 'slidein'], ['loop', 'idle'], ['confirm', 'select'], ['cancel', 'deselect'], ['leave', 'slideout']];
	public static final GF_ROLES:Array<Array<String>> = [['loop', 'idle'], ['confirm', 'confirm'], ['cancel', 'deselect']];

	/**
	 * V-Slice 0.9's names of the animations of a player and of a girlfriend ("characterData.animations"), and the frame label of the
	 * menu each one is played as here.
	 */
	public static final NAMES_09:Map<String, String> = ['slideIn' => 'slidein', 'idle' => 'idle', 'select' => 'select', 'deselect' => 'deselect', 'slideOut' => 'slideout'];
	public static final NAMES_09_GF:Map<String, String> = ['idle' => 'idle', 'select' => 'confirm', 'deselect' => 'deselect'];
	// (0.9's prefixes of them when the file has none)
	static final DEFAULT_PREFIXES_09:Map<String, String> = ['slideIn' => 'slidein', 'idle' => 'idle', 'select' => 'select', 'deselect' => 'deselect', 'slideOut' => 'slideout'];
	static final DEFAULT_PREFIXES_09_GF:Map<String, String> = ['idle' => 'idle', 'select' => 'confirm', 'deselect' => 'deselect'];

	public static function roleOf09(name:String, gf:Bool):String
		return (gf ? NAMES_09_GF : NAMES_09).get(name);

	public var curAnim(default, null):String = null;
	public var animFinished(default, null):Bool = true;

	var onFinish:CharSelectSprite->String->Void;
	var loopCurrent:Bool = false;

	// V-Slice 0.9's "offsets" and "looped" of each animation (by the name it's played as here), and the offset `updateHitbox()` gave
	var animOffsets:Map<String, Array<Float>> = [];
	var loopedAnims:Map<String, Bool> = [];
	var baseOffset:FlxPoint = FlxPoint.get();

	/**
	 * The sprite of a sheet of a player's file, null if its image isn't there.
	 */
	public static function make(x:Float, y:Float, sheet:Dynamic, roles:Array<Array<String>>, ?onFinish:CharSelectSprite->String->Void):CharSelectSheet
	{
		if(sheet == null) return null;
		var path:String = backend.VSliceConvert.stripLibrary(backend.VSliceConvert.str(sheet.assetPath, ''));
		if(path.length < 1 || !Paths.fileExists('images/$path.png', IMAGE)) return null;
		try
		{
			return new CharSelectSheet(x, y, sheet, roles, onFinish);
		}
		catch(e:Dynamic)
		{
			trace('Character Select: the spritesheet "$path" could not be used: $e');
			return null;
		}
	}

	public function new(x:Float, y:Float, sheet:Dynamic, roles:Array<Array<String>>, ?onFinish:CharSelectSprite->String->Void)
	{
		super(x, y);
		this.onFinish = onFinish;
		antialiasing = ClientPrefs.data.antialiasing;

		var path:String = backend.VSliceConvert.stripLibrary(backend.VSliceConvert.str(sheet.assetPath, ''));
		frames = Paths.getSparrowAtlas(path);
		var fps:Float = backend.VSliceConvert.num(sheet.fps, 24);
		if(sheet.animationList != null)
		{
			// V-Slice 0.9's "characterData" of a spritesheet: its animations by 0.9's names, its usual ones when it has none
			var gf:Bool = (roles == GF_ROLES);
			var list:Array<Dynamic> = backend.VSliceConvert.list(sheet.animationList);
			if(list.length < 1) list = [for (name => prefix in (gf ? DEFAULT_PREFIXES_09_GF : DEFAULT_PREFIXES_09)) {name: name, prefix: prefix}];
			for (data in list)
			{
				var role:String = roleOf09(backend.VSliceConvert.str(data.name, ''), gf);
				var prefix:String = backend.VSliceConvert.str(data.prefix, '');
				if(role == null || prefix.length < 1) continue;
				var rate:Float = backend.VSliceConvert.num(data.frameRate, fps);
				var indices:Array<Int> = [for (i in backend.VSliceConvert.list(data.frameIndices)) Std.int(i)];
				if(indices.length > 0) animation.addByIndices(role, prefix, indices, '', rate, false, data.flipX == true, data.flipY == true);
				else animation.addByPrefix(role, prefix, rate, false, data.flipX == true, data.flipY == true);
				if(!animation.exists(role)) continue;
				// (0.9 draws it that much up and to the left, `getScreenPosition()` of its `CharSelectCharacter`)
				if(data.offsets != null) animOffsets.set(role, backend.VSliceConvert.pair(data.offsets, 0, 0));
				if(data.looped == true) loopedAnims.set(role, true);
			}
		}
		else
		{
			var names:Dynamic = sheet.animations;
			for (role in roles)
			{
				var prefix:String = (names != null) ? backend.VSliceConvert.str(Reflect.field(names, role[0]), '') : '';
				if(prefix.length > 0) animation.addByPrefix(role[1], prefix, fps, false);
			}
		}

		var size:Float = backend.VSliceConvert.num(sheet.scale, 1);
		scale.set(size, size);
		updateHitbox();
		baseOffset.set(offset.x, offset.y);
		var offsets:Array<Float> = backend.VSliceConvert.pair(sheet.offsets, 0, 0);
		this.x += offsets[0];
		this.y += offsets[1];
	}

	public function hasAnim(name:String):Bool
		return animation.exists(name);

	public function playAnim(name:String, looped:Bool = false):Bool
	{
		if(!hasAnim(name)) return false;
		animation.play(name, true);
		loopCurrent = looped || loopedAnims.exists(name);
		curAnim = name;
		animFinished = false;
		var animOffset:Array<Float> = animOffsets.get(name);
		offset.set(baseOffset.x + ((animOffset != null) ? animOffset[0] : 0), baseOffset.y + ((animOffset != null) ? animOffset[1] : 0));
		return true;
	}

	/**
	 * The offsets of an animation (V-Slice 0.9's "offsets" of it), for the editor to move it: it's drawn that much up and to the left.
	 */
	public function setAnimOffset(name:String, x:Float, y:Float):Void
	{
		animOffsets.set(name, [x, y]);
		if(curAnim == name) offset.set(baseOffset.x + x, baseOffset.y + y);
	}

	public function getAnimOffset(name:String):Array<Float>
	{
		var found:Array<Float> = animOffsets.get(name);
		return (found != null) ? found.copy() : [0, 0];
	}

	override function destroy():Void
	{
		baseOffset = flixel.util.FlxDestroyUtil.put(baseOffset);
		super.destroy();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(animFinished || curAnim == null || animation.curAnim == null || !animation.curAnim.finished) return;

		if(loopCurrent)
		{
			animation.play(curAnim, true);
			return;
		}
		animFinished = true;
		if(onFinish != null) onFinish(this, curAnim);
	}
}

/** V-Slice's selected pixel icon. Filter the unscaled frame before the grid enlarges it. */
@:access(openfl.display.BitmapData)
@:access(openfl.display.OpenGLRenderer)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display3D.Context3D)
@:access(openfl.filters.BitmapFilter)
class CharSelectIcon extends FlxSprite
{
	public var outlined:Bool = false;
	static final SELECTED_FILTERS:Array<openfl.filters.BitmapFilter> = [
		new DropShadowFilter(0, 0, 0xFFFFFF, 1, 2, 2, 19),
		new DropShadowFilter(5, 45, 0x000000, 1, 2, 2, 1)
	];

	var renderer:OpenGLRenderer;
	var cropped:BitmapData;
	var result:FlxGraphic;
	var scratch:BitmapData;
	var original:BitmapData;
	var lastFrame:FlxFrame;

	override function drawFrameComplex(source:FlxFrame, camera:flixel.FlxCamera):Void
	{
		if(!outlined || FlxG.stage.context3D == null || source.frame.width < 1 || source.frame.height < 1)
		{
			super.drawFrameComplex(source, camera);
			return;
		}
		if(lastFrame != frame || result == null || result.bitmap.__texture == null)
			renderOutline(source);
		super.drawFrameComplex(result.imageFrame.frame, camera);
	}

	// Keep all passes on the GPU, including when GPU Caching has discarded the PNG.
	// Only the animation frame affects these filters. Moving the cursor doesn't.
	function renderOutline(source:FlxFrame):Void
	{
		var rect = source.frame;
		var w = Std.int(rect.width), h = Std.int(rect.height);
		if(renderer == null)
		{
			renderer = new OpenGLRenderer(FlxG.stage.context3D);
			renderer.__worldTransform = new openfl.geom.Matrix();
			renderer.__worldColorTransform = new openfl.geom.ColorTransform();
		}
		var left = 0, right = 0, top = 0, bottom = 0;
		for(filter in SELECTED_FILTERS)
		{
			left += filter.__leftExtension;
			right += filter.__rightExtension;
			top += filter.__topExtension;
			bottom += filter.__bottomExtension;
		}
		if(cropped == null || cropped.width != w || cropped.height != h)
		{
			releaseBuffers();
			cropped = new BitmapData(w, h, true, 0);
			var output = new BitmapData(w + left + right, h + top + bottom, true, 0);
			result = FlxGraphic.fromBitmapData(output, false, null, false);
			result.destroyOnNoUse = false;
			scratch = new BitmapData(output.width, output.height, true, 0);
			original = new BitmapData(output.width, output.height, true, 0);
		}

		// Crop first so neighbouring frames from a spritesheet cannot bleed into the padding.
		var context = renderer.__context3D;
		var clip = context.__state.scissorEnabled ? context.__state.scissorRectangle.clone() : null;
		context.setScissorRectangle(null);
		renderer.__setBlendMode(NORMAL);
		renderer.__worldTransform.setTo(1, 0, 0, 1, -rect.x, -rect.y);
		pass(source.parent.bitmap, cropped, renderer.__defaultDisplayShader, false);
		renderer.__worldTransform.setTo(1, 0, 0, 1, left, top);
		var input = result.bitmap;
		pass(cropped, input, renderer.__defaultDisplayShader, false);
		renderer.__worldTransform.identity();
		var output = scratch;
		for(filter in SELECTED_FILTERS)
		{
			pass(input, original, renderer.__defaultDisplayShader, false);
			for(i in 0...filter.__numShaderPasses)
			{
				renderer.__setBlendMode(filter.__shaderBlendMode);
				pass(input, output, filter.__initShader(renderer, i, original), filter.__smooth);
				var tmp = input;
				input = output;
				output = tmp;
			}
		}
		if(input != result.bitmap) pass(input, result.bitmap, renderer.__defaultDisplayShader, false);
		context.setScissorRectangle(clip);
		@:privateAccess backend.CameraBlend.forgetState(renderer);
		@:privateAccess backend.CameraBlend.forgetState(Std.downcast(FlxG.stage.__renderer, OpenGLRenderer));

		var filtered = result.imageFrame.frame;
		filtered.offset.set(source.offset.x - left, source.offset.y - top);
		filtered.sourceSize.copyFrom(source.sourceSize);
		filtered.angle = source.angle;
		@:privateAccess filtered.cacheFrameMatrix();
		lastFrame = frame;
	}

	inline function pass(input:BitmapData, output:BitmapData, shader:openfl.display.Shader, smooth:Bool):Void
	{
		renderer.__setRenderTarget(output);
		renderer.__renderFilterPass(input, shader, smooth);
		output.__textureVersion = output.image.version;
	}

	function releaseBuffers():Void
	{
		if(cropped != null) cropped.dispose();
		if(scratch != null) scratch.dispose();
		if(original != null) original.dispose();
		if(result != null) result.destroy();
	}

	override function destroy():Void
	{
		releaseBuffers();
		renderer = null;
		super.destroy();
	}
}

// V-Slice exposes the animation name and loop flag on gfChill.anim. Keep the
// selector's beat handling in sync when a module plays another atlas label.
@:keep
private class CharSelectAtlasAnim
{
	var sprite:CharSelectAtlas;
	public function new(sprite:CharSelectAtlas) this.sprite = sprite;

	public var name(get, never):String;
	function get_name():String return sprite.curAnim;
	public var curAnim(get, never):CharSelectAtlasAnim;
	function get_curAnim():CharSelectAtlasAnim return name != null ? this : null;
	public var curFrame(get, set):Int;
	function get_curFrame():Int return sprite.anim.curFrame;
	function set_curFrame(value:Int):Int return sprite.anim.curFrame = value;
	public var looped(get, set):Bool;
	function get_looped():Bool return sprite.anim.loopType == Loop;
	function set_looped(value:Bool):Bool
	{
		sprite.anim.loopType = value ? Loop : PlayOnce;
		return value;
	}

	public function play(label:String, force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		if(!force && label == name && !sprite.animFinished) return;
		if(!sprite.playAnim(label)) return;
		sprite.anim.reversed = reversed;
		if(frame > 0) sprite.anim.curFrame = frame;
	}
}

/**
 * Character Select's Girlfriend as V-Slice scripts know her (`gfChill`): how often she dances, and the sprite that's shown.
 */
@:access(states.CharacterSelectState)
class CharSelectGFProxy extends FlxTypedGroup<FlxSprite>
{
	var state:CharacterSelectState;

	public function new(state:CharacterSelectState)
	{
		super();
		this.state = state;
	}

	// Where she is, V-Slice's Girlfriend is one sprite (scripts put things on her boombox from there)
	public var x(get, never):Float;
	function get_x():Float return (state.curGF != null) ? state.curGF.x : state.cutoutSize;
	public var y(get, never):Float;
	function get_y():Float return (state.curGF != null) ? state.curGF.y : 0;

	/**
	 * The texture atlas of the Girlfriend that's shown, empty when there's none (V-Slice's).
	 */
	public var currentGFPath(get, never):String;
	function get_currentGFPath():String
	{
		var player:PlayableCharacter = (state.curSlot >= 0 && state.curSlot < state.slots.length) ? state.slots[state.curSlot] : null;
		if(player == null || !player.unlocked || player.gfAsset == null) return '';
		return player.gfAsset;
	}

	public var danceEvery(get, set):Int;
	function get_danceEvery():Int return state.gfDanceEvery;
	function set_danceEvery(value:Int):Int return state.gfDanceEvery = value;

	public var sprite(get, never):FlxSprite;
	function get_sprite():FlxSprite return state.curGF;

	var atlasSprite:CharSelectAtlas;
	var atlasAnim:CharSelectAtlasAnim;
	public var anim(get, never):Dynamic;
	function get_anim():Dynamic
	{
		var current = Std.downcast(sprite, CharSelectAtlas);
		if(current == null) return sprite?.animation;
		if(current != atlasSprite)
		{
			atlasSprite = current;
			atlasAnim = new CharSelectAtlasAnim(current);
		}
		return atlasAnim;
	}

	public var alpha(get, set):Float;
	function get_alpha():Float return (state.curGF != null) ? state.curGF.alpha : 1;
	function set_alpha(value:Float):Float
	{
		if(state.curGF != null) state.curGF.alpha = value;
		return value;
	}
}
