package funkin.audio.waveform;

// (V-Slice's own imports, from its funkin/import.hx: this file is V-Slice's)
#if !macro
import funkin.util.Constants;
import funkin.Assets;
import funkin.Paths;
import funkin.Preferences;
import flixel.FlxG;
import haxe.ds.Option;

using Lambda;
using StringTools;
using thx.Arrays;
using funkin.util.tools.ArraySortTools;
using funkin.util.tools.ArrayTools;
using funkin.util.tools.FloatTools;
using funkin.util.tools.Int64Tools;
using funkin.util.tools.IntTools;
using funkin.util.tools.IteratorTools;
using funkin.util.tools.MapTools;
using funkin.util.tools.SongEventDataArrayTools;
using funkin.util.tools.SongNoteDataArrayTools;
using funkin.util.tools.StringTools;
using funkin.util.AnsiUtil;
#end

@:nullSafety
class WaveformDataParser
{
  @:native('int16_max')
  static final INT16_MAX:Int = 32767;
  @:native('int16_min')
  static final INT16_MIN:Int = -32768;
  @:native('int8_max')
  static final INT8_MAX:Int = 127;
  @:native('int8_min')
  static final INT8_MIN:Int = -128;

	// The shapes of the sounds' audio already worked out, by the sound (it's done once for each: a whole song takes a moment). The last
	// few, the music changes every song
	static var waveforms:Array<{sound:openfl.media.Sound, data:Null<WaveformData>}> = [];

	public static function cachedWaveform(sound:Null<flixel.sound.FlxSound>):Null<WaveformData>
	{
		if(sound == null) return null;
		var audio:Null<openfl.media.Sound> = null;
		@:privateAccess audio = sound._sound;
		if(audio == null) return null;
		for (known in waveforms) if(known.sound == audio) return known.data;

		var data:Null<WaveformData> = interpretFlxSound(sound);
		waveforms.push({sound: audio, data: data}); //(null too: a sound played from its file has no audio to look at, it's not tried again)
		if(waveforms.length > 3) waveforms.shift();
		return data;
	}

  public static function interpretFlxSound(sound:Null<flixel.sound.FlxSound>, samplesPerPoint:Int = 256, mono:Bool = false):Null<WaveformData>
  {
    if (sound == null) return null;

    // (a song's track played straight from its file is read whole for it, see Paths.songStreamFile)
    @:privateAccess backend.SoundLoader.fillStreamData(sound._sound);

    // Method 1. This only works if the sound has been played before.
    @:privateAccess
    var soundBuffer:Null<lime.media.AudioBuffer> = sound?._channel?.__audioSource?.buffer;

    if (soundBuffer == null)
    {
      // Method 2. This works if the sound has not been played before.
      @:privateAccess
      soundBuffer = sound?._sound?.__buffer;

      if (soundBuffer == null)
      {
        trace('[WAVEFORM] Failed to interpret FlxSound: ${sound}');
        return null;
      }
      else
      {
        // trace('[WAVEFORM] Method 2 worked.');
      }
    }
    else
    {
      // trace('[WAVEFORM] Method 1 worked.');
    }

    return interpretAudioBuffer(soundBuffer, samplesPerPoint, mono);
  }

  /**
   * @param samplesPerPoint How many audio samples each data point covers (0.9).
   * @param mono Merge every channel into one, which halves the memory for stereo audio (0.9).
   */
  public static function interpretAudioBuffer(soundBuffer:lime.media.AudioBuffer, samplesPerPoint:Int = 256, mono:Bool = false):Null<WaveformData>
  {
    var inputChannels = soundBuffer.channels;
    var channels = mono ? 1 : inputChannels;
    var bitsPerSample = soundBuffer.bitsPerSample;
    if (samplesPerPoint < 1) samplesPerPoint = 256;

    // TODO: Make this work better on HTML5.
    var soundData:lime.utils.Int16Array = cast soundBuffer.data;
    // VORTEX: a sound played from its file (streamed) has no audio here, only what's being played
    if (soundData == null || inputChannels < 1) return null;

    // (as 0.9: Lime decodes 16 bit audio into an Int16Array, so its length is already in samples and not bytes)
    var soundDataSampleCount:Int = Std.int(Math.ceil(soundData.length / inputChannels));
    var outputPointCount:Int = Std.int(Math.ceil(soundDataSampleCount / samplesPerPoint));

    // Pre-allocate Vector with exact final size for better performance and memory efficiency
    var outputDataLength:Int = outputPointCount * channels * 2;
    var outputData = new haxe.ds.Vector<Int>(outputDataLength);

    // Reusable min/max tracking arrays to avoid allocation in the loop
    var minValues = new haxe.ds.Vector<Int>(channels);
    var maxValues = new haxe.ds.Vector<Int>(channels);

    for (pointIndex in 0...outputPointCount)
    {
      var rangeStart:Int = pointIndex * samplesPerPoint;
      var rangeEnd:Int = Std.int(Math.min(rangeStart + samplesPerPoint, soundDataSampleCount));

      // Reset min/max values for this range
      for (i in 0...channels)
      {
        minValues[i] = bitsPerSample == 16 ? INT16_MAX : INT8_MAX;
        maxValues[i] = bitsPerSample == 16 ? INT16_MIN : INT8_MIN;
      }

      // Process all samples in this range
      for (sampleIndex in rangeStart...rangeEnd)
      {
        for (channelIndex in 0...inputChannels)
        {
          var sampleValue:Int = soundData[sampleIndex * inputChannels + channelIndex];
          var outputChannel:Int = mono ? 0 : channelIndex;

          if (sampleValue < minValues[outputChannel]) minValues[outputChannel] = sampleValue;
          if (sampleValue > maxValues[outputChannel]) maxValues[outputChannel] = sampleValue;
        }
      }

      // Write directly to final positions in output Vector
      var baseIndex:Int = pointIndex * channels * 2;
      for (channelIndex in 0...channels)
      {
        outputData[baseIndex + channelIndex * 2] = minValues[channelIndex];
        outputData[
          baseIndex + channelIndex * 2 + 1
        ] = maxValues[channelIndex];
      }
    }

    var result = new WaveformData(null, channels, soundBuffer.sampleRate, samplesPerPoint, bitsPerSample, outputPointCount, outputData.toArray());

    return result;
  }

  public static function parseWaveformData(path:String):Null<WaveformData>
  {
    var rawJson:String = openfl.Assets.getText(path).trim();
    return parseWaveformDataString(rawJson, path);
  }

  public static function parseWaveformDataString(contents:String, ?fileName:String):Null<WaveformData>
  {
    var parser = new json2object.JsonParser<WaveformData>();
    parser.ignoreUnknownVariables = false;
    trace('[WAVEFORM] Parsing waveform data: ${contents}');
    parser.fromJson(contents, fileName);

    if (parser.errors.length > 0)
    {
      printErrors(parser.errors, fileName);
      return null;
    }
    return parser.value;
  }

  static function printErrors(errors:Array<json2object.Error>, id:String = ''):Void
  {
    trace('[WAVEFORM] Failed to parse waveform data: ${id}');

    for (error in errors)
    {
      funkin.data.DataError.printError(error);
    }
  }
}
