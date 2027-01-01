// VORTEX ENGINE: copy of hxvlc 2.3.5's "hxvlc/impl/output/VideoOutput.hx" with two changes, see "fixes/README.md": a video stopped
// while it starts doesn't freeze the game, and LibVLC can hand over a
// video's pictures the way they're stored (`planar`: I420, its brightness and its two colors apart) instead of turning them into RGB.
package hxvlc.impl.output;

import cpp.CastCharStar;
import cpp.Function;
import cpp.NativeArray;
import cpp.RawPointer;
import cpp.Stdlib;
import cpp.UInt32;
import cpp.VoidStarConstStar;

import haxe.atomic.AtomicBool;
import haxe.io.BytesData;

import hxvlc.impl.externs.LibVLC;

import sys.thread.Mutex;

/** Represents a LibVLC video output handler that receives decoded frames through native callbacks. */
class VideoOutput
{
	/** Called when video frame data is ready to be displayed. */
	public var onDisplay:Null<(pixels:Null<BytesData>) -> Void>;

	/** Called when the video format is set up with dimensions. */
	public var onFormatSetup:Null<(width:Int, height:Int) -> Void>;

	// VORTEX ENGINE: if the pictures of the next video can come as I420 (set by who draws them), and if this one's do. In that case
	// `pixels` has the three planes one after the other: the brightness (`pitch` wide, `lines` tall) and the two colors (half of that)
	@:noCompletion
	private var allowPlanar:Bool = false;

	@:noCompletion
	private var planar:Bool = false;

	@:noCompletion
	private var pitch:Int = 0;

	@:noCompletion
	private var lines:Int = 0;

	@:noCompletion
	private var mutex:Mutex;

	@:noCompletion
	private var width:Null<Int>;

	@:noCompletion
	private var height:Null<Int>;

	@:noCompletion
	private var pixels:Null<BytesData>;

	@:noCompletion
	private var outputWidth:Null<Int>;

	@:noCompletion
	private var outputHeight:Null<Int>;

	@:noCompletion
	private var chroma:Null<String>;

	@:noCompletion
	private var bytesPerPixel:Int;

	@:noCompletion
	private var nativeMediaPlayer:RawPointer<LibVLC_Media_Player_T>;

	@:noCompletion
	private var frameAllowed:AtomicBool;

	@:noCompletion
	private var framePending:AtomicBool;

	/**
	 * Creates a new VideoOutput instance for rendering video frames.
	 * 
	 * NOTE: In order to force the output size, you need to set both `outputWidth` and `outputHeight`, otherwise itll be ignored.
	 * 
	 * @param mediaPlayer The media player to attach LibVLC video callbacks to.
	 * @param width (Optional) Pixel width to force the LibVLC output to.
	 * @param height (Optional) Pixel height to force the LibVLC output to.
	 * @param chroma Pixel chroma string (e.g. "RV32").
	 * @param bytesPerPixel Number of bytes per pixel for the chosen chroma.
	 */
	public function new(mediaPlayer:MediaPlayer, ?outputWidth:Int, ?outputHeight:Int, chroma:String, bytesPerPixel:Int):Void
	{
		if (mediaPlayer.nativeMediaPlayer == null)
			return;

		this.mutex = new Mutex();
		this.outputWidth = outputWidth;
		this.outputHeight = outputHeight;
		this.chroma = chroma;
		this.bytesPerPixel = bytesPerPixel;
		this.nativeMediaPlayer = mediaPlayer.nativeMediaPlayer;
		this.frameAllowed = new AtomicBool(true);
		this.framePending = new AtomicBool(false);

		LibVLC.video_set_callbacks(nativeMediaPlayer, Function.fromStaticFunction(VideoOutputCallbacks.videoLock),
			Function.fromStaticFunction(VideoOutputCallbacks.videoUnlock), Function.fromStaticFunction(VideoOutputCallbacks.videoDisplay),
			untyped __cpp__('this'));

		@:nullSafety(Off)
		LibVLC.video_set_format_callbacks(nativeMediaPlayer, Function.fromStaticFunction(VideoOutputCallbacks.videoFormatSetup), null);
	}

	/** Lets exactly one frame through while the player is not playing. */
	public function invalidate():Void
	{
		frameAllowed.store(true);
	}
}

@:access(hxvlc.impl.output.VideoOutput)
@:unreflective
private class VideoOutputCallbacks
{
	@:noCompletion
	@:noDebug
	@:unreflective
	public static function videoLock(data:RawPointer<cpp.Void>, p_pixels:RawPointer<RawPointer<cpp.Void>>):cpp.RawPointer<cpp.Void>
	{
		final videoOutput:VideoOutput = untyped __cpp__('reinterpret_cast<VideoOutput_obj *>({0})', data);

		if (videoOutput != null)
		{
			untyped __cpp__('int stackBase');

			untyped __cpp__('hx::SetTopOfStack(&stackBase, true)');

			videoOutput.mutex.acquire();

			if (videoOutput.pixels != null)
			{
				p_pixels[0] = untyped NativeArray.getBase(videoOutput.pixels).getBase();

				// VORTEX ENGINE: see `allowPlanar`
				if (videoOutput.planar)
				{
					final luma:Int = videoOutput.pitch * videoOutput.lines;

					untyped __cpp__('{0}[1] = (char *){0}[0] + {1}; {0}[2] = (char *){0}[1] + {1} / 4', p_pixels, luma);
				}
			}

			untyped __cpp__('hx::SetTopOfStack((int *)0, true)');
		}

		@:nullSafety(Off)
		return null;
	}

	@:noCompletion
	@:noDebug
	@:unreflective
	public static function videoUnlock(data:RawPointer<cpp.Void>, id:RawPointer<cpp.Void>, p_pixels:VoidStarConstStar):Void
	{
		final videoOutput:VideoOutput = untyped __cpp__('reinterpret_cast<VideoOutput_obj *>({0})', data);

		if (videoOutput != null)
		{
			untyped __cpp__('int stackBase');

			untyped __cpp__('hx::SetTopOfStack(&stackBase, true)');

			videoOutput.mutex.release();

			untyped __cpp__('hx::SetTopOfStack((int *)0, true)');
		}
	}

	@:noCompletion
	@:noDebug
	@:unreflective
	public static function videoDisplay(opaque:RawPointer<cpp.Void>, picture:RawPointer<cpp.Void>):Void
	{
		final videoOutput:VideoOutput = untyped __cpp__('reinterpret_cast<VideoOutput_obj *>({0})', opaque);

		if (videoOutput != null)
		{
			untyped __cpp__('int stackBase');

			untyped __cpp__('hx::SetTopOfStack(&stackBase, true)');

			if (LibVLC.media_player_is_playing(videoOutput.nativeMediaPlayer) != 0 || videoOutput.frameAllowed.exchange(false))
			{
				videoOutput.framePending.store(true);

				if (videoOutput.onDisplay != null)
				{
					videoOutput.mutex.acquire();

					videoOutput.onDisplay(videoOutput.pixels);

					videoOutput.mutex.release();
				}
			}

			untyped __cpp__('hx::SetTopOfStack((int *)0, true)');
		}
	}

	@:noCompletion
	@:noDebug
	@:nullSafety(Off)
	@:unreflective
	public static function videoFormatSetup(opaque:RawPointer<RawPointer<cpp.Void>>, chroma:CastCharStar, width:RawPointer<UInt32>, height:RawPointer<UInt32>,
			pitches:RawPointer<UInt32>, lines:RawPointer<UInt32>):UInt32
	{
		final videoOutput:VideoOutput = untyped __cpp__('reinterpret_cast<VideoOutput_obj *>(*{0})', opaque);

		if (videoOutput != null && videoOutput.onFormatSetup != null && videoOutput.chroma != null && videoOutput.bytesPerPixel > 0)
		{
			untyped __cpp__('int stackBase');

			untyped __cpp__('hx::SetTopOfStack(&stackBase, true)');

			#if HXCPP_GC_GENERATIONAL
			untyped __cpp__('HX_CTX = HX_CTX_GET');
			#end

			// VORTEX ENGINE: see `allowPlanar`. Only for the usual videos, stored like this: any other kind is still turned into RGB by LibVLC
			var stored:Bool = false;

			untyped __cpp__('{0} = memcmp({1}, "I420", 4) == 0 || memcmp({1}, "YV12", 4) == 0 || memcmp({1}, "NV12", 4) == 0', stored, chroma);

			final planar:Bool = stored && videoOutput.allowPlanar;

			final outputChroma:String = planar ? 'I420' : videoOutput.chroma;

			Stdlib.nativeMemcpy(untyped chroma, untyped cpp.CastCharStar.fromString(outputChroma), outputChroma.length);

			videoOutput.mutex.acquire();

			videoOutput.planar = planar;

			videoOutput.frameAllowed.store(true);

			if ((videoOutput.outputWidth != null && videoOutput.outputWidth > 0)
				&& (videoOutput.outputHeight != null && videoOutput.outputHeight > 0))
			{
				width[0] = videoOutput.outputWidth;
				height[0] = videoOutput.outputHeight;
			}
			else
			{
				final originalWidth:UInt32 = width[0];
				final originalHeight:UInt32 = height[0];

				if (!calculateVideoSize(videoOutput.nativeMediaPlayer, width, height))
				{
					width[0] = originalWidth;
					height[0] = originalHeight;
				}
			}

			videoOutput.width = width[0];
			videoOutput.height = height[0];

			var size:Int = videoOutput.width * videoOutput.height * videoOutput.bytesPerPixel;

			if (planar)
			{
				// (multiples of 32, as LibVLC asks for)
				videoOutput.pitch = Math.ceil(videoOutput.width / 32) * 32;
				videoOutput.lines = Math.ceil(videoOutput.height / 32) * 32;

				size = Std.int(videoOutput.pitch * videoOutput.lines * 3 / 2);

				pitches[0] = videoOutput.pitch;
				lines[0] = videoOutput.lines;
				pitches[1] = pitches[2] = videoOutput.pitch >> 1;
				lines[1] = lines[2] = videoOutput.lines >> 1;
			}
			else
			{
				pitches[0] = videoOutput.width * videoOutput.bytesPerPixel;
				lines[0] = videoOutput.height;
			}

			if (videoOutput.pixels == null)
				videoOutput.pixels = new BytesData();

			NativeArray.setSize(videoOutput.pixels, size);

			videoOutput.onFormatSetup(videoOutput.width, videoOutput.height);

			videoOutput.mutex.release();

			untyped __cpp__('hx::SetTopOfStack((int *)0, true)');

			return 1;
		}

		return 0;
	}

	/**
	 * @see https://github.com/obsproject/obs-studio/blob/5d1f0efc43c64c25f5edd4101bc1f0013bcacb60/plugins/vlc-video/vlc-video-source.c#L385
	 */
	@:noCompletion
	@:noDebug
	@:unreflective
	public static function calculateVideoSize(mediaPlayer:RawPointer<LibVLC_Media_Player_T>, width:RawPointer<UInt32>, height:RawPointer<UInt32>):Bool
	{
		if (mediaPlayer != null)
		{
			final currentMediaItem:RawPointer<LibVLC_Media_T> = LibVLC.media_player_get_media(mediaPlayer);

			if (currentMediaItem != null)
			{
				final tracks:RawPointer<RawPointer<LibVLC_Media_Track_T>> = untyped NULL;

				final count:UInt32 = LibVLC.media_tracks_get(currentMediaItem, RawPointer.addressOf(tracks));

				// VORTEX ENGINE: LibVLC isn't asked which track is playing (`video_get_track()`). It answers once nothing is using the player, and a
				// `stop()` holds it until the thread this runs on is done: the game froze when a video was stopped while it was starting.
				// It's the only video track nearly always. With more, the one of the size closest to what LibVLC says it's showing
				var playing:Int = -1;
				var closest:Float = 0;

				for (i in 0...count)
				{
					final track:RawPointer<LibVLC_Media_Track_T> = tracks[i];

					if (track[0].i_type != LibVLC_Track_Video)
						continue;

					final away:Float = Math.abs((track[0].video[0].i_width : Int) - (width[0] : Int)) + Math.abs((track[0].video[0].i_height : Int) - (height[0] : Int));

					if (playing < 0 || away < closest)
					{
						playing = i;
						closest = away;
					}
				}

				if (playing >= 0)
				{
					final track:RawPointer<LibVLC_Media_Track_T> = tracks[playing];

					var trackWidth:UInt32 = track[0].video[0].i_width;
					var trackHeight:UInt32 = track[0].video[0].i_height;

					if (trackWidth == 0 || trackHeight == 0)
					{
						LibVLC.media_tracks_release(tracks, count);
						LibVLC.media_release(currentMediaItem);

						return false;
					}

					var trackSarNum:UInt32 = track[0].video[0].i_sar_num;
					var trackSarDen:UInt32 = track[0].video[0].i_sar_den;

					if (trackSarNum > 0 && trackSarDen > 0)
					{
						trackWidth = Math.floor(trackWidth / trackSarDen) * trackSarNum + Math.floor((trackWidth % trackSarDen) * trackSarNum / trackSarDen);
					}

					if (track[0].video[0].i_orientation == LibVLC_Video_Orient_Right_Bottom)
					{
						width[0] = trackHeight;
						height[0] = trackWidth;
					}
					else
					{
						width[0] = trackWidth;
						height[0] = trackHeight;
					}

					LibVLC.media_tracks_release(tracks, count);
					LibVLC.media_release(currentMediaItem);

					return true;
				}

				LibVLC.media_tracks_release(tracks, count);
				LibVLC.media_release(currentMediaItem);
			}
		}

		return false;
	}
}
