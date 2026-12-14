package shaders;

import flixel.system.FlxAssets.FlxShader;
import flixel.addons.display.FlxRuntimeShader;
import lime.graphics.opengl.GLProgram;
import lime.app.Application;

class ErrorHandledShader extends FlxShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String)
	{
		this.shaderName = shaderName;
		super();
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			if (ErrorHandledShader.makingPlain || ShaderCompile.ahead) throw error; //(said when it's drawn, see ShaderCompile)
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return ErrorHandledShader.plainProgram(this, this.shaderName, vertexSource, fragmentSource);
		}
	}
	
	static var plainSource:String = null;
	public static var makingPlain:Bool = false;

	/**
	 * What's drawn with a shader that didn't compile (some phones don't take what a computer does): the plain one, so what has it
	 * is drawn as it is, without the effect, instead of not being drawn at all (the characters disappeared). Null if that fails too.
	 */
	@:access(openfl.display.Shader)
	public static function plainProgram(shader:openfl.display.Shader, shaderName:String, vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			// (what OpenFL put before the shader's own code, the same for the plain one)
			var own:String = shader.glFragmentSource;
			if (own == null || fragmentSource == null || !fragmentSource.endsWith(own)) return null;
			if (plainSource == null) plainSource = new FlxShader().glFragmentSource;
			var plain:String = fragmentSource.substr(0, fragmentSource.length - own.length) + plainSource;
			makingPlain = true;
			var program:GLProgram = try shader.__createGLProgram(vertexSource, plain) catch (e:Dynamic) { makingPlain = false; throw e; }
			makingPlain = false;
			trace('Shader "$shaderName": drawn without its effect');
			return program;
		}
		catch (e:Dynamic)
		{
			trace('The plain shader did not compile either: $e');
		}
		return null;
	}

	public static function crashSave(shaderName:String, error:Dynamic, onError:Dynamic) // prevent the app from dying immediately
	{
		if(shaderName == null) shaderName = 'unnamed';
		var alertTitle:String = 'Error on Shader: "$shaderName"';

		trace(error);

		#if !debug
		// Save a crash log on Release builds
		var errMsg:String = "";
		var dateNow:String = Date.now().toString().replace(" ", "_").replace(":", "'");

		if (!FileSystem.exists('./crash/'))
			FileSystem.createDirectory('./crash/');

		var crashLogPath:String = './crash/shader_${shaderName}_${dateNow}.txt';
		File.saveContent(crashLogPath, error);
		Application.current.window.alert('Error log saved at: $crashLogPath', alertTitle);
		#else
		Application.current.window.alert('Error logs aren\'t created on debug builds, check the trace log instead.', alertTitle);
		#end

		onError(error);
	}
}

class ErrorHandledRuntimeShader extends FlxRuntimeShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String, ?fragmentSource:String, ?vertexSource:String)
	{
		this.shaderName = shaderName;
		super(fragmentSource, withoutFlixelDeclarations(vertexSource));
		fillEmptySamplers();
	}

	/**
	 * Vertex shaders made for flixel 5 declare flixel's part of it (the alpha and the colors of what's drawn) after `#pragma header`,
	 * which flixel 6 puts in the header itself: declared twice, the shader doesn't compile and the game closed. Those lines are taken
	 * out (what the shader does with them in `main` still works).
	 */
	static final FLIXEL_DECLARATION:EReg = ~/^[ \t]*(attribute[ \t]+float[ \t]+alpha|attribute[ \t]+vec4[ \t]+colorMultiplier|attribute[ \t]+vec4[ \t]+colorOffset|uniform[ \t]+bool[ \t]+hasColorTransform)[ \t]*;/gm;
	static function withoutFlixelDeclarations(vertexSource:String):String
	{
		if (vertexSource == null || vertexSource.indexOf('#pragma header') < 0) return vertexSource;
		return FLIXEL_DECLARATION.replace(vertexSource, '');
	}

	/**
	 * An empty image for the images of a shader nobody gave one (V-Slice's rain has a mask and a blurred screen its stage never sets).
	 * When a shader is drawn on a camera OpenFL doesn't unbind an image that isn't there: it reads whatever the last thing drawn left
	 * in its place (the Freeplay DJ, coming from Freeplay: the whole screen was a "puddle" reflecting it upside down on 2Hot). Empty is
	 * what V-Slice's shaders read there. Setting one later replaces it, as usual.
	 */
	static var emptyImage:openfl.display.BitmapData = null;
	function fillEmptySamplers():Void
	{
		try
		{
			if (__glFragmentSource == null || data == null) return;
			for (name in Reflect.fields(data))
			{
				if (name == 'bitmap') continue;
				var input:Dynamic = Reflect.field(data, name);
				if (!Std.isOfType(input, openfl.display.ShaderInput) || input.input != null) continue;

				if (emptyImage == null) emptyImage = new openfl.display.BitmapData(1, 1, true, 0);
				input.input = emptyImage;
			}
		}
		catch (e:Dynamic) {}
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			if (ErrorHandledShader.makingPlain || ShaderCompile.ahead) throw error; //(said when it's drawn, see ShaderCompile)
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return ErrorHandledShader.plainProgram(this, this.shaderName, vertexSource, fragmentSource);
		}
	}
}

interface IErrorHandler
{
	public var shaderName:String;
	public dynamic function onError(error:Dynamic):Void;
}