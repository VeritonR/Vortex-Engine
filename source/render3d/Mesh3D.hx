package render3d;

import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import lime.utils.UInt32Array;
import render3d.Math3D;

/**
 * The look of a part of a model (glTF's metallic-roughness materials): a base color and texture, how metallic and rough it is, a
 * normal map, ambient occlusion, a glow (emissive), and how its alpha is used ("OPAQUE", "MASK" cut at `alphaCutoff`, "BLEND").
 * Colors are in sRGB like everywhere in the game (the base color texture too); they're turned linear in the shader.
 */
class Material3D
{
	public var name:String;

	/** The base color (0 to 1 each), multiplied with the texture. Linear, like glTF's baseColorFactor. */
	public var red:Float = 1;
	public var green:Float = 1;
	public var blue:Float = 1;
	public var alpha:Float = 1;
	public var metallic:Float = 1;
	public var roughness:Float = 1;
	public var normalScale:Float = 1;
	public var occlusionStrength:Float = 1;
	public var emissiveRed:Float = 0;
	public var emissiveGreen:Float = 0;
	public var emissiveBlue:Float = 0;
	/** "OPAQUE", "MASK" or "BLEND". */
	public var alphaMode:String = 'OPAQUE';
	public var alphaCutoff:Float = 0.5;
	public var doubleSided:Bool = false;
	public var unlit:Bool = false;

	public var baseTexture:GLTexture = null;
	public var metalRoughTexture:GLTexture = null;
	public var normalTexture:GLTexture = null;
	public var occlusionTexture:GLTexture = null;
	public var emissiveTexture:GLTexture = null;
	/** The base texture is OpenFL's (a sprite's), its colors already multiplied by its alpha. */
	public var premultipliedTexture:Bool = false;
	/** Where its texture is taken from: x and y moved, then w and h as a part of it (a sprite's frame in its atlas). */
	public var uvOffsetX:Float = 0;
	public var uvOffsetY:Float = 0;
	public var uvScaleX:Float = 1;
	public var uvScaleY:Float = 1;

	/** The textures it made itself, freed with it (not the ones of a model shared by its copies). */
	public var ownTextures:Array<GLTexture> = [];

	public function new(?name:String)
	{
		this.name = (name != null) ? name : '';
	}

	/**
	 * The base color from a color of the game (sRGB, like FlxColor): turned linear.
	 */
	public function setColor(color:flixel.util.FlxColor):Void
	{
		red = Math.pow(color.redFloat, 2.2);
		green = Math.pow(color.greenFloat, 2.2);
		blue = Math.pow(color.blueFloat, 2.2);
		alpha = color.alphaFloat;
	}

	public function setEmissive(color:flixel.util.FlxColor, strength:Float = 1):Void
	{
		emissiveRed = Math.pow(color.redFloat, 2.2) * strength;
		emissiveGreen = Math.pow(color.greenFloat, 2.2) * strength;
		emissiveBlue = Math.pow(color.blueFloat, 2.2) * strength;
	}

	public function copy():Material3D
	{
		var made:Material3D = new Material3D(name);
		for (field in ['red', 'green', 'blue', 'alpha', 'metallic', 'roughness', 'normalScale', 'occlusionStrength', 'emissiveRed', 'emissiveGreen',
			'emissiveBlue', 'alphaMode', 'alphaCutoff', 'doubleSided', 'unlit', 'baseTexture', 'metalRoughTexture', 'normalTexture', 'occlusionTexture',
			'emissiveTexture', 'premultipliedTexture', 'uvOffsetX', 'uvOffsetY', 'uvScaleX', 'uvScaleY'])
			Reflect.setField(made, field, Reflect.field(this, field));
		return made;
	}

	public function dispose():Void
	{
		for (texture in ownTextures) GL3D.deleteTexture(texture);
		ownTextures = [];
	}
}

/**
 * One piece of a mesh with one material: its corners on the graphics card (positions, normals, texture coordinates, colors,
 * tangents, joints and weights, each in a buffer of its own) and the triangles that join them.
 */
class Primitive3D
{
	public var material:Material3D;
	public var vertexCount(default, null):Int = 0;
	public var indexCount(default, null):Int = 0;
	public var indices32(default, null):Bool = false;

	public var positionBuffer:GLBuffer = null;
	public var normalBuffer:GLBuffer = null;
	public var uvBuffer:GLBuffer = null;
	public var colorBuffer:GLBuffer = null;
	public var tangentBuffer:GLBuffer = null;
	public var jointBuffer:GLBuffer = null;
	public var weightBuffer:GLBuffer = null;
	public var indexBuffer:GLBuffer = null;

	/** Kept on the processor's side when it's changed there (morph targets, or bones the graphics card can't take). */
	public var positions(default, null):Float32Array = null;
	public var normals(default, null):Float32Array = null;
	public var joints(default, null):Float32Array = null;
	public var weights(default, null):Float32Array = null;
	/** The morph targets: what each one adds to the positions (and normals). */
	public var morphPositions:Array<Float32Array> = null;
	public var morphNormals:Array<Float32Array> = null;
	var morphedPositions:Float32Array = null;
	var morphedNormals:Float32Array = null;
	var lastWeights:Array<Float> = null;

	/** A sphere around it (center and radius), to skip it when it's out of view. */
	public var centerX:Float = 0;
	public var centerY:Float = 0;
	public var centerZ:Float = 0;
	public var radius:Float = 0;

	public function new() {}

	/**
	 * Puts it on the graphics card. Positions are needed; the rest can be null (the shader gets a value that does nothing).
	 * Indices too: without them every three corners are a triangle.
	 */
	public function upload(positions:Float32Array, normals:Float32Array, uvs:Float32Array, colors:Float32Array, tangents:Float32Array,
		joints:Float32Array, weights:Float32Array, indices:Array<Int>, keepOnCPU:Bool = false):Void
	{
		var gl = GL3D.gl;
		vertexCount = Std.int(positions.length / 3);
		positionBuffer = makeBuffer(positions, keepOnCPU);
		if(normals != null) normalBuffer = makeBuffer(normals, keepOnCPU);
		if(uvs != null) uvBuffer = makeBuffer(uvs);
		if(colors != null) colorBuffer = makeBuffer(colors);
		if(tangents != null) tangentBuffer = makeBuffer(tangents);
		if(joints != null) jointBuffer = makeBuffer(joints);
		if(weights != null) weightBuffer = makeBuffer(weights);
		if(keepOnCPU)
		{
			this.positions = positions;
			this.normals = normals;
			this.joints = joints;
			this.weights = weights;
		}

		if(indices == null) indices = [for (i in 0...vertexCount) i];
		indexCount = indices.length;
		indices32 = vertexCount > 65535;
		indexBuffer = gl.createBuffer();
		gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, indexBuffer);
		if(indices32) gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new UInt32Array(indices), gl.STATIC_DRAW);
		else gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new UInt16Array(indices), gl.STATIC_DRAW);

		computeBounds(positions);
	}

	static function makeBuffer(data:Float32Array, dynamicDraw:Bool = false):GLBuffer
	{
		var gl = GL3D.gl;
		var buffer:GLBuffer = gl.createBuffer();
		gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
		gl.bufferData(gl.ARRAY_BUFFER, data, dynamicDraw ? gl.DYNAMIC_DRAW : gl.STATIC_DRAW);
		return buffer;
	}

	function computeBounds(positions:Float32Array):Void
	{
		if(vertexCount < 1) return;
		var minX:Float = Math.POSITIVE_INFINITY, minY:Float = Math.POSITIVE_INFINITY, minZ:Float = Math.POSITIVE_INFINITY;
		var maxX:Float = Math.NEGATIVE_INFINITY, maxY:Float = Math.NEGATIVE_INFINITY, maxZ:Float = Math.NEGATIVE_INFINITY;
		for (i in 0...vertexCount)
		{
			var px = positions[i * 3], py = positions[i * 3 + 1], pz = positions[i * 3 + 2];
			if(px < minX) minX = px; if(px > maxX) maxX = px;
			if(py < minY) minY = py; if(py > maxY) maxY = py;
			if(pz < minZ) minZ = pz; if(pz > maxZ) maxZ = pz;
		}
		centerX = (minX + maxX) / 2;
		centerY = (minY + maxY) / 2;
		centerZ = (minZ + maxZ) / 2;
		radius = Math.sqrt((maxX - minX) * (maxX - minX) + (maxY - minY) * (maxY - minY) + (maxZ - minZ) * (maxZ - minZ)) / 2;
		// (morph targets move corners beyond it: the sphere grows by the most any of them moves one)
		if(morphPositions != null)
			for (target in morphPositions)
			{
				var most:Float = 0;
				for (i in 0...vertexCount)
				{
					var d:Float = target[i * 3] * target[i * 3] + target[i * 3 + 1] * target[i * 3 + 1] + target[i * 3 + 2] * target[i * 3 + 2];
					if(d > most) most = d;
				}
				radius += Math.sqrt(most);
			}
	}

	/**
	 * The positions and normals with the morph targets mixed in by these weights, sent to the graphics card when they changed.
	 */
	public function applyMorph(weights:Array<Float>):Void
	{
		if(morphPositions == null || positions == null || weights == null) return;
		var same:Bool = lastWeights != null && lastWeights.length == weights.length;
		if(same) for (i in 0...weights.length) if(weights[i] != lastWeights[i]) { same = false; break; }
		if(same) return;
		lastWeights = weights.copy();

		if(morphedPositions == null) morphedPositions = new Float32Array(positions.length);
		for (i in 0...positions.length) morphedPositions[i] = positions[i];
		for (t in 0...morphPositions.length)
		{
			var w:Float = (t < weights.length) ? weights[t] : 0;
			if(w == 0) continue;
			var target:Float32Array = morphPositions[t];
			for (i in 0...positions.length) morphedPositions[i] += target[i] * w;
		}
		var gl = GL3D.gl;
		gl.bindBuffer(gl.ARRAY_BUFFER, positionBuffer);
		gl.bufferData(gl.ARRAY_BUFFER, morphedPositions, gl.DYNAMIC_DRAW);

		if(normals != null && morphNormals != null && normalBuffer != null)
		{
			if(morphedNormals == null) morphedNormals = new Float32Array(normals.length);
			for (i in 0...normals.length) morphedNormals[i] = normals[i];
			for (t in 0...morphNormals.length)
			{
				var w:Float = (t < weights.length) ? weights[t] : 0;
				var target:Float32Array = morphNormals[t];
				if(w == 0 || target == null) continue;
				for (i in 0...normals.length) morphedNormals[i] += target[i] * w;
			}
			gl.bindBuffer(gl.ARRAY_BUFFER, normalBuffer);
			gl.bufferData(gl.ARRAY_BUFFER, morphedNormals, gl.DYNAMIC_DRAW);
		}
	}

	// (bent by the processor: a skeleton with more joints than the graphics card takes at once)
	var skinnedPositions:Float32Array = null;
	var skinnedNormals:Float32Array = null;

	/**
	 * Bends it by its joints on the processor (`jointMatrices`: 16 floats for each joint), for the graphics card to draw as is.
	 */
	public function skinOnCPU(jointMatrices:Float32Array):Void
	{
		if(positions == null || joints == null || weights == null) return;
		var source:Float32Array = (morphedPositions != null) ? morphedPositions : positions;
		var sourceNormals:Float32Array = (morphedNormals != null) ? morphedNormals : normals;
		if(skinnedPositions == null) skinnedPositions = new Float32Array(positions.length);
		if(sourceNormals != null && skinnedNormals == null) skinnedNormals = new Float32Array(sourceNormals.length);
		var m = jointMatrices;
		for (v in 0...vertexCount)
		{
			var px = source[v * 3], py = source[v * 3 + 1], pz = source[v * 3 + 2];
			var nx = 0.0, ny = 0.0, nz = 0.0;
			if(sourceNormals != null) { nx = sourceNormals[v * 3]; ny = sourceNormals[v * 3 + 1]; nz = sourceNormals[v * 3 + 2]; }
			var ox = 0.0, oy = 0.0, oz = 0.0, onx = 0.0, ony = 0.0, onz = 0.0;
			for (k in 0...4)
			{
				var w:Float = weights[v * 4 + k];
				if(w == 0) continue;
				var j:Int = Std.int(joints[v * 4 + k]) * 16;
				ox += (m[j] * px + m[j + 4] * py + m[j + 8] * pz + m[j + 12]) * w;
				oy += (m[j + 1] * px + m[j + 5] * py + m[j + 9] * pz + m[j + 13]) * w;
				oz += (m[j + 2] * px + m[j + 6] * py + m[j + 10] * pz + m[j + 14]) * w;
				onx += (m[j] * nx + m[j + 4] * ny + m[j + 8] * nz) * w;
				ony += (m[j + 1] * nx + m[j + 5] * ny + m[j + 9] * nz) * w;
				onz += (m[j + 2] * nx + m[j + 6] * ny + m[j + 10] * nz) * w;
			}
			skinnedPositions[v * 3] = ox;
			skinnedPositions[v * 3 + 1] = oy;
			skinnedPositions[v * 3 + 2] = oz;
			if(skinnedNormals != null)
			{
				skinnedNormals[v * 3] = onx;
				skinnedNormals[v * 3 + 1] = ony;
				skinnedNormals[v * 3 + 2] = onz;
			}
		}
		var gl = GL3D.gl;
		gl.bindBuffer(gl.ARRAY_BUFFER, positionBuffer);
		gl.bufferData(gl.ARRAY_BUFFER, skinnedPositions, gl.DYNAMIC_DRAW);
		if(skinnedNormals != null && normalBuffer != null)
		{
			gl.bindBuffer(gl.ARRAY_BUFFER, normalBuffer);
			gl.bufferData(gl.ARRAY_BUFFER, skinnedNormals, gl.DYNAMIC_DRAW);
		}
	}

	public function dispose():Void
	{
		var gl = GL3D.gl;
		for (buffer in [positionBuffer, normalBuffer, uvBuffer, colorBuffer, tangentBuffer, jointBuffer, weightBuffer, indexBuffer])
			if(buffer != null) gl.deleteBuffer(buffer);
		positionBuffer = normalBuffer = uvBuffer = colorBuffer = tangentBuffer = jointBuffer = weightBuffer = indexBuffer = null;
	}
}

/**
 * The shape of something: one or more pieces, each with its material.
 */
class Mesh3D
{
	public var name:String;
	public var primitives:Array<Primitive3D> = [];
	/** The weights its morph targets start with. */
	public var defaultWeights:Array<Float> = null;

	public function new(?name:String)
	{
		this.name = (name != null) ? name : '';
	}

	public function dispose():Void
	{
		for (primitive in primitives) primitive.dispose();
		primitives = [];
	}
}

/**
 * How a mesh is bent by a skeleton: its joints (nodes of the model) and where each one was when the mesh was made.
 */
class Skin3D
{
	public var joints:Array<Node3D> = [];
	public var inverseBindMatrices:Array<Float32Array> = [];
	/** Each joint's matrix for the shader, 16 floats each. */
	public var jointMatrices(default, null):Float32Array = null;

	public function new() {}

	static var meshInverse:Float32Array = Mat4.create();
	static var temp:Float32Array = Mat4.create();

	/**
	 * Works out the joints' matrices for the mesh of this node (bones are in the scene's space, the mesh's corners in its own).
	 */
	public function update(meshNode:Node3D):Void
	{
		if(jointMatrices == null || jointMatrices.length != joints.length * 16) jointMatrices = new Float32Array(joints.length * 16);
		Mat4.invert(meshNode.worldMatrix, meshInverse);
		for (i in 0...joints.length)
		{
			var joint:Node3D = joints[i];
			Mat4.multiply(meshInverse, joint.worldMatrix, temp);
			if(i < inverseBindMatrices.length && inverseBindMatrices[i] != null) Mat4.multiply(temp, inverseBindMatrices[i], temp);
			for (k in 0...16) jointMatrices[i * 16 + k] = temp[k];
		}
	}
}
