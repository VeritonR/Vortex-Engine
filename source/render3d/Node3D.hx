package render3d;

import lime.utils.Float32Array;
import render3d.Math3D;
import render3d.Mesh3D;

/**
 * Something in a 3D scene: where it is (`x`, `y`, `z`), how it's turned (`angleX`, `angleY`, `angleZ` in degrees, or `rotation` as a
 * quaternion) and its size (`scaleX`, `scaleY`, `scaleZ`), inside of its parent. Models, their parts and bones, lights, cameras and
 * sprites in 3D are all nodes. Scripts change them like sprites: `setProperty('fox.angleY', 90)`, tweens on `x`, `alpha`...
 */
class Node3D
{
	public var name:String;
	public var parent(default, null):Node3D = null;
	public var children(default, null):Array<Node3D> = [];

	public var visible:Bool = true;
	/** Multiplies the alpha of what it draws, and of its children's. */
	public var alpha:Float = 1;
	/** If it's drawn in the shadow map (it casts shadows when a light does). */
	public var castShadows:Bool = true;

	public var x:Float = 0;
	public var y:Float = 0;
	public var z:Float = 0;
	public var scaleX:Float = 1;
	public var scaleY:Float = 1;
	public var scaleZ:Float = 1;

	/** How it's turned. Animations change it; `angleX`/`angleY`/`angleZ` are the same in degrees. */
	public var rotation(default, null):Quat = new Quat();

	public var angleX(get, set):Float;
	public var angleY(get, set):Float;
	public var angleZ(get, set):Float;

	// (the angles scripts set are kept as they were given: worked out from the quaternion they could come back as another
	// equal set of angles, 180 instead of -180, and a tween going from them would jump)
	var euler:Array<Float> = [0, 0, 0];
	var eulerFromRotation:Bool = false;
	var eulerQuat:Quat = new Quat();

	/** Its place in its parent, and in the scene (worked out each frame before it's drawn). */
	public var localMatrix(default, null):Float32Array = Mat4.create();
	public var worldMatrix(default, null):Float32Array = Mat4.create();
	/** Its alpha with its parents'. */
	public var worldAlpha(default, null):Float = 1;
	public var worldVisible(default, null):Bool = true;

	/** What it shows (a model's part), with its skin when it's bent by bones. */
	public var mesh:Mesh3D = null;
	public var skin:Skin3D = null;
	/** The weights of the mesh's morph targets (blend shapes), animations change them. */
	public var morphWeights:Array<Float> = null;

	/** The model it's a part of. */
	public var model:Model3D = null;

	public function new(?name:String)
	{
		this.name = (name != null) ? name : '';
	}

	// ------------------------------------------------------------------------------------------
	// The tree
	// ------------------------------------------------------------------------------------------

	public function add(child:Node3D):Node3D
	{
		if(child == null || child == this) return child;
		// Reject an ancestor before detaching anything. Scene traversal assumes a tree.
		var ancestor = parent;
		while (ancestor != null)
		{
			if (ancestor == child) return child;
			ancestor = ancestor.parent;
		}
		if(child.parent != null) child.parent.remove(child);
		child.parent = this;
		children.push(child);
		return child;
	}

	public function remove(child:Node3D):Node3D
	{
		if(child != null && children.remove(child)) child.parent = null;
		return child;
	}

	public function removeFromParent():Void
	{
		if(parent != null) parent.remove(this);
	}

	/**
	 * The first node with that name in it (itself included), going down its children.
	 */
	public function find(name:String):Node3D
	{
		if(this.name == name) return this;
		for (child in children)
		{
			var found:Node3D = child.find(name);
			if(found != null) return found;
		}
		return null;
	}

	/**
	 * Calls `action` on it and everything under it.
	 */
	public function forEach(action:Node3D->Void):Void
	{
		action(this);
		for (child in children) child.forEach(action);
	}

	// ------------------------------------------------------------------------------------------
	// Transform
	// ------------------------------------------------------------------------------------------

	public function setPosition(x:Float, y:Float, z:Float):Node3D
	{
		this.x = x;
		this.y = y;
		this.z = z;
		return this;
	}

	public function setScale(x:Float, ?y:Float, ?z:Float):Node3D
	{
		scaleX = x;
		scaleY = (y != null) ? y : x;
		scaleZ = (z != null) ? z : x;
		return this;
	}

	public function setAngles(x:Float, y:Float, z:Float):Node3D
	{
		euler[0] = x;
		euler[1] = y;
		euler[2] = z;
		eulerFromRotation = false;
		rotation.setFromEuler(x, y, z);
		eulerQuat.copyFrom(rotation);
		return this;
	}

	function syncEuler():Void
	{
		// (an animation or `lookAt()` turned it: the angles are worked out from that)
		if(rotation.x != eulerQuat.x || rotation.y != eulerQuat.y || rotation.z != eulerQuat.z || rotation.w != eulerQuat.w)
		{
			euler = rotation.toEuler();
			eulerQuat.copyFrom(rotation);
		}
	}

	function get_angleX():Float { syncEuler(); return euler[0]; }
	function get_angleY():Float { syncEuler(); return euler[1]; }
	function get_angleZ():Float { syncEuler(); return euler[2]; }
	function set_angleX(v:Float):Float { syncEuler(); setAngles(v, euler[1], euler[2]); return v; }
	function set_angleY(v:Float):Float { syncEuler(); setAngles(euler[0], v, euler[2]); return v; }
	function set_angleZ(v:Float):Float { syncEuler(); setAngles(euler[0], euler[1], v); return v; }

	/**
	 * Turns it so that its front (-Z, where cameras and lights point) faces that point of its parent's space.
	 */
	public function lookAt(tx:Float, ty:Float, tz:Float):Node3D
	{
		var m:Float32Array = tempMatrix;
		// (the view matrix of an eye looking there, turned back into the eye's own rotation)
		Mat4.lookAt(m, x, y, z, tx, ty, tz);
		Mat4.invert(m, m);
		quatFromMatrix(m, rotation);
		return this;
	}

	static var tempMatrix:Float32Array = Mat4.create();

	public static function quatFromMatrix(m:Float32Array, out:Quat):Quat
	{
		// (the turning part of a matrix without a scale)
		var m00 = m[0], m01 = m[4], m02 = m[8];
		var m10 = m[1], m11 = m[5], m12 = m[9];
		var m20 = m[2], m21 = m[6], m22 = m[10];
		var trace:Float = m00 + m11 + m22;
		if(trace > 0)
		{
			var s:Float = 0.5 / Math.sqrt(trace + 1);
			out.set((m21 - m12) * s, (m02 - m20) * s, (m10 - m01) * s, 0.25 / s);
		}
		else if(m00 > m11 && m00 > m22)
		{
			var s:Float = 2 * Math.sqrt(1 + m00 - m11 - m22);
			out.set(0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s);
		}
		else if(m11 > m22)
		{
			var s:Float = 2 * Math.sqrt(1 + m11 - m00 - m22);
			out.set((m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s);
		}
		else
		{
			var s:Float = 2 * Math.sqrt(1 + m22 - m00 - m11);
			out.set((m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s);
		}
		return out.normalize();
	}

	/**
	 * Works out where it and everything under it are in the scene.
	 */
	public function updateWorld(?parentMatrix:Float32Array, parentAlpha:Float = 1, parentVisible:Bool = true):Void
	{
		Mat4.compose(localMatrix, x, y, z, rotation.x, rotation.y, rotation.z, rotation.w, scaleX, scaleY, scaleZ);
		if(parentMatrix != null) Mat4.multiply(parentMatrix, localMatrix, worldMatrix);
		else Mat4.copy(localMatrix, worldMatrix);
		worldAlpha = parentAlpha * alpha;
		worldVisible = parentVisible && visible;
		for (child in children) child.updateWorld(worldMatrix, worldAlpha, worldVisible);
	}

	/** Where it is in the scene (after the last frame was worked out). */
	public var worldX(get, never):Float;
	public var worldY(get, never):Float;
	public var worldZ(get, never):Float;
	function get_worldX():Float return worldMatrix[12];
	function get_worldY():Float return worldMatrix[13];
	function get_worldZ():Float return worldMatrix[14];

	/**
	 * Called once a frame by its scene, before it's drawn.
	 */
	public function update(elapsed:Float):Void
	{
		// (a child can take itself out while it updates: then the next one is in its place)
		var i:Int = 0;
		while(i < children.length)
		{
			var child:Node3D = children[i];
			child.update(elapsed);
			if(i < children.length && children[i] == child) i++;
		}
	}

	public function destroy():Void
	{
		removeFromParent();
		for (child in children.copy()) child.destroy();
		children = [];
		mesh = null;
		skin = null;
	}

	public function toString():String return '${Type.getClassName(Type.getClass(this)).split('.').pop()}($name)';
}

/**
 * A light of a 3D scene. It shines where its front (-Z) points: `lookAt()` or `angleX` / `angleY` aim it.
 *
 * - "directional": like the sun, from far away; only its direction matters.
 * - "point": a bulb, from where it is, every way, weaker farther away (within `range` when it has one).
 * - "spot": a point light inside of a cone (`innerAngle` to `outerAngle`, in degrees).
 * - "ambient": lights everything the same, from nowhere (adds to the scene's ambient light).
 */
class Light3D extends Node3D
{
	public var type:String = 'directional';
	public var color:flixel.util.FlxColor = flixel.util.FlxColor.WHITE;
	public var intensity:Float = 1;
	/** How far a point or spot light reaches, 0 for as far as its light goes. */
	public var range:Float = 0;
	public var innerAngle:Float = 25;
	public var outerAngle:Float = 35;
	/** If it casts shadows (directional and spot lights; one light of the scene at a time does). */
	public var shadows:Bool = false;
	/** How far around the camera a directional light's shadows go (in the scene's units). */
	public var shadowArea:Float = 12;

	public function new(?type:String, ?name:String)
	{
		super(name);
		if(type != null) this.type = type.toLowerCase();
		castShadows = false;
	}

	/** Where it shines, in the scene (its front, -Z). */
	public function worldDirection(?out:Array<Float>):Array<Float>
	{
		if(out == null) out = [0, 0, 0];
		var m = worldMatrix;
		var dx:Float = -m[8], dy:Float = -m[9], dz:Float = -m[10];
		var len:Float = Math.sqrt(dx * dx + dy * dy + dz * dz);
		if(len == 0)
		{
			out[0] = 0; out[1] = -1; out[2] = 0;
			return out;
		}
		out[0] = dx / len;
		out[1] = dy / len;
		out[2] = dz / len;
		return out;
	}
}

/**
 * The eye a 3D scene is seen from. `fov` is how much it sees up to down, in degrees; `orthographic` sees without perspective,
 * `orthoSize` units tall. With `target` set it keeps looking at that node (and `targetX/Y/Z` past it), wherever it goes.
 */
class Camera3D extends Node3D
{
	public var fov:Float = 60;
	public var near:Float = 0.05;
	public var far:Float = 1000;
	public var orthographic:Bool = false;
	public var orthoSize:Float = 10;

	public var target:Node3D = null;
	public var targetX:Float = 0;
	public var targetY:Float = 0;
	public var targetZ:Float = 0;
	/** Keeps looking at targetX/Y/Z even without a target node. */
	public var lookAtTarget:Bool = false;

	public var viewMatrix(default, null):Float32Array = Mat4.create();
	public var projectionMatrix(default, null):Float32Array = Mat4.create();
	public var viewProjection(default, null):Float32Array = Mat4.create();

	public function new(?name:String)
	{
		super(name != null ? name : 'camera');
		z = 5;
		y = 1;
	}

	/**
	 * Keeps looking at a point (until `stopLooking()`).
	 */
	public function lookAtPoint(x:Float, y:Float, z:Float):Void
	{
		target = null;
		targetX = x;
		targetY = y;
		targetZ = z;
		lookAtTarget = true;
	}

	public function stopLooking():Void
	{
		target = null;
		lookAtTarget = false;
	}

	/**
	 * Works out its matrices for a view of that shape (width over height). `flipY` draws it upside down, the way OpenFL keeps
	 * the textures it draws on.
	 */
	public function updateMatrices(aspect:Float, flipY:Bool):Void
	{
		if(target != null || lookAtTarget)
		{
			var tx:Float = targetX, ty:Float = targetY, tz:Float = targetZ;
			if(target != null)
			{
				tx += target.worldX;
				ty += target.worldY;
				tz += target.worldZ;
			}
			lookAt(tx, ty, tz);
			// (in its parent's space, which for a camera is the scene's)
			updateWorld(parent != null ? parent.worldMatrix : null);
		}
		Mat4.invert(worldMatrix, viewMatrix);
		if(orthographic)
		{
			var h:Float = orthoSize / 2;
			Mat4.orthographic(projectionMatrix, -h * aspect, h * aspect, -h, h, near, far);
		}
		else Mat4.perspective(projectionMatrix, fov, aspect, near, far);
		if(flipY)
		{
			projectionMatrix[1] = -projectionMatrix[1];
			projectionMatrix[5] = -projectionMatrix[5];
			projectionMatrix[9] = -projectionMatrix[9];
			projectionMatrix[13] = -projectionMatrix[13];
		}
		Mat4.multiply(projectionMatrix, viewMatrix, viewProjection);
	}
}
