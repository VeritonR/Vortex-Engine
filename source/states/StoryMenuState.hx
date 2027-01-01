package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import flixel.group.FlxGroup;
import flixel.graphics.FlxGraphic;

import objects.MenuItem;
import objects.MenuCharacter;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import backend.StageData;

class StoryMenuState extends MusicBeatState
{
	public static var weekCompleted:Map<String, Bool> = new Map<String, Bool>();

	var scoreText:FlxText;

	private static var lastDifficultyName:String = '';
	var curDifficulty:Int = 1;

	var txtWeekTitle:FlxText;
	var bgSprite:FlxSprite;

	private static var curWeek:Int = 0;

	var txtTracklist:FlxText;

	var grpWeekText:FlxTypedGroup<MenuItem>;
	var grpWeekCharacters:FlxTypedGroup<MenuCharacter>;

	var grpLocks:FlxTypedGroup<FlxSprite>;

	var difficultySelectors:FlxGroup;
	var sprDifficulty:FlxSprite;
	var leftArrow:FlxSprite;
	var rightArrow:FlxSprite;

	var loadedWeeks:Array<WeekData> = [];

	// ------------------------------------------------------------------------------------------
	// Weeks made out of V-Slice levels: shown like V-Slice shows them, asking the level (its script if the mod has one) for its title,
	// title graphic, songs' names, background and characters ("props"), and if it's unlocked or shown at all
	// ------------------------------------------------------------------------------------------

	var bgYellow:FlxSprite;
	var vsliceProps:FlxTypedGroup<funkin.ui.story.LevelProp>;
	var levelScripts:Map<String, funkin.ui.story.Level.LevelScript> = [];

	// The level of a week, null for the weeks that aren't V-Slice's
	function levelScriptOf(week:WeekData):funkin.ui.story.Level.LevelScript
	{
		if(week == null) return null;
		var levelId:String = week.vsliceLevelId;
		var levelData:Dynamic = week.vsliceLevel;
		if(levelId == null)
		{
			// (the base game's own weeks, with the look of V-Slice's levels: see useVSliceLook())
			levelData = vsliceLook ? nativeLevelData(week) : null;
			if(levelData == null) return null;
			levelId = week.fileName;
		}
		if(!levelScripts.exists(week.fileName))
		{
			var lastMod:String = Mods.currentModDirectory;
			WeekData.setDirectoryFromWeek(week);
			levelScripts.set(week.fileName, new funkin.ui.story.Level.LevelScript(levelId, levelData));
			Mods.currentModDirectory = lastMod;
		}
		return levelScripts.get(week.fileName);
	}

	/**
	 * V-Slice mods' levels that have the id of one of the base game's weeks take its place, like on V-Slice, where a mod's
	 * "data/levels/tutorial.json" is the tutorial's level from then on: Story Mode shows the mod's where the base game's was, and not
	 * the base game's (which stays on Freeplay). Both were there with the same id, and the mod's scripts, which know the weeks by it,
	 * gave the base game's week the look of their own. By the base game's week's file name, the mod's week that's in its place.
	 */
	var replacedWeeks:Map<String, WeekData> = [];
	var replacingWeeks:Array<WeekData> = [];

	function findReplacedWeeks():Void
	{
		replacedWeeks = [];
		replacingWeeks = [];
		#if MODS_ALLOWED
		var baseWeeks:Map<String, WeekData> = [];
		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if(week != null && isBaseGameWeek(week) && !baseWeeks.exists(levelIdOf(week))) baseWeeks.set(levelIdOf(week), week);
		}
		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if(week == null || week.vsliceLevelId == null || isBaseGameWeek(week) || week.hideStoryMode) continue;
			var base:WeekData = baseWeeks.get(week.vsliceLevelId);
			if(base == null || replacedWeeks.exists(base.fileName)) continue;
			replacedWeeks.set(base.fileName, week);
			replacingWeeks.push(week);
		}
		#end
	}

	// (the engine's own weeks, and the levels of V-Slice's base game that come with it)
	static function isBaseGameWeek(week:WeekData):Bool
		return week.folder == null || week.folder.length < 1 #if MODS_ALLOWED || week.folder == backend.PolymodCompat.BASE_MOD #end;

	/**
	 * If the base game's weeks look like V-Slice's levels (the color of the level behind its characters, `LevelProp`s): V-Slice
	 * scripts that change Story Mode work on that look (they give the player another character, the background another color), and
	 * on the Psych one the weeks' pictures covered the color and the characters weren't props they could change. On from the first
	 * time a script asks for the level, its props or its background; the engine's look until then.
	 */
	var vsliceLook:Bool = false;

	function useVSliceLook():Void
	{
		#if MODS_ALLOWED
		if(vsliceLook || loadedWeeks == null || loadedWeeks.length < 1) return;
		vsliceLook = true;
		var level = levelScriptOf(loadedWeeks[curWeek]);
		if(level == null) return;
		showLevelBackground(level);
		updateText();
		#end
	}

	/**
	 * If a mod changes the characters of the base game's weeks: their level's file ("_append", "_merge") or the pictures V-Slice
	 * has them on, which aren't the ones of the Psych look.
	 */
	function hasReskinnedLevels():Bool
	{
		#if MODS_ALLOWED
		if(ClientPrefs.data.menusFrom == Mods.NO_MOD) return false;
		for (week in loadedWeeks)
		{
			if(week.folder != null && week.folder.length > 0) continue;
			if(backend.PolymodMerge.has('data/levels/${week.fileName}.json')) return true;
			var data:Dynamic = nativeLevelData(week);
			var props:Array<Dynamic> = (data != null && Std.isOfType(data.props, Array)) ? data.props : [];
			for (prop in props)
			{
				if(prop == null || prop.assetPath == null) continue;
				var image:String = 'images/' + prop.assetPath;
				if(backend.PolymodCompat.findInReskins('$image.png') != null || backend.PolymodCompat.findInReskins('$image/Animation.json') != null) return true;
			}
		}
		#end
		return false;
	}

	// V-Slice's level of one of the base game's weeks (the engine's own, not a mod's week of the same name), null if it has none.
	// The base game's file itself, with what mods add to it ("_merge"): a mod's level of the same id is a week of its own here
	function nativeLevelData(week:WeekData):Dynamic
	{
		#if MODS_ALLOWED
		if(week.folder != null && week.folder.length > 0) return null;
		var path:String = Paths.mods(backend.PolymodCompat.BASE_MOD + '/registry/levels/${week.fileName}.json');
		if(!FileSystem.exists(path)) return null;
		try
		{
			var raw:String = File.getContent(path);
			if(raw.length > 0 && raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
			return haxe.Json.parse(backend.PolymodMerge.apply('data/levels/${week.fileName}.json', raw));
		}
		catch(e:Dynamic) {}
		#end
		return null;
	}

	// The background of a V-Slice level: its color on the usual yellow rectangle, or its image
	function showLevelBackground(level:funkin.ui.story.Level.LevelScript):Void
	{
		var color:FlxColor = 0xFFF9CF51;
		if(level != null && level.call('isBackgroundSimple') != false)
		{
			var given:Dynamic = level.call('getBackgroundColor');
			if(given != null) color = given;
			bgSprite.visible = false; //(the color is the background: a Psych week's picture covered it)
		}
		else if(level != null)
		{
			var image:FlxSprite = level.call('buildBackground');
			if(image != null && image.graphic != null)
			{
				bgSprite.loadGraphic(image.graphic);
				bgSprite.visible = true;
			}
		}
		FlxTween.cancelTweensOf(bgYellow);
		if(level != null) FlxTween.color(bgYellow, 0.9, bgYellow.color, color, {ease: FlxEase.quartOut});
		else bgYellow.color = color;
	}

	// The characters of a V-Slice level, in place of the Psych week's
	function showLevelProps(level:funkin.ui.story.Level.LevelScript):Void
	{
		grpWeekCharacters.visible = (level == null);
		vsliceProps.visible = (level != null);
		if(level == null) return;

		var props:Array<funkin.ui.story.LevelProp> = level.call('buildProps', [vsliceProps.members.copy()]);
		if(props == null) return;
		for (index => prop in props)
		{
			if(index < vsliceProps.members.length)
			{
				if(vsliceProps.members[index] != prop) vsliceProps.members[index] = prop;
			}
			else vsliceProps.add(prop);
		}
	}

	override function beatHit()
	{
		super.beatHit();
		if(vsliceProps == null || !vsliceProps.visible) return;
		for (prop in vsliceProps.members)
		{
			if(prop == null || !prop.visible || prop.danceEvery <= 0) continue;
			if(curBeat % Std.int(Math.max(1, Math.round(prop.danceEvery))) == 0)
			{
				if(prop.animation.curAnim != null) prop.animation.curAnim.paused = false;
				prop.dance(true);
			}
		}
	}

	override function create()
	{
		backend.MenuSides.black = true;
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		persistentUpdate = persistentDraw = true;
		PlayState.isStoryMode = true;
		WeekData.reloadWeekFiles(true);

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence(Language.getPhrase('discord_story_menu', 'Choosing a Week'), null, 'menu');
		#end

		if(WeekData.weeksList.length < 1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO WEEKS ADDED FOR STORY MODE\n\nPress ACCEPT to go to the Week Editor Menu.\nPress BACK to return to Main Menu.",
				function() MusicBeatState.switchState(new states.editors.WeekEditorState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		if(curWeek >= WeekData.weeksList.length) curWeek = 0;

		#if HSCRIPT_ALLOWED
		// The scripts of V-Slice mods, before the weeks are made: their levels' scripts give the weeks their titles and characters
		// (they're told the menu is open on its first update, like on the other menus)
		backend.VSliceScripts.startMenu(this, true, true);
		takeMenuScripts();
		#end

		scoreText = new FlxText(10, 10, 0, Language.getPhrase('week_score', 'WEEK SCORE: {1}', [lerpScore]), 36);
		scoreText.setFormat(Paths.font("vcr.ttf"), 32);

		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;

		var ui_tex = Paths.getSparrowAtlas('campaign_menu_UI_assets');
		bgYellow = new FlxSprite(0, 56).makeGraphic(FlxG.width, 386, FlxColor.WHITE);
		bgYellow.color = 0xFFF9CF51; //(white tinted, so a V-Slice level can give it its color)
		bgSprite = new FlxSprite(0, 56);

		grpWeekText = new FlxTypedGroup<MenuItem>();
		add(grpWeekText);

		var blackBarThingie:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 56, FlxColor.BLACK);
		add(blackBarThingie);

		grpWeekCharacters = new FlxTypedGroup<MenuCharacter>();

		grpLocks = new FlxTypedGroup<FlxSprite>();
		add(grpLocks);

		findReplacedWeeks();
		for (i in 0...WeekData.weeksList.length)
		{
			var weekFile:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			// (a mod's level that takes the place of one of the base game's weeks goes where that one was, see findReplacedWeeks())
			if(weekFile != null && replacedWeeks.exists(weekFile.fileName)) weekFile = replacedWeeks.get(weekFile.fileName);
			else if(weekFile != null && replacingWeeks.contains(weekFile)) continue;
			var isLocked:Bool = weekIsLocked(weekFile.fileName);
			var level = levelScriptOf(weekFile);
			if(level != null && level.call('isVisible') == false) continue; //(a V-Slice level that isn't shown)
			if(!isLocked || !weekFile.hiddenUntilUnlocked) loadedWeeks.push(weekFile);
		}
	 	// levelList = [for (week in loadedWeeks) week.fileName];
		levelList = [for (week in loadedWeeks) levelIdOf(week)];
		// (a week a script asked to open on, V-Slice's `rememberedLevelId`)
		if(rememberedLevelId != null)
			for (num => week in loadedWeeks)
				if(week.fileName == rememberedLevelId || levelIdOf(week) == rememberedLevelId) curWeek = num;
		this.ui_tex = ui_tex;
		buildLevelTitles();

		WeekData.setDirectoryFromWeek(loadedWeeks[0]);
		var charArray:Array<String> = loadedWeeks[0].weekCharacters;
		for (char in 0...3)
		{
			var weekCharacterThing:MenuCharacter = new MenuCharacter((FlxG.width * 0.25) * (1 + char) - 150, charArray[char]);
			weekCharacterThing.y += 70;
			grpWeekCharacters.add(weekCharacterThing);
		}

		// (the weeks' look is V-Slice's when a mod changes it: the characters it has are V-Slice's, see useVSliceLook())
		if(hasReskinnedLevels()) vsliceLook = true;

		difficultySelectors = new FlxGroup();
		add(difficultySelectors);

		leftArrow = new FlxSprite(850, grpWeekText.members[0].y + 10);
		leftArrow.antialiasing = ClientPrefs.data.antialiasing;
		leftArrow.frames = ui_tex;
		leftArrow.animation.addByPrefix('idle', "arrow left");
		leftArrow.animation.addByPrefix('press', "arrow push left");
		leftArrow.animation.play('idle');
		difficultySelectors.add(leftArrow);

		Difficulty.resetList();
		if(lastDifficultyName == '')
		{
			lastDifficultyName = Difficulty.getDefault();
		}
		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));
		
		sprDifficulty = new FlxSprite(0, leftArrow.y);
		sprDifficulty.antialiasing = ClientPrefs.data.antialiasing;
		difficultySelectors.add(sprDifficulty);

		rightArrow = new FlxSprite(leftArrow.x + 376, leftArrow.y);
		rightArrow.antialiasing = ClientPrefs.data.antialiasing;
		rightArrow.frames = ui_tex;
		rightArrow.animation.addByPrefix('idle', 'arrow right');
		rightArrow.animation.addByPrefix('press', "arrow push right", 24, false);
		rightArrow.animation.play('idle');
		difficultySelectors.add(rightArrow);

		add(bgYellow);
		add(bgSprite);
		add(grpWeekCharacters);
		vsliceProps = new FlxTypedGroup<funkin.ui.story.LevelProp>();
		vsliceProps.visible = false;
		add(vsliceProps);

		var tracksSprite:FlxSprite = new FlxSprite(FlxG.width * 0.07 + 100, bgSprite.y + 425).loadGraphic(Paths.image('Menu_Tracks'));
		tracksSprite.antialiasing = ClientPrefs.data.antialiasing;
		tracksSprite.x -= tracksSprite.width/2;
		add(tracksSprite);

		txtTracklist = new FlxText(FlxG.width * 0.05, tracksSprite.y + 60, 0, "", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = Paths.font("vcr.ttf");
		txtTracklist.color = 0xFFe55777;
		add(txtTracklist);
		add(scoreText);
		add(txtWeekTitle);

		changeWeek();
		changeDifficulty();

		super.create();
	}

	override function closeSubState() {
		persistentUpdate = true;
		// (not once a week was picked: the song is being loaded, and the list of weeks may be another one by then)
		if(!selectedLevel) changeWeek();
		super.closeSubState();
	}

	override function update(elapsed:Float)
	{
		// (the beat of the menu's music, which V-Slice levels' characters dance to)
		if(FlxG.sound.music != null && FlxG.sound.music.playing) Conductor.songPosition = FlxG.sound.music.time;
		if(WeekData.weeksList.length < 1)
		{
			if (controls.BACK && !movedBack && !selectedWeek)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				movedBack = true;
				MusicBeatState.switchState(new MainMenuState());
			}
			super.update(elapsed);
			return;
		}

		// scoreText.setFormat(Paths.font("vcr.ttf"), 32);
		if(intendedScore != lerpScore)
		{
			lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 30)));
			if(Math.abs(intendedScore - lerpScore) < 10) lerpScore = intendedScore;
	
			scoreText.text = Language.getPhrase('week_score', 'WEEK SCORE: {1}', [lerpScore]);
		}

		// FlxG.watch.addQuick('font', scoreText.font);

		if (!movedBack && !selectedWeek && !exitingMenu)
		{
			var changeDiff = false;
			if (controls.UI_UP_P)
			{
				changeWeek(-1);
				FlxG.sound.play(Paths.sound('scrollMenu'));
				changeDiff = true;
			}

			if (controls.UI_DOWN_P)
			{
				changeWeek(1);
				FlxG.sound.play(Paths.sound('scrollMenu'));
				changeDiff = true;
			}

			if(FlxG.mouse.wheel != 0)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				changeWeek(-FlxG.mouse.wheel);
				changeDifficulty();
			}

			if (controls.UI_RIGHT)
				rightArrow.animation.play('press')
			else
				rightArrow.animation.play('idle');

			if (controls.UI_LEFT)
				leftArrow.animation.play('press');
			else
				leftArrow.animation.play('idle');

			if (controls.UI_RIGHT_P)
				changeDifficulty(1);
			else if (controls.UI_LEFT_P)
				changeDifficulty(-1);
			else if (changeDiff)
				changeDifficulty();

			if(FlxG.keys.justPressed.CONTROL)
			{
				persistentUpdate = false;
				openSubState(new GameplayChangersSubstate());
			}
			else if(controls.RESET)
			{
				persistentUpdate = false;
				openSubState(new ResetScoreSubState('', curDifficulty, '', curWeek));
				//FlxG.sound.play(Paths.sound('scrollMenu'));
			}
			else if (controls.ACCEPT)
				selectLevel();
		}

		if (controls.BACK && !movedBack && !selectedWeek && !exitingMenu)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			movedBack = true;
			MusicBeatState.switchState(new MainMenuState());
		}

		super.update(elapsed);
		
		var offY:Float = grpWeekText.members[curWeek].targetY;
		for (num => item in grpWeekText.members)
			item.y = FlxMath.lerp(item.targetY - offY + 480, item.y, Math.exp(-elapsed * 10.2));

		for (num => lock in grpLocks.members)
			lock.y = grpWeekText.members[lock.ID].y + grpWeekText.members[lock.ID].height/2 - lock.height/2;
	}

	var ui_tex:flixel.graphics.frames.FlxAtlasFrames;

	/**
	 * V-Slice's: the weeks shown, by their names, in their order. Scripts made for V-Slice reorder it (QT Rewired puts its collab
	 * week after its own), then call `updateData()`, `buildLevelTitles()` and `changeLevel()`.
	 */
	public var levelList:Array<String> = [];

	/**
	 * V-Slice's names for what's selected: the week's id ("week1") and the difficulty's ("hard").
	 */
	public var currentLevelId(get, set):String;
	function get_currentLevelId():String
		return (loadedWeeks != null && curWeek >= 0 && curWeek < loadedWeeks.length) ? levelIdOf(loadedWeeks[curWeek]) : null;

	function set_currentLevelId(value:String):String
	{
		updateData();

		for (index => week in loadedWeeks)
		{
			if(levelIdOf(week) == value || week.fileName == value)
			{
				curWeek = index;
				break;
			}
		}

		return get_currentLevelId();
	}

	// (a V-Slice level's own id, "fool", which is what its scripts know it by; the week's name for the others)
	static function levelIdOf(week:WeekData):String
		return (week.vsliceLevelId != null) ? week.vsliceLevelId : week.fileName;

	public var currentDifficultyId(get, set):String;
	function get_currentDifficultyId():String return Paths.formatToSongPath(Difficulty.getString(curDifficulty, false));
	function set_currentDifficultyId(value:String):String
	{
		for (num => name in Difficulty.list)
		{
			if(Paths.formatToSongPath(name) != Paths.formatToSongPath(value)) continue;
			if(sprDifficulty != null) changeDifficulty(num - curDifficulty);
			else curDifficulty = num;
			break;
		}
		return value;
	}

	/**
	 * The characters shown over the week (V-Slice's "props" of the level).
	 */
	public var levelProps(get, never):Dynamic;
	function get_levelProps():Dynamic
	{
		useVSliceLook();
		return (vsliceProps != null && vsliceProps.visible) ? vsliceProps : grpWeekCharacters;
	}

	// V-Slice Story Menu compatibility properties.
	@:keep public var leftDifficultyArrow(get, never):FlxSprite;
	@:keep function get_leftDifficultyArrow():FlxSprite return leftArrow;
	@:keep public var rightDifficultyArrow(get, never):FlxSprite;
	@:keep function get_rightDifficultyArrow():FlxSprite return rightArrow;
	@:keep public var highScore(get, set):Int;
	@:keep function get_highScore():Int return intendedScore;
	@:keep function set_highScore(value:Int):Int return intendedScore = value;
	@:keep public var levelTitles(get, never):FlxTypedGroup<MenuItem>;
	@:keep function get_levelTitles():FlxTypedGroup<MenuItem> return grpWeekText;

	@:keep public function updateProps():Void
	{
		if(curWeek >= 0 && curWeek < loadedWeeks.length) showLevelProps(levelScriptOf(loadedWeeks[curWeek]));
	}

	@:keep public function repositionTitles():Void
	{
		var titles = grpWeekText.members;
		if(curWeek < 0 || curWeek >= titles.length) return;
		// update() already anchors the selected title at y=480.
		titles[curWeek].targetY = 0;
		var i = curWeek;
		while(i > 0)
		{
			i--;
			titles[i].targetY = titles[i + 1].targetY - Math.max(titles[i].height + 20, 125);
		}
		for(i in (curWeek + 1)...titles.length)
			titles[i].targetY = titles[i - 1].targetY + titles[i - 1].height + 20;
		for(title in titles) title.screenCenter(X);
	}

	public var currentLevel(get, never):funkin.ui.story.Level;

	function get_currentLevel():funkin.ui.story.Level
	{
		useVSliceLook();
		if(curWeek < 0 || curWeek >= loadedWeeks.length)
			return null;

		var level = levelScriptOf(loadedWeeks[curWeek]);

		if(level != null)
			return level.level;

		return funkin.data.story.level.LevelRegistry.instance
			.fetchEntry(currentLevelId);
	}

	public var levelBackground(get, never):FlxSprite;

	function get_levelBackground():FlxSprite
	{
		useVSliceLook();
		return bgYellow;
	}

	public var levelTitleText(get, never):FlxText;

	function get_levelTitleText():FlxText
		return txtWeekTitle;

	public var currentLevelTitle(get, never):MenuItem;

	function get_currentLevelTitle():MenuItem
	{
		if(grpWeekText == null)
			return null;

		if(curWeek < 0 || curWeek >= grpWeekText.members.length)
			return null;

		return grpWeekText.members[curWeek];
	}

	public var difficultySprite(get, never):FlxSprite;

	function get_difficultySprite():FlxSprite
		return sprDifficulty;

	/**
	 * The week the menu was last on, by its id: the menu opens on it (set before it opens to pick another).
	 */
	public static var rememberedLevelId:String = null;

	/**
	 * The difficulty the menu was last on, by its id ("hard"), never null: V-Slice menus made by mods read it every frame. Setting it
	 * before the menu opens picks another.
	 */
	public static var rememberedDifficulty(get, set):String;
	static function get_rememberedDifficulty():String
		return Paths.formatToSongPath((lastDifficultyName != '') ? lastDifficultyName : Difficulty.getDefault());
	static function set_rememberedDifficulty(value:String):String
	{
		if(value == null || value.length < 1) return get_rememberedDifficulty();

		lastDifficultyName = value;
		for (name in Difficulty.list.concat(Difficulty.defaultList))
			if(Paths.formatToSongPath(name) == Paths.formatToSongPath(value))
			{
				lastDifficultyName = name; //(as the weeks have it)
				break;
			}
		return get_rememberedDifficulty();
	}

	/**
	 * The weeks in the order `levelList` has them (the ones it doesn't name are left out).
	 */
	 public function updateData():Void
	{
		var byName:Map<String, WeekData> = [];

		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if(week == null) continue;
			// (by its id, a level that took a base game week's place is that week: "tutorial" is the mod's, see findReplacedWeeks())
			if(replacedWeeks.exists(week.fileName)) week = replacedWeeks.get(week.fileName);

			byName.set(week.fileName, week);

			var id:String = levelIdOf(week);
			if(!byName.exists(id))
				byName.set(id, week);
		}

		var current:WeekData =
			(curWeek >= 0 && curWeek < loadedWeeks.length)
			? loadedWeeks[curWeek]
			: null;

		var updated:Array<WeekData> = [];

		for (name in levelList)
		{
			var week:WeekData = byName.get(name);

			if(week != null && !updated.contains(week))
				updated.push(week);
		}

		// Keep a valid selection if a script provides
		// an empty list or unknown level IDs.
		if(updated.length == 0)
		{
			levelList = [for (week in loadedWeeks) levelIdOf(week)];
			return;
		}

		loadedWeeks = updated;

		var index:Int = loadedWeeks.indexOf(current);
		curWeek = index >= 0 ? index : 0;
	}

	//public function updateData():Void
	//{
	//	var byName:Map<String, WeekData> = [for (week in loadedWeeks) week.fileName => week];
	//	for (name in WeekData.weeksList)
	//		if(!byName.exists(name) && WeekData.weeksLoaded.exists(name)) byName.set(name, WeekData.weeksLoaded.get(name));
	//	var current:WeekData = (curWeek >= 0 && curWeek < loadedWeeks.length) ? loadedWeeks[curWeek] : null;
	//	loadedWeeks = [for (name in levelList) if(byName.exists(name)) byName.get(name)];
	//	if(loadedWeeks.length == 0) loadedWeeks = [for (week in byName) week];
	//	curWeek = (current != null && loadedWeeks.indexOf(current) > -1) ? loadedWeeks.indexOf(current) : 0;
	//}

	/**
	 * Makes the weeks' titles (and the locks of the locked ones) again, in the order of the weeks.
	 */
	public function buildLevelTitles():Void
	{
		updateData();
		
		for (item in grpWeekText.members.copy()) item.destroy();
		grpWeekText.clear();
		for (lock in grpLocks.members.copy()) lock.destroy();
		grpLocks.clear();

		var itemTargetY:Float = 0;
		for (num => weekFile in loadedWeeks)
		{
			WeekData.setDirectoryFromWeek(weekFile);
			var level = levelScriptOf(weekFile);
		var title:FlxSprite = null;

		if(level != null)
			title = level.call('buildTitleGraphic');

		var hasVSliceTitle:Bool =
			title != null && title.graphic != null;

			var weekThing:MenuItem = new MenuItem(
				0,
				bgSprite.y + 396,
				weekFile.fileName,
				!hasVSliceTitle
			);

		if(hasVSliceTitle)
			weekThing.loadGraphic(title.graphic);

			weekThing.level = level != null ? level.level : new funkin.ui.story.Level(levelIdOf(weekFile));
			weekThing.y += ((weekThing.height + 20) * num);
			weekThing.ID = num;
			weekThing.targetY = itemTargetY;
			itemTargetY += Math.max(weekThing.height, 110) + 10;
			grpWeekText.add(weekThing);
			weekThing.screenCenter(X);

			if (weekIsLocked(weekFile.fileName))
			{
				var lock:FlxSprite = new FlxSprite(weekThing.width + 10 + weekThing.x);
				lock.antialiasing = ClientPrefs.data.antialiasing;
				lock.frames = ui_tex;
				lock.animation.addByPrefix('lock', 'lock');
				lock.animation.play('lock');
				// (its week's place on the list: hidden weeks before it aren't on it, which put the lock by another week)
				lock.ID = num;
				grpLocks.add(lock);
			}
		}
		Mods.loadTopMod();
	}

	/**
	 * V-Slice's name for going to another week.
	 */
	public function changeLevel(change:Int = 0):Void
	{
		if(loadedWeeks.length > 0) changeWeek(change);
	}

	var movedBack:Bool = false;
	var selectedWeek:Bool = false;
	var stopspamming:Bool = false;

	/**
	 * V-Slice's: while it's on, the menu doesn't take any key (a script that moves through the weeks itself turns it on, and so does
	 * leaving the menu).
	 */
	public var exitingMenu:Bool = false;

	/**
	 * V-Slice's: a week was picked (a script that starts its own week sets it, and the menu stops taking keys).
	 */
	public var selectedLevel(get, set):Bool;
	function get_selectedLevel():Bool return selectedWeek || stopspamming;
	function set_selectedLevel(value:Bool):Bool
	{
		selectedWeek = value;
		if(!value) stopspamming = false;
		return value;
	}

	/**
	 * V-Slice's: starts the selected week. Scripts put a function of their own in its place (to start another version of it), and
	 * the menu calls whatever is there when ENTER is pressed.
	 */
	public dynamic function selectLevel():Void
		selectWeek();

	function selectWeek()
	{
		if (!weekIsLocked(loadedWeeks[curWeek].fileName))
		{
			if (loadedWeeks[curWeek].fileName == 'week8') 
			{
				selectedWeek = true;
				FlxG.sound.music.stop();

				#if VIDEOS_ALLOWED
				var filepath:String = Paths.video('week8_trailer');
				
				var blackScreen:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
				add(blackScreen);
				
				var video = new hxvlc.flixel.FlxVideoSprite();
				video.antialiasing = ClientPrefs.data.antialiasing;
				add(video); 
				
				video.bitmap.onVideoFormatSetup.add(function()
				{
					if(video.bitmap == null || video.bitmap.bitmapData == null) return; //(the screen was left meanwhile)
					video.setGraphicSize(FlxG.width, FlxG.height);
					video.updateHitbox();
					video.screenCenter();
				});
				
				video.bitmap.onEndReached.add(function()
				{
					video.destroy();
					MusicBeatState.switchState(new states.StoryMenuState());
				});
				
				video.load(filepath);
				video.play();
				#else
				MusicBeatState.switchState(new states.StoryMenuState());
				#end
				
				return;
			}

			// We can't use Dynamic Array .copy() because that crashes HTML5, here's a workaround.
			var songArray:Array<String> = [];
			var leWeek:Array<Dynamic> = loadedWeeks[curWeek].songs;
			for (i in 0...leWeek.length) {
				songArray.push(leWeek[i][0]);
			}

			// Nevermind that's stupid lmao
			try
			{
				PlayState.storyPlaylist = songArray;
				funkin.play.PlayStatePlaylist.forgetGiven();
				// (the title of the week as it's shown now, which is what the results show: a V-Slice level's script can change it)
				PlayState.campaignTitle = txtWeekTitle.text;
				PlayState.isStoryMode = true;
				selectedWeek = true;
	
				var diffic = Difficulty.getFilePath(curDifficulty);
				if(diffic == null) diffic = '';
	
				PlayState.storyDifficulty = curDifficulty;
	
				#if MODS_ALLOWED backend.PolymodCompat.playlistVariation = null; #end //(picked on the menu)
				Song.loadFromJson(PlayState.storyPlaylist[0].toLowerCase() + diffic, PlayState.storyPlaylist[0].toLowerCase());
				PlayState.campaignScore = 0;
				PlayState.campaignMisses = 0;
				PlayState.resetCampaignTallies();
			}
			catch(e:Dynamic)
			{
				trace('ERROR! $e');
				return;
			}
			
			if (stopspamming == false)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));

				grpWeekText.members[curWeek].isFlashing = true;
				for (char in grpWeekCharacters.members)
				{
					if (char.character != '' && char.hasConfirmAnimation)
					{
						char.animation.play('confirm');
					}
				}
				if(vsliceProps.visible)
					for (prop in vsliceProps.members)
						if(prop != null && prop.visible) prop.playConfirm();
				stopspamming = true;
			}

			var directory = StageData.forceNextDirectory;
			LoadingState.loadNextDirectory();
			StageData.forceNextDirectory = directory;

			@:privateAccess
			if(PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
			{
				trace('CHANGED MOD DIRECTORY, RELOADING STUFF');
				Paths.freeGraphicsFromMemory();
			}
			// Starting the loader suspends menu scripts. Give V-Slice modules the
			// confirm frame to replace the default launch timer with their own mix.
			if(levelScriptOf(loadedWeeks[curWeek]) != null)
				new FlxTimer().start(0, _ -> LoadingState.prepareToSong());
			else LoadingState.prepareToSong();
			new FlxTimer().start(1, function(tmr:FlxTimer)
			{
				#if !SHOW_LOADING_SCREEN FlxG.sound.music.stop(); #end
				LoadingState.loadAndSwitchState(new PlayState(), true);
				FreeplayState.destroyFreeplayVocals();
			});
			
			#if (MODS_ALLOWED && DISCORD_ALLOWED)
			DiscordClient.loadModRPC();
			#end
		}
		else FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function changeDifficulty(change:Int = 0):Void
	{
		curDifficulty += change;

		if (curDifficulty < 0)
			curDifficulty = Difficulty.list.length-1;
		if (curDifficulty >= Difficulty.list.length)
			curDifficulty = 0;

		WeekData.setDirectoryFromWeek(loadedWeeks[curWeek]);

		var diff:String = Difficulty.getString(curDifficulty, false);
		var newImage:FlxGraphic = Paths.image('menudifficulties/' + Paths.formatToSongPath(diff));
		//trace(Mods.currentModDirectory + ', menudifficulties/' + Paths.formatToSongPath(diff));

		if(sprDifficulty.graphic != newImage)
		{
			sprDifficulty.loadGraphic(newImage);
			sprDifficulty.x = leftArrow.x + 60;
			sprDifficulty.x += (308 - sprDifficulty.width) / 3;
			sprDifficulty.alpha = 0;
			sprDifficulty.y = leftArrow.y - sprDifficulty.height + 50;

			FlxTween.cancelTweensOf(sprDifficulty);
			FlxTween.tween(sprDifficulty, {y: sprDifficulty.y + 30, alpha: 1}, 0.07);
		}
		lastDifficultyName = diff;

		#if !switch
		intendedScore = Highscore.getWeekScore(loadedWeeks[curWeek].fileName, curDifficulty);
		#end
		if(levelScriptOf(loadedWeeks[curWeek]) != null && txtTracklist != null) updateText(); //(a V-Slice level names its songs by the difficulty)
	}

	var lerpScore:Int = 49324858;
	var intendedScore:Int = 0;

	function changeWeek(change:Int = 0):Void
	{
		curWeek += change;

		if (curWeek >= loadedWeeks.length)
			curWeek = 0;
		if (curWeek < 0)
			curWeek = loadedWeeks.length - 1;

		var leWeek:WeekData = loadedWeeks[curWeek];
		rememberedLevelId = levelIdOf(leWeek);
		WeekData.setDirectoryFromWeek(leWeek);

		var leName:String = Language.getPhrase('storyname_${leWeek.fileName}', leWeek.storyName);
		#if DISCORD_ALLOWED
		var weekTitle:String = (leWeek.weekName != null && leWeek.weekName.length > 0) ? leWeek.weekName : leName;
		var weekMod:String = DiscordClient.modName(leWeek.folder);
		DiscordClient.changePresenceSoon(Language.getPhrase('discord_story_menu', 'Choosing a Week'), (weekMod != null) ? weekTitle + ' · ' + weekMod : weekTitle, 'menu');
		#end
		txtWeekTitle.text = leName.toUpperCase();
		var level = levelScriptOf(leWeek);
		if(level != null)
		{
			var title:Dynamic = level.call('getTitle');
			if(title != null) txtWeekTitle.text = Std.string(title);
		}
		txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);

		var unlocked:Bool = !weekIsLocked(leWeek.fileName);
		for (num => item in grpWeekText.members)
		{
			item.alpha = 0.6;
			if (num - curWeek == 0 && unlocked)
				item.alpha = 1;
		}

		bgSprite.visible = true;
		var assetName:String = leWeek.weekBackground;
		if(assetName == null || assetName.length < 1) {
			bgSprite.visible = false;
		} else {
			var image = Paths.image('menubackgrounds/menu_' + assetName);
			if(image != null) bgSprite.loadGraphic(image);
			else bgSprite.visible = false; //(not there: the last week's would stay)
		}
		showLevelBackground(level);
		// (its place among all the weeks, which is what the song counts by: the week finished, the "week" of scripts. The list here
		// leaves the hidden ones out and can be in another order)
		PlayState.storyWeek = Std.int(Math.max(0, WeekData.weeksList.indexOf(leWeek.fileName)));

		Difficulty.loadFromWeek();
		difficultySelectors.visible = unlocked;

		if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		var newPos:Int = Difficulty.list.indexOf(lastDifficultyName);
		if(newPos < 0) //(one a script asked for, see `rememberedDifficulty`, before this week's were read)
			for (num => name in Difficulty.list)
				if(Paths.formatToSongPath(name) == rememberedDifficulty) newPos = num;
		//trace('Pos of ' + lastDifficultyName + ' is ' + newPos);
		if(newPos > -1)
		{
			curDifficulty = newPos;
		}
		updateText();
	}

	function weekIsLocked(name:String):Bool {
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		if(leWeek == null) return false; //(the weeks were read again: a song is being loaded)
		var level = levelScriptOf(leWeek);
		if(level != null && level.call('isUnlocked') == false) return true;
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!weekCompleted.exists(leWeek.weekBefore) || !weekCompleted.get(leWeek.weekBefore)));
	}

	function updateText()
	{
		var weekArray:Array<String> = loadedWeeks[curWeek].weekCharacters;
		for (i in 0...grpWeekCharacters.length) {
			grpWeekCharacters.members[i].changeCharacter(weekArray[i]);
		}

		var leWeek:WeekData = loadedWeeks[curWeek];
		var stringThing:Array<String> = [];
		for (i in 0...leWeek.songs.length) {
			stringThing.push(leWeek.songs[i][0]);
		}

		// (a V-Slice level's: the names it gives its songs for this difficulty, as they are, and its characters)
		var level = levelScriptOf(leWeek);
		showLevelProps(level);
		var names:Dynamic = (level != null) ? level.call('getSongDisplayNames', [currentDifficultyId]) : null;
		if(Std.isOfType(names, Array)) stringThing = [for (name in (names:Array<Dynamic>)) Std.string(name)];

		txtTracklist.text = '';
		for (i in 0...stringThing.length)
		{
			txtTracklist.text += stringThing[i] + '\n';
		}

		if(level == null) txtTracklist.text = txtTracklist.text.toUpperCase();

		txtTracklist.screenCenter(X);
		txtTracklist.x -= FlxG.width * 0.35;

		#if !switch
		intendedScore = Highscore.getWeekScore(loadedWeeks[curWeek].fileName, curDifficulty);
		#end
	}
}
