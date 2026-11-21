package render3d;

import lime.utils.Float32Array;

/**
 * The math of the 3D renderer: 4x4 matrices kept the way the graphics card reads them (16 floats, column after column), and
 * quaternions for rotations. Right-handed, Y up, the camera looking down -Z (glTF's and OpenGL's way).
 */
class Mat4
{
	public static inline function create():Float32Array
	{
		var m:Float32Array = new Float32Array(16);
		identity(m);
		return m;
	}

	public static function identity(m:Float32Array):Float32Array
	{
		for (i in 0...16) m[i] = (i % 5 == 0) ? 1 : 0;
		return m;
	}

	public static function copy(from:Float32Array, to:Float32Array):Float32Array
	{
		for (i in 0...16) to[i] = from[i];
		return to;
	}

	/**
	 * out = a * b (b is done first, then a). `out` can be one of them.
	 */
	public static function multiply(a:Float32Array, b:Float32Array, out:Float32Array):Float32Array
	{
		var a00 = a[0], a01 = a[1], a02 = a[2], a03 = a[3];
		var a10 = a[4], a11 = a[5], a12 = a[6], a13 = a[7];
		var a20 = a[8], a21 = a[9], a22 = a[10], a23 = a[11];
		var a30 = a[12], a31 = a[13], a32 = a[14], a33 = a[15];
		for (col in 0...4)
		{
			var b0 = b[col * 4], b1 = b[col * 4 + 1], b2 = b[col * 4 + 2], b3 = b[col * 4 + 3];
			out[col * 4] = a00 * b0 + a10 * b1 + a20 * b2 + a30 * b3;
			out[col * 4 + 1] = a01 * b0 + a11 * b1 + a21 * b2 + a31 * b3;
			out[col * 4 + 2] = a02 * b0 + a12 * b1 + a22 * b2 + a32 * b3;
			out[col * 4 + 3] = a03 * b0 + a13 * b1 + a23 * b2 + a33 * b3;
		}
		return out;
	}

	/**
	 * A translation, a rotation (quaternion) and a scale, in that order of importance: scaled, turned, then moved.
	 */
	public static function compose(out:Float32Array, tx:Float, ty:Float, tz:Float, qx:Float, qy:Float, qz:Float, qw:Float, sx:Float, sy:Float, sz:Float):Float32Array
	{
		var x2 = qx + qx, y2 = qy + qy, z2 = qz + qz;
		var xx = qx * x2, xy = qx * y2, xz = qx * z2;
		var yy = qy * y2, yz = qy * z2, zz = qz * z2;
		var wx = qw * x2, wy = qw * y2, wz = qw * z2;
		out[0] = (1 - (yy + zz)) * sx;
		out[1] = (xy + wz) * sx;
		out[2] = (xz - wy) * sx;
		out[3] = 0;
		out[4] = (xy - wz) * sy;
		out[5] = (1 - (xx + zz)) * sy;
		out[6] = (yz + wx) * sy;
		out[7] = 0;
		out[8] = (xz + wy) * sz;
		out[9] = (yz - wx) * sz;
		out[10] = (1 - (xx + yy)) * sz;
		out[11] = 0;
		out[12] = tx;
		out[13] = ty;
		out[14] = tz;
		out[15] = 1;
		return out;
	}

	public static function invert(m:Float32Array, out:Float32Array):Bool
	{
		var a00 = m[0], a01 = m[1], a02 = m[2], a03 = m[3];
		var a10 = m[4], a11 = m[5], a12 = m[6], a13 = m[7];
		var a20 = m[8], a21 = m[9], a22 = m[10], a23 = m[11];
		var a30 = m[12], a31 = m[13], a32 = m[14], a33 = m[15];
		var b00 = a00 * a11 - a01 * a10, b01 = a00 * a12 - a02 * a10, b02 = a00 * a13 - a03 * a10;
		var b03 = a01 * a12 - a02 * a11, b04 = a01 * a13 - a03 * a11, b05 = a02 * a13 - a03 * a12;
		var b06 = a20 * a31 - a21 * a30, b07 = a20 * a32 - a22 * a30, b08 = a20 * a33 - a23 * a30;
		var b09 = a21 * a32 - a22 * a31, b10 = a21 * a33 - a23 * a31, b11 = a22 * a33 - a23 * a32;
		var det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
		if(det == 0) return false;
		det = 1 / det;
		out[0] = (a11 * b11 - a12 * b10 + a13 * b09) * det;
		out[1] = (a02 * b10 - a01 * b11 - a03 * b09) * det;
		out[2] = (a31 * b05 - a32 * b04 + a33 * b03) * det;
		out[3] = (a22 * b04 - a21 * b05 - a23 * b03) * det;
		out[4] = (a12 * b08 - a10 * b11 - a13 * b07) * det;
		out[5] = (a00 * b11 - a02 * b08 + a03 * b07) * det;
		out[6] = (a32 * b02 - a30 * b05 - a33 * b01) * det;
		out[7] = (a20 * b05 - a22 * b02 + a23 * b01) * det;
		out[8] = (a10 * b10 - a11 * b08 + a13 * b06) * det;
		out[9] = (a01 * b08 - a00 * b10 - a03 * b06) * det;
		out[10] = (a30 * b04 - a31 * b02 + a33 * b00) * det;
		out[11] = (a21 * b02 - a20 * b04 - a23 * b00) * det;
		out[12] = (a11 * b07 - a10 * b09 - a12 * b06) * det;
		out[13] = (a00 * b09 - a01 * b07 + a02 * b06) * det;
		out[14] = (a31 * b01 - a30 * b03 - a32 * b00) * det;
		out[15] = (a20 * b03 - a21 * b01 + a22 * b00) * det;
		return true;
	}

	/**
	 * What turns the normals of a model with this matrix: the inverse of its turning part, flipped (the same matrix when it isn't
	 * stretched more one way than another).
	 */
	public static function normalMatrix(m:Float32Array, out:Float32Array):Float32Array
	{
		var inv:Float32Array = Mat4.temp;
		if(!invert(m, inv))
		{
			identity(out);
			return out;
		}
		// transpose of the inverse, without the translation
		out[0] = inv[0]; out[1] = inv[4]; out[2] = inv[8]; out[3] = 0;
		out[4] = inv[1]; out[5] = inv[5]; out[6] = inv[9]; out[7] = 0;
		out[8] = inv[2]; out[9] = inv[6]; out[10] = inv[10]; out[11] = 0;
		out[12] = 0; out[13] = 0; out[14] = 0; out[15] = 1;
		return out;
	}

	static var temp:Float32Array = create();

	/**
	 * A perspective projection: `fov` is the vertical field of view in degrees.
	 */
	public static function perspective(out:Float32Array, fov:Float, aspect:Float, near:Float, far:Float):Float32Array
	{
		var f:Float = 1 / Math.tan(fov * Math.PI / 360);
		identity(out);
		out[0] = f / aspect;
		out[5] = f;
		out[10] = (far + near) / (near - far);
		out[11] = -1;
		out[14] = (2 * far * near) / (near - far);
		out[15] = 0;
		return out;
	}

	public static function orthographic(out:Float32Array, left:Float, right:Float, bottom:Float, top:Float, near:Float, far:Float):Float32Array
	{
		identity(out);
		out[0] = 2 / (right - left);
		out[5] = 2 / (top - bottom);
		out[10] = -2 / (far - near);
		out[12] = -(right + left) / (right - left);
		out[13] = -(top + bottom) / (top - bottom);
		out[14] = -(far + near) / (far - near);
		return out;
	}

	/**
	 * The view of an eye at (ex, ey, ez) looking at (tx, ty, tz), with `up` up.
	 */
	public static function lookAt(out:Float32Array, ex:Float, ey:Float, ez:Float, tx:Float, ty:Float, tz:Float, ux:Float = 0, uy:Float = 1, uz:Float = 0):Float32Array
	{
		var zx = ex - tx, zy = ey - ty, zz = ez - tz;
		var len = Math.sqrt(zx * zx + zy * zy + zz * zz);
		if(len == 0) { zz = 1; len = 1; }
		zx /= len; zy /= len; zz /= len;
		var xx = uy * zz - uz * zy, xy = uz * zx - ux * zz, xz = ux * zy - uy * zx;
		len = Math.sqrt(xx * xx + xy * xy + xz * xz);
		if(len == 0)
		{
			// (looking straight up or down: another up)
			xx = 1; xy = 0; xz = 0; len = 1;
		}
		xx /= len; xy /= len; xz /= len;
		var yx = zy * xz - zz * xy, yy = zz * xx - zx * xz, yz = zx * xy - zy * xx;
		out[0] = xx; out[1] = yx; out[2] = zx; out[3] = 0;
		out[4] = xy; out[5] = yy; out[6] = zy; out[7] = 0;
		out[8] = xz; out[9] = yz; out[10] = zz; out[11] = 0;
		out[12] = -(xx * ex + xy * ey + xz * ez);
		out[13] = -(yx * ex + yy * ey + yz * ez);
		out[14] = -(zx * ex + zy * ey + zz * ez);
		out[15] = 1;
		return out;
	}

	public static inline function transformX(m:Float32Array, x:Float, y:Float, z:Float):Float return m[0] * x + m[4] * y + m[8] * z + m[12];
	public static inline function transformY(m:Float32Array, x:Float, y:Float, z:Float):Float return m[1] * x + m[5] * y + m[9] * z + m[13];
	public static inline function transformZ(m:Float32Array, x:Float, y:Float, z:Float):Float return m[2] * x + m[6] * y + m[10] * z + m[14];

	/**
	 * The largest of how much the matrix stretches its three axes (for the size of bounding spheres).
	 */
	public static function maxScale(m:Float32Array):Float
	{
		var sx = m[0] * m[0] + m[1] * m[1] + m[2] * m[2];
		var sy = m[4] * m[4] + m[5] * m[5] + m[6] * m[6];
		var sz = m[8] * m[8] + m[9] * m[9] + m[10] * m[10];
		return Math.sqrt(Math.max(sx, Math.max(sy, sz)));
	}
}

/**
 * A rotation as a quaternion (x, y, z, w).
 */
class Quat
{
	public var x:Float;
	public var y:Float;
	public var z:Float;
	public var w:Float;

	public function new(x:Float = 0, y:Float = 0, z:Float = 0, w:Float = 1)
	{
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
	}

	public inline function set(x:Float, y:Float, z:Float, w:Float):Quat
	{
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
		return this;
	}

	public inline function copyFrom(q:Quat):Quat return set(q.x, q.y, q.z, q.w);

	/**
	 * From angles in degrees, turned around X, then Y, then Z (each around the axes as they were at first).
	 */
	public function setFromEuler(degX:Float, degY:Float, degZ:Float):Quat
	{
		var hx = degX * Math.PI / 360, hy = degY * Math.PI / 360, hz = degZ * Math.PI / 360;
		var cx = Math.cos(hx), sx = Math.sin(hx);
		var cy = Math.cos(hy), sy = Math.sin(hy);
		var cz = Math.cos(hz), sz = Math.sin(hz);
		// q = qz * qy * qx
		x = sx * cy * cz - cx * sy * sz;
		y = cx * sy * cz + sx * cy * sz;
		z = cx * cy * sz - sx * sy * cz;
		w = cx * cy * cz + sx * sy * sz;
		return this;
	}

	/**
	 * Back to angles in degrees (the same order as `setFromEuler()`), as [x, y, z].
	 */
	public function toEuler():Array<Float>
	{
		var sinp:Float = 2 * (w * y - z * x);
		var ex:Float = Math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y));
		var ey:Float = (Math.abs(sinp) >= 1) ? (sinp > 0 ? Math.PI / 2 : -Math.PI / 2) : Math.asin(sinp);
		var ez:Float = Math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z));
		var toDeg:Float = 180 / Math.PI;
		return [ex * toDeg, ey * toDeg, ez * toDeg];
	}

	public function normalize():Quat
	{
		var len:Float = Math.sqrt(x * x + y * y + z * z + w * w);
		if(len > 0)
		{
			x /= len; y /= len; z /= len; w /= len;
		}
		else w = 1;
		return this;
	}

	/**
	 * The rotation of this one followed by... (this = this * q).
	 */
	public function multiply(q:Quat):Quat
	{
		return set(w * q.x + x * q.w + y * q.z - z * q.y,
			w * q.y - x * q.z + y * q.w + z * q.x,
			w * q.z + x * q.y - y * q.x + z * q.w,
			w * q.w - x * q.x - y * q.y - z * q.z);
	}

	/**
	 * Between `a` and `b` (`t` from 0 to 1), the shortest way around.
	 */
	public function slerp(a:Quat, b:Quat, t:Float):Quat
	{
		var bx = b.x, by = b.y, bz = b.z, bw = b.w;
		var cos:Float = a.x * bx + a.y * by + a.z * bz + a.w * bw;
		if(cos < 0)
		{
			cos = -cos;
			bx = -bx; by = -by; bz = -bz; bw = -bw;
		}
		var k0:Float, k1:Float;
		if(cos > 0.9995)
		{
			k0 = 1 - t;
			k1 = t;
		}
		else
		{
			var angle:Float = Math.acos(cos);
			var sin:Float = Math.sin(angle);
			k0 = Math.sin((1 - t) * angle) / sin;
			k1 = Math.sin(t * angle) / sin;
		}
		set(a.x * k0 + bx * k1, a.y * k0 + by * k1, a.z * k0 + bz * k1, a.w * k0 + bw * k1);
		return normalize();
	}
}
