package states;

import backend.NetworkManager;
import backend.OnlineChat;
import backend.TouchControls;
import backend.TouchControls.TouchMenus;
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
 *  - "ROOM_DRAW|whose|song|folder|difficulty|host's side|condition|round" (the host): what was drawn ("host", "join" or "random")
 *  - "ROOM_DRAWN|round" (the other one): that draw got there. What came before it was about the last round, called off: the host doesn't
 *    take it for this one's (games that don't say "rounds" in their HELLO don't send it)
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
	var songLabels:Array<String> = [];
	var songIndex:Map<String, Int> = [];
	var drawTimer:FlxTimer;
	#if sys
	var completed:sys.thread.Deque<Void->Void> = new sys.thread.Deque();
	#end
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
	var pendingOffer:ModOffer = null;
	var offerInfo:{folder:String, scripts:Int, scriptBytes:Float, paths:Array<String>} = null;
	var checkingOffer:Bool = false;
	var installing:Bool = false;
	// (the host) the draws are counted, and this one's answer didn't come yet
	static var round:Int = 0;
	var waitingEcho:Bool = false;
	var skinsStarted:Bool = false;
	var skinTime:Float = 0;
	var skinTotalTime:Float = 0;
	var skinMoved:Float = 0;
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
	static inline var OFFER_BUTTON:Int = 240;
	static inline var OFFER_LINES:Int = 12;
	var offerButtons:Array<{bg:FlxSprite, label:FlxText, action:String}> = [];
	var offerAction:String = null; //(a button touched)
	var offerFocus:Int = 0;
	var offerFiles:Array<String> = null; //(the list of files being looked at)
	var offerLine:Int = 0;
	var offerArmed:Bool = false;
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
		for (i in 0...4) {
			var bg = new FlxSprite().makeGraphic(OFFER_BUTTON, 68, FlxColor.WHITE);
			add(bg);
			var label = text(0, 0, OFFER_BUTTON, 22, FlxColor.WHITE, CENTER);
			bg.visible = label.visible = false;
			offerButtons.push({bg: bg, label: label, action: null});
		}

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
		// Preserve the selection by identity if installing a mod changes the order.
		var selected = mySong < 0 ? null : songList[mySong];
		var selectedFolder = mySong < 0 ? null : songFolders[mySong];
		var current = songList[cursor];
		var currentFolder = songFolders[cursor];
		var seen:Map<String, Int> = [];
		songIndex = [];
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
				var id = songKey(name, week.folder);
				if (songIndex.exists(id)) continue;
				songIndex.set(id, songList.length);
				seen.set(name, seen.exists(name) ? 2 : 1);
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
			songIndex.set(songKey('Bopeebo', ''), 0);
		}
		songLabels = [for (i => title in songList)
			seen.get(title) == 2 ? title + ' (' + (songFolders[i] == '' ? 'Psych' : songFolders[i]) + ')' : title];
		if (current != null) {
			cursor = findSong(current, currentFolder);
			if (cursor < 0) cursor = 0;
			mySong = selected == null ? -1 : findSong(selected, selectedFolder);
			moveCursor(0, false);
		}
	}

	// The song of the list with that name, the one of that mod's folder if there's more than one. -1 if it's not here
	static inline function songKey(name:String, folder:String):String {
		return (folder == null ? '' : folder) + '|' + name;
	}

	function findSong(songName:String, folder:String):Int {
		if (folder != null) {
			var index = songIndex.get(songKey(songName, folder));
			return index == null ? -1 : index;
		}
		// Older games omitted the folder. Only an unambiguous title can be used.
		var index = songList.indexOf(songName);
		return index == songList.lastIndexOf(songName) ? index : -1;
	}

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
			if (row.text.text != songLabels[index]) {
				row.text.setScale(1);
				row.text.text = songLabels[index];
			}
			var natural:Float = row.text.width / row.text.scaleX;
			row.text.setScale(Math.min(0.6, (COLUMN_WIDTH - 110) / Math.max(1, natural)));
			var iconName:String = songIcons[index];
			OnlineSkin.inFolder(songFolders[index], function() row.icon.changeIcon(iconName));
			row.icon.scale.set(0.5, 0.5);
			row.icon.updateHitbox();
			row.icon.centerOffsets(); //(HealthIcon's own offsets are for its place on the health bar)
			var picked:Bool = (index == mySong);
			var theirs:Bool = (theirSong != null && songList[index] == theirSong && songFolders[index] == theirFolder);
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

		#if sys
		var publish = completed.pop(false);
		while (publish != null) {
			publish();
			publish = completed.pop(false);
		}
		#end
		for (msg in NetworkManager.getNewMessages()) handleMessage(msg);
		var loadMsg:String = NetworkManager.takePendingLoadSong();
		if (loadMsg != null && !NetworkManager.isHost) {
			// (called off here while it was on its way: the host is told, or it would wait in the song)
			if (drawn != null) loadFromHost(loadMsg);
			else NetworkManager.send("LOAD_FAILED|" + loadMsg.split("|")[1]);
		}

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
			// Do not reuse the input that closed another prompt or selected the song.
			if (!offerArmed && !MultiplayerMenuState.testAcceptMods) {
				offerArmed = true;
				offerAction = null;
				return;
			}
			answerOffer();
			return;
		}

		offerArmed = false;
		offerAction = null;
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

	// (names that come from the other player, to show or to look for: no real one is longer)
	static inline function short(value:String):String
		return value.length > 200 ? value.substr(0, 200) : value;

	function handleMessage(msg:String) {
		var data:Array<String> = msg.split("|");
		if (NetworkManager.testLog && (data[0].startsWith("ROOM_") || data[0].startsWith("SKIN_") || data[0].startsWith("HAS_")))
			NetworkManager.log('room got ' + (msg.length > 120 ? msg.substr(0, 120) + '...' : msg) + ' (' + phase + ')');
		if (waitingEcho) {
			if (data[0] == "ROOM_DRAWN" && data[1] == Std.string(round)) waitingEcho = false;
			else if (data[0] == "ROOM_SONG_READY" || data[0] == "ROOM_SKINS_READY" || data[0] == "LOAD_FAILED" || data[0].startsWith("SKIN_")
				|| data[0].startsWith("HAS_") || data[0].startsWith("MOD_")) {
				NetworkManager.log('of the last round: ' + data[0]);
				return;
			}
		}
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
				theirSong = data[1].length > 0 ? short(data[1]) : null;
				theirFolder = short(data[2]);
				theirDifficulty = short(data[3]);
				theirSide = (data[4] == 'dad') ? 'dad' : 'bf';
				theirSkin = (data[5].length > 0) ? {id: data[5], folder: data[6]} : null;
				if (!OnlineSkin.validId(theirSkin) || (!OnlineSkin.isBase(theirSkin.folder) && !ModTransfer.validFolder(theirSkin.folder))) theirSkin = null;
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
					timeLeft = FlxMath.bound(seconds, 0, CHOOSING_TIME);
					timerRunning = true;
				}
			case "ROOM_SETTINGS" if (!NetworkManager.isHost):
				winCondition = NetworkManager.validCondition(data[1]);
				NetworkManager.winCondition = winCondition;
			case "ROOM_DRAW" if (!NetworkManager.isHost && phase != "intro" && data.length >= 7):
				// (the host called the last round off while this game was still on it)
				if (phase != "choosing") dropRound();
				if (data.length > 7) NetworkManager.send("ROOM_DRAWN|" + data[7]);
				showDraw({whose: data[1], song: short(data[2]), folder: short(data[3]), difficulty: short(data[4]), hostRole: (data[5] == 'dad') ? 'dad' : 'bf',
					condition: NetworkManager.validCondition(data[6])});
			case "ROOM_SONG_READY":
				if (phase == 'draw') songReadyCame = true;
				else if (!songSender && phase == 'preparing') startSkins();
			case "ROOM_SKINS_READY" if (NetworkManager.isHost):
				otherSkinsReady = true;
			case "LOAD_FAILED" if (drawn != null):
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
			+ hostRole + "|" + winCondition + "|" + (++round));
		waitingEcho = NetworkManager.opponentCan('rounds');
		showDraw(result);
	}

	// Both: the two songs go by in the middle, and stop on the one drawn
	function showDraw(result:{whose:String, song:String, folder:String, difficulty:String, hostRole:String, condition:String}) {
		cancelDraw();
		phase = 'draw';
		drawn = result;
		songSender = (drawn.whose == 'join') ? !NetworkManager.isHost : NetworkManager.isHost;
		timerRunning = false;
		// (what the other one says about the skins can come before the draw is over here: it's kept from now on)
		skinsStarted = false;
		skinTime = skinTotalTime = 0;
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
			if (drawn != result || phase != 'draw' || FlxG.state != this) return;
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
				drawTimer = new FlxTimer().start(NetworkManager.testLog ? 0.2 : 1.6, function(_) {
					if (drawn == result && phase == 'draw' && FlxG.state == this) startPreparing();
				});
				return;
			}
			showCenter(t('room_drawing', 'DRAWING...') + '\n\n' + names[step % names.length].toUpperCase());
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.7);
			drawTimer = new FlxTimer().start(0.06 + step * 0.012, function(_) spin());
		}
		spin();
		refreshTexts();
	}

	// The round didn't go on (the song couldn't be opened...): picking again
	function cancelDraw() {
		if (drawTimer != null) drawTimer.cancel();
		drawTimer = null;
	}

	override public function destroy():Void {
		cancelIncoming();
		cancelDraw();
		drawn = null;
		super.destroy();
	}

	// Nothing of a mod or a skin goes or comes anymore
	function cancelIncoming() {
		#if sys
		ModTransfer.cancelReceiving();
		OnlineSkin.cancelReceiving();
		ModTransfer.cancelSending();
		NetworkManager.cancelFiles();
		#end
	}

	function dropRound() {
		closeOffer();
		cancelIncoming();
		cancelDraw();
		drawn = null;
		transferStage = null;
		comparingFiles = false;
		skinsStarted = false;
	}

	function closeOffer() {
		pendingOffer = null;
		offerInfo = null;
		checkingOffer = false;
		offerAction = null;
		offerFocus = 0;
		offerFiles = null;
		offerArmed = false;
	}

	function newRound() {
		dropRound();
		phase = 'choosing';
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
		if (drawn == null || phase != 'draw') return;
		phase = 'preparing';
		// (whose song it is sees if the other one has it; a song at random is the host's)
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
			var round = drawn;
			sys.thread.Thread.create(function() {
				var list = OnlineGuard.manifest(folder);
				var digest = OnlineGuard.digest(list);
				completed.add(function() {
					if (drawn != round || transferStage != "checking") return;
					hostManifest = list;
					transferTime = 0;
					NetworkManager.send("HAS_SONG|" + clean(song) + "|" + clean(folder) + "|" + digest);
				});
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
		skinTotalTime += elapsed;
		#if sys
		// (files going slowly aren't a game that doesn't answer)
		if (skinMoved != OnlineSkin.moved) {
			skinMoved = OnlineSkin.moved;
			if (skinTotalTime < 240) skinTime = 0;
		}
		#end
		// (a game that doesn't answer about the skins: the match goes on with the songs' own characters)
		if (skinTime > 45) {
			#if sys
			if (!theirSkinDone) OnlineSkin.cancelReceiving();
			if (!mySkinDone) NetworkManager.cancelFiles();
			#end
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
		// Creating the character needs Flixel. Reading its files does not.
		var skin = mySkin;
		var files = OnlineSkin.filesOf(skin);
		var round = drawn;
		sys.thread.Thread.create(function() {
			var manifest = OnlineSkin.manifest(skin.folder, files);
			completed.add(function() {
				if (drawn != round || mySkinDone || !skinsStarted) return;
				if (files.length < 1 || manifest.lines.length != files.length || manifest.bytes > OnlineSkin.MAX_BYTES) {
					NetworkManager.send("SKIN_NONE");
					return;
				}
				mySkinFiles = files;
				NetworkManager.log('offering the skin ' + skin.id + ': ' + files.join(', '));
				NetworkManager.send("SKIN_OFFER|" + clean(skin.id) + "|" + clean(skin.folder) + "|" + Std.int(manifest.bytes) + "|" + manifest.lines.join("|"));
			});
		});
		#else
		NetworkManager.send("SKIN_NONE");
		#end
	}

	function skinMessage(data:Array<String>) {
		if (drawn == null) return;
		switch (data[0]) {
			// the other player's skin
			case "SKIN_NONE":
				theirSkinForMatch = null;
				theirSkinDone = true;
				NetworkManager.send("SKIN_OK");
			case "SKIN_OFFER" if (!theirSkinDone && theirOfferedSkin == null && data.length >= 4):
				var offered:SkinChoice = {id: data[1], folder: data[2]};
				theirOfferedSkin = offered;
				#if sys
				var bytes:Null<Float> = Std.parseFloat(data[3]);
				var lines:Array<String> = data.slice(4);
				if (!OnlineSkin.validId(offered)) {
					theirSkinDone = true;
					NetworkManager.send("SKIN_SKIP");
				} else if (OnlineSkin.isBase(offered.folder)) {
					theirSkinForMatch = offered;
					theirSkinDone = true;
					NetworkManager.send("SKIN_OK");
				} else if (!Math.isFinite(bytes) || bytes < 0 || bytes > OnlineSkin.MAX_BYTES
					|| !ModTransfer.validFolder(offered.folder) || lines.length == 0 || lines.length > backend.IncomingFiles.MAX_FILES) {
					theirSkinDone = true;
					NetworkManager.send("SKIN_SKIP");
				} else {
					var round = drawn;
					sys.thread.Thread.create(function() {
						var same = OnlineSkin.haveSame(offered.folder, lines);
						completed.add(function() {
							if (drawn != round || theirOfferedSkin != offered || theirSkinDone) return;
							if (same) {
								theirSkinForMatch = offered;
								theirSkinDone = true;
								NetworkManager.send("SKIN_OK");
							} else if (OnlineSkin.startReceiving(bytes, lines)) {
								NetworkManager.log('asking for the skin ' + offered.id + ' (' + lines.length + ' files)');
								NetworkManager.send("SKIN_WANT");
							} else {
								theirSkinDone = true;
								NetworkManager.send("SKIN_SKIP");
							}
						});
					});
				}
				#else
				theirSkinDone = true;
				NetworkManager.send("SKIN_SKIP");
				#end
			case "SKIN_DONE" if (!theirSkinDone):
				#if sys
				if (theirOfferedSkin != null && OnlineSkin.finishReceiving()) {
					theirSkinForMatch = {id: theirOfferedSkin.id, folder: OnlineSkin.RECEIVED};
					NetworkManager.log('got the skin ' + theirOfferedSkin.id);
					NetworkManager.send("SKIN_OK");
				} else NetworkManager.send("SKIN_SKIP");
				#end
				theirSkinDone = true;
			case "SKIN_FAILED":
				#if sys OnlineSkin.cancelReceiving(); #end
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
		var index:Int = findSong(drawn.song, drawn.folder);
		if (index < 0) {
			NetworkManager.send("LOAD_FAILED|" + clean(drawn.song));
			showNotice(t('cant_open_mod', "Couldn't open \"{1}\" (is the mod installed?)", [drawn.song]));
			newRound();
			return;
		}
		selectWeekOf(index);
		var diffIndex:Int = -1;
		for (i in 0...Difficulty.list.length)
			if (Difficulty.list[i].toLowerCase() == drawn.difficulty.toLowerCase()) diffIndex = i;
		var diffName:String = diffIndex < 0 ? null : Difficulty.list[diffIndex];
		var result = drawn;
		NetworkManager.winCondition = result.condition;
		setMatchSkins(result.hostRole);
		if (forceLoadSong(index, diffIndex, (result.hostRole == 'dad'), function() {
			NetworkManager.log('asking for ' + result.song + ' (' + diffName + '), won by ' + result.condition);
			NetworkManager.sendLoadSong(result.song, diffIndex, result.hostRole, diffName, songFolders[index], result.condition, PlayState.SONG.vslice == null ? null : clean(PlayState.SONG.vslice.variation));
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
		if (data.length < 4) return;
		var songName:String = data[1];
		var difficulty:Null<Int> = Std.parseInt(data[2]);
		var hostRole:String = (data[3] == 'dad') ? 'dad' : 'bf';
		var diffName:String = (data.length > 4) ? data[4] : "";
		var folder:String = (data.length > 5) ? data[5] : null;
		NetworkManager.winCondition = NetworkManager.validCondition((data.length > 6) ? data[6] : null);

		var index:Int = findSong(songName, folder);
		if (index > -1) selectWeekOf(index);
		// (the host's difficulty by its name: the number could be another one here)
		if (diffName.length > 0) {
			difficulty = -1;
			for (i in 0...Difficulty.list.length)
				if (Difficulty.list[i].toLowerCase() == diffName.toLowerCase()) { difficulty = i; break; }
		}
		if (difficulty == null) difficulty = 0;

		setMatchSkins(hostRole);
		if (index < 0 || !forceLoadSong(index, difficulty, hostRole == 'bf', null, data.length > 7 ? data[7] : null)) {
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
	function forceLoadSong(index:Int, diffIndex:Int, playAsOpponent:Bool, ?onLoaded:Void->Void, ?variation:String):Bool {
		var songName:String = songList[index];
		selectWeekOf(index);

		var formatSong = Paths.formatToSongPath(songName);
		if (diffIndex < 0 || diffIndex >= Difficulty.list.length) return false;
		#if MODS_ALLOWED
		var vslice = backend.PolymodCompat.isPolymod(Mods.currentModDirectory);
		#else
		var vslice = false;
		#end
		var poops:String = Highscore.formatSong(formatSong, diffIndex);
		#if MODS_ALLOWED
		var previous = backend.PolymodCompat.playlistVariation;
		backend.PolymodCompat.playlistVariation = variation;
		#end
		var loaded = false;
		try {
			loaded = Song.loadFromJson(poops, formatSong) != null;
		} catch (e:Dynamic) {
			// Legacy Psych packs sometimes ship just one unlabelled chart.
			if (!vslice && poops != formatSong && !FileSystem.exists(Paths.json('$formatSong/$poops')))
				try loaded = Song.loadFromJson(formatSong, formatSong) != null catch (_:Dynamic) {}
		}
		#if MODS_ALLOWED
		backend.PolymodCompat.playlistVariation = previous;
		#end
		if (!loaded) return false;
		var info:Dynamic = PlayState.SONG.vslice;
		if (variation != null && variation != '' && (info == null || info.variation != variation)) return false;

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
			case "HAS_SONG" if (!songSender && drawn != null && !skinsStarted && data.length >= 2 && data[1] == clean(drawn.song) && (data.length < 3 || data[2] == clean(drawn.folder))):
				var folder:String = (data.length > 2) ? data[2] : null;
				if (findSong(data[1], folder) < 0)
					NetworkManager.send("HAS_SONG_MISSING|" + folder + "|" + (ModTransfer.isDisabled(folder) ? "1" : "0"));
				#if sys
				else if (data.length > 3 && data[3].length == 32 && ModTransfer.validFolder(folder)) {
					// the MD5 of their files: the same here, or which files are here (the other one works out what's different)
					var theirDigest:String = data[3];
					NetworkManager.send("HAS_SONG_CHECKING");
					var round = drawn;
					sys.thread.Thread.create(function() {
						var list = OnlineGuard.manifest(folder);
						var reply = OnlineGuard.digest(list) == theirDigest ? "HAS_SONG_OK"
							: "HAS_SONG_DIFFERENT|" + folder + (list.length > 0 ? "|" + list.join("|") : "");
						completed.add(function() {
							if (round != null && drawn == round && !skinsStarted) NetworkManager.send(reply);
						});
					});
				}
				#end
				else NetworkManager.send("HAS_SONG_OK");
			case "MOD_OFFER_INFO" if (!songSender && drawn != null && data.length >= 4 && data[1] == drawn.folder):
				var scripts:Null<Int> = Std.parseInt(data[2]);
				var scriptBytes:Float = Std.parseFloat(data[3]);
				if (scripts != null && scripts >= 0 && Math.isFinite(scriptBytes) && scriptBytes >= 0)
					offerInfo = {folder: data[1], scripts: scripts, scriptBytes: scriptBytes, paths: data.slice(4)};
			case "MOD_SYNC_OFFER" if (!songSender && pendingOffer == null && !checkingOffer && !ModTransfer.receiving && drawn != null && !skinsStarted):
				// "MOD_SYNC_OFFER|folder|bytes|how many to change|paths to change...|paths to take away..."
				var bytes:Float = data.length > 2 ? Std.parseFloat(data[2]) : Math.NaN;
				var count:Null<Int> = data.length > 3 ? Std.parseInt(data[3]) : null;
				if (drawn.folder != data[1] || !ModTransfer.validFolder(data[1]) || count == null || count < 0 || count > data.length - 4
					|| !Math.isFinite(bytes) || bytes < 0 || bytes > ModTransfer.MAX_BYTES || data.length - 4 > 100000) { NetworkManager.send("MOD_SYNC_DECLINE"); return; }
				var paths:Array<String> = data.slice(4);
				openOffer({folder: data[1], bytes: bytes, files: paths.length, changed: paths.slice(0, count), removed: paths.slice(count)});
			case "MOD_OFFER" if (!songSender && pendingOffer == null && !checkingOffer && !ModTransfer.receiving && drawn != null && !skinsStarted):
				var bytes:Float = data.length > 2 ? Std.parseFloat(data[2]) : Math.NaN;
				var files:Null<Int> = data.length > 3 ? Std.parseInt(data[3]) : null;
				if (drawn.folder != data[1] || !ModTransfer.validFolder(data[1]) || !Math.isFinite(bytes) || bytes > ModTransfer.MAX_BYTES || files == null
					|| (bytes < 0 ? (bytes != -1 || files != 0 #if sys || !ModTransfer.isDisabled(data[1]) #end) : (files < 1 || files > 100000))) {
					NetworkManager.send("MOD_DECLINE");
					return;
				}
				openOffer({folder: data[1], bytes: bytes, files: files});
			case "MOD_DONE" if (!songSender && ModTransfer.receiving):
				#if sys
				// (moving thousands of files takes a moment on a phone: away from the game)
				var install = ModTransfer.takeReceived(data[1]);
				var folder:String = drawn != null ? drawn.folder : data[1];
				var current = drawn;
				function failed() {
					if (drawn != current || current == null) return;
					NetworkManager.send("MOD_FAILED|" + folder);
					newRound();
					showNotice(t('mod_failed', "The mod couldn't be saved."));
				}
				if (install == null) {
					failed();
					return;
				}
				installing = true;
				sys.thread.Thread.create(function() {
					var placed = install.place();
					completed.add(function() {
						installing = false;
						if (!placed || !ModTransfer.activate(install)) {
							failed();
							return;
						}
						loadSongs(); //(with the mod's songs)
						if (drawn != current) return;
						NetworkManager.send("MOD_INSTALLED|" + folder);
						FlxG.sound.play(Paths.sound('confirmMenu'));
					});
				});
				#end
			case "MOD_FAILED" if (!songSender && drawn != null && data[1] == drawn.folder):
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
				#if sys ModTransfer.offerFiles(transferFolder, syncFiles.send, syncFiles.remove); #end
			case "MOD_SYNC_ACCEPT" if (transferStage == "syncOffered" && syncFiles != null):
				transferStage = "sending";
				#if sys ModTransfer.sendFiles(transferFolder, syncFiles.send, data[2] != "noscripts"); #end
				if (data[2] == "noscripts") showNotice(t('mod_no_scripts', "{1} is playing without your mod's scripts.", [NetworkManager.opponentNickname]));
			case "MOD_SYNC_DECLINE" if (transferStage == "syncOffered"):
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
				#if sys ModTransfer.sendFiles(transferFolder, null, data[2] != "noscripts"); #end
				if (data[2] == "noscripts") showNotice(t('mod_no_scripts', "{1} is playing without your mod's scripts.", [NetworkManager.opponentNickname]));
			case "MOD_DECLINE" if (transferStage == "offered"):
				transferStage = null;
				showNotice(t('mod_declined', "{1} didn't want the mod.", [NetworkManager.opponentNickname]));
				newRound();
			case "MOD_INSTALLED" if ((transferStage == "sending" || transferStage == "offered") && data[1] == transferFolder):
				FlxG.sound.play(Paths.sound('confirmMenu'));
				songReady();
			case "MOD_FAILED" if (transferStage != null && data[1] == transferFolder):
				transferStage = null;
				showNotice(t('mod_failed_other', "{1} couldn't save the mod.", [NetworkManager.opponentNickname]));
				newRound();
			default:
		}
	}

	// What the other player offers, to be answered: what it would do here is seen first (on a thread: a file at a time)
	function openOffer(offer:ModOffer) {
		var info = (offerInfo != null && offerInfo.folder == offer.folder) ? offerInfo : null;
		offerInfo = null;
		var decline:String = offer.changed != null ? "MOD_SYNC_DECLINE" : "MOD_DECLINE";
		var paths:Array<String> = offer.changed != null ? offer.changed.concat(offer.removed) : (info != null && info.paths.length > 0 ? info.paths : null);
		if (paths != null) {
			var valid:Bool = paths.length == offer.files;
			for (path in paths)
				if (ModTransfer.safePath(path) == null) valid = false;
			// (what it says it's sending isn't what it's sending, or it goes out of the mod's folder)
			if (!valid) {
				NetworkManager.send(decline);
				newRound();
				showNotice(t('mod_failed', "The mod couldn't be saved."));
				return;
			}
			offer.paths = paths;
			offer.scripts = paths.filter(ModTransfer.isScript).length;
		} else if (info != null) offer.scripts = info.scripts;
		// (a game that said how much of it is scripts can send it without them)
		if (info != null && info.scriptBytes <= offer.bytes) offer.scriptBytes = info.scriptBytes;
		else offer.scriptBytes = -1;

		#if sys
		checkingOffer = true;
		var current = drawn;
		sys.thread.Thread.create(function() {
			var isNew:Map<String, Bool> = [];
			if (offer.changed != null)
				for (path in offer.changed) if (!sys.FileSystem.exists(Paths.mods(offer.folder) + '/' + path)) isNew.set(path, true);
			var noRoom:Bool = offer.bytes > 0 && ModTransfer.lacksSpace(offer.bytes);
			completed.add(function() {
				if (drawn != current || !checkingOffer) return;
				checkingOffer = false;
				offer.isNew = isNew;
				offer.noRoom = noRoom;
				offerFocus = 0;
				pendingOffer = offer;
				FlxG.sound.play(Paths.sound('scrollMenu'));
				NetworkManager.log('offered ' + offer.folder + ': ' + offerActions().join(' '));
			});
		});
		#end
	}

	// The buttons of what's on the screen. The first one is the one ENTER presses: nothing is taken without choosing it
	function offerActions():Array<String> {
		if (offerFiles != null) return (offerFiles.length > OFFER_LINES) ? ['back', 'up', 'down'] : ['back'];
		var actions:Array<String> = ['no'];
		if (pendingOffer.paths != null) actions.push('files');
		if (pendingOffer.noRoom) return actions;
		if (pendingOffer.scripts > 0 && pendingOffer.scriptBytes >= 0) actions.push('noscripts');
		actions.push('yes');
		return actions;
	}

	function offerLabel(action:String):String {
		return switch (action) {
			case 'no': t('offer_no', 'Decline');
			case 'files': t('offer_files', 'See files');
			case 'noscripts': t('offer_noscripts', 'Without scripts');
			case 'up': t('offer_up', 'Up');
			case 'down': t('offer_down', 'Down');
			case 'back': t('offer_back', 'Back');
			default: (pendingOffer.bytes < 0) ? t('offer_enable', 'Turn it on') : t('offer_yes', 'Accept');
		}
	}

	// The scripts first: they're what matters the most to see
	function listOffer():Array<String> {
		var changed:Array<String> = pendingOffer.changed != null ? pendingOffer.changed : pendingOffer.paths;
		var lines:Array<{script:Bool, line:String}> = [];
		function addAll(paths:Array<String>, sign:String->String)
			for (path in paths) {
				var script:Bool = ModTransfer.isScript(path);
				var name:String = path.length > 58 ? '...' + path.substr(path.length - 55) : path;
				lines.push({script: script, line: sign(path) + ' ' + name + (script ? ' [script]' : '')});
			}
		addAll(changed, path -> (pendingOffer.changed == null || pendingOffer.isNew.exists(path)) ? '+' : '~');
		if (pendingOffer.removed != null) addAll(pendingOffer.removed, _ -> '-');
		return [for (l in lines) if (l.script) l.line].concat([for (l in lines) if (!l.script) l.line]);
	}

	// A background tap must never turn into the menu's generic "accept".
	@:keep public function onTouchTap(x:Float, y:Float):Bool {
		if (pendingOffer == null) return false;
		for (button in offerButtons)
			if (offerArmed && button.bg.visible && TouchMenus.under(button.bg, x, y)) offerAction = button.action;
		return true;
	}

	function answerOffer() {
		var action:String = offerAction;
		offerAction = null;
		if (action == null && TouchControls.menuClick(this))
			for (button in offerButtons)
				if (button.bg.visible && FlxG.mouse.overlaps(button.bg)) action = button.action;

		var actions:Array<String> = offerActions();
		offerFocus = Std.int(FlxMath.bound(offerFocus, 0, actions.length - 1));
		if (action == null) {
			var move:Int = (controls.UI_RIGHT_P ? 1 : 0) - (controls.UI_LEFT_P ? 1 : 0);
			if (move != 0 && actions.length > 1) {
				offerFocus = FlxMath.wrap(offerFocus + move, 0, actions.length - 1);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			}
			if (offerFiles != null) {
				if (controls.UI_UP_P || FlxG.mouse.wheel > 0) moveFiles(-3);
				if (controls.UI_DOWN_P || FlxG.mouse.wheel < 0) moveFiles(3);
			}
			if (controls.BACK) action = (offerFiles != null) ? 'back' : 'no';
			else if (controls.ACCEPT) action = actions[offerFocus];
			else if (MultiplayerMenuState.testAcceptMods) action = actions.contains(MultiplayerMenuState.testAnswer) ? MultiplayerMenuState.testAnswer : (actions.contains('yes') ? 'yes' : 'no');
		}
		switch (action) {
			case null:
			case 'files':
				offerFiles = listOffer();
				offerLine = offerFocus = 0;
				FlxG.sound.play(Paths.sound('scrollMenu'));
			case 'back':
				offerFiles = null;
				offerFocus = 0;
				FlxG.sound.play(Paths.sound('cancelMenu'));
			case 'up': moveFiles(-OFFER_LINES);
			case 'down': moveFiles(OFFER_LINES);
			case 'no':
				NetworkManager.send(pendingOffer.changed != null ? "MOD_SYNC_DECLINE" : "MOD_DECLINE");
				FlxG.sound.play(Paths.sound('cancelMenu'));
				newRound();
			default: takeOffer(action != 'noscripts');
		}
	}

	function moveFiles(change:Int)
		offerLine = Std.int(FlxMath.bound(offerLine + change, 0, Math.max(0, offerFiles.length - OFFER_LINES)));

	function takeOffer(scripts:Bool) {
		var offer = pendingOffer;
		closeOffer();
		FlxG.sound.play(Paths.sound('confirmMenu'));
		#if sys
		var bytes:Float = offer.bytes - (scripts ? 0 : offer.scriptBytes);
		var extra:String = scripts ? "" : "|noscripts";
		function taken(paths:Array<String>):Array<String>
			return (scripts || paths == null) ? paths : paths.filter(path -> !ModTransfer.isScript(path));

		if (offer.changed != null) {
			// only some files of a mod that's here (the ones here go to "mods_backup")
			if (ModTransfer.startSync(offer.folder, bytes, taken(offer.removed), taken(offer.changed))) {
				NetworkManager.send("MOD_SYNC_ACCEPT|" + offer.folder + extra);
				return;
			}
			NetworkManager.send("MOD_SYNC_DECLINE");
		} else if (offer.bytes < 0) {
			// already there, turned off
			var enabled:Bool = true;
			try ModTransfer.enable(offer.folder) catch (_:Dynamic) enabled = false;
			if (enabled) {
				loadSongs();
				NetworkManager.send("MOD_INSTALLED|" + offer.folder);
				return;
			}
			NetworkManager.send("MOD_FAILED|" + offer.folder);
		} else {
			// (if it said there are none, none comes)
			var noScripts:Bool = !scripts || offer.scripts == 0;
			if (ModTransfer.startReceiving(offer.folder, bytes, offer.files - (scripts ? 0 : offer.scripts), taken(offer.paths), noScripts)) {
				NetworkManager.send("MOD_ACCEPT|" + offer.folder + extra);
				return;
			}
			NetworkManager.send("MOD_DECLINE");
		}
		showNotice(t('mod_failed', "The mod couldn't be saved."));
		newRound();
		#end
	}

	function offerText():String {
		var offer = pendingOffer;
		if (offerFiles != null) {
			var last:Int = Std.int(Math.min(offerFiles.length, offerLine + OFFER_LINES));
			return t('offer_list', "+ new   ~ replaced   - taken out   ({1} to {2} of {3})", [offerLine + 1, last, offerFiles.length])
				+ '\n\n' + offerFiles.slice(offerLine, last).join('\n');
		}
		if (offer.bytes < 0) return t('mod_enable_offer', "To play this song you need the mod \"{1}\", which you have turned off.", [offer.folder]);

		var text:String;
		if (offer.changed != null) {
			var added:Int = Lambda.count(offer.isNew);
			text = t('mod_sync_offer', "Your copy of the mod \"{1}\" isn't the same as {2}'s.\nTo take theirs: {3} new files, {4} replaced and {5} taken out ({6} MB).\nYours are kept in \"mods_backup\".",
				[offer.folder, NetworkManager.opponentNickname, added, offer.changed.length - added, offer.removed.length, megabytes(offer.bytes)]);
		} else text = t('mod_offer', "{1} wants to send you the mod \"{2}\" to play this song:\n{3} files, {4} MB.",
			[NetworkManager.opponentNickname, offer.folder, offer.files, megabytes(offer.bytes)]);

		if (offer.noRoom) return text + '\n\n' + t('offer_no_room', "There isn't enough free space on this device.");
		text += '\n\n';
		if (offer.scripts == null) text += t('offer_maybe_scripts', "Mods can have scripts, which run on your device: only take them from people you trust.");
		else if (offer.scripts > 0) text += t('offer_scripts', "Scripts among the files: {1}. They run on your device: only take them from people you trust.", [offer.scripts]);
		else text += t('offer_no_scripts', "None of the files is a script.");
		return text;
	}

	static function megabytes(bytes:Float):String
		return Std.string(Math.round(bytes / 1048576 * 10) / 10);

	function updateTransferText(elapsed:Float) {
		var text:String = null;
		if (pendingOffer != null) {
			text = offerText();
		} else if (installing) {
			text = t('mod_saving', "Saving the mod...");
		} else if (ModTransfer.receiving) {
			var percent:Int = (ModTransfer.expectedBytes > 0) ? Std.int(Math.min(100, ModTransfer.receivedBytes / ModTransfer.expectedBytes * 100)) : 0;
			text = t('mod_receiving', "Receiving the mod \"{1}\"... {2}%\n({3} / {4} MB)", [ModTransfer.receivingFolder, percent, megabytes(ModTransfer.receivedBytes), megabytes(ModTransfer.expectedBytes)]);
		} else if (transferStage != null) {
			transferTime += elapsed;
			switch (transferStage) {
				case "checking":
					text = comparingFiles ? t('mod_comparing', "Comparing the mod's files with {1}'s...", [NetworkManager.opponentNickname])
						: t('mod_checking', "Checking if {1} has the song...", [NetworkManager.opponentNickname]);
					if (transferTime > (comparingFiles ? 60 : 8) #if sys && hostManifest != null #end) {
						NetworkManager.send("LOAD_FAILED|" + clean(drawn.song));
						showNotice(t('room_compare_timeout', "File comparison timed out. Please try again."));
						newRound();
						return;
					}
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
		var prompt = pendingOffer != null;
		if (prompt) {
			showingPrefs = prefsBg.visible = prefsText.visible = false;
		}
		transferBg.visible = transferText.visible = text != null;
		var actions:Array<String> = prompt ? offerActions() : null;
		for (i => button in offerButtons) {
			var shown:Bool = prompt && i < actions.length;
			button.bg.visible = button.label.visible = shown;
			if (!shown) continue;
			button.action = actions[i];
			button.bg.x = FlxG.width / 2 + (i - actions.length / 2) * (OFFER_BUTTON + 16) + 8;
			button.label.x = button.bg.x;
			var name:String = offerLabel(button.action);
			if (button.label.text != name) button.label.text = name;
			var color:FlxColor = switch (button.action) {
				case 'no': 0xFF572742;
				case 'yes': 0xFF185046;
				case 'noscripts': 0xFF1F4A66;
				default: 0xFF3A2F5C;
			}
			// (the one ENTER presses is lit)
			button.bg.color = (i == offerFocus) ? FlxColor.interpolate(color, FlxColor.WHITE, 0.3) : color;
		}
		if (text != null && transferText.text != text) {
			transferText.text = text;
			var height = Math.max(150, transferText.height + (prompt ? 130 : 40));
			transferBg.scale.y = height / transferBg.frameHeight;
			transferBg.updateHitbox();
			transferBg.screenCenter();
			transferText.y = transferBg.y + (height - transferText.height - (prompt ? 90 : 0)) / 2;
			for (button in offerButtons) {
				button.bg.y = transferBg.y + height - 90;
				button.label.y = button.bg.y + (button.bg.height - button.label.height) / 2;
			}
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

/** A mod, or some files of one, the other player offers. */
private typedef ModOffer = {
	folder:String,
	bytes:Float, //(-1: it's here, turned off)
	files:Int,
	?changed:Array<String>, //(only for a mod that's here: the files to take, and the ones to take out)
	?removed:Array<String>,
	?paths:Array<String>, //(all of them, if the other game said)
	?scripts:Null<Int>, //(how many are scripts, null if it didn't say)
	?scriptBytes:Float,
	?isNew:Map<String, Bool>,
	?noRoom:Bool
}
