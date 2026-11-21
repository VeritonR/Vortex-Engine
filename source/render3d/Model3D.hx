package render3d;

import render3d.Animation3D;
import render3d.Mesh3D;
import render3d.Math3D;
import render3d.Geometry3D;

/**
 * A model loaded from a file (glTF / GLB, or OBJ), or made by the game (a box, a sphere...): its nodes (the parts and bones), their
 * meshes and materials, and its animations, played by `animation`. It's a node itself: moving, turning or scaling it moves it all.
 *
 *     var fox = Model3D.load('models/fox.glb');
 *     scene.add(fox);
 *     fox.play('Run');
 */
class Model3D extends Node3D
{
	/** Every node of the model, in the file's order (animations name them by index). */
	public var nodes(default, null):Array<Node3D> = [];
	public var materials(default, null):Array<Material3D> = [];
	public var meshes(default, null):Array<Mesh3D> = [];
	public var animations(default, null):Array<AnimationClip3D> = [];
	public var animation(default, null):Animator3D;
	/** Where it was loaded from. */
	public var path:String = null;

	// The pose it's made in, for each node: what animations go back to
	var rest:Array<Array<Float>> = [];
	var animated:Array<Int> = null;

	public function new(?name:String)
	{
		super(name);
		model = this;
		animation = new Animator3D(this);
	}

	/**
	 * Loads a model: a glTF (".gltf" with its files, or one ".glb") or an OBJ (with its ".mtl"). Null if it can't be read.
	 */
	public static function load(path:String):Model3D
	{
		var lower:String = path.toLowerCase();
		if(lower.endsWith('.obj')) return ObjLoader.load(path);
		return GltfLoader.load(path);
	}

	// ------------------------------------------------------------------------------------------
	// Its parts
	// ------------------------------------------------------------------------------------------

	/** A node of the model by its name (a bone, a part), null if it has none by that name. */
	public function getNode(name:String):Node3D
	{
		for (node in nodes) if(node.name == name) return node;
		return null;
	}

	public function getMaterial(name:String):Material3D
	{
		for (material in materials) if(material.name == name) return material;
		return null;
	}

	public function getAnimation(name:String):AnimationClip3D
	{
		for (clip in animations) if(clip.name == name) return clip;
		// (a number: the animation in that place)
		var index:Null<Int> = Std.parseInt(name);
		if(index != null && Std.string(index) == name && index >= 0 && index < animations.length) return animations[index];
		return null;
	}

	public function animationNames():Array<String> return [for (clip in animations) clip.name];
	public function nodeNames():Array<String> return [for (node in nodes) node.name];
	public function materialNames():Array<String> return [for (material in materials) material.name];

	/**
	 * Plays one of its animations (see `Animator3D.play()`).
	 */
	public function play(name:String, loop:Bool = true, fade:Float = 0.2, speed:Float = 1, force:Bool = false):Bool
		return animation.play(name, loop, fade, speed, force);

	/**
	 * Remembers the pose it's in as the one it rests in (called once it's made).
	 */
	public function keepRestPose():Void
	{
		rest = [for (node in nodes) [node.x, node.y, node.z, node.rotation.x, node.rotation.y, node.rotation.z, node.rotation.w,
			node.scaleX, node.scaleY, node.scaleZ]];
	}

	public function resetPose():Void
	{
		for (i in 0...nodes.length) resetNode(i);
	}

	/**
	 * Puts the nodes its animations move back in their rest pose, for them to be moved again this frame.
	 */
	public function resetAnimatedNodes():Void
	{
		if(animated == null)
		{
			var found:Map<Int, Bool> = [];
			for (clip in animations) for (channel in clip.channels) found.set(channel.node, true);
			animated = [for (index in found.keys()) index];
		}
		for (index in animated) resetNode(index);
	}

	function resetNode(index:Int):Void
	{
		var node:Node3D = nodes[index];
		var pose:Array<Float> = rest[index];
		if(node == null || pose == null) return;
		node.x = pose[0];
		node.y = pose[1];
		node.z = pose[2];
		node.rotation.set(pose[3], pose[4], pose[5], pose[6]);
		node.scaleX = pose[7];
		node.scaleY = pose[8];
		node.scaleZ = pose[9];
		if(node.mesh != null && node.mesh.defaultWeights != null) node.morphWeights = node.mesh.defaultWeights.copy();
	}

	override public function update(elapsed:Float):Void
	{
		animation.update(elapsed);
		super.update(elapsed);
	}

	/**
	 * Gives every material of the model this color (multiplied with its texture).
	 */
	public function setColor(color:flixel.util.FlxColor):Void
	{
		for (material in materials) material.setColor(color);
	}

	override public function destroy():Void
	{
		super.destroy();
		for (mesh in meshes) mesh.dispose();
		for (material in materials) material.dispose();
		meshes = [];
		materials = [];
		nodes = [];
		animations = [];
	}

	// ------------------------------------------------------------------------------------------
	// Made by the game
	// ------------------------------------------------------------------------------------------

	/**
	 * A model of one mesh made of these corners (3 floats each), normals, texture coordinates (2 each) and triangles.
	 */
	public static function fromArrays(name:String, positions:Array<Float>, normals:Array<Float>, uvs:Array<Float>, indices:Array<Int>, ?material:Material3D):Model3D
	{
		var model:Model3D = new Model3D(name);
		if(material == null) material = new Material3D(name);
		model.materials.push(material);
		var primitive:Primitive3D = new Primitive3D();
		primitive.material = material;
		primitive.upload(new lime.utils.Float32Array(positions), (normals != null) ? new lime.utils.Float32Array(normals) : null,
			(uvs != null) ? new lime.utils.Float32Array(uvs) : null, null, null, null, null, indices);
		var mesh:Mesh3D = new Mesh3D(name);
		mesh.primitives.push(primitive);
		model.meshes.push(mesh);
		model.mesh = mesh;
		model.nodes.push(model);
		model.keepRestPose();
		return model;
	}
}
