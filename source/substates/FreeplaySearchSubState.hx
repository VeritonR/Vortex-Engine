package substates;

import backend.FreeplayData;
import backend.SoundLoader;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;
import haxe.io.Bytes;
import objects.HealthIcon;
import openfl.events.KeyboardEvent;
import states.editors.content.ChartEditorStyle as Style;

/**
 * A song of the Freeplay menu, as the search shows it. Its lists have one entry per difficulty, in the order of `ids`.
 */
typedef SearchSong = {
	/** Shown, and what's searched (with `id` and `mod`). */
	var name:String;
	/** The song's own name (its folder). */
	var id:String;
	/** Its mod's name, null for the game's own songs. */
	var mod:String;
	/** The mod folder it's in. */
	var folder:String;
	var icon:String;
	/** Its difficulties, as they're shown. */
	var difficulties:Array<String>;
	/** The same ones as ids ("hard"). */
	var ids:Array<String>;
	/** Each one's best score, 0 if it was never played. */
	var scores:Array<Int>;
	/** How each one's best play went ("GREAT 87.5%", "95.32%"), null if it was never played. */
	var results:Array<String>;
	/** If each one is a V-Slice chart (false: a Psych one), see `isVSlice()`. */
	var vslice:Array<Bool>;
	/** The song each one is of: its mod folder and name (the same one for all, but for a song and its other mix on one line). */
	var from:Array<SongSource>;
	/** Each one's instrumental (a file, null if there's none) and tempo (0 if unknown): the search finds them (see `describe()`). */
	@:optional var audio:Array<String>;
	@:optional var bpm:Array<Float>;
	@:optional var week:String;
	/** If it's one of the favorites, null on a menu without favorites. */
	@:optional var favorite:Null<Bool>;
}

typedef SongSource = {folder:String, name:String};

/**
 * The search of both Freeplay menus (G, or their "Search" button), in the engine's own look (the options menu's): typing shows the
 * songs whose name (or mod) has what was typed, and the filters above the list narrow them down by engine, difficulty, length, mod
 * and if they were played, or sort them. The selected song's details are on the right, with the best play of each difficulty.
 *
 * UP/DOWN pick a song, LEFT/RIGHT a difficulty, ENTER (or a click on a difficulty) goes to it on the menu, which is left to play
 * it. TAB goes to the filters (LEFT/RIGHT pick one, UP/DOWN or ENTER change it), DELETE clears everything, ESC empties the search
 * and then closes it. The filters stay as they were the next time it's opened.
 *
 * What takes time to find, each song's instrumental and tempo, is found a few songs a frame (the ones shown first), and the
 * songs' lengths are read from their instrumentals on another thread: it opens right away even with hundreds of songs.
 */
class FreeplaySearchSubState extends MusicBeatSubstate
{
	static inline var PANEL_X:Float = 56;
	static inline var PANEL_Y:Float = 22;
	static inline var PANEL_WIDTH:Int = 1168;
	static inline var PANEL_HEIGHT:Int = 676;
	static inline var MARGIN:Float = 80;
	static inline var INNER_WIDTH:Int = 1120;
	static inline var LIST_Y:Float = 198;
	static inline var LIST_WIDTH:Int = 692;
	static inline var ROWS:Int = 7;
	static inline var ROW_HEIGHT:Int = 64;
	static inline var DETAILS_X:Float = 796;
	static inline var DETAILS_WIDTH:Int = 404;
	static inline var DIFFICULTY_LINES:Int = 7;
	static inline var MAX_LENGTH:Int = 32;

	// The filters (kept from one search to the next)
	static var engineFilter:Int = 0; //0 every one, 1 Psych, 2 V-Slice
	static var difficultyFilter:String = null; //an id, null for every one
	static var lengthFilter:Int = 0; //on LENGTHS
	static var modFilter:String = null; //a mod's folder, '' for the game's own songs, null for every one
	static var statusFilter:Int = 0; //0 every one, 1 played, 2 not played, 3 favorites
	static var sortMode:Int = 0; //0 the menu's order, 1 name, 2 length, 3 BPM, 4 best score
	static final LENGTHS:Array<Array<Float>> = [[0, 1e9], [0, 120], [120, 180], [180, 300], [300, 1e9]];
	static final RANKS:Array<String> = ['LOSS', 'GOOD', 'GREAT', 'EXCELLENT', 'PERFECT', 'PERFECT'];

	// The songs' lengths, by the file of their instrumental (-1: it couldn't be read)
	static var lengths:Map<String, Float> = [];
	// What `describe()` found, by mod, song and difficulties
	static var described:Map<String, {audio:Array<String>, bpm:Array<Float>}> = [];
	static var titles:Map<String, String> = [];

	public static function clearCache():Void
	{
		lengths.clear();
		described.clear();
		titles.clear();
	}

	var songs:Array<SearchSong>;
	var onPick:(song:Int, difficulty:Int) -> Void;
	var wantedDifficulty:String; //(the id kept from song to song: the menu's at first, then the one picked here)

	var search:String = '';
	var shown:Array<Int> = []; //(positions on `songs` of the ones found)
	var selected:Int = 0;
	var top:Int = 0;
	var difficulty:Int = 0;
	var holdTime:Float = 0;
	var oldMouseVisible:Bool = false;
	var picked:Bool = false;
	var onFilters:Bool = false; //(the keys are the filters', not the list's)
	var pill:Int = 0;

	// What the filters can be on this menu
	var difficultyValues:Array<String> = [null];
	var difficultyNames:Array<String> = [];
	var modValues:Array<String> = [null, ''];
	var modNames:Array<String> = [];
	var hasFavorites:Bool = false;

	var field:FlxSprite;
	var fieldFocused:Null<Bool> = null;
	var searchText:FlxText;
	var countText:FlxText;
	var hintText:FlxText;
	var emptyText:FlxText;
	var pills:Array<FilterPill> = [];
	var rows:Array<SearchRow> = [];
	var scrollTrack:FlxSprite;
	var scrollThumb:FlxSprite;

	// The details of the selected song
	var detailsIcon:HealthIcon;
	var detailsIconOf:Int = -1;
	var detailsName:FlxText;
	var detailsMod:FlxText;
	var factNames:Array<FlxText> = [];
	var factValues:Array<FlxText> = [];
	var lineBacks:Array<FlxSprite> = [];
	var lineMarks:Array<FlxSprite> = [];
	var lineNames:Array<FlxText> = [];
	var lineResults:Array<FlxText> = [];
	var firstLine:Int = 0;

	// What's being found: the songs described (see `ensure()`) from the first on, and the lengths being read
	var describing:Int = 0;
	#if (sys && target.threaded)
	var toMeasure:sys.thread.Deque<String> = null;
	var measured:sys.thread.Deque<{path:String, seconds:Float}> = null;
	var stopMeasuring:Bool = false;
	#end
	var asked:Map<String, Bool> = [];
	var waiting:Int = 0;
	var refilterIn:Float = -1;

	/**
	 * @param songs The menu's songs, in its order.
	 * @param difficulty The difficulty the menu is on (an id), the one picked first when a song has it.
	 * @param onPick Called with the song (its position on `songs`) and the difficulty (on its `difficulties`) picked, before closing.
	 */
	public function new(songs:Array<SearchSong>, difficulty:String, onPick:(song:Int, difficulty:Int) -> Void)
	{
		super();
		this.songs = songs;
		this.wantedDifficulty = difficulty;
		this.onPick = onPick;
	}

	public static function t(key:String, english:String, ?values:Array<Dynamic>):String
		return Language.getPhrase('freeplay_search_' + key, english, values);

	// ------------------------------------------------------------------------------------------
	// What the menus give it
	// ------------------------------------------------------------------------------------------

	/**
	 * The name of a mod (its pack.json's), null for the game's own songs.
	 */
	public static function modTitle(folder:String):String
	{
		#if MODS_ALLOWED
		if(folder == null || folder.length < 1 || folder == backend.PolymodCompat.BASE_MOD) return null;
		if(titles.exists(folder)) return titles.get(folder);
		var name:String = folder;
		try
		{
			var pack:Dynamic = Mods.getPack(folder);
			if(pack != null && pack.name != null && Std.string(pack.name).trim().length > 0) name = Std.string(pack.name).trim();
		}
		catch(e:Dynamic) {}
		titles.set(folder, name);
		return name;
		#else
		return null;
		#end
	}

	/**
	 * If a song of a mod is a V-Slice one.
	 */
	public static function isVSlice(folder:String, name:String):Bool
	{
		#if MODS_ALLOWED
		return backend.PolymodCompat.getSong(folder, name) != null;
		#else
		return false;
		#end
	}

	/**
	 * Each difficulty's instrumental (its file, null if there's none) and tempo (0 if unknown): a V-Slice song's of the variation
	 * that has the difficulty, a Psych song's of its chart. Kept for the next time.
	 */
	public static function describe(folder:String, name:String, ids:Array<String>):{audio:Array<String>, bpm:Array<Float>}
	{
		var player = backend.PlayableCharacters.getCurrent();

		var playerId:String = player != null ? player.id : '';

		var key:String = folder + '|' + name + '|' + ids.join(',') + '|' + playerId;
		if(described.exists(key)) return described.get(key);

		var found = {audio: [], bpm: []};
		FreeplayData.withMod(folder, function()
		{
			Mods.currentModDirectory = folder != null ? folder : '';
			#if MODS_ALLOWED
			var vslice:backend.PolymodCompat.VSliceSong = backend.PolymodCompat.getSong(folder, name);
			#else
			var vslice:Dynamic = null;
			#end
			var chartBpm:Float = -1;
			for (id in ids)
			{
				var inst:String = Paths.formatToSongPath(name) + '/Inst';
				var tempo:Float = 0;
				#if MODS_ALLOWED
				if(vslice != null)
				{
					var variation:backend.PolymodCompat.VSliceVariation = null;
					for (option in backend.PolymodCompat.getPlayableVariations(vslice).concat(vslice.variations))
					{
						for (diff in option.difficulties) if(Paths.formatToSongPath(diff) == id) variation = option;
						if(variation != null) break;
					}
					if(variation != null)
					{
						inst = backend.PolymodCompat.getVariationInst(folder, vslice, variation);
						var changes:Array<Dynamic> = backend.VSliceConvert.list(variation.metadata.timeChanges);
						if(changes.length > 0) tempo = backend.VSliceConvert.num(changes[0].bpm, 0);
					}
				}
				else
				#end
				{
					if(chartBpm < 0)
					{
						var chart = objects.freeplay.FreeplaySong.psychChart(name, ids);
						chartBpm = (chart != null) ? chart.bpm : 0;
					}
					tempo = chartBpm;
				}

				var file:String = SoundLoader.getFile(inst, 'songs');
				#if sys
				if(file != null && !sys.FileSystem.exists(file)) file = null;
				#end
				found.audio.push(file);
				found.bpm.push(tempo);
			}
			return null;
		});
		described.set(key, found);
		return found;
	}

	/**
	 * A song's best play on a difficulty: its score (0 if it was never played) and how it went ("GREAT 87.5%", or Psych's accuracy
	 * for the scores that have no rank, null if it was never played).
	 *
	 * @param name The name its scores are kept under (see `Highscore.scoreName()`).
	 */
	public static function record(name:String, id:String):{score:Int, result:String}
	{
		var score:Int = FreeplayData.getScore(name, id);
		var rank:Null<backend.FreeplayData.FreeplayRank> = FreeplayData.getRank(name, id);
		var result:String = null;
		if(rank != null) result = RANKS[rank] + ' ' + percent(FreeplayData.getClear(name, id));
		else
		{
			var rating:Float = FreeplayData.getRating(name, id);
			if(score > 0 || rating > 0) result = percent(rating);
		}
		return {score: score, result: result};
	}

	/**
	 * An accuracy (0 to 1) as it's shown.
	 */
	public static function percent(rating:Float):String
		return CoolUtil.floorDecimal(rating * 100, 2) + '%';

	/**
	 * How long an OGG file plays, in seconds (-1 if it can't be told): its last page says how many samples came before its end, and
	 * the first one how many a second there are. Only the start and the end of the file are read.
	 */
	public static function audioSeconds(path:String):Float
	{
		#if sys
		var input:sys.io.FileInput = null;
		try
		{
			var size:Int = sys.FileSystem.stat(path).size;
			if(size < 64) return -1;
			input = sys.io.File.read(path, true);
			var head:Bytes = Bytes.alloc(Std.int(Math.min(size, 512)));
			input.readFullBytes(head, 0, head.length);

			var rate:Float = 0;
			var skip:Float = 0;
			var at:Int = find(head, 'vorbis');
			if(at > 0 && head.get(at - 1) == 1 && at + 15 <= head.length) rate = head.getInt32(at + 11);
			else
			{
				at = find(head, 'OpusHead');
				if(at > -1 && at + 12 <= head.length)
				{
					rate = 48000; //(Opus counts its samples at 48 kHz, whatever the file's rate)
					skip = head.getUInt16(at + 10);
				}
			}
			if(rate <= 0)
			{
				input.close();
				return -1;
			}

			var tailSize:Int = Std.int(Math.min(size, 65536));
			input.seek(size - tailSize, sys.io.FileSeek.SeekBegin);
			var tail:Bytes = Bytes.alloc(tailSize);
			input.readFullBytes(tail, 0, tailSize);
			input.close();
			input = null;

			// (the last page whose position is known)
			var i:Int = tailSize - 14;
			while(i >= 0)
			{
				if(tail.get(i) == 0x4F && tail.get(i + 1) == 0x67 && tail.get(i + 2) == 0x67 && tail.get(i + 3) == 0x53 && tail.get(i + 4) == 0)
				{
					var low:Int = tail.getInt32(i + 6);
					var high:Int = tail.getInt32(i + 10);
					if(!(low == -1 && high == -1))
					{
						var samples:Float = high * 4294967296.0 + (low < 0 ? low + 4294967296.0 : low);
						return Math.max(0, (samples - skip) / rate);
					}
				}
				i--;
			}
		}
		catch(e:Dynamic) {}
		if(input != null) try input.close() catch(e:Dynamic) {}
		#end
		return -1;
	}

	static function find(bytes:Bytes, text:String):Int
	{
		var last:Int = bytes.length - text.length;
		for (i in 0...last + 1)
		{
			var matches:Bool = true;
			for (j in 0...text.length)
			{
				if(bytes.get(i + j) == text.charCodeAt(j)) continue;
				matches = false;
				break;
			}
			if(matches) return i;
		}
		return -1;
	}

	// ------------------------------------------------------------------------------------------
	// Made
	// ------------------------------------------------------------------------------------------

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		findFilterValues();

		// (wide enough for the sides of a wider screen)
		var back:FlxSprite = new backend.MenuSurface().makeGraphic(1, 1, 0xD8000000);
		back.setGraphicSize(FlxG.width * 3, FlxG.height);
		back.updateHitbox();
		back.x = -FlxG.width;
		back.scrollFactor.set();
		add(back);

		var panel:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(PANEL_WIDTH, PANEL_HEIGHT, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawRect(panel, 0, 0, PANEL_WIDTH, PANEL_HEIGHT, 0xF8131314, {thickness: 1, color: Style.EDGE});
		panel.scrollFactor.set();
		add(panel);

		var title:FlxText = text(MARGIN, 38, 600, 24, Style.TEXT);
		title.text = t('title', 'SEARCH SONGS');
		countText = text(MARGIN, 44, INNER_WIDTH, 16, Style.MUTED, RIGHT);

		field = new FlxSprite(MARGIN, 76).makeGraphic(INNER_WIDTH, 44, FlxColor.TRANSPARENT, true);
		field.scrollFactor.set();
		add(field);
		searchText = text(MARGIN + 48, 87, INNER_WIDTH - 64, 22, Style.TEXT);

		var pillWidth:Int = Std.int((INNER_WIDTH - 8 * 5) / 6);
		for (i in 0...6)
		{
			var made:FilterPill = new FilterPill(MARGIN + i * (pillWidth + 8), 130, pillWidth);
			made.cameras = cameras;
			pills.push(made);
			add(made);
		}
		var divider:FlxSprite = new FlxSprite(MARGIN, 188).makeGraphic(INNER_WIDTH, 1, Style.EDGE);
		divider.scrollFactor.set();
		add(divider);

		for (i in 0...ROWS)
		{
			var row:SearchRow = new SearchRow(MARGIN, LIST_Y + i * ROW_HEIGHT, LIST_WIDTH);
			row.cameras = cameras;
			rows.push(row);
			add(row);
		}
		scrollTrack = new FlxSprite(MARGIN + LIST_WIDTH + 6, LIST_Y).makeGraphic(3, ROWS * ROW_HEIGHT - 4, Style.EDGE);
		scrollTrack.scrollFactor.set();
		add(scrollTrack);
		scrollThumb = new FlxSprite(scrollTrack.x, LIST_Y).makeGraphic(3, 10, Style.ACCENT);
		scrollThumb.scrollFactor.set();
		add(scrollThumb);
		emptyText = text(MARGIN, LIST_Y + 200, LIST_WIDTH, 18, Style.FAINT, CENTER);
		emptyText.text = t('none', 'No song matches the search and the filters');

		makeDetails();

		hintText = text(PANEL_X, PANEL_Y + PANEL_HEIGHT - 30, PANEL_WIDTH, 14, Style.MUTED, CENTER);

		filter();

		oldMouseVisible = FlxG.mouse.visible;
		FlxG.mouse.visible = true;
		ClientPrefs.toggleVolumeKeys(false); //(0, + and - are typed, not the volume)
		#if mobile
		lime.app.Application.current.window.onTextInput.add(onScreenKeyboard);
		lime.app.Application.current.window.textInputEnabled = true; //(the phone's keyboard comes up)
		#else
		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKey);
		#end
	}

	function makeDetails():Void
	{
		var height:Int = ROWS * ROW_HEIGHT - 4;
		var box:FlxSprite = new FlxSprite(DETAILS_X, LIST_Y).makeGraphic(DETAILS_WIDTH, height, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawRect(box, 0, 0, DETAILS_WIDTH, height, Style.INK, {thickness: 1, color: Style.EDGE});
		box.scrollFactor.set();
		add(box);

		detailsName = text(DETAILS_X + 100, LIST_Y + 14, DETAILS_WIDTH - 116, 20, Style.TEXT);
		detailsName.wordWrap = true;
		detailsMod = text(DETAILS_X + 100, LIST_Y + 64, DETAILS_WIDTH - 116, 14, Style.MUTED);

		for (i in 0...4)
		{
			factNames.push(text(DETAILS_X + 16, LIST_Y + 104 + i * 22, 120, 14, Style.FAINT));
			factValues.push(text(DETAILS_X + 136, LIST_Y + 104 + i * 22, DETAILS_WIDTH - 152, 14, Style.TEXT));
		}
		factNames[0].text = t('engine', 'Engine');
		factNames[1].text = t('length', 'Length');
		factNames[2].text = t('bpm', 'BPM');
		factNames[3].text = t('week', 'Week');

		var header:FlxText = text(DETAILS_X + 16, LIST_Y + 202, DETAILS_WIDTH - 32, 13, Style.FAINT);
		header.text = t('difficulties', 'DIFFICULTIES');
		var line:FlxSprite = new FlxSprite(DETAILS_X + 16, LIST_Y + 220).makeGraphic(DETAILS_WIDTH - 32, 1, Style.EDGE);
		line.scrollFactor.set();
		add(line);

		for (i in 0...DIFFICULTY_LINES)
		{
			var y:Float = LIST_Y + 226 + i * 28;
			var lineBack:FlxSprite = new FlxSprite(DETAILS_X + 8, y).makeGraphic(DETAILS_WIDTH - 16, 26, Style.PANEL_HOVER);
			lineBack.scrollFactor.set();
			add(lineBack);
			lineBacks.push(lineBack);
			var mark:FlxSprite = new FlxSprite(DETAILS_X + 8, y).makeGraphic(3, 26, Style.ACCENT);
			mark.scrollFactor.set();
			add(mark);
			lineMarks.push(mark);
			lineNames.push(text(DETAILS_X + 18, y + 4, 170, 16, Style.MUTED));
			lineResults.push(text(DETAILS_X + 150, y + 6, DETAILS_WIDTH - 166, 14, Style.MUTED, RIGHT));
		}
	}

	override function destroy()
	{
		#if mobile
		lime.app.Application.current.window.onTextInput.remove(onScreenKeyboard);
		lime.app.Application.current.window.textInputEnabled = false;
		#else
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKey);
		#end
		#if (sys && target.threaded)
		stopMeasuring = true;
		if(toMeasure != null) toMeasure.add(''); //(it's waiting for one)
		#end
		FlxG.mouse.visible = oldMouseVisible;
		ClientPrefs.toggleVolumeKeys(true);
		super.destroy();
	}

	function text(x:Float, y:Float, width:Float, size:Int, color:FlxColor, align:FlxTextAlign = LEFT):FlxText
	{
		var made:FlxText = new FlxText(x, y, width, '', size);
		made.setFormat(Paths.font('vcr.ttf'), size, color, align);
		made.scrollFactor.set();
		add(made);
		return made;
	}

	/**
	 * Shows a text cut to fit a width, with ".." at its end if it had to be.
	 */
	public static function fit(field:FlxText, value:String, width:Float):Void
	{
		if(field.text != value) field.text = value;
		if(value.length < 2 || field.textField.textWidth <= width) return;
		var keep:Int = Std.int(value.length * width / field.textField.textWidth) - 2;
		field.text = value.substr(0, Std.int(Math.max(1, keep))) + '..';
	}

	// ------------------------------------------------------------------------------------------
	// The filters
	// ------------------------------------------------------------------------------------------

	// The difficulties and mods the songs have, for their filters (one that was kept but isn't on this menu goes back to every one)
	function findFilterValues():Void
	{
		var ids:Array<String> = [];
		var names:Map<String, String> = [];
		var folders:Array<String> = [];
		for (song in songs)
		{
			for (i => id in song.ids)
			{
				if(names.exists(id)) continue;
				ids.push(id);
				names.set(id, song.difficulties[i]);
			}
			if(song.mod != null && !folders.contains(song.folder)) folders.push(song.folder);
			if(song.favorite != null) hasFavorites = true;
		}
		difficultyValues = [null].concat(backend.VSliceConvert.sortDifficulties(ids));
		difficultyNames = [for (id in difficultyValues) (id == null) ? t('all', 'All') : names.get(id)];

		folders.sort((a, b) -> compareText(modTitle(a), modTitle(b)));
		modValues = [null, ''].concat(folders);
		modNames = [t('all', 'All'), t('game', 'The game')].concat([for (folder in folders) modTitle(folder)]);

		if(!difficultyValues.contains(difficultyFilter)) difficultyFilter = null;
		if(!modValues.contains(modFilter)) modFilter = null;
		if(statusFilter == 3 && !hasFavorites) statusFilter = 0;
	}

	static function compareText(a:String, b:String):Int
	{
		a = (a != null) ? a.toLowerCase() : '';
		b = (b != null) ? b.toLowerCase() : '';
		return (a < b) ? -1 : ((a > b) ? 1 : 0);
	}

	function pillOptions(index:Int):Array<String>
	{
		return switch(index)
		{
			case 0: [t('all', 'All'), 'Psych', 'V-Slice'];
			case 1: difficultyNames;
			case 2: [t('all', 'All'), t('length_short', 'Under 2 min'), t('length_medium', '2 to 3 min'), t('length_long', '3 to 5 min'),
				t('length_longer', 'Over 5 min')];
			case 3: modNames;
			case 4:
				var options:Array<String> = [t('all', 'All'), t('played', 'Played'), t('not_played', 'Not played')];
				if(hasFavorites) options.push(t('favorites', 'Favorites'));
				options;
			default: [t('sort_menu', "Menu's order"), t('sort_name', 'Name'), t('sort_length', 'Length'), t('sort_bpm', 'BPM'),
				t('sort_score', 'Best score')];
		}
	}

	function pillValue(index:Int):Int
	{
		return switch(index)
		{
			case 0: engineFilter;
			case 1: Std.int(Math.max(0, difficultyValues.indexOf(difficultyFilter)));
			case 2: lengthFilter;
			case 3: Std.int(Math.max(0, modValues.indexOf(modFilter)));
			case 4: statusFilter;
			default: sortMode;
		}
	}

	function setPill(index:Int, value:Int):Void
	{
		switch(index)
		{
			case 0: engineFilter = value;
			case 1: difficultyFilter = difficultyValues[value];
			case 2: lengthFilter = value;
			case 3: modFilter = modValues[value];
			case 4: statusFilter = value;
			default: sortMode = value;
		}
	}

	function changePill(index:Int, change:Int):Void
	{
		var count:Int = pillOptions(index).length;
		if(count < 2) return;
		setPill(index, FlxMath.wrap(pillValue(index) + change, 0, count - 1));
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		filter(index != 5); //(sorted again, it starts from the top)
	}

	function clearAll():Void
	{
		engineFilter = lengthFilter = statusFilter = sortMode = 0;
		difficultyFilter = modFilter = null;
		search = '';
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
		filter();
	}

	static final PILL_NAMES:Array<Array<String>> = [['engine', 'Engine'], ['difficulty', 'Difficulty'], ['length', 'Length'], ['mod', 'Mod'],
		['status', 'Status'], ['sort', 'Sort by']];

	function showPills():Void
	{
		for (i => made in pills)
		{
			var name:Array<String> = PILL_NAMES[i];
			made.show(t(name[0], name[1]).toUpperCase(), pillOptions(i)[pillValue(i)], onFilters && pill == i, pillValue(i) != 0);
		}
	}

	// ------------------------------------------------------------------------------------------
	// Typing
	// ------------------------------------------------------------------------------------------

	function onKey(e:KeyboardEvent)
	{
		if((e.ctrlKey && !e.altKey) || e.commandKey) return;
		// (here, and not with FlxG.keys: held, it goes on erasing like in any text box)
		if(e.keyCode == 8)
		{
			erase();
			return;
		}
		type(e.charCode);
	}

	function onScreenKeyboard(typed:String)
	{
		for (i in 0...typed.length) type(typed.charCodeAt(i));
	}

	function type(code:Int)
	{
		if(code < 32 || code == 127 || search.length >= MAX_LENGTH) return;
		search += String.fromCharCode(code);
		filter();
	}

	function erase()
	{
		if(search.length < 1) return;
		search = search.substr(0, search.length - 1);
		filter();
	}

	/**
	 * A name as it's compared: in lowercase, with only its letters and numbers ("Dad Battle" is "dadbattle", like "dad-battle").
	 */
	public static function simple(name:String):String
	{
		if(name == null) return '';
		var lower:String = name.toLowerCase();
		var kept:StringBuf = new StringBuf();
		for (i in 0...lower.length)
		{
			var code:Int = lower.charCodeAt(i);
			if((code >= 48 && code <= 57) || (code >= 97 && code <= 122) || code > 127) kept.addChar(code);
		}
		return kept.toString();
	}

	static function wordStarts(name:String, wanted:String):Bool
	{
		for (word in name.split(' '))
			if(simple(word).startsWith(wanted)) return true;
		return false;
	}

	// ------------------------------------------------------------------------------------------
	// The songs shown
	// ------------------------------------------------------------------------------------------

	// The difficulty a song is shown with: the one filtered, or the one being used (the menu's first, then the last one picked here)
	function difficultyOf(song:SearchSong):Int
	{
		if(difficultyFilter != null) return song.ids.indexOf(difficultyFilter);
		var index:Int = song.ids.indexOf(wantedDifficulty);
		if(index < 0) index = song.ids.indexOf(Paths.formatToSongPath(Difficulty.getDefault()));
		if(index < 0) index = 0;
		// (with an engine filtered, a song and its other mix on one line show a difficulty of the one of that engine)
		if(engineFilter > 0 && song.vslice[index] != (engineFilter == 2))
			for (i in 0...song.ids.length)
				if(song.vslice[i] == (engineFilter == 2)) return i;
		return index;
	}

	// A song's length and tempo on a difficulty, -1 if they aren't known (yet)
	function lengthOf(song:SearchSong, index:Int):Float
	{
		if(song.audio == null || index < 0 || index >= song.audio.length) return -1;
		var file:String = song.audio[index];
		return (file != null && lengths.exists(file)) ? lengths.get(file) : -1;
	}

	function bpmOf(song:SearchSong, index:Int):Float
	{
		if(song.bpm == null || index < 0 || index >= song.bpm.length) return -1;
		return (song.bpm[index] > 0) ? song.bpm[index] : -1;
	}

	// If what's shown can still change: songs not described yet, or lengths not read yet
	function busy():Bool
		return describing < songs.length || waiting > 0;

	inline static function played(song:SearchSong, index:Int):Bool
		return song.scores[index] > 0 || song.results[index] != null;

	function passes(song:SearchSong):Bool
	{
		var index:Int = difficultyOf(song);
		if(index < 0) return false;

		if(engineFilter > 0)
		{
			var matchesEngine:Bool = false;
			var wantedEngine:Bool = engineFilter == 2;

			if(difficultyFilter != null)
			{
				matchesEngine = song.vslice[index] == wantedEngine;
			}
			else
			{
				for(i in 0...song.ids.length)
				{
					if(song.vslice[i] == wantedEngine)
					{
						matchesEngine = true;
						break;
					}
				}
			}

			if(!matchesEngine) return false;
		}

		if(lengthFilter > 0)
		{
			var range = LENGTHS[lengthFilter];
			var seconds:Float = lengthOf(song, index);

			if(seconds < 0 || seconds < range[0] ||
				seconds >= range[1])
				return false;
		}

		if(modFilter != null && (modFilter == '' ? song.mod != null : song.folder != modFilter)) return false;

		if(statusFilter == 1 || statusFilter == 2)
		{
			var wasPlayed:Bool = false;
			if(difficultyFilter != null)
			{
				wasPlayed = played(song, index);
			}
			else
			{
				for(i in 0...song.ids.length)
				{
					if(played(song, i))
					{
						wasPlayed = true;
						break;
					}
				}
			}

			if(statusFilter == 1 && !wasPlayed) return false;
			if(statusFilter == 2 && wasPlayed) return false;
		}

		if(statusFilter == 3 && song.favorite != true) return false;

		return true;
	}

	// What the songs are sorted by (the biggest first; unknown, -1, goes last)
	function sortValue(song:SearchSong):Float
	{
		var index:Int = difficultyOf(song);
		return switch(sortMode)
		{
			case 2: lengthOf(song, index);
			case 3: bpmOf(song, index);
			case 4: (index >= 0) ? song.scores[index] : 0;
			default: 0;
		}
	}

	/**
	 * The songs shown again: the ones that have what was typed (the ones whose name starts with it first, then the ones with a word
	 * that does, then the rest, then the ones whose mod has it) and pass the filters, in the order picked.
	 */
	function filter(keepSelection:Bool = false)
	{
		var was:Int = (keepSelection && selected < shown.length) ? shown[selected] : -1;
		var wanted:String = simple(search);
		var found:Array<{index:Int, rank:Int, value:Float, name:String}> = [];
		for (index => song in songs)
		{
			var rank:Int = 0;
			if(wanted.length > 0)
			{
				var name:String = simple(song.name);
				var id:String = simple(song.id);
				rank = -1;
				if(name.startsWith(wanted) || id.startsWith(wanted)) rank = 0;
				else if(wordStarts(song.name, wanted)) rank = 1;
				else if(name.indexOf(wanted) > -1 || id.indexOf(wanted) > -1) rank = 2;
				else if(song.mod != null && simple(song.mod).indexOf(wanted) > -1) rank = 3;
			}
			if(rank < 0 || !passes(song)) continue;
			found.push({index: index, rank: rank, value: sortValue(song), name: song.name});
		}

		haxe.ds.ArraySort.sort(found, function(a, b)
		{
			switch(sortMode)
			{
				case 0:
					if(a.rank != b.rank) return a.rank - b.rank;
				case 1:
					var byName:Int = compareText(a.name, b.name);
					if(byName != 0) return byName;
				default:
					if(a.value != b.value) return (a.value > b.value) ? -1 : 1;
			}
			return a.index - b.index;
		});
		shown = [for (entry in found) entry.index];

		var count:String = (shown.length == songs.length) ? t('count_all', '{1} songs', [songs.length]) : t('count', '{1} of {2} songs', [shown.length, songs.length]);
		if(busy() && (lengthFilter > 0 || sortMode == 2 || sortMode == 3)) count = t('measuring', 'reading the songs...') + '   ' + count;
		countText.text = count;

		showPills();
		var at:Int = (was > -1) ? shown.indexOf(was) : -1;
		select((at > -1) ? at : 0);
	}

	function select(index:Int, playSound:Bool = false)
	{
		var before:Int = selected;
		if(shown.length < 1) selected = top = 0;
		else
		{
			selected = Std.int(FlxMath.bound(index, 0, shown.length - 1));
			if(selected < top) top = selected;
			if(selected >= top + ROWS) top = selected - ROWS + 1;
			if(top > shown.length - ROWS) top = Std.int(Math.max(0, shown.length - ROWS));
			difficulty = Std.int(Math.max(0, difficultyOf(songs[shown[selected]])));
		}
		if(playSound && before != selected) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		showAll();
	}

	function changeDifficulty(change:Int)
	{
		if(shown.length < 1) return;
		var song:SearchSong = songs[shown[selected]];
		if(song.difficulties.length < 2) return;
		difficulty = FlxMath.wrap(difficulty + change, 0, song.difficulties.length - 1);
		if(difficultyFilter == null) wantedDifficulty = song.ids[difficulty];
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		showAll();
	}

	function showAll()
	{
		emptyText.visible = shown.length < 1;
		for (i => row in rows)
		{
			var index:Int = top + i;
			row.visible = index < shown.length;
			if(!row.visible) continue;
			var song:SearchSong = songs[shown[index]];
			ensure(song);
			var shownDifficulty:Int = (index == selected) ? difficulty : difficultyOf(song);
			row.show(song, shown[index], index == selected, infoOf(song, shownDifficulty));
		}

		scrollTrack.visible = scrollThumb.visible = shown.length > ROWS;
		if(scrollThumb.visible)
		{
			var trackHeight:Float = scrollTrack.height;
			var thumbHeight:Float = Math.max(16, trackHeight * ROWS / shown.length);
			scrollThumb.setGraphicSize(3, Std.int(thumbHeight));
			scrollThumb.updateHitbox();
			scrollThumb.y = LIST_Y + (trackHeight - thumbHeight) * top / Math.max(1, shown.length - ROWS);
		}
		showDetails();
	}

	// The line under a song's name: its engine, mod, length and tempo
	function infoOf(song:SearchSong, index:Int):String
	{
		index = Std.int(Math.max(0, index));
		var parts:Array<String> = [song.vslice[index] ? 'V-Slice' : 'Psych', (song.mod != null) ? song.mod : t('game', 'The game')];
		var seconds:Float = lengthOf(song, index);
		if(seconds >= 0) parts.push(clock(seconds));
		var tempo:Float = bpmOf(song, index);
		if(tempo > 0) parts.push(CoolUtil.floorDecimal(tempo, 1) + ' BPM');
		return parts.join('  |  ');
	}

	/**
	 * Seconds as minutes and seconds ("2:05").
	 */
	public static function clock(seconds:Float):String
	{
		var total:Int = Math.round(seconds);
		var rest:Int = total % 60;
		return Std.int(total / 60) + ':' + (rest < 10 ? '0' : '') + rest;
	}

	function showDetails()
	{
		var hasSong:Bool = shown.length > 0;
		var song:SearchSong = hasSong ? songs[shown[selected]] : null;

		detailsName.visible = detailsMod.visible = hasSong;
		for (made in factNames.concat(factValues)) made.visible = hasSong;
		if(detailsIcon != null) detailsIcon.visible = hasSong;

		if(hasSong)
		{
			ensure(song);
			if(detailsIconOf != shown[selected])
			{
				detailsIconOf = shown[selected];
				if(detailsIcon != null)
				{
					remove(detailsIcon, true);
					detailsIcon.destroy();
				}
				detailsIcon = SearchRow.makeIcon(song, 76);
				detailsIcon.setPosition(DETAILS_X + 12 + (76 - detailsIcon.width) / 2, LIST_Y + 12 + (76 - detailsIcon.height) / 2);
				add(detailsIcon);
			}
			detailsName.text = song.name;
			detailsMod.y = detailsName.y + Math.min(detailsName.height, 52) + 2;
			fit(detailsMod, (song.mod != null) ? song.mod : t('game', 'The game'), DETAILS_WIDTH - 116);

			var seconds:Float = lengthOf(song, difficulty);
			var tempo:Float = bpmOf(song, difficulty);
			var file:String = song.audio[difficulty];
			factValues[0].text = song.vslice[difficulty] ? 'V-Slice' : 'Psych';
			factValues[1].text = (seconds >= 0) ? clock(seconds) : ((file != null && !lengths.exists(file)) ? '...' : '-');
			factValues[2].text = (tempo > 0) ? Std.string(CoolUtil.floorDecimal(tempo, 1)) : '-';
			fit(factValues[3], (song.week != null && song.week.length > 0) ? song.week : '-', DETAILS_WIDTH - 152);
		}

		// the difficulties, with the picked one in the middle of the ones shown when there are too many
		var count:Int = hasSong ? song.difficulties.length : 0;
		firstLine = Std.int(FlxMath.bound(difficulty - Math.floor(DIFFICULTY_LINES / 2), 0, Math.max(0, count - DIFFICULTY_LINES)));
		for (i in 0...DIFFICULTY_LINES)
		{
			var index:Int = firstLine + i;
			var used:Bool = index < count;
			var isPicked:Bool = used && index == difficulty;
			lineNames[i].visible = lineResults[i].visible = used;
			lineBacks[i].visible = lineMarks[i].visible = isPicked;
			if(!used) continue;

			lineNames[i].text = song.difficulties[index].toUpperCase();
			lineNames[i].color = isPicked ? Style.TEXT : Style.MUTED;
			var wasPlayed:Bool = played(song, index);
			var result:String = t('never_played', 'Not played');
			if(wasPlayed)
			{
				result = FlxStringUtil.formatMoney(song.scores[index], false);
				if(song.results[index] != null) result += '  |  ' + song.results[index];
			}
			lineResults[i].text = result;
			lineResults[i].color = wasPlayed ? (isPicked ? Style.ACCENT_SOFT : Style.MUTED) : Style.FAINT;
		}
	}

	// ------------------------------------------------------------------------------------------
	// The lengths
	// ------------------------------------------------------------------------------------------

	/**
	 * Finds a song's instrumentals and tempos, if they weren't found yet, and asks for their lengths.
	 */
	function ensure(song:SearchSong):Void
	{
		if(song.audio != null) return;
		var audio:Array<String> = [for (id in song.ids) null];
		var bpm:Array<Float> = [for (id in song.ids) 0.0];
		var sources:Array<SongSource> = [];
		for (source in song.from) if(!sources.contains(source)) sources.push(source);
		for (source in sources)
		{
			var ids:Array<String> = [for (i => id in song.ids) if(song.from[i] == source) id];
			var found = describe(source.folder, source.name, ids);
			for (i => id in song.ids)
			{
				if(song.from[i] != source) continue;
				audio[i] = found.audio[ids.indexOf(id)];
				bpm[i] = found.bpm[ids.indexOf(id)];
			}
		}
		song.audio = audio;
		song.bpm = bpm;
		for (file in audio) measure(file);
	}

	// A file's length is read on another thread (only the start and the end of the file are), it comes in on a next frame
	function measure(file:String):Void
	{
		#if (sys && target.threaded)
		if(file == null || lengths.exists(file) || asked.exists(file)) return;
		asked.set(file, true);
		if(toMeasure == null)
		{
			var requests = new sys.thread.Deque<String>();
			var results = new sys.thread.Deque<{path:String, seconds:Float}>();
			toMeasure = requests;
			measured = results;
			var self = this;
			sys.thread.Thread.create(function()
			{
				while(true)
				{
					var path:String = requests.pop(true);
					if(self.stopMeasuring || path == null || path.length < 1) return;
					results.add({path: path, seconds: audioSeconds(path)});
				}
			});
		}
		waiting++;
		toMeasure.add(file);
		#end
	}

	function takeLengths(elapsed:Float):Void
	{
		var changed:Bool = false;
		// (the songs not shown yet are described a few a frame, for the filters and the sorting)
		if(describing < songs.length)
		{
			var until:Float = haxe.Timer.stamp() + 0.004;
			while(describing < songs.length && haxe.Timer.stamp() < until) ensure(songs[describing++]);
			changed = true;
		}
		#if (sys && target.threaded)
		if(measured != null)
		{
			var item = measured.pop(false);
			while(item != null)
			{
				lengths.set(item.path, item.seconds);
				waiting--;
				changed = true;
				item = measured.pop(false);
			}
		}
		#end
		if(changed && refilterIn < 0) refilterIn = busy() ? 0.25 : 0;
		if(refilterIn >= 0)
		{
			refilterIn -= elapsed;
			if(refilterIn < 0)
			{
				// (the songs a length or a tempo filter or sort shows change as they come in; otherwise only what's written does)
				if(lengthFilter > 0 || sortMode == 2 || sortMode == 3 || !busy()) filter(true);
				else showAll();
			}
		}
	}

	// ------------------------------------------------------------------------------------------
	// Picking
	// ------------------------------------------------------------------------------------------

	function pick(?difficultyIndex:Null<Int>)
	{
		if(shown.length < 1 || picked) return;
		var song:Int = shown[selected];
		var chosen:Int = (difficultyIndex != null) ? difficultyIndex : difficulty;
		if(chosen < 0 || chosen >= songs[song].difficulties.length) return;
		picked = true;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		if(onPick != null) onPick(song, chosen);
		close();
	}

	function back()
	{
		if(onFilters)
		{
			setFilters(false);
			return;
		}
		if(search.length > 0)
		{
			search = '';
			filter(true);
			return;
		}
		FlxG.sound.play(Paths.sound('cancelMenu'));
		close();
	}

	function setFilters(value:Bool)
	{
		if(onFilters == value) return;
		onFilters = value;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		showPills();
	}

	function showField()
	{
		var focused:Bool = !onFilters;
		if(fieldFocused != focused)
		{
			fieldFocused = focused;
			var lineColor:FlxColor = focused ? Style.ACCENT : Style.MUTED;
			field.pixels.fillRect(field.pixels.rect, FlxColor.TRANSPARENT);
			FlxSpriteUtil.drawRect(field, 0, 0, INNER_WIDTH, 44, Style.PANEL_LIGHT, {thickness: focused ? 2 : 1, color: focused ? Style.ACCENT : Style.EDGE});
			// (a magnifying glass)
			FlxSpriteUtil.drawCircle(field, 22, 20, 8, FlxColor.TRANSPARENT, {thickness: 2, color: lineColor});
			FlxSpriteUtil.drawLine(field, 28, 26, 34, 32, {thickness: 3, color: lineColor});
			field.dirty = true;
		}

		var blink:String = (focused && Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? '_' : '';
		var shownText:String = ((search.length > 0) ? search : t('placeholder', 'Type the name of a song or a mod')) + blink;
		if(searchText.text != shownText) searchText.text = shownText;
		var color:FlxColor = (search.length > 0) ? Style.TEXT : Style.FAINT;
		if(searchText.color != color) searchText.color = color;

		var hint:String = onFilters
			? t('hint_filters', 'LEFT/RIGHT: filter  |  UP/DOWN or ENTER: change it  |  TAB/ESC: back to the songs  |  DELETE: clear all')
			: t('hint', 'TYPE: search  |  UP/DOWN: song  |  LEFT/RIGHT: difficulty  |  ENTER: go to it  |  TAB: filters  |  ESC: back');
		if(hintText.text != hint) hintText.text = hint;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(picked) return;
		takeLengths(elapsed);
		showField();

		var keys = FlxG.keys;
		var pads = FlxG.gamepads;
		#if mobile
		// (the pad on the screen and dragging the finger are the menus' keys; the phone's keyboard is only for typing)
		var up:Bool = controls.UI_UP;
		var down:Bool = controls.UI_DOWN;
		var upPressed:Bool = controls.UI_UP_P;
		var downPressed:Bool = controls.UI_DOWN_P;
		var leftPressed:Bool = controls.UI_LEFT_P;
		var rightPressed:Bool = controls.UI_RIGHT_P;
		var accept:Bool = controls.ACCEPT || keys.justPressed.ENTER;
		var cancel:Bool = controls.BACK #if android || FlxG.android.justReleased.BACK #end;
		if(keys.justPressed.BACKSPACE) erase();
		#else
		// (only the arrows and ENTER, not the keys of the controls: letters are typed)
		var up:Bool = keys.pressed.UP || pads.anyPressed(DPAD_UP);
		var down:Bool = keys.pressed.DOWN || pads.anyPressed(DPAD_DOWN);
		var upPressed:Bool = keys.justPressed.UP || pads.anyJustPressed(DPAD_UP);
		var downPressed:Bool = keys.justPressed.DOWN || pads.anyJustPressed(DPAD_DOWN);
		var leftPressed:Bool = keys.justPressed.LEFT || pads.anyJustPressed(DPAD_LEFT);
		var rightPressed:Bool = keys.justPressed.RIGHT || pads.anyJustPressed(DPAD_RIGHT);
		var accept:Bool = keys.justPressed.ENTER || pads.anyJustPressed(A);
		var cancel:Bool = keys.justPressed.ESCAPE || pads.anyJustPressed(B);
		#end

		if(keys.justPressed.TAB || pads.anyJustPressed(Y)) setFilters(!onFilters);
		if(keys.justPressed.DELETE) clearAll();

		if(onFilters)
		{
			if(leftPressed || rightPressed)
			{
				pill = FlxMath.wrap(pill + (leftPressed ? -1 : 1), 0, pills.length - 1);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				showPills();
			}
			if(upPressed) changePill(pill, -1);
			else if(downPressed || accept) changePill(pill, 1);
		}
		else
		{
			if(upPressed || downPressed)
			{
				select(selected + (upPressed ? -1 : 1), true);
				holdTime = 0;
			}
			else if(up || down)
			{
				// (held, it goes through the list)
				var before:Int = Math.floor((holdTime - 0.4) / 0.06);
				holdTime += elapsed;
				var now:Int = Math.floor((holdTime - 0.4) / 0.06);
				if(holdTime > 0.4 && now > before) select(selected + (up ? -1 : 1) * (now - before), true);
			}
			if(keys.justPressed.HOME) select(0, true);
			else if(keys.justPressed.END) select(shown.length - 1, true);
			else if(keys.justPressed.PAGEUP) select(selected - ROWS, true);
			else if(keys.justPressed.PAGEDOWN) select(selected + ROWS, true);

			if(leftPressed) changeDifficulty(-1);
			else if(rightPressed) changeDifficulty(1);
		}

		#if !mobile
		var mouse = FlxG.mouse.getScreenPosition(camera);
		var clicked:Bool = false;
		if(FlxG.mouse.wheel != 0)
		{
			var onPill:Int = pillAt(mouse.x, mouse.y);
			if(onPill > -1) changePill(onPill, -FlxG.mouse.wheel);
			else select(selected - FlxG.mouse.wheel, true);
		}
		if(FlxG.mouse.justPressed || FlxG.mouse.justPressedRight) clicked = clickAt(mouse.x, mouse.y, FlxG.mouse.justPressedRight);
		mouse.put();
		if(clicked || picked) return;
		#end

		if(!onFilters && accept) pick();
		else if(cancel) back();
	}

	function pillAt(x:Float, y:Float):Int
	{
		for (i => made in pills) if(made.has(x, y)) return i;
		return -1;
	}

	// A click or a touch: on a filter it changes it (the right button the other way), on a difficulty it goes to it, on a song it
	// selects it (and goes to it if it was already selected)
	function clickAt(x:Float, y:Float, right:Bool = false):Bool
	{
		var onPill:Int = pillAt(x, y);
		if(onPill > -1)
		{
			pill = onPill;
			changePill(onPill, right ? -1 : 1);
			return true;
		}
		if(right) return false;

		if(x >= field.x && x <= field.x + field.width && y >= field.y && y <= field.y + field.height)
		{
			setFilters(false);
			#if mobile
			lime.app.Application.current.window.textInputEnabled = true;
			#end
			return true;
		}

		for (i => row in rows)
		{
			if(!row.visible || !row.has(x, y)) continue;
			var index:Int = top + i;
			setFilters(false);
			if(index == selected) pick();
			else select(index, true);
			return true;
		}

		if(shown.length > 0 && x >= DETAILS_X && x <= DETAILS_X + DETAILS_WIDTH)
		{
			for (i in 0...DIFFICULTY_LINES)
			{
				if(!lineNames[i].visible || y < lineBacks[i].y || y > lineBacks[i].y + 26) continue;
				pick(firstLine + i);
				return true;
			}
		}
		return false;
	}

	/**
	 * A touch on the phone (see backend.TouchControls): the filters, the songs and their difficulties; the search box brings the
	 * keyboard back.
	 */
	@:keep public function onTouchTap(x:Float, y:Float):Bool
	{
		if(!picked) clickAt(x, y);
		return true; //(a touch anywhere else isn't ENTER)
	}
}

/**
 * One of the filters above the list: its name, and what it's on (in the accent's color when it was changed from the first one).
 */
class FilterPill extends FlxSpriteGroup
{
	var back:FlxSprite;
	var label:FlxText;
	var value:FlxText;
	var boxWidth:Int;
	var drawn:String = null;

	public function new(x:Float, y:Float, width:Int)
	{
		super(x, y);
		scrollFactor.set();
		boxWidth = width;
		back = new FlxSprite().makeGraphic(width, 48, FlxColor.TRANSPARENT, true);
		add(back);
		label = new FlxText(10, 6, width - 20, '', 12);
		label.setFormat(Paths.font('vcr.ttf'), 12, Style.FAINT);
		add(label);
		value = new FlxText(10, 23, width - 20, '', 16);
		value.setFormat(Paths.font('vcr.ttf'), 16, Style.TEXT);
		add(value);
	}

	public function show(name:String, current:String, focused:Bool, changed:Bool):Void
	{
		var look:String = focused + '|' + changed;
		if(drawn != look)
		{
			drawn = look;
			back.pixels.fillRect(back.pixels.rect, FlxColor.TRANSPARENT);
			FlxSpriteUtil.drawRect(back, 0, 0, boxWidth, 48, focused ? Style.SELECTED : Style.PANEL_LIGHT,
				{thickness: focused ? 2 : 1, color: focused ? Style.ACCENT : (changed ? Style.BEAT : Style.EDGE)});
			back.dirty = true;
		}
		if(label.text != name) label.text = name;
		FreeplaySearchSubState.fit(value, current, boxWidth - 20);
		value.color = changed ? Style.ACCENT_SOFT : Style.TEXT;
	}

	public function has(pointX:Float, pointY:Float):Bool
		return pointX >= x && pointX <= x + boxWidth && pointY >= y && pointY <= y + 48;
}

/**
 * One line of the list: the song's icon and name, and its engine, mod, length and tempo.
 */
class SearchRow extends FlxSpriteGroup
{
	var back:FlxSprite;
	var mark:FlxSprite;
	var icon:HealthIcon;
	var iconOf:Int = -1;
	var nameText:FlxText;
	var infoText:FlxText;
	var rowWidth:Int;
	var shownName:String = null;
	var shownInfo:String = null;

	public function new(x:Float, y:Float, width:Int)
	{
		super(x, y);
		scrollFactor.set();
		rowWidth = width;

		back = new FlxSprite().makeGraphic(width, 60, Style.PANEL_HOVER);
		add(back);
		mark = new FlxSprite().makeGraphic(4, 60, Style.ACCENT);
		add(mark);

		nameText = new FlxText(70, 9, 0, '', 20);
		nameText.setFormat(Paths.font('vcr.ttf'), 20, Style.TEXT);
		add(nameText);
		infoText = new FlxText(70, 36, 0, '', 14);
		infoText.setFormat(Paths.font('vcr.ttf'), 14, Style.FAINT);
		add(infoText);
	}

	public function show(song:SearchSong, index:Int, selected:Bool, info:String):Void
	{
		back.visible = mark.visible = selected;
		if(shownName != song.name) FreeplaySearchSubState.fit(nameText, shownName = song.name, rowWidth - 86);
		nameText.color = selected ? Style.TEXT : Style.MUTED;
		if(shownInfo != info) FreeplaySearchSubState.fit(infoText, shownInfo = info, rowWidth - 86);
		infoText.color = selected ? Style.MUTED : Style.FAINT;

		if(iconOf != index)
		{
			iconOf = index;
			if(icon != null)
			{
				remove(icon, true);
				icon.destroy();
			}
			icon = makeIcon(song, 50);
			add(icon);
			icon.setPosition(x + 12 + (50 - icon.width) / 2, y + 5 + (50 - icon.height) / 2);
		}
		icon.alpha = selected ? 1 : 0.7;
	}

	/**
	 * A song's health icon (from its mod), made to fit a square.
	 */
	public static function makeIcon(song:SearchSong, size:Float):HealthIcon
	{
		var made:HealthIcon = null;
		var before:String = Mods.currentModDirectory;
		Mods.currentModDirectory = song.folder;
		try
		{
			made = new HealthIcon(song.icon, false);
		}
		catch(e:Dynamic)
		{
			made = new HealthIcon('face', false);
		}
		Mods.currentModDirectory = before;

		var fit:Float = size / Math.max(made.frameWidth, made.frameHeight);
		// (small pixel icons are made bigger, by whole steps so their pixels stay square)
		var scale:Float = (fit >= 2) ? Math.floor(fit) : Math.min(1, fit);
		made.scale.set(scale, scale);
		made.updateHitbox();
		made.centerOffsets(); //(HealthIcon's own offsets are for its place on the health bar)
		made.active = false;
		made.scrollFactor.set();
		return made;
	}

	public function has(pointX:Float, pointY:Float):Bool
		return pointX >= x && pointX <= x + rowWidth && pointY >= y && pointY <= y + 60;
}

/**
 * The "Search" button of the Freeplay menus, in the look of the "Tutorial" one. The mouse shows up when it's moved over the menu.
 */
class FreeplaySearchButton extends FlxSpriteGroup
{
	var back:FlxSprite;
	var label:FlxText;
	var hover:Bool = false;
	var drawnHover:Null<Bool> = null;
	var still:Float = 0;
	var showedMouse:Bool = false;

	/** How much lower it's shown (and clicked) than where it is: a window that's taller than the game, see backend.TallMenu. */
	public var shownLower:Float = 0;

	public function new(x:Float, y:Float)
	{
		super(x, y);
		scrollFactor.set();
		label = new FlxText(32, 6, 0, FreeplaySearchSubState.t('button', 'Search (G)'), 18);
		label.setFormat(Paths.font('vcr.ttf'), 18, Style.TEXT, LEFT);
		back = new FlxSprite().makeGraphic(Std.int(label.width) + 44, 30, FlxColor.TRANSPARENT, true);
		add(back);
		add(label);
		drawBack();
	}

	function drawBack():Void
	{
		if(drawnHover == hover) return;
		drawnHover = hover;
		var width:Int = back.frameWidth;
		back.pixels.fillRect(back.pixels.rect, FlxColor.TRANSPARENT);
		FlxSpriteUtil.drawRoundRect(back, 1, 1, width - 2, 28, 10, 10, 0xF0131314, {thickness: hover ? 2 : 1, color: hover ? Style.ACCENT : 0xFF3A3A3D});
		// (a magnifying glass, in the pink accent)
		FlxSpriteUtil.drawCircle(back, 16, 13, 6, FlxColor.TRANSPARENT, {thickness: 2, color: Style.ACCENT});
		FlxSpriteUtil.drawLine(back, 20, 17, 25, 22, {thickness: 3, color: Style.ACCENT});
		back.dirty = true;
		alpha = hover ? 1 : 0.85;
	}

	/**
	 * If it was clicked on this frame.
	 */
	public function clicked():Bool
		return visible && hover && FlxG.mouse.justPressed;

	/**
	 * If a point of the screen (a touch, see backend.TouchControls) is on it.
	 */
	public function under(x:Float, y:Float):Bool
		return visible && backend.TouchControls.TouchMenus.under(back, x, y - shownLower);

	override public function draw():Void
	{
		var oldY:Float = y;
		y += shownLower;
		super.draw();
		y = oldY;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		var backY:Float = back.y;
		back.y += shownLower;
		hover = visible && FlxG.mouse.overlaps(back, camera);
		back.y = backY;
		drawBack();

		// (the menus hide the mouse: it shows up when moved, and goes away when it stays still, like on the main menu)
		#if !mobile
		if(FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0)
		{
			still = 0;
			if(!FlxG.mouse.visible)
			{
				FlxG.mouse.visible = true;
				showedMouse = true;
			}
		}
		else if(showedMouse)
		{
			still += elapsed;
			if(still > 2)
			{
				FlxG.mouse.visible = false;
				showedMouse = false;
			}
		}
		#end
	}

	override function destroy()
	{
		if(showedMouse) FlxG.mouse.visible = false;
		super.destroy();
	}
}
