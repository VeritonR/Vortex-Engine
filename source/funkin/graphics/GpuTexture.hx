package funkin.graphics;

import lime.graphics.opengl.GLTexture;
import openfl.display3D.Context3D;
import openfl.display3D.textures.TextureBase;

/** Keep OpenFL's state cache in sync after a mod has issued its own GL calls. */
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D._internal.Context3DState)
@:access(openfl.display3D.textures.TextureBase)
class GpuTexture
{
	public static function handleOf(texture:TextureBase):GLTexture
		return texture == null ? null : texture.__textureID;

	public static function forgetBindings(context:Context3D):Void
	{
		if(context == null || context.__contextState == null) return;
		var state = context.__contextState;
		state.__currentGLArrayBuffer = null;
		state.__currentGLElementArrayBuffer = null;
		state.__currentGLFramebuffer = null;
		state.__currentGLTexture2D = null;
		state.__currentGLTextureCubeMap = null;
		state.program = null;
		state.shader = null;
	}

	public static function forgetState(context:Context3D, blendOn:Bool, cullOn:Bool, depthTestOn:Bool):Void
	{
		if(context == null || context.__contextState == null) return;
		var state = context.__contextState;
		state.blendSourceRGBFactor = cast null;
		state.blendDestinationRGBFactor = cast null;
		state.blendSourceAlphaFactor = cast null;
		state.blendDestinationAlphaFactor = cast null;
		state.culling = cast null;
		state.depthCompareMode = cast null;
		state.depthMask = true;
		state.__enableGLBlend = blendOn;
		state.__enableGLCullFace = cullOn;
		state.__enableGLDepthTest = depthTestOn;
	}
}
