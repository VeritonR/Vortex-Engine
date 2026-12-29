package render3d;

import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.util.FlxColor;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;
import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;
import render3d.GL3D;
import render3d.Mesh3D;
import render3d.Node3D;
import render3d.Math3D;

/**
 * A 3D scene, seen through its camera, drawn by the graphics card on a texture of its own with real depth: a sprite of the game
 * like any other, so it goes on any camera (the stage's, the HUD's) and in any order with the 2D sprites. What it shows is put in
 * it with `add()`: models, shapes, lights, 2D sprites standing in 3D.
 *
 * Its background is see-through by default (the 2D stage shows behind the models); `skyEnabled` fills it with a sky.
 */
class Scene3D extends FlxSprite
{
	/** Everything in the scene goes under it. */
	public var root(default, null):Node3D;
	/** The eye it's seen from (`camera3D.x`, `camera3D.fov`, `camera3D.lookAtPoint()`...). */
	public var camera3D(default, null):Camera3D;

	/** How big it is on the screen, in the game's pixels. */
	public var viewWidth(default, null):Int;
	public var viewHeight(default, null):Int;
	/** How many pixels it's drawn with for each of the screen's (2 is sharper and slower, 0.5 blurrier and faster). */
	public var resolution(default, set):Float = 1;

	/**
	 * Covers the whole of its camera, whatever its zoom (and the sides of a wider screen with the Widescreen option): a view of the
	 * world, not a sprite on it. Scenes made without a size do.
	 */
	public var fitCamera:Bool = false;

	public var backgroundColor:FlxColor = FlxColor.TRANSPARENT;
	public var skyEnabled:Bool = false;
	public var skyTop:FlxColor = 0xFF4A7FD0;
	public var skyHorizon:FlxColor = 0xFFBFD8F0;
	public var skyBottom:FlxColor = 0xFF5A5A60;
	/** A 360 picture of the sky (equirectangular) instead of the colors, and how far it's turned (0 to 1). */
	public var skyImage(default, null):GLTexture = null;
	public var skyTurn:Float = 0;

	/** The light that comes from everywhere: from above (`ambientTop`) and from below. */
	public var ambientTop:FlxColor = 0xFFB4BED2;
	public var ambientBottom:FlxColor = 0xFF5A5046;
	public var ambientIntensity:Float = 0.35;

	public var fogEnabled:Bool = false;
	public var fogColor:FlxColor = 0xFFB0B8C0;
	public var fogNear:Float = 10;
	public var fogFar:Float = 60;
	/** How strong the fog gets at its farthest (0 to 1). */
	public var fogAmount:Float = 1;

	/** How bright everything that's lit is. */
	public var exposure:Float = 1;

	/** The size of the shadow map (bigger: sharper shadows). */
	public var shadowSize(default, set):Int = 2048;
	/** How dark shadows are (0 to 1). */
	public var shadowDarkness:Float = 0.75;
	public var shadowBias:Float = 0.0015;

	/**
	 * Lighter drawing for phones and weak computers: simpler lighting, one sample per pixel of shadow, a smaller shadow map and
	 * fewer pixels. On by default with the Low Quality option, and on phones.
	 */
	public var lowQuality(default, set):Bool = false;

	function set_lowQuality(value:Bool):Bool
	{
		lowQuality = value;
		if(value)
		{
			if(shadowSize > 1024) shadowSize = 1024;
			if(resolution > 0.75) resolution = 0.75;
		}
		return value;
	}

	/** What was drawn last frame. */
	public var drawCalls(default, null):Int = 0;
	public var triangles(default, null):Int = 0;

	var target:RectangleTexture = null;
	var targetBitmap:BitmapData = null;
	var targetGraphic:FlxGraphic = null;
	var targetWidth:Int = 0;
	var targetHeight:Int = 0;
	var shadowTarget:RectangleTexture = null;
	var shadowTargetSize:Int = 0;
	var lastFrame:Int = -1;

	static var frameCount:Int = 0;
	static var counting:Bool = false;

	public function new(x:Float = 0, y:Float = 0, ?width:Int, ?height:Int)
	{
		super(x, y);
		if(!counting)
		{
			counting = true;
			FlxG.signals.preDraw.add(function() frameCount++);
		}
		viewWidth = (width != null && width > 0) ? width : FlxG.width;
		viewHeight = (height != null && height > 0) ? height : FlxG.height;
		root = new Node3D('root');
		camera3D = new Camera3D();
		root.add(camera3D);
		makeGraphic(1, 1, FlxColor.TRANSPARENT);
		antialiasing = ClientPrefs.data.antialiasing;
		#if mobile
		lowQuality = true;
		#else
		lowQuality = ClientPrefs.data.lowQuality;
		#end
	}

	/** Puts something in the scene. */
	public function add(node:Node3D):Node3D return root.add(node);
	public function remove(node:Node3D):Node3D return root.remove(node);
	/** The first node of the scene with that name (a model, one of its bones, a light...). */
	public function find(name:String):Node3D return root.find(name);

	/**
	 * Its size on the screen.
	 */
	public function setViewSize(width:Int, height:Int):Void
	{
		viewWidth = Std.int(Math.max(1, width));
		viewHeight = Std.int(Math.max(1, height));
	}

	function set_resolution(value:Float):Float
	{
		return resolution = Math.max(0.1, Math.min(4, value));
	}

	function set_shadowSize(value:Int):Int
	{
		return shadowSize = Std.int(Math.max(256, Math.min(GL3D.maxTextureSize(), value)));
	}

	/**
	 * A 360 picture for the sky (null to go back to the colors). It's turned on with it.
	 */
	public function setSkyImage(image:lime.graphics.Image):Void
	{
		if(skyImage != null) GL3D.deleteTexture(skyImage);
		skyImage = (image != null) ? GL3D.textureFromImage(image, GL3D.gl.REPEAT, GL3D.gl.CLAMP_TO_EDGE) : null;
		if(skyImage != null) skyEnabled = true;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		root.update(elapsed);
	}

	override public function draw():Void
	{
		if(fitCamera) fitToCamera();
		if(lastFrame != frameCount && GL3D.available())
		{
			lastFrame = frameCount;
			try
			{
				render();
			}
			catch(e:Dynamic)
			{
				trace('[3D] The scene could not be drawn: $e');
			}
		}
		super.draw();
	}

	function fitToCamera():Void
	{
		var camera:flixel.FlxCamera = (cameras != null && cameras.length > 0) ? cameras[0] : FlxG.camera;
		if(camera == null || camera.zoom <= 0) return;
		// (the Widescreen option: the stage's camera is as big as the window, the others aren't but show it all, see backend.ScreenCover)
		var past:Float = backend.GameScaleMode.isWide(camera) ? 0 : 2;
		setViewSize(Std.int(camera.width + backend.GameScaleMode.songPad() * past), Std.int(camera.height + backend.GameScaleMode.songPad(true) * past));
		if(!makeTarget()) return;
		scale.set(viewWidth / targetWidth / camera.zoom, viewHeight / targetHeight / camera.zoom);
		updateHitbox();
		scrollFactor.set(0, 0);
		x = camera.width / 2 - backend.GameScaleMode.shownOffset(camera, false) - width / 2;
		y = camera.height / 2 - backend.GameScaleMode.shownOffset(camera, true) - height / 2;
	}

	// ------------------------------------------------------------------------------------------
	// The texture it's drawn on
	// ------------------------------------------------------------------------------------------

	function makeTarget():Bool
	{
		var width:Int = Std.int(Math.max(1, Math.round(viewWidth * resolution)));
		var height:Int = Std.int(Math.max(1, Math.round(viewHeight * resolution)));
		var limit:Int = GL3D.maxTextureSize();
		width = Std.int(Math.min(width, limit));
		height = Std.int(Math.min(height, limit));
		if(target != null && width == targetWidth && height == targetHeight) return true;

		disposeTarget();
		var context = FlxG.stage.context3D;
		target = context.createRectangleTexture(width, height, BGRA, true);
		if(target == null) return false;
		targetWidth = width;
		targetHeight = height;
		targetBitmap = backend.GpuBitmap.wrap(target);
		targetGraphic = FlxGraphic.fromBitmapData(targetBitmap, false, null, false);
		targetGraphic.persist = true;
		targetGraphic.destroyOnNoUse = false;
		loadGraphic(targetGraphic);
		scale.set(viewWidth / width, viewHeight / height);
		updateHitbox();
		return true;
	}

	function disposeTarget():Void
	{
		if(targetGraphic != null)
		{
			targetGraphic.persist = false;
			targetGraphic.destroy();
			targetGraphic = null;
		}
		if(target != null) target.dispose();
		if(targetBitmap != null) targetBitmap.dispose();
		targetBitmap = null;
		target = null;
	}

	// ------------------------------------------------------------------------------------------
	// Drawing
	// ------------------------------------------------------------------------------------------

	// What's drawn this frame
	var opaque:Array<DrawItem> = [];
	var transparent:Array<DrawItem> = [];
	var lights:Array<Light3D> = [];
	var shadowLight:Light3D = null;
	var shadowMatrix:Float32Array = Mat4.create();
	var frustum:Array<Float> = [for (i in 0...24) 0];
	var items:Array<DrawItem> = [];
	var itemCount:Int = 0;

	@:access(openfl.display3D.textures.TextureBase)
	function render():Void
	{
		if(!makeTarget()) return;

		// the sprites drawn on textures of their own (texture atlases), drawn first: OpenFL does it, before the scene takes over
		root.updateWorld();
		captureSprites(root);

		GL3D.begin();
		var gl = GL3D.gl;
		drawCalls = 0;
		triangles = 0;

		camera3D.updateMatrices(viewWidth / viewHeight, true);
		frustumPlanes(camera3D.viewProjection);

		// what there is to draw, and the lights
		opaque.resize(0);
		transparent.resize(0);
		lights.resize(0);
		shadowLight = null;
		itemCount = 0;
		ambientRed = ambientGreen = ambientBlue = 0;
		collect(root);
		if(lights.length > Shaders3D.MAX_LIGHTS) lights.resize(Shaders3D.MAX_LIGHTS);
		if(shadowLight != null && lights.indexOf(shadowLight) < 0) shadowLight = null;

		// (sorted: the opaque ones near to far, the see-through ones far to near)
		measure(opaque);
		measure(transparent);
		opaque.sort(nearFirst);
		transparent.sort(farFirst);

		// the shadow map, from the light
		if(shadowLight != null) renderShadows(gl);

		// the scene
		gl.bindFramebuffer(gl.FRAMEBUFFER, target.__getGLFramebuffer(true, 0, 0));
		gl.viewport(0, 0, targetWidth, targetHeight);
		var bg:FlxColor = backgroundColor;
		gl.clearColor(bg.redFloat * bg.alphaFloat, bg.greenFloat * bg.alphaFloat, bg.blueFloat * bg.alphaFloat, bg.alphaFloat);
		gl.clearDepth(1);
		gl.depthMask(true);
		gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

		if(skyEnabled) renderSky(gl);

		gl.enable(gl.DEPTH_TEST);
		gl.depthFunc(gl.LEQUAL);
		gl.enable(gl.BLEND);
		gl.blendFuncSeparate(gl.ONE, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
		gl.blendEquation(gl.FUNC_ADD);
		// (drawn upside down, the way OpenFL keeps its textures: the triangles' facing turns too)
		gl.frontFace(gl.CW);

		programFrame++;
		lightUniforms();
		for (item in opaque) drawItem(gl, item, lightData);
		for (item in transparent) drawItem(gl, item, lightData);

		GL3D.end();
	}

	var ambientRed:Float = 0;
	var ambientGreen:Float = 0;
	var ambientBlue:Float = 0;

	function measure(list:Array<DrawItem>):Void
	{
		var cx:Float = camera3D.worldX, cy:Float = camera3D.worldY, cz:Float = camera3D.worldZ;
		for (item in list)
		{
			var dx:Float = item.centerX - cx, dy:Float = item.centerY - cy, dz:Float = item.centerZ - cz;
			item.distance = dx * dx + dy * dy + dz * dz;
		}
	}

	static function nearFirst(a:DrawItem, b:DrawItem):Int return (a.distance < b.distance) ? -1 : ((a.distance > b.distance) ? 1 : 0);
	static function farFirst(a:DrawItem, b:DrawItem):Int return (a.distance > b.distance) ? -1 : ((a.distance < b.distance) ? 1 : 0);

	function captureSprites(node:Node3D):Void
	{
		if(!node.worldVisible) return;
		var sprite:Sprite3D = Std.downcast(node, Sprite3D);
		if(sprite != null && sprite.needsSnapshot()) sprite.capture();
		for (child in node.children) captureSprites(child);
	}

	// Goes through the scene for what to draw
	function collect(node:Node3D):Void
	{
		if(!node.worldVisible) return;
		var light:Light3D = Std.downcast(node, Light3D);
		if(light != null)
		{
			if(light.type == 'ambient')
			{
				ambientRed += Math.pow(light.color.redFloat, 2.2) * light.intensity;
				ambientGreen += Math.pow(light.color.greenFloat, 2.2) * light.intensity;
				ambientBlue += Math.pow(light.color.blueFloat, 2.2) * light.intensity;
			}
			else
			{
				lights.push(light);
				if(shadowLight == null && light.shadows && light.type != 'point') shadowLight = light;
			}
		}

		var sprite:Sprite3D = Std.downcast(node, Sprite3D);
		if(sprite != null)
		{
			if(sprite.prepare(camera3D))
			{
				var item:DrawItem = nextItem();
				item.node = node;
				item.primitive = Sprite3D.quad();
				item.material = sprite.material;
				item.matrix = sprite.quadMatrix;
				item.alpha = node.worldAlpha;
				item.centerX = sprite.quadMatrix[12];
				item.centerY = sprite.quadMatrix[13];
				item.centerZ = sprite.quadMatrix[14];
				item.skinned = false;
				transparent.push(item);
			}
		}
		else if(node.mesh != null)
		{
			var skinned:Bool = node.skin != null;
			if(skinned) node.skin.update(node);
			for (primitive in node.mesh.primitives)
			{
				if(primitive.morphPositions != null) primitive.applyMorph(node.morphWeights);
				var gpuSkin:Bool = skinned && primitive.positions == null;
				if(skinned && !gpuSkin) primitive.skinOnCPU(node.skin.jointMatrices);

				var m:Float32Array = node.worldMatrix;
				var wx:Float = Mat4.transformX(m, primitive.centerX, primitive.centerY, primitive.centerZ);
				var wy:Float = Mat4.transformY(m, primitive.centerX, primitive.centerY, primitive.centerZ);
				var wz:Float = Mat4.transformZ(m, primitive.centerX, primitive.centerY, primitive.centerZ);
				// (bent by bones, it can be anywhere around its skeleton: not skipped)
				if(!skinned && !sphereVisible(wx, wy, wz, primitive.radius * Mat4.maxScale(m))) continue;

				var material:Material3D = primitive.material;
				var item:DrawItem = nextItem();
				item.node = node;
				item.primitive = primitive;
				item.material = material;
				item.matrix = m;
				item.alpha = node.worldAlpha;
				item.centerX = wx;
				item.centerY = wy;
				item.centerZ = wz;
				item.skinned = gpuSkin;
				if(material.alphaMode == 'BLEND' || node.worldAlpha < 1 || material.alpha < 1 && material.alphaMode != 'MASK') transparent.push(item);
				else opaque.push(item);
			}
		}
		for (child in node.children) collect(child);
	}

	function nextItem():DrawItem
	{
		if(itemCount >= items.length) items.push(new DrawItem());
		return items[itemCount++];
	}

	// The six planes of what the camera sees (from its view-projection matrix), each as a, b, c, d
	function frustumPlanes(m:Float32Array):Void
	{
		for (i in 0...6)
		{
			// (left, right, bottom, top, near, far: the 4th row plus or minus one of the others)
			var row:Int = i >> 1;
			var sign:Float = (i & 1 == 0) ? 1 : -1;
			var a:Float = m[3] + sign * m[row];
			var b:Float = m[7] + sign * m[4 + row];
			var c:Float = m[11] + sign * m[8 + row];
			var d:Float = m[15] + sign * m[12 + row];
			var len:Float = Math.sqrt(a * a + b * b + c * c);
			if(len == 0) len = 1;
			frustum[i * 4] = a / len;
			frustum[i * 4 + 1] = b / len;
			frustum[i * 4 + 2] = c / len;
			frustum[i * 4 + 3] = d / len;
		}
	}

	function sphereVisible(x:Float, y:Float, z:Float, radius:Float):Bool
	{
		for (i in 0...6)
			if(frustum[i * 4] * x + frustum[i * 4 + 1] * y + frustum[i * 4 + 2] * z + frustum[i * 4 + 3] < -radius) return false;
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// Shadows
	// ------------------------------------------------------------------------------------------

	static var lightView:Float32Array = Mat4.create();
	static var lightProjection:Float32Array = Mat4.create();

	@:access(openfl.display3D.textures.TextureBase)
	function renderShadows(gl:lime.graphics.WebGLRenderContext):Void
	{
		if(shadowTarget == null || shadowTargetSize != shadowSize)
		{
			if(shadowTarget != null) shadowTarget.dispose();
			shadowTarget = FlxG.stage.context3D.createRectangleTexture(shadowSize, shadowSize, BGRA, true);
			shadowTargetSize = shadowSize;
			// (sampled as it is: blending its packed depths would make other depths of them)
			GL3D.prepareOpenFLTexture(shadowTarget, false);
		}
		var light:Light3D = shadowLight;
		var dir:Array<Float> = light.worldDirection(lightDirection);
		if(light.type == 'spot')
		{
			var lx:Float = light.worldX, ly:Float = light.worldY, lz:Float = light.worldZ;
			Mat4.lookAt(lightView, lx, ly, lz, lx + dir[0], ly + dir[1], lz + dir[2], Math.abs(dir[1]) > 0.99 ? 1 : 0, Math.abs(dir[1]) > 0.99 ? 0 : 1, 0);
			Mat4.perspective(lightProjection, Math.min(170, light.outerAngle * 2 + 5), 1, 0.05, (light.range > 0) ? light.range : 100);
		}
		else
		{
			// (around where the camera looks: a square `shadowArea` wide, seen from the light's way)
			var forward:Array<Float> = [-camera3D.worldMatrix[8], -camera3D.worldMatrix[9], -camera3D.worldMatrix[10]];
			var area:Float = light.shadowArea;
			var fx:Float = camera3D.worldX + forward[0] * area * 0.4;
			var fy:Float = camera3D.worldY + forward[1] * area * 0.4;
			var fz:Float = camera3D.worldZ + forward[2] * area * 0.4;
			// (moved in steps of a shadow map pixel: the shadows' edges don't crawl when the camera moves)
			var texel:Float = area / shadowSize;
			fx = Math.floor(fx / texel) * texel;
			fy = Math.floor(fy / texel) * texel;
			fz = Math.floor(fz / texel) * texel;
			var back:Float = area * 2;
			Mat4.lookAt(lightView, fx - dir[0] * back, fy - dir[1] * back, fz - dir[2] * back, fx, fy, fz,
				Math.abs(dir[1]) > 0.99 ? 1 : 0, Math.abs(dir[1]) > 0.99 ? 0 : 1, 0);
			Mat4.orthographic(lightProjection, -area / 2, area / 2, -area / 2, area / 2, 0.05, back * 2);
		}
		Mat4.multiply(lightProjection, lightView, shadowMatrix);

		gl.bindFramebuffer(gl.FRAMEBUFFER, shadowTarget.__getGLFramebuffer(true, 0, 0));
		gl.viewport(0, 0, shadowSize, shadowSize);
		gl.clearColor(1, 1, 1, 1);
		gl.clearDepth(1);
		gl.depthMask(true);
		gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
		gl.enable(gl.DEPTH_TEST);
		gl.depthFunc(gl.LEQUAL);
		gl.disable(gl.BLEND);
		gl.disable(gl.CULL_FACE);
		gl.frontFace(gl.CCW);

		for (item in opaque) drawShadowCaster(gl, item);
		for (item in transparent) drawShadowCaster(gl, item);
	}

	static var lightDirection:Array<Float> = [0, 0, 0];

	function drawShadowCaster(gl:lime.graphics.WebGLRenderContext, item:DrawItem):Void
	{
				var isSprite:Bool = Std.isOfType(item.node, Sprite3D);
				if(!item.node.castShadows || item.material.alphaMode == 'BLEND' && !isSprite) return;
				var mask:Bool = item.material.alphaMode == 'MASK' || isSprite;
				var program:Program3D = depthProgram((item.skinned ? 1 : 0) | (mask ? 2 : 0));
				if(!program.ok) return;
				gl.useProgram(program.program);
				gl.uniformMatrix4fv(program.uniform('uViewProjection'), false, shadowMatrix);
				gl.uniformMatrix4fv(program.uniform('uModel'), false, item.matrix);
				var material:Material3D = item.material;
				gl.uniform4f(program.uniform('uUVTransform'), material.uvOffsetX, material.uvOffsetY, material.uvScaleX, material.uvScaleY);
				if(mask)
				{
					gl.activeTexture(gl.TEXTURE0);
					gl.bindTexture(gl.TEXTURE_2D, (material.baseTexture != null) ? material.baseTexture : GL3D.white());
					gl.uniform1i(program.uniform('uBaseTexture'), 0);
					gl.uniform4f(program.uniform('uBaseColor'), 1, 1, 1, material.alpha);
					gl.uniform1f(program.uniform('uAlphaCutoff'), isSprite ? 0.5 : material.alphaCutoff);
				}
				if(item.skinned) gl.uniformMatrix4fv(program.uniform('uJoints[0]'), false, item.node.skin.jointMatrices);
				bindAttributes(gl, item.primitive, item.skinned);
				drawElements(gl, item.primitive);
	}

	// ------------------------------------------------------------------------------------------
	// The sky
	// ------------------------------------------------------------------------------------------

	static var skyTriangle:lime.graphics.opengl.GLBuffer = null;
	static var skyProgram:Program3D = null;
	static var inverseViewProjection:Float32Array = Mat4.create();

	function renderSky(gl:lime.graphics.WebGLRenderContext):Void
	{
		if(skyProgram == null) skyProgram = GL3D.program('sky', Shaders3D.SKY_VERTEX, Shaders3D.SKY_FRAGMENT, []);
		var program:Program3D = skyProgram;
		if(!program.ok) return;
		if(skyTriangle == null)
		{
			skyTriangle = gl.createBuffer();
			gl.bindBuffer(gl.ARRAY_BUFFER, skyTriangle);
			gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 0, 3, -1, 0, -1, 3, 0]), gl.STATIC_DRAW);
		}
		gl.disable(gl.DEPTH_TEST);
		gl.depthMask(false);
		gl.disable(gl.BLEND);
		gl.disable(gl.CULL_FACE);
		gl.useProgram(program.program);
		Mat4.invert(camera3D.viewProjection, inverseViewProjection);
		gl.uniformMatrix4fv(program.uniform('uInverseViewProjection'), false, inverseViewProjection);
		gl.uniform3f(program.uniform('uCameraPosition'), camera3D.worldX, camera3D.worldY, camera3D.worldZ);
		gl.uniform3f(program.uniform('uSkyTop'), skyTop.redFloat, skyTop.greenFloat, skyTop.blueFloat);
		gl.uniform3f(program.uniform('uSkyHorizon'), skyHorizon.redFloat, skyHorizon.greenFloat, skyHorizon.blueFloat);
		gl.uniform3f(program.uniform('uSkyBottom'), skyBottom.redFloat, skyBottom.greenFloat, skyBottom.blueFloat);
		gl.uniform2f(program.uniform('uSkyPicture'), (skyImage != null) ? 1 : 0, skyTurn);
		gl.uniform1f(program.uniform('uSkyAlpha'), 1);
		gl.activeTexture(gl.TEXTURE6);
		gl.bindTexture(gl.TEXTURE_2D, (skyImage != null) ? skyImage : GL3D.white());
		gl.uniform1i(program.uniform('uSkyTexture'), 6);
		for (i in 1...GL3D.ATTRIBUTES) gl.disableVertexAttribArray(i);
		gl.bindBuffer(gl.ARRAY_BUFFER, skyTriangle);
		gl.enableVertexAttribArray(GL3D.A_POSITION);
		gl.vertexAttribPointer(GL3D.A_POSITION, 3, gl.FLOAT, false, 0, 0);
		gl.drawArrays(gl.TRIANGLES, 0, 3);
		drawCalls++;
		gl.depthMask(true);
	}

	// ------------------------------------------------------------------------------------------
	// Models
	// ------------------------------------------------------------------------------------------

	var programFrame:Int = 0;
	var programFrames:Map<Program3D, Int> = [];

	var lightData:LightData = new LightData();

	function lightUniforms():Void
	{
		var data:LightData = lightData;
		data.count = lights.length;
		for (i in 0...lights.length)
		{
			var light:Light3D = lights[i];
			var dir:Array<Float> = light.worldDirection(lightDirection);
			var type:Float = switch(light.type) { case 'point': 1; case 'spot': 2; default: 0; };
			data.position[i * 4] = light.worldX;
			data.position[i * 4 + 1] = light.worldY;
			data.position[i * 4 + 2] = light.worldZ;
			data.position[i * 4 + 3] = type;
			data.direction[i * 4] = dir[0];
			data.direction[i * 4 + 1] = dir[1];
			data.direction[i * 4 + 2] = dir[2];
			data.direction[i * 4 + 3] = light.range;
			data.color[i * 4] = Math.pow(light.color.redFloat, 2.2) * light.intensity;
			data.color[i * 4 + 1] = Math.pow(light.color.greenFloat, 2.2) * light.intensity;
			data.color[i * 4 + 2] = Math.pow(light.color.blueFloat, 2.2) * light.intensity;
			data.color[i * 4 + 3] = (light == shadowLight) ? 1 : 0;
			data.cone[i * 4] = Math.cos(light.innerAngle * Math.PI / 180);
			data.cone[i * 4 + 1] = Math.cos(light.outerAngle * Math.PI / 180);
		}
		data.ambientTop[0] = Math.pow(ambientTop.redFloat, 2.2) * ambientIntensity + ambientRed;
		data.ambientTop[1] = Math.pow(ambientTop.greenFloat, 2.2) * ambientIntensity + ambientGreen;
		data.ambientTop[2] = Math.pow(ambientTop.blueFloat, 2.2) * ambientIntensity + ambientBlue;
		data.ambientBottom[0] = Math.pow(ambientBottom.redFloat, 2.2) * ambientIntensity + ambientRed;
		data.ambientBottom[1] = Math.pow(ambientBottom.greenFloat, 2.2) * ambientIntensity + ambientGreen;
		data.ambientBottom[2] = Math.pow(ambientBottom.blueFloat, 2.2) * ambientIntensity + ambientBlue;
	}

	// ------------------------------------------------------------------------------------------
	// The shaders, by what each draw needs (kept by a number: no text made for each draw)
	// ------------------------------------------------------------------------------------------

	static inline var F_SKINNED:Int = 1;
	static inline var F_NORMAL_MAP:Int = 2;
	static inline var F_MASK:Int = 4;
	static inline var F_UNLIT:Int = 8;
	static inline var F_SHADOWS:Int = 16;
	static inline var F_PREMULTIPLIED:Int = 32;
	static inline var F_LOW:Int = 64;

	static var meshPrograms:Map<Int, Program3D> = [];
	static var depthPrograms:Map<Int, Program3D> = [];

	static function meshProgram(flags:Int):Program3D
	{
		var found:Program3D = meshPrograms.get(flags);
		if(found != null) return found;
		var defines:Array<String> = ['MAX_LIGHTS=${Shaders3D.MAX_LIGHTS}', 'MAX_JOINTS=${GL3D.maxJoints()}'];
		if(flags & F_SKINNED != 0) defines.push('SKINNED');
		if(flags & F_NORMAL_MAP != 0) defines.push('NORMAL_MAP');
		if(flags & F_MASK != 0) defines.push('ALPHA_MASK');
		if(flags & F_UNLIT != 0) defines.push('UNLIT');
		if(flags & F_SHADOWS != 0) defines.push('SHADOWS');
		if(flags & F_PREMULTIPLIED != 0) defines.push('PREMULTIPLIED_TEXTURE');
		if(flags & F_LOW != 0) defines.push('LOW_QUALITY');
		found = GL3D.program('mesh', Shaders3D.MESH_VERTEX, Shaders3D.MESH_FRAGMENT, defines);
		meshPrograms.set(flags, found);
		return found;
	}

	static function depthProgram(flags:Int):Program3D
	{
		var found:Program3D = depthPrograms.get(flags);
		if(found != null) return found;
		var defines:Array<String> = ['MAX_JOINTS=${GL3D.maxJoints()}'];
		if(flags & 1 != 0) defines.push('SKINNED');
		if(flags & 2 != 0) defines.push('ALPHA_MASK');
		found = GL3D.program('depth', Shaders3D.DEPTH_VERTEX, Shaders3D.DEPTH_FRAGMENT, defines);
		depthPrograms.set(flags, found);
		return found;
	}

	/** (the graphics context was made again: its programs are gone) */
	public static function forgetPrograms():Void
	{
		meshPrograms.clear();
		depthPrograms.clear();
		skyProgram = null;
		skyTriangle = null;
	}

	function flagsOf(material:Material3D, primitive:Primitive3D, skinned:Bool, shadows:Bool):Int
	{
		var flags:Int = 0;
		if(skinned) flags |= F_SKINNED;
		if(material.normalTexture != null && primitive.tangentBuffer != null && !material.unlit && !lowQuality) flags |= F_NORMAL_MAP;
		if(material.alphaMode == 'MASK') flags |= F_MASK;
		if(material.unlit) flags |= F_UNLIT;
		if(shadows && !material.unlit) flags |= F_SHADOWS;
		if(material.premultipliedTexture) flags |= F_PREMULTIPLIED;
		if(lowQuality) flags |= F_LOW;
		return flags;
	}

	/**
	 * Makes the shaders something will be drawn with, now instead of on the frame it first shows up (making one takes a moment,
	 * which in the middle of a song is a stutter). Called when a model is put in the scene.
	 */
	public function warmUp(node:Node3D):Void
	{
		if(!GL3D.available()) return;
		var shadows:Bool = false;
		root.forEach(function(n) {
			var light:Light3D = Std.downcast(n, Light3D);
			if(light != null && light.shadows && light.type != 'point') shadows = true;
		});
		node.forEach(function(n) {
			if(n.mesh == null) return;
			var skinned:Bool = n.skin != null;
			for (primitive in n.mesh.primitives)
			{
				var gpuSkin:Bool = skinned && primitive.positions == null;
				meshProgram(flagsOf(primitive.material, primitive, gpuSkin, shadows));
				if(shadows) depthProgram((gpuSkin ? 1 : 0) | (primitive.material.alphaMode == 'MASK' ? 2 : 0));
			}
		});
	}

	static var normalMatrix:Float32Array = Mat4.create();

	@:access(openfl.display3D.textures.TextureBase)
	function drawItem(gl:lime.graphics.WebGLRenderContext, item:DrawItem, lightData:LightData):Void
	{
		var material:Material3D = item.material;
		var primitive:Primitive3D = item.primitive;
		var isSprite:Bool = Std.isOfType(item.node, Sprite3D);

		var shadows:Bool = shadowLight != null && !material.unlit;
		var program:Program3D = meshProgram(flagsOf(material, primitive, item.skinned, shadows));
		if(!program.ok) return;
		gl.useProgram(program.program);

		// what's the same for the whole frame, once for each program
		if(programFrames.get(program) != programFrame)
		{
			programFrames.set(program, programFrame);
			gl.uniformMatrix4fv(program.uniform('uViewProjection'), false, camera3D.viewProjection);
			gl.uniform3f(program.uniform('uCameraPosition'), camera3D.worldX, camera3D.worldY, camera3D.worldZ);
			gl.uniform1i(program.uniform('uLightCount'), lightData.count);
			gl.uniform4fv(program.uniform('uLightPosition[0]'), lightData.position);
			gl.uniform4fv(program.uniform('uLightDirection[0]'), lightData.direction);
			gl.uniform4fv(program.uniform('uLightColor[0]'), lightData.color);
			gl.uniform4fv(program.uniform('uLightCone[0]'), lightData.cone);
			gl.uniform3f(program.uniform('uAmbientTop'), lightData.ambientTop[0], lightData.ambientTop[1], lightData.ambientTop[2]);
			gl.uniform3f(program.uniform('uAmbientBottom'), lightData.ambientBottom[0], lightData.ambientBottom[1], lightData.ambientBottom[2]);
			gl.uniform4f(program.uniform('uFogColor'), fogColor.redFloat, fogColor.greenFloat, fogColor.blueFloat, fogEnabled ? fogAmount : 0);
			gl.uniform2f(program.uniform('uFogRange'), fogNear, fogFar);
			gl.uniform1f(program.uniform('uExposure'), exposure);
			if(shadows)
			{
				gl.uniformMatrix4fv(program.uniform('uShadowMatrix'), false, shadowMatrix);
				gl.uniform4f(program.uniform('uShadowParams'), shadowBias, 1 / shadowSize, shadowDarkness, 0);
			}
		}

		gl.uniformMatrix4fv(program.uniform('uModel'), false, item.matrix);
		Mat4.normalMatrix(item.matrix, normalMatrix);
		gl.uniformMatrix4fv(program.uniform('uNormalMatrix'), false, normalMatrix);
		gl.uniform4f(program.uniform('uUVTransform'), material.uvOffsetX, material.uvOffsetY, material.uvScaleX, material.uvScaleY);
		gl.uniform4f(program.uniform('uBaseColor'), material.red, material.green, material.blue, material.alpha * item.alpha);
		gl.uniform4f(program.uniform('uMaterial'), material.metallic, material.roughness, material.normalScale,
			(material.occlusionTexture != null) ? material.occlusionStrength : 0);
		gl.uniform3f(program.uniform('uEmissive'), material.emissiveRed, material.emissiveGreen, material.emissiveBlue);
		gl.uniform1f(program.uniform('uAlphaCutoff'), material.alphaCutoff);
		if(item.skinned) gl.uniformMatrix4fv(program.uniform('uJoints[0]'), false, item.node.skin.jointMatrices);

		bindTexture(gl, program, 'uBaseTexture', 0, material.baseTexture, GL3D.white());
		if(!material.unlit)
		{
			bindTexture(gl, program, 'uMetalRoughTexture', 1, material.metalRoughTexture, GL3D.white());
			bindTexture(gl, program, 'uNormalTexture', 2, material.normalTexture, GL3D.flatNormal());
			bindTexture(gl, program, 'uOcclusionTexture', 3, material.occlusionTexture, GL3D.white());
			bindTexture(gl, program, 'uEmissiveTexture', 4, material.emissiveTexture, GL3D.white());
			if(shadows) bindTexture(gl, program, 'uShadowMap', 5, shadowTarget.__textureID, GL3D.white());
		}

		if(material.doubleSided || isSprite) gl.disable(gl.CULL_FACE);
		else
		{
			gl.enable(gl.CULL_FACE);
			gl.cullFace(gl.BACK);
		}
		// (see-through glass and such don't hide what's behind them; sprites do, where they're drawn)
		gl.depthMask(!(material.alphaMode == 'BLEND' && !isSprite));

		bindAttributes(gl, primitive, item.skinned);
		drawElements(gl, primitive);
	}

	static inline function bindTexture(gl:lime.graphics.WebGLRenderContext, program:Program3D, name:String, unit:Int, texture:GLTexture, fallback:GLTexture):Void
	{
		gl.activeTexture(gl.TEXTURE0 + unit);
		gl.bindTexture(gl.TEXTURE_2D, (texture != null) ? texture : fallback);
		gl.uniform1i(program.uniform(name), unit);
	}

	function bindAttributes(gl:lime.graphics.WebGLRenderContext, primitive:Primitive3D, skinned:Bool):Void
	{
		inline function attribute(index:Int, buffer:lime.graphics.opengl.GLBuffer, size:Int, x:Float, y:Float, z:Float, w:Float):Void
		{
			if(buffer != null)
			{
				gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
				gl.enableVertexAttribArray(index);
				gl.vertexAttribPointer(index, size, gl.FLOAT, false, 0, 0);
			}
			else
			{
				gl.disableVertexAttribArray(index);
				gl.vertexAttrib4f(index, x, y, z, w);
			}
		}
		attribute(GL3D.A_POSITION, primitive.positionBuffer, 3, 0, 0, 0, 1);
		attribute(GL3D.A_NORMAL, primitive.normalBuffer, 3, 0, 0, 1, 0);
		attribute(GL3D.A_UV, primitive.uvBuffer, 2, 0, 0, 0, 0);
		attribute(GL3D.A_COLOR, primitive.colorBuffer, 4, 1, 1, 1, 1);
		attribute(GL3D.A_TANGENT, primitive.tangentBuffer, 4, 1, 0, 0, 1);
		attribute(GL3D.A_JOINTS, skinned ? primitive.jointBuffer : null, 4, 0, 0, 0, 0);
		attribute(GL3D.A_WEIGHTS, skinned ? primitive.weightBuffer : null, 4, 1, 0, 0, 0);
		gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, primitive.indexBuffer);
	}

	function drawElements(gl:lime.graphics.WebGLRenderContext, primitive:Primitive3D):Void
	{
		if(primitive.indices32 && !GL3D.uint32Indices()) return;
		gl.drawElements(gl.TRIANGLES, primitive.indexCount, primitive.indices32 ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT, 0);
		drawCalls++;
		triangles += Std.int(primitive.indexCount / 3);
	}

	override public function destroy():Void
	{
		if(root != null)
		{
			root.destroy();
			root = null;
		}
		if(skyImage != null) GL3D.deleteTexture(skyImage);
		skyImage = null;
		if(shadowTarget != null) shadowTarget.dispose();
		shadowTarget = null;
		disposeTarget();
		super.destroy();
	}
}

/**
 * One thing drawn this frame.
 */
private class DrawItem
{
	public var node:Node3D;
	public var primitive:Primitive3D;
	public var material:Material3D;
	public var matrix:Float32Array;
	public var alpha:Float = 1;
	public var centerX:Float = 0;
	public var centerY:Float = 0;
	public var centerZ:Float = 0;
	public var distance:Float = 0;
	public var skinned:Bool = false;

	public function new() {}
}

/**
 * The lights of the frame, as the shader takes them.
 */
private class LightData
{
	public var count:Int = 0;
	public var position:Float32Array = new Float32Array(Shaders3D.MAX_LIGHTS * 4);
	public var direction:Float32Array = new Float32Array(Shaders3D.MAX_LIGHTS * 4);
	public var color:Float32Array = new Float32Array(Shaders3D.MAX_LIGHTS * 4);
	public var cone:Float32Array = new Float32Array(Shaders3D.MAX_LIGHTS * 4);
	public var ambientTop:Array<Float> = [0, 0, 0];
	public var ambientBottom:Array<Float> = [0, 0, 0];

	public function new() {}
}
