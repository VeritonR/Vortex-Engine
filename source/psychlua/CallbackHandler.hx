#if LUA_ALLOWED
package psychlua;

class CallbackHandler
{
	public static inline function call(l:State, fname:String):Int
	{
		var luaError:String = null;
		try
		{
			//trace('calling $fname');
			var cbf:Dynamic = Lua_helper.callbacks.get(fname);

			//Local functions have the lowest priority
			//This is to prevent a "for" loop being called in every single operation,
			//so that it only loops on reserved/special functions
			if(cbf == null) 
			{
				//trace('checking last script');
				var last:FunkinLua = FunkinLua.lastCalledScript;
				if(last == null || last.lua != l)
				{
					//trace('looping thru scripts');
					for (script in PlayState.instance.luaArray)
						if(script != FunkinLua.lastCalledScript && script != null && script.lua == l)
						{
							//trace('found script');
							cbf = script.callbacks.get(fname);
							break;
						}
				}
				else cbf = last.callbacks.get(fname);
			}
			
			if(cbf == null) return 0;

			var nparams:Int = Lua.gettop(l);
			var args:Array<Dynamic> = [];

			for (i in 0...nparams) {
				args[i] = Convert.fromLua(l, i + 1);
			}

			var ret:Dynamic = null;
			/* return the number of results */

			ret = Reflect.callMethod(null,cbf,args);

			if(ret != null){
				if(!Convert.toLua(l, ret))
				{
					// An object of the game, which Lua can't have. Scripts ask if there is one (`getProperty('gf') ~= nil`), and got what was
					// there before it, the last value they gave: still that, or true if it's nothing
					Lua.pop(l, 1);
					if(nparams < 1 || !Lua.toboolean(l, nparams)) Lua.pushboolean(l, true);
					else Lua.pushvalue(l, nparams);
				}
				return 1;
			}
		}
		catch(e:haxe.Exception)
		{
			backend.FrameProfile.count('lua callback error: ' + fname + ': ' + e.message.substr(0, 120));
			if(!Lua_helper.sendErrorsToLua) throw e;
			luaError = 'CALLBACK ERROR! ${e.details()}';
		}

		// (given to Lua out here, not inside of the `catch`: Lua's error jumps out of the function, which from inside of a catch left the
		// game's exception half handled. Every one of them did, and a script whose callback failed on every frame (a mod's `runHaxeCode`)
		// closed the game by itself a few seconds later, with no error)
		if(luaError != null)
		{
			LuaL.error(l, luaError);
			return 0;
		}
		return 0;
	}
}
#end