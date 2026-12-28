package render3d;

import lime.graphics.WebGLRenderContext;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLShader;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLUniformLocation;
import lime.utils.UInt8Array;

/**
 * The graphics card, for the 3D renderer: it draws with OpenGL itself, on textures of its own, while the rest of the game is drawn
 * by OpenFL on the same context. Everything it changes on the context is put back the way OpenFL left it (`begin()` / `end()`), so
 * OpenFL's memory of what's set stays right.
 */
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D._internal.Context3DState)
class GL3D
{
	public static var gl(get, never):WebGLRenderContext;
	static inline function get_gl():WebGLRenderContext return FlxG.stage.context3D.gl;

	/**
	 * If the 3D renderer can be used: a graphics context is there (not on Flash or HTML5's canvas).
	 */
	public static function available():Bool
		return FlxG.stage != null && FlxG.stage.context3D != null && FlxG.stage.context3D.gl != null;

	// ------------------------------------------------------------------------------------------
	// What the graphics card can do
	// ------------------------------------------------------------------------------------------

	static var checked:Bool = false;
	static var _uint32Indices:Bool = false;
	static var _maxJoints:Int = 32;
	static var _maxTextureSize:Int = 2048;

	static function check():Void
	{
		if(checked) return;
		checked = true;
		var gl = GL3D.gl;
		#if (desktop && !mobile)
		_uint32Indices = true;
		#else
		_uint32Indices = gl.getExtension('OES_element_index_uint') != null;
		var version:Dynamic = gl.getParameter(gl.VERSION);
		if(version != null && Std.string(version).indexOf('OpenGL ES 3') > -1) _uint32Indices = true;
		#end
		var vectors:Dynamic = gl.getParameter(gl.MAX_VERTEX_UNIFORM_VECTORS);
		var count:Int = (vectors != null) ? Std.int(vectors) : 128;
		// (what the other uniforms take, then 4 vectors for each joint's matrix)
		_maxJoints = Std.int(Math.max(8, Math.min(128, Math.floor((count - 48) / 4))));
		var size:Dynamic = gl.getParameter(gl.MAX_TEXTURE_SIZE);
		_maxTextureSize = (size != null) ? Std.int(size) : 2048;
	}

	/** If indices can be 32 bits (models of more than 65536 corners in one piece). */
	public static function uint32Indices():Bool { check(); return _uint32Indices; }
	/** How many joints a skinned model can have for the graphics card to bend it (more are bent by the processor). */
	public static function maxJoints():Int { check(); return _maxJoints; }
	public static function maxTextureSize():Int { check(); return _maxTextureSize; }

	// ------------------------------------------------------------------------------------------
	// Keeping OpenFL's state
	// ------------------------------------------------------------------------------------------

	static var depth:Int = 0;
	static var savedFramebuffer:Dynamic;
	static var savedViewport:Dynamic;
	static var savedProgram:Dynamic;
	static var savedArrayBuffer:Dynamic;
	static var savedElementBuffer:Dynamic;
	static var savedActiveTexture:Int;
	static var savedTextures:Array<Dynamic> = [];
	static var savedBlend:Bool;
	static var savedBlendSrcRGB:Int;
	static var savedBlendDstRGB:Int;
	static var savedBlendSrcAlpha:Int;
	static var savedBlendDstAlpha:Int;
	static var savedBlendEquationRGB:Int;
	static var savedBlendEquationAlpha:Int;
	static var savedDepthTest:Bool;
	static var savedDepthMask:Bool;
	static var savedDepthFunc:Int;
	static var savedCull:Bool;
	static var savedCullMode:Int;
	static var savedFrontFace:Int;
	static var savedScissor:Bool;
	static var savedStencil:Bool;
	static var savedColorMask:Dynamic;
	static var savedClearColor:Dynamic;
	static var savedClearDepth:Float;
	static var savedAttribs:Array<Bool> = [];
	static var savedUnpackFlip:Dynamic;

	/** How many texture units the 3D renderer uses (the ones it puts back). */
	public static inline var TEXTURE_UNITS:Int = 7;
	/** How many vertex attributes it uses. */
	public static inline var ATTRIBUTES:Int = 7;

	/**
	 * Before drawing: remembers what's set on the graphics context.
	 */
	public static function begin():Void
	{
		depth++;
		if(depth > 1) return;
		var gl = GL3D.gl;
		savedFramebuffer = gl.getParameter(gl.FRAMEBUFFER_BINDING);
		savedViewport = gl.getParameter(gl.VIEWPORT);
		savedProgram = gl.getParameter(gl.CURRENT_PROGRAM);
		savedArrayBuffer = gl.getParameter(gl.ARRAY_BUFFER_BINDING);
		savedElementBuffer = gl.getParameter(gl.ELEMENT_ARRAY_BUFFER_BINDING);
		savedActiveTexture = gl.getParameter(gl.ACTIVE_TEXTURE);
		for (i in 0...TEXTURE_UNITS)
		{
			gl.activeTexture(gl.TEXTURE0 + i);
			savedTextures[i] = gl.getParameter(gl.TEXTURE_BINDING_2D);
		}
		savedBlend = gl.isEnabled(gl.BLEND);
		savedBlendSrcRGB = gl.getParameter(gl.BLEND_SRC_RGB);
		savedBlendDstRGB = gl.getParameter(gl.BLEND_DST_RGB);
		savedBlendSrcAlpha = gl.getParameter(gl.BLEND_SRC_ALPHA);
		savedBlendDstAlpha = gl.getParameter(gl.BLEND_DST_ALPHA);
		savedBlendEquationRGB = gl.getParameter(gl.BLEND_EQUATION_RGB);
		savedBlendEquationAlpha = gl.getParameter(gl.BLEND_EQUATION_ALPHA);
		savedDepthTest = gl.isEnabled(gl.DEPTH_TEST);
		savedDepthMask = truthy(gl.getParameter(gl.DEPTH_WRITEMASK));
		savedDepthFunc = gl.getParameter(gl.DEPTH_FUNC);
		savedCull = gl.isEnabled(gl.CULL_FACE);
		savedCullMode = gl.getParameter(gl.CULL_FACE_MODE);
		savedFrontFace = gl.getParameter(gl.FRONT_FACE);
		savedScissor = gl.isEnabled(gl.SCISSOR_TEST);
		savedStencil = gl.isEnabled(gl.STENCIL_TEST);
		savedColorMask = gl.getParameter(gl.COLOR_WRITEMASK);
		savedClearColor = gl.getParameter(gl.COLOR_CLEAR_VALUE);
		savedClearDepth = gl.getParameter(gl.DEPTH_CLEAR_VALUE);
		for (i in 0...ATTRIBUTES) savedAttribs[i] = truthy(gl.getVertexAttrib(i, gl.VERTEX_ATTRIB_ARRAY_ENABLED));

		gl.disable(gl.SCISSOR_TEST);
		gl.disable(gl.STENCIL_TEST);
		gl.colorMask(true, true, true, true);
	}

	/**
	 * After drawing: puts it all back.
	 */
	public static function end():Void
	{
		depth--;
		if(depth > 0) return;
		var gl = GL3D.gl;
		for (i in 0...ATTRIBUTES)
		{
			if(savedAttribs[i]) gl.enableVertexAttribArray(i);
			else gl.disableVertexAttribArray(i);
		}
		gl.bindFramebuffer(gl.FRAMEBUFFER, savedFramebuffer);
		if(savedViewport != null) gl.viewport(savedViewport[0], savedViewport[1], savedViewport[2], savedViewport[3]);
		gl.useProgram(savedProgram);
		gl.bindBuffer(gl.ARRAY_BUFFER, savedArrayBuffer);
		gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, savedElementBuffer);
		for (i in 0...TEXTURE_UNITS)
		{
			gl.activeTexture(gl.TEXTURE0 + i);
			gl.bindTexture(gl.TEXTURE_2D, savedTextures[i]);
		}
		gl.activeTexture(savedActiveTexture);
		setEnabled(gl.BLEND, savedBlend);
		gl.blendFuncSeparate(savedBlendSrcRGB, savedBlendDstRGB, savedBlendSrcAlpha, savedBlendDstAlpha);
		gl.blendEquationSeparate(savedBlendEquationRGB, savedBlendEquationAlpha);
		setEnabled(gl.DEPTH_TEST, savedDepthTest);
		gl.depthMask(savedDepthMask);
		gl.depthFunc(savedDepthFunc);
		setEnabled(gl.CULL_FACE, savedCull);
		gl.cullFace(savedCullMode);
		gl.frontFace(savedFrontFace);
		setEnabled(gl.SCISSOR_TEST, savedScissor);
		setEnabled(gl.STENCIL_TEST, savedStencil);
		if(savedColorMask != null) gl.colorMask(savedColorMask[0], savedColorMask[1], savedColorMask[2], savedColorMask[3]);
		if(savedClearColor != null) gl.clearColor(savedClearColor[0], savedClearColor[1], savedClearColor[2], savedClearColor[3]);
		gl.clearDepth(savedClearDepth);

		// (what OpenFL remembers of the buffers and textures it bound, to match)
		var state = FlxG.stage.context3D.__contextState;
		if(state != null)
		{
			state.__currentGLFramebuffer = savedFramebuffer;
			state.__currentGLArrayBuffer = savedArrayBuffer;
			state.__currentGLElementArrayBuffer = savedElementBuffer;
			state.__currentGLTexture2D = savedTextures[0];
		}
	}

	/**
	 * A yes of OpenGL: true on WebGL, 1 on the native one.
	 */
	public static function truthy(value:Dynamic):Bool
	{
		if(value == null) return false;
		if(Std.isOfType(value, Bool)) return value == true;
		if(Std.isOfType(value, Int) || Std.isOfType(value, Float)) return value != 0;
		return true;
	}

	static inline function setEnabled(cap:Int, on:Bool):Void
	{
		if(on) gl.enable(cap);
		else gl.disable(cap);
	}

	// ------------------------------------------------------------------------------------------
	// Shaders
	// ------------------------------------------------------------------------------------------

	static final ATTRIBUTE_NAMES:Array<String> = ['aPosition', 'aNormal', 'aUV', 'aColor', 'aTangent', 'aJoints', 'aWeights'];

	public static inline var A_POSITION:Int = 0;
	public static inline var A_NORMAL:Int = 1;
	public static inline var A_UV:Int = 2;
	public static inline var A_COLOR:Int = 3;
	public static inline var A_TANGENT:Int = 4;
	public static inline var A_JOINTS:Int = 5;
	public static inline var A_WEIGHTS:Int = 6;

	static var programs:Map<String, Program3D> = [];

	/**
	 * A program made of the vertex and fragment code with these defines, made once.
	 */
	public static function program(name:String, vertex:String, fragment:String, defines:Array<String>):Program3D
	{
		var key:String = name + '|' + defines.join(',');
		var found:Program3D = programs.get(key);
		if(found != null) return found;

		if(!watchingContext && flixel.FlxG.stage != null && flixel.FlxG.stage.window != null)
		{
			watchingContext = true;
			flixel.FlxG.stage.window.onRenderContextRestored.add(function(_) forgetContext());
		}

		// (phones without high precision in fragment shaders get medium there; vertex shaders always have it)
		var defined:String = '';
		for (define in defines) defined += '#define ${define.replace('=', ' ')}\n';
		var vertexHeader:String = '#ifdef GL_ES\nprecision highp float;\nprecision highp int;\n#endif\n' + defined;
		var fragmentHeader:String = '#ifdef GL_ES\n#ifdef GL_FRAGMENT_PRECISION_HIGH\nprecision highp float;\n#else\nprecision mediump float;\n#endif\n#endif\n' + defined;
		var made:Program3D = new Program3D(vertexHeader + vertex, fragmentHeader + fragment, ATTRIBUTE_NAMES);
		programs.set(key, made);
		return made;
	}

	static var watchingContext:Bool = false;

	/**
	 * Some phones throw away what's on their graphics card when the game is left, and it's made again on coming back: the programs,
	 * textures and buffers every scene shares are gone, and are made again when they're needed. (They aren't deleted: their numbers can
	 * be of something new by now)
	 */
	public static function forgetContext():Void
	{
		programs.clear();
		_white = _flatNormal = _black = null;
		Scene3D.forgetPrograms();
		Sprite3D.forgetQuad();
	}

	// ------------------------------------------------------------------------------------------
	// Textures
	// ------------------------------------------------------------------------------------------

	static var _white:GLTexture = null;
	static var _flatNormal:GLTexture = null;
	static var _black:GLTexture = null;

	/** 1x1 white: what a material without a texture samples. */
	public static function white():GLTexture
	{
		if(_white == null) _white = solid(255, 255, 255, 255);
		return _white;
	}

	/** 1x1 of a normal pointing straight out. */
	public static function flatNormal():GLTexture
	{
		if(_flatNormal == null) _flatNormal = solid(128, 128, 255, 255);
		return _flatNormal;
	}

	public static function black():GLTexture
	{
		if(_black == null) _black = solid(0, 0, 0, 255);
		return _black;
	}

	static function solid(r:Int, g:Int, b:Int, a:Int):GLTexture
	{
		var gl = GL3D.gl;
		var texture:GLTexture = gl.createTexture();
		gl.bindTexture(gl.TEXTURE_2D, texture);
		var pixel:UInt8Array = new UInt8Array([r, g, b, a]);
		gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixel);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
		return texture;
	}

	static inline function isPowerOfTwo(n:Int):Bool return n > 0 && (n & (n - 1)) == 0;

	/**
	 * A texture of the graphics card from a picture (RGBA, not premultiplied), with mipmaps when it can have them.
	 * `wrapS` / `wrapT` / `minFilter` / `magFilter` are glTF's sampler values (OpenGL's own), 0 for the usual.
	 */
	public static function textureFromImage(image:lime.graphics.Image, wrapS:Int = 0, wrapT:Int = 0, minFilter:Int = 0, magFilter:Int = 0, pixel:Bool = false):GLTexture
	{
		if(image == null || image.width < 1 || image.height < 1) return null;
		var gl = GL3D.gl;

		// (a picture bigger than the graphics card takes is made smaller; with Texture Quality on "Half", every big one is)
		var limit:Int = maxTextureSize();
		if(ClientPrefs.data.textureQuality == 'Half' && (image.width > 256 || image.height > 256))
			limit = Std.int(Math.min(limit, Math.max(image.width, image.height) / 2));
		if(image.width > limit || image.height > limit)
		{
			image = image.clone();
			var scale:Float = Math.min(limit / image.width, limit / image.height);
			image.resize(Std.int(image.width * scale), Std.int(image.height * scale));
		}

		var data:UInt8Array = UInt8Array.fromBytes(image.getPixels(image.rect, lime.graphics.PixelFormat.RGBA32));

		var texture:GLTexture = gl.createTexture();
		gl.bindTexture(gl.TEXTURE_2D, texture);
		gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, image.width, image.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, data);

		// (OpenGL ES 2 only repeats and makes mipmaps of pictures whose sides are powers of two)
		var pot:Bool = isPowerOfTwo(image.width) && isPowerOfTwo(image.height);
		#if mobile
		var full:Bool = pot;
		#else
		var full:Bool = true;
		#end
		if(wrapS == 0) wrapS = gl.REPEAT;
		if(wrapT == 0) wrapT = gl.REPEAT;
		if(!full)
		{
			wrapS = gl.CLAMP_TO_EDGE;
			wrapT = gl.CLAMP_TO_EDGE;
		}
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrapS);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrapT);

		var mipmaps:Bool = full && !pixel && (minFilter == 0 || minFilter == gl.LINEAR_MIPMAP_LINEAR || minFilter == gl.NEAREST_MIPMAP_LINEAR
			|| minFilter == gl.LINEAR_MIPMAP_NEAREST || minFilter == gl.NEAREST_MIPMAP_NEAREST);
		if(mipmaps)
		{
			gl.generateMipmap(gl.TEXTURE_2D);
			gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, (minFilter != 0) ? minFilter : gl.LINEAR_MIPMAP_LINEAR);
		}
		else gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, pixel ? gl.NEAREST : ((minFilter == gl.NEAREST) ? gl.NEAREST : gl.LINEAR));
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, pixel ? gl.NEAREST : ((magFilter != 0) ? magFilter : gl.LINEAR));
		return texture;
	}

	/**
	 * A texture made by OpenFL, ready to be sampled by the 3D renderer: OpenFL gives its textures their filtering only when it draws
	 * them, and one it never drew samples black (OpenGL's default filtering wants mipmaps it doesn't have). It's given one through
	 * OpenFL, so OpenFL knows; one it already has is kept.
	 */
	@:access(openfl.display3D.textures.TextureBase)
	public static function prepareOpenFLTexture(texture:openfl.display3D.textures.TextureBase, smooth:Bool):GLTexture
	{
		if(texture == null) return null;
		if(texture.__samplerState == null)
			texture.__setSamplerState(new openfl.display._internal.SamplerState(CLAMP, smooth ? LINEAR : NEAREST, MIPNONE));
		return texture.__textureID;
	}

	public static function deleteTexture(texture:GLTexture):Void
	{
		if(texture != null && texture != _white && texture != _flatNormal && texture != _black) gl.deleteTexture(texture);
	}
}

/**
 * A shader program of the 3D renderer, with its uniforms found by name (and remembered).
 */
class Program3D
{
	public var program(default, null):GLProgram;
	public var ok(default, null):Bool = false;
	var uniforms:Map<String, GLUniformLocation> = [];
	var missing:Map<String, Bool> = [];
	static final NONE:GLUniformLocation = #if js null #else -1 #end;

	public function new(vertex:String, fragment:String, attributes:Array<String>)
	{
		var gl = GL3D.gl;
		var vs:GLShader = compile(gl.VERTEX_SHADER, vertex);
		var fs:GLShader = compile(gl.FRAGMENT_SHADER, fragment);
		if(vs == null || fs == null) return;

		program = gl.createProgram();
		gl.attachShader(program, vs);
		gl.attachShader(program, fs);
		for (i => name in attributes) gl.bindAttribLocation(program, i, name);
		gl.linkProgram(program);
		gl.deleteShader(vs);
		gl.deleteShader(fs);
		if(!GL3D.truthy(gl.getProgramParameter(program, gl.LINK_STATUS)))
		{
			trace('[3D] A shader could not be linked: ' + gl.getProgramInfoLog(program));
			gl.deleteProgram(program);
			program = null;
			return;
		}
		ok = true;
	}

	static function compile(type:Int, source:String):GLShader
	{
		var gl = GL3D.gl;
		var shader:GLShader = gl.createShader(type);
		gl.shaderSource(shader, source);
		gl.compileShader(shader);
		if(!GL3D.truthy(gl.getShaderParameter(shader, gl.COMPILE_STATUS)))
		{
			trace('[3D] A shader could not be compiled: ' + gl.getShaderInfoLog(shader));
			gl.deleteShader(shader);
			return null;
		}
		return shader;
	}

	/**
	 * Where a uniform is, null if the program doesn't have it (the compiler throws away the ones that aren't used).
	 */
	public function uniform(name:String):GLUniformLocation
	{
		// (one that isn't there is -1 on the native OpenGL, null on WebGL: setting it does nothing either way)
		if(uniforms.exists(name)) return uniforms.get(name);
		if(missing.exists(name)) return NONE;
		var found:GLUniformLocation = GL3D.gl.getUniformLocation(program, name);
		#if js
		var none:Bool = found == null;
		#else
		var none:Bool = found < 0;
		#end
		if(none)
		{
			missing.set(name, true);
			return NONE;
		}
		uniforms.set(name, found);
		return found;
	}

	public function dispose():Void
	{
		if(program != null) GL3D.gl.deleteProgram(program);
		program = null;
		ok = false;
	}
}
