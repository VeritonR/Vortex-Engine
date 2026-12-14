package backend;

import haxe.Json;
import lime.utils.Assets;

import objects.Note;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var events:Array<Dynamic>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;
	var offset:Float;

	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;
	var format:String;

	@:optional var gameOverChar:String;
	@:optional var gameOverSound:String;
	@:optional var gameOverLoop:String;
	@:optional var gameOverEnd:String;
	
	@:optional var disableNoteRGB:Bool;

	@:optional var arrowSkin:String;
	@:optional var splashSkin:String;

	@:optional var vslice:Dynamic; //Only on charts converted from a V-Slice (Polymod) mod, see PolymodCompat.getChart()
	@:optional var vortexCharacters:Array<Dynamic>; //Vortex Engine: the song's extra characters, see objects.ExtraCharacter
	@:optional var vortexStrumlines:Dynamic; //Vortex Engine: where the receptors of each side are, see states.PlayState.layoutStrums()
	@:optional var vortexControlAllStrums:Bool; //Vortex Engine: false: the computer plays the extra characters' own receptors on the side being played (see objects.ExtraCharacter.cpuStrum)
	@:optional var hideGirlfriend:Bool; //Vortex Engine: the song has no girlfriend (Codename Engine charts without her strumline)
	@:optional var oldPsychChart:Bool; //Vortex Engine: the chart is from before Psych 1.0, its mod's scripts were made for the old Psych (see states.PlayState.hitCalledOff())
}

typedef SwagSection =
{
	var sectionNotes:Array<Dynamic>;
	var sectionBeats:Float;
	var mustHitSection:Bool;
	@:optional var altAnim:Bool;
	@:optional var gfSection:Bool;
	@:optional var extraSection:String; // Tag that sings the focused side and takes the camera.
	@:optional var bpm:Float;
	@:optional var changeBPM:Bool;
	@:optional var continuesSection:Bool; //(the rest of the last section's beats, of V-Slice songs, see `VSliceConvert.convertChart()`)
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var events:Array<Dynamic>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var arrowSkin:String;
	public var splashSkin:String;
	public var gameOverChar:String;
	public var gameOverSound:String;
	public var gameOverLoop:String;
	public var gameOverEnd:String;
	public var disableNoteRGB:Bool = false;
	public var speed:Float = 1;
	public var stage:String;
	public var player1:String = 'bf';
	public var player2:String = 'dad';
	public var gfVersion:String = 'gf';
	public var format:String = 'psych_v1';

	public static function convert(songJson:Dynamic) // Convert old charts to psych_v1 format
	{
		if(songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			if(Reflect.hasField(songJson, 'player3')) Reflect.deleteField(songJson, 'player3');
		}

		if(songJson.events == null)
		{
			songJson.events = [];
			for (secNum in 0...songJson.notes.length)
			{
				var sec:SwagSection = songJson.notes[secNum];

				var i:Int = 0;
				var notes:Array<Dynamic> = sec.sectionNotes;
				var len:Int = notes.length;
				while(i < len)
				{
					var note:Array<Dynamic> = notes[i];
					if(note[1] < 0)
					{
						songJson.events.push([note[0], [[note[2], note[3], note[4]]]]);
						notes.remove(note);
						len = notes.length;
					}
					else i++;
				}
			}
		}

		var sectionsData:Array<SwagSection> = songJson.notes;
		if(sectionsData == null) return;

		// (once, before the notes are moved: "mania" is told apart by the columns they use)
		var keys:Int = backend.ExtraKeys.countOf(songJson); //(4, unless the song has another number of arrows)
		for (section in sectionsData)
		{
			var beats:Null<Float> = cast section.sectionBeats;
			if (beats == null || Math.isNaN(beats))
			{
				section.sectionBeats = 4;
				if(Reflect.hasField(section, 'lengthInSteps')) Reflect.deleteField(section, 'lengthInSteps');
			}

			for (note in section.sectionNotes)
			{
				var gottaHitNote:Bool = (note[1] < keys) ? section.mustHitSection : !section.mustHitSection;
				note[1] = (note[1] % keys) + (gottaHitNote ? 0 : keys);

				if(!Std.isOfType(note[3], String))
					note[3] = Note.defaultNoteTypes[note[3]]; //compatibility with Week 7 and 0.1-0.3 psych charts
			}
		}
	}

	public static var chartPath:String;
	public static var loadedSongName:String;
	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		if(folder == null) folder = jsonInput;
		PlayState.SONG = getChart(jsonInput, folder);
		loadedSongName = folder;
		chartPath = _lastPath;
		#if windows
		// prevent any saving errors by fixing the path on Windows (being the only OS to ever use backslashes instead of forward slashes for paths)
		chartPath = chartPath.replace('/', '\\');
		#end

		// A chart that came from a V-Slice song has no Psych chart file: the path above is where one would be, and nothing should ever be saved there.
		// Its changes go back to the V-Slice files it came from (see PolymodCompat.saveChart())
		if(_lastFromVSlice) chartPath = null;
		// (nor over a Codename Engine chart: saving asks where the Psych one goes)
		if(CodenameChart.lastWasCodename) chartPath = null;
		StageData.loadDirectory(PlayState.SONG);
		return PlayState.SONG;
	}

	static var _lastPath:String;
	static var _lastFromVSlice:Bool = false; //if the last chart was made out of the V-Slice files of a mod instead of being read from a Psych chart
	public static function getChart(jsonInput:String, ?folder:String):SwagSong
	{
		if(folder == null) folder = jsonInput;
		var rawData:String = null;
		
		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		_lastPath = Paths.json('$formattedFolder/$formattedSong');
		_lastFromVSlice = false;

		#if MODS_ALLOWED
		// Songs from Polymod mods are converted from the V-Slice format, unless that same mod has a Psych chart for them.
		// One from somewhere else (another mod that happens to have a song with the same name) isn't this song's chart
		var ownFolder:String = Paths.mods(Mods.currentModDirectory + '/');
		if(Mods.currentModDirectory == null || Mods.currentModDirectory.length < 1 || !_lastPath.startsWith(ownFolder) || !FileSystem.exists(_lastPath))
		{
			var vsliceChart:SwagSong = PolymodCompat.getChart(jsonInput, folder);
			if(vsliceChart != null)
			{
				_lastFromVSlice = true;
				return vsliceChart;
			}
		}

		if(FileSystem.exists(_lastPath))
			rawData = File.getContent(_lastPath);
		else
		#end
			rawData = Assets.getText(_lastPath);

		return rawData != null ? parseJSON(rawData, jsonInput, 'psych_v1', _lastPath) : null;
	}

	/**
	 * @param path  Where the chart's file is, if it's known: a Codename Engine chart's "meta.json" (its BPM) is looked for next to it
	 */
	public static function parseJSON(rawData:String, ?nameForError:String = null, ?convertTo:String = 'psych_v1', ?path:String):SwagSong
	{
		var songJson:SwagSong = cast Json.parse(rawData);
		CodenameChart.lastWasCodename = false;
		// Codename Engine's charts are turned into Psych's (see backend.CodenameChart)
		if(CodenameChart.isCodename(songJson)) return CodenameChart.toPsych(songJson, (path != null) ? path : nameForError, nameForError);
		if(Reflect.hasField(songJson, 'song'))
		{
			var subSong:SwagSong = Reflect.field(songJson, 'song');
			if(subSong != null && Type.typeof(subSong) == TObject)
				songJson = subSong;
		}

		if(convertTo != null && convertTo.length > 0)
		{
			var fmt:String = songJson.format;
			if(fmt == null) fmt = songJson.format = 'unknown';

			switch(convertTo)
			{
				case 'psych_v1':
					if(!fmt.startsWith('psych_v1')) //Convert to Psych 1.0 format
					{
						trace('converting chart $nameForError with format $fmt to psych_v1 format...');
						songJson.format = 'psych_v1_convert';
						songJson.oldPsychChart = true;
						convert(songJson);
					}
			}
		}
		return songJson;
	}
}
