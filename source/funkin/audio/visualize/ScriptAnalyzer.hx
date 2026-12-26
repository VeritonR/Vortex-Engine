package funkin.audio.visualize;

#if funkin.vis
import funkin.vis.dsp.SpectralAnalyzer;
import lime.media.AudioBuffer;
import lime.media.AudioSource;

/**
 * The `SpectralAnalyzer` of the visualizers: the engine's speakers and the ones V-Slice scripts make.
 *
 * - The library's reads outside the audio when the song is at its very end (or its sound is already gone), which stopped what draws
 *   with it: here it gives empty bars then (see `states.stages.objects.ABotSpeaker.canRead()`).
 * - The library's reads the raw audio of the whole song, which a song played straight from its file doesn't have (`Paths.songStreamFile()`).
 *   Turning all of it into raw audio when the song started stopped the game for a third of a second on a fast computer, right on
 *   the song's first notes. Only the little that's playing is read here, from the file (`SongWindow`).
 */
@:keep
class ScriptAnalyzer extends SpectralAnalyzer
{
	var bandCount:Int;
	var window:SongWindow = null;

	public function new(source:AudioSource, barCount:Int, maxDelta:Float = 0.01, peakHold:Int = 30)
	{
		var buffer:AudioBuffer = (source != null) ? source.buffer : null;
		var file:String = (buffer != null && buffer.data == null) ? backend.SoundLoader.streamFileOf(buffer) : null;
		if(file != null) window = SongWindow.open(file, buffer);
		if(window == null && buffer != null) backend.SoundLoader.fillBuffer(buffer); //(the whole of it, as the library wants it)

		super(source, barCount, maxDelta, peakHold);
		bandCount = barCount;
		if(window != null)
		{
			audioSource = window.source;
			audioClip = window.clip;
		}
	}

	/**
	 * If there's audio to read where the song is now.
	 */
	public function canReadWindow():Bool
	{
		var music:flixel.sound.FlxSound = FlxG.sound.music;
		return window != null && music != null && music.length > 0 && music.time <= music.length && window.moveTo(music.time / 1000, fftN);
	}

	public inline function readsWindow():Bool return window != null;

	override public function getLevels(?levels:Array<Bar>):Array<Bar>
	{
		if(states.stages.objects.ABotSpeaker.canRead(this)) return super.getLevels(levels);

		if(levels == null) levels = [];
		levels.resize(bandCount);
		for (i in 0...bandCount) levels[i] = {value: 0, peak: 0};
		return levels;
	}
}

/**
 * The audio of a file around the place the song is at, read a bit at a time by a reader of its own (the one that plays isn't touched).
 */
private class SongWindow
{
	static inline final CHUNK:Int = 4096; //samples read at a time (a tenth of a second)

	public var source:AudioSource; //what the library reads: the samples asked for and nothing else
	public var clip:WindowClip;

	var reader:lime.media.vorbis.VorbisFile;
	var rate:Int;
	var frameSize:Int; //the bytes of a sample on all channels
	var chunk:haxe.io.Bytes;
	var chunkStart:Int = 0;
	var chunkLength:Int = 0;

	public static function open(file:String, buffer:AudioBuffer):SongWindow
	{
		try
		{
			var reader = lime.media.vorbis.VorbisFile.fromFile(backend.MobileStorage.forLime(file));
			return (reader != null) ? new SongWindow(reader, buffer) : null;
		}
		catch(e:Dynamic) trace('Could not read "$file" for a visualizer: $e');
		return null;
	}

	function new(reader:lime.media.vorbis.VorbisFile, like:AudioBuffer)
	{
		this.reader = reader;
		rate = like.sampleRate;
		frameSize = like.channels * 2;

		var buffer:AudioBuffer = new AudioBuffer();
		buffer.bitsPerSample = 16;
		buffer.channels = like.channels;
		buffer.sampleRate = rate;
		source = new AudioSource();
		source.buffer = buffer;
		clip = new WindowClip(rate);
	}

	/**
	 * Puts that many samples from that second of the song where the library reads them. False when there are none (past the end).
	 */
	public function moveTo(seconds:Float, count:Int):Bool
	{
		var start:Int = Std.int(seconds * rate);
		if(start < 0) return false;

		var end:Int = chunkStart + chunkLength;
		if(start < chunkStart || start + count > end)
		{
			var room:Int = count + CHUNK;
			if(chunk == null || chunk.length < room * frameSize)
			{
				chunk = haxe.io.Bytes.alloc(room * frameSize);
				chunkLength = 0;
				end = chunkStart = -1;
			}

			// The song went on: what was read of it stays, or a little is read past. Anywhere else (the first time, the song's time changed) it seeks
			if(chunkLength > 0 && start >= chunkStart && start - end < rate)
			{
				while(start > end)
				{
					var skipped:Int = read(0, Std.int(Math.min(room, start - end)));
					if(skipped < 1) return empty(end);
					end += skipped;
					chunkLength = 0;
				}
				var kept:Int = (chunkLength > 0) ? end - start : 0;
				if(kept > 0) chunk.blit(0, chunk, (start - chunkStart) * frameSize, kept * frameSize);
				chunkLength = kept;
			}
			else
			{
				reader.pcmSeek(start);
				chunkLength = 0;
			}
			chunkStart = start;
			while(chunkLength < count)
			{
				var got:Int = read(chunkLength, room - chunkLength);
				if(got < 1) break;
				chunkLength += got;
			}
		}
		if(chunkLength <= start - chunkStart) return false;

		// (silence after the end)
		var size:Int = count * frameSize;
		var data:lime.utils.UInt8Array = source.buffer.data;
		if(data == null || data.length != size)
		{
			data = source.buffer.data = new lime.utils.UInt8Array(size);
			clip.setData(data);
		}
		var bytes:haxe.io.Bytes = data.buffer;
		var there:Int = Std.int(Math.min(size, (chunkLength - (start - chunkStart)) * frameSize));
		bytes.blit(0, chunk, (start - chunkStart) * frameSize, there);
		if(there < size) bytes.fill(there, size - there, 0);
		return true;
	}

	function empty(at:Int):Bool
	{
		chunkStart = at;
		chunkLength = 0;
		return false;
	}

	// How many samples it could read there, a piece of the file at a time
	function read(position:Int, count:Int):Int
	{
		var got:Int = reader.read(chunk, position * frameSize, count * frameSize);
		return (got > 0) ? Std.int(got / frameSize) : 0;
	}
}

private class WindowClip implements funkin.vis.AudioClip
{
	public var audioBuffer(default, null):funkin.vis.AudioBuffer;
	public var currentFrame(get, never):Int;
	public var source:Dynamic = null;
	var rate:Float;

	public function new(rate:Float)
	{
		this.rate = rate;
		audioBuffer = new funkin.vis.AudioBuffer(null, rate);
	}

	public function setData(data:lime.utils.UInt8Array):Void audioBuffer = new funkin.vis.AudioBuffer(cast data, rate);

	function get_currentFrame():Int return 0; //(it's all from where the song is)
}
#end
