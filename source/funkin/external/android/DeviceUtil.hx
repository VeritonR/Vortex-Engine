package funkin.external.android;

#if android
import lime.system.JNI;

@:keep
class DeviceUtil
{
	static var readMemory:Dynamic;
	static var readPerformanceClass:Dynamic;

	public static function getTotalMemory():Int
	{
		if (readMemory == null) readMemory = JNI.createStaticMethod("com/veriton/vortexengine/DeviceUtil", "getTotalMemory", "()I");
		return readMemory == null ? 0 : readMemory();
	}

	public static function getPerformanceClass():Int
	{
		if (readPerformanceClass == null) readPerformanceClass = JNI.createStaticMethod("com/veriton/vortexengine/DeviceUtil", "getPerformanceClass", "()I");
		return readPerformanceClass == null ? 0 : readPerformanceClass();
	}
}
#end
