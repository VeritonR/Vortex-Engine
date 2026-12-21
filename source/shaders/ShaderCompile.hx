package shaders;

import openfl.display.Shader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * Shaders compiled when they're made, instead of the first time something is drawn with them. OpenFL compiles a shader on the
 * frame it's first drawn, and a phone takes long to do it (tens to hundreds of milliseconds each, the first time a phone sees it):
 * a mod that makes its shaders when the song loads and shows them later (a camera effect on a drop, a sprite that shows up)
 * froze the song right there. Now that happens while the song loads.
 *
 * OpenFL keeps what it compiled by the shader's code (`Context3D.__programs`), so another shader with the same code (each
 * `setSpriteShader` makes a new one) takes it without compiling again, and so does the same shader when it's drawn.
 *
 * Done with:
 * - every FlxRuntimeShader when it's made (the end of its constructor, by `hxc.FlxSpriteMacro.buildRuntimeShader()`): the ones of
 *   Lua (`setSpriteShader`), HScript and V-Slice scripts;
 * - the code a Lua script prepares with `initLuaShader` (see psychlua.FunkinLua), before anything has the shader;
 * - the shaders of what a song has when it's done loading (backend.SceneWarmup): the engine's own too (the notes' colors,
 *   V-Slice's stages).
 *
 * A shader that doesn't compile is left as it was, for when it's drawn: what happens then (the alert, the plain shader of
 * ErrorHandledShader) is what always happened.
 */
class ShaderCompile
{
	/** While a shader is being compiled ahead of time: one that doesn't compile throws, instead of saying so (ErrorHandledShader). */
	public static var ahead(default, null):Bool = false;

	/**
	 * A FlxRuntimeShader was just made. With the Shaders option off scripts can't show theirs (ClientPrefs.allowedShader), so it isn't
	 * compiled for nothing: one that does get drawn is compiled then, or with what the song has (backend.SceneWarmup).
	 */
	public static function made(shader:Shader):Void
	{
		if (ClientPrefs.data == null || ClientPrefs.data.shaders) now(shader);
	}

	/**
	 * Compiles that shader now, if it isn't already. Only where it can be: on the game's own thread (the graphics card is reached
	 * only from there) with the game's graphics running.
	 */
	@:access(openfl.display.Shader)
	public static function now(shader:Shader):Void
	{
		if (shader == null || ahead || shader.program != null) return;
		if (shader.__glFragmentSource == null || shader.__glVertexSource == null) return;
		var context = (FlxG.stage != null) ? FlxG.stage.context3D : null;
		if (context == null || !lime.system.ThreadPool.isMainThread()) return;

		ahead = true;
		var context3D = shader.__context;
		try
		{
			shader.__context = context;
			shader.__init();
		}
		catch (e:Dynamic)
		{
			// (left for when it's drawn: compiled again then, and the error given the usual way)
			shader.program = null;
			shader.glProgram = null;
			shader.__context = context3D;
		}
		ahead = false;
	}

	/**
	 * The code of a shader compiled now, before anything has it (Lua's `initLuaShader`): what's made with it later takes it ready.
	 */
	public static function code(fragmentSource:String, vertexSource:String):Void
	{
		if (fragmentSource == null && vertexSource == null) return;
		try
		{
			new ErrorHandledShader.ErrorHandledRuntimeShader('', fragmentSource, vertexSource); //(compiled when it's made)
		}
		catch (e:Dynamic) {}
	}
}
