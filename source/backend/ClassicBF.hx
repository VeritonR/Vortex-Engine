package backend;

/**
 * The Classic BF Skin option: Boyfriend as he is on Psych Engine and V-Slice (white shirt, red cap) in place of the engine's own.
 *
 * Only his pictures are other ones, with everything where it is on the engine's: the animations are the same files. Each picture of
 * the list is on `assets/shared/images/classicBF/`, by the path it has inside of `assets`. Only the game's own files change: a mod's
 * Boyfriend is always the mod's.
 */
class ClassicBF
{
	static inline final FOLDER:String = 'assets/shared/images/classicBF/';

	static final PICTURES:Array<String> = [
		'shared/images/charSelect/bfChill.png',
		'shared/images/charSelect/bfChill/spritemap1.png',
		'shared/images/charSelect/bfIcon.png',
		'shared/images/characters/BOYFRIEND.png',
		'shared/images/characters/bfAndGF.png',
		'shared/images/characters/bfCar.png',
		'shared/images/characters/bfPixel.png',
		'shared/images/freeplay/freeplay-boyfriend/spritemap1.png',
		'shared/images/freeplay/icons/bfpixel.png',
		'shared/images/resultScreen/results-bf/resultsEXCELLENT/spritemap1.png',
		'shared/images/resultScreen/results-bf/resultsGOOD/bf/spritemap1.png',
		'shared/images/resultScreen/results-bf/resultsGREAT/bf/spritemap1.png',
		'shared/images/resultScreen/results-bf/resultsPERFECT/bed/spritemap1.png',
		'shared/images/resultScreen/results-bf/resultsSHIT/spritemap1.png',
		'vslice/shared/images/characters/BOYFRIEND.png',
		'vslice/shared/images/characters/bf-car/spritemap1.png',
		'vslice/shared/images/characters/bf/spritemap1.png',
		'vslice/shared/images/characters/bfAndGF.png',
		'vslice/shared/images/characters/bfFakeOut/spritemap1.png',
		'vslice/shared/images/characters/bfPixel.png',
		'vslice/shared/images/characters/sserafim/sakura/spritemap1.png',
		'vslice/sserafim/images/cutscene/bfGetUp/spritemap1.png',
		'vslice/sserafim/images/cutscene/cutsceneMain/spritemap1.png'
	];
	// (looked up on the loading screen's threads too: made once and never changed)
	static final byPath:Map<String, Bool> = [for (picture in PICTURES) 'assets/' + picture => true];

	/** The file a picture is read from: the classic one, if it's one of Boyfriend's and the option is on. */
	public static function file(path:String):String
	{
		if(path == null || ClientPrefs.data == null || !ClientPrefs.data.classicBF || !byPath.exists(path)) return path;
		return FOLDER + path.substr('assets/'.length);
	}

	/** If a file is one of those pictures, whichever of the two. */
	public static function isHis(path:String):Bool
		return path != null && (byPath.exists(path) || path.startsWith(FOLDER));

	/** The option was changed: the pictures in memory are forgotten, for the next screen to read the others. */
	public static function changed():Void
		Paths.forgetImages(isHis);
}
