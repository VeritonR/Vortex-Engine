package states.editors;

import haxe.Json;
import flixel.FlxBasic;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.net.FileReference;

import backend.DirectPlay;
import backend.OrderedJson;
import backend.PlayableCharacters;
import backend.VSliceConvert;
import objects.AtlasSprite;
import objects.freeplay.FreeplayDJ;
import states.CharacterSelectState.CharSelectAtlas;
import states.CharacterSelectState.CharSelectSheet;
import states.CharacterSelectState.CharSelectSprite;
import states.editors.content.Prompt;
import states.editors.content.CharSelectFiles;
import states.editors.content.CharSelectFiles.CheckLine;
import states.editors.content.SheetAnimFields;
import states.editors.content.SpritesheetScale;

/**
 * Editor of the players of Character Select ("data/players/(id).json", V-Slice's format), with the menu as it shows them:
 *
 * - Player: its name, its place on the grid (with its icon there), if songs of nobody show up for it, if it can be picked,
 *   the characters it owns and the one that plays the other songs. "New..." makes a player: empty, a copy, or from a Psych character.
 * - Art and GF: how the player and the girlfriend next to it are drawn, a texture atlas or a spritesheet (V-Slice 0.9's
 *   "characterData"), with each animation's prefix picked from the .xml.
 * - DJ: who's on the turntable of the V-Slice Freeplay menu (an atlas or a spritesheet), and where each of its animations is drawn.
 * - The animations of the player, the girlfriend and the DJ can be watched one by one, frame by frame.
 * - Results: what the results screen shows for each rank (the animations, where they are and when they start) and its music.
 * - Merge: the "_merge" file a mod gives a player that's already there (more characters, a name, a place) with.
 * - Check: what works on Vortex, V-Slice 0.8 and V-Slice 0.9. F1 explains the tab that's open.
 *
 * "Save" puts the player's file (as it is otherwise: what the engine doesn't use stays in it), its icon and what only Vortex reads
 * ("data/vortex/players", see PlayableCharacters) into the picked mod.
 * Same idea as P-Slice's Character Select editor.
 */
class CharSelectEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	static inline final VIEW_CHAR_SELECT:Int = 0;
	static inline final VIEW_DJ:Int = 1;
	static inline final VIEW_RESULTS:Int = 2;
	static final VIEW_TABS:Array<String> = ['Player', 'DJ', 'Results'];
	static final TABS:Array<String> = ['Player', 'Art', 'GF', 'DJ', 'Results', 'Icon', 'Merge', 'Check'];

	var playerId:String;
	var player:PlayableCharacter;
	var data:Dynamic;
	var filePath:String;
	var lineBreak:String = '\n'; //(the file's own, kept when it's saved)
	var unsaved:Bool = false;
	var extra:Dynamic = {}; //(what only Vortex reads: "data/vortex/players/(id).json")
	var targetMod:String = ''; //(where "Save" puts it, '' for the mods folder)
	var created:Dynamic = null; //(a new player: {data, extra, mod, fromPsych})
	var upgraded:Bool = false; //(an old "vortexSheet" was made into 0.9's format)

	var view:Int = VIEW_CHAR_SELECT;
	var charSelectScene:FlxTypedGroup<FlxBasic>;
	var djScene:FlxTypedGroup<FlxBasic>;
	var resultsScene:FlxTypedGroup<FlxBasic>;

	var gfSprite:FlxSprite; //(a CharSelectAtlas, or a CharSelectSheet: see the "Player Sheet" tab)
	var playerSprite:FlxSprite;
	var nametag:FlxSprite;
	var icons:FlxTypedGroup<FlxSprite>;
	var playerIcon:FlxSprite;
	var dj:FreeplayDJ;

	var mainBox:PsychUIBox;
	var previewBox:PsychUIBox;
	var statusText:FlxText;
	var helpText:FlxText;

	// The icon (see the "Icon" tab): a new picture waits here until the player is saved, and is shown on the grid meanwhile
	var pendingIcon:openfl.display.BitmapData = null;
	var pendingIconGraphic:flixel.graphics.FlxGraphic = null;
	var pendingIconXml:String = null; //(its animations; null: a still picture)
	var pendingIconName:String = null;
	var iconStatusText:FlxText;
	var iconSaveText:FlxText;
	var iconDialog:states.editors.content.FileDialogHandler;
	var pendingNametag:openfl.display.BitmapData = null; //(a new name card, saved with "Save")
	var pendingNametagGraphic:flixel.graphics.FlxGraphic = null;
	var nametagText:FlxText;

	public function new(?playerId:String, ?created:Dynamic)
	{
		super();
		this.playerId = playerId;
		this.created = created;
	}

	override function create()
	{
		FlxG.mouse.visible = true;
		FlxG.camera.bgColor = FlxColor.BLACK;
		if(FlxG.sound.music != null) FlxG.sound.music.volume = 0;

		// (quiet while the results' music is being listened to)
		var editorMusic:states.editors.content.EditorMusic = new states.editors.content.EditorMusic(1, 10);
		editorMusic.busy = function() return FlxG.sound.music != null && FlxG.sound.music.playing && FlxG.sound.music.volume > 0;
		add(editorMusic);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Character Select Editor", null);
		#end

		PlayableCharacters.clearCache();
		if(playerId == null) playerId = PlayableCharacters.getCurrent().id;
		player = (created != null) ? PlayableCharacters.fromData(playerId, created.data, created.mod, created.extra) : PlayableCharacters.get(playerId);
		if(player == null)
		{
			playerId = PlayableCharacters.DEFAULT;
			player = PlayableCharacters.get(playerId);
		}
		loadData();

		charSelectScene = new FlxTypedGroup<FlxBasic>();
		add(charSelectScene);
		djScene = new FlxTypedGroup<FlxBasic>();
		add(djScene);
		resultsScene = new FlxTypedGroup<FlxBasic>();
		add(resultsScene);

		withPlayerMod(function()
		{
			makeCharSelectScene();
			makeDJScene();
			makeResultsScene();
		});

		statusText = new FlxText(10, FlxG.height - 70, 700, '', 16);
		statusText.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
		statusText.scrollFactor.set();
		add(statusText);

		helpText = new FlxText(10, 10, 620, '', 14);
		helpText.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
		helpText.scrollFactor.set();
		add(helpText);

		makeMainBox();
		makePreviewBox();
		showKinds();
		setView(VIEW_CHAR_SELECT);
		if(created != null)
		{
			unsaved = true;
			if(created.fromPsych == true) iconFromHealthIcon();
		}

		states.editors.content.ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	// ------------------------------------------------------------------------------------------
	// The player's file
	// ------------------------------------------------------------------------------------------

	function loadData():Void
	{
		data = null;
		if(created != null)
		{
			data = created.data;
			extra = (created.extra != null) ? created.extra : {};
			filePath = null;
			targetMod = VSliceConvert.str(created.mod, '');
			if(data.charSelect == null) data.charSelect = {position: 4};
			return;
		}
		targetMod = defaultMod();
		filePath = PlayableCharacters.getFile(playerId);
		#if MODS_ALLOWED
		var own:Dynamic = PlayableCharacters.vortexFile(modRoot(defaultMod()), playerId);
		if(own != null) extra = own;
		#end
		#if sys
		if(filePath != null && sys.FileSystem.exists(filePath))
		{
			try
			{
				// (the file itself, without what other mods add to it with their "_merge" folders: saving would put that in it)
				var raw:String = sys.io.File.getContent(filePath);
				if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
				data = OrderedJson.parse(raw); //(saved again with its fields in the same order)
				lineBreak = (raw.indexOf('\r\n') > -1) ? '\r\n' : '\n';
			}
			catch(e:Dynamic)
			{
				trace('Could not read "$filePath": $e');
			}
		}
		#end

		// the default Boyfriend has no file, one is made the same way V-Slice's is
		if(data == null)
		{
			data = {
				version: '1.0.0',
				name: player.name,
				ownedChars: player.ownedChars.copy(),
				showUnownedChars: player.showUnownedChars,
				unlocked: player.unlocked,
				charSelect: {position: player.position},
				freeplayDJ: player.freeplayDJ,
				results: player.results
			};
			if(player.gfAsset != null) data.charSelect.gf = {assetPath: player.gfAsset, animInfoPath: 'charSelect/gfAnimInfo', visualizer: false};
		}
		if(data.charSelect == null) data.charSelect = {position: player.position};
		upgraded = CharSelectFiles.upgradeSheets(data, extra);
	}

	var gfData(get, never):Dynamic;
	function get_gfData():Dynamic
	{
		if(data.charSelect.gf == null) data.charSelect.gf = {assetPath: '', animInfoPath: '', visualizer: false};
		return data.charSelect.gf;
	}

	// Runs a function with the player's mod as the current one, so its files are found
	function withPlayerMod(func:Void->Void):Void
	{
		var lastMod:String = Mods.currentModDirectory;
		if(player != null && player.mod != null && player.mod.length > 0) Mods.currentModDirectory = player.mod;
		try
		{
			func();
		}
		catch(e:Dynamic)
		{
			trace('Character Select editor: $e');
		}
		Mods.currentModDirectory = lastMod;
	}

	// ------------------------------------------------------------------------------------------
	// What's shown
	// ------------------------------------------------------------------------------------------

	function makeCharSelectScene():Void
	{
		var bg:FlxSprite = new FlxSprite(-153, -140).loadGraphic(Paths.image('charSelect/charSelectBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		charSelectScene.add(bg);

		for (key in ['charSelect/crowd', 'charSelect/charSelectStage'])
		{
			var atlas:FlxAnimate = new FlxAnimate(0, 0);
			atlas.antialiasing = ClientPrefs.data.antialiasing;
			try
			{
				Paths.loadAnimateAtlas(atlas, key);
				atlas.anim.play('', true);
				atlas.anim.loopType = Loop;
			}
			catch(e:Dynamic) {}
			charSelectScene.add(atlas);
		}

		var curtains:FlxSprite = new FlxSprite(-212, -99).loadGraphic(Paths.image('charSelect/curtains'));
		curtains.antialiasing = ClientPrefs.data.antialiasing;

		reloadGF();
		reloadPlayerSprite();
		charSelectScene.add(curtains);

		nametag = new FlxSprite();
		nametag.antialiasing = ClientPrefs.data.antialiasing;
		charSelectScene.add(nametag);
		reloadNametag();

		icons = new FlxTypedGroup<FlxSprite>();
		charSelectScene.add(icons);
		reloadIcons();
	}

	function reloadGF():Void
	{
		if(gfSprite != null)
		{
			charSelectScene.remove(gfSprite, true);
			gfSprite.destroy();
			gfSprite = null;
		}

		var made:PlayableCharacter = edited();
		var sheet:CharSelectSheet = (made.gfSheet != null) ? CharSelectSheet.make(0, 0, made.gfSheet, CharSelectSheet.GF_ROLES) : null;
		if(sheet != null) gfSprite = sheet;
		else
		{
			var key:String = made.gfAsset;
			if(key == null || key.length < 1 || !Paths.fileExists('images/$key/Animation.json', TEXT)) return;
			gfSprite = new CharSelectAtlas(0, 0, key, null, made.gfAtlasAnims, true, made.gfOffsets);
		}
		animated(gfSprite).playAnim('idle', true); //(looped)
		// (behind the player, in front of the stage)
		charSelectScene.insert(Std.int(Math.min(3, charSelectScene.length)), gfSprite);
	}

	function reloadPlayerSprite():Void
	{
		if(playerSprite != null)
		{
			charSelectScene.remove(playerSprite, true);
			playerSprite.destroy();
			playerSprite = null;
		}

		var made:PlayableCharacter = edited();
		var sheet:CharSelectSheet = (made.playerSheet != null) ? CharSelectSheet.make(0, 0, made.playerSheet, CharSelectSheet.PLAYER_ROLES) : null;
		if(sheet != null) playerSprite = sheet;
		else
		{
			var key:String = (made.playerAtlas != null) ? made.playerAtlas : 'charSelect/${playerId}Chill';
			if(!Paths.fileExists('images/$key/Animation.json', TEXT)) return;
			playerSprite = new CharSelectAtlas(0, 0, key, null, made.playerAtlasAnims, false, made.playerOffsets);
		}
		animated(playerSprite).playAnim('idle', true);
		var place:Int = (gfSprite != null) ? charSelectScene.members.indexOf(gfSprite) + 1 : Std.int(Math.min(3, charSelectScene.length));
		charSelectScene.insert(place, playerSprite);
	}

	function reloadNametag():Void
	{
		var graphic:flixel.graphics.FlxGraphic = (pendingNametagGraphic != null) ? pendingNametagGraphic : CharacterSelectState.getNametag(edited());
		nametag.visible = (graphic != null);
		if(graphic == null) return;

		nametag.loadGraphic(graphic);
		nametag.updateHitbox();
		nametag.scale.set(0.77, 0.77);
		nametag.setPosition(1008 - nametag.width / 2, 100 - nametag.height / 2);
	}

	// The grid, with the player's icon on the slot it asks for and locks on the others
	function reloadIcons():Void
	{
		for (icon in icons.members) if(icon != null) icon.destroy();
		icons.clear();

		var slot:Int = slotOf();
		var page:Int = Std.int(slot / CharacterSelectState.SLOTS_PER_PAGE);
		if(pageText != null) pageText.text = 'Page ${page + 1}';
		var first:Int = page * CharacterSelectState.SLOTS_PER_PAGE;
		for (i in first...first + CharacterSelectState.SLOTS_PER_PAGE)
		{
			var icon:FlxSprite = null;
			if(i == slot)
			{
				if(pendingIconGraphic != null) icon = CharacterSelectState.makePixelIcon(pendingIconGraphic, pendingIconXml);
				else withPlayerMod(function() icon = CharacterSelectState.makePlayerIcon(player));
				playerIcon = icon;
			}
			if(icon == null) icon = CharacterSelectState.makeLock(i);

			icon.x += CharacterSelectState.GRID_X + (i % CharacterSelectState.SLOTS_PER_ROW) * CharacterSelectState.ICON_SPREAD_X;
			icon.y += CharacterSelectState.GRID_Y + Math.floor((i - first) / CharacterSelectState.SLOTS_PER_ROW) * CharacterSelectState.ICON_SPREAD_Y;
			icons.add(icon);
		}
	}

	inline function slotOf():Int
		return Std.int(FlxMath.bound(VSliceConvert.num(data.charSelect.position, 0), 0, CharacterSelectState.MAX_SLOTS - 1));

	function makeDJScene():Void
	{
		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, 0xFF20152E);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		djScene.add(bg);

		// what's beyond the edge of the card: on Freeplay the image behind the songs covers it
		var cover:FlxSprite = new FlxSprite(388).makeGraphic(FlxG.width - 388, FlxG.height, FlxColor.TRANSPARENT, true);
		flixel.util.FlxSpriteUtil.drawPolygon(cover, [FlxPoint.get(0, 0), FlxPoint.get(cover.width, 0), FlxPoint.get(cover.width, cover.height), FlxPoint.get(129, cover.height)], 0xFF20152E);
		djScene.add(cover);

		var floorLine:FlxSprite = new FlxSprite(0, 366).makeGraphic(FlxG.width, 2, 0x55FFFFFF);
		djScene.add(floorLine);
		var middleLine:FlxSprite = new FlxSprite(640, 0).makeGraphic(2, FlxG.height, 0x55FFFFFF);
		djScene.add(middleLine);

		reloadCard();
		reloadDJ();
	}

	// The card behind the DJ, as Freeplay shows it (a mod's script for it isn't run here)
	function reloadCard():Void
	{
		cardWait = 0;
		if(djCard != null)
		{
			for (sprite in [djCard.pinkBack, djCard.cardGlow]) FlxTween.cancelTweensOf(sprite);
			djScene.remove(djCard, true);
			djCard.destroy();
			djCard = null;
		}
		djCard = objects.freeplay.FreeplayBackingCard.makeBuiltIn(edited());
		djCard.create();
		djCard.skipIntroTween();
		djCard.introDone();
		FlxTween.cancelTweensOf(djCard.cardGlow);
		djCard.cardGlow.visible = false; //(it flashes when the menu opens)
		djScene.insert(1, djCard);
	}

	// Changes something of the card on the file only Vortex reads ("freeplayCard"), taking it out when there's nothing left on it
	function setCard(field:String, value:Dynamic):Void
	{
		if(extra.freeplayCard == null) extra.freeplayCard = {};
		if(value == null || value == '') Reflect.deleteField(extra.freeplayCard, field);
		else Reflect.setField(extra.freeplayCard, field, value);
		if(Reflect.fields(extra.freeplayCard).length < 1) Reflect.deleteField(extra, 'freeplayCard');
		cardWait = 0.4;
		describeFile();
	}

	function reloadDJ():Void
	{
		if(dj != null)
		{
			djScene.remove(dj, true);
			dj.destroy();
			dj = null;
		}
		if(data.freeplayDJ == null) return;

		// (made with the file being edited: what's changed on it is what the DJ shows)
		var edited:PlayableCharacter = Reflect.copy(player);
		edited.freeplayDJ = data.freeplayDJ;
		dj = new FreeplayDJ(edited);
		dj.editorMode = true;
		var names:Array<String> = dj.animationNames();
		if(names.length > 0) dj.previewAnimation(names.contains('idle') ? 'idle' : names[0], true);
		djScene.add(dj);
	}

	function setView(value:Int):Void
	{
		view = value;
		charSelectScene.visible = charSelectScene.active = (view == VIEW_CHAR_SELECT);
		djScene.visible = djScene.active = (view == VIEW_DJ);
		resultsScene.visible = resultsScene.active = (view == VIEW_RESULTS);
		if(previewBox != null) previewBox.visible = previewBox.active = (view != VIEW_RESULTS && mainBox.visible);
		if(mainBox != null && (view != VIEW_CHAR_SELECT || mainBox.selectedName == 'DJ' || mainBox.selectedName == 'Results'))
			mainBox.selectedName = VIEW_TABS[view];

		if(view == VIEW_RESULTS)
		{
			helpText.text = 'ARROWS: move the selected animation (hold SHIFT for 10) | SPACE: play the screen | R: from the start\n'
				+ 'TAB: switch view | H: hide the boxes | F1: help | CTRL+S: save | ESC: back';
			playResults(false);
		}
		else
		{
			stopResults();
			if(FlxG.sound.music != null) FlxG.sound.music.volume = 0; //(the results' music, if it was played)
			helpText.text = 'UP/DOWN: animation | LEFT/RIGHT: frame (pauses, hold SHIFT for 10) | SPACE: play\n'
				+ 'I/J/K/L: move the animation (hold SHIFT for 10) | TAB: switch view | H: hide the boxes | F1: help | CTRL+S: save | ESC: back';
		}
		reloadPreviewTargets();
	}

	inline function nextView():Void
		setView((view + 1) % 3);

	// ------------------------------------------------------------------------------------------
	// The boxes
	// ------------------------------------------------------------------------------------------

	var playerDropDown:PsychUIDropDownMenu;
	var nameInput:PsychUIInputText;
	var ownedInput:PsychUIInputText;
	var positionStepper:PsychUINumericStepper;
	var pageText:FlxText;
	var unownedCheck:PsychUICheckBox;
	var unlockedCheck:PsychUICheckBox;
	var characterInput:PsychUIInputText;
	var characterText:FlxText;
	var fileText:FlxText;
	var modDropDown:PsychUIDropDownMenu;

	var gfAssetInput:PsychUIInputText;
	var gfAnimInfoInput:PsychUIInputText;
	var visualizerCheck:PsychUICheckBox;

	var djAssetInput:PsychUIInputText;
	var djTextInputs:Array<PsychUIInputText> = [];
	var cardTextsCheck:PsychUICheckBox;
	var cardInputs:Map<String, PsychUIInputText> = [];
	var djCard:objects.freeplay.FreeplayBackingCard;
	var cardWait:Float = 0; //(it's made again a moment after the last change, not on every letter)
	var djOffsetX:PsychUINumericStepper;
	var djOffsetY:PsychUINumericStepper;
	var djGlobalX:PsychUINumericStepper;
	var djGlobalY:PsychUINumericStepper;

	function makeMainBox():Void
	{
		mainBox = new PsychUIBox(FlxG.width - 410, 10, 400, 440, TABS);
		mainBox.scrollFactor.set();
		add(mainBox);

		// ---- Player
		var tab = mainBox.getTab('Player').menu;
		var ids:Array<String> = [for (one in PlayableCharacters.list()) one.id];
		if(!ids.contains(playerId)) ids.push(playerId); //(a new one, not saved yet)
		playerDropDown = new PsychUIDropDownMenu(10, 25, ids, function(index:Int, id:String)
		{
			if(id == playerId) return;
			leaveFor(new CharSelectEditorState(id), function() playerDropDown.selectedLabel = playerId);
		}, 140);
		playerDropDown.selectedLabel = playerId;

		nameInput = new PsychUIInputText(10, 70, 200, VSliceConvert.str(data.name, playerId), 8);
		positionStepper = new PsychUINumericStepper(10, 110, 1, slotOf(), 0, CharacterSelectState.MAX_SLOTS - 1, 0);
		pageText = new FlxText(100, 111, 100, 'Page ${Std.int(slotOf() / CharacterSelectState.SLOTS_PER_PAGE) + 1}');
		unownedCheck = new PsychUICheckBox(10, 140, 'Show songs nobody owns', 200);
		unownedCheck.checked = (data.showUnownedChars == true);
		unlockedCheck = new PsychUICheckBox(10, 165, 'Unlocked', 200);
		unlockedCheck.checked = (data.unlocked != false);
		ownedInput = new PsychUIInputText(10, 210, 380, [for (char in VSliceConvert.list(data.ownedChars)) Std.string(char)].join(', '), 8);
		characterInput = new PsychUIInputText(10, 252, 180, VSliceConvert.str(extra.character, ''), 8);
		characterText = new FlxText(200, 248, 190, '', 8);
		characterText.wordWrap = true;

		var mods:Array<String> = [MODS_FOLDER];
		#if MODS_ALLOWED
		for (mod in Mods.parseList().enabled) if(mod != backend.PolymodCompat.BASE_MOD) mods.push(mod);
		#end
		if(targetMod.length > 0 && !mods.contains(targetMod)) mods.push(targetMod);
		modDropDown = new PsychUIDropDownMenu(10, 297, mods, function(_, mod:String)
		{
			targetMod = (mod == MODS_FOLDER) ? '' : mod;
			describeFile();
			describeIcon();
			if(mergeOwnedInput != null) loadMerge();
		}, 200);
		modDropDown.selectedLabel = (targetMod.length > 0) ? targetMod : MODS_FOLDER;

		tab.add(new FlxText(10, 7, 0, 'Player (id):'));
		tab.add(new FlxText(10, 52, 0, 'Name:'));
		tab.add(new FlxText(10, 92, 0, 'Place on the grid (0 to 8, from 9 on it is on the next pages):'));
		tab.add(pageText);
		tab.add(new FlxText(10, 192, 0, 'Characters it owns (their songs are its songs, separated by commas):'));
		tab.add(new FlxText(10, 234, 0, 'Plays the other songs as (a character, empty: found by itself):'));
		tab.add(new FlxText(10, 279, 0, 'Save into the mod:'));
		tab.add(nameInput);
		tab.add(positionStepper);
		tab.add(unownedCheck);
		tab.add(unlockedCheck);
		tab.add(ownedInput);
		tab.add(characterInput);
		tab.add(characterText);
		tab.add(new PsychUIButton(160, 25, 'Reload', function() leaveFor(new CharSelectEditorState(playerId)), 60));
		tab.add(new PsychUIButton(230, 25, 'New...', openNewPlayer, 70));
		tab.add(new PsychUIButton(10, 327, 'Save', saveFile, 80));
		tab.add(new PsychUIButton(100, 327, 'Save as...', saveAs, 80));
		tab.add(new PsychUIButton(190, 327, 'V-Slice copy of the character', function() saveCharacterCopy(), 180));
		fileText = new FlxText(10, 355, 380, '', 8);
		fileText.wordWrap = true;
		tab.add(fileText);
		tab.add(modDropDown);
		tab.add(playerDropDown);
		describeCharacter();
		describeFile();

		// ---- Icon
		var tab = mainBox.getTab('Icon').menu;
		tab.add(new FlxText(10, 7, 380, 'Icon on the grid and in Freeplay (V-Slice\'s pixel icon):'));
		iconStatusText = new FlxText(10, 27, 380, '', 8);
		iconStatusText.wordWrap = true;
		tab.add(iconStatusText);
		tab.add(new PsychUIButton(10, 100, 'Load image...', loadIconImage, 100));
		tab.add(new PsychUIButton(120, 100, 'From health icon', iconFromHealthIcon, 110));
		tab.add(new FlxText(10, 132, 0, 'Play its animation (animated icons):'));
		tab.add(new PsychUIButton(10, 147, 'Idle', function() playIconAnim('idle'), 60));
		tab.add(new PsychUIButton(80, 147, 'Confirm', function() playIconAnim('confirm'), 70));
		iconSaveText = new FlxText(10, 182, 380, '', 8);
		iconSaveText.wordWrap = true;
		tab.add(iconSaveText);
		var iconHelp:FlxText = new FlxText(10, 232, 380, 'A .png, with its .xml next to it for an animated icon (animations "idle", "confirm" and "confirm-hold", '
			+ 'like the base game\'s, 50x50 frames). "Save" puts it where V-Slice looks for it (images/freeplay/icons/' + playerId + 'pixel.png), '
			+ 'so it works there too. V-Slice draws it twice as big, and shows no icon for a player that has none (Vortex shows its health icon).', 8);
		iconHelp.wordWrap = true;
		tab.add(iconHelp);
		describeIcon();

		tab.add(new FlxText(10, 305, 380, 'Name card (its name, a picture, at the top right of Character Select):'));
		tab.add(new PsychUIButton(10, 322, 'Load image...', loadNametagImage, 100));
		nametagText = new FlxText(10, 352, 380, '', 8);
		nametagText.wordWrap = true;
		tab.add(nametagText);
		describeNametag();

		makeArtTab();
		makeGFTab();
		makeDJTab();
		makeResultsTab();
		makeMergeTab();
		makeCheckTab();
	}

	// ------------------------------------------------------------------------------------------
	// Character Select art: a texture atlas, or a spritesheet as V-Slice 0.9 has it ("characterData")
	// ------------------------------------------------------------------------------------------

	static final KINDS:Array<String> = ['Texture atlas', 'Spritesheet (.xml)'];

	var playerArtFields:SheetAnimFields;
	var gfArtFields:SheetAnimFields;
	var djSheetFields:SheetAnimFields;
	var playerKindDropDown:PsychUIDropDownMenu;
	var gfKindDropDown:PsychUIDropDownMenu;
	var djKindDropDown:PsychUIDropDownMenu;
	var playerAtlasInput:PsychUIInputText;
	var playerAtlasParts:Array<FlxSprite> = [];
	var gfAtlasParts:Array<FlxSprite> = [];
	var playerScaleStepper:PsychUINumericStepper;
	var gfScaleStepper:PsychUINumericStepper;
	var playerScaleParts:Array<FlxSprite> = [];
	var gfScaleParts:Array<FlxSprite> = [];
	var artText:FlxText;

	// The "characterData" of the player or of its girlfriend, made (a spritesheet) when asked to
	function artData(gf:Bool, make:Bool):Dynamic
	{
		var owner:Dynamic = gf ? ((make || data.charSelect.gf != null) ? gfData : null) : data.charSelect;
		if(owner == null) return null;
		if(owner.characterData == null && make) owner.characterData = OrderedJson.ordered({assetPath: '', renderType: 'sparrow', animations: []}, CharSelectFiles.ART_ORDER);
		return Reflect.isObject(owner.characterData) ? owner.characterData : null;
	}

	function isSheet(gf:Bool):Bool
	{
		var art:Dynamic = artData(gf, false);
		return art != null && VSliceConvert.str(art.renderType, 'animateatlas') == 'sparrow';
	}

	function setKind(gf:Bool, sheet:Bool):Void
	{
		if(sheet == isSheet(gf)) return;
		if(sheet) artData(gf, true).renderType = 'sparrow';
		// (back to a texture atlas at the usual place, which needs no "characterData": the file is one V-Slice 0.8 loads again)
		else Reflect.deleteField(gf ? data.charSelect.gf : data.charSelect, 'characterData');
		if(!gf && playerAtlasInput != null) playerAtlasInput.text = '';
		(gf ? gfArtFields : playerArtFields).refresh();
		unsaved = true;
		showKinds();
		reloadArt();
	}

	function showKinds():Void
	{
		var playerSheet:Bool = isSheet(false);
		playerArtFields.visible = playerSheet;
		for (part in playerAtlasParts) part.visible = part.active = !playerSheet;
		for (part in playerScaleParts) part.visible = part.active = playerSheet;
		playerKindDropDown.selectedLabel = KINDS[playerSheet ? 1 : 0];
		var gfSheet:Bool = isSheet(true);
		gfArtFields.visible = gfSheet;
		for (part in gfAtlasParts) part.visible = part.active = !gfSheet;
		for (part in gfScaleParts) part.visible = part.active = gfSheet;
		gfKindDropDown.selectedLabel = KINDS[gfSheet ? 1 : 0];
		var djSheet:Bool = (data.freeplayDJ != null && VSliceConvert.str(data.freeplayDJ.renderType, 'animateatlas') == 'sparrow');
		djSheetFields.visible = djSheet;
		djKindDropDown.selectedLabel = KINDS[djSheet ? 1 : 0];
	}

	function reloadArt():Void
	{
		withPlayerMod(function()
		{
			reloadGF();
			reloadPlayerSprite();
			reloadPreviewTargets();
		});
	}

	function makeSheetFields(tab:FlxSpriteGroup, y:Float, gf:Bool):SheetAnimFields
	{
		var fields:SheetAnimFields = new SheetAnimFields(tab, y, function(make:Bool) return artData(gf, make), gf ? CharSelectFiles.GF_ANIMS : CharSelectFiles.PLAYER_ANIMS);
		fields.withMod = withPlayerMod;
		fields.onChanged = function() unsaved = true;
		fields.onReload = reloadArt;
		fields.onPicked = function(name:String) previewEdited(fields, name, gf ? 'Girlfriend' : 'Player', CharSelectSheet.roleOf09(name, gf));
		fields.onOffset = function(name:String, offsets:Array<Float>)
		{
			var sprite:CharSelectSheet = Std.downcast(gf ? gfSprite : playerSprite, CharSelectSheet);
			var role:String = CharSelectSheet.roleOf09(name, gf);
			if(sprite != null && role != null) sprite.setAnimOffset(role, offsets[0], offsets[1]);
		}
		fields.readPrefixes(); //(again: now with the player's mod, where its .xml is)
		return fields;
	}

	function makeScaleStepper(tab:FlxSpriteGroup, y:Float, gf:Bool):PsychUINumericStepper
	{
		var field:String = gf ? 'gfScale' : 'playerScale';
		var parts:Array<FlxSprite> = gf ? gfScaleParts : playerScaleParts;
		function add(part:FlxSprite)
		{
			parts.push(part);
			tab.add(part);
		}
		add(new FlxText(10, y, 0, 'Size (Vortex only):'));
		var stepper:PsychUINumericStepper = new PsychUINumericStepper(10, y + 15, 0.05, VSliceConvert.num(Reflect.field(extra, field), 1), 0.05, 10, 2, 60);
		stepper.onValueChange = function()
		{
			if(stepper.value == 1) Reflect.deleteField(extra, field);
			else Reflect.setField(extra, field, stepper.value);
			unsaved = true;
			reloadArt();
		}
		add(new PsychUIButton(80, y + 12, 'Copy at this size', function() copyAtSize(gf), 110));
		add(new PsychUIButton(200, y + 12, 'Reload', function()
		{
			(gf ? gfArtFields : playerArtFields).readPrefixes();
			reloadArt();
		}, 60));
		add(stepper);
		return stepper;
	}

	function makeArtTab():Void
	{
		var tab = mainBox.getTab('Art').menu;
		tab.add(new FlxText(10, 7, 0, 'How the player is drawn on Character Select:'));

		var atlas:Dynamic = artData(false, false);
		var atlasText:FlxText = new FlxText(10, 57, 380, 'Texture atlas folder (inside "images"; empty: "charSelect/${playerId}Chill", '
			+ 'where V-Slice 0.8 looks for it):', 8);
		atlasText.wordWrap = true;
		playerAtlasInput = new PsychUIInputText(10, 85, 280, (atlas != null && !isSheet(false)) ? VSliceConvert.str(atlas.assetPath, '') : '', 8);
		playerAtlasInput.onChange = function(_, text:String)
		{
			text = text.trim();
			if(text.length > 0)
			{
				// (0.9's "characterData" of a texture atlas somewhere else: its animations are its frame labels)
				var art:Dynamic = artData(false, true);
				art.assetPath = text;
				art.renderType = 'animateatlas';
				if(VSliceConvert.list(art.animations).length < 1) Reflect.deleteField(art, 'animations');
			}
			else if(artData(false, false) != null) Reflect.deleteField(data.charSelect, 'characterData');
			unsaved = true;
		}
		var atlasReload:PsychUIButton = new PsychUIButton(10, 110, 'Reload', reloadArt, 60);
		playerAtlasParts = [atlasText, playerAtlasInput, atlasReload];
		for (part in playerAtlasParts) tab.add(part);

		playerArtFields = makeSheetFields(tab, 55, false);
		playerScaleStepper = makeScaleStepper(tab, 330, false);
		artText = new FlxText(10, 370, 380, 'A spritesheet works on Vortex and V-Slice 0.9; V-Slice 0.8 only shows texture atlases here. '
			+ 'Move the animation that is playing with I/J/K/L.', 8);
		artText.wordWrap = true;
		tab.add(artText);

		playerKindDropDown = new PsychUIDropDownMenu(10, 25, KINDS, function(index:Int, _) setKind(false, index == 1), 150);
		tab.add(playerKindDropDown);
	}

	function makeGFTab():Void
	{
		var tab = mainBox.getTab('GF').menu;
		tab.add(new FlxText(10, 7, 0, 'How the girlfriend next to it is drawn:'));

		var gf:Dynamic = data.charSelect.gf; //(not made by just looking at it)
		gfAssetInput = new PsychUIInputText(10, 72, 280, (gf != null) ? VSliceConvert.str(gf.assetPath, '') : '', 8);
		gfAnimInfoInput = new PsychUIInputText(10, 112, 280, (gf != null) ? VSliceConvert.str(gf.animInfoPath, '') : '', 8);
		var assetText:FlxText = new FlxText(10, 57, 0, 'Texture atlas folder (inside "images", empty: nobody):');
		var infoText:FlxText = new FlxText(10, 97, 0, 'Animation info folder (In.txt and Out.txt):');
		var gfReload:PsychUIButton = new PsychUIButton(10, 135, 'Reload GF', reloadArt);
		gfAtlasParts = [assetText, infoText, gfAssetInput, gfAnimInfoInput, gfReload];
		for (part in gfAtlasParts) tab.add(part);

		gfArtFields = makeSheetFields(tab, 55, true);
		gfScaleStepper = makeScaleStepper(tab, 330, true);
		visualizerCheck = new PsychUICheckBox(10, 375, 'Visualizer (her speakers follow the music)', 250);
		visualizerCheck.checked = (data.charSelect.gf != null && data.charSelect.gf.visualizer == true);
		tab.add(visualizerCheck);

		gfKindDropDown = new PsychUIDropDownMenu(10, 25, KINDS, function(index:Int, _) setKind(true, index == 1), 150);
		tab.add(gfKindDropDown);
	}

	function makeDJTab():Void
	{
		var tab = mainBox.getTab('DJ').menu;
		var djData:Dynamic = data.freeplayDJ;
		djAssetInput = new PsychUIInputText(10, 30, 280, (djData != null) ? VSliceConvert.str(djData.assetPath, '') : '', 8);
		tab.add(new FlxText(10, 12, 0, 'Its texture atlas folder, or its image (inside "images"):'));
		tab.add(djAssetInput);

		for (i in 0...3)
		{
			var field:String = 'text${i + 1}';
			var input:PsychUIInputText = new PsychUIInputText(10 + i * 95, 75, 85, (djData != null) ? VSliceConvert.str(Reflect.field(djData, field), '') : '', 8);
			djTextInputs.push(input);
			tab.add(input);
		}
		tab.add(new FlxText(10, 57, 0, 'Texts behind the DJ:'));

		// (V-Slice's cards are scripts, and only Boyfriend's has the texts: these are Vortex's)
		var card:Dynamic = Reflect.isObject(extra.freeplayCard) ? extra.freeplayCard : null;
		tab.add(new FlxText(225, 102, 0, 'The card behind it (Vortex):'));
		cardTextsCheck = new PsychUICheckBox(225, 117, 'Show the texts', 120);
		cardTextsCheck.checked = objects.freeplay.FreeplayBackingCard.showsTexts(edited());
		tab.add(cardTextsCheck);
		tab.add(new FlxText(225, 140, 0, 'Colors: card, bar, texts'));
		tab.add(new FlxText(225, 175, 0, 'Its image (inside "images"):'));
		for (i => field in ['color', 'barColor', 'textColor', 'image'])
		{
			var input:PsychUIInputText = (field == 'image') ? new PsychUIInputText(225, 190, 160, '', 8) : new PsychUIInputText(225 + i * 55, 155, 50, '', 8);
			input.text = (card != null) ? VSliceConvert.str(Reflect.field(card, field), '') : '';
			cardInputs.set(field, input);
			tab.add(input);
		}

		var global:Array<Float> = (djData != null) ? VSliceConvert.pair(djData.offsets, 0, 0) : [0, 0];
		djGlobalX = new PsychUINumericStepper(10, 120, 1, global[0], -9999, 9999, 0, 70);
		djGlobalY = new PsychUINumericStepper(90, 120, 1, global[1], -9999, 9999, 0, 70);
		tab.add(new FlxText(10, 102, 0, 'Offsets of the DJ (all of its animations):'));
		tab.add(djGlobalX);
		tab.add(djGlobalY);

		djOffsetX = new PsychUINumericStepper(10, 165, 1, 0, -9999, 9999, 0, 70);
		djOffsetY = new PsychUINumericStepper(90, 165, 1, 0, -9999, 9999, 0, 70);
		tab.add(new FlxText(10, 147, 0, 'Offsets of this animation (I/J/K/L):'));
		tab.add(djOffsetX);
		tab.add(djOffsetY);

		var djReload:PsychUIButton = new PsychUIButton(10, 197, 'Reload DJ', function()
		{
			djSheetFields.readPrefixes();
			withPlayerMod(function()
			{
				reloadCard();
				reloadDJ();
				reloadPreviewTargets();
			});
		});
		tab.add(djReload);
		if(djData == null) tab.add(new FlxText(10, 183, 210, 'No DJ yet: write its image above.'));

		djSheetFields = new SheetAnimFields(tab, 225, function(make:Bool) return make ? this.djData() : data.freeplayDJ, CharSelectFiles.DJ_ANIMS, false, false, false);
		djSheetFields.withMod = withPlayerMod;
		djSheetFields.readPrefixes();
		djSheetFields.onChanged = function() unsaved = true;
		djSheetFields.onPicked = function(name:String) previewEdited(djSheetFields, name, 'Freeplay DJ', name);
		djSheetFields.onReload = function() withPlayerMod(function()
		{
			reloadDJ();
			reloadPreviewTargets();
		});

		djKindDropDown = new PsychUIDropDownMenu(240, 6, KINDS, function(index:Int, _)
		{
			if(index == 1) this.djData().renderType = 'sparrow';
			else if(data.freeplayDJ != null) Reflect.deleteField(data.freeplayDJ, 'renderType');
			unsaved = true;
			showKinds();
			djSheetFields.readPrefixes();
		}, 150);
		tab.add(djKindDropDown);
	}

	// Makes a copy of the spritesheet at the size it's shown at: V-Slice has no size for them, the copy is that big there too
	public function copyAtSize(gf:Bool):Void
	{
		#if sys
		var art:Dynamic = artData(gf, false);
		var scale:Float = VSliceConvert.num(Reflect.field(extra, gf ? 'gfScale' : 'playerScale'), 1);
		if(art == null || !isSheet(gf))
		{
			artText.text = 'Only a spritesheet can be copied at a size.';
			return;
		}
		if(scale == 1)
		{
			artText.text = 'It\'s already at its own size (1).';
			return;
		}
		var key:String = VSliceConvert.stripLibrary(VSliceConvert.str(art.assetPath, ''));
		var pngPath:String = null;
		var xmlText:String = null;
		withPlayerMod(function()
		{
			pngPath = Paths.getPath('images/$key.png', IMAGE);
			xmlText = Paths.getTextFromFile('images/$key.xml');
		});
		if(pngPath == null || !sys.FileSystem.exists(pngPath) || xmlText == null)
		{
			artText.text = 'images/$key.png or its .xml was not found.';
			return;
		}
		var newKey:String = key + '-' + Std.string(Math.round(scale * 100));
		var folder:String = modRoot(targetMod) + 'images/' + haxe.io.Path.directory(newKey);
		var made = SpritesheetScale.scale(pngPath, xmlText, scale);
		if(made == null)
		{
			artText.text = 'Could not make the copy.';
			return;
		}
		ask('Make a copy at ${scale}x?\n' + shortPath(modRoot(targetMod) + 'images/$newKey.png'), function()
		{
			if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
			sys.io.File.saveBytes(modRoot(targetMod) + 'images/$newKey.png', made.png);
			sys.io.File.saveContent(modRoot(targetMod) + 'images/$newKey.xml', made.xml);
			// (the offsets stay: they're pixels of the screen, and the copy at its own size has its corner where the scaled one had it)
			art.assetPath = newKey;
			Reflect.deleteField(extra, gf ? 'gfScale' : 'playerScale');
			(gf ? gfScaleStepper : playerScaleStepper).value = 1;
			(gf ? gfArtFields : playerArtFields).refresh();
			unsaved = true;
			artText.text = 'Made images/$newKey.png, the player uses it now. Save to keep it.';
			reloadArt();
		});
		#end
	}

	// ------------------------------------------------------------------------------------------
	// "_merge": a mod gives a player that's already there characters (and their songs), a name or a place
	// ------------------------------------------------------------------------------------------

	var mergePlayerDropDown:PsychUIDropDownMenu;
	var mergeOwnedInput:PsychUIInputText;
	var mergeNameInput:PsychUIInputText;
	var mergePositionCheck:PsychUICheckBox;
	var mergePositionStepper:PsychUINumericStepper;
	var mergeText:FlxText;
	var mergePlayer:String = PlayableCharacters.DEFAULT;

	function makeMergeTab():Void
	{
		var tab = mainBox.getTab('Merge').menu;
		var intro:FlxText = new FlxText(10, 7, 380, 'A mod can give a player that\'s already there (Boyfriend, Pico...) more characters, and so their songs, '
			+ 'without replacing its file: a "_merge" file, like V-Slice mods do. It\'s saved in the mod picked on the Player tab.', 8);
		intro.wordWrap = true;
		tab.add(intro);

		tab.add(new FlxText(10, 47, 0, 'Player to change:'));
		mergeOwnedInput = new PsychUIInputText(10, 102, 380, '', 8);
		tab.add(new FlxText(10, 85, 0, 'Characters it gets (separated by commas):'));
		mergeNameInput = new PsychUIInputText(10, 142, 200, '', 8);
		tab.add(new FlxText(10, 125, 0, 'New name (optional):'));
		mergePositionCheck = new PsychUICheckBox(10, 167, 'Move it to the place:', 120);
		mergePositionStepper = new PsychUINumericStepper(150, 167, 1, 4, 0, CharacterSelectState.MAX_SLOTS - 1, 0);
		tab.add(new PsychUIButton(10, 197, 'Save merge', function() saveMerge(true), 90));
		tab.add(new PsychUIButton(110, 197, 'Delete merge', function() deleteMerge(true), 90));
		tab.add(new PsychUIButton(210, 197, 'Add this player', function()
		{
			var owned:Array<String> = [for (char in mergeOwnedInput.text.split(',')) if(char.trim().length > 0) char.trim()];
			for (char in VSliceConvert.list(data.ownedChars)) if(!owned.contains(Std.string(char))) owned.push(Std.string(char));
			mergeOwnedInput.text = owned.join(', ');
		}, 110));
		mergeText = new FlxText(10, 227, 380, '', 8);
		mergeText.wordWrap = true;
		tab.add(mergeText);
		tab.add(mergeOwnedInput);
		tab.add(mergeNameInput);
		tab.add(mergePositionCheck);
		tab.add(mergePositionStepper);

		var ids:Array<String> = [for (one in PlayableCharacters.list()) if(one.id != playerId) one.id];
		if(ids.length < 1) ids = [PlayableCharacters.DEFAULT];
		mergePlayer = ids.contains(PlayableCharacters.DEFAULT) ? PlayableCharacters.DEFAULT : ids[0];
		mergePlayerDropDown = new PsychUIDropDownMenu(10, 62, ids, function(_, id:String)
		{
			mergePlayer = id;
			loadMerge();
		}, 140);
		mergePlayerDropDown.selectedLabel = mergePlayer;
		tab.add(mergePlayerDropDown);
		loadMerge();
	}

	inline function mergePath():String
		return modRoot(targetMod) + '_merge/data/players/$mergePlayer.json';

	function loadMerge():Void
	{
		var found = CharSelectFiles.readMerge('');
		#if sys
		if(targetMod.length > 0 && sys.FileSystem.exists(mergePath())) found = CharSelectFiles.readMerge(sys.io.File.getContent(mergePath()));
		#end
		mergeOwnedInput.text = found.owned.join(', ');
		mergeNameInput.text = (found.name != null) ? found.name : '';
		mergePositionCheck.checked = (found.position != null);
		mergePositionStepper.value = (found.position != null) ? found.position : 4;
		describeMerge(found.others);
	}

	function mergeFileText():String
	{
		var owned:Array<String> = [for (char in mergeOwnedInput.text.split(',')) if(char.trim().length > 0) char.trim()];
		var list:Array<Dynamic> = CharSelectFiles.mergeOperations(owned, mergeNameInput.text.trim(), mergePositionCheck.checked ? Std.int(mergePositionStepper.value) : null);
		return OrderedJson.stringify(list);
	}

	function describeMerge(others:Int = 0):Void
	{
		if(mergeText == null) return;
		var lines:Array<String> = [];
		if(targetMod.length < 1) lines.push('Pick a mod on the Player tab: only a mod\'s "_merge" folder is read.');
		else lines.push('File: ' + shortPath(mergePath()));
		var owners:Array<String> = backend.PolymodMerge.patchOwners('data/players/$mergePlayer.json');
		lines.push('Mods that change "$mergePlayer" now: ' + ((owners.length > 0) ? owners.join(', ') : 'none'));
		if(others > 0) lines.push('(the file has $others more changes this tab doesn\'t show: they\'re lost when it\'s saved here)');
		lines.push('');
		lines.push(mergeFileText());
		mergeText.text = lines.join('\n');
	}

	/**
	 * Writes the "_merge" file of the player picked on the Merge tab into the mod picked on the Player tab.
	 */
	public function saveMerge(confirm:Bool = true):Void
	{
		#if sys
		if(targetMod.length < 1)
		{
			describeMerge();
			return;
		}
		var text:String = mergeFileText();
		if(text.trim() == '[]')
		{
			mergeText.text = 'Nothing to save: write the characters it gets, a name or a place.';
			return;
		}
		function write()
		{
			var path:String = mergePath();
			var folder:String = haxe.io.Path.directory(path);
			if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
			sys.io.File.saveContent(path, text);
			forgetPlayers();
			describeMerge();
			mergeText.text = 'Saved.\n' + mergeText.text;
		}
		if(confirm) ask('Save the merge of "$mergePlayer"?\n' + shortPath(mergePath()), write);
		else write();
		#end
	}

	public function deleteMerge(confirm:Bool = true):Void
	{
		#if sys
		if(targetMod.length < 1 || !sys.FileSystem.exists(mergePath())) return;
		function remove()
		{
			sys.FileSystem.deleteFile(mergePath());
			forgetPlayers();
			loadMerge();
		}
		if(confirm) ask('Delete the merge of "$mergePlayer"?\n' + shortPath(mergePath()), remove);
		else remove();
		#end
	}

	// The players and the "_merge" files are read again the next time
	function forgetPlayers():Void
	{
		backend.PolymodMerge.clearCache();
		PlayableCharacters.clearCache();
	}

	// ------------------------------------------------------------------------------------------
	// What works where
	// ------------------------------------------------------------------------------------------

	var checkText:FlxText;

	function makeCheckTab():Void
	{
		var tab = mainBox.getTab('Check').menu;
		tab.add(new PsychUIButton(10, 7, 'Check again', runChecks, 90));
		var legend:FlxText = new FlxText(110, 7, 280, 'What this player has and lacks, on Vortex and on V-Slice 0.8 and 0.9 ("--": not needed there).', 8);
		legend.wordWrap = true;
		tab.add(legend);
		checkText = new FlxText(10, 37, 380, '', 8);
		checkText.wordWrap = true;
		tab.add(checkText);
		runChecks();
	}

	public var checkLines(default, null):Array<CheckLine> = [];

	public function runChecks():Void
	{
		var made:PlayableCharacter = edited();
		var main:String = null;
		withPlayerMod(function() main = PlayableCharacters.getMainCharacter(made));
		checkLines = [];
		withPlayerMod(function()
		{
			checkLines = CharSelectFiles.check(playerId, data, extra, main, function(path:String) return Paths.fileExists(path, TEXT),
				backend.PolymodMerge.patchOwners('data/players/$playerId.json'));
		});
		// (what's made on the Icon tab and not saved yet counts: "Save" writes it)
		for (line in checkLines)
		{
			var pending:Bool = (line.what == 'Pixel icon' && pendingIcon != null) || (line.what == 'Name on Character Select' && pendingNametag != null);
			if(!pending) continue;
			line.vortex = line.v08 = line.v09 = 'OK';
			line.why = 'A new one, written by "Save".';
		}
		if(checkText == null) return;
		checkText.text = [for (line in checkLines) '${line.what}: Vortex ${line.vortex} | 0.8 ${line.v08} | 0.9 ${line.v09}\n   ${line.why}'].join('\n');
	}

	static inline function animated(sprite:FlxSprite):CharSelectSprite
		return cast sprite;

	// Which sprite is being previewed, and its animation
	var previewTargets:Array<String> = [];
	var previewTarget:String = null;
	var previewAnims:Array<String> = [];
	var previewAnim:Int = 0;
	var targetDropDown:PsychUIDropDownMenu;
	var animDropDown:PsychUIDropDownMenu;

	function makePreviewBox():Void
	{
		previewBox = new PsychUIBox(FlxG.width - 320, 460, 310, 110, ['Animation preview']);
		previewBox.scrollFactor.set();
		add(previewBox);

		var tab = previewBox.getTab('Animation preview').menu;
		targetDropDown = new PsychUIDropDownMenu(10, 25, [''], function(_, name:String) selectTarget(name), 120);
		animDropDown = new PsychUIDropDownMenu(150, 25, [''], function(index:Int, _) selectAnim(index, true), 140);
		var playButton:PsychUIButton = new PsychUIButton(10, 55, 'Play', function() playPreview());
		tab.add(new FlxText(10, 7, 0, 'Sprite:'));
		tab.add(new FlxText(150, 7, 0, 'Animation:'));
		tab.add(playButton);
		tab.add(animDropDown);
		tab.add(targetDropDown);
	}

	function reloadPreviewTargets():Void
	{
		if(targetDropDown == null) return;

		previewTargets = [];
		if(view == VIEW_CHAR_SELECT)
		{
			if(playerSprite != null) previewTargets.push('Player');
			if(gfSprite != null) previewTargets.push('Girlfriend');
		}
		else if(dj != null) previewTargets.push('Freeplay DJ');

		targetDropDown.list = (previewTargets.length > 0) ? previewTargets : ['(nothing)'];
		var keep:String = previewTargets.contains(previewTarget) ? previewTarget : previewTargets[0];
		targetDropDown.selectedLabel = (keep != null) ? keep : '(nothing)';
		selectTarget(keep);
	}

	function selectTarget(name:String):Void
	{
		previewTarget = previewTargets.contains(name) ? name : null;
		previewAnims = [];
		switch(previewTarget)
		{
			case 'Player': previewAnims = spriteAnims(playerSprite);
			case 'Girlfriend': previewAnims = spriteAnims(gfSprite);
			case 'Freeplay DJ': previewAnims = dj.animationNames();
			default:
		}
		previewAnims.sort(Reflect.compare);
		animDropDown.list = (previewAnims.length > 0) ? previewAnims : ['(none)'];
		var idle:Int = previewAnims.indexOf('idle');
		selectAnim((idle > -1) ? idle : 0, true);
	}

	// Plays the animation that's being edited, if it's there (one with no prefix isn't), and leaves its fields on it
	function previewEdited(fields:SheetAnimFields, name:String, target:String, anim:String):Void
	{
		if(targetDropDown == null || !previewTargets.contains(target)) return;
		if(previewTarget != target)
		{
			targetDropDown.selectedLabel = target;
			selectTarget(target);
		}
		var index:Int = previewAnims.indexOf(anim);
		if(index > -1) selectAnim(index, true);
		fields.select(name);
	}

	static function spriteAnims(sprite:FlxSprite):Array<String>
	{
		if(sprite == null) return [];
		var atlas:CharSelectAtlas = Std.downcast(sprite, CharSelectAtlas);
		if(atlas == null) return sprite.animation.getNameList();
		@:privateAccess
		return [for (name in atlas.anim.animsMap.keys()) name];
	}

	function selectAnim(index:Int, play:Bool):Void
	{
		if(previewAnims.length < 1) return;
		previewAnim = FlxMath.wrap(index, 0, previewAnims.length - 1);
		animDropDown.selectedLabel = previewAnims[previewAnim];
		if(previewTarget == 'Freeplay DJ')
		{
			var offset:Array<Float> = dj.getAnimationOffset(previewAnims[previewAnim]);
			djOffsetX.value = offset[0];
			djOffsetY.value = offset[1];
			if(djSheetFields != null && djSheetFields.visible) djSheetFields.select(previewAnims[previewAnim]);
		}
		var fields:SheetAnimFields = previewFields();
		if(fields != null) fields.select(name09(previewAnims[previewAnim], previewTarget == 'Girlfriend'));
		if(play) playPreview();
	}

	function playPreview():Void
	{
		if(previewAnims.length < 1) return;
		var name:String = previewAnims[previewAnim];
		var loop:Bool = (name == 'idle'); //(the menus play it again and again)
		switch(previewTarget)
		{
			case 'Player': animated(playerSprite).playAnim(name, loop);
			case 'Girlfriend': animated(gfSprite).playAnim(name, loop);
			case 'Freeplay DJ': dj.previewAnimation(name, loop);
			default:
		}
	}

	// The texture atlas being previewed, to go through its frames
	function previewAtlas():FlxAnimate
	{
		return switch(previewTarget)
		{
			case 'Player': Std.downcast(playerSprite, CharSelectAtlas);
			case 'Girlfriend': Std.downcast(gfSprite, CharSelectAtlas);
			case 'Freeplay DJ': dj;
			default: null;
		}
	}

	// The spritesheet being previewed (see the "Art" tab), or the DJ's
	function previewSheet():FlxSprite
	{
		return switch(previewTarget)
		{
			case 'Player': Std.downcast(playerSprite, CharSelectSheet);
			case 'Girlfriend': Std.downcast(gfSprite, CharSelectSheet);
			case 'Freeplay DJ': (dj != null) ? dj.sheet : null;
			default: null;
		}
	}

	// The fields of the spritesheet being previewed, and the name 0.9 gives its animation
	function previewFields():SheetAnimFields
	{
		return switch(previewTarget)
		{
			case 'Player': isSheet(false) ? playerArtFields : null;
			case 'Girlfriend': isSheet(true) ? gfArtFields : null;
			default: null;
		}
	}

	function name09(role:String, gf:Bool):String
	{
		for (name => one in (gf ? CharSelectSheet.NAMES_09_GF : CharSelectSheet.NAMES_09)) if(one == role) return name;
		return role;
	}

	function stepFrame(change:Int):Void
	{
		var sheet:FlxSprite = previewSheet();
		if(sheet != null && sheet.animation.curAnim != null)
		{
			sheet.animation.curAnim.pause();
			sheet.animation.curAnim.curFrame = FlxMath.wrap(sheet.animation.curAnim.curFrame + change, 0, sheet.animation.curAnim.numFrames - 1);
			return;
		}
		var atlas:FlxAnimate = previewAtlas();
		if(atlas == null || atlas.anim.curSymbol == null) return;

		atlas.anim.pause();
		var length:Int = atlas.anim.length;
		if(length < 1) return;
		atlas.anim.curFrame = FlxMath.wrap(atlas.anim.curFrame + change, 0, length - 1);
		atlas.anim.update(0);
	}

	// Moves the animation being previewed (x and y are where it goes on the screen)
	function moveOffset(x:Float, y:Float):Void
	{
		var fields:SheetAnimFields = previewFields();
		if(fields != null && previewAnims.length > 0)
		{
			fields.moveOffset(-x, -y); //(offsets move it up and to the left)
			return;
		}
		moveDJOffset(x, y);
	}

	function moveDJOffset(x:Float, y:Float):Void
	{
		if(dj == null || previewTarget != 'Freeplay DJ' || previewAnims.length < 1) return;
		// (x and y are where it goes on the screen: the offsets of a DJ placed by its atlas' stage are taken away from where it is, the others' are added)
		var sign:Float = dj.placedByStage() ? -1 : 1;
		djOffsetX.value += x * sign;
		djOffsetY.value += y * sign;
		dj.setAnimationOffset(previewAnims[previewAnim], djOffsetX.value, djOffsetY.value);
		unsaved = true;
	}

	// ------------------------------------------------------------------------------------------
	// Changes
	// ------------------------------------------------------------------------------------------

	public function UIEvent(id:String, sender:Dynamic):Void
	{
		// (a stepper is a text field too: what's typed on it counts right away, it only becomes its value when it's left)
		if(Std.isOfType(sender, PsychUINumericStepper) && (id == PsychUIInputText.CHANGE_EVENT || id == PsychUINumericStepper.CHANGE_EVENT))
		{
			var stepper:PsychUINumericStepper = cast sender;
			var value:Float = (id == PsychUIInputText.CHANGE_EVENT) ? Std.parseFloat(stepper.text.replace('%', '')) : stepper.value;
			if(Math.isNaN(value)) return;
			if(stepperChanged(stepper, FlxMath.bound(value, stepper.min, stepper.max))) unsaved = true;
			return;
		}

		if(id == PsychUIInputText.CHANGE_EVENT)
		{
			if(sender == nameInput) data.name = nameInput.text;
			else if(sender == ownedInput) data.ownedChars = [for (char in ownedInput.text.split(',')) if(char.trim().length > 0) char.trim()];
			else if(sender == gfAssetInput) gfData.assetPath = gfAssetInput.text.trim();
			else if(sender == gfAnimInfoInput) gfData.animInfoPath = gfAnimInfoInput.text.trim();
			else if(sender == djAssetInput) djData().assetPath = djAssetInput.text.trim();
			else if(djTextInputs.contains(sender))
			{
				var typed:String = sender.text;
				Reflect.setField(djData(), 'text${djTextInputs.indexOf(sender) + 1}', typed);
				// written to be seen: a player that isn't Boyfriend needs its card to show them
				if(typed.trim().length > 0 && !cardTextsCheck.checked && (extra.freeplayCard == null || extra.freeplayCard.texts == null))
				{
					cardTextsCheck.checked = true;
					setCard('texts', true);
				}
				cardWait = 0.4;
			}
			else if([for (input in cardInputs) input].contains(sender))
			{
				for (field => input in cardInputs) if(input == sender) setCard(field, input.text.trim());
			}
			else if(sender == characterInput)
			{
				var text:String = characterInput.text.trim();
				if(text.length > 0) extra.character = text;
				else Reflect.deleteField(extra, 'character');
				describeCharacter();
				describeFile();
			}
			else if(sender == mergeOwnedInput || sender == mergeNameInput)
			{
				describeMerge();
				return;
			}
			else if(!resultsTextChanged(sender)) return;
			unsaved = true;
		}
		else if(id == PsychUICheckBox.CLICK_EVENT)
		{
			if(sender == unownedCheck) data.showUnownedChars = unownedCheck.checked;
			else if(sender == unlockedCheck) data.unlocked = unlockedCheck.checked;
			else if(sender == visualizerCheck) gfData.visualizer = visualizerCheck.checked;
			else if(sender == cardTextsCheck) setCard('texts', (cardTextsCheck.checked == (playerId == 'bf')) ? null : cardTextsCheck.checked);
			else if(sender == mergePositionCheck)
			{
				describeMerge();
				return;
			}
			else if(sender == propLoopedCheck)
			{
				var prop:Dynamic = selectedPropData();
				if(prop == null) return;
				prop.looped = propLoopedCheck.checked;
			}
			else return;
			unsaved = true;
		}
	}

	// Returns true if it was one of the editor's
	function stepperChanged(stepper:PsychUINumericStepper, value:Float):Bool
	{
		if(stepper == mergePositionStepper)
		{
			describeMerge();
			return false;
		}
		if(stepper == positionStepper)
		{
			data.charSelect.position = Std.int(value);
			withPlayerMod(reloadIcons);
		}
		else if(stepper == djOffsetX || stepper == djOffsetY)
		{
			var x:Float = (stepper == djOffsetX) ? value : djOffsetX.value;
			var y:Float = (stepper == djOffsetY) ? value : djOffsetY.value;
			if(dj != null && previewTarget == 'Freeplay DJ' && previewAnims.length > 0)
				dj.setAnimationOffset(previewAnims[previewAnim], x, y);
		}
		else if(stepper == djGlobalX || stepper == djGlobalY)
		{
			var x:Float = (stepper == djGlobalX) ? value : djGlobalX.value;
			var y:Float = (stepper == djGlobalY) ? value : djGlobalY.value;
			djData().offsets = [x, y];
			if(dj != null && previewTarget == 'Freeplay DJ' && previewAnims.length > 0)
				dj.setAnimationOffset(previewAnims[previewAnim], djOffsetX.value, djOffsetY.value); //(the DJ's are used with the animation's)
		}
		else return resultsStepperChanged(stepper, value);
		return true;
	}

	function djData():Dynamic
	{
		if(data.freeplayDJ == null) data.freeplayDJ = {assetPath: '', animations: []};
		return data.freeplayDJ;
	}

	// ------------------------------------------------------------------------------------------

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(cardWait > 0 && (cardWait -= elapsed) <= 0) withPlayerMod(reloadCard);

		if(PsychUIInputText.focusOn == null)
		{
			var shift:Bool = FlxG.keys.pressed.SHIFT;
			if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
			{
				saveFile();
				return;
			}
			if(FlxG.keys.justPressed.ESCAPE)
			{
				if(unsaved) openSubState(new ExitConfirmationPrompt());
				else
				{
					FlxG.mouse.visible = false;
					MusicBeatState.switchState(new MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				return;
			}
			if(FlxG.keys.justPressed.TAB) nextView();
			if(FlxG.keys.justPressed.F1) toggleHelp();
			if(FlxG.keys.justPressed.H)
			{
				mainBox.visible = mainBox.active = !mainBox.visible;
				previewBox.visible = previewBox.active = (mainBox.visible && view != VIEW_RESULTS);
			}

			if(view == VIEW_RESULTS)
			{
				resultsKeys(shift);
				updateStatus();
				return;
			}

			if(FlxG.keys.justPressed.UP) selectAnim(previewAnim - 1, true);
			if(FlxG.keys.justPressed.DOWN) selectAnim(previewAnim + 1, true);
			if(FlxG.keys.justPressed.LEFT) stepFrame(shift ? -10 : -1);
			if(FlxG.keys.justPressed.RIGHT) stepFrame(shift ? 10 : 1);
			if(FlxG.keys.justPressed.SPACE) playPreview();

			var amount:Float = shift ? 10 : 1;
			// (dragging with the mouse on the preview, away from the boxes, moves it too)
			if(FlxG.mouse.justPressed) draggingPreview = !overBoxes() && onPreview();
			if(FlxG.mouse.justReleased) draggingPreview = false;
			if(draggingPreview && FlxG.mouse.pressed && (FlxG.mouse.deltaViewX != 0 || FlxG.mouse.deltaViewY != 0))
				moveOffset(FlxG.mouse.deltaViewX, FlxG.mouse.deltaViewY);

			if(FlxG.keys.justPressed.J) moveOffset(-amount, 0);
			if(FlxG.keys.justPressed.L) moveOffset(amount, 0);
			if(FlxG.keys.justPressed.I) moveOffset(0, -amount);
			if(FlxG.keys.justPressed.K) moveOffset(0, amount);
		}

		updateStatus();
	}

	var draggingPreview:Bool = false;

	// If the mouse is on the sprite being previewed (so a click elsewhere, on a list that's open, doesn't move it)
	function onPreview():Bool
	{
		var sprite:FlxSprite = switch(previewTarget)
		{
			case 'Player': playerSprite;
			case 'Girlfriend': gfSprite;
			case 'Freeplay DJ': (dj != null && dj.sheet != null) ? dj.sheet : dj;
			default: null;
		}
		if(sprite == null || !sprite.visible) return false;
		var bounds:flixel.math.FlxRect = sprite.getScreenBounds(null, sprite.camera);
		var mouse:flixel.math.FlxPoint = FlxG.mouse.getViewPosition(sprite.camera);
		// (a texture atlas may not know how big it's drawn: then anywhere away from the boxes counts)
		var inside:Bool = (bounds.width < 2 || bounds.height < 2) || bounds.containsPoint(mouse);
		bounds.put();
		mouse.put();
		return inside;
	}

	function overBoxes():Bool
	{
		for (box in [mainBox, previewBox])
			if(box != null && box.visible && FlxG.mouse.overlaps(box.bg, box.cameras[0])) return true;
		return helpBox != null && helpBox.visible;
	}

	function updateStatus():Void
	{
		var lines:Array<String> = [];
		lines.push('Player: ${VSliceConvert.str(data.name, playerId)} ($playerId)' + (unsaved ? ' - not saved' : ''));
		if(view == VIEW_RESULTS)
		{
			var prop:Dynamic = selectedPropData();
			lines.push('Results, ${RANK_NAMES[rank]}: ' + ((prop != null) ? 'animation ${selectedProp + 1}/${propList().length}' + ((prop.scriptClass != null) ? ' (the script class ${prop.scriptClass})' : '') + ', at ${propOffsets(prop)}' : 'no animations'));
			statusText.text = lines.join('\n');
			return;
		}
		var sheet:FlxSprite = previewSheet();
		var atlas:FlxAnimate = previewAtlas();
		if(sheet != null && previewAnims.length > 0 && sheet.animation.curAnim != null)
		{
			var anim = sheet.animation.curAnim;
			var line:String = '$previewTarget (spritesheet): ${previewAnims[previewAnim]}, frame ${anim.curFrame + 1}/${anim.numFrames}' + (anim.paused ? ' (paused)' : '');
			var fields:SheetAnimFields = previewFields();
			if(previewTarget == 'Freeplay DJ') line += ' | offsets: ${djOffsetX.value}, ${djOffsetY.value}';
			else if(fields != null) line += ' | offsets: ${fields.offsetX.value}, ${fields.offsetY.value}';
			lines.push(line);
		}
		else if(atlas != null && previewAnims.length > 0 && atlas.anim.curSymbol != null)
		{
			var line:String = '$previewTarget: ${previewAnims[previewAnim]}, frame ${atlas.anim.curFrame + 1}/${atlas.anim.length}'
				+ (atlas.anim.isPlaying ? '' : ' (paused)');
			if(previewTarget == 'Freeplay DJ') line += ' | offsets: ${djOffsetX.value}, ${djOffsetY.value}';
			lines.push(line);
		}
		else lines.push('Nothing to preview' + ((view == VIEW_DJ) ? ': this player has no Freeplay DJ' : ''));
		statusText.text = lines.join('\n');
	}

	// ------------------------------------------------------------------------------------------
	// Results screen
	// ------------------------------------------------------------------------------------------

	static final RANK_NAMES:Array<String> = ['Loss', 'Good', 'Great', 'Excellent', 'Perfect', 'Perfect (gold)'];
	static final FILTERS:Array<String> = ['both', 'naughty', 'safe'];
	static final RENDER_TYPES:Array<String> = ['animateatlas', 'sparrow'];

	var rank:Int = 4;
	var selectedProp:Int = 0;
	var resultsProps:FlxTypedGroup<FlxBasic>;
	var propSprites:Array<FlxSprite> = [];
	var resultsTimers:Array<FlxTimer> = [];

	var rankDropDown:PsychUIDropDownMenu;
	var propDropDown:PsychUIDropDownMenu;
	var renderDropDown:PsychUIDropDownMenu;
	var filterDropDown:PsychUIDropDownMenu;
	var musicInput:PsychUIInputText;
	var propAssetInput:PsychUIInputText;
	var propSoundInput:PsychUIInputText;
	var propStartLabelInput:PsychUIInputText;
	var propLoopLabelInput:PsychUIInputText;
	var propScale:PsychUINumericStepper;
	var propX:PsychUINumericStepper;
	var propY:PsychUINumericStepper;
	var propDelay:PsychUINumericStepper;
	var propLayer:PsychUINumericStepper;
	var propLoopFrame:PsychUINumericStepper;
	var propLoopedCheck:PsychUICheckBox;

	function makeResultsScene():Void
	{
		var bg:FlxSprite = flixel.util.FlxGradient.createGradientFlxSprite(FlxG.width, FlxG.height, [0xFFFECC5C, 0xFFFDC05C], 90);
		resultsScene.add(bg);

		resultsProps = new FlxTypedGroup<FlxBasic>();
		resultsScene.add(resultsProps);
		selectedProp = firstShownProp();

		reloadResultsProps();
	}

	function resultsData():Dynamic
	{
		if(data.results == null) data.results = {music: {}};
		if(data.results.music == null) data.results.music = {};
		return data.results;
	}

	// The animations of the rank. Perfect (gold) uses Perfect's when it has none of its own, like the game does
	function propList():Array<Dynamic>
	{
		var results:Dynamic = data.results;
		if(results == null) return [];
		var list:Dynamic = Reflect.field(results, ResultsState.RANK_FIELDS[rank]);
		if(list == null && rank == 5) list = results.perfect;
		return Std.isOfType(list, Array) ? list : [];
	}

	// The list of the rank itself, made when something is added to it
	function ownPropList():Array<Dynamic>
	{
		var results:Dynamic = resultsData();
		var list:Dynamic = Reflect.field(results, ResultsState.RANK_FIELDS[rank]);
		if(!Std.isOfType(list, Array))
		{
			list = (rank == 5 && Std.isOfType(results.perfect, Array)) ? [for (prop in (results.perfect:Array<Dynamic>)) Reflect.copy(prop)] : [];
			Reflect.setField(results, ResultsState.RANK_FIELDS[rank], list);
		}
		return list;
	}

	function selectedPropData():Dynamic
	{
		var list:Array<Dynamic> = propList();
		return (selectedProp >= 0 && selectedProp < list.length) ? list[selectedProp] : null;
	}

	static function propOffsets(prop:Dynamic):Array<Float>
		return VSliceConvert.pair(prop.offsets, 0, 0);

	static function propName(prop:Dynamic, index:Int):String
	{
		var name:String = (prop.scriptClass != null) ? Std.string(prop.scriptClass) : ResultsState.stripLibrary(VSliceConvert.str(prop.assetPath, '?'));
		return '${index + 1}: ' + name.substr(name.lastIndexOf('/') + 1);
	}

	function reloadResultsProps():Void
	{
		stopResults();
		for (sprite in propSprites) if(sprite != null) sprite.destroy();
		propSprites = [];
		if(resultsProps == null) return;
		resultsProps.clear();

		var list:Array<Dynamic> = propList();
		withPlayerMod(function()
		{
			for (prop in list)
			{
				var sprite:FlxSprite = makeProp(prop);
				propSprites.push(sprite);
			}
		});

		// in the order of their layers, like the results screen
		var order:Array<Int> = [for (i in 0...propSprites.length) i];
		order.sort(function(a, b)
		{
			var layerA:Float = VSliceConvert.num(list[a].zIndex, 500);
			var layerB:Float = VSliceConvert.num(list[b].zIndex, 500);
			return (layerA != layerB) ? ((layerA < layerB) ? -1 : 1) : a - b;
		});
		for (index in order)
			if(propSprites[index] != null)
				resultsProps.add(propSprites[index]);

		if(selectedProp >= list.length) selectedProp = list.length - 1;
		if(selectedProp < 0) selectedProp = 0;
		if(view == VIEW_RESULTS) playResults(false);
	}

	function makeProp(prop:Dynamic):FlxSprite
	{
		if(prop == null) return null;

		var offsets:Array<Float> = propOffsets(prop);
		var size:Float = VSliceConvert.num(prop.scale, 1);
		var path:String = ResultsState.stripLibrary(VSliceConvert.str(prop.assetPath, ''));
		switch(VSliceConvert.str(prop.renderType, 'animateatlas'))
		{
			case 'sparrow':
				if(!Paths.fileExists('images/$path.png', IMAGE)) return null;
				var sprite:FlxSprite = new FlxSprite(offsets[0], offsets[1]);
				sprite.frames = Paths.getSparrowAtlas(path);
				sprite.animation.addByPrefix('idle', '', 24, false);
				sprite.antialiasing = ClientPrefs.data.antialiasing;
				var loopFrame:Null<Int> = prop.loopFrame;
				if(loopFrame != null) sprite.animation.finishCallback = function(_) sprite.animation.play('idle', true, false, loopFrame);
				sprite.scale.set(size, size);
				return sprite;

			default:
				var sprite:AtlasSprite = (prop.scriptClass != null) ? ResultsState.makeScriptedAtlas(prop.scriptClass, offsets[0], offsets[1])
					: new AtlasSprite(offsets[0], offsets[1], path);
				if(sprite == null || !sprite.loaded) return null;
				sprite.scale.set(size, size);
				ResultsState.setupAtlasLoop(sprite, prop);
				return sprite;
		}
	}

	/**
	 * Plays the animations of the rank: as the results screen does (each after its delay, with its sound), or all at once.
	 */
	function playResults(withDelays:Bool):Void
	{
		stopResults();
		var list:Array<Dynamic> = propList();
		for (index => sprite in propSprites)
		{
			if(sprite == null) continue;
			var prop:Dynamic = list[index];
			if(!propShown(prop, index))
			{
				sprite.visible = false;
				continue;
			}

			var start:Void->Void = function()
			{
				sprite.visible = true;
				var atlas:AtlasSprite = Std.downcast(sprite, AtlasSprite);
				if(atlas != null) atlas.player.play(VSliceConvert.str(prop.startFrameLabel, ''), true);
				else sprite.animation.play('idle', true);

				var sound:String = ResultsState.stripLibrary(VSliceConvert.str(prop.sound, ''));
				if(withDelays && sound.length > 0)
					withPlayerMod(function() if(Paths.fileExists('sounds/$sound.${Paths.SOUND_EXT}', SOUND)) FlxG.sound.play(Paths.sound(sound)));
			}

			var delay:Float = withDelays ? VSliceConvert.num(prop.delay, 0) : 0;
			if(delay <= 0) start();
			else
			{
				sprite.visible = false;
				resultsTimers.push(new FlxTimer().start(delay, function(_) start()));
			}
		}
		if(withDelays) playResultsMusic();
	}

	// The results screen only shows the animations for the "naughtyness" option being used (the selected one is always shown)
	function propShown(prop:Dynamic, index:Int):Bool
	{
		var filter:String = VSliceConvert.str(prop.filter, 'both');
		return index == selectedProp || filter == 'both' || filter == (ClientPrefs.data.naughtyness ? 'naughty' : 'safe');
	}

	// The first animation of the rank the results screen shows with the options being used
	function firstShownProp():Int
	{
		var list:Array<Dynamic> = propList();
		for (index => prop in list)
		{
			var filter:String = VSliceConvert.str(prop.filter, 'both');
			if(filter == 'both' || filter == (ClientPrefs.data.naughtyness ? 'naughty' : 'safe')) return index;
		}
		return 0;
	}

	// A blink of the selected animation, to see which one it is
	function flashSelected():Void
	{
		var sprite:FlxSprite = propSprites[selectedProp];
		if(sprite == null || view != VIEW_RESULTS) return;
		FlxTween.cancelTweensOf(sprite);
		sprite.alpha = 0.25;
		FlxTween.tween(sprite, {alpha: 1}, 0.5);
	}

	function stopResults():Void
	{
		for (timer in resultsTimers) timer.cancel();
		resultsTimers = [];
	}

	function playResultsMusic():Void
	{
		var music:Dynamic = (data.results != null) ? data.results.music : null;
		var path:String = (music != null) ? VSliceConvert.str(Reflect.field(music, ResultsState.MUSIC_FIELDS[rank]), '') : '';
		if(path.length < 1) path = ResultsState.DEFAULT_MUSIC[rank];

		withPlayerMod(function()
		{
			var key:String = '$path/$path';
			if(!Paths.fileExists('music/$key.${Paths.SOUND_EXT}', SOUND)) key = path;
			if(Paths.fileExists('music/$key.${Paths.SOUND_EXT}', SOUND)) FlxG.sound.playMusic(Paths.music(key), 1, true);
		});
	}

	function resultsKeys(shift:Bool):Void
	{
		var amount:Float = shift ? 10 : 1;
		if(FlxG.keys.justPressed.LEFT) moveProp(-amount, 0);
		if(FlxG.keys.justPressed.RIGHT) moveProp(amount, 0);
		if(FlxG.keys.justPressed.UP) moveProp(0, -amount);
		if(FlxG.keys.justPressed.DOWN) moveProp(0, amount);
		if(FlxG.keys.justPressed.SPACE) playResults(true);
		if(FlxG.keys.justPressed.R)
		{
			if(FlxG.sound.music != null) FlxG.sound.music.volume = 0;
			playResults(false);
		}
	}

	function moveProp(x:Float, y:Float):Void
	{
		var prop:Dynamic = selectedPropData();
		if(prop == null) return;
		var offsets:Array<Float> = propOffsets(prop);
		setPropOffsets(prop, offsets[0] + x, offsets[1] + y);
		propX.value = offsets[0] + x;
		propY.value = offsets[1] + y;
		unsaved = true;
	}

	function setPropOffsets(prop:Dynamic, x:Float, y:Float):Void
	{
		prop.offsets = [x, y];
		var sprite:FlxSprite = propSprites[selectedProp];
		if(sprite != null) sprite.setPosition(x, y);
	}

	function makeResultsTab():Void
	{
		var tab = mainBox.getTab('Results').menu;

		rankDropDown = new PsychUIDropDownMenu(10, 20, RANK_NAMES, function(index:Int, _)
		{
			rank = index;
			selectedProp = firstShownProp();
			reloadResultsProps();
			refreshResultsTab();
		}, 130);
		propDropDown = new PsychUIDropDownMenu(150, 20, [''], function(index:Int, _)
		{
			selectedProp = index;
			refreshResultsTab();
			if(view == VIEW_RESULTS) playResults(false);
			flashSelected();
		}, 140);

		musicInput = new PsychUIInputText(10, 60, 280, '', 8);
		propAssetInput = new PsychUIInputText(10, 100, 185, '', 8);
		renderDropDown = new PsychUIDropDownMenu(205, 100, RENDER_TYPES, function(_, type:String)
		{
			var prop:Dynamic = selectedPropData();
			if(prop == null) return;
			prop.renderType = type;
			reloadResultsProps();
			unsaved = true;
		}, 85);
		propSoundInput = new PsychUIInputText(10, 140, 135, '', 8);
		filterDropDown = new PsychUIDropDownMenu(160, 140, FILTERS, function(_, filter:String)
		{
			var prop:Dynamic = selectedPropData();
			if(prop == null) return;
			if(filter == 'both') Reflect.deleteField(prop, 'filter');
			else prop.filter = filter;
			if(view == VIEW_RESULTS) playResults(false);
			unsaved = true;
		}, 130);

		propScale = new PsychUINumericStepper(10, 180, 0.05, 1, 0.05, 20, 2, 60);
		propX = new PsychUINumericStepper(95, 180, 1, 0, -9999, 9999, 0, 60);
		propY = new PsychUINumericStepper(180, 180, 1, 0, -9999, 9999, 0, 60);
		propDelay = new PsychUINumericStepper(10, 220, 0.05, 0, 0, 30, 2, 60);
		propLayer = new PsychUINumericStepper(95, 220, 10, 500, -9999, 9999, 0, 60);
		propLoopFrame = new PsychUINumericStepper(180, 220, 1, -1, -1, 9999, 0, 60);
		propLoopedCheck = new PsychUICheckBox(10, 250, 'Loops', 60);
		propStartLabelInput = new PsychUIInputText(10, 290, 135, '', 8);
		propLoopLabelInput = new PsychUIInputText(160, 290, 130, '', 8);

		var addButton:PsychUIButton = new PsychUIButton(10, 320, 'Add', function()
		{
			var list:Array<Dynamic> = ownPropList();
			list.push({renderType: 'animateatlas', assetPath: '', scale: 1, offsets: [0, 0], zIndex: 500, delay: 0, looped: true});
			selectedProp = list.length - 1;
			reloadResultsProps();
			refreshResultsTab();
			flashSelected();
			unsaved = true;
		}, 70);
		var removeButton:PsychUIButton = new PsychUIButton(90, 320, 'Remove', function()
		{
			var list:Array<Dynamic> = ownPropList();
			if(selectedProp < 0 || selectedProp >= list.length) return;
			list.splice(selectedProp, 1);
			reloadResultsProps();
			refreshResultsTab();
			unsaved = true;
		}, 70);
		var reloadButton:PsychUIButton = new PsychUIButton(170, 320, 'Reload', function()
		{
			reloadResultsProps();
			refreshResultsTab();
		}, 70);
		var playButton:PsychUIButton = new PsychUIButton(10, 348, 'Play the screen', function() playResults(true), 120);

		tab.add(new FlxText(10, 2, 0, 'Rank:'));
		tab.add(new FlxText(150, 2, 0, 'Animation:'));
		tab.add(new FlxText(10, 45, 0, 'Music (folder inside "music"):'));
		tab.add(new FlxText(10, 85, 0, 'Image / atlas (inside "images"):'));
		tab.add(new FlxText(205, 85, 0, 'Type:'));
		tab.add(new FlxText(10, 125, 0, 'Sound:'));
		tab.add(new FlxText(160, 125, 0, 'Shown when:'));
		tab.add(new FlxText(10, 165, 0, 'Scale:'));
		tab.add(new FlxText(95, 165, 0, 'X:'));
		tab.add(new FlxText(180, 165, 0, 'Y:'));
		tab.add(new FlxText(10, 205, 0, 'Delay (s):'));
		tab.add(new FlxText(95, 205, 0, 'Layer:'));
		tab.add(new FlxText(180, 205, 0, 'Loop frame (-1: no):'));
		tab.add(new FlxText(10, 275, 0, 'Start label:'));
		tab.add(new FlxText(160, 275, 0, 'Loop label:'));
		for (thing in ([musicInput, propAssetInput, propSoundInput, propScale, propX, propY, propDelay, propLayer, propLoopFrame,
			propLoopedCheck, propStartLabelInput, propLoopLabelInput, addButton, removeButton, reloadButton, playButton,
			filterDropDown, renderDropDown, propDropDown, rankDropDown] : Array<FlxSprite>))
			tab.add(thing);

		rankDropDown.selectedLabel = RANK_NAMES[rank];
		refreshResultsTab();
	}

	// The boxes show the selected animation's values
	function refreshResultsTab():Void
	{
		if(propDropDown == null) return;

		var list:Array<Dynamic> = propList();
		var names:Array<String> = [for (index => prop in list) propName(prop, index)];
		propDropDown.list = (names.length > 0) ? names : ['(none)'];
		propDropDown.selectedLabel = (names.length > 0) ? names[selectedProp] : '(none)';

		var music:Dynamic = (data.results != null) ? data.results.music : null;
		musicInput.text = (music != null) ? VSliceConvert.str(Reflect.field(music, ResultsState.MUSIC_FIELDS[rank]), '') : '';

		var prop:Dynamic = selectedPropData();
		var has:Bool = (prop != null);
		propAssetInput.text = has ? VSliceConvert.str(prop.assetPath, '') : '';
		propSoundInput.text = has ? VSliceConvert.str(prop.sound, '') : '';
		renderDropDown.selectedLabel = has ? VSliceConvert.str(prop.renderType, 'animateatlas') : 'animateatlas';
		filterDropDown.selectedLabel = has ? VSliceConvert.str(prop.filter, 'both') : 'both';
		propScale.value = has ? VSliceConvert.num(prop.scale, 1) : 1;
		var offsets:Array<Float> = has ? propOffsets(prop) : [0, 0];
		propX.value = offsets[0];
		propY.value = offsets[1];
		propDelay.value = has ? VSliceConvert.num(prop.delay, 0) : 0;
		propLayer.value = has ? VSliceConvert.num(prop.zIndex, 500) : 500;
		propLoopFrame.value = (has && prop.loopFrame != null) ? VSliceConvert.num(prop.loopFrame, -1) : -1;
		propLoopedCheck.checked = !has || prop.looped != false;
		propStartLabelInput.text = has ? VSliceConvert.str(prop.startFrameLabel, '') : '';
		propLoopLabelInput.text = has ? VSliceConvert.str(prop.loopFrameLabel, '') : '';
	}

	// Returns true if it was one of the results' fields
	function resultsTextChanged(sender:Dynamic):Bool
	{
		if(sender == musicInput)
		{
			var music:Dynamic = resultsData().music;
			if(musicInput.text.trim().length > 0) Reflect.setField(music, ResultsState.MUSIC_FIELDS[rank], musicInput.text.trim());
			else Reflect.deleteField(music, ResultsState.MUSIC_FIELDS[rank]);
			return true;
		}

		var fields:Map<PsychUIInputText, String> = [propAssetInput => 'assetPath', propSoundInput => 'sound',
			propStartLabelInput => 'startFrameLabel', propLoopLabelInput => 'loopFrameLabel'];
		if(!fields.exists(sender)) return false;

		var prop:Dynamic = selectedPropData();
		if(prop == null) return false;
		var text:String = cast(sender, PsychUIInputText).text.trim();
		if(text.length > 0) Reflect.setField(prop, fields.get(sender), text);
		else Reflect.deleteField(prop, fields.get(sender));
		if(sender == propAssetInput) Reflect.deleteField(prop, 'scriptClass'); //(an image of its own instead of the script's)
		return true;
	}

	function resultsStepperChanged(stepper:PsychUINumericStepper, value:Float):Bool
	{
		var prop:Dynamic = selectedPropData();
		if(prop == null) return false;

		var sprite:FlxSprite = propSprites[selectedProp];
		if(stepper == propX || stepper == propY)
		{
			var offsets:Array<Float> = propOffsets(prop);
			setPropOffsets(prop, (stepper == propX) ? value : offsets[0], (stepper == propY) ? value : offsets[1]);
		}
		else if(stepper == propScale)
		{
			prop.scale = value;
			if(sprite != null) sprite.scale.set(value, value);
		}
		else if(stepper == propDelay) prop.delay = value;
		else if(stepper == propLayer)
		{
			prop.zIndex = Std.int(value);
			reloadResultsProps();
		}
		else if(stepper == propLoopFrame)
		{
			if(value >= 0) prop.loopFrame = Std.int(value);
			else Reflect.deleteField(prop, 'loopFrame');
		}
		else return false;
		return true;
	}

	// ------------------------------------------------------------------------------------------

	/**
	 * Goes to another state, asking first if there's something that wasn't saved.
	 */
	function leaveFor(next:flixel.FlxState, ?onCancel:Void->Void):Void
	{
		if(!unsaved)
		{
			MusicBeatState.switchState(next);
			return;
		}
		openSubState(new Prompt('There\'s unsaved progress,\nare you sure you want to leave it?', function() MusicBeatState.switchState(next), onCancel, 'Leave', 'Stay'));
	}

	// ------------------------------------------------------------------------------------------
	// Saving
	// ------------------------------------------------------------------------------------------

	var file:FileReference = null;

	// ------------------------------------------------------------------------------------------
	// The icon: "images/freeplay/icons/(id)pixel.png" (+ .xml), V-Slice's pixel icon of the player
	// ------------------------------------------------------------------------------------------

	// Where "Save" puts it: the mod picked on the Player tab (V-Slice finds it there too)
	function iconFolder():String
		return modRoot(targetMod) + 'images/freeplay/icons';

	function describeIcon():Void
	{
		if(iconStatusText == null) return;
		if(pendingIcon != null)
		{
			iconStatusText.text = 'New icon, not saved yet: $pendingIconName (${pendingIcon.width}x${pendingIcon.height}, '
				+ ((pendingIconXml != null) ? 'animated' : 'a still picture') + '). "Save" on the Player tab keeps it.';
		}
		else
		{
			var key:String = null;
			var path:String = null;
			var animated:Bool = false;
			withPlayerMod(function()
			{
				key = CharacterSelectState.pixelIconKey(playerId);
				if(key == null) return;
				path = Paths.getPath('images/$key.png', IMAGE);
				animated = Paths.fileExists('images/$key.xml', TEXT);
			});
			iconStatusText.text = (key == null)
				? 'No icon: Vortex shows the health icon here, V-Slice shows nothing. Load one, or make one from the health icon.'
				: 'Uses images/$key.png' + (animated ? ' (animated)' : ' (a still picture)') + '\n' + path;
		}
		iconSaveText.text = 'Saving puts it in:\n' + iconFolder() + '/${playerId}pixel.png';
	}

	function loadIconImage():Void
	{
		var direct:String = DirectPlay.editorOpen();
		if(direct != null)
		{
			takeIconImage(direct);
			return;
		}
		if(iconDialog == null) iconDialog = new states.editors.content.FileDialogHandler();
		if(!iconDialog.completed) return;
		iconDialog.open(null, 'Pick the icon (.png)', [new openfl.net.FileFilter('PNG image', 'png')], function() takeIconImage(iconDialog.path));
	}

	// A picture from the computer, and its .xml next to it if it has one (then it's animated)
	function takeIconImage(path:String):Void
	{
		#if sys
		if(path == null) return;
		try
		{
			var bitmap:openfl.display.BitmapData = openfl.display.BitmapData.fromFile(backend.MobileStorage.forLime(path));
			if(bitmap == null)
			{
				iconStatusText.text = 'Could not read "$path" as an image.';
				return;
			}
			var xmlPath:String = haxe.io.Path.withoutExtension(path) + '.xml';
			var xml:String = sys.FileSystem.exists(xmlPath) ? sys.io.File.getContent(xmlPath) : null;
			// (an .xml without the icon's "idle" animation isn't this picture's: it's taken as a still one)
			if(xml != null && xml.indexOf('"idle0') < 0) xml = null;
			setPendingIcon(bitmap, xml, haxe.io.Path.withoutDirectory(path));
		}
		catch(e:Dynamic)
		{
			iconStatusText.text = 'Could not load the icon: $e';
		}
		#end
	}

	/**
	 * A pixel icon made from the health icon of the player's character: its first frame shrunk to 50x50 (the size of the base
	 * game's icons, drawn twice as big), each new pixel the average of the ones it covers, solid or see-through.
	 */
	function iconFromHealthIcon():Void
	{
		#if sys
		var path:String = null;
		var name:String = null;
		withPlayerMod(function()
		{
			var character:String = PlayableCharacters.getMainCharacter(player);
			name = CharacterSelectState.getHealthIconName(player, (character != null) ? character : playerId);
			// (from the file itself: what the game has in memory may only be on the graphics card, with GPU caching)
			for (key in ['icons/$name', 'icons/icon-$name'])
			{
				var file:String = Paths.getPath('images/$key.png', IMAGE);
				if(sys.FileSystem.exists(file))
				{
					path = file;
					break;
				}
			}
		});
		if(path == null)
		{
			iconStatusText.text = 'The health icon "$name" was not found.';
			return;
		}

		var source:openfl.display.BitmapData = openfl.display.BitmapData.fromFile(backend.MobileStorage.forLime(path));
		if(source == null) return;
		var frame:Int = Std.int(Math.min(source.width, source.height)); //(the first frame: square, as tall as the picture)
		var size:Int = 50;
		var made:openfl.display.BitmapData = new openfl.display.BitmapData(size, size, true, 0);
		var step:Float = frame / size;
		for (y in 0...size)
			for (x in 0...size)
			{
				var red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 0, count:Int = 0;
				for (sy in Std.int(y * step)...Std.int(Math.max(y * step + 1, (y + 1) * step)))
					for (sx in Std.int(x * step)...Std.int(Math.max(x * step + 1, (x + 1) * step)))
					{
						var pixel:Int = source.getPixel32(sx, sy);
						var a:Float = (pixel >>> 24) & 0xFF;
						red += ((pixel >> 16) & 0xFF) * a;
						green += ((pixel >> 8) & 0xFF) * a;
						blue += (pixel & 0xFF) * a;
						alpha += a;
						count++;
					}
				if(count < 1 || alpha / count < 128) continue; //(mostly see-through: left empty, pixel art has no soft edges)
				var color:Int = (0xFF << 24) | (Std.int(red / alpha) << 16) | (Std.int(green / alpha) << 8) | Std.int(blue / alpha);
				made.setPixel32(x, y, color);
			}
		source.dispose();
		setPendingIcon(made, null, 'made from the health icon "$name"');
		#end
	}

	function setPendingIcon(bitmap:openfl.display.BitmapData, xml:String, name:String):Void
	{
		for (icon in icons.members) if(icon != null) icon.destroy(); //(the old one may be drawn with the graphic that's replaced)
		icons.clear();
		if(pendingIconGraphic != null) pendingIconGraphic.destroy();

		pendingIcon = bitmap;
		pendingIconXml = xml;
		pendingIconName = name;
		pendingIconGraphic = flixel.graphics.FlxGraphic.fromBitmapData(bitmap, true);
		pendingIconGraphic.persist = true;
		unsaved = true;
		reloadIcons();
		describeIcon();
		runChecks();
	}

	// ---- The name card: "images/charSelect/(id)Nametag.png" (V-Slice 0.8 and Vortex), "images/ui/character-select/characters/nametag-(id).png" (0.9)

	// Where "Save" puts it: 0.9's place for a player only 0.9 loads, 0.8's otherwise (Vortex reads both)
	function nametagSavePath():String
	{
		if(CharSelectFiles.needs09(data)) return modRoot(targetMod) + 'images/ui/character-select/characters/nametag-$playerId.png';
		return modRoot(targetMod) + 'images/charSelect/' + ((playerId == PlayableCharacters.DEFAULT) ? 'boyfriend' : playerId) + 'Nametag.png';
	}

	function describeNametag():Void
	{
		if(nametagText == null) return;
		var key:String = null;
		withPlayerMod(function() key = CharacterSelectState.nametagKey(edited()));
		var now:String = (pendingNametag != null) ? 'New one, not saved yet (${pendingNametag.width}x${pendingNametag.height}).'
			: ((key != null) ? 'Uses images/$key.png.' : 'None yet: V-Slice shows a broken picture without one.');
		nametagText.text = now + '
Saving puts it in: ' + shortPath(nametagSavePath()) + '
(Boyfriend\'s is 503x163, shown at 0.77 of its size)';
	}

	function loadNametagImage():Void
	{
		var direct:String = DirectPlay.editorOpen();
		if(direct != null)
		{
			takeNametagImage(direct);
			return;
		}
		if(nametagDialog == null) nametagDialog = new states.editors.content.FileDialogHandler();
		if(!nametagDialog.completed) return;
		nametagDialog.open(null, 'Pick the name card (.png)', [new openfl.net.FileFilter('PNG image', 'png')], function() takeNametagImage(nametagDialog.path));
	}
	var nametagDialog:states.editors.content.FileDialogHandler;

	public function takeNametagImage(path:String):Void
	{
		#if sys
		if(path == null) return;
		var bitmap:openfl.display.BitmapData = null;
		try
		{
			bitmap = openfl.display.BitmapData.fromFile(backend.MobileStorage.forLime(path));
		}
		catch(e:Dynamic) {}
		if(bitmap == null)
		{
			nametagText.text = 'Could not read "$path" as an image.';
			return;
		}
		if(pendingNametagGraphic != null) pendingNametagGraphic.destroy();
		pendingNametag = bitmap;
		pendingNametagGraphic = flixel.graphics.FlxGraphic.fromBitmapData(bitmap, true);
		pendingNametagGraphic.persist = true;
		unsaved = true;
		withPlayerMod(reloadNametag);
		describeNametag();
		runChecks();
		#end
	}

	// Writes the new name card. False if it couldn't be written
	function savePendingNametag():Bool
	{
		#if sys
		if(pendingNametag == null) return true;
		var path:String = nametagSavePath();
		try
		{
			var folder:String = haxe.io.Path.directory(path);
			if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
			sys.io.File.saveBytes(path, pendingNametag.encode(pendingNametag.rect, new openfl.display.PNGEncoderOptions()));
		}
		catch(e:Dynamic)
		{
			nametagText.text = 'Could not save the name card: $e';
			return false;
		}
		// (read again from the file next time)
		for (key in [for (key in Paths.currentTrackedAssets.keys()) key])
			if(key.endsWith('Nametag.png') || key.indexOf('nametag-') > -1)
			{
				Paths.currentTrackedAssets.remove(key);
				if(FlxG.bitmap.checkCache(key)) FlxG.bitmap.removeByKey(key);
			}
		pendingNametag = null;
		describeNametag();
		#end
		return true;
	}

	function playIconAnim(name:String):Void
	{
		if(playerIcon == null || playerIcon.animation.getByName(name) == null)
		{
			iconStatusText.text = 'This icon has no "$name" animation (a still picture, or an .xml without it).';
			return;
		}
		playerIcon.animation.play(name, true);
	}

	// Writes the new icon where V-Slice looks for it. False if it couldn't be written
	function savePendingIcon():Bool
	{
		#if sys
		if(pendingIcon == null) return true;
		var fileName:String = '${playerId}pixel';
		try
		{
			var png:haxe.io.Bytes = pendingIcon.encode(pendingIcon.rect, new openfl.display.PNGEncoderOptions());
			if(DirectPlay.editorSaveBytes('$fileName.png', png))
			{
				if(pendingIconXml != null) DirectPlay.editorSave('$fileName.xml', pendingIconXml);
			}
			else
			{
				var folder:String = iconFolder();
				if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
				sys.io.File.saveBytes('$folder/$fileName.png', png);
				var xmlPath:String = '$folder/$fileName.xml';
				if(pendingIconXml != null) sys.io.File.saveContent(xmlPath, pendingIconXml);
				// (a still picture replacing an animated icon: its old .xml would cut the new picture into frames that aren't there)
				else if(sys.FileSystem.exists(xmlPath)) sys.FileSystem.deleteFile(xmlPath);
			}
		}
		catch(e:Dynamic)
		{
			iconStatusText.text = 'Could not save the icon: $e';
			return false;
		}

		// the game reads the icon again from the file next time (the old one stays in memory otherwise)
		for (icon in icons.members) if(icon != null) icon.destroy();
		icons.clear();
		var cacheKey:String = 'images/freeplay/icons/$fileName.png';
		Paths.currentTrackedAssets.remove(cacheKey);
		if(FlxG.bitmap.checkCache(cacheKey)) FlxG.bitmap.removeByKey(cacheKey);
		if(pendingIconGraphic != null) pendingIconGraphic.destroy();
		pendingIcon = null;
		pendingIconGraphic = null;
		pendingIconXml = null;
		reloadIcons();
		describeIcon();
		#end
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// Where it's saved
	// ------------------------------------------------------------------------------------------

	static inline final MODS_FOLDER:String = '(the mods folder)';

	// The folder of a mod ('' is the mods folder itself), with a slash at the end
	static function modRoot(mod:String):String
	{
		#if MODS_ALLOWED
		return (mod == null || mod.length < 1) ? Paths.mods('') : Paths.mods('$mod/');
		#else
		return 'mods/';
		#end
	}

	// The mod a player is saved into at first: its own, the mods folder for the game's
	function defaultMod():String
	{
		#if MODS_ALLOWED
		var mod:String = (player != null) ? player.mod : null;
		if(mod != null && mod.length > 0 && mod != backend.PolymodCompat.BASE_MOD && sys.FileSystem.exists(Paths.mods(mod))) return mod;
		#end
		return '';
	}

	// A path from the game's folder, short enough to be read on a prompt
	static function shortPath(path:String):String
	{
		path = path.replace('\\', '/');
		var cwd:String = #if sys Sys.getCwd().replace('\\', '/') #else '' #end;
		if(cwd.length > 0 && path.startsWith(cwd)) path = path.substr(cwd.length);
		return path;
	}

	// Asks first, unless a test said yes to everything (`autoConfirm`)
	function ask(question:String, yes:Void->Void):Void
	{
		if(autoConfirm)
		{
			yes();
			return;
		}
		var lines:Array<String> = question.split('\n');
		var title:String = lines.shift();
		openSubState(new states.editors.content.Prompt.BasePrompt(620, 240, title, function(prompt)
		{
			var body:FlxText = new FlxText(prompt.bg.x + 20, prompt.bg.y + 62, 580, lines.join('\n'), 12);
			body.color = states.editors.content.ChartEditorStyle.TEXT;
			var yesButton:PsychUIButton = new PsychUIButton(prompt.bg.x + 210, prompt.bg.y + 200, 'Yes', function()
			{
				yes();
				prompt.close();
			});
			yesButton.normalStyle.bgColor = FlxColor.RED;
			yesButton.normalStyle.textColor = FlxColor.WHITE;
			var noButton:PsychUIButton = new PsychUIButton(prompt.bg.x + 330, prompt.bg.y + 200, 'No', prompt.close);
			for (item in ([body, yesButton, noButton]:Array<FlxSprite>))
			{
				item.cameras = prompt.cameras;
				prompt.add(item);
			}
		}));
	}

	/** Tests say yes to every question by themselves (see `ask()`). */
	public var autoConfirm:Bool = false;

	// The player as the game would read it, with what's changed: what the previews and the checks use
	function edited():PlayableCharacter
	{
		return PlayableCharacters.fromData(playerId, data, (player != null) ? player.mod : '', extra);
	}

	function jsonPath():String
	{
		var root:String = modRoot(targetMod);
		// (its own file when it's in that mod: a V-Slice 0.9 mod keeps it in "gameplay/playable-characters")
		if(filePath != null && filePath.replace('\\', '/').startsWith(root.replace('\\', '/'))) return filePath;
		return root + 'data/players/$playerId.json';
	}

	inline function extraPath():String
		return modRoot(targetMod) + 'data/vortex/players/$playerId.json';

	function describeFile():Void
	{
		if(fileText == null) return;
		var lines:Array<String> = ['Saves to: ' + shortPath(jsonPath())];
		if(Reflect.fields(extra).length > 0) lines.push('and ' + shortPath(extraPath()) + ' (what only Vortex reads)');
		if(filePath != null && jsonPath() != filePath) lines.push('Its file now: ' + shortPath(filePath));
		if(upgraded) lines.push('Its spritesheet was made into V-Slice 0.9\'s format: saving keeps it that way.');
		fileText.text = lines.join('\n');
	}

	function describeCharacter():Void
	{
		if(characterText == null) return;
		var made:PlayableCharacter = edited();
		var main:String = null;
		var mod:String = null;
		withPlayerMod(function()
		{
			main = PlayableCharacters.getMainCharacter(made);
			if(main != null) mod = PlayableCharacters.getCharacterMod(made, main);
		});
		characterText.text = (main == null) ? 'No character found: songs not made for it keep Boyfriend.'
			: 'Uses "$main"' + ((mod != null && mod.length > 0) ? ' (from $mod)' : '') + '.';
	}

	/**
	 * "Save": the player's file in the mod picked on the Player tab, what only Vortex reads next to it, and the new icon.
	 */
	public function saveFile():Void
		saveIntoMod(true);

	public function saveIntoMod(confirm:Bool = true):Void
	{
		#if sys
		var text:String = playerText();
		var path:String = jsonPath();
		var files:Array<String> = [shortPath(path)];
		var extraText:String = (Reflect.fields(extra).length > 0) ? OrderedJson.stringify(extra) : null;
		if(extraText != null) files.push(shortPath(extraPath()));
		if(pendingIcon != null) files.push(shortPath(iconFolder() + '/${playerId}pixel.png'));
		if(pendingNametag != null) files.push(shortPath(nametagSavePath()));

		function write()
		{
			try
			{
				var folder:String = haxe.io.Path.directory(path);
				if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
				sys.io.File.saveContent(path, text);
				if(extraText != null)
				{
					var extraFolder:String = haxe.io.Path.directory(extraPath());
					if(!sys.FileSystem.exists(extraFolder)) sys.FileSystem.createDirectory(extraFolder);
					sys.io.File.saveContent(extraPath(), extraText);
				}
				else if(sys.FileSystem.exists(extraPath())) sys.FileSystem.deleteFile(extraPath());
			}
			catch(e:Dynamic)
			{
				fileText.text = 'Could not save: $e';
				return;
			}
			if(!savePendingIcon() || !savePendingNametag()) return;
			filePath = path;
			if(player != null) player.mod = targetMod;
			unsaved = false;
			upgraded = false;
			forgetPlayers();
			describeFile();
			fileText.text = 'Saved.\n' + fileText.text;
			runChecks();
		}
		if(confirm) ask('Save these files?\n' + files.join('\n'), write);
		else write();
		#end
	}

	// The text of the player's file as it's saved
	function playerText():String
	{
		// (a file with what only V-Slice 0.9 has says it's 0.9's version: 0.8 wouldn't load it anyway)
		if(CharSelectFiles.needs09(data)) data.version = '1.1.0';
		var text:String = OrderedJson.stringify(data);
		if(lineBreak != '\n') text = text.split('\n').join(lineBreak);
		return text;
	}

	/**
	 * "Save as...": only the player's file, wherever it's put.
	 */
	public function saveAs():Void
	{
		if(file != null) return;
		var text:String = playerText();
		if(DirectPlay.editorSave('$playerId.json', text))
		{
			unsaved = false;
			return;
		}
		file = new FileReference();
		file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		file.addEventListener(Event.CANCEL, onSaveEnd);
		file.addEventListener(IOErrorEvent.IO_ERROR, onSaveEnd);
		file.save(text, '$playerId.json');
	}

	/**
	 * A V-Slice character ("data/characters/(id).json") of the Psych character that plays the songs, in the picked mod: what a
	 * V-Slice mod needs to use it (V-Slice plays the songs made for a player with it).
	 */
	public function saveCharacterCopy(confirm:Bool = true):Void
	{
		#if sys
		var made:PlayableCharacter = edited();
		var main:String = null;
		var characterMod:String = null;
		withPlayerMod(function()
		{
			main = PlayableCharacters.getMainCharacter(made);
			if(main != null) characterMod = PlayableCharacters.getCharacterMod(made, main);
		});
		if(main == null)
		{
			fileText.text = 'No character plays its songs: write one above.';
			return;
		}

		var lastMod:String = Mods.currentModDirectory;
		Mods.currentModDirectory = (characterMod != null) ? characterMod : '';
		var result:Dynamic = null;
		try
		{
			var path:String = Paths.getPath('characters/$main.json', TEXT);
			if(path == null || !sys.FileSystem.exists(path))
				result = '"$main" is a V-Slice character already, or has no Psych file (characters/$main.json).';
			else
			{
				var psych:Dynamic = haxe.Json.parse(sys.io.File.getContent(path));
				result = CharSelectFiles.vsliceCharacter(psych, main, function(image:String)
				{
					var xml:String = Paths.getTextFromFile('images/$image.xml');
					return (xml != null) ? SheetAnimFields.prefixesOf(xml) : null;
				});
			}
		}
		catch(e:Dynamic)
		{
			result = 'Could not read the character: $e';
		}
		Mods.currentModDirectory = lastMod;
		if(Std.isOfType(result, String))
		{
			fileText.text = result;
			return;
		}

		var target:String = modRoot(targetMod) + 'data/characters/$main.json';
		var text:String = OrderedJson.stringify(result);
		function write()
		{
			var folder:String = haxe.io.Path.directory(target);
			if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
			sys.io.File.saveContent(target, text);
			fileText.text = 'Saved ' + shortPath(target) + '. Its image goes with it (images/' + VSliceConvert.str(result.assetPath, '') + ').';
		}
		if(confirm) ask('Save a V-Slice copy of "$main"?\n' + shortPath(target), write);
		else write();
		#end
	}

	// ------------------------------------------------------------------------------------------
	// A new player
	// ------------------------------------------------------------------------------------------

	static final STARTS:Array<String> = ['Empty', 'A copy of this one', 'A Psych character'];

	function openNewPlayer():Void
	{
		var idInput:PsychUIInputText = null;
		var nameField:PsychUIInputText = null;
		var startDropDown:PsychUIDropDownMenu = null;
		var charField:PsychUIInputText = null;
		var info:FlxText = null;
		var start:Int = 0;
		openSubState(new states.editors.content.Prompt.BasePrompt(420, 330, 'New player', function(prompt)
		{
			var x:Float = prompt.bg.x + 20;
			var y:Float = prompt.bg.y + 60;
			function label(text:String, dy:Float)
			{
				var made:FlxText = new FlxText(x, y + dy, 380, text, 8);
				made.cameras = prompt.cameras;
				prompt.add(made);
			}
			label('Id (lowercase letters, numbers, "-" and "_"; the name of its files):', 0);
			label('Name:', 40);
			label('Start from:', 80);
			label('The Psych character (its file in "characters" of the picked mod):', 120);
			idInput = new PsychUIInputText(x, y + 15, 200, '', 8);
			nameField = new PsychUIInputText(x, y + 55, 200, '', 8);
			charField = new PsychUIInputText(x, y + 135, 200, '', 8);
			info = new FlxText(x, y + 160, 380, 'It\'s saved into the mod picked on the Player tab ('
				+ ((targetMod.length > 0) ? targetMod : 'the mods folder') + ').', 8);
			info.wordWrap = true;
			var create:PsychUIButton = new PsychUIButton(x, y + 220, 'Create', function()
			{
				var error:String = startNewPlayer(idInput.text.trim(), nameField.text.trim(), ['empty', 'copy', 'psych'][start], charField.text.trim());
				if(error != null) info.text = error;
			});
			var cancel:PsychUIButton = new PsychUIButton(x + 100, y + 220, 'Cancel', prompt.close);
			startDropDown = new PsychUIDropDownMenu(x, y + 95, STARTS, function(index:Int, _) start = index, 200);
			for (item in ([idInput, nameField, charField, info, create, cancel, startDropDown]:Array<FlxSprite>))
			{
				item.cameras = prompt.cameras;
				prompt.add(item);
			}
		}));
	}

	// The mod a Psych character is in: the picked one, or else the first one that's on and has it. Null when it's in none of them
	function modWithCharacter(character:String):String
	{
		#if MODS_ALLOWED
		if(character.length < 1) return null;
		if(sys.FileSystem.exists(modRoot(targetMod) + 'characters/$character.json')) return targetMod;
		if(sys.FileSystem.exists(Paths.getSharedPath('characters/$character.json'))) return null; //(the engine's own: any mod can use it)
		for (mod in Mods.parseList().enabled)
			if(mod != backend.PolymodCompat.BASE_MOD && sys.FileSystem.exists(Paths.mods('$mod/characters/$character.json'))) return mod;
		#end
		return null;
	}

	/**
	 * Opens the editor on a new player (not saved yet: "Save" puts it in the mod picked on the Player tab). Null when it was made,
	 * what went wrong otherwise.
	 *
	 * @param from 'empty', 'copy' (of the player being edited) or 'psych' (made from the Psych character `character`).
	 */
	public function startNewPlayer(id:String, name:String, from:String, character:String):String
	{
		if(!CharSelectFiles.validId(id)) return 'The id can only have lowercase letters, numbers, "-" and "_".';
		if(PlayableCharacters.get(id) != null) return 'There\'s a player "$id" already: pick it on the list to edit it.';
		var newExtra:Dynamic = (from == 'copy') ? Reflect.copy(extra) : {};
		Reflect.deleteField(newExtra, 'character');
		// (no mod picked, or another one: the character says which mod it is)
		if(from == 'psych')
		{
			var owner:String = modWithCharacter(character);
			if(owner != null && owner != targetMod)
			{
				if(targetMod.length > 0) return '"$character" is in the mod "$owner": pick it on "Save into the mod" (Player tab).';
				targetMod = owner;
			}
		}
		// (with the picked mod as the current one: the character and its image are found there)
		var lastMod:String = Mods.currentModDirectory;
		Mods.currentModDirectory = targetMod;
		var made:Dynamic = null;
		try
		{
			made = CharSelectFiles.newPlayer(id, (name.length > 0) ? name : id, from, data, character, newExtra, function(character:String)
			{
				var text:String = null;
				#if sys
				var path:String = Paths.getPath('characters/$character.json', TEXT);
				if(path != null && sys.FileSystem.exists(path)) text = sys.io.File.getContent(path);
				#end
				return text;
			});
		}
		catch(e:Dynamic)
		{
			made = 'Could not make it: $e';
		}
		Mods.currentModDirectory = lastMod;
		if(Std.isOfType(made, String)) return made;
		FlxG.state.closeSubState();
		MusicBeatState.switchState(new CharSelectEditorState(id, {data: made, extra: newExtra, mod: targetMod, fromPsych: (from == 'psych')}));
		return null;
	}

	// ------------------------------------------------------------------------------------------
	// Help (F1)
	// ------------------------------------------------------------------------------------------

	static final TAB_HELP:Map<String, String> = [
		'Player' => 'A player is someone you can pick on Character Select: its file is "data/players/(id).json", the same as V-Slice\'s.\n\n'
			+ '- "Characters it owns": the songs whose player is one of these are its songs on Freeplay (V-Slice shows only those).\n'
			+ '- "Plays the other songs as": on songs not made for it, Vortex swaps Boyfriend for this character (a Psych or V-Slice one). '
			+ 'Empty: "(id)-playable", "(id)-player", "(id)" or the first one it owns.\n'
			+ '- "Save into the mod": where "Save" puts its files. A Psych mod works too.\n'
			+ '- "New...": a new player, empty, a copy of this one, or made from a Psych character (its image and animations).\n'
			+ '- "V-Slice copy of the character": a V-Slice file of the Psych character that plays its songs, for V-Slice mods.',
		'Art' => 'How the player is drawn on Character Select.\n\n'
			+ '- Texture atlas: a folder made by Adobe Animate (Animation.json, spritemap). It works on V-Slice 0.8 and 0.9.\n'
			+ '- Spritesheet: an image with its .xml, like Psych characters. Pick each animation\'s prefix from the list of the .xml. '
			+ 'It works on Vortex and V-Slice 0.9 (0.8 doesn\'t load such a file).\n\n'
			+ 'The animations: idle (looped), select (it\'s picked), deselect (another is picked), slideIn and slideOut (it comes in and goes away). '
			+ 'Offsets move each one up and to the left, like on V-Slice; I/J/K/L, or dragging it with the mouse, move the one that is playing.\n'
			+ 'Size only works on Vortex: "Copy at this size" makes a copy of the image that big, for V-Slice.',
		'GF' => 'Who sits next to the player on Character Select: a texture atlas (with its In.txt and Out.txt) or a spritesheet, like the player.\n\n'
			+ 'Spritesheet animations: idle (looped), select and deselect.',
		'DJ' => 'Who\'s on the turntable of the V-Slice Freeplay menu: a texture atlas folder, or an image with its .xml (V-Slice 0.9).\n\n'
			+ 'Its animations: intro, idle, confirm (a song was picked), fistPump and loss (after the results), cartoon, charSelect... '
			+ 'Move the one being previewed with I/J/K/L.\n\n'
			+ 'The card behind it is only for Vortex: "Show the texts" makes the three texts go by, and its colors are written like #3A8CC8 '
			+ '(empty: the usual ones). Its image is drawn like images/freeplay/pinkBack.png.',
		'Results' => 'What the results screen shows for each rank: its animations (texture atlas or spritesheet), where they are, when they start, '
			+ 'and the music. SPACE plays the screen.',
		'Icon' => 'The pixel icon on the grid and in Freeplay: a .png (50x50, drawn twice as big), with its .xml for an animated one.\n\n'
			+ 'The name card: a picture of its name, at the top right of Character Select. V-Slice shows a broken picture for a player without one.',
		'Merge' => 'A mod can change a player that\'s already there without replacing its file: "_merge/data/players/(id).json", a list of changes '
			+ '(JSON Patch, like V-Slice mods have). Use it to give Boyfriend or Pico more characters, and so their songs. '
			+ 'It works on Vortex (Psych mods too) and on V-Slice.',
		'Check' => 'What the player has and lacks for Vortex, V-Slice 0.8 and V-Slice 0.9, and why.'
	];

	var helpBox:FlxSprite;
	var helpBoxText:FlxText;

	function toggleHelp():Void
	{
		if(helpBox == null)
		{
			helpBox = new FlxSprite(40, 60).makeGraphic(1, 1, 0xE0101018);
			helpBox.scrollFactor.set();
			helpBoxText = new FlxText(60, 80, 760, '', 14);
			helpBoxText.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.WHITE, LEFT);
			helpBoxText.scrollFactor.set();
			add(helpBox);
			add(helpBoxText);
			helpBox.visible = helpBoxText.visible = false;
		}
		helpBox.visible = helpBoxText.visible = !helpBox.visible;
		if(!helpBox.visible) return;
		var tab:String = mainBox.selectedName;
		helpBoxText.text = '$tab (F1 closes this)\n\n' + (TAB_HELP.exists(tab) ? TAB_HELP.get(tab) : '');
		helpBox.scale.set(800, helpBoxText.height + 40);
		helpBox.updateHitbox();
	}

	function onSaveComplete(_):Void
	{
		unsaved = false;
		PlayableCharacters.clearCache(); //(read again with what was saved, if it went to the player's file)
		onSaveEnd(null);
	}

	function onSaveEnd(_):Void
	{
		if(file == null) return;
		file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		file.removeEventListener(Event.CANCEL, onSaveEnd);
		file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveEnd);
		file = null;
	}
}
