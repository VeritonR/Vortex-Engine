package com.veriton.vortexengine;

import android.app.Activity;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.SurfaceView;
import android.view.View;

import java.lang.reflect.Field;
import java.util.concurrent.atomic.AtomicLongArray;

/**
 * When each finger really touched the screen. The game only sees the touches when a frame starts, so one made in the middle of a
 * frame was judged as if it came at the start of the next one (up to a whole frame late: 16 ms at 60 FPS, 33 ms at 30). Android
 * knows the moment of each touch (MotionEvent.getEventTime()): it's written down here as SDL is told about it, and the song asks
 * for it when it judges the press (see backend.TouchControls and states.PlayState.keyPressed()). The same idea as the "Click
 * Between Frames" option on a computer's keyboard.
 *
 * SDL's surface is reached by reflection, like RenderScale does, and its own touch handling is left as it is: this only looks at
 * the events on their way to it.
 */
public class TouchTimes
{
	// The moment each finger (by its pointer id, the touchPointID the game gets) went down, in SystemClock.uptimeMillis(). 0: none
	private static final int FINGERS = 32;
	private static final AtomicLongArray downAt = new AtomicLongArray(FINGERS);

	/**
	 * Starts looking at the touches. Done again when the app comes back to the screen: SDL gives its surface back its own listener
	 * then (SDLSurface.handleResume()).
	 */
	public static void watch()
	{
		final Activity activity = activity();
		if (activity == null) return;

		activity.runOnUiThread(new Runnable()
		{
			@Override
			public void run()
			{
				Object value = field("mSurface");
				if (!(value instanceof SurfaceView) || !(value instanceof View.OnTouchListener)) return;
				final SurfaceView surface = (SurfaceView) value;
				final View.OnTouchListener sdl = (View.OnTouchListener) value;

				surface.setOnTouchListener(new View.OnTouchListener()
				{
					@Override
					public boolean onTouch(View view, MotionEvent event)
					{
						int action = event.getActionMasked();
						if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_POINTER_DOWN)
						{
							int id = event.getPointerId(event.getActionIndex());
							if (id >= 0 && id < FINGERS) downAt.set(id, event.getEventTime());
						}
						return sdl.onTouch(view, event);
					}
				});
			}
		});
	}

	/**
	 * Milliseconds since that finger went down, -1 when it isn't known (or it's too far back to be the touch the game is seeing
	 * now). Each touch is given once.
	 */
	public static int sinceDown(int id)
	{
		if (id < 0 || id >= FINGERS) return -1;
		long at = downAt.getAndSet(id, 0);
		if (at <= 0) return -1;
		long since = SystemClock.uptimeMillis() - at;
		return (since >= 0 && since <= 200) ? (int) since : -1;
	}

	private static Object field(String name)
	{
		try
		{
			Class<?> sdl = Class.forName("org.libsdl.app.SDLActivity");
			Field field = sdl.getDeclaredField(name);
			field.setAccessible(true);
			return field.get(null);
		}
		catch (Throwable error)
		{
			return null;
		}
	}

	private static Activity activity()
	{
		Object value = field("mSingleton");
		return (value instanceof Activity) ? (Activity) value : null;
	}
}
