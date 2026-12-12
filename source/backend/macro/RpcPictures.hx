package backend.macro;

/** Give updated GitHub Pages images a fresh URL without reading files during gameplay. */
class RpcPictures
{
	public static macro function versions():haxe.macro.Expr
	{
		var source = haxe.macro.Context.resolvePath('backend/macro/RpcPictures.hx');
		var dir = haxe.io.Path.join([haxe.io.Path.directory(source), '../../../docs/img/rpc']);
		var versions:Dynamic = {};
		if(sys.FileSystem.isDirectory(dir))
		{
			for(file in sys.FileSystem.readDirectory(dir))
			{
				if(!~/^[a-z]+\.png$/.match(file)) continue;
				var path = haxe.io.Path.join([dir, file]);
				haxe.macro.Context.registerModuleDependency(haxe.macro.Context.getLocalModule(), path);
				var hash = haxe.crypto.Sha256.make(sys.io.File.getBytes(path)).toHex().substr(0, 12);
				Reflect.setField(versions, haxe.io.Path.withoutExtension(file), hash);
			}
		}
		return haxe.macro.Context.makeExpr(versions, haxe.macro.Context.currentPos());
	}
}
