package render3d;

import lime.utils.Float32Array;
import render3d.Mesh3D;

/**
 * Shapes made by the game (boxes, planes, spheres, cylinders, cones) and what's worked out for models that don't have it
 * (flat normals, tangents for normal maps).
 */
class Geometry3D
{
	/**
	 * Every triangle with corners of its own (for flat normals): the corners' values copied for each triangle.
	 */
	public static function flatten(positions:Float32Array, uvs:Float32Array, colors:Float32Array, joints:Float32Array, weights:Float32Array,
		indices:Array<Int>):{positions:Float32Array, uvs:Float32Array, colors:Float32Array, joints:Float32Array, weights:Float32Array, indices:Array<Int>}
	{
		inline function expand(source:Float32Array, width:Int):Float32Array
		{
			if(source == null) return null;
			var out:Float32Array = new Float32Array(indices.length * width);
			for (i in 0...indices.length) for (c in 0...width) out[i * width + c] = source[indices[i] * width + c];
			return out;
		}
		return {
			positions: expand(positions, 3),
			uvs: expand(uvs, 2),
			colors: expand(colors, 4),
			joints: expand(joints, 4),
			weights: expand(weights, 4),
			indices: [for (i in 0...indices.length) i]
		};
	}

	/**
	 * Normals for corners that are three by three a triangle: each facing where its triangle faces.
	 */
	public static function flatNormals(positions:Float32Array):Float32Array
	{
		var out:Float32Array = new Float32Array(positions.length);
		var triangles:Int = Std.int(positions.length / 9);
		for (t in 0...triangles)
		{
			var i:Int = t * 9;
			var ax = positions[i + 3] - positions[i], ay = positions[i + 4] - positions[i + 1], az = positions[i + 5] - positions[i + 2];
			var bx = positions[i + 6] - positions[i], by = positions[i + 7] - positions[i + 1], bz = positions[i + 8] - positions[i + 2];
			var nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx;
			var len:Float = Math.sqrt(nx * nx + ny * ny + nz * nz);
			if(len > 0) { nx /= len; ny /= len; nz /= len; }
			for (k in 0...3)
			{
				out[i + k * 3] = nx;
				out[i + k * 3 + 1] = ny;
				out[i + k * 3 + 2] = nz;
			}
		}
		return out;
	}

	/**
	 * Smooth normals: each corner's, the average of the triangles around it.
	 */
	public static function smoothNormals(positions:Float32Array, indices:Array<Int>):Float32Array
	{
		var out:Float32Array = new Float32Array(positions.length);
		var t:Int = 0;
		while(t + 2 < indices.length)
		{
			var a:Int = indices[t] * 3, b:Int = indices[t + 1] * 3, c:Int = indices[t + 2] * 3;
			var ax = positions[b] - positions[a], ay = positions[b + 1] - positions[a + 1], az = positions[b + 2] - positions[a + 2];
			var bx = positions[c] - positions[a], by = positions[c + 1] - positions[a + 1], bz = positions[c + 2] - positions[a + 2];
			var nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx;
			for (corner in [a, b, c])
			{
				out[corner] += nx;
				out[corner + 1] += ny;
				out[corner + 2] += nz;
			}
			t += 3;
		}
		var v:Int = 0;
		while(v < out.length)
		{
			var len:Float = Math.sqrt(out[v] * out[v] + out[v + 1] * out[v + 1] + out[v + 2] * out[v + 2]);
			if(len > 0) { out[v] /= len; out[v + 1] /= len; out[v + 2] /= len; }
			else out[v + 1] = 1;
			v += 3;
		}
		return out;
	}

	/**
	 * Tangents for a normal map (which way the texture's right goes on the surface, and if it's mirrored), from the triangles'
	 * texture coordinates.
	 */
	public static function tangents(positions:Float32Array, normals:Float32Array, uvs:Float32Array, indices:Array<Int>):Float32Array
	{
		var count:Int = Std.int(positions.length / 3);
		var tan:Array<Float> = [for (i in 0...count * 3) 0.0];
		var bit:Array<Float> = [for (i in 0...count * 3) 0.0];
		var t:Int = 0;
		while(t + 2 < indices.length)
		{
			var i0:Int = indices[t], i1:Int = indices[t + 1], i2:Int = indices[t + 2];
			var e1x = positions[i1 * 3] - positions[i0 * 3], e1y = positions[i1 * 3 + 1] - positions[i0 * 3 + 1], e1z = positions[i1 * 3 + 2] - positions[i0 * 3 + 2];
			var e2x = positions[i2 * 3] - positions[i0 * 3], e2y = positions[i2 * 3 + 1] - positions[i0 * 3 + 1], e2z = positions[i2 * 3 + 2] - positions[i0 * 3 + 2];
			var du1 = uvs[i1 * 2] - uvs[i0 * 2], dv1 = uvs[i1 * 2 + 1] - uvs[i0 * 2 + 1];
			var du2 = uvs[i2 * 2] - uvs[i0 * 2], dv2 = uvs[i2 * 2 + 1] - uvs[i0 * 2 + 1];
			var det:Float = du1 * dv2 - du2 * dv1;
			var r:Float = (det == 0) ? 0 : 1 / det;
			var tx = (e1x * dv2 - e2x * dv1) * r, ty = (e1y * dv2 - e2y * dv1) * r, tz = (e1z * dv2 - e2z * dv1) * r;
			var bx = (e2x * du1 - e1x * du2) * r, by = (e2y * du1 - e1y * du2) * r, bz = (e2z * du1 - e1z * du2) * r;
			for (i in [i0, i1, i2])
			{
				tan[i * 3] += tx; tan[i * 3 + 1] += ty; tan[i * 3 + 2] += tz;
				bit[i * 3] += bx; bit[i * 3 + 1] += by; bit[i * 3 + 2] += bz;
			}
			t += 3;
		}
		var out:Float32Array = new Float32Array(count * 4);
		for (i in 0...count)
		{
			var nx = normals[i * 3], ny = normals[i * 3 + 1], nz = normals[i * 3 + 2];
			var tx = tan[i * 3], ty = tan[i * 3 + 1], tz = tan[i * 3 + 2];
			// (made to stand straight on the normal)
			var d:Float = nx * tx + ny * ty + nz * tz;
			tx -= nx * d; ty -= ny * d; tz -= nz * d;
			var len:Float = Math.sqrt(tx * tx + ty * ty + tz * tz);
			if(len > 0) { tx /= len; ty /= len; tz /= len; }
			else { tx = 1; ty = 0; tz = 0; }
			var cx = ny * tz - nz * ty, cy = nz * tx - nx * tz, cz = nx * ty - ny * tx;
			var handed:Float = (cx * bit[i * 3] + cy * bit[i * 3 + 1] + cz * bit[i * 3 + 2] < 0) ? -1 : 1;
			out[i * 4] = tx;
			out[i * 4 + 1] = ty;
			out[i * 4 + 2] = tz;
			out[i * 4 + 3] = handed;
		}
		return out;
	}

	// ------------------------------------------------------------------------------------------
	// Shapes
	// ------------------------------------------------------------------------------------------

	/**
	 * A shape made by the game, `width` wide, `height` tall and `depth` deep around its middle: "box" (or "cube"), "plane" (flat,
	 * facing up: a floor), "sphere", "cylinder" or "cone". Null for a shape it doesn't know.
	 */
	public static function shape(kind:String, width:Float = 1, height:Float = 1, depth:Float = 1, segments:Int = 24):Model3D
	{
		var p:Array<Float> = [], n:Array<Float> = [], uv:Array<Float> = [], idx:Array<Int> = [];

		inline function corner(x:Float, y:Float, z:Float, nx:Float, ny:Float, nz:Float, u:Float, v:Float):Int
		{
			var index:Int = Std.int(p.length / 3);
			p.push(x); p.push(y); p.push(z);
			n.push(nx); n.push(ny); n.push(nz);
			uv.push(u); uv.push(v);
			return index;
		}
		inline function quad(a:Int, b:Int, c:Int, d:Int):Void
		{
			idx.push(a); idx.push(b); idx.push(c);
			idx.push(a); idx.push(c); idx.push(d);
		}

		var hw:Float = width / 2, hh:Float = height / 2, hd:Float = depth / 2;
		segments = Std.int(Math.max(3, segments));
		switch(kind.toLowerCase())
		{
			case 'box' | 'cube':
				// each side: its 4 corners, facing out
				var faces:Array<Array<Float>> = [
					[0, 0, 1, 1, 0, 0, 0, 1, 0], [0, 0, -1, -1, 0, 0, 0, 1, 0],
					[1, 0, 0, 0, 0, -1, 0, 1, 0], [-1, 0, 0, 0, 0, 1, 0, 1, 0],
					[0, 1, 0, 1, 0, 0, 0, 0, -1], [0, -1, 0, 1, 0, 0, 0, 0, 1]
				];
				for (f in faces)
				{
					// normal, right, up of the side
					var nx = f[0], ny = f[1], nz = f[2], rx = f[3], ry = f[4], rz = f[5], ux = f[6], uy = f[7], uz = f[8];
					inline function at(sr:Float, su:Float, u:Float, v:Float):Int
						return corner((nx + rx * sr + ux * su) * hw, (ny + ry * sr + uy * su) * hh, (nz + rz * sr + uz * su) * hd, nx, ny, nz, u, v);
					quad(at(-1, -1, 0, 1), at(1, -1, 1, 1), at(1, 1, 1, 0), at(-1, 1, 0, 0));
				}
			case 'plane' | 'floor':
				quad(corner(-hw, 0, hd, 0, 1, 0, 0, 1), corner(hw, 0, hd, 0, 1, 0, 1, 1), corner(hw, 0, -hd, 0, 1, 0, 1, 0), corner(-hw, 0, -hd, 0, 1, 0, 0, 0));
			case 'wall' | 'quad':
				quad(corner(-hw, -hh, 0, 0, 0, 1, 0, 1), corner(hw, -hh, 0, 0, 0, 1, 1, 1), corner(hw, hh, 0, 0, 0, 1, 1, 0), corner(-hw, hh, 0, 0, 0, 1, 0, 0));
			case 'sphere':
				var rings:Int = Std.int(Math.max(2, segments / 2));
				for (r in 0...rings + 1)
				{
					var phi:Float = Math.PI * r / rings;
					for (s in 0...segments + 1)
					{
						var theta:Float = 2 * Math.PI * s / segments;
						var nx:Float = Math.sin(phi) * Math.sin(theta), ny:Float = Math.cos(phi), nz:Float = Math.sin(phi) * Math.cos(theta);
						corner(nx * hw, ny * hh, nz * hd, nx, ny, nz, s / segments, r / rings);
					}
				}
				for (r in 0...rings)
					for (s in 0...segments)
					{
						var a:Int = r * (segments + 1) + s;
						var b:Int = a + segments + 1;
						quad(a, b, b + 1, a + 1);
					}
			case 'cylinder' | 'cone':
				var cone:Bool = kind.toLowerCase() == 'cone';
				var slope:Float = cone ? (hw / height) : 0;
				var start:Int = Std.int(p.length / 3);
				for (s in 0...segments + 1)
				{
					var theta:Float = 2 * Math.PI * s / segments;
					var sx:Float = Math.sin(theta), sz:Float = Math.cos(theta);
					var len:Float = Math.sqrt(1 + slope * slope);
					corner(sx * hw, -hh, sz * hd, sx / len, slope / len, sz / len, s / segments, 1);
					corner(cone ? 0 : sx * hw, hh, cone ? 0 : sz * hd, sx / len, slope / len, sz / len, s / segments, 0);
				}
				for (s in 0...segments)
				{
					var a:Int = start + s * 2;
					quad(a, a + 2, a + 3, a + 1);
				}
				// the caps
				for (top in (cone ? [false] : [false, true]))
				{
					var y:Float = top ? hh : -hh;
					var ny:Float = top ? 1 : -1;
					var middle:Int = corner(0, y, 0, 0, ny, 0, 0.5, 0.5);
					var first:Int = Std.int(p.length / 3);
					for (s in 0...segments + 1)
					{
						var theta:Float = 2 * Math.PI * s / segments;
						corner(Math.sin(theta) * hw, y, Math.cos(theta) * hd, 0, ny, 0, 0.5 + Math.sin(theta) / 2, 0.5 - Math.cos(theta) / 2);
					}
					for (s in 0...segments)
					{
						if(top) { idx.push(middle); idx.push(first + s); idx.push(first + s + 1); }
						else { idx.push(middle); idx.push(first + s + 1); idx.push(first + s); }
					}
				}
			default:
				return null;
		}

		var material:Material3D = new Material3D(kind);
		material.metallic = 0;
		material.roughness = 0.7;
		return Model3D.fromArrays(kind, p, n, uv, idx, material);
	}
}

/**
 * Reads OBJ models (Wavefront): their corners, texture coordinates, normals and faces, and the colors and textures of their
 * materials from the ".mtl" file they name ("Kd", "map_Kd", "d").
 */
class ObjLoader
{
	public static function load(path:String):Model3D
	{
		try
		{
			return read(path);
		}
		catch(e:Dynamic)
		{
			trace('[3D] "$path" could not be read: $e');
			return null;
		}
	}

	static function read(path:String):Model3D
	{
		var folder:String = haxe.io.Path.directory(path);
		var text:String = sys.io.File.getContent(path);
		var vs:Array<Float> = [], vts:Array<Float> = [], vns:Array<Float> = [];
		var model:Model3D = new Model3D(haxe.io.Path.withoutDirectory(haxe.io.Path.withoutExtension(path)));
		model.path = path;
		var materials:Map<String, Material3D> = [];

		// each material's triangles, as corners of [position, uv, normal]
		var groups:Array<{material:String, corners:Array<Array<Int>>}> = [];
		var current:{material:String, corners:Array<Array<Int>>} = null;
		inline function group(name:String):Void
		{
			current = null;
			for (g in groups) if(g.material == name) current = g;
			if(current == null)
			{
				current = {material: name, corners: []};
				groups.push(current);
			}
		}
		group('');

		for (rawLine in text.split('\n'))
		{
			var line:String = rawLine.trim();
			if(line.length == 0 || line.charAt(0) == '#') continue;
			var parts:Array<String> = [for (part in ~/\s+/g.split(line)) if(part.length > 0) part];
			switch(parts[0])
			{
				case 'v': for (i in 1...4) vs.push(Std.parseFloat(parts[i]));
				case 'vt':
					vts.push(Std.parseFloat(parts[1]));
					vts.push(1 - Std.parseFloat(parts.length > 2 ? parts[2] : '0'));
				case 'vn': for (i in 1...4) vns.push(Std.parseFloat(parts[i]));
				case 'usemtl': group(parts.length > 1 ? parts[1] : '');
				case 'mtllib':
					var mtl:String = haxe.io.Path.join([folder, line.substr(7).trim()]);
					if(sys.FileSystem.exists(mtl)) readMtl(mtl, folder, materials, model);
				case 'f':
					var face:Array<Array<Int>> = [];
					for (i in 1...parts.length)
					{
						var ids:Array<String> = parts[i].split('/');
						var vertexCount:Int = Std.int(vs.length / 3);
						inline function resolve(id:String, total:Int):Int
						{
							if(id == null || id.length == 0) return -1;
							var n:Int = Std.parseInt(id);
							return (n < 0) ? total + n : n - 1;
						}
						face.push([resolve(ids[0], vertexCount), resolve(ids.length > 1 ? ids[1] : null, Std.int(vts.length / 2)),
							resolve(ids.length > 2 ? ids[2] : null, Std.int(vns.length / 3))]);
					}
					// (a polygon: a fan of triangles)
					for (i in 1...face.length - 1)
					{
						current.corners.push(face[0]);
						current.corners.push(face[i]);
						current.corners.push(face[i + 1]);
					}
				default:
			}
		}

		var mesh:Mesh3D = new Mesh3D(model.name);
		for (g in groups)
		{
			if(g.corners.length == 0) continue;
			var positions:Float32Array = new Float32Array(g.corners.length * 3);
			var uvs:Float32Array = new Float32Array(g.corners.length * 2);
			var hasNormals:Bool = true;
			var normals:Float32Array = new Float32Array(g.corners.length * 3);
			for (i in 0...g.corners.length)
			{
				var c:Array<Int> = g.corners[i];
				for (k in 0...3) positions[i * 3 + k] = (c[0] >= 0) ? vs[c[0] * 3 + k] : 0;
				if(c[1] >= 0) { uvs[i * 2] = vts[c[1] * 2]; uvs[i * 2 + 1] = vts[c[1] * 2 + 1]; }
				if(c[2] >= 0) for (k in 0...3) normals[i * 3 + k] = vns[c[2] * 3 + k];
				else hasNormals = false;
			}
			if(!hasNormals) normals = Geometry3D.flatNormals(positions);

			var material:Material3D = materials.get(g.material);
			if(material == null)
			{
				material = new Material3D(g.material);
				material.metallic = 0;
				material.roughness = 0.7;
				materials.set(g.material, material);
				model.materials.push(material);
			}
			var primitive:Primitive3D = new Primitive3D();
			primitive.material = material;
			primitive.upload(positions, normals, uvs, null, null, null, null, null);
			mesh.primitives.push(primitive);
		}
		model.meshes.push(mesh);
		var node:Node3D = new Node3D(model.name);
		node.mesh = mesh;
		node.model = model;
		model.nodes.push(node);
		model.add(node);
		model.keepRestPose();
		return model;
	}

	static function readMtl(path:String, folder:String, materials:Map<String, Material3D>, model:Model3D):Void
	{
		var material:Material3D = null;
		for (rawLine in sys.io.File.getContent(path).split('\n'))
		{
			var line:String = rawLine.trim();
			var parts:Array<String> = [for (part in ~/\s+/g.split(line)) if(part.length > 0) part];
			if(parts.length < 2) continue;
			switch(parts[0])
			{
				case 'newmtl':
					material = new Material3D(parts[1]);
					material.metallic = 0;
					material.roughness = 0.7;
					materials.set(parts[1], material);
					model.materials.push(material);
				case 'Kd' if(material != null):
					material.red = Math.pow(Std.parseFloat(parts[1]), 2.2);
					material.green = Math.pow(Std.parseFloat(parts[2]), 2.2);
					material.blue = Math.pow(Std.parseFloat(parts[3]), 2.2);
				case 'd' if(material != null):
					material.alpha = Std.parseFloat(parts[1]);
					if(material.alpha < 1) material.alphaMode = 'BLEND';
				case 'Ns' if(material != null):
					// (shininess 0 to 1000 as roughness)
					material.roughness = 1 - Math.min(1, Math.sqrt(Std.parseFloat(parts[1]) / 1000));
				case 'map_Kd' if(material != null):
					var file:String = haxe.io.Path.join([folder, parts[parts.length - 1]]);
					if(sys.FileSystem.exists(file))
					{
						var image:lime.graphics.Image = lime.graphics.Image.fromFile(file);
						var texture = GL3D.textureFromImage(image);
						if(texture != null)
						{
							material.baseTexture = texture;
							material.ownTextures.push(texture);
						}
					}
				default:
			}
		}
	}
}
