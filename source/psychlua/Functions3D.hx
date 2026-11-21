package psychlua;

#if LUA_ALLOWED
import llua.State;
#end
import flixel.util.FlxColor;
import render3d.*;
import render3d.Node3D;
import render3d.Mesh3D;

/**
 * Vortex Engine's 3D for Lua: scenes drawn by the graphics card (render3d), with glTF / GLB / OBJ models, their skeletal animations,
 * lights and shadows, a sky and fog, and 2D sprites standing in 3D. Scenes, models, lights and sprites are kept by their tag like
 * Lua sprites: `setProperty('fox.angleY', 90)`, `getProperty('stage3d.camera3D.fov')` and tweens work on them.
 */
class Functions3D
{
	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua)
	{
		var lua:State = funk.lua;

		// ------------------------------------------------------------------------------------------
		// Scenes
		// ------------------------------------------------------------------------------------------

		// A 3D scene: a sprite of its own (addLuaSprite(tag) shows it, setObjectCamera puts it on the HUD), the size of the screen
		// unless given another
		Lua_helper.add_callback(lua, "makeScene3D", function(tag:String, ?x:Float = 0, ?y:Float = 0, ?width:Int = 0, ?height:Int = 0) {
			tag = tag.replace('.', '');
			LuaUtils.destroyObject(tag);
			if(!GL3D.available())
			{
				FunkinLua.luaTrace('makeScene3D: 3D can\'t be drawn here', false, false, FlxColor.RED);
				return false;
			}
			var scene:Scene3D = new Scene3D(x, y, (width > 0) ? width : null, (height > 0) ? height : null);
			scene.cameras = [PlayState.instance != null ? PlayState.instance.camGame : FlxG.camera];
			// (a view of its own: it doesn't scroll with the stage's camera, setScrollFactor changes that)
			scene.scrollFactor.set(0, 0);
			scene.fitCamera = width <= 0 && height <= 0;
			MusicBeatState.getVariables().set(tag, scene);
			keepTrackOf(scene);
			return true;
		});

		// Where the scene's camera is, and optionally the point it looks at
		Lua_helper.add_callback(lua, "setScene3DCamera", function(scene:String, x:Float, y:Float, z:Float, ?lookX:Null<Float>, ?lookY:Null<Float>, ?lookZ:Null<Float>) {
			var found:Scene3D = sceneOf(scene, 'setScene3DCamera');
			if(found == null) return false;
			found.camera3D.setPosition(x, y, z);
			if(lookX != null && lookY != null && lookZ != null) found.camera3D.lookAtPoint(lookX, lookY, lookZ);
			return true;
		});
		Lua_helper.add_callback(lua, "setScene3DCameraLookAt", function(scene:String, x:Float, y:Float, z:Float) {
			var found:Scene3D = sceneOf(scene, 'setScene3DCameraLookAt');
			if(found == null) return false;
			found.camera3D.lookAtPoint(x, y, z);
			return true;
		});
		// The camera keeps looking at a model (or anything of the scene), with an offset; no tag stops it
		Lua_helper.add_callback(lua, "setScene3DCameraTarget", function(scene:String, ?target:String, ?offsetX:Float = 0, ?offsetY:Float = 0, ?offsetZ:Float = 0) {
			var found:Scene3D = sceneOf(scene, 'setScene3DCameraTarget');
			if(found == null) return false;
			if(target == null || target.length == 0)
			{
				found.camera3D.stopLooking();
				return true;
			}
			var node:Node3D = nodeOf(target, 'setScene3DCameraTarget');
			if(node == null) return false;
			found.camera3D.target = node;
			found.camera3D.targetX = offsetX;
			found.camera3D.targetY = offsetY;
			found.camera3D.targetZ = offsetZ;
			return true;
		});

		// The sky: colors from the top to the horizon to the bottom ("" or nil turns it off: the 2D behind shows again)
		Lua_helper.add_callback(lua, "setScene3DSky", function(scene:String, ?top:String, ?horizon:String, ?bottom:String) {
			var found:Scene3D = sceneOf(scene, 'setScene3DSky');
			if(found == null) return false;
			if(top == null || top.length == 0)
			{
				found.skyEnabled = false;
				return true;
			}
			found.skyTop = CoolUtil.colorFromString(top);
			found.skyHorizon = (horizon != null && horizon.length > 0) ? CoolUtil.colorFromString(horizon) : found.skyTop;
			found.skyBottom = (bottom != null && bottom.length > 0) ? CoolUtil.colorFromString(bottom) : found.skyHorizon;
			found.skyEnabled = true;
			return true;
		});
		// A 360 picture as the sky (equirectangular, from images/), turned by `turn` (0 to 1)
		Lua_helper.add_callback(lua, "setScene3DSkyImage", function(scene:String, image:String, ?turn:Float = 0) {
			var found:Scene3D = sceneOf(scene, 'setScene3DSkyImage');
			if(found == null) return false;
			var picture:lime.graphics.Image = loadImage(image);
			if(picture == null)
			{
				FunkinLua.luaTrace('setScene3DSkyImage: there is no image "$image"', false, false, FlxColor.RED);
				return false;
			}
			found.setSkyImage(picture);
			found.skyTurn = turn;
			return true;
		});
		// The light from everywhere: its color from above (and from below), and how strong it is
		Lua_helper.add_callback(lua, "setScene3DAmbient", function(scene:String, color:String, ?bottomColor:String, ?intensity:Float = 0.35) {
			var found:Scene3D = sceneOf(scene, 'setScene3DAmbient');
			if(found == null) return false;
			found.ambientTop = CoolUtil.colorFromString(color);
			found.ambientBottom = (bottomColor != null && bottomColor.length > 0) ? CoolUtil.colorFromString(bottomColor) : found.ambientTop;
			found.ambientIntensity = intensity;
			return true;
		});
		// Fog from `near` to `far` (scene units) ("" or nil turns it off)
		Lua_helper.add_callback(lua, "setScene3DFog", function(scene:String, ?color:String, ?near:Float = 10, ?far:Float = 60, ?amount:Float = 1) {
			var found:Scene3D = sceneOf(scene, 'setScene3DFog');
			if(found == null) return false;
			if(color == null || color.length == 0)
			{
				found.fogEnabled = false;
				return true;
			}
			found.fogColor = CoolUtil.colorFromString(color);
			found.fogNear = near;
			found.fogFar = far;
			found.fogAmount = amount;
			found.fogEnabled = true;
			return true;
		});

		// ------------------------------------------------------------------------------------------
		// What goes in them
		// ------------------------------------------------------------------------------------------

		// A model (models/name.glb, .gltf or .obj) in a scene
		Lua_helper.add_callback(lua, "makeModel3D", function(tag:String, scene:String, file:String, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0) {
			var found:Scene3D = sceneOf(scene, 'makeModel3D');
			if(found == null) return false;
			var path:String = findModelFile(file);
			if(path == null)
			{
				FunkinLua.luaTrace('makeModel3D: there is no model "$file" (models/$file.glb, .gltf or .obj)', false, false, FlxColor.RED);
				return false;
			}
			var model:Model3D = Model3D.load(path);
			if(model == null)
			{
				FunkinLua.luaTrace('makeModel3D: "$file" could not be read', false, false, FlxColor.RED);
				return false;
			}
			model.name = tag;
			model.setPosition(x, y, z);
			listenToAnimations(tag, model);
			return place(tag, found, model);
		});

		// A shape made by the game: "box", "plane" (a floor), "wall", "sphere", "cylinder" or "cone"
		Lua_helper.add_callback(lua, "makeShape3D", function(tag:String, scene:String, shape:String, ?width:Float = 1, ?height:Float = 1, ?depth:Float = 1, ?color:String) {
			var found:Scene3D = sceneOf(scene, 'makeShape3D');
			if(found == null) return false;
			var model:Model3D = Geometry3D.shape(shape, width, height, depth);
			if(model == null)
			{
				FunkinLua.luaTrace('makeShape3D: there is no shape "$shape" (box, plane, wall, sphere, cylinder, cone)', false, false, FlxColor.RED);
				return false;
			}
			model.name = tag;
			if(color != null && color.length > 0) model.setColor(CoolUtil.colorFromString(color));
			return place(tag, found, model);
		});

		// A 2D sprite standing in the scene: a sprite of a script, a character ("dad", "boyfriend", "gf") or a picture of images/.
		// The sprite stays where it was in 2D unless `hide2D` (then only the 3D one is seen)
		Lua_helper.add_callback(lua, "makeSprite3D", function(tag:String, scene:String, sprite:String, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0, ?hide2D:Bool = true) {
			var found:Scene3D = sceneOf(scene, 'makeSprite3D');
			if(found == null) return false;
			var source:FlxSprite = Std.downcast(LuaUtils.getObjectDirectly(sprite), FlxSprite);
			var own:Bool = false;
			if(source == null)
			{
				var graphic = Paths.image(sprite);
				if(graphic == null)
				{
					FunkinLua.luaTrace('makeSprite3D: there is no sprite or image "$sprite"', false, false, FlxColor.RED);
					return false;
				}
				source = new FlxSprite().loadGraphic(graphic);
				own = true;
			}
			var made:Sprite3D = new Sprite3D(source, tag);
			made.setPosition(x, y, z);
			// (a sprite that isn't on the screen is played by the scene)
			made.updateSprite = own || !isOnState(source);
			if(hide2D && !own) source.visible = false;
			return place(tag, found, made);
		});

		// A light: "directional" (the sun: aim it with angleX / angleY or look3DAt), "point", "spot" or "ambient"
		Lua_helper.add_callback(lua, "makeLight3D", function(tag:String, scene:String, ?type:String = 'directional', ?color:String = 'FFFFFF', ?intensity:Float = 1) {
			var found:Scene3D = sceneOf(scene, 'makeLight3D');
			if(found == null) return false;
			var light:Light3D = new Light3D(type, tag);
			light.color = CoolUtil.colorFromString(color);
			light.intensity = intensity;
			// (a new sun points down and forward, the usual)
			if(light.type == 'directional') light.setAngles(-50, 30, 0);
			return place(tag, found, light);
		});

		// An empty node, to move others together (put them in it with setParent3D)
		Lua_helper.add_callback(lua, "makeGroup3D", function(tag:String, scene:String, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0) {
			var found:Scene3D = sceneOf(scene, 'makeGroup3D');
			if(found == null) return false;
			var group:Node3D = new Node3D(tag);
			group.setPosition(x, y, z);
			return place(tag, found, group);
		});

		// Puts one inside of another (it moves with it), or on a bone of a model: a sword in a hand
		Lua_helper.add_callback(lua, "setParent3D", function(tag:String, parent:String, ?bone:String) {
			var node:Node3D = nodeOf(tag, 'setParent3D');
			if(node == null) return false;
			var target:Node3D = nodeOf(parent, 'setParent3D');
			if(Std.isOfType(LuaUtils.getObjectDirectly(parent), Scene3D)) target = cast(LuaUtils.getObjectDirectly(parent), Scene3D).root;
			if(target == null) return false;
			if(bone != null && bone.length > 0)
			{
				var model:Model3D = Std.downcast(target, Model3D);
				var found:Node3D = (model != null) ? model.getNode(bone) : target.find(bone);
				if(found == null)
				{
					FunkinLua.luaTrace('setParent3D: "$parent" has no bone "$bone"', false, false, FlxColor.RED);
					return false;
				}
				target = found;
			}
			target.add(node);
			return true;
		});

		// Takes it out of its scene (and frees it, unless `destroy` is false: it can be put back with setParent3D)
		Lua_helper.add_callback(lua, "remove3D", function(tag:String, ?destroy:Bool = true) {
			if(Std.isOfType(LuaUtils.getObjectDirectly(tag), Scene3D))
			{
				FunkinLua.luaTrace('remove3D: "$tag" is a scene, removeLuaSprite takes it away', false, false, FlxColor.RED);
				return false;
			}
			var node:Node3D = nodeOf(tag, 'remove3D');
			if(node == null) return false;
			node.removeFromParent();
			if(destroy)
			{
				node.destroy();
				MusicBeatState.getVariables().remove(tag);
			}
			return true;
		});

		Lua_helper.add_callback(lua, "set3DPosition", function(tag:String, x:Float, y:Float, z:Float) {
			var node:Node3D = nodeOf(tag, 'set3DPosition');
			if(node == null) return false;
			node.setPosition(x, y, z);
			return true;
		});
		Lua_helper.add_callback(lua, "set3DRotation", function(tag:String, x:Float, y:Float, z:Float) {
			var node:Node3D = nodeOf(tag, 'set3DRotation');
			if(node == null) return false;
			node.setAngles(x, y, z);
			return true;
		});
		Lua_helper.add_callback(lua, "set3DScale", function(tag:String, x:Float, ?y:Null<Float>, ?z:Null<Float>) {
			var node:Node3D = nodeOf(tag, 'set3DScale');
			if(node == null) return false;
			node.setScale(x, y, z);
			return true;
		});
		// Turns it to face a point (lights and cameras shine and look along their front)
		Lua_helper.add_callback(lua, "look3DAt", function(tag:String, x:Float, y:Float, z:Float) {
			var node:Node3D = nodeOf(tag, 'look3DAt');
			if(node == null) return false;
			node.lookAt(x, y, z);
			return true;
		});
		// Where it is in the scene, as {x, y, z} (a bone too: "fox.b_Head_05")
		Lua_helper.add_callback(lua, "get3DWorldPosition", function(tag:String, ?bone:String) {
			var node:Node3D = nodeOf(tag, 'get3DWorldPosition');
			if(node == null) return null;
			if(bone != null && bone.length > 0)
			{
				var model:Model3D = Std.downcast(node, Model3D);
				node = (model != null) ? model.getNode(bone) : node.find(bone);
				if(node == null) return null;
			}
			return {x: node.worldX, y: node.worldY, z: node.worldZ};
		});

		// ------------------------------------------------------------------------------------------
		// Animations
		// ------------------------------------------------------------------------------------------

		// Plays one of a model's animations, going to it over `fade` seconds. on3DAnimationFinished(tag, name) is called when
		// one that doesn't loop ends
		Lua_helper.add_callback(lua, "play3DAnimation", function(tag:String, name:String, ?loop:Bool = true, ?fade:Float = 0.2, ?speed:Float = 1, ?force:Bool = false) {
			var model:Model3D = modelOf(tag, 'play3DAnimation');
			if(model == null) return false;
			if(!model.play(name, loop, fade, speed, force))
			{
				FunkinLua.luaTrace('play3DAnimation: "$tag" has no animation "$name" (it has: ${model.animationNames().join(', ')})', false, false, FlxColor.RED);
				return false;
			}
			return true;
		});
		Lua_helper.add_callback(lua, "stop3DAnimation", function(tag:String, ?keepPose:Bool = false) {
			var model:Model3D = modelOf(tag, 'stop3DAnimation');
			if(model == null) return false;
			model.animation.stop(keepPose);
			return true;
		});
		Lua_helper.add_callback(lua, "get3DAnimations", function(tag:String) {
			var model:Model3D = modelOf(tag, 'get3DAnimations');
			return (model != null) ? model.animationNames() : [];
		});
		// An animation on top of the one playing, on some bones only if given (and their children): arms waving while walking
		Lua_helper.add_callback(lua, "play3DAnimationLayer", function(tag:String, layer:String, name:String, ?weight:Float = 1, ?loop:Bool = true, ?bones:Array<String>) {
			var model:Model3D = modelOf(tag, 'play3DAnimationLayer');
			if(model == null) return false;
			return model.animation.playLayer(layer, name, weight, loop, 1, bones);
		});
		Lua_helper.add_callback(lua, "set3DAnimationLayerWeight", function(tag:String, layer:String, weight:Float) {
			var model:Model3D = modelOf(tag, 'set3DAnimationLayerWeight');
			if(model == null) return false;
			model.animation.setLayerWeight(layer, weight);
			return true;
		});
		Lua_helper.add_callback(lua, "stop3DAnimationLayer", function(tag:String, layer:String) {
			var model:Model3D = modelOf(tag, 'stop3DAnimationLayer');
			if(model == null) return false;
			model.animation.stopLayer(layer);
			return true;
		});

		// ------------------------------------------------------------------------------------------
		// Materials
		// ------------------------------------------------------------------------------------------

		// The names of a model's materials and of its nodes (its parts and bones)
		Lua_helper.add_callback(lua, "get3DMaterials", function(tag:String) {
			var model:Model3D = modelOf(tag, 'get3DMaterials');
			return (model != null) ? model.materialNames() : [];
		});
		Lua_helper.add_callback(lua, "get3DNodes", function(tag:String) {
			var model:Model3D = modelOf(tag, 'get3DNodes');
			return (model != null) ? model.nodeNames() : [];
		});

		// Changes a material of a model ("" or nil: all of them): "color", "alpha", "metallic", "roughness", "emissive" (a color),
		// "emissiveStrength", "unlit", "doubleSided", "texture" (an image of images/), "alphaMode" ("OPAQUE", "MASK", "BLEND")
		Lua_helper.add_callback(lua, "set3DMaterial", function(tag:String, material:String, property:String, value:Dynamic) {
			var model:Model3D = modelOf(tag, 'set3DMaterial');
			if(model == null) return false;
			var targets:Array<Material3D> = (material == null || material.length == 0) ? model.materials : [for (m in model.materials) if(m.name == material) m];
			if(targets.length == 0)
			{
				FunkinLua.luaTrace('set3DMaterial: "$tag" has no material "$material" (it has: ${model.materialNames().join(', ')})', false, false, FlxColor.RED);
				return false;
			}
			for (target in targets)
			{
				switch(property.toLowerCase())
				{
					case 'color':
						var alpha:Float = target.alpha;
						target.setColor(CoolUtil.colorFromString(Std.string(value)));
						target.alpha = alpha;
					case 'alpha':
						target.alpha = value;
						if(target.alpha < 1 && target.alphaMode == 'OPAQUE') target.alphaMode = 'BLEND';
					case 'metallic': target.metallic = value;
					case 'roughness': target.roughness = value;
					case 'emissive': target.setEmissive(CoolUtil.colorFromString(Std.string(value)));
					case 'emissivestrength':
						var max:Float = Math.max(target.emissiveRed, Math.max(target.emissiveGreen, target.emissiveBlue));
						if(max <= 0) target.setEmissive(FlxColor.WHITE, value);
						else
						{
							var k:Float = value / max;
							target.emissiveRed *= k;
							target.emissiveGreen *= k;
							target.emissiveBlue *= k;
						}
					case 'unlit': target.unlit = value == true;
					case 'doublesided': target.doubleSided = value == true;
					case 'alphamode': target.alphaMode = Std.string(value).toUpperCase();
					case 'alphacutoff': target.alphaCutoff = value;
					case 'texture':
						var picture:lime.graphics.Image = loadImage(Std.string(value));
						if(picture == null)
						{
							FunkinLua.luaTrace('set3DMaterial: there is no image "$value"', false, false, FlxColor.RED);
							return false;
						}
						var texture = GL3D.textureFromImage(picture);
						target.baseTexture = texture;
						target.ownTextures.push(texture);
					default:
						FunkinLua.luaTrace('set3DMaterial: there is no property "$property"', false, false, FlxColor.RED);
						return false;
				}
			}
			return true;
		});
	}
	#end

	// ------------------------------------------------------------------------------------------

	// Scenes made by scripts: the ones never put on the screen (so not freed with it) are freed when the screen changes
	static var made:Array<Scene3D> = [];
	static var listening:Bool = false;

	static function keepTrackOf(scene:Scene3D):Void
	{
		made.push(scene);
		if(listening) return;
		listening = true;
		FlxG.signals.preStateSwitch.add(function() {
			for (scene in made)
				if(scene != null && scene.root != null && !isOnState(scene)) scene.destroy();
			made = [];
		});
	}

	static function sceneOf(tag:String, funcName:String):Scene3D
	{
		var found:Scene3D = Std.downcast(LuaUtils.getObjectDirectly(tag), Scene3D);
		if(found == null) FunkinLua.luaTrace('$funcName: there is no 3D scene "$tag" (makeScene3D)', false, false, FlxColor.RED);
		return found;
	}

	static function nodeOf(tag:String, funcName:String):Node3D
	{
		var value:Dynamic = LuaUtils.getObjectDirectly(tag);
		var found:Node3D = Std.downcast(value, Node3D);
		if(found == null && Std.isOfType(value, Scene3D)) found = cast(value, Scene3D).root;
		if(found == null) FunkinLua.luaTrace('$funcName: there is nothing 3D called "$tag"', false, false, FlxColor.RED);
		return found;
	}

	static function modelOf(tag:String, funcName:String):Model3D
	{
		var found:Model3D = Std.downcast(LuaUtils.getObjectDirectly(tag), Model3D);
		if(found == null) FunkinLua.luaTrace('$funcName: there is no 3D model "$tag"', false, false, FlxColor.RED);
		return found;
	}

	static function place(tag:String, scene:Scene3D, node:Node3D):Bool
	{
		var variables = MusicBeatState.getVariables();
		var old:Node3D = Std.downcast(variables.get(tag), Node3D);
		if(old != null) old.destroy();
		scene.add(node);
		variables.set(tag, node);
		scene.warmUp(node);
		return true;
	}

	static function listenToAnimations(tag:String, model:Model3D):Void
	{
		model.animation.onFinish = function(name:String) {
			if(PlayState.instance != null) PlayState.instance.callOnScripts('on3DAnimationFinished', [tag, name]);
		};
		model.animation.onLoop = function(name:String) {
			if(PlayState.instance != null) PlayState.instance.callOnScripts('on3DAnimationLoop', [tag, name]);
		};
	}

	// (if it's somewhere on the screen, so the game plays it already)
	static function isOnState(sprite:FlxSprite):Bool
	{
		function look(group:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic>):Bool
		{
			if(group == null) return false;
			for (member in group.members)
			{
				if(member == sprite) return true;
				var inner = Std.downcast(member, flixel.group.FlxGroup.FlxTypedGroup);
				if(inner != null && look(cast inner)) return true;
				var spriteGroup = Std.downcast(member, flixel.group.FlxSpriteGroup);
				if(spriteGroup != null && look(cast spriteGroup.group)) return true;
			}
			return false;
		}
		return look(cast FlxG.state);
	}

	/**
	 * Where a model's file is: models/name with .glb, .gltf or .obj (or the name as given), in the mods then the game's files.
	 */
	public static function findModelFile(name:String):String
	{
		if(name == null || name.length == 0) return null;
		var lower:String = name.toLowerCase();
		var hasExtension:Bool = lower.endsWith('.glb') || lower.endsWith('.gltf') || lower.endsWith('.obj');
		var files:Array<String> = hasExtension ? [name] : [name + '.glb', name + '.gltf', name + '.obj'];
		for (file in files)
		{
			var keys:Array<String> = file.startsWith('models/') ? [file] : ['models/' + file, file];
			for (key in keys)
			{
				#if MODS_ALLOWED
				var modded:String = Paths.modFolders(key);
				if(sys.FileSystem.exists(modded)) return modded;
				#end
				var shared:String = Paths.getSharedPath(key);
				if(sys.FileSystem.exists(shared)) return shared;
			}
		}
		return null;
	}

	/**
	 * A picture of images/ (a mod's first) as an image to make a texture from.
	 */
	public static function loadImage(key:String):lime.graphics.Image
	{
		if(key == null || key.length == 0) return null;
		var file:String = key.endsWith('.png') || key.endsWith('.jpg') ? key : key + '.png';
		var keys:Array<String> = ['images/' + file, file];
		for (k in keys)
		{
			#if MODS_ALLOWED
			var modded:String = Paths.modFolders(k);
			if(sys.FileSystem.exists(modded)) return lime.graphics.Image.fromFile(modded);
			#end
			var shared:String = Paths.getSharedPath(k);
			if(sys.FileSystem.exists(shared)) return lime.graphics.Image.fromFile(shared);
			var other:String = Paths.getPath(k, IMAGE);
			if(sys.FileSystem.exists(other)) return lime.graphics.Image.fromFile(other);
		}
		return null;
	}
}
