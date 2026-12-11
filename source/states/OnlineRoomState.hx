package states;

import backend.NetworkManager;
import backend.OnlineChat;
import backend.ModTransfer;
import backend.OnlineGuard;
import backend.OnlineSkin;
import backend.Highscore;
import backend.Song;
import backend.WeekData;
import objects.Character;
import objects.HealthIcon;
import substates.SkinPickerSubState;
import openfl.display.BlendMode;
import flixel.effects.FlxFlicker;
import flixel.math.FlxRect;
import objects.VideoSprite;

/**
 * Online: the room both players are in once they're connected, on Character Select's stage.
 *
 * Each one picks a song of their own list (the column in the middle), their skin (backend.OnlineSkin: "Default" is the song's own
 * character) and the side they want, in a minute. When the time is up, or both are ready, the host draws one of the two songs (only
 * one picked: that one; none: any song, on any difficulty) and the sides (the one each wants; both the same one: drawn). Then the
 * song's mod and the skins are sent to whoever doesn't have them, and the song starts on both.
 *
 *  - "ROOM_HELLO": in the room (the other one answers with their state)
 *  - "ROOM_STATE|song|mod folder|difficulty|side|skin|skin's folder|ready": what a player has picked ("" song: none), sent as it changes
 *  - "ROOM_TIMER|seconds" (the host): the time to pick started
 *  - "ROOM_SETTINGS|condition" (the host): how the match is won
 *  - "ROOM_DRAW|whose|song|folder|difficulty|host's side|condition" (the host): what was drawn ("host", "join" or "random")
 *  - "ROOM_SONG_READY": the one whose song it is has seen the other has it (or sent it, see ModTransfer)
 *  - then the skins (see OnlineSkin), and "ROOM_SKINS_READY" from the one who joined: the host opens the song ("LOADSONG")
 */
class OnlineRoomState extends MusicBeatState
{
	static inline function t(key:String, english:String, ?values:Array<Dynamic>):String
		return MultiplayerMenuState.t(key, english, values);

	static inline var CHOOSING_TIME:Int = 60;
	static inline var COLUMN_X:Float = 623;
	static inline var COLUMN_WIDTH:Float = 330;
	static inline var LIST_Y:Float = 318;
	static inline var ROW_GAP:Float = 100;
	static inline var SLOT_FLOOR:Float = 650;
	static inline var MOLD_HEIGHT:Float = 470; //(the most the default ones take)
	static inline var MOLD_WIDTH:Float = 380;
	static inline var BF_SIZE:Float = 0.85; //(Boyfriend's box is bigger than Daddy Dearest's next to him: a bit smaller)
	static inline var MAX_SKIN_WIDTH:Float = 420; //(a wide skin is made smaller, to stay off the middle)
	static final SLOT_X:Array<Float> = [262, 1020]; //(the left side's, the opponent's, and the right one's)

	/** The lights' intro is played once a connection (not again after each match). Set again by the connection menu. */
	public static var introPlayed:Bool = false;
	/** Whether the player was told about the other one's game (another version, or not an official build): once a connection. */
	public static var gameNoticeShown:Bool = false;
	var gameNoticePending:Bool = false;

	// What this player picked, for the next round (the room is made again after each match)
	static var keptSong:String = null; //("name|mod folder")
	static var keptDifficulty:String = null;
	static var keptSide:String = null;

	// ---- the songs (each one's week and mod folder, to find the same one on the other computer) ----
	var songList:Array<String> = [];
	var songWeeks:Array<String> = [];
	var songFolders:Array<String> = [];
	var songIcons:Array<String> = [];
	var cursor:Int = 0;
	var cursorDifficulty:Int = 0;
	var rows:Array<{text:Alphabet, icon:HealthIcon}> = [];
	var listOffset:Float = 0;

	// ---- this player ----
	var mySong:Int = -1;
	var myDifficulty:String = null;
	var mySide:String = 'bf';
	var mySkin:SkinChoice = null;
	var myReady:Bool = false;
	var lastState:String = null;

	// ---- the other player ----
	var theirHere:Bool = false;
	var theirSong:String = null;
	var theirFolder:String = '';
	var theirDifficulty:String = '';
	var theirSide:String = 'dad';
	var theirSkin:SkinChoice = null;
	var theirReady:Bool = false;

	var winCondition:String = 'score';

	// intro, choosing, draw, preparing, loading
	var phase:String = 'intro';
	var timeLeft:Float = CHOOSING_TIME;
	var timerRunning:Bool = false;

	// ---- getting the match ready ----
	var drawn:{whose:String, song:String, folder:String, difficulty:String, hostRole:String, condition:String} = null;
	var songSender:Bool = false;
	// (the one whose song it is: "checking" if the other has it, "offered", "syncOffered", "sending"; null when nothing's going on)
	var transferStage:String = null;
	var transferTime:Float = 0;
	var transferFolder:String = null;
	var hostManifest:Array<String> = null;
	var syncFiles:{send:Array<String>, remove:Array<String>} = null;
	var comparingFiles:Bool = false;
	var pendingOffer:{folder:String, bytes:Float, files:Int, ?changed:Array<String>, ?removed:Array<String>} = null;
	var skinsStarted:Bool = false;
	var skinTime:Float = 0;
	var mySkinFiles:Array<String> = null;
	var mySkinDone:Bool = false;
	var theirSkinDone:Bool = false;
	var theirOfferedSkin:SkinChoice = null;
	var theirSkinForMatch:SkinChoice = null;
	var otherSkinsReady:Bool = false;
	// (the song was ready on the other side while this one still showed the draw)
	var songReadyCame:Bool = false;
	var sentSkinsReady:Bool = false;

	// ---- the screen ----
	var slots:Array<{character:Character, light:FlxSprite, key:String}> = [];
	var panels:Array<FlxText> = [];
	var buttons:Array<{bg:FlxSprite, text:FlxText, action:Void->Void}> = [];
	var skinButton:FlxText;
	var sideButton:FlxText;
	var readyButton:FlxText;
	var winButton:FlxText;
	var timerText:FlxText;
	var diffText:FlxText;
	var centerBg:FlxSprite;
	var centerText:FlxText;
	var noticeText:FlxText;
	var noticeTime:Float = 0;
	var transferBg:FlxSprite;
	var transferText:FlxText;
	var prefsBg:FlxSprite;
	var prefsText:FlxText;
	var showingPrefs:Bool = false;
	var dark:FlxSprite;
	var slideIn:Array<FlxSprite> = [];

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();
		persistentUpdate = true; //(the skins' menu is opened over it: the music and the other player go on)

		#if DISCORD_ALLOWED
		DiscordClient.setParty(2, 2);
		DiscordClient.changePresence(Language.getPhrase('discord_online_lobby', 'In the Online Lobby'), null, 'online');
		#end

		// what the player had before the match (see NetworkManager.applyMatchSettings())
		NetworkManager.restoreSettings();

		mySide = (keptSide != null) ? keptSide : (NetworkManager.isHost ? 'bf' : 'dad');
		mySkin = OnlineSkin.saved();
		if (FlxG.save.data.multiplayerWinCondition != null) winCondition = NetworkManager.validCondition(FlxG.save.data.multiplayerWinCondition);

		loadSongs();
		makeStage();
		makeSlots();
		makeList();
		makeTexts();
		makeButtons();

		// the song picked last time, if it's still there
		if (keptSong != null) {
			var parts:Array<String> = keptSong.split('|');
			var index:Int = findSong(parts[0], parts.length > 1 ? parts[1] : null);
			if (index > -1) {
				mySong = index;
				cursor = index;
				myDifficulty = keptDifficulty;
			}
		}
		moveCursor(0, false);
		refreshSlots();
		refreshTexts();

		super.create();

		Conductor.bpmChangeMap = [];
		Conductor.bpm = 90;
		if (introPlayed || (NetworkManager.testLog && !MultiplayerMenuState.testIntro)) introDone(false);
		else playIntro();
	}

	// ==========================================================================================
	// What's on the screen
	// ==========================================================================================

	function makeAtlas(x:Float, y:Float, key:String):FlxAnimate {
		var atlas:FlxAnimate = new FlxAnimate(x, y);
		atlas.antialiasing = ClientPrefs.data.antialiasing;
		try {
			Paths.loadAnimateAtlas(atlas, key);
			atlas.anim.play('');
		} catch (e:Dynamic) {
			trace('Could not load the atlas "$key": $e');
		}
		return atlas;
	}

	function sprite(x:Float, y:Float, key:String):FlxSprite {
		var made:FlxSprite = new FlxSprite(x, y).loadGraphic(Paths.image(key));
		made.antialiasing = ClientPrefs.data.antialiasing;
		return made;
	}

	// Character Select's stage (see CharacterSelectState)
	function makeStage() {
		add(sprite(-153, -140, 'charSelect/charSelectBG'));
		add(makeAtlas(0, 0, 'charSelect/crowd'));
		add(makeAtlas(-2, 1, 'charSelect/charSelectStage'));
		add(sprite(-212, -99, 'charSelect/curtains'));

		var barthing:FlxAnimate = makeAtlas(0, 0, 'charSelect/barThing');
		barthing.blend = BlendMode.MULTIPLY;
		barthing.scale.x = 2.5;
		add(barthing);

		var speakers:FlxAnimate = makeAtlas(-10, 0, 'charSelect/charSelectSpeakers');
		speakers.scale.set(1.05, 1.05);
		add(speakers);
		var fgBlur:FlxSprite = sprite(-125, 170, 'charSelect/foregroundBlur');
		fgBlur.blend = BlendMode.MULTIPLY;
		add(fgBlur);
	}

	// The two characters: the left side's (the opponent) and the right side's (Boyfriend's), each under a light
	function makeSlots() {
		for (i in 0...2) {
			var light:FlxSprite = sprite(SLOT_X[i] - 172, SLOT_FLOOR - 420, 'charSelect/charLight');
			light.blend = BlendMode.ADD;
			add(light);
			slots.push({character: null, light: light, key: null});
		}
	}

	function makeList() {
		// the column the songs go up and down in
		var column:FlxSprite = new FlxSprite(COLUMN_X - COLUMN_WIDTH / 2, 0).makeGraphic(1, 1, FlxColor.BLACK);
		column.setGraphicSize(Std.int(COLUMN_WIDTH), FlxG.height);
		column.updateHitbox();
		column.alpha = 0.55;
		add(column);

		var blur:FlxSprite = new FlxSprite(419, -65);
		blur.frames = Paths.getSparrowAtlas('charSelect/dipshitBlur');
		blur.animation.addByPrefix('idle', 'CHOOSE vertical offset instance 1', 24, true);
		blur.animation.play('idle');
		blur.blend = BlendMode.ADD;
		add(blur);
		var backing:FlxSprite = new FlxSprite(423, -17);
		backing.frames = Paths.getSparrowAtlas('charSelect/dipshitBacking');
		backing.animation.addByPrefix('idle', 'CHOOSE horizontal offset instance 1', 24, true);
		backing.animation.play('idle');
		backing.blend = BlendMode.ADD;
		add(backing);
		var choose:FlxSprite = sprite(426, -13, 'charSelect/chooseDipshit');
		add(choose);
		// (only CHOOSE and the frame's lines: the songs are where YOUR DIPSHIT is, lower down)
		choose.clipRect = FlxRect.get(0, 0, choose.frameWidth, 150);
		backing.clipRect = FlxRect.get(0, 0, backing.frameWidth, 512);
		blur.clipRect = FlxRect.get(0, 0, blur.frameWidth, 512 - 17 + 65);
		for (part in [blur, backing, choose]) {
			part.antialiasing = ClientPrefs.data.antialiasing;
			slideIn.push(part);
		}

		for (i in 0...7) {
			var text:Alphabet = new Alphabet(0, 0, '', true);
			add(text);
			var icon:HealthIcon = new HealthIcon('face');
			icon.active = false;
			add(icon);
			rows.push({text: text, icon: icon});
		}

		diffText = new FlxText(COLUMN_X - COLUMN_WIDTH / 2, LIST_Y + 50, COLUMN_WIDTH, '', 24);
		diffText.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		diffText.borderSize = 2;
		add(diffText);
	}

	function text(x:Float, y:Float, width:Float, size:Int, color:FlxColor, align:FlxTextAlign):FlxText {
		var made:FlxText = new FlxText(x, y, width, '', size);
		made.setFormat(Paths.font('vcr.ttf'), size, color, align, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		made.borderSize = 2;
		add(made);
		return made;
	}

	function makeTexts() {
		// each side's player: who, what they picked, if they're ready
		for (i in 0...2) {
			var bg:FlxSprite = new FlxSprite(i == 0 ? 12 : FlxG.width - 432, 12).makeGraphic(420, 118, 0x99000000);
			add(bg);
			panels.push(text(bg.x + 12, bg.y + 8, bg.width - 24, 20, FlxColor.WHITE, i == 0 ? LEFT : RIGHT));
		}

		centerBg = new FlxSprite(COLUMN_X - COLUMN_WIDTH / 2 - 40, 210).makeGraphic(Std.int(COLUMN_WIDTH + 80), 230, 0xEE140A24);
		centerBg.visible = false;
		add(centerBg);
		centerText = text(centerBg.x + 10, centerBg.y + 20, centerBg.width - 20, 26, FlxColor.WHITE, CENTER);
		centerText.visible = false;

		noticeText = text(0, FlxG.height - 100, FlxG.width, 22, 0xFFFFB347, CENTER);
		noticeText.visible = false;

		transferBg = new FlxSprite().makeGraphic(FlxG.width - 160, 230, 0xE01C0A30);
		transferBg.screenCenter();
		transferBg.visible = false;
		add(transferBg);
		transferText = text(transferBg.x + 20, transferBg.y + 20, transferBg.width - 40, 24, FlxColor.WHITE, CENTER);
		transferText.visible = false;

		prefsBg = new FlxSprite().makeGraphic(560, 330, 0xE01C0A30);
		prefsBg.screenCenter();
		prefsBg.visible = false;
		add(prefsBg);
		prefsText = text(prefsBg.x + 24, prefsBg.y + 20, prefsBg.width - 48, 22, FlxColor.WHITE, LEFT);
		prefsText.visible = false;
	}

	function makeButtons() {
		var bar:FlxSprite = new FlxSprite(0, FlxG.height - 58).makeGraphic(FlxG.width, 58, 0xCC000000);
		add(bar);

		var x:Float = 12;
		function button(action:Void->Void, width:Int):FlxText {
			var bg:FlxSprite = new FlxSprite(x, FlxG.height - 50).makeGraphic(width, 42, 0xFF2A1F45);
			add(bg);
			var label:FlxText = text(x, FlxG.height - 41, width, 18, FlxColor.WHITE, CENTER);
			buttons.push({bg: bg, text: label, action: action});
			x += width + 10;
			return label;
		}
		skinButton = button(openSkins, 230);
		sideButton = button(toggleSide, 260);
		x = FlxG.width - 12 - 210 - (NetworkManager.isHost ? 300 : 0);
		if (NetworkManager.isHost) winButton = button(nextCondition, 290);
		readyButton = button(toggleReady, 210);

		timerText = text(COLUMN_X - 100, FlxG.height - 52, 200, 40, FlxColor.WHITE, CENTER);
	}

	// ==========================================================================================
	// The intro: the stage's lights go on
	// ==========================================================================================

	// V-Slice's Character Select's: the lamps over the stage go on one by one, faster and faster (a video, made for this stage). When
	// it's over a flash, and the room is there
	function playIntro() {
		introPlayed = true;
		phase = 'intro';
		if (FlxG.sound.music != null) FlxG.sound.music.stop();

		dark = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		dark.setGraphicSize(FlxG.width, FlxG.height);
		dark.updateHitbox();
		dark.scrollFactor.set();
		add(dark);

		var over:Bool = false;
		function lightsOn() {
			if (over) return;
			over = true;
			FlxG.camera.flash(FlxColor.WHITE, 1);
			FlxG.sound.play(Paths.sound('CS_Lights'));
			introDone(false);
		}
		#if VIDEOS_ALLOWED
		var path:String = Paths.video('introSelect');
		if (#if sys sys.FileSystem.exists(path) #else true #end) {
			var video:VideoSprite = new VideoSprite(path, false);
			video.finishCallback = lightsOn;
			video.videoSprite.bitmap.onEncounteredError.add(function(_) video.videoSprite.bitmap.onEndReached.dispatch());
			add(video);
			video.play();
			// (a video that doesn't end: the room comes anyway)
			new FlxTimer().start(8, function(_) if (!over && FlxG.state == this) video.videoSprite.bitmap.onEndReached.dispatch());
			return;
		}
		#end
		new FlxTimer().start(0.3, function(_) lightsOn());
	}

	function introDone(slide:Bool) {
		phase = 'choosing';
		if (dark != null) {
			remove(dark, true);
			dark.destroy();
			dark = null;
		}
		for (slot in slots) slot.light.visible = true;
		if (FlxG.sound.music == null || !FlxG.sound.music.playing) {
			FlxG.sound.playMusic(Paths.music('stayFunky'), 0);
			FlxG.sound.music.fadeIn(1, 0, 1);
		}
		if (slide) {
			// (like on Character Select: the column comes up into place)
			for (part in slideIn) {
				part.y += 200;
				FlxTween.tween(part, {y: part.y - 200}, 1, {ease: FlxEase.expoOut});
			}
		}

		NetworkManager.send("NICK_EXCHANGE|" + NetworkManager.myNickname);
		NetworkManager.sendPrefs();
		NetworkManager.send("ROOM_HELLO");
		sendState();
		if (NetworkManager.isHost) NetworkManager.send("ROOM_SETTINGS|" + winCondition);

		// test runs (see DirectPlay): each one picks the song it was given ("--onlinesong") and is ready at once; the host only for the
		// rounds it was given ("--onlinerounds")
		if (NetworkManager.testLog) {
			var ready:Bool = !NetworkManager.isHost || MultiplayerMenuState.testRounds > 0;
			if (NetworkManager.isHost && ready) MultiplayerMenuState.testRounds--;
			var testSong:String = MultiplayerMenuState.testSong;
			if (ready && testSong != null) {
				for (i in 0...songList.length)
					if (Paths.formatToSongPath(songList[i]) == Paths.formatToSongPath(testSong)) cursor = i;
				moveCursor(0, false);
				if (MultiplayerMenuState.testDifficulty != null)
					for (i in 0...Difficulty.list.length)
						if (Difficulty.list[i].toLowerCase() == MultiplayerMenuState.testDifficulty.toLowerCase()) cursorDifficulty = i;
				pickSong();
			}
			if (ready && NetworkManager.isHost) {
				mySide = MultiplayerMenuState.testRole;
				if (MultiplayerMenuState.testWinCondition != null) winCondition = NetworkManager.validCondition(MultiplayerMenuState.testWinCondition);
				NetworkManager.send("ROOM_SETTINGS|" + winCondition);
			}
			myReady = ready;
			refreshSlots();
			refreshTexts();
			sendState();
		}
		if (NetworkManager.isHost && theirHere && !timerRunning) startTimer();
		checkDraw();
	}

	// ==========================================================================================
	// The songs
	// ==========================================================================================

	function loadSongs() {
		songList = [];
		songWeeks = [];
		songFolders = [];
		songIcons = [];
		#if MODS_ALLOWED
		var oldModDir:String = Mods.currentModDirectory;
		#end
		WeekData.reloadWeekFiles(false);
		for (i in 0...WeekData.weeksList.length) {
			var week:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			if (week == null || week.songs == null) continue;
			for (song in week.songs) {
				var name:String = song[0];
				if (songList.contains(name)) continue;
				songList.push(name);
				songWeeks.push(WeekData.weeksList[i]);
				songFolders.push(week.folder != null ? week.folder : '');
				songIcons.push(song[1]);
			}
		}
		#if MODS_ALLOWED
		Mods.currentModDirectory = oldModDir;
		#end
		if (songList.length == 0) {
			songList = ['Bopeebo'];
			songWeeks = [''];
			songFolders = [''];
			songIcons = ['dad'];
		}
	}

	// The song of the list with that name, the one of that mod's folder if there's more than one. -1 if it's not here
	function findSong(songName:String, folder:String):Int {
		var found:Int = -1;
		for (i in 0...songList.length) {
			if (songList[i] != songName) continue;
			if (folder == null || folder.length < 1 || songFolders[i] == folder) return i;
			if (found < 0) found = i;
		}
		return found;
	}

	// The difficulties of the week of a song of the list (in `Difficulty.list`)
	function selectWeekOf(index:Int) {
		var week:WeekData = (songWeeks[index] != null && songWeeks[index].length > 0) ? WeekData.weeksLoaded.get(songWeeks[index]) : null;
		#if MODS_ALLOWED
		Mods.currentModDirectory = songFolders[index];
		#end
		if (week != null) Difficulty.loadFromWeek(week);
		else Difficulty.loadFromWeek();
	}

	function moveCursor(change:Int, sound:Bool = true) {
		if (songList.length == 0) return;
		var before:Int = cursor;
		cursor = Std.int(FlxMath.bound(cursor + change, 0, songList.length - 1));
		if (sound && before != cursor) FlxG.sound.play(Paths.sound('scrollMenu'));
		if (before != cursor) listOffset += (cursor - before) * ROW_GAP;
		if (Math.abs(listOffset) > ROW_GAP * 3) listOffset = ROW_GAP * 3 * FlxMath.signOf(listOffset);

		selectWeekOf(cursor);
		// (on the difficulty picked for it, or the one picked before, or Hard)
		var wanted:String = (cursor == mySong && myDifficulty != null) ? myDifficulty : (keptDifficulty != null ? keptDifficulty : 'Hard');
		cursorDifficulty = 0;
		for (i in 0...Difficulty.list.length) {
			if (Difficulty.list[i].toLowerCase() == 'hard') cursorDifficulty = i;
			if (Difficulty.list[i].toLowerCase() == wanted.toLowerCase()) { cursorDifficulty = i; break; }
		}
		refreshRows();
	}

	function changeDifficulty(change:Int) {
		if (Difficulty.list.length < 2) return;
		FlxG.sound.play(Paths.sound('scrollMenu'));
		cursorDifficulty = FlxMath.wrap(cursorDifficulty + change, 0, Difficulty.list.length - 1);
		keptDifficulty = Difficulty.list[cursorDifficulty];
		if (cursor == mySong) {
			myDifficulty = keptDifficulty;
			changedPick();
		}
		refreshRows();
	}

	// The song under the cursor is this player's pick
	function pickSong() {
		mySong = cursor;
		myDifficulty = Difficulty.list[cursorDifficulty];
		keptSong = songList[mySong] + '|' + songFolders[mySong];
		keptDifficulty = myDifficulty;
		changedPick();
	}

	// The rows around the cursor: their names and icons
	function refreshRows() {
		for (k in 0...rows.length) {
			var row = rows[k];
			var index:Int = cursor + k - 3;
			var shown:Bool = index >= 0 && index < songList.length;
			row.text.visible = row.icon.visible = shown;
			if (!shown) continue;
			if (row.text.text != songList[index]) {
				row.text.setScale(1);
				row.text.text = songList[index];
			}
			var natural:Float = row.text.width / row.text.scaleX;
			row.text.setScale(Math.min(0.6, (COLUMN_WIDTH - 110) / Math.max(1, natural)));
			var iconName:String = songIcons[index];
			OnlineSkin.inFolder(songFolders[index], function() row.icon.changeIcon(iconName));
			row.icon.scale.set(0.5, 0.5);
			row.icon.updateHitbox();
			row.icon.centerOffsets(); //(HealthIcon's own offsets are for its place on the health bar)
			var picked:Bool = (index == mySong);
			var theirs:Bool = (theirSong != null && songList[index] == theirSong);
			row.text.color = picked ? 0xFFFFE08A : (theirs ? 0xFF8AE8FF : FlxColor.WHITE);
		}
		var diffName:String = Difficulty.list[cursorDifficulty];
		diffText.text = (Difficulty.list.length > 1 ? '< ' : '') + (diffName != null ? diffName.toUpperCase() : '?') + (Difficulty.list.length > 1 ? ' >' : '')
			+ (cursor == mySong ? '\n' + t('room_picked', 'YOUR PICK') : '');
	}

	function placeRows(elapsed:Float) {
		listOffset = FlxMath.lerp(listOffset, 0, Math.min(1, elapsed * 12));
		for (k in 0...rows.length) {
			var row = rows[k];
			if (!row.text.visible) continue;
			// (with room under the one selected for its difficulty)
			var y:Float = LIST_Y + (k - 3) * ROW_GAP + (k > 3 ? 45 : 0) + listOffset;
			var width:Float = row.text.width + row.icon.width + 6;
			row.text.x = COLUMN_X - width / 2;
			row.text.y = y - row.text.height / 2;
			row.icon.x = row.text.x + row.text.width + 6;
			row.icon.y = y - row.icon.height / 2;
			// (the ones away from the middle fade before CHOOSE and the bar at the bottom)
			var fade:Float = FlxMath.bound((y - 140) / 60, 0, 1) * FlxMath.bound((640 - y) / 60, 0, 1);
			var alpha:Float = ((k == 3) ? 1 : 0.55) * fade;
			if (phase == 'draw' || phase == 'preparing' || phase == 'loading') alpha *= 0.25;
			row.text.alpha = row.icon.alpha = alpha;
		}
		diffText.alpha = (phase == 'choosing' || phase == 'intro') ? 1 : 0.25;
	}

	// ==========================================================================================
	// The characters
	// ==========================================================================================

	// Which side of the screen each one is on: this player on the one they want, the other one on the other side (if both want the
	// same one, that's drawn: until then it's shown that way)
	function myScreenSide():Int return (mySide == 'dad') ? 0 : 1;

	function refreshSlots() {
		var mine:Int = myScreenSide();
		for (i in 0...2) {
			var skin:SkinChoice = (i == mine) ? mySkin : shownSkinOfTheirs();
			var key:String = (skin != null) ? skin.folder + '|' + skin.id : 'default';
			var slot = slots[i];
			if (slot.key == key && slot.character != null) continue;
			slot.key = key;
			if (slot.character != null) {
				remove(slot.character, true);
				slot.character.destroy();
				slot.character = null;
			}

			var made:Character = null;
			if (skin != null) {
				try {
					OnlineSkin.inFolder(skin.folder, function() made = new Character(0, 0, skin.id, i == 1));
				} catch (e:Dynamic) {
					made = null;
				}
				if (made != null && made.missingCharacter) {
					made.destroy();
					made = null;
				}
			}
			// (the song's own: Daddy Dearest or Boyfriend in the dark, the same whatever the song)
			var lit:Bool = (made != null);
			if (made == null) made = new Character(0, 0, (i == 0) ? 'dad' : 'bf', i == 1);
			made.scrollFactor.set();
			place(made, i, lit);
			if (!lit) made.setColorTransform(0, 0, 0, 1, 0x1E, 0x15, 0x2E, 0); //(one flat color: a silhouette)
			insert(members.indexOf(slot.light) + 1, made);
			slot.character = made;
			slot.light.alpha = lit ? 1 : 0.45;
		}
	}

	// The other player's skin, if this computer can show it (a game's character, or one of a mod that's here too)
	function shownSkinOfTheirs():SkinChoice {
		if (theirSkin == null) return null;
		return OnlineSkin.available(theirSkin) ? theirSkin : null;
	}

	// Where the characters stand: the box Daddy Dearest (on the left) and Boyfriend (on the right) take there, as the mold of any other
	// one. A skin is made as tall as the one of its side and put with its feet where theirs are, whatever its file says of its size,
	// position and offsets (a big offset would leave it out of the screen)
	static var molds:Array<FlxRect> = [null, null];
	static var measureCamera:FlxCamera = null;

	function place(character:Character, side:Int, skin:Bool) {
		if (molds[side] == null) {
			var mold:Character = skin ? new Character(0, 0, (side == 0) ? 'dad' : 'bf', side == 1) : character;
			mold.dance();
			var box:FlxRect = shownBox(mold);
			// (the default one shrunk only if it doesn't fit there)
			if (box == null) box = FlxRect.get(0, 0, 300, 420);
			var scale:Float = Math.min(1, Math.min(MOLD_HEIGHT / box.height, MOLD_WIDTH / box.width)) * ((side == 1) ? BF_SIZE : 1);
			molds[side] = FlxRect.get(SLOT_X[side] - box.width * scale / 2, SLOT_FLOOR - box.height * scale, box.width * scale, box.height * scale);
			box.put();
			if (mold != character) mold.destroy();
		}
		var mold:FlxRect = molds[side];

		character.dance();
		var box:FlxRect = shownBox(character);
		if (box == null) {
			character.setPosition(mold.x, mold.y);
			return;
		}
		var scale:Float = Math.min(mold.height / box.height, MAX_SKIN_WIDTH / box.width);
		scale = FlxMath.bound(scale, 0.05, 10);
		if (Math.abs(scale - 1) > 0.01) {
			// (Psych's animation offsets are pixels of the screen: they grow with it. V-Slice's ones setScale() makes grow)
			if (!character.isVSlice)
				for (offsets in character.animOffsets) {
					offsets[0] = offsets[0] * scale;
					offsets[1] = offsets[1] * scale;
				}
			character.setScale(character.scale.x * scale);
			character.dance();
			box.put();
			box = shownBox(character);
			if (box == null) return;
		}
		// the bottom middle of what's seen goes on the mold's
		character.x += (mold.x + mold.width / 2) - (box.x + box.width / 2);
		character.y += (mold.y + mold.height) - (box.y + box.height);
		box.put();
	}

	// What's seen of the character, on the screen (its frame, after its scale and offsets, or the pieces of its texture atlas)
	function shownBox(character:Character):FlxRect {
		#if flxanimate
		if (character.isAnimateAtlas) {
			var bounds:FlxRect = character.getAtlasBounds();
			if (bounds == null || bounds.width < 1 || bounds.height < 1) return null;
			bounds.x += character.x;
			bounds.y += character.y;
			return bounds;
		}
		#end
		if (measureCamera == null) measureCamera = new FlxCamera(0, 0, FlxG.width, FlxG.height);
		var bounds:FlxRect = character.getScreenBounds(FlxRect.get(), measureCamera);
		if (bounds.width < 1 || bounds.height < 1) {
			bounds.put();
			return null;
		}
		return bounds;
	}

	override function beatHit() {
		super.beatHit();
		for (slot in slots)
			if (slot.character != null && curBeat % Std.int(Math.max(1, slot.character.danceEveryNumBeats)) == 0) slot.character.dance();
	}

	// ==========================================================================================
	// Picking
	// ==========================================================================================

	function openSkins() {
		if (phase != 'choosing' || subState != null) return;
		FlxG.sound.play(Paths.sound('scrollMenu'));
		openSubState(new SkinPickerSubState(mySkin, function(choice:SkinChoice) {
			mySkin = choice;
			OnlineSkin.save(choice);
			changedPick();
			refreshSlots();
		}));
	}

	function toggleSide() {
		if (phase != 'choosing') return;
		FlxG.sound.play(Paths.sound('scrollMenu'));
		mySide = (mySide == 'bf') ? 'dad' : 'bf';
		keptSide = mySide;
		// (the two characters change places)
		for (slot in slots) slot.key = null;
		changedPick();
		refreshSlots();
	}

	function toggleReady() {
		if (phase != 'choosing') return;
		myReady = !myReady;
		FlxG.sound.play(Paths.sound(myReady ? 'CS_confirm' : 'cancelMenu'), myReady ? 0.5 : 1);
		refreshTexts();
		sendState();
		checkDraw();
	}

	function nextCondition() {
		if (phase != 'choosing' || !NetworkManager.isHost) return;
		FlxG.sound.play(Paths.sound('scrollMenu'));
		var conditions:Array<String> = NetworkManager.WIN_CONDITIONS;
		winCondition = conditions[(conditions.indexOf(winCondition) + 1) % conditions.length];
		FlxG.save.data.multiplayerWinCondition = winCondition;
		FlxG.save.flush();
		NetworkManager.send("ROOM_SETTINGS|" + winCondition);
		refreshTexts();
	}

	// Something picked changed: no longer ready (the other one sees what changed before the draw)
	function changedPick() {
		myReady = false;
		refreshRows();
		refreshTexts();
		sendState();
	}

	function sendState() {
		var song:String = (mySong >= 0) ? songList[mySong] : '';
		var folder:String = (mySong >= 0) ? songFolders[mySong] : '';
		var state:String = "ROOM_STATE|" + clean(song) + "|" + clean(folder) + "|" + clean(myDifficulty != null && mySong >= 0 ? myDifficulty : '') + "|" + mySide
			+ "|" + (mySkin != null ? clean(mySkin.id) : '') + "|" + (mySkin != null ? clean(mySkin.folder) : '') + "|" + (myReady ? '1' : '0');
		if (state == lastState) return;
		lastState = state;
		NetworkManager.send(state);
	}

	static function clean(value:String):String
		return (value != null) ? value.replace('|', '').replace('\n', '') : '';

	// ==========================================================================================
	// The texts
	// ==========================================================================================

	function refreshTexts() {
		var mine:Int = myScreenSide();
		for (i in 0...2) {
			var me:Bool = (i == mine);
			var lines:Array<String> = [];
			var nick:String = me ? NetworkManager.myNickname : NetworkManager.opponentNickname;
			var role:String = ((me && NetworkManager.isHost) || (!me && !NetworkManager.isHost)) ? 'HOST' : '';
			lines.push((me ? t('room_you', 'YOU') + ': ' : '') + nick + (role.length > 0 ? '  [' + role + ']' : ''));
			if (!me && !theirHere) {
				lines.push(t('room_waiting', 'Coming in...'));
			} else {
				var song:String = me ? (mySong >= 0 ? songList[mySong] + ' (' + myDifficulty + ')' : null)
					: (theirSong != null && theirSong.length > 0 ? theirSong + ' (' + theirDifficulty + ')' : null);
				lines.push(t('room_song', 'Song: {1}', [song != null ? song : t('room_no_song', 'none yet')]));
				var skin:SkinChoice = me ? mySkin : theirSkin;
				lines.push(t('room_skin', 'Skin: {1}', [OnlineSkin.label(skin)]));
				var ready:Bool = me ? myReady : theirReady;
				lines.push(ready ? t('room_ready', 'READY!') : t('room_choosing', 'Choosing...'));
			}
			var shown:String = lines.join('\n');
			if (panels[i].text != shown) panels[i].text = shown;
			panels[i].color = (me ? myReady : theirReady) ? 0xFF7CFC9A : FlxColor.WHITE;
		}

		skinButton.text = t('room_skin_button', '[TAB] SKIN');
		var sideName:String = (mySide == 'dad') ? t('room_side_left', 'LEFT (OPPONENT)') : t('room_side_right', 'RIGHT (BF)');
		sideButton.text = t('room_side_button', '[SHIFT] {1}', [sideName]);
		readyButton.text = myReady ? t('room_unready_button', '[SPACE] NOT READY') : t('room_ready_button', '[SPACE] READY');
		if (winButton != null) winButton.text = t('room_win_button', '[C] WIN BY: {1}', [NetworkManager.winConditionName(winCondition).toUpperCase()]);
		for (button in buttons) button.bg.color = (button.text == readyButton && myReady) ? 0xFF3C8F4A : FlxColor.WHITE;
	}

	function showNotice(text:String, seconds:Float = 5) {
		noticeText.text = text;
		noticeText.visible = true;
		noticeTime = seconds;
	}

	function showCenter(text:String) {
		centerBg.visible = centerText.visible = (text != null);
		if (text == null) return;
		if (centerText.text != text) centerText.text = text;
		centerText.y = centerBg.y + (centerBg.height - centerText.height) / 2;
	}

	// ==========================================================================================
	// Every frame
	// ==========================================================================================

	override function update(elapsed:Float) {
		if (FlxG.sound.music != null) Conductor.songPosition = FlxG.sound.music.time;
		super.update(elapsed);
		placeRows(elapsed);

		// another version of the game, or a copy that isn't official: told once the room is there
		if (gameNoticePending && phase != 'intro') {
			gameNoticePending = false;
			gameNoticeShown = true;
			var gameNotice:String = NetworkManager.opponentGameNotice();
			if (gameNotice != null) {
				showNotice(gameNotice, 9);
				NetworkManager.log('told: ' + gameNotice);
			}
		}
		if (noticeTime > 0) {
			noticeTime -= elapsed;
			if (noticeTime <= 0) noticeText.visible = false;
		}

		// the connection was lost, or the other player left
		if (!NetworkManager.connected) {
			MusicBeatState.switchState(new MultiplayerMenuState());
			return;
		}

		for (msg in NetworkManager.getNewMessages()) handleMessage(msg);
		var loadMsg:String = NetworkManager.takePendingLoadSong();
		if (loadMsg != null && !NetworkManager.isHost) loadFromHost(loadMsg);

		if (phase == 'choosing' && timerRunning) {
			timeLeft -= elapsed;
			if (timeLeft <= 0) {
				timeLeft = 0;
				if (NetworkManager.isHost) drawSong();
			}
		}
		var seconds:Int = Math.ceil(Math.max(0, timeLeft));
		var timer:String = timerRunning ? Std.int(seconds / 60) + ':' + (seconds % 60 < 10 ? '0' : '') + (seconds % 60) : '-:--';
		if (timerText.text != timer) timerText.text = timer;
		timerText.color = (timerRunning && seconds <= 10 && phase == 'choosing') ? 0xFFFF6B6B : FlxColor.WHITE;

		if (phase == 'preparing' || phase == 'loading') updatePreparing(elapsed);
		updateTransferText(elapsed);

		OnlineChat.blocked = subState != null; //(the skins' search is typed there)
		if (subState != null || OnlineChat.typing) return;

		if (pendingOffer != null) {
			answerOffer();
			return;
		}

		if (FlxG.keys.justPressed.P) {
			showingPrefs = !showingPrefs;
			FlxG.sound.play(Paths.sound(showingPrefs ? 'scrollMenu' : 'cancelMenu'));
		}
		prefsBg.visible = prefsText.visible = showingPrefs;
		if (showingPrefs) {
			updatePrefsText();
			if (controls.BACK || controls.ACCEPT) {
				showingPrefs = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
			}
			return;
		}

		if (controls.BACK) {
			FlxG.sound.play(Paths.sound('cancelMenu'));
			NetworkManager.disconnect();
			MusicBeatState.switchState(new MultiplayerMenuState());
			return;
		}
		if (phase != 'choosing') return;

		if (controls.UI_UP_P) moveCursor(-1);
		if (controls.UI_DOWN_P) moveCursor(1);
		if (FlxG.mouse.wheel != 0) moveCursor(FlxG.mouse.wheel > 0 ? -1 : 1);
		if (controls.UI_LEFT_P) changeDifficulty(-1);
		if (controls.UI_RIGHT_P) changeDifficulty(1);
		if (controls.ACCEPT) {
			FlxG.sound.play(Paths.sound('confirmMenu'));
			pickSong();
		}
		if (FlxG.keys.justPressed.TAB) openSkins();
		if (FlxG.keys.justPressed.SHIFT) toggleSide();
		if (FlxG.keys.justPressed.SPACE) toggleReady();
		if (FlxG.keys.justPressed.C) nextCondition();

		if (FlxG.mouse.justPressed) {
			for (button in buttons) {
				if (FlxG.mouse.overlaps(button.bg)) {
					button.action();
					return;
				}
			}
			// (a song of the list: the cursor goes to it, and a click on the one under the cursor picks it)
			for (k in 0...rows.length) {
				var row = rows[k];
				if (!row.text.visible || !(FlxG.mouse.overlaps(row.text) || FlxG.mouse.overlaps(row.icon))) continue;
				if (k == 3) {
					FlxG.sound.play(Paths.sound('confirmMenu'));
					pickSong();
				} else moveCursor(k - 3);
				return;
			}
		}
	}

	// ==========================================================================================
	// The other player's messages
	// ==========================================================================================

	function handleMessage(msg:String) {
		var data:Array<String> = msg.split("|");
		if (NetworkManager.testLog && (data[0].startsWith("ROOM_") || data[0].startsWith("SKIN_") || data[0].startsWith("HAS_")))
			NetworkManager.log('room got ' + (msg.length > 120 ? msg.substr(0, 120) + '...' : msg) + ' (' + phase + ')');
		switch (data[0]) {
			case "ROOM_HELLO":
				lastState = null;
				if (!gameNoticeShown) gameNoticePending = true; //(their nickname came right before it)
				if (phase != 'intro') sendState();
				if (NetworkManager.isHost) {
					NetworkManager.send("ROOM_SETTINGS|" + winCondition);
					if (timerRunning) NetworkManager.send("ROOM_TIMER|" + Math.ceil(timeLeft));
				}
			case "ROOM_STATE":
				if (data.length < 8) return;
				var firstTime:Bool = !theirHere;
				theirHere = true;
				theirSong = data[1].length > 0 ? data[1] : null;
				theirFolder = data[2];
				theirDifficulty = data[3];
				theirSide = (data[4] == 'dad') ? 'dad' : 'bf';
				theirSkin = (data[5].length > 0) ? {id: data[5], folder: data[6]} : null;
				theirReady = (data[7] == '1');
				refreshSlots();
				refreshRows();
				refreshTexts();
				// (the host starts the time once both are here)
				if (firstTime && NetworkManager.isHost && phase == 'choosing' && !timerRunning) startTimer();
				checkDraw();
			case "ROOM_TIMER" if (!NetworkManager.isHost):
				var seconds:Null<Int> = Std.parseInt(data[1]);
				if (seconds != null) {
					timeLeft = seconds;
					timerRunning = true;
				}
			case "ROOM_SETTINGS" if (!NetworkManager.isHost):
				winCondition = NetworkManager.validCondition(data[1]);
				NetworkManager.winCondition = winCondition;
			case "ROOM_DRAW" if (!NetworkManager.isHost && data.length >= 7):
				showDraw({whose: data[1], song: data[2], folder: data[3], difficulty: data[4], hostRole: (data[5] == 'dad') ? 'dad' : 'bf',
					condition: NetworkManager.validCondition(data[6])});
			case "ROOM_SONG_READY":
				if (phase == 'draw') songReadyCame = true;
				else if (!songSender && phase == 'preparing') startSkins();
			case "ROOM_SKINS_READY" if (NetworkManager.isHost):
				otherSkinsReady = true;
			case "LOAD_FAILED":
				showNotice(t('room_load_failed', "{1} couldn't open the song.", [NetworkManager.opponentNickname]));
				newRound();
			case "SKIN_OFFER", "SKIN_NONE", "SKIN_WANT", "SKIN_DONE", "SKIN_FAILED", "SKIN_OK", "SKIN_SKIP":
				skinMessage(data);
			default:
				if (data[0].startsWith("HAS_") || data[0].startsWith("MOD_")) transferMessage(msg);
		}
	}

	// ==========================================================================================
	// The time, and the draw (the host)
	// ==========================================================================================

	function startTimer() {
		timeLeft = CHOOSING_TIME;
		timerRunning = true;
		NetworkManager.send("ROOM_TIMER|" + CHOOSING_TIME);
	}

	function checkDraw() {
		if (NetworkManager.isHost && phase == 'choosing' && myReady && theirReady && theirHere) drawSong();
	}

	function drawSong() {
		if (phase != 'choosing') return;
		var candidates:Array<{whose:String, song:String, folder:String, difficulty:String}> = [];
		if (mySong >= 0) candidates.push({whose: 'host', song: songList[mySong], folder: songFolders[mySong], difficulty: myDifficulty});
		if (theirSong != null) candidates.push({whose: 'join', song: theirSong, folder: theirFolder, difficulty: theirDifficulty});

		var picked = (candidates.length > 0) ? FlxG.random.getObject(candidates) : null;
		if (picked == null) {
			// nobody picked one: any song of the list, on any of its difficulties
			var index:Int = FlxG.random.int(0, songList.length - 1);
			selectWeekOf(index);
			picked = {whose: 'random', song: songList[index], folder: songFolders[index], difficulty: FlxG.random.getObject(Difficulty.list)};
			selectWeekOf(cursor);
		}
		// the side each one wants, or drawn if they want the same one
		var hostRole:String = (mySide != theirSide) ? mySide : (FlxG.random.bool() ? 'bf' : 'dad');
		var result = {whose: picked.whose, song: picked.song, folder: picked.folder, difficulty: picked.difficulty, hostRole: hostRole, condition: winCondition};
		NetworkManager.log('drew ' + result.song + ' (' + result.difficulty + ') of ' + result.whose + ', the host plays ' + hostRole);
		NetworkManager.send("ROOM_DRAW|" + result.whose + "|" + clean(result.song) + "|" + clean(result.folder) + "|" + clean(result.difficulty) + "|"
			+ hostRole + "|" + winCondition);
		showDraw(result);
	}

	// Both: the two songs go by in the middle, and stop on the one drawn
	function showDraw(result:{whose:String, song:String, folder:String, difficulty:String, hostRole:String, condition:String}) {
		phase = 'draw';
		drawn = result;
		timerRunning = false;
		// (what the other one says about the skins can come before the draw is over here: it's kept from now on)
		skinsStarted = false;
		skinTime = 0;
		mySkinDone = false;
		theirSkinDone = false;
		otherSkinsReady = false;
		sentSkinsReady = false;
		songReadyCame = false;
		theirOfferedSkin = null;
		theirSkinForMatch = null;
		mySkinFiles = null;
		NetworkManager.winCondition = result.condition;
		if (subState != null) closeSubState();

		var names:Array<String> = [];
		if (mySong >= 0) names.push(songList[mySong]);
		if (theirSong != null && !names.contains(theirSong)) names.push(theirSong);
		if (names.length < 2) names.push('???');
		var spins:Int = (NetworkManager.testLog) ? 1 : 14;
		var step:Int = 0;
		function spin() {
			step++;
			if (step >= spins) {
				var who:String = switch (result.whose) {
					case 'random': t('room_draw_random', 'Nobody picked one: a song at random!');
					case 'host': t('room_draw_whose', "{1}'s song!", [NetworkManager.isHost ? NetworkManager.myNickname : NetworkManager.opponentNickname]);
					default: t('room_draw_whose', "{1}'s song!", [NetworkManager.isHost ? NetworkManager.opponentNickname : NetworkManager.myNickname]);
				}
				showCenter(result.song.toUpperCase() + '\n' + result.difficulty.toUpperCase() + '\n\n' + who);
				FlxG.sound.play(Paths.sound('confirmMenu'));
				FlxG.camera.flash(0x66FFFFFF, 0.4);
				new FlxTimer().start(NetworkManager.testLog ? 0.2 : 1.6, function(_) startPreparing());
				return;
			}
			showCenter(t('room_drawing', 'DRAWING...') + '\n\n' + names[step % names.length].toUpperCase());
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.7);
			new FlxTimer().start(0.06 + step * 0.012, function(_) spin());
		}
		spin();
		refreshTexts();
	}

	// The round didn't go on (the song couldn't be opened...): picking again
	function newRound() {
		phase = 'choosing';
		drawn = null;
		transferStage = null;
		pendingOffer = null;
		skinsStarted = false;
		myReady = false;
		showCenter(null);
		lastState = null;
		sendState();
		refreshTexts();
		if (NetworkManager.isHost) startTimer();
	}

	// ==========================================================================================
	// Getting the match ready: the song's mod, then the skins
	// ==========================================================================================

	function startPreparing() {
		phase = 'preparing';
		// (whose song it is sees if the other one has it; a song at random is the host's)
		songSender = (drawn.whose == 'join') ? !NetworkManager.isHost : NetworkManager.isHost;
		showCenter(drawn.song.toUpperCase() + '\n' + drawn.difficulty.toUpperCase() + '\n\n' + t('room_preparing', 'Getting the match ready...'));
		if (!songSender) {
			if (songReadyCame) startSkins();
			return;
		}

		var folder:String = drawn.folder;
		// a song of a mod: the other player is asked if they have it first, and is offered the mod if they don't (the content that
		// comes with the game, like the V-Slice base songs, everyone has)
		if (folder != null && ModTransfer.validFolder(folder) #if sys && sys.FileSystem.exists(Paths.mods(folder)) #end) {
			transferStage = "checking";
			transferTime = 0;
			transferFolder = folder;
			comparingFiles = false;
			hostManifest = null;
			var song:String = drawn.song;
			#if sys
			// (with the MD5 of the mod's files that change how it's played: the other one says if theirs are the same, see OnlineGuard)
			sys.thread.Thread.create(function() {
				var list:Array<String> = OnlineGuard.manifest(folder);
				hostManifest = list;
				transferTime = 0;
				NetworkManager.send("HAS_SONG|" + song + "|" + folder + "|" + OnlineGuard.digest(list));
			});
			#else
			NetworkManager.send("HAS_SONG|" + song + "|" + folder);
			#end
			return;
		}
		songReady();
	}

	// (the one whose song it is) the other player has it: on to the skins
	function songReady() {
		transferStage = null;
		NetworkManager.send("ROOM_SONG_READY");
		startSkins();
	}

	function updatePreparing(elapsed:Float) {
		if (!skinsStarted) return;
		skinTime += elapsed;
		// (a game that doesn't answer about the skins: the match goes on with the songs' own characters)
		if (skinTime > 45) {
			mySkinDone = true;
			theirSkinDone = true;
		}
		if (!mySkinDone || !theirSkinDone) return;
		if (!NetworkManager.isHost) {
			if (!sentSkinsReady) {
				sentSkinsReady = true;
				phase = 'loading';
				NetworkManager.send("ROOM_SKINS_READY");
				showCenter(drawn.song.toUpperCase() + '\n' + drawn.difficulty.toUpperCase() + '\n\n' + t('room_loading', 'Loading...'));
			}
		} else if (phase == 'preparing' && (otherSkinsReady || skinTime > 45)) {
			phase = 'loading';
			startMatchNow();
		}
	}

	function startSkins() {
		if (skinsStarted) return;
		skinsStarted = true;
		skinTime = 0;
		if (mySkin == null || !OnlineSkin.available(mySkin)) {
			NetworkManager.send("SKIN_NONE");
			return;
		}
		#if sys
		if (OnlineSkin.isBase(mySkin.folder)) {
			NetworkManager.send("SKIN_OFFER|" + clean(mySkin.id) + "|" + clean(mySkin.folder) + "|0");
			return;
		}
		mySkinFiles = OnlineSkin.filesOf(mySkin);
		var manifest = OnlineSkin.manifest(mySkin.folder, mySkinFiles);
		if (mySkinFiles.length < 1 || manifest.bytes > OnlineSkin.MAX_BYTES) {
			NetworkManager.log('the skin ' + mySkin.id + ' is not sent (' + mySkinFiles.length + ' files, ' + manifest.bytes + ' bytes)');
			NetworkManager.send("SKIN_NONE");
			return;
		}
		NetworkManager.log('offering the skin ' + mySkin.id + ': ' + mySkinFiles.join(', '));
		NetworkManager.send("SKIN_OFFER|" + clean(mySkin.id) + "|" + clean(mySkin.folder) + "|" + Std.int(manifest.bytes) + "|" + manifest.lines.join("|"));
		#else
		NetworkManager.send("SKIN_NONE");
		#end
	}

	function skinMessage(data:Array<String>) {
		switch (data[0]) {
			// the other player's skin
			case "SKIN_NONE":
				theirSkinForMatch = null;
				theirSkinDone = true;
				NetworkManager.send("SKIN_OK");
			case "SKIN_OFFER" if (data.length >= 4):
				var offered:SkinChoice = {id: data[1], folder: data[2]};
				theirOfferedSkin = offered;
				#if sys
				var bytes:Null<Float> = Std.parseFloat(data[3]);
				var lines:Array<String> = data.slice(4);
				if (OnlineSkin.isBase(offered.folder) || OnlineSkin.haveSame(offered.folder, lines)) {
					// (here too: read from this computer's own copy)
					theirSkinForMatch = offered;
					theirSkinDone = true;
					NetworkManager.send("SKIN_OK");
				} else if (bytes == null || Math.isNaN(bytes) || bytes > OnlineSkin.MAX_BYTES || !OnlineSkin.startReceiving()) {
					theirSkinDone = true;
					NetworkManager.send("SKIN_SKIP");
				} else {
					NetworkManager.log('asking for the skin ' + offered.id + ' (' + lines.length + ' files)');
					NetworkManager.send("SKIN_WANT");
				}
				#else
				theirSkinDone = true;
				NetworkManager.send("SKIN_SKIP");
				#end
			case "SKIN_DONE":
				#if sys
				if (theirOfferedSkin != null && OnlineSkin.finishReceiving()) {
					theirSkinForMatch = {id: theirOfferedSkin.id, folder: OnlineSkin.RECEIVED};
					NetworkManager.log('got the skin ' + theirOfferedSkin.id);
					NetworkManager.send("SKIN_OK");
				} else NetworkManager.send("SKIN_SKIP");
				#end
				theirSkinDone = true;
			case "SKIN_FAILED":
				#if sys OnlineSkin.closeFile(); #end
				theirSkinDone = true;
				NetworkManager.send("SKIN_SKIP");

			// this player's skin
			case "SKIN_WANT":
				#if sys
				if (mySkin != null && mySkinFiles != null) OnlineSkin.send(mySkin.folder, mySkinFiles);
				#end
			case "SKIN_OK", "SKIN_SKIP":
				mySkinDone = true;
		}
	}

	// The skins of the match, by side (see OnlineSkin.makeCharacter())
	function setMatchSkins(hostRole:String) {
		var mine:String = NetworkManager.isHost ? hostRole : ((hostRole == 'bf') ? 'dad' : 'bf');
		var theirs:String = (mine == 'bf') ? 'dad' : 'bf';
		OnlineSkin.sides = [];
		if (mySkin != null) OnlineSkin.sides.set(mine, mySkin);
		if (theirSkinForMatch != null) OnlineSkin.sides.set(theirs, theirSkinForMatch);
	}

	// The host opens the song drawn, and asks the other player to
	function startMatchNow() {
		loadSongs(); //(a mod the other player sent is in the list now)
		var index:Int = findSong(drawn.song, drawn.folder);
		if (index < 0) {
			showNotice(t('cant_open_mod', "Couldn't open \"{1}\" (is the mod installed?)", [drawn.song]));
			newRound();
			return;
		}
		selectWeekOf(index);
		var diffIndex:Int = 0;
		for (i in 0...Difficulty.list.length)
			if (Difficulty.list[i].toLowerCase() == drawn.difficulty.toLowerCase()) diffIndex = i;
		var diffName:String = Difficulty.list[diffIndex];
		var result = drawn;
		NetworkManager.winCondition = result.condition;
		setMatchSkins(result.hostRole);
		if (forceLoadSong(index, diffIndex, (result.hostRole == 'dad'), function() {
			NetworkManager.log('asking for ' + result.song + ' (' + diffName + '), won by ' + result.condition);
			NetworkManager.sendLoadSong(result.song, diffIndex, result.hostRole, diffName, songFolders[index], result.condition);
		})) {
			FlxG.sound.play(Paths.sound('confirmMenu'));
		} else {
			showNotice(t('cant_open_diff', "Couldn't open \"{1}\" on this difficulty.", [result.song]));
			NetworkManager.send("LOAD_FAILED|" + result.song);
			newRound();
		}
	}

	// The one who joined: the host opened the song ("LOADSONG|song|difficulty|host's side|difficulty's name|folder|condition")
	function loadFromHost(loadMsg:String) {
		var data:Array<String> = loadMsg.split("|");
		var songName:String = data[1];
		var difficulty:Null<Int> = Std.parseInt(data[2]);
		var hostRole:String = (data[3] == 'dad') ? 'dad' : 'bf';
		var diffName:String = (data.length > 4) ? data[4] : "";
		var folder:String = (data.length > 5) ? data[5] : "";
		NetworkManager.winCondition = NetworkManager.validCondition((data.length > 6) ? data[6] : null);

		loadSongs();
		var index:Int = findSong(songName, folder);
		if (index > -1) selectWeekOf(index);
		else Difficulty.loadFromWeek();
		// (the host's difficulty by its name: the number could be another one here)
		if (diffName.length > 0)
			for (i in 0...Difficulty.list.length)
				if (Difficulty.list[i].toLowerCase() == diffName.toLowerCase()) { difficulty = i; break; }
		if (difficulty == null) difficulty = 0;

		setMatchSkins(hostRole);
		if (index < 0 || !forceLoadSong(index, difficulty, hostRole == 'bf')) {
			NetworkManager.send("LOAD_FAILED|" + songName);
			showNotice(t('cant_open_mod', "Couldn't open \"{1}\" (is the mod installed?)", [songName]));
			FlxG.sound.play(Paths.sound('cancelMenu'));
			newRound();
		}
	}

	/**
	 * Opens a song of the list, the way the Freeplay menu does. False if its chart couldn't be read (nothing happens then).
	 * `onLoaded` is called once the chart was read, right before going to the song.
	 */
	function forceLoadSong(index:Int, diffIndex:Int, playAsOpponent:Bool, ?onLoaded:Void->Void):Bool {
		var songName:String = songList[index];
		selectWeekOf(index);

		var formatSong = Paths.formatToSongPath(songName);
		var poops:String = Highscore.formatSong(formatSong, diffIndex);
		try {
			Song.loadFromJson(poops, formatSong);
		} catch (e:Dynamic) {
			try { Song.loadFromJson(formatSong, formatSong); }
			catch (e2:Dynamic) { trace('Multiplayer: could not load "$songName": $e2'); return false; }
		}
		if (PlayState.SONG == null) return false;

		if (onLoaded != null) onLoaded();

		// what was picked, for the next round
		keptSide = mySide;
		NetworkManager.prepareToPlay();
		NetworkManager.applyMatchSettings(playAsOpponent);

		PlayState.isStoryMode = false;
		PlayState.storyDifficulty = diffIndex;
		var weekIndex:Int = WeekData.weeksList.indexOf(songWeeks[index]);
		if (weekIndex > -1) PlayState.storyWeek = weekIndex;

		@:privateAccess
		if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory) Paths.freeGraphicsFromMemory();
		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		return true;
	}

	// ==========================================================================================
	// The song's mod, sent to the one who doesn't have it (see ModTransfer)
	// ==========================================================================================

	function transferMessage(msg:String) {
		var data:Array<String> = msg.split("|");
		switch (data[0]) {
			// the one whose song it isn't
			case "HAS_SONG" if (!songSender):
				var folder:String = (data.length > 2) ? data[2] : "";
				loadSongs();
				if (findSong(data[1], folder) < 0)
					NetworkManager.send("HAS_SONG_MISSING|" + folder + "|" + (ModTransfer.isDisabled(folder) ? "1" : "0"));
				#if sys
				else if (data.length > 3 && data[3].length == 32 && ModTransfer.validFolder(folder)) {
					// the MD5 of their files: the same here, or which files are here (the other one works out what's different)
					var theirDigest:String = data[3];
					NetworkManager.send("HAS_SONG_CHECKING");
					sys.thread.Thread.create(function() {
						var list:Array<String> = OnlineGuard.manifest(folder);
						if (OnlineGuard.digest(list) == theirDigest) NetworkManager.send("HAS_SONG_OK");
						else NetworkManager.send("HAS_SONG_DIFFERENT|" + folder + (list.length > 0 ? "|" + list.join("|") : ""));
					});
				}
				#end
				else NetworkManager.send("HAS_SONG_OK");
			case "MOD_SYNC_OFFER" if (!songSender):
				// "MOD_SYNC_OFFER|folder|bytes|how many to change|paths to change...|paths to take away..."
				var bytes:Null<Float> = Std.parseFloat(data[2]);
				var count:Null<Int> = Std.parseInt(data[3]);
				if (!ModTransfer.validFolder(data[1]) || count == null || count < 0) { NetworkManager.send("MOD_SYNC_DECLINE"); return; }
				var paths:Array<String> = data.slice(4);
				pendingOffer = {folder: data[1], bytes: (bytes == null || Math.isNaN(bytes)) ? 0 : bytes, files: paths.length,
					changed: paths.slice(0, count), removed: paths.slice(count)};
				FlxG.sound.play(Paths.sound('scrollMenu'));
			case "MOD_OFFER" if (!songSender):
				var bytes:Null<Float> = Std.parseFloat(data[2]);
				var files:Null<Int> = Std.parseInt(data[3]);
				if (!ModTransfer.validFolder(data[1])) { NetworkManager.send("MOD_DECLINE"); return; }
				pendingOffer = {folder: data[1], bytes: (bytes == null || Math.isNaN(bytes)) ? 0 : bytes, files: (files != null) ? files : 0};
				FlxG.sound.play(Paths.sound('scrollMenu'));
			case "MOD_DONE" if (!songSender):
				#if sys
				if (ModTransfer.finishReceiving()) {
					NetworkManager.send("MOD_INSTALLED|" + data[1]);
					FlxG.sound.play(Paths.sound('confirmMenu'));
					loadSongs(); //(with the mod's songs)
				} else {
					NetworkManager.send("MOD_FAILED|" + data[1]);
					showNotice(t('mod_failed', "The mod couldn't be saved."));
				}
				#end
			case "MOD_FAILED" if (!songSender):
				#if sys ModTransfer.cancelReceiving(); #end
				showNotice(t('mod_failed', "The mod couldn't be saved."));
				newRound();

			// the one whose song it is
			case "HAS_SONG_OK" if (transferStage == "checking"):
				songReady();
			case "HAS_SONG_CHECKING" if (transferStage == "checking"):
				comparingFiles = true;
				transferTime = 0;
			case "HAS_SONG_DIFFERENT" if (transferStage == "checking" && hostManifest != null):
				comparingFiles = false;
				syncFiles = OnlineGuard.differences(hostManifest, data.slice(2));
				if (syncFiles.send.length + syncFiles.remove.length < 1) {
					songReady();
					return;
				}
				NetworkManager.log('the files of ' + transferFolder + ' are not the same: ' + syncFiles.send.join(', ') + ' / ' + syncFiles.remove.join(', '));
				transferStage = "syncOffered";
				transferTime = 0;
				var bytes:Float = 0;
				#if sys
				for (file in syncFiles.send) try bytes += sys.FileSystem.stat(Paths.mods(transferFolder) + '/' + file).size catch (e:Dynamic) {}
				#end
				NetworkManager.send("MOD_SYNC_OFFER|" + transferFolder + "|" + Std.int(bytes) + "|" + syncFiles.send.length + "|" + syncFiles.send.concat(syncFiles.remove).join("|"));
			case "MOD_SYNC_ACCEPT" if (transferStage == "syncOffered" && syncFiles != null):
				transferStage = "sending";
				#if sys ModTransfer.sendFiles(transferFolder, syncFiles.send); #end
			case "MOD_SYNC_DECLINE":
				transferStage = null;
				showNotice(t('mod_sync_declined', "{1} didn't take your files.\nThe match only starts when both have the same files of the mod.", [NetworkManager.opponentNickname]));
				newRound();
			case "HAS_SONG_MISSING" if (transferStage == "checking"):
				transferStage = "offered";
				transferTime = 0;
				// (they have it, turned off: they're only asked to turn it on)
				if (data.length > 2 && data[2] == "1") NetworkManager.send("MOD_OFFER|" + transferFolder + "|-1|0");
				#if sys
				else ModTransfer.offer(transferFolder);
				#end
			case "MOD_ACCEPT" if (transferStage == "offered"):
				transferStage = "sending";
				#if sys ModTransfer.sendMod(transferFolder); #end
			case "MOD_DECLINE":
				transferStage = null;
				showNotice(t('mod_declined', "{1} didn't want the mod.", [NetworkManager.opponentNickname]));
				newRound();
			case "MOD_INSTALLED" if (transferStage != null):
				FlxG.sound.play(Paths.sound('confirmMenu'));
				songReady();
			case "MOD_FAILED":
				transferStage = null;
				showNotice(t('mod_failed_other', "{1} couldn't save the mod.", [NetworkManager.opponentNickname]));
				newRound();
			default:
		}
	}

	// The one whose song it isn't, while an offer is open: ENTER takes it, ESC doesn't
	function answerOffer() {
		if (FlxG.keys.justPressed.ENTER || MultiplayerMenuState.testAcceptMods) {
			var offer = pendingOffer;
			pendingOffer = null;
			FlxG.sound.play(Paths.sound('confirmMenu'));
			#if sys
			if (offer.changed != null) {
				// only some files of a mod that's here (the ones here go to "mods_backup")
				if (ModTransfer.startSync(offer.folder, offer.bytes, offer.removed)) NetworkManager.send("MOD_SYNC_ACCEPT|" + offer.folder);
				else {
					NetworkManager.send("MOD_SYNC_DECLINE");
					showNotice(t('mod_failed', "The mod couldn't be saved."));
					newRound();
				}
			} else if (offer.bytes < 0) {
				// already there, turned off
				ModTransfer.enable(offer.folder);
				loadSongs();
				NetworkManager.send("MOD_INSTALLED|" + offer.folder);
			} else if (ModTransfer.startReceiving(offer.folder, offer.bytes)) NetworkManager.send("MOD_ACCEPT|" + offer.folder);
			else {
				NetworkManager.send("MOD_DECLINE");
				showNotice(t('mod_failed', "The mod couldn't be saved."));
				newRound();
			}
			#end
		} else if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE) {
			NetworkManager.send(pendingOffer.changed != null ? "MOD_SYNC_DECLINE" : "MOD_DECLINE");
			pendingOffer = null;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			newRound();
		}
	}

	static function megabytes(bytes:Float):String
		return Std.string(Math.round(bytes / 1048576 * 10) / 10);

	function updateTransferText(elapsed:Float) {
		var text:String = null;
		if (pendingOffer != null && pendingOffer.changed != null) {
			var all:Array<String> = pendingOffer.changed.concat(pendingOffer.removed);
			text = t('mod_sync_offer', "Your copy of the mod \"{1}\" isn't the same as {2}'s:\n{3} files are different (charts, scripts or data).\nThe match only starts with the same files. Only take them from people you trust.\n\n{4}\n\nENTER: take {2}'s files (yours are kept in \"mods_backup\") | ESC: no",
				[pendingOffer.folder, NetworkManager.opponentNickname, all.length, OnlineGuard.shortList(all, 5)]);
		} else if (pendingOffer != null) {
			text = (pendingOffer.bytes < 0)
				? t('mod_enable_offer', "To play this song you need the mod \"{1}\", which you have turned off.\n\nENTER: turn it on | ESC: no", [pendingOffer.folder])
				: t('mod_offer', "{1} wants to send you the mod \"{2}\" ({3} MB, {4} files) to play this song.\nMods can have scripts: only take them from people you trust.\n\nENTER: accept | ESC: decline",
					[NetworkManager.opponentNickname, pendingOffer.folder, megabytes(pendingOffer.bytes), pendingOffer.files]);
		} else if (ModTransfer.receiving) {
			var percent:Int = (ModTransfer.expectedBytes > 0) ? Std.int(Math.min(100, ModTransfer.receivedBytes / ModTransfer.expectedBytes * 100)) : 0;
			text = t('mod_receiving', "Receiving the mod \"{1}\"... {2}%\n({3} / {4} MB)", [ModTransfer.receivingFolder, percent, megabytes(ModTransfer.receivedBytes), megabytes(ModTransfer.expectedBytes)]);
		} else if (transferStage != null) {
			transferTime += elapsed;
			switch (transferStage) {
				case "checking":
					text = comparingFiles ? t('mod_comparing', "Comparing the mod's files with {1}'s...", [NetworkManager.opponentNickname])
						: t('mod_checking', "Checking if {1} has the song...", [NetworkManager.opponentNickname]);
					// (a game that doesn't answer: the song is opened like before. Comparing the files of a big mod can take longer)
					if (transferTime > (comparingFiles ? 60 : 8) #if sys && hostManifest != null #end) songReady();
				case "syncOffered":
					text = t('mod_sync_waiting', "{1}'s copy of the mod \"{2}\" isn't the same as yours ({3} files).\nWaiting for them to take your files...",
						[NetworkManager.opponentNickname, transferFolder, syncFiles.send.length + syncFiles.remove.length]);
				case "offered":
					text = t('mod_waiting', "{1} doesn't have the mod \"{2}\".\nWaiting for them to accept it...", [NetworkManager.opponentNickname, transferFolder]);
				case "sending":
					var percent:Int = (ModTransfer.totalBytes > 0) ? Std.int(Math.min(100, ModTransfer.sentBytes / ModTransfer.totalBytes * 100)) : 0;
					text = t('mod_sending', "Sending the mod \"{1}\"... {2}%\n({3} / {4} MB)", [transferFolder, percent, megabytes(ModTransfer.sentBytes), megabytes(ModTransfer.totalBytes)]);
					if (!ModTransfer.sending && ModTransfer.sentBytes >= ModTransfer.totalBytes)
						text = t('mod_installing', "{1} is installing the mod...", [NetworkManager.opponentNickname]);
				default:
			}
		} else if (skinsStarted && phase == 'preparing' && (!mySkinDone || !theirSkinDone)) {
			text = t('room_skins', 'Sending the skins...');
		}
		transferBg.visible = transferText.visible = (text != null);
		if (text != null && transferText.text != text) {
			transferText.text = text;
			transferText.y = transferBg.y + (transferBg.height - transferText.height) / 2;
		}
	}

	// The other player's preferences, as they said them (see NetworkManager.sendPrefs)
	function updatePrefsText() {
		var prefs = NetworkManager.opponentPrefs;
		var text:String = t('prefs_title', "{1}'s preferences", [NetworkManager.opponentNickname]) + "\n\n";
		if (!prefs.exists("downscroll")) text += t('prefs_unknown', "They haven't sent them (an older version of the game?).");
		else {
			var onOff = function(name:String) return (prefs.get(name) == "1") ? Language.getPhrase('options_on', "ON") : Language.getPhrase('options_off', "OFF");
			var line = function(label:String, value:String) return label + ": " + value + "\n";
			text += line(Language.getPhrase('setting_downscroll', "Downscroll"), onOff("downscroll"));
			text += line(Language.getPhrase('setting_middlescroll', "Middlescroll"), onOff("middlescroll"));
			text += line(Language.getPhrase('setting_lane_underlay', "Lane Underlay"), onOff("lane"));
			text += line(Language.getPhrase('setting_ghost_tapping', "Ghost Tapping"), onOff("ghosttapping"));
			text += line(Language.getPhrase('setting_note_skins', "Note Skins"), prefs.get("noteskin"));
			text += line(t('prefs_offset', "Note Offset"), prefs.get("offset") + " ms");
			text += line(Language.getPhrase('setting_framerate', "Framerate"), prefs.get("framerate") + " FPS");
			text += "\n" + (ClientPrefs.data.opponentView
				? t('prefs_view_on', "In the song you see their notes the way they do.")
				: t('prefs_view_off', "\"Online: Opponent's View\" is off: their notes look like yours."));
		}
		text += "\n\n" + t('prefs_close', "P / ESC: close");
		if (prefsText.text != text) prefsText.text = text;
	}
}
