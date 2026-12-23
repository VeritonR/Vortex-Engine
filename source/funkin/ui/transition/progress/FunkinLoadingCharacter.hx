package funkin.ui.transition.progress;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import funkin.data.loading.LoadingCharacterData;
import funkin.graphics.FunkinSprite;
import funkin.ui.transition.progress.FunkinProgressBar.CharacterEntry;
import funkin.util.assets.FlxAnimationUtil;

/**
 * The character running on the corner of the loading screen (V-Slice 0.9's).
 */
class FunkinLoadingCharacter extends FunkinSprite
{
	public static final DEFAULT_ANIMATION:String = 'idle';
	/** What its frames (or the frame label of its texture atlas) start with. */
	public static final DEFAULT_ANIMATION_PREFIX:String = 'run';

	public static final DEFAULT_ATLAS_SETTINGS:Dynamic = {swfMode: true, cacheOnLoad: false, filterQuality: 1, applyStageMatrix: false,
		useRenderTexture: false, postStageMatrixApply: false};

	var data:LoadingCharacterData = null;
	var isPixel:Bool = false;
	var offsets:Array<Float> = [0, 0];

	public function new()
	{
		super();
	}

	/**
	 * Shows a character: `graphicPath` is its place with no extension ("ui/loading/characters/bf/bf"), `modId` the mod it's from.
	 */
	public function loadCharacter(newData:LoadingCharacterData, graphicPath:String, ?modId:String = ''):Void
	{
		var places:Array<String> = null;
		for (entry in FunkinProgressBar.getCharacterEntries()) if(entry.path == graphicPath) places = entry.places;
		if(places == null) places = [FunkinProgressBar.BASE_FOLDER + graphicPath];

		data = newData;
		offsets = data.offsets;
		if(!read(places, data.renderType))
		{
			trace('Loading screen: could not load "$graphicPath"' + ((modId != null && modId.length > 0) ? ' of "$modId"' : ''));
			data = {offsets: [40, 105], scale: 0.38, weight: 0};
			offsets = data.offsets;
			read([FunkinProgressBar.BASE_FOLDER + 'ui/loading/characters/bf/bf'], null);
		}

		scale.set(data.scale, data.scale);
		updateHitbox();
		if(data.isPixel == true)
		{
			isPixel = true;
			antialiasing = false;
		}

		var running:Dynamic = {name: DEFAULT_ANIMATION, prefix: DEFAULT_ANIMATION_PREFIX, looped: true};
		if(isAnimate) FlxAnimationUtil.addTextureAtlasAnimation(this, running);
		else FlxAnimationUtil.addAtlasAnimation(this, running);
		playAnimation(DEFAULT_ANIMATION);
		placeOn(FlxG.width, FlxG.height);
	}

	/** Against the corner of a screen this big. */
	public function placeOn(screenWidth:Float, screenHeight:Float, left:Float = 0, top:Float = 0):Void
		setPosition(left + screenWidth - (width + offsets[0]), top + screenHeight - (height + offsets[1]));

	// (by the files' own paths, not the current mod's: the song's threads are looking for files by the current mod right now, and
	// it can't be changed to another for a moment. See `LoadingState.isBusy()`)
	function read(places:Array<String>, renderType:String):Bool
	{
		try
		{
			if(renderType == 'animateatlas')
			{
				var folder:String = FunkinProgressBar.pieceOf(places, '/Animation.json');
				if(folder == null) return false;
				var settings:Dynamic = (data.atlasSettings != null) ? data.atlasSettings : DEFAULT_ATLAS_SETTINGS;
				@:privateAccess
				{
					atlas = new objects.AtlasSprite();
					atlas.loadAtlasFolder(haxe.io.Path.directory(folder), settings);
					atlasWidth = atlas.width;
					atlasHeight = atlas.height;
				}
				return atlas.loaded;
			}

			var picture:String = FunkinProgressBar.pieceOf(places, '.png');
			var packer:Bool = (renderType == 'packer');
			var list:String = FunkinProgressBar.textOf(FunkinProgressBar.pieceOf(places, packer ? '.txt' : '.xml'));
			if(picture == null || list == null) return false;

			var graphic:FlxGraphic = backend.Paths.imageOfFile(picture);
			if(graphic == null) return false;
			frames = packer ? FlxAtlasFrames.fromSpriteSheetPacker(graphic, list) : FlxAtlasFrames.fromSparrow(graphic, list);
			return frames != null && frames.frames.length > 0;
		}
		catch(e:Dynamic)
		{
			trace('Loading screen: $e');
		}
		return false;
	}
}
