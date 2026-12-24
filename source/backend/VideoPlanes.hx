package backend;

#if VIDEOS_ALLOWED
import haxe.io.Bytes;
import haxe.io.BytesData;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;
import lime.utils.UInt8Array;
import openfl.display3D.textures.TextureBase;
import render3d.GL3D;

/**
 * Draws a video's picture out of the way it's stored: its brightness, and its two colors at half the size (I420).
 *
 * LibVLC turned each picture into RGB with the processor, and the result, almost 3 times as big, went to the graphics card. That was
 * most of what a phone does in a video cutscene after reading the video itself. The graphics card does it here, on the same texture
 * as always, so the video is still a sprite like any other (for scripts and their shaders too).
 *
 * Used by the video player (fixes/hxvlc-2.3.5).
 */
@:access(openfl.display3D.textures.TextureBase)
class VideoPlanes
{
	static final VERTEX:String = '
		attribute vec2 aPosition;
		varying vec2 vPlace;
		void main()
		{
			vPlace = aPosition * 0.5 + 0.5;
			gl_Position = vec4(aPosition, 0.0, 1.0);
		}';

	// (the numbers are the ones LibVLC uses, whatever the video says of itself: it looks the same as before)
	static final FRAGMENT:String = '
		varying vec2 vPlace;
		uniform sampler2D uLuma;
		uniform sampler2D uBlue;
		uniform sampler2D uRed;
		uniform vec2 uShown;
		uniform vec2 uEdge;
		void main()
		{
			vec2 place = vPlace * uShown;
			vec2 colorPlace = min(place, uEdge);
			float y = (texture2D(uLuma, place).r - 0.0627451) * 1.1643836;
			float u = texture2D(uBlue, colorPlace).r - 0.5019608;
			float v = texture2D(uRed, colorPlace).r - 0.5019608;
			gl_FragColor = vec4(y + 1.5960268 * v, y - 0.3917623 * u - 0.8129676 * v, y + 2.0172321 * u, 1.0);
		}';

	static var program:Program3D = null;
	static var triangle:GLBuffer = null;

	/** If the graphics card can do it (without it, LibVLC turns the pictures into RGB as always). */
	public static function supported():Bool
	{
		if(!GL3D.available()) return false;
		program = GL3D.program('video', VERTEX, FRAGMENT, []);
		return program != null && program.ok;
	}

	/**
	 * How LibVLC should read a video: with the "Hardware Videos" option, a phone's own video chip does it. If the phone can't read
	 * that kind of video, LibVLC goes on with the processor. The pictures still come to the memory of the game ("no-mediacodec-dr"),
	 * which is what VLC for Android calls "decoding acceleration".
	 */
	public static function mediaOptions():Array<String>
	{
		#if android
		if(ClientPrefs.data.hardwareVideos) return [':codec=mediacodec_ndk,mediacodec_jni', ':no-mediacodec-dr'];
		#end
		return [];
	}

	var textures:Array<GLTexture> = null;
	var pitch:Int = 0;
	var lines:Int = 0;
	var data:BytesData = null;
	var planes:Array<UInt8Array> = null;

	public function new() {}

	/**
	 * @param target  The video's texture.
	 * @param pixels  The three planes, one after the other.
	 * @param width   Size of the picture, and `pitch` and `lines` the size of the first plane, which has some room left on its sides.
	 */
	public function draw(target:TextureBase, pixels:BytesData, width:Int, height:Int, pitch:Int, lines:Int):Void
	{
		if(program == null || !program.ok) return;
		var gl = GL3D.gl;
		GL3D.begin();

		var size:Int = pitch * lines;
		if(textures == null || this.pitch != pitch || this.lines != lines || data != pixels)
		{
			deleteTextures();
			this.pitch = pitch;
			this.lines = lines;
			data = pixels;
			var bytes:Bytes = Bytes.ofData(pixels);
			var color:Int = size >> 2;
			planes = [UInt8Array.fromBytes(bytes, 0, size), UInt8Array.fromBytes(bytes, size, color), UInt8Array.fromBytes(bytes, size + color, color)];
			textures = [for (i in 0...3) makeTexture(i)];
		}

		gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
		for (i in 0...3)
		{
			gl.activeTexture(gl.TEXTURE0 + i);
			gl.bindTexture(gl.TEXTURE_2D, textures[i]);
			gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, widthOf(i), heightOf(i), gl.LUMINANCE, gl.UNSIGNED_BYTE, planes[i]);
		}

		gl.bindFramebuffer(gl.FRAMEBUFFER, target.__getGLFramebuffer(false, 0, 0));
		gl.viewport(0, 0, width, height);
		gl.disable(gl.BLEND);
		gl.disable(gl.DEPTH_TEST);
		gl.disable(gl.CULL_FACE);
		gl.useProgram(program.program);
		gl.uniform1i(program.uniform('uLuma'), 0);
		gl.uniform1i(program.uniform('uBlue'), 1);
		gl.uniform1i(program.uniform('uRed'), 2);
		gl.uniform2f(program.uniform('uShown'), width / pitch, height / lines);
		// (half a pixel before the end of the picture: past it there's the room on the side, which has no color)
		gl.uniform2f(program.uniform('uEdge'), (((width + 1) >> 1) - 0.5) / (pitch >> 1), (((height + 1) >> 1) - 0.5) / (lines >> 1));

		// (a triangle twice the size of the picture covers it)
		if(triangle == null)
		{
			triangle = gl.createBuffer();
			gl.bindBuffer(gl.ARRAY_BUFFER, triangle);
			gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1.0, -1.0, 3.0, -1.0, -1.0, 3.0]), gl.STATIC_DRAW);
		}
		else gl.bindBuffer(gl.ARRAY_BUFFER, triangle);
		for (i in 1...GL3D.ATTRIBUTES) gl.disableVertexAttribArray(i);
		gl.enableVertexAttribArray(GL3D.A_POSITION);
		gl.vertexAttribPointer(GL3D.A_POSITION, 2, gl.FLOAT, false, 0, 0);
		gl.drawArrays(gl.TRIANGLES, 0, 3);

		GL3D.end();
	}

	inline function widthOf(plane:Int):Int return (plane == 0) ? pitch : pitch >> 1;
	inline function heightOf(plane:Int):Int return (plane == 0) ? lines : lines >> 1;

	function makeTexture(plane:Int):GLTexture
	{
		var gl = GL3D.gl;
		var texture:GLTexture = gl.createTexture();
		gl.activeTexture(gl.TEXTURE0 + plane);
		gl.bindTexture(gl.TEXTURE_2D, texture);
		gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
		gl.texImage2D(gl.TEXTURE_2D, 0, gl.LUMINANCE, widthOf(plane), heightOf(plane), 0, gl.LUMINANCE, gl.UNSIGNED_BYTE, planes[plane]);
		// (the brightness is one of its pixels for each one of the video's; the colors are spread over two)
		var filter:Int = (plane == 0) ? gl.NEAREST : gl.LINEAR;
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
		gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
		return texture;
	}

	function deleteTextures():Void
	{
		if(textures == null) return;
		for (texture in textures) GL3D.deleteTexture(texture);
		textures = null;
		planes = null;
		data = null;
	}

	public function dispose():Void
	{
		if(GL3D.available()) deleteTextures();
	}
}
#end
