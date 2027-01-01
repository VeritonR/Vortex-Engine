package psychlua;

#if (!flash && sys)
import flixel.addons.display.FlxRuntimeShader;
#end
import flixel.FlxBasic;
import flixel.FlxObject;
import objects.Note;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * Lua functions only Vortex Engine has (see section 12 of scripts.txt): cameras of the script's own, shaders on whole cameras,
 * the game's window, notes added during the song, extra characters added or taken out during the song, and the clipboard.
 * HScript reaches all of this directly (FlxG.cameras, FlxG.stage.window, game.spawnNote...).
 */
class VortexFunctions
{
	public static function implement(funk:FunkinLua)
	{
		var lua:State = funk.lua;

		// ------------------------------------------------------------------------------------------
		// Hitboxes in the shape of the sprites (see backend.DynamicHitbox)
		// ------------------------------------------------------------------------------------------

		// The sprite is only touched by the mouse (or a finger) where it's seen, not on the clear corners of its rectangle:
		// useDynamicHitbox("button", true) - alphaTolerance (1 to 255) is how seen a pixel has to be to count
		Lua_helper.add_callback(lua, "useDynamicHitbox", function(obj:String, ?enabled:Bool = true, ?alphaTolerance:Int = 1) {
			var sprite:FlxSprite = Std.downcast(luaObject(obj), FlxSprite);
			if(sprite == null)
			{
				FunkinLua.luaTrace('useDynamicHitbox: Couldn\'t find object: $obj', false, false, FlxColor.RED);
				return false;
			}
			backend.DynamicHitbox.useDynamicHitbox(sprite, enabled != false, alphaTolerance);
			return true;
		});

		// If the mouse is over the object, on the camera it's drawn on (or the one given): with useDynamicHitbox, only where it's seen
		Lua_helper.add_callback(lua, "mouseOverlaps", function(obj:String, ?camera:String = null) {
			var object:FlxBasic = Std.downcast(luaObject(obj), FlxBasic);
			if(object == null) return false;
			var cam:FlxCamera = null;
			if(camera != null && camera.length > 0) cam = LuaUtils.cameraFromString(camera);
			else
			{
				var flxObject:FlxObject = Std.downcast(object, FlxObject);
				if(flxObject != null) cam = flxObject.camera;
			}
			return FlxG.mouse.overlaps(object, cam);
		});

		// ------------------------------------------------------------------------------------------
		// Stage
		// ------------------------------------------------------------------------------------------

		// Another stage in the middle of the song, like the "Change Stage" event: changeStage("school", "snap")
		Lua_helper.add_callback(lua, "changeStage", function(name:String, ?flags:String = '') {
			return (PlayState.instance != null) ? PlayState.instance.changeStage(name, flags) : false;
		});

		// ------------------------------------------------------------------------------------------
		// Cameras
		// ------------------------------------------------------------------------------------------

		// A new camera, right over another one ("game", "hud", "other" or one of the script's): sprites go on it with
		// setObjectCamera(sprite, tag), and it's moved, zoomed and tweened by its tag like the song's
		Lua_helper.add_callback(lua, "makeLuaCamera", function(tag:String, ?above:String = 'hud') {
			var variables = MusicBeatState.getVariables();
			tag = LuaUtils.formatVariable(tag);
			if(variables.exists(tag))
			{
				FunkinLua.luaTrace('makeLuaCamera: "$tag" is already used', false, false, FlxColor.RED);
				return false;
			}

			var camera:FlxCamera = new FlxCamera();
			camera.bgColor.alpha = 0;
			var under:FlxCamera = LuaUtils.cameraFromString(above != null ? above : 'hud');
			insertCameraAfter(camera, under);
			variables.set(tag, camera);
			return true;
		});

		Lua_helper.add_callback(lua, "removeLuaCamera", function(tag:String) {
			var variables = MusicBeatState.getVariables();
			var camera:FlxCamera = Std.downcast(variables.get(tag), FlxCamera);
			if(camera == null || isSongCamera(camera)) return false;

			variables.remove(tag);
			if(FlxG.cameras.list.contains(camera)) FlxG.cameras.remove(camera, true);
			else camera.destroy();
			return true;
		});

		Lua_helper.add_callback(lua, "luaCameraExists", function(tag:String) {
			return Std.isOfType(MusicBeatState.getVariables().get(tag), FlxCamera);
		});

		// Moves one of the script's cameras right over another ("game", "hud", "other" or one of the script's)
		Lua_helper.add_callback(lua, "setLuaCameraOrder", function(tag:String, above:String) {
			var camera:FlxCamera = Std.downcast(MusicBeatState.getVariables().get(tag), FlxCamera);
			var under:FlxCamera = LuaUtils.cameraFromString(above);
			if(camera == null || isSongCamera(camera) || under == null || under == camera) return false;
			if(FlxG.cameras.list.contains(camera)) FlxG.cameras.remove(camera, false);
			insertCameraAfter(camera, under);
			return true;
		});

		// The tags of the cameras scripts made, from the one under the rest to the one on top
		Lua_helper.add_callback(lua, "getLuaCameras", function() {
			var variables = MusicBeatState.getVariables();
			var tags:Array<String> = [];
			for (camera in FlxG.cameras.list)
				for (tag => value in variables)
					if(value == camera && !isSongCamera(camera)) tags.push(tag);
			return tags;
		});

		// ------------------------------------------------------------------------------------------
		// Shaders on whole cameras (the ".frag" files of "shaders/", like setSpriteShader). Its values are set with
		// setShaderFloat(tag, ...) and the others, the tag given here
		// ------------------------------------------------------------------------------------------

		funk.addLocalCallback("addCameraShader", function(camera:String, shader:String, ?tag:String) {
			#if (!flash && sys)
			if(!ClientPrefs.data.shaders) return false;
			if(!funk.runtimeShaders.exists(shader) && !funk.initLuaShader(shader))
			{
				FunkinLua.luaTrace('addCameraShader: Shader $shader is missing!', false, false, FlxColor.RED);
				return false;
			}
			if(tag == null || tag.length < 1) tag = shader;
			tag = LuaUtils.formatVariable(tag);

			var variables = MusicBeatState.getVariables();
			var cam:FlxCamera = LuaUtils.cameraFromString(camera);
			// (a tag used again: the old shader is taken off first)
			var old:FlxRuntimeShader = Std.downcast(variables.get(tag), FlxRuntimeShader);
			if(old != null) removeShaderFromCameras(old);

			var arr:Array<String> = funk.runtimeShaders.get(shader);
			var made:FlxRuntimeShader = new shaders.ErrorHandledShader.ErrorHandledRuntimeShader(shader, arr[0], arr[1]);
			var filters:Array<BitmapFilter> = (cam.filters != null) ? cam.filters.copy() : [];
			filters.push(new ShaderFilter(made));
			cam.filters = filters;
			variables.set(tag, made);
			return true;
			#else
			FunkinLua.luaTrace("addCameraShader: Platform unsupported for Runtime Shaders!", false, false, FlxColor.RED);
			return false;
			#end
		});

		// The shader with that tag, from whatever camera has it. With no tag, every shader of the camera
		Lua_helper.add_callback(lua, "removeCameraShader", function(camera:String, ?tag:String) {
			#if (!flash && sys)
			var variables = MusicBeatState.getVariables();
			if(tag != null && tag.length > 0)
			{
				var shader:FlxRuntimeShader = Std.downcast(variables.get(tag), FlxRuntimeShader);
				if(shader == null) return false;
				removeShaderFromCameras(shader);
				variables.remove(tag);
				return true;
			}

			var cam:FlxCamera = LuaUtils.cameraFromString(camera);
			if(cam.filters == null) return false;
			var kept:Array<BitmapFilter> = [];
			for (filter in cam.filters)
			{
				var shaderFilter:ShaderFilter = Std.downcast(filter, ShaderFilter);
				if(shaderFilter != null && Std.isOfType(shaderFilter.shader, FlxRuntimeShader))
				{
					var tags:Array<String> = [for (key => value in variables) if(value == shaderFilter.shader) key];
					for (key in tags) variables.remove(key);
					continue;
				}
				kept.push(filter);
			}
			cam.filters = kept;
			return true;
			#else
			return false;
			#end
		});

		// Changes a shader value smoothly: tweenShaderFloat('wave', 'strength', 1, 0.5, 'quadOut'). onTweenCompleted(tag) at the end
		Lua_helper.add_callback(lua, "tweenShaderFloat", function(tag:String, shaderTag:String, prop:String, value:Float, duration:Float, ?ease:String = 'linear') {
			#if (!flash && MODS_ALLOWED && sys)
			var shader:FlxRuntimeShader = ShaderFunctions.getShader(shaderTag);
			if(shader == null) return null;

			var current:Null<Float> = shader.getFloat(prop);
			var from:Float = (current != null && !Math.isNaN(current)) ? current : 0;
			var variables = MusicBeatState.getVariables();
			var originalTag:String = tag;
			if(tag != null) LuaUtils.cancelTween(tag, true);
			var tween:FlxTween = FlxTween.num(from, value, duration, {ease: LuaUtils.getTweenEaseByString(ease),
				onComplete: function(twn:FlxTween) {
					if(originalTag != null)
					{
						variables.remove('tween_' + LuaUtils.formatVariable(originalTag));
						if(PlayState.instance != null) PlayState.instance.callOnLuas('onTweenCompleted', [originalTag, shaderTag]);
					}
				}
			}, function(now:Float) shader.setFloat(prop, now));
			if(tag != null) variables.set('tween_' + LuaUtils.formatVariable(tag), tween);
			return tag;
			#else
			return null;
			#end
		});

		// ------------------------------------------------------------------------------------------
		// The game's window. What a song changes is put back when the song is left (see restoreWindow())
		// ------------------------------------------------------------------------------------------

		Lua_helper.add_callback(lua, "setWindowTitle", function(title:String) {
			keepWindow(false);
			FlxG.stage.window.title = (title != null) ? title : '';
		});
		Lua_helper.add_callback(lua, "getWindowTitle", function() return FlxG.stage.window.title);
		Lua_helper.add_callback(lua, "setWindowPosition", function(x:Int, y:Int) {
			if(FlxG.stage.window.fullscreen) return false;
			keepWindow();
			FlxG.stage.window.move(x, y);
			return true;
		});
		Lua_helper.add_callback(lua, "getWindowX", function() return FlxG.stage.window.x);
		Lua_helper.add_callback(lua, "getWindowY", function() return FlxG.stage.window.y);
		Lua_helper.add_callback(lua, "setWindowSize", function(width:Int, height:Int) {
			if(FlxG.stage.window.fullscreen || width < 160 || height < 90) return false;
			keepWindow();
			FlxG.stage.window.resize(width, height);
			return true;
		});
		Lua_helper.add_callback(lua, "getWindowWidth", function() return FlxG.stage.window.width);
		Lua_helper.add_callback(lua, "getWindowHeight", function() return FlxG.stage.window.height);
		// (the monitor the window is on)
		Lua_helper.add_callback(lua, "getScreenWidth", function() {
			var display = FlxG.stage.window.display;
			return (display != null) ? Std.int(display.bounds.width) : 0;
		});
		Lua_helper.add_callback(lua, "getScreenHeight", function() {
			var display = FlxG.stage.window.display;
			return (display != null) ? Std.int(display.bounds.height) : 0;
		});
		Lua_helper.add_callback(lua, "isWindowFullscreen", function() return FlxG.stage.window.fullscreen);
		// The window as a size of the game's (1280x720): setWindowScale(2) is 2560x1440, the same shape. It keeps its middle where it was,
		// and stays inside of its monitor (smaller if it has to)
		Lua_helper.add_callback(lua, "setWindowScale", function(scale:Float, ?keepCenter:Bool = true) {
			if(FlxG.stage.window.fullscreen || scale <= 0) return false;
			keepWindow();
			var size:Array<Int> = scaledWindowSize(scale);
			resizeWindowAround(size[0], size[1], keepCenter);
			return true;
		});
		Lua_helper.add_callback(lua, "getWindowScale", function() {
			return FlxG.stage.window.width / FlxG.width;
		});
		// The window in the middle of its monitor
		Lua_helper.add_callback(lua, "centerWindow", function() {
			if(FlxG.stage.window.fullscreen) return false;
			keepWindow();
			var place:Array<Int> = centeredWindowPosition(FlxG.stage.window.width, FlxG.stage.window.height);
			FlxG.stage.window.move(place[0], place[1]);
			return true;
		});
		// Fullscreen or a window (the Window Mode option says so too; it goes back to how it was when the song is left)
		Lua_helper.add_callback(lua, "setWindowFullscreen", function(fullscreen:Bool) {
			keepWindow(false);
			FlxG.fullscreen = fullscreen;
			return true;
		});
		// The same as setWindowPosition / setWindowSize / setWindowScale, little by little: onTweenCompleted(tag) at the end,
		// cancelTween(tag) stops it
		Lua_helper.add_callback(lua, "tweenWindowPosition", function(tag:String, x:Int, y:Int, duration:Float, ?ease:String = 'linear') {
			if(FlxG.stage.window.fullscreen) return null;
			keepWindow();
			var window = FlxG.stage.window;
			var fromX:Int = window.x;
			var fromY:Int = window.y;
			return windowTween(tag, duration, ease, function(t:Float) window.move(Math.round(fromX + (x - fromX) * t), Math.round(fromY + (y - fromY) * t)));
		});
		Lua_helper.add_callback(lua, "tweenWindowSize", function(tag:String, width:Int, height:Int, duration:Float, ?ease:String = 'linear', ?keepCenter:Bool = true) {
			if(FlxG.stage.window.fullscreen || width < 160 || height < 90) return null;
			keepWindow();
			return tweenWindowTo(tag, width, height, duration, ease, keepCenter);
		});
		Lua_helper.add_callback(lua, "tweenWindowScale", function(tag:String, scale:Float, duration:Float, ?ease:String = 'linear', ?keepCenter:Bool = true) {
			if(FlxG.stage.window.fullscreen || scale <= 0) return null;
			keepWindow();
			var size:Array<Int> = scaledWindowSize(scale);
			return tweenWindowTo(tag, size[0], size[1], duration, ease, keepCenter);
		});
		// Shakes the window by up to that many pixels for some seconds, back where it was at the end
		Lua_helper.add_callback(lua, "shakeWindow", function(intensity:Float, duration:Float) {
			if(FlxG.stage.window.fullscreen || intensity <= 0 || duration <= 0) return false;
			keepWindow();
			var window = FlxG.stage.window;
			if(shakeTween != null) shakeTween.cancel();
			var homeX:Int = (shakeHome != null) ? shakeHome[0] : window.x;
			var homeY:Int = (shakeHome != null) ? shakeHome[1] : window.y;
			shakeHome = [homeX, homeY];
			shakeTween = FlxTween.num(0, 1, duration, {onComplete: function(_) {
				window.move(homeX, homeY);
				shakeHome = null;
				shakeTween = null;
			}}, function(_) window.move(homeX + Math.round(FlxG.random.float(-intensity, intensity)), homeY + Math.round(FlxG.random.float(-intensity, intensity))));
			windowTweens.push(shakeTween);
			return true;
		});

		// A message box of the system (the game waits until it's closed)
		Lua_helper.add_callback(lua, "windowAlert", function(message:String, ?title:String) {
			FlxG.stage.window.alert(message != null ? message : '', (title != null) ? title : FlxG.stage.window.title);
		});

		// ------------------------------------------------------------------------------------------
		// Notes and extra characters during the song
		// ------------------------------------------------------------------------------------------

		// spawnNote(time in ms, column, mustPress, hold length in ms, note type, who sings it): a note like the chart's
		Lua_helper.add_callback(lua, "spawnNote", function(strumTime:Float, column:Int, mustPress:Bool, ?sustainLength:Float = 0, ?noteType:String = '', ?singers:String) {
			var game:PlayState = PlayState.instance;
			if(game == null) return false;
			var note:Note = game.spawnNote(strumTime, column, mustPress, sustainLength, noteType, singers);
			if(note == null)
			{
				FunkinLua.luaTrace('spawnNote: there is no column $column (this song has ' + game.totalColumns + ' arrows per side)', false, false, FlxColor.RED);
				return false;
			}
			return true;
		});
		// How many arrows each side has (4 on most songs, 1 to 9 with extra keys)
		Lua_helper.add_callback(lua, "getKeyCount", function() return (PlayState.instance != null) ? PlayState.instance.totalColumns : 4);

		Lua_helper.add_callback(lua, "addExtraCharacter", function(tag:String, character:String, ?side:String = 'opponent', ?x:Float = 0, ?y:Float = 0, ?singsAll:Bool = false, ?behind:Bool = false) {
			var game:PlayState = PlayState.instance;
			if(game == null) return false;
			var done:Bool = game.addExtraCharacter(tag, character, side, x, y, singsAll, behind);
			if(!done) FunkinLua.luaTrace('addExtraCharacter: the tag "$tag" is already used, or there is no character "$character"', false, false, FlxColor.RED);
			return done;
		});
		Lua_helper.add_callback(lua, "removeExtraCharacter", function(tag:String) {
			return (PlayState.instance != null) ? PlayState.instance.removeExtraCharacter(tag) : false;
		});
		Lua_helper.add_callback(lua, "extraCharacterExists", function(tag:String) {
			return PlayState.instance != null && PlayState.instance.getExtraCharacter(tag) != null;
		});
		// Which notes it sings: the "opponent"'s, the "player"'s or "gf"'s (only the ones that are Girlfriend's), and if it sings all of
		// that side's or only the ones given to it
		Lua_helper.add_callback(lua, "setExtraCharacterSide", function(tag:String, side:String, ?singsAll:Null<Bool>) {
			var extra:objects.ExtraCharacter = (PlayState.instance != null) ? PlayState.instance.getExtraCharacter(tag) : null;
			if(extra == null || side == null || !objects.ExtraCharacter.SIDES.contains(side.toLowerCase())) return false;
			extra.side = side.toLowerCase();
			if(singsAll != null) extra.singsAll = singsAll;
			return true;
		});
		Lua_helper.add_callback(lua, "setExtraCharacterSingsAll", function(tag:String, singsAll:Bool) {
			var extra:objects.ExtraCharacter = (PlayState.instance != null) ? PlayState.instance.getExtraCharacter(tag) : null;
			if(extra == null) return false;
			extra.singsAll = singsAll;
			return true;
		});
		Lua_helper.add_callback(lua, "getExtraCharacters", function() {
			var tags:Array<String> = [];
			if(PlayState.instance != null) for (extra in PlayState.instance.extraCharacters) tags.push(extra.tag);
			return tags;
		});

		// ------------------------------------------------------------------------------------------
		// 3D. Lua sprites, receptors and notes are turned with their angleX / angleY / z (setProperty('box.angleY', 45));
		// whole cameras and .obj models with these
		// ------------------------------------------------------------------------------------------

		// A whole camera turned: setCamera3D('hud', 30, 0, 0) tilts the receptors and the notes back. All zero: as it was
		Lua_helper.add_callback(lua, "setCamera3D", function(camera:String, ?angleX:Float = 0, ?angleY:Float = 0, ?z:Float = 0) {
			return backend.Camera3D.set(LuaUtils.cameraFromString(camera), angleX, angleY, z);
		});
		Lua_helper.add_callback(lua, "getCamera3D", function(camera:String) {
			var values:Array<Float> = backend.Camera3D.get(LuaUtils.cameraFromString(camera));
			return {angleX: values[0], angleY: values[1], z: values[2]};
		});
		// The same, little by little: onTweenCompleted(tag, camera) at the end, cancelTween(tag) stops it
		Lua_helper.add_callback(lua, "tweenCamera3D", function(tag:String, camera:String, angleX:Float, angleY:Float, z:Float, duration:Float, ?ease:String = 'linear') {
			var cam:FlxCamera = LuaUtils.cameraFromString(camera);
			var from:Array<Float> = backend.Camera3D.get(cam);
			var variables = MusicBeatState.getVariables();
			var key:String = (tag != null) ? 'tween_' + LuaUtils.formatVariable(tag) : null;
			if(tag != null) LuaUtils.cancelTween(tag, true);
			var tween:FlxTween = FlxTween.num(0, 1, duration, {ease: LuaUtils.getTweenEaseByString(ease),
				onComplete: function(twn:FlxTween) {
					if(key == null) return;
					variables.remove(key);
					if(PlayState.instance != null) PlayState.instance.callOnLuas('onTweenCompleted', [tag, camera]);
				}
			}, function(progress:Float) {
				backend.Camera3D.set(cam, FlxMath.lerp(from[0], angleX, progress), FlxMath.lerp(from[1], angleY, progress), FlxMath.lerp(from[2], z, progress));
			});
			if(key != null) variables.set(key, tween);
			return tag;
		});
		// How strong the perspective is: the distance from the eye to the screen, in pixels (1000 if not changed; smaller is stronger)
		Lua_helper.add_callback(lua, "setPerspective", function(distance:Float) {
			if(Math.isNaN(distance) || distance < 50) return false;
			backend.Perspective3D.eyeDistance = distance;
			return true;
		});

		// A 3D model: "models/NAME.obj" of the mod, painted with an image of "images/" (optional). Put on the screen with
		// addLuaSprite(tag), changed with setProperty (x, y, z, angleX, angleY, angle, modelScale, lighting, cullBack, alpha...)
		Lua_helper.add_callback(lua, "makeLuaModel", function(tag:String, model:String, ?texture:String, ?x:Float = 0, ?y:Float = 0) {
			tag = tag.replace('.', '');
			LuaUtils.destroyObject(tag);
			var path:String = findModel(model);
			if(path == null)
			{
				FunkinLua.luaTrace('makeLuaModel: there is no model "$model" (models/$model.obj)', false, false, FlxColor.RED);
				return false;
			}
			var graphic:flixel.graphics.FlxGraphic = (texture != null && texture.length > 0) ? Paths.image(texture) : null;
			var objText:String = sys.io.File.getContent(path);
			// (the colors of its materials, from the .mtl file the .obj names, next to it)
			var mtlText:String = null;
			var mtlName:String = objects.Model3D.mtlFileOf(objText);
			if(mtlName != null)
			{
				var mtlPath:String = haxe.io.Path.join([haxe.io.Path.directory(path), mtlName]);
				if(sys.FileSystem.exists(mtlPath)) mtlText = sys.io.File.getContent(mtlPath);
			}
			var made:objects.Model3D = new objects.Model3D(x, y, objText, graphic, mtlText);
			if(!made.loaded)
			{
				FunkinLua.luaTrace('makeLuaModel: "$model" has no triangles that could be read', false, false, FlxColor.RED);
				made.destroy();
				return false;
			}
			MusicBeatState.getVariables().set(tag, made);
			return true;
		});

		// The color of one of a model's materials (the parts its .obj names with "usemtl": a tree's trunk and leaves)
		Lua_helper.add_callback(lua, "setModelMaterialColor", function(tag:String, material:String, color:String) {
			var made:objects.Model3D = Std.downcast(MusicBeatState.getVariables().get(tag), objects.Model3D);
			if(made == null)
			{
				FunkinLua.luaTrace('setModelMaterialColor: there is no model "$tag"', false, false, FlxColor.RED);
				return false;
			}
			if(!made.setMaterialColor(material, CoolUtil.colorFromString(color)))
			{
				FunkinLua.luaTrace('setModelMaterialColor: "$tag" has no material "$material" (it has: ' + made.materials.join(', ') + ')', false, false, FlxColor.RED);
				return false;
			}
			return true;
		});
		Lua_helper.add_callback(lua, "getModelMaterials", function(tag:String) {
			var made:objects.Model3D = Std.downcast(MusicBeatState.getVariables().get(tag), objects.Model3D);
			return (made != null) ? made.materials.copy() : [];
		});

		// ------------------------------------------------------------------------------------------
		// Clipboard
		// ------------------------------------------------------------------------------------------

		Lua_helper.add_callback(lua, "setClipboard", function(text:String) lime.system.Clipboard.text = (text != null) ? text : '');
		Lua_helper.add_callback(lua, "getClipboard", function() {
			var text:String = lime.system.Clipboard.text;
			return (text != null) ? text : '';
		});
	}

	// ------------------------------------------------------------------------------------------

	static function isSongCamera(camera:FlxCamera):Bool
	{
		var game:PlayState = PlayState.instance;
		if(game == null) return false;
		return camera == game.camGame || camera == game.camHUD || camera == game.camOther || camera == game.camOverlay;
	}

	// (flixel has no way to put a camera between others: the ones from there on are taken out and put back after it)
	static function insertCameraAfter(camera:FlxCamera, under:FlxCamera):Void
	{
		var index:Int = (under != null) ? FlxG.cameras.list.indexOf(under) : -1;
		if(index < 0)
		{
			FlxG.cameras.add(camera, false);
			return;
		}
		var after:Array<FlxCamera> = FlxG.cameras.list.slice(index + 1);
		@:privateAccess var drawTargets:Array<Bool> = [for (other in after) FlxG.cameras.defaults.contains(other)];
		for (other in after) FlxG.cameras.remove(other, false);
		FlxG.cameras.add(camera, false);
		for (i => other in after) FlxG.cameras.add(other, drawTargets[i]);
	}

	#if (!flash && sys)
	static function removeShaderFromCameras(shader:FlxRuntimeShader):Void
	{
		for (camera in FlxG.cameras.list)
		{
			if(camera == null || camera.filters == null) continue;
			var kept:Array<BitmapFilter> = [for (filter in camera.filters) if(!(Std.isOfType(filter, ShaderFilter) && cast(filter, ShaderFilter).shader == shader)) filter];
			if(kept.length != camera.filters.length) camera.filters = kept;
		}
	}
	#end

	// "models/NAME.obj" (or NAME with its own ".obj" or folder) in the mods, then the game's own
	static function findModel(name:String):String
	{
		if(name == null || name.length < 1) return null;
		var file:String = name.endsWith('.obj') ? name : name + '.obj';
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
		return null;
	}

	// What the window was before a script changed it, put back when the song is left
	static var windowBefore:{title:String, x:Int, y:Int, width:Int, height:Int, ?fullscreen:Null<Bool>} = null;

	// (if it was moved or resized too: its title alone doesn't put back a size the player changed since)
	static var windowPlaced:Bool = false;

	static function keepWindow(placed:Bool = true):Void
	{
		if(placed && !windowPlaced)
		{
			windowPlaced = true;
			if(windowBefore != null)
			{
				var window = FlxG.stage.window;
				windowBefore.x = window.x;
				windowBefore.y = window.y;
				windowBefore.width = window.width;
				windowBefore.height = window.height;
			}
		}
		if(windowBefore != null) return;
		var window = FlxG.stage.window;
		windowBefore = {title: window.title, x: window.x, y: window.y, width: window.width, height: window.height, fullscreen: window.fullscreen};
	}

	// The window's tweens and shakes, stopped when the song is left
	static var windowTweens:Array<FlxTween> = [];
	static var shakeTween:FlxTween = null;
	static var shakeHome:Array<Int> = null;

	// The size of the game's times a scale, in the monitor (the same shape, smaller if it doesn't fit)
	static function scaledWindowSize(scale:Float):Array<Int>
	{
		var width:Float = FlxG.width * scale;
		var height:Float = FlxG.height * scale;
		var display = FlxG.stage.window.display;
		if(display != null && display.bounds.width > 0 && display.bounds.height > 0)
		{
			var fit:Float = Math.min(1, Math.min(display.bounds.width / width, display.bounds.height / height));
			width *= fit;
			height *= fit;
		}
		return [Std.int(Math.max(160, Math.round(width))), Std.int(Math.max(90, Math.round(height)))];
	}

	static function centeredWindowPosition(width:Int, height:Int):Array<Int>
	{
		var display = FlxG.stage.window.display;
		if(display == null) return [FlxG.stage.window.x, FlxG.stage.window.y];
		return [Std.int(display.bounds.x + (display.bounds.width - width) / 2), Std.int(display.bounds.y + (display.bounds.height - height) / 2)];
	}

	// Resizes the window, with its middle staying where it was (or its corner)
	static function resizeWindowAround(width:Int, height:Int, keepCenter:Bool):Void
	{
		var window = FlxG.stage.window;
		var middleX:Float = window.x + window.width / 2;
		var middleY:Float = window.y + window.height / 2;
		window.resize(width, height);
		if(keepCenter) window.move(Math.round(middleX - width / 2), Math.round(middleY - height / 2));
	}

	static function tweenWindowTo(tag:String, width:Int, height:Int, duration:Float, ease:String, keepCenter:Bool):String
	{
		var window = FlxG.stage.window;
		var fromWidth:Int = window.width;
		var fromHeight:Int = window.height;
		return windowTween(tag, duration, ease, function(t:Float)
			resizeWindowAround(Math.round(fromWidth + (width - fromWidth) * t), Math.round(fromHeight + (height - fromHeight) * t), keepCenter));
	}

	// A tween of the window like the other Lua tweens: a tag scripts can cancel, onTweenCompleted(tag) when it's over
	static function windowTween(tag:String, duration:Float, ease:String, step:Float->Void):String
	{
		var variables = MusicBeatState.getVariables();
		var originalTag:String = tag;
		if(tag != null) LuaUtils.cancelTween(tag, true);
		if(duration <= 0)
		{
			step(1);
			if(originalTag != null && PlayState.instance != null) PlayState.instance.callOnLuas('onTweenCompleted', [originalTag]);
			return tag;
		}
		var tween:FlxTween = null;
		tween = FlxTween.num(0, 1, duration, {ease: LuaUtils.getTweenEaseByString(ease),
			onComplete: function(_) {
				windowTweens.remove(tween);
				if(originalTag != null)
				{
					variables.remove('tween_' + LuaUtils.formatVariable(originalTag));
					if(PlayState.instance != null) PlayState.instance.callOnLuas('onTweenCompleted', [originalTag]);
				}
			}
		}, step);
		windowTweens.push(tween);
		if(tag != null) variables.set('tween_' + LuaUtils.formatVariable(tag), tween);
		return tag;
	}

	// An object of the scripts by its name, or a field of one ("group.members.0"), the way getPixelColor() finds it
	static function luaObject(name:String):Dynamic
	{
		if(name == null || name.length < 1) return null;
		var split:Array<String> = name.split('.');
		if(split.length > 1) return LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);
		return LuaUtils.getObjectDirectly(name);
	}

	public static function restoreWindow():Void
	{
		for (tween in windowTweens) if(tween != null) tween.cancel();
		windowTweens = [];
		shakeTween = null;
		shakeHome = null;
		if(windowBefore == null) return;
		var window = FlxG.stage.window;
		window.title = windowBefore.title;
		if(windowBefore.fullscreen != null && window.fullscreen != windowBefore.fullscreen) FlxG.fullscreen = windowBefore.fullscreen;
		if(!window.fullscreen && windowPlaced)
		{
			var place = windowBefore;
			var resized:Bool = !backend.WindowKeeper.playerResized; //(the player can have changed it after the script)
			backend.WindowKeeper.free(function() {
				if(resized && (window.width != place.width || window.height != place.height)) window.resize(place.width, place.height);
				if(window.x != place.x || window.y != place.y) window.move(place.x, place.y);
			});
		}
		windowBefore = null;
		windowPlaced = false;
	}
}
