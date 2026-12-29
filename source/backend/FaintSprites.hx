package backend;

import openfl.display.BlendMode;
import openfl.geom.ColorTransform;

/**
 * Sprites with an alpha so close to 0 that they can't change what's on the screen. Mods (and the engine, as Psych Engine) give 0.00001
 * to what comes later in the song, for its image to go to the graphics card before it's needed: it was drawn whole on every frame, unseen.
 * Now it's drawn the first times, for that, and skipped until its alpha goes up.
 *
 * Used by the engine's `FlxSprite` (see "fixes/README.md") and by `flxanimate.PsychFlxAnimate`.
 */
class FaintSprites
{
	/**
	 * Under half of the smallest step of a color on the screen (1 of 255): what's drawn with it is rounded back to what was there, also
	 * with hundreds of them, one over the other. Not to be raised: at 0.01 some sprites together already make a gradient or a vignette.
	 */
	public static inline var LIMIT:Float = 0.0019;

	/** Times one is still drawn. */
	public static inline var DRAWS:Int = 2;

	/**
	 * If something drawn like this can't be seen. A shader can show it anyway and some blend modes don't look at the alpha: never then.
	 */
	public static function isUnseen(color:ColorTransform, blend:BlendMode, hasShader:Bool):Bool
	{
		if(hasShader || color == null || !(color.alphaMultiplier <= LIMIT) || color.alphaOffset > 0) return false;
		return blend == null || blend == NORMAL || blend == ADD || blend == SCREEN;
	}
}
