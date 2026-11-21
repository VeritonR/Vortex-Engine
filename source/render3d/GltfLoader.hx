package render3d;

import haxe.io.Bytes;
import haxe.io.Path;
import lime.graphics.Image;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;
import render3d.Animation3D;
import render3d.Mesh3D;
import render3d.Node3D;
import render3d.Math3D;

/**
 * Reads glTF 2.0 models, the format Blender and most 3D tools export to: ".gltf" (text, with its buffers and pictures as files of
 * their own or inside of it) and ".glb" (all in one file). What it takes from them:
 *
 * - meshes (triangles, strips and fans), with normals, texture coordinates, colors and tangents (worked out when missing),
 *   and morph targets;
 * - metallic-roughness materials with all of their textures, alpha modes and double sides, and the extensions
 *   KHR_materials_unlit, KHR_materials_emissive_strength and KHR_texture_transform;
 * - the scene's nodes, skins (skeletons) and animations (moving, turning, scaling and morphing, linear, step and cubic);
 * - lights (KHR_lights_punctual).
 */
class GltfLoader
{
	static inline var GLB_MAGIC:Int = 0x46546C67; // "glTF"
	static inline var CHUNK_JSON:Int = 0x4E4F534A;
	static inline var CHUNK_BIN:Int = 0x004E4942;

	var path:String;
	var folder:String;
	var json:Dynamic;
	var buffers:Array<Bytes> = [];
	var images:Array<Image> = [];
	var textures:Map<String, GLTexture> = [];
	var model:Model3D;

	/**
	 * The model in that file, null if it can't be read (what's wrong is written on the output).
	 */
	public static function load(path:String):Model3D
	{
		try
		{
			var loader:GltfLoader = new GltfLoader(path);
			return loader.build();
		}
		catch(e:Dynamic)
		{
			trace('[3D] "$path" could not be read: $e');
			return null;
		}
	}

	function new(path:String)
	{
		this.path = path;
		folder = Path.directory(path);
		var bytes:Bytes = sys.io.File.getBytes(path);
		if(bytes.length >= 12 && bytes.getInt32(0) == GLB_MAGIC) readGlb(bytes);
		else json = haxe.Json.parse(bytes.toString());
		if(json.asset == null || json.asset.version == null || !Std.string(json.asset.version).startsWith('2'))
			throw 'it is not glTF 2.0';
	}

	function readGlb(bytes:Bytes):Void
	{
		var length:Int = bytes.getInt32(8);
		var position:Int = 12;
		var binary:Bytes = null;
		while(position + 8 <= length)
		{
			var chunkLength:Int = bytes.getInt32(position);
			var chunkType:Int = bytes.getInt32(position + 4);
			var chunk:Bytes = bytes.sub(position + 8, chunkLength);
			if(chunkType == CHUNK_JSON) json = haxe.Json.parse(chunk.toString());
			else if(chunkType == CHUNK_BIN && binary == null) binary = chunk;
			position += 8 + chunkLength;
		}
		if(json == null) throw 'the GLB has no JSON chunk';
		// (the first buffer without a "uri" is the GLB's own binary chunk)
		if(binary != null) buffers[0] = binary;
	}

	// ------------------------------------------------------------------------------------------
	// Buffers and accessors
	// ------------------------------------------------------------------------------------------

	function buffer(index:Int):Bytes
	{
		if(buffers[index] != null) return buffers[index];
		var info:Dynamic = list(json.buffers)[index];
		if(info == null || info.uri == null) throw 'buffer $index has no data';
		var bytes:Bytes = readUri(Std.string(info.uri));
		buffers[index] = bytes;
		return bytes;
	}

	function readUri(uri:String):Bytes
	{
		if(uri.startsWith('data:'))
		{
			var comma:Int = uri.indexOf(',');
			return haxe.crypto.Base64.decode(uri.substr(comma + 1));
		}
		return sys.io.File.getBytes(Path.join([folder, StringTools.urlDecode(uri)]));
	}

	function bufferViewBytes(index:Int):{bytes:Bytes, offset:Int, length:Int, stride:Int}
	{
		var view:Dynamic = list(json.bufferViews)[index];
		var bytes:Bytes = buffer(view.buffer);
		return {bytes: bytes, offset: (view.byteOffset != null) ? view.byteOffset : 0, length: view.byteLength,
			stride: (view.byteStride != null) ? view.byteStride : 0};
	}

	static function componentCount(type:String):Int
	{
		return switch(type)
		{
			case 'SCALAR': 1;
			case 'VEC2': 2;
			case 'VEC3': 3;
			case 'VEC4': 4;
			case 'MAT2': 4;
			case 'MAT3': 9;
			case 'MAT4': 16;
			default: 1;
		}
	}

	static function componentSize(componentType:Int):Int
	{
		return switch(componentType)
		{
			case 5120, 5121: 1;
			case 5122, 5123: 2;
			default: 4;
		}
	}

	static function readComponent(bytes:Bytes, position:Int, componentType:Int, normalized:Bool):Float
	{
		return switch(componentType)
		{
			case 5120:
				var v:Int = bytes.get(position);
				if(v > 127) v -= 256;
				normalized ? Math.max(v / 127, -1) : v;
			case 5121:
				var v:Int = bytes.get(position);
				normalized ? v / 255 : v;
			case 5122:
				var v:Int = bytes.getUInt16(position);
				if(v > 32767) v -= 65536;
				normalized ? Math.max(v / 32767, -1) : v;
			case 5123:
				var v:Int = bytes.getUInt16(position);
				normalized ? v / 65535 : v;
			case 5125:
				var v:Float = bytes.getInt32(position);
				if(v < 0) v += 4294967296.0;
				v;
			default:
				bytes.getFloat(position);
		}
	}

	/**
	 * An accessor's values as floats (a matrix is 16 of them, column after column, like the file has it).
	 */
	function readAccessor(index:Int):Float32Array
	{
		var accessor:Dynamic = list(json.accessors)[index];
		if(accessor == null) throw 'accessor $index is missing';
		var count:Int = accessor.count;
		var width:Int = componentCount(accessor.type);
		var componentType:Int = accessor.componentType;
		var normalized:Bool = accessor.normalized == true;
		var out:Float32Array = new Float32Array(count * width);

		if(accessor.bufferView != null)
		{
			var view = bufferViewBytes(accessor.bufferView);
			var size:Int = componentSize(componentType);
			var stride:Int = (view.stride > 0) ? view.stride : size * width;
			var start:Int = view.offset + ((accessor.byteOffset != null) ? accessor.byteOffset : 0);
			for (i in 0...count)
			{
				var position:Int = start + i * stride;
				for (c in 0...width) out[i * width + c] = readComponent(view.bytes, position + c * size, componentType, normalized);
			}
		}

		// (a few values changed on top of it, or of zeros)
		var sparse:Dynamic = accessor.sparse;
		if(sparse != null)
		{
			var sparseCount:Int = sparse.count;
			var indexView = bufferViewBytes(sparse.indices.bufferView);
			var indexStart:Int = indexView.offset + ((sparse.indices.byteOffset != null) ? sparse.indices.byteOffset : 0);
			var indexType:Int = sparse.indices.componentType;
			var valueView = bufferViewBytes(sparse.values.bufferView);
			var valueStart:Int = valueView.offset + ((sparse.values.byteOffset != null) ? sparse.values.byteOffset : 0);
			var size:Int = componentSize(componentType);
			for (i in 0...sparseCount)
			{
				var target:Int = Std.int(readComponent(indexView.bytes, indexStart + i * componentSize(indexType), indexType, false));
				for (c in 0...width)
					out[target * width + c] = readComponent(valueView.bytes, valueStart + (i * width + c) * size, componentType, normalized);
			}
		}
		return out;
	}

	function readIndices(index:Int):Array<Int>
	{
		var values:Float32Array = readAccessor(index);
		return [for (i in 0...values.length) Std.int(values[i])];
	}

	// ------------------------------------------------------------------------------------------
	// Pictures and materials
	// ------------------------------------------------------------------------------------------

	function image(index:Int):Image
	{
		if(images[index] != null) return images[index];
		var info:Dynamic = list(json.images)[index];
		if(info == null) return null;
		var bytes:Bytes = null;
		if(info.bufferView != null)
		{
			var view = bufferViewBytes(info.bufferView);
			bytes = view.bytes.sub(view.offset, view.length);
		}
		else if(info.uri != null) bytes = readUri(Std.string(info.uri));
		var made:Image = (bytes != null) ? Image.fromBytes(bytes) : null;
		if(made == null) trace('[3D] Picture $index of "$path" could not be read');
		images[index] = made;
		return made;
	}

	// A texture of the file (a picture with its sampler), made once for all the materials that use it
	function texture(info:Dynamic):GLTexture
	{
		if(info == null || info.index == null) return null;
		var textureInfo:Dynamic = list(json.textures)[info.index];
		if(textureInfo == null || textureInfo.source == null) return null;
		var key:String = '${textureInfo.source}|${textureInfo.sampler}';
		if(textures.exists(key)) return textures.get(key);

		var sampler:Dynamic = (textureInfo.sampler != null) ? list(json.samplers)[textureInfo.sampler] : null;
		var picture:Image = image(textureInfo.source);
		var made:GLTexture = (picture != null) ? GL3D.textureFromImage(picture,
			(sampler != null && sampler.wrapS != null) ? sampler.wrapS : 0,
			(sampler != null && sampler.wrapT != null) ? sampler.wrapT : 0,
			(sampler != null && sampler.minFilter != null) ? sampler.minFilter : 0,
			(sampler != null && sampler.magFilter != null) ? sampler.magFilter : 0) : null;
		textures.set(key, made);
		return made;
	}

	function material(index:Int):Material3D
	{
		var info:Dynamic = list(json.materials)[index];
		var made:Material3D = new Material3D((info != null && info.name != null) ? info.name : 'material$index');
		if(info == null) return made;

		var pbr:Dynamic = info.pbrMetallicRoughness;
		if(pbr != null)
		{
			var factor:Array<Float> = pbr.baseColorFactor;
			if(factor != null)
			{
				made.red = factor[0];
				made.green = factor[1];
				made.blue = factor[2];
				made.alpha = factor[3];
			}
			if(pbr.metallicFactor != null) made.metallic = pbr.metallicFactor;
			if(pbr.roughnessFactor != null) made.roughness = pbr.roughnessFactor;
			made.baseTexture = texture(pbr.baseColorTexture);
			made.metalRoughTexture = texture(pbr.metallicRoughnessTexture);
			uvTransform(made, pbr.baseColorTexture);
		}
		else
		{
			made.metallic = 0;
		}
		if(info.normalTexture != null)
		{
			made.normalTexture = texture(info.normalTexture);
			if(info.normalTexture.scale != null) made.normalScale = info.normalTexture.scale;
		}
		if(info.occlusionTexture != null)
		{
			made.occlusionTexture = texture(info.occlusionTexture);
			if(info.occlusionTexture.strength != null) made.occlusionStrength = info.occlusionTexture.strength;
		}
		var emissive:Array<Float> = info.emissiveFactor;
		var strength:Float = 1;
		var extensions:Dynamic = info.extensions;
		if(extensions != null)
		{
			if(Reflect.hasField(extensions, 'KHR_materials_unlit')) made.unlit = true;
			var boost:Dynamic = Reflect.field(extensions, 'KHR_materials_emissive_strength');
			if(boost != null && boost.emissiveStrength != null) strength = boost.emissiveStrength;
		}
		if(emissive != null)
		{
			made.emissiveRed = emissive[0] * strength;
			made.emissiveGreen = emissive[1] * strength;
			made.emissiveBlue = emissive[2] * strength;
		}
		made.emissiveTexture = texture(info.emissiveTexture);
		if(made.emissiveTexture != null && emissive == null) made.emissiveRed = made.emissiveGreen = made.emissiveBlue = strength;
		if(info.alphaMode != null) made.alphaMode = Std.string(info.alphaMode).toUpperCase();
		if(info.alphaCutoff != null) made.alphaCutoff = info.alphaCutoff;
		made.doubleSided = info.doubleSided == true;
		return made;
	}

	static function uvTransform(material:Material3D, info:Dynamic):Void
	{
		if(info == null || info.extensions == null) return;
		var transform:Dynamic = Reflect.field(info.extensions, 'KHR_texture_transform');
		if(transform == null) return;
		var offset:Array<Float> = transform.offset;
		var scale:Array<Float> = transform.scale;
		if(offset != null)
		{
			material.uvOffsetX = offset[0];
			material.uvOffsetY = offset[1];
		}
		if(scale != null)
		{
			material.uvScaleX = scale[0];
			material.uvScaleY = scale[1];
		}
	}

	// ------------------------------------------------------------------------------------------
	// Meshes
	// ------------------------------------------------------------------------------------------

	var materialList:Array<Material3D> = [];
	var defaultMaterial:Material3D = null;

	function mesh(index:Int, gpuSkinning:Bool):Mesh3D
	{
		var info:Dynamic = list(json.meshes)[index];
		var made:Mesh3D = new Mesh3D((info.name != null) ? info.name : 'mesh$index');
		if(info.weights != null) made.defaultWeights = [for (w in list(info.weights)) (w:Float)];

		for (p in list(info.primitives))
		{
			var mode:Int = (p.mode != null) ? p.mode : 4;
			if(mode < 4) continue; //(points and lines aren't drawn)
			var attributes:Dynamic = p.attributes;
			if(attributes.POSITION == null) continue;

			var positions:Float32Array = readAccessor(attributes.POSITION);
			var vertexCount:Int = Std.int(positions.length / 3);
			var normals:Float32Array = (attributes.NORMAL != null) ? readAccessor(attributes.NORMAL) : null;
			var uvs:Float32Array = (attributes.TEXCOORD_0 != null) ? readAccessor(attributes.TEXCOORD_0) : null;
			var colors:Float32Array = (attributes.COLOR_0 != null) ? readAccessor(attributes.COLOR_0) : null;
			var tangents:Float32Array = (attributes.TANGENT != null) ? readAccessor(attributes.TANGENT) : null;
			var joints:Float32Array = (attributes.JOINTS_0 != null) ? readAccessor(attributes.JOINTS_0) : null;
			var weights:Float32Array = (attributes.WEIGHTS_0 != null) ? readAccessor(attributes.WEIGHTS_0) : null;
			var indices:Array<Int> = (p.indices != null) ? readIndices(p.indices) : [for (i in 0...vertexCount) i];

			// (strips and fans as plain triangles)
			if(mode == 5 || mode == 6)
			{
				var triangles:Array<Int> = [];
				for (i in 0...indices.length - 2)
				{
					if(mode == 6) // fan: all around the first corner
					{
						if(i == 0) continue;
						triangles.push(indices[0]);
						triangles.push(indices[i]);
						triangles.push(indices[i + 1]);
					}
					else // strip: every other one turned the other way, to face the same side
					{
						triangles.push(indices[(i % 2 == 0) ? i : i + 1]);
						triangles.push(indices[(i % 2 == 0) ? i + 1 : i]);
						triangles.push(indices[i + 2]);
					}
				}
				if(mode == 6 && indices.length >= 3)
				{
					triangles.push(indices[0]);
					triangles.push(indices[indices.length - 2]);
					triangles.push(indices[indices.length - 1]);
				}
				indices = triangles;
			}

			// (colors without alpha get one)
			if(colors != null && colors.length == vertexCount * 3)
			{
				var rgba:Float32Array = new Float32Array(vertexCount * 4);
				for (i in 0...vertexCount)
				{
					rgba[i * 4] = colors[i * 3];
					rgba[i * 4 + 1] = colors[i * 3 + 1];
					rgba[i * 4 + 2] = colors[i * 3 + 2];
					rgba[i * 4 + 3] = 1;
				}
				colors = rgba;
			}

			// (weights that don't add up to 1 are made to)
			if(weights != null)
				for (i in 0...vertexCount)
				{
					var sum:Float = weights[i * 4] + weights[i * 4 + 1] + weights[i * 4 + 2] + weights[i * 4 + 3];
					if(sum > 0 && Math.abs(sum - 1) > 0.0001) for (k in 0...4) weights[i * 4 + k] /= sum;
				}

			var materialIndex:Null<Int> = p.material;
			var mat:Material3D = null;
			if(materialIndex != null && materialIndex < materialList.length) mat = materialList[materialIndex];
			else
			{
				if(defaultMaterial == null)
				{
					defaultMaterial = new Material3D('default');
					defaultMaterial.metallic = 0;
					defaultMaterial.roughness = 0.6;
					model.materials.push(defaultMaterial);
				}
				mat = defaultMaterial;
			}

			// (a mesh without normals is drawn flat: each triangle with its own corners, facing where it faces)
			var morphs:Array<Dynamic> = (p.targets != null) ? list(p.targets) : null;
			if(normals == null)
			{
				var flat = Geometry3D.flatten(positions, uvs, colors, joints, weights, indices);
				positions = flat.positions;
				uvs = flat.uvs;
				colors = flat.colors;
				joints = flat.joints;
				weights = flat.weights;
				indices = flat.indices;
				normals = Geometry3D.flatNormals(positions);
				tangents = null;
				morphs = null;
				vertexCount = Std.int(positions.length / 3);
			}
			if(tangents == null && mat.normalTexture != null && uvs != null) tangents = Geometry3D.tangents(positions, normals, uvs, indices);

			var primitive:Primitive3D = new Primitive3D();
			primitive.material = mat;
			var hasMorphs:Bool = morphs != null && morphs.length > 0;
			if(hasMorphs)
			{
				primitive.morphPositions = [];
				primitive.morphNormals = [];
				for (target in morphs)
				{
					primitive.morphPositions.push((target.POSITION != null) ? readAccessor(target.POSITION) : new Float32Array(vertexCount * 3));
					primitive.morphNormals.push((target.NORMAL != null) ? readAccessor(target.NORMAL) : null);
				}
			}
			var keep:Bool = hasMorphs || (!gpuSkinning && joints != null);
			primitive.upload(positions, normals, uvs, colors, tangents, joints, weights, indices, keep);
			if(!GL3D.uint32Indices() && primitive.indices32)
				trace('[3D] A part of "$path" has more than 65536 corners, which this graphics card can\'t draw at once');
			made.primitives.push(primitive);
		}
		return made;
	}

	// ------------------------------------------------------------------------------------------
	// The model
	// ------------------------------------------------------------------------------------------

	function build():Model3D
	{
		model = new Model3D(Path.withoutDirectory(Path.withoutExtension(path)));
		model.path = path;

		var materialInfos:Array<Dynamic> = list(json.materials);
		for (i in 0...materialInfos.length)
		{
			var made:Material3D = material(i);
			materialList.push(made);
			model.materials.push(made);
		}
		// (each texture is freed with the first material that has it)
		var owned:Array<GLTexture> = [];
		for (texture in textures)
			if(texture != null && owned.indexOf(texture) < 0 && materialList.length > 0)
			{
				owned.push(texture);
				materialList[0].ownTextures.push(texture);
			}

		// the nodes: made first, then put in each other
		var nodeInfos:Array<Dynamic> = list(json.nodes);
		var lights:Array<Dynamic> = (json.extensions != null && Reflect.field(json.extensions, 'KHR_lights_punctual') != null)
			? list(Reflect.field(json.extensions, 'KHR_lights_punctual').lights) : [];
		for (i in 0...nodeInfos.length)
		{
			var info:Dynamic = nodeInfos[i];
			var node:Node3D = new Node3D((info.name != null) ? info.name : 'node$i');
			node.model = model;
			setTransform(node, info);
			model.nodes.push(node);

			var lightInfo:Dynamic = (info.extensions != null) ? Reflect.field(info.extensions, 'KHR_lights_punctual') : null;
			if(lightInfo != null && lightInfo.light != null && lights[lightInfo.light] != null)
				node.add(light(lights[lightInfo.light], node.name + '-light'));
		}
		for (i in 0...nodeInfos.length)
		{
			var children:Array<Int> = nodeInfos[i].children;
			if(children != null) for (child in children) if(model.nodes[child] != null) model.nodes[i].add(model.nodes[child]);
		}

		// skins: the joints of the skeleton, and if the graphics card can bend them itself
		var skinInfos:Array<Dynamic> = list(json.skins);
		var skins:Array<Skin3D> = [];
		for (info in skinInfos)
		{
			var skin:Skin3D = new Skin3D();
			var joints:Array<Int> = info.joints;
			for (j in joints) skin.joints.push(model.nodes[j]);
			if(info.inverseBindMatrices != null)
			{
				var matrices:Float32Array = readAccessor(info.inverseBindMatrices);
				for (j in 0...joints.length)
				{
					var m:Float32Array = new Float32Array(16);
					for (k in 0...16) m[k] = matrices[j * 16 + k];
					skin.inverseBindMatrices.push(m);
				}
			}
			skins.push(skin);
		}

		// meshes, on their nodes
		var meshCache:Map<String, Mesh3D> = [];
		for (i in 0...nodeInfos.length)
		{
			var info:Dynamic = nodeInfos[i];
			if(info.mesh == null) continue;
			var skin:Skin3D = (info.skin != null) ? skins[info.skin] : null;
			var gpu:Bool = skin == null || skin.joints.length <= GL3D.maxJoints();
			var key:String = '${info.mesh}|$gpu';
			// (a mesh kept on the processor is changed there for its node alone: each node has its own copy)
			var morphing:Bool = false;
			for (p in list(list(json.meshes)[info.mesh].primitives)) if(p.targets != null && list(p.targets).length > 0) morphing = true;
			var shareable:Bool = gpu && !morphing;
			var made:Mesh3D = shareable ? meshCache.get(key) : null;
			if(made == null)
			{
				made = mesh(info.mesh, gpu);
				model.meshes.push(made);
				if(shareable) meshCache.set(key, made);
			}
			var node:Node3D = model.nodes[i];
			node.mesh = made;
			node.skin = skin;
			if(info.weights != null) node.morphWeights = [for (w in list(info.weights)) (w:Float)];
			else if(made.defaultWeights != null) node.morphWeights = made.defaultWeights.copy();
		}

		// the scene's top nodes go in the model
		var sceneIndex:Int = (json.scene != null) ? json.scene : 0;
		var scenes:Array<Dynamic> = list(json.scenes);
		var roots:Array<Int> = (scenes.length > sceneIndex && scenes[sceneIndex].nodes != null) ? scenes[sceneIndex].nodes
			: [for (i in 0...model.nodes.length) if(model.nodes[i].parent == null) i];
		for (root in roots) if(model.nodes[root] != null) model.add(model.nodes[root]);

		// animations
		var animationInfos:Array<Dynamic> = list(json.animations);
		for (a in 0...animationInfos.length)
		{
			var info:Dynamic = animationInfos[a];
			var clip:AnimationClip3D = new AnimationClip3D((info.name != null && info.name != '') ? info.name : 'animation$a');
			var samplers:Array<Dynamic> = list(info.samplers);
			for (channelInfo in list(info.channels))
			{
				var target:Dynamic = channelInfo.target;
				if(target == null || target.node == null) continue;
				var sampler:Dynamic = samplers[channelInfo.sampler];
				var path:Int = switch(Std.string(target.path))
				{
					case 'translation': AnimationChannel3D.TRANSLATION;
					case 'rotation': AnimationChannel3D.ROTATION;
					case 'scale': AnimationChannel3D.SCALE;
					case 'weights': AnimationChannel3D.WEIGHTS;
					default: -1;
				}
				if(path < 0 || sampler == null) continue;
				var interpolation:Int = switch(Std.string(sampler.interpolation))
				{
					case 'STEP': AnimationChannel3D.STEP;
					case 'CUBICSPLINE': AnimationChannel3D.CUBIC;
					default: AnimationChannel3D.LINEAR;
				}
				var times:Float32Array = readAccessor(sampler.input);
				var values:Float32Array = readAccessor(sampler.output);
				var width:Int = switch(path)
				{
					case AnimationChannel3D.ROTATION: 4;
					case AnimationChannel3D.WEIGHTS:
						var keys:Int = times.length * ((interpolation == AnimationChannel3D.CUBIC) ? 3 : 1);
						(keys > 0) ? Std.int(values.length / keys) : 0;
					default: 3;
				}
				if(width > 0) clip.addChannel(new AnimationChannel3D(target.node, path, times, values, width, interpolation));
			}
			model.animations.push(clip);
		}

		model.keepRestPose();
		images = [];
		buffers = [];
		return model;
	}

	static function setTransform(node:Node3D, info:Dynamic):Void
	{
		var matrix:Array<Float> = info.matrix;
		if(matrix != null)
		{
			// (taken apart into a position, a rotation and a scale, which animations change)
			var m:Float32Array = new Float32Array(matrix);
			node.setPosition(m[12], m[13], m[14]);
			var sx:Float = Math.sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2]);
			var sy:Float = Math.sqrt(m[4] * m[4] + m[5] * m[5] + m[6] * m[6]);
			var sz:Float = Math.sqrt(m[8] * m[8] + m[9] * m[9] + m[10] * m[10]);
			// (a mirrored one keeps the mirror in its scale)
			var det:Float = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]);
			if(det < 0) sx = -sx;
			node.setScale(sx, sy, sz);
			for (k in 0...3)
			{
				if(sx != 0) m[k] /= sx;
				if(sy != 0) m[4 + k] /= sy;
				if(sz != 0) m[8 + k] /= sz;
			}
			Node3D.quatFromMatrix(m, node.rotation);
			return;
		}
		var t:Array<Float> = info.translation;
		var r:Array<Float> = info.rotation;
		var s:Array<Float> = info.scale;
		if(t != null) node.setPosition(t[0], t[1], t[2]);
		if(r != null) node.rotation.set(r[0], r[1], r[2], r[3]).normalize();
		if(s != null) node.setScale(s[0], s[1], s[2]);
	}

	static function light(info:Dynamic, name:String):Light3D
	{
		var made:Light3D = new Light3D(Std.string(info.type), (info.name != null) ? info.name : name);
		var color:Array<Float> = info.color;
		if(color != null) made.color = flixel.util.FlxColor.fromRGBFloat(Math.pow(color[0], 1 / 2.2), Math.pow(color[1], 1 / 2.2), Math.pow(color[2], 1 / 2.2));
		if(info.intensity != null) made.intensity = info.intensity;
		if(info.range != null) made.range = info.range;
		if(info.spot != null)
		{
			if(info.spot.innerConeAngle != null) made.innerAngle = info.spot.innerConeAngle * 180 / Math.PI;
			if(info.spot.outerConeAngle != null) made.outerAngle = info.spot.outerConeAngle * 180 / Math.PI;
		}
		return made;
	}

	static inline function list(value:Dynamic):Array<Dynamic> return (value != null) ? value : [];
}
