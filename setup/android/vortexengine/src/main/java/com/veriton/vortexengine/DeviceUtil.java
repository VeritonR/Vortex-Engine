package com.veriton.vortexengine;

import android.app.ActivityManager;
import android.content.Context;
import android.os.Build;



public class DeviceUtil
{
	public static String prepareAssets(String folder, String ids)
	{
		Context context = RenderScale.activity();
		return context == null ? null : AssetFiles.prepare(context.getPackageCodePath(), folder, ids, Build.VERSION.SDK_INT >= 26);
	}

	public static int getTotalMemory()
	{
		Context context = RenderScale.activity();
		if (context == null)
			return 0;

		ActivityManager manager = (ActivityManager) context.getSystemService(Context.ACTIVITY_SERVICE);

		if (manager == null)
			return 0;

		ActivityManager.MemoryInfo info = new ActivityManager.MemoryInfo();
		manager.getMemoryInfo(info);
		return (int) (info.totalMem / (1024 * 1024));
	}

	public static int getPerformanceClass()
	{
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
			return Build.VERSION.MEDIA_PERFORMANCE_CLASS;

		return 0;
	}
}
