package funkin.play.event;

import funkin.data.song.SongData.SongEventData;
import funkin.modding.events.ScriptEvent.CustomEventScriptEvent;

/**
 * V-Slice 0.9's custom event ("CustomEvent" on the chart): a named event that lasts some steps, which scripts follow on their
 * `onCustomEvent(event)` with how far along it is (`event.progress`, `event.eased`). Its values: `name`, `offset` (ms), `duration`
 * (steps), `ease`, `easeDir` and `params` (a list of names and values, read with `CustomSongEvent.param(data, name)`).
 *
 * The engine starts it when the chart gets to it (`backend.VSliceScripts.runBuiltInEvent()`), and `funkin.play.PlayState`'s
 * `customEvents` tells the scripts about it every frame, like 0.9's `PlayState.update()`.
 */
class CustomSongEvent extends SongEvent
{
	public static final KIND:String = 'CustomEvent';
	public static final PARAMS_FIELD:String = 'params';

	public static function nameOf(data:SongEventData):String
	{
		if(data == null || data.eventKind != KIND) return '';
		var name:String = data.getString('name');
		return (name != null) ? name : '';
	}

	public static function paramsOf(data:SongEventData):Array<CustomEventParam>
	{
		return readParams((data != null) ? data.getDynamic(PARAMS_FIELD) : null);
	}

	public static function readParams(raw:Dynamic):Array<CustomEventParam>
	{
		var result:Array<CustomEventParam> = [];
		if(raw == null || !Std.isOfType(raw, Array)) return result;
		var list:Array<Dynamic> = cast raw;
		for (entry in list)
		{
			if(entry == null) continue;
			var name:Dynamic = Reflect.field(entry, 'name');
			var value:Dynamic = Reflect.field(entry, 'value');
			result.push({name: (name != null) ? Std.string(name) : '', value: (value != null) ? Std.string(value) : ''});
		}
		return result;
	}

	public static function copyParams(params:Array<CustomEventParam>):Array<CustomEventParam>
		return [for (param in params) {name: param.name, value: param.value}];

	public static function param(data:SongEventData, name:String):Null<String>
	{
		for (entry in paramsOf(data))
			if(entry.name == name) return entry.value;
		return null;
	}

	public static function paramFloat(data:SongEventData, name:String, defaultValue:Float = 0):Float
	{
		var text:Null<String> = param(data, name);
		if(text == null) return defaultValue;
		var value:Float = Std.parseFloat(text);
		return Math.isNaN(value) ? defaultValue : value;
	}

	public static function paramInt(data:SongEventData, name:String, defaultValue:Int = 0):Int
	{
		var text:Null<String> = param(data, name);
		if(text == null) return defaultValue;
		var value:Null<Int> = Std.parseInt(text);
		return (value != null) ? value : defaultValue;
	}

	public static function paramBool(data:SongEventData, name:String, defaultValue:Bool = false):Bool
	{
		var text:Null<String> = param(data, name);
		if(text == null) return defaultValue;
		return isTrue(text);
	}

	// (a list is its values with commas between them: "1, 2, 3")
	public static function paramList(data:SongEventData, name:String):Array<String>
	{
		var text:Null<String> = param(data, name);
		if(text == null || StringTools.trim(text).length == 0) return [];
		return [for (part in text.split(',')) StringTools.trim(part)];
	}

	public static function paramBoolList(data:SongEventData, name:String):Array<Bool>
		return [for (part in paramList(data, name)) isTrue(part)];

	public static function paramFloatList(data:SongEventData, name:String):Array<Float>
	{
		var result:Array<Float> = [];
		for (part in paramList(data, name))
		{
			var value:Float = Std.parseFloat(part);
			result.push(Math.isNaN(value) ? 0 : value);
		}
		return result;
	}

	static function isTrue(text:String):Bool
		return ['true', 'yes', 'on', '1'].contains(StringTools.trim(text).toLowerCase());

	public function new()
	{
		super(KIND, {processOldEvents: true});
	}

	static var tagCache:Map<String, String> = [];

	/** The two letters the chart editor shows for an event of this name. */
	public static function tagFor(name:Null<String>):String
	{
		if(name == null) return '';
		var cached:Null<String> = tagCache.get(name);
		if(cached != null) return cached;
		var words:Array<String> = ~/[^A-Za-z0-9]+/g.split(name).filter(word -> word.length > 0);
		if(words.length == 1) words = ~/([a-z0-9])(?=[A-Z])/g.replace(words[0], '$1 ').split(' ');
		var tag:String = (words.length == 0) ? '' : (words.length == 1) ? words[0].substr(0, 2).toUpperCase() : (words[0].charAt(0) + words[1].charAt(0)).toUpperCase();
		tagCache.set(name, tag);
		return tag;
	}

	override public function handleEvent(data:SongEventData):Void
	{
		var playState:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(playState != null) playState.customEvents.start(data);
	}

	override public function calculateActivationTime(data:SongEventData, ?conductor:Dynamic):Float
	{
		return super.calculateActivationTime(data, conductor) + activationTimeOf(data) - data.time;
	}

	/** When it starts, in ms of the song: its place on the chart and its offset. */
	public static function activationTimeOf(data:SongEventData):Float
	{
		var offset:Null<Float> = data.getFloat('offset');
		return data.time + ((offset != null) ? offset : 0);
	}

	public static function durationStepsOf(data:SongEventData):Float
	{
		var steps:Null<Float> = data.getFloat('duration');
		return Math.max(0, (steps != null) ? steps : 0);
	}

	public static function easeOf(data:SongEventData):Float->Float
	{
		var ease:String = data.getString('ease');
		if(ease == null || ease == 'linear') return flixel.tweens.FlxEase.linear;
		var dir:String = data.getString('easeDir');
		var func:Dynamic = Reflect.field(flixel.tweens.FlxEase, ease + ((dir != null) ? dir : 'InOut'));
		return Reflect.isFunction(func) ? func : flixel.tweens.FlxEase.linear;
	}

	override public function getTitle():String return 'Custom Event';
}

typedef CustomEventParam =
{
	var name:String;
	var value:String;
}

/**
 * The custom events going on in a song, which tells the scripts about them every frame (`update()`), like 0.9's.
 */
class CustomEventRunner
{
	var active:Array<RunningCustomEvent> = [];

	public function new() {}

	public function clear():Void
	{
		active = [];
	}

	public function start(data:SongEventData, ?conductor:funkin.Conductor):Void
	{
		if(data == null) return;
		if(conductor == null) conductor = funkin.Conductor.instance;
		var startMs:Float = CustomSongEvent.activationTimeOf(data);
		var steps:Float = CustomSongEvent.durationStepsOf(data);
		var endMs:Float = (steps > 0) ? conductor.getStepTimeInMs(conductor.getTimeInSteps(startMs) + steps) : startMs;
		active.push({data: data, startMs: startMs, endMs: endMs, started: false});
	}

	public function update(songMs:Float, dispatch:CustomEventScriptEvent->Void, isReplay:Bool = false, ?finished:Bool):Void
	{
		if(active.length == 0) return;
		for (entry in active.copy())
		{
			if(songMs < entry.startMs)
			{
				if(entry.started) active.remove(entry);
				continue;
			}
			var durationMs:Float = entry.endMs - entry.startMs;
			var progress:Float = (durationMs > 0) ? Math.min(1, Math.max(0, (songMs - entry.startMs) / durationMs)) : 1;
			var isLast:Bool = progress >= 1;
			if(finished != null && finished != isLast) continue;
			var eased:Float = isLast ? 1 : CustomSongEvent.easeOf(entry.data)(progress);
			var isFirst:Bool = !entry.started;
			entry.started = true;
			if(isLast) active.remove(entry);
			dispatch(new CustomEventScriptEvent(entry.data, progress, eased, Math.max(0, songMs - entry.startMs), durationMs, isFirst, isLast, isReplay));
		}
	}
}

typedef RunningCustomEvent =
{
	var data:SongEventData;
	var startMs:Float;
	var endMs:Float;
	var started:Bool;
}
