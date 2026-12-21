package shaders;

import lime.system.ThreadPool;
import openfl.display.ShaderParameterType;
import openfl.display.ShaderPrecision;
import openfl.display3D.Context3D;
import openfl.display3D.Program3D;

/**
 * What's the same for every shader made with the same code, worked out once. OpenFL did all of it again for each shader: the whole
 * code searched for its uniforms, copied and looked up to find its program, and the graphics driver asked where each uniform is. A
 * mod's script that makes its shader again on every frame (a color that changes, instead of setting it on the same shader) paid for
 * that on every frame, and a phone takes much longer than a computer to do it. So does each `setSpriteShader` of Lua.
 *
 * Only what can't change is here: each shader still has its own parameters, with its own values and images.
 *
 * Used by OpenFL's Shader (see "fixes/openfl-9.5.2") and, for `ready`, by FlxRuntimeShader (`hxc.FlxSpriteMacro.buildRuntimeShader`).
 * What's kept is only touched on the game's own thread: a shader made on another one has a ShaderCode of its own.
 */
@:access(openfl.display3D.Context3D)
class ShaderCode
{
	/** How many are kept, the ones used last (a script that writes a different code each time doesn't fill the memory). */
	public static inline var MOST:Int = 64;

	static var kept:Array<ShaderCode>; //(the last used first. Made when needed: a shader can be made before this class' values are)
	static var sources:Array<ReadySource>;

	public var vertex(default, null):String;
	public var fragment(default, null):String;

	/** What the code declares, in the order OpenFL reads it. */
	public var attributes(default, null):Array<ShaderField>;
	public var vertexUniforms(default, null):Array<ShaderField>;
	public var fragmentUniforms(default, null):Array<ShaderField>;

	// Its program, and where the program has each one of them
	var context:Context3D;
	var precision:ShaderPrecision;
	var program:Program3D;
	var uniformPlaces:Map<String, Dynamic>;
	var attributePlaces:Map<String, Dynamic>;

	function new(vertex:String, fragment:String)
	{
		this.vertex = vertex;
		this.fragment = fragment;
		attributes = fieldsOf(vertex, false);
		vertexUniforms = fieldsOf(vertex, true);
		fragmentUniforms = fieldsOf(fragment, true);
	}

	public static function of(vertex:String, fragment:String):ShaderCode
	{
		if (!ThreadPool.isMainThread()) return new ShaderCode(vertex, fragment);

		if (kept == null) kept = [];
		for (i in 0...kept.length)
		{
			var code:ShaderCode = kept[i];
			if (code.fragment != fragment || code.vertex != vertex) continue;
			toFront(kept, i);
			return code;
		}

		var code:ShaderCode = new ShaderCode(vertex, fragment);
		kept.unshift(code);
		if (kept.length > MOST) kept.pop();
		return code;
	}

	static function toFront<T>(list:Array<T>, index:Int):Void
	{
		var used:T = list[index];
		while (index > 0)
		{
			list[index] = list[index - 1];
			index--;
		}
		list[0] = used;
	}

	/**
	 * The program made with this code, if there's one already. Asked by each shader before `place`.
	 */
	public function programOn(context:Context3D, precision:ShaderPrecision):Program3D
	{
		return (program != null && this.context == context && this.precision == precision) ? program : null;
	}

	public function setProgram(context:Context3D, precision:ShaderPrecision, program:Program3D):Void
	{
		this.context = context;
		this.precision = precision;
		this.program = program;
		uniformPlaces = new Map();
		attributePlaces = new Map();
	}

	/**
	 * Where the program has that uniform or attribute: the driver is asked the first time only.
	 */
	public function place(name:String, uniform:Bool):Dynamic
	{
		var places:Map<String, Dynamic> = uniform ? uniformPlaces : attributePlaces;
		var found:Dynamic = places.get(name);
		if (found == null)
		{
			@:privateAccess var glProgram = program.__glProgram;
			found = uniform ? context.gl.getUniformLocation(glProgram, name) : context.gl.getAttribLocation(glProgram, name);
			places.set(name, found);
		}
		return found;
	}

	/**
	 * A FlxRuntimeShader's code with what flixel puts on it (`#pragma header`, `#pragma body`), if it was done before. Null if not:
	 * it's done, and given to `keepReady`.
	 */
	public static function ready(source:String, vertex:Bool):String
	{
		if (sources == null || !ThreadPool.isMainThread()) return null;
		for (i in 0...sources.length)
		{
			var known:ReadySource = sources[i];
			if (known.vertex != vertex || known.source != source) continue;
			toFront(sources, i);
			return known.ready;
		}
		return null;
	}

	public static function keepReady(source:String, ready:String, vertex:Bool):String
	{
		if (!ThreadPool.isMainThread()) return ready;
		if (sources == null) sources = [];
		sources.unshift({source: source, ready: ready, vertex: vertex});
		if (sources.length > MOST) sources.pop();
		return ready;
	}

	/**
	 * The uniforms (or the attributes) a code declares. The same search and the same types as OpenFL's `Shader.__processGLData`.
	 */
	public static function fieldsOf(source:String, uniforms:Bool):Array<ShaderField>
	{
		var fields:Array<ShaderField> = [];
		if (source == null) return fields;

		var regex:EReg = uniforms ? ~/uniform ([A-Za-z0-9]+) ([A-Za-z0-9_]+)/ : ~/attribute ([A-Za-z0-9]+) ([A-Za-z0-9_]+)/;
		var from:Int = 0;
		while (regex.matchSub(source, from))
		{
			var position = regex.matchedPos();
			from = position.pos + position.len;

			var name:String = regex.matched(2);
			if (!StringTools.startsWith(name, 'gl_')) fields.push(new ShaderField(name, regex.matched(1), uniforms));
		}
		return fields;
	}
}

private typedef ReadySource = {source:String, ready:String, vertex:Bool};

/**
 * One uniform or attribute a shader's code declares.
 */
class ShaderField
{
	public var name(default, null):String;
	public var isUniform(default, null):Bool;
	public var kind(default, null):ShaderFieldKind;
	public var type(default, null):ShaderParameterType;
	public var length(default, null):Int = 1;
	public var arrayLength(default, null):Int = 1;

	var owner:Class<Dynamic>;
	var owned:Bool;

	public function new(name:String, glslType:String, isUniform:Bool)
	{
		this.name = name;
		this.isUniform = isUniform;
		if (StringTools.startsWith(glslType, 'sampler'))
		{
			kind = IMAGE;
			return;
		}

		type = switch (glslType)
		{
			case 'bool': BOOL;
			case 'double', 'float': FLOAT;
			case 'int', 'uint': INT;
			case 'bvec2': BOOL2;
			case 'bvec3': BOOL3;
			case 'bvec4': BOOL4;
			case 'ivec2', 'uvec2': INT2;
			case 'ivec3', 'uvec3': INT3;
			case 'ivec4', 'uvec4': INT4;
			case 'vec2', 'dvec2': FLOAT2;
			case 'vec3', 'dvec3': FLOAT3;
			case 'vec4', 'dvec4': FLOAT4;
			case 'mat2', 'mat2x2': MATRIX2X2;
			case 'mat2x3': MATRIX2X3;
			case 'mat2x4': MATRIX2X4;
			case 'mat3x2': MATRIX3X2;
			case 'mat3', 'mat3x3': MATRIX3X3;
			case 'mat3x4': MATRIX3X4;
			case 'mat4x2': MATRIX4X2;
			case 'mat4x3': MATRIX4X3;
			case 'mat4', 'mat4x4': MATRIX4X4;
			default: null;
		}
		kind = switch (type)
		{
			case BOOL, BOOL2, BOOL3, BOOL4: TRUTH;
			case INT, INT2, INT3, INT4: WHOLE;
			default: DECIMAL;
		}
		length = switch (type)
		{
			case BOOL2, INT2, FLOAT2: 2;
			case BOOL3, INT3, FLOAT3: 3;
			case BOOL4, INT4, FLOAT4, MATRIX2X2: 4;
			case MATRIX3X3: 9;
			case MATRIX4X4: 16;
			default: 1;
		}
		arrayLength = switch (type)
		{
			case MATRIX2X2: 2;
			case MATRIX3X3: 3;
			case MATRIX4X4: 4;
			default: 1;
		}
	}

	/**
	 * Puts the parameter on the shader's own variable with its name, if its class has one. A code given while the game runs declares
	 * ones its class doesn't have, and C++ only says so by throwing an error, which a phone takes long to do: it's tried once for
	 * each class, not for each shader.
	 */
	public function putOn(shader:Dynamic, parameter:Dynamic):Void
	{
		if (!ThreadPool.isMainThread())
		{
			try Reflect.setField(shader, name, parameter) catch (e:Dynamic) {}
			return;
		}

		var cls:Class<Dynamic> = Type.getClass(shader);
		if (cls != null && owner == cls && !owned) return;
		try
		{
			Reflect.setField(shader, name, parameter);
			owned = true;
		}
		catch (e:Dynamic)
		{
			owned = false;
		}
		owner = cls;
	}
}

enum abstract ShaderFieldKind(Int)
{
	var IMAGE = 0;
	var TRUTH = 1;
	var WHOLE = 2;
	var DECIMAL = 3;
}
