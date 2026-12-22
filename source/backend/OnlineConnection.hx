package backend;

#if sys
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.io.BufferInput;
import sys.net.Socket;
import sys.thread.Lock;
import sys.thread.Mutex;
import sys.thread.Thread;

/**
 * The connection of a match once both games are there (see NetworkManager), with its own thread to write.
 *
 * Writing on a socket waits while the network is behind (a file being sent, a phone that lost its signal), so the game never does it:
 * `send()` only leaves the message to be written and goes on. What's waiting goes in order, in two lines: the messages of the game first,
 * and the blocks of a file being sent (`sendFile()`) when there are none, so the chat and the match don't wait for a mod to go. Whoever
 * sends a file waits for its turn (`FILES_WAITING` blocks at most are kept), on a thread of its own.
 *
 * Reading (`readLine()`, `readBlock()`) is done by the thread of the connection, through Haxe's `BufferInput`: straight from the socket, each
 * letter was a call to the system.
 */
class OnlineConnection
{
	/** The size of a file's block, and how many can be waiting to be written. */
	public static inline var BLOCK:Int = 64 * 1024;
	static inline var FILES_WAITING:Int = 4;
	/** The most the game's messages waiting to be written can take (characters): past that the other game isn't reading anymore. */
	static inline var MOST_WAITING:Int = 24 * 1024 * 1024;
	/** The longest line read from the other player (a mod's list of files can be long): anything longer ends the connection, so
	 * a game that sends lines without end can't fill up the memory. */
	static inline var MAX_LINE:Int = 8 * 1024 * 1024;
	static inline var PING_EVERY:Float = 2;
	/** Seconds without anything from the other game (it answers pings by itself, even while it loads) until it's taken as gone. */
	public static var silence:Float = 40;

	final socket:Socket;
	final input:BufferInput;
	final mutex:Mutex = new Mutex();
	final wake:Lock = new Lock(); //(there's something to write)
	final space:Lock = new Lock(); //(a file's block was taken)
	final written:Lock = new Lock(); //(the last thing was written)

	var messages:Array<String> = [];
	var waiting:Int = 0;
	var files:Array<{header:String, bytes:Bytes, length:Int}> = [];
	// (the blocks waiting, the one being written and the one being filled: they're used over and over)
	var blocks:Array<Bytes> = [];
	var nextBlock:Int = 0;
	var ticket:Int = 0;

	var sleeping:Bool = false;
	var closing:Bool = false;
	var dropped:Bool = false;
	var closed:Bool = false;
	var threads:Int = 2;
	var heard:Float;
	var fileWritten:Float = 0;

	/** `socket` is connected already, and nothing else reads or writes on it from here on. */
	public function new(socket:Socket)
	{
		this.socket = socket;
		input = new BufferInput(socket.input, Bytes.alloc(BLOCK));
		heard = haxe.Timer.stamp();
		Thread.create(write);
	}

	// ------------------------------------------------------------------------------------------
	// Writing
	// ------------------------------------------------------------------------------------------

	/** Leaves a message to be written. Never waits. */
	public function send(message:String):Void
	{
		var tooMuch:Bool = false;
		mutex.acquire();
		if(!closing && !dropped)
		{
			messages.push(message);
			waiting += message.length + 1;
			tooMuch = waiting > MOST_WAITING;
			wakeUp();
		}
		mutex.release();
		if(tooMuch) drop();
	}

	// (with the mutex: the writer is only called when it waits)
	inline function wakeUp():Void
	{
		if(sleeping)
		{
			sleeping = false;
			wake.release();
		}
	}

	/**
	 * Someone starts sending files: gives the number `sendFile()` asks for. Whoever was sending some before stops.
	 */
	public function startFiles():Int
	{
		mutex.acquire();
		files = [];
		var mine:Int = ++ticket;
		mutex.release();
		space.release();
		return mine;
	}

	/** Nothing more of the files being sent goes. */
	public function cancelFiles():Void
		startFiles();

	/**
	 * Leaves a line of the files being sent, with a block after it if there's one (it's copied), to be written after the ones before it.
	 * Waits for its turn: not for the game's thread. False if it doesn't go (the files were cancelled, or the connection ended).
	 */
	public function sendFile(mine:Int, header:String, ?bytes:Bytes, length:Int = 0):Bool
	{
		while(true)
		{
			mutex.acquire();
			if(mine != ticket || closing || dropped)
			{
				mutex.release();
				return false;
			}
			if(files.length < FILES_WAITING)
			{
				var block:Bytes = null;
				if(bytes != null)
				{
					if(blocks.length <= nextBlock) blocks.push(Bytes.alloc(BLOCK));
					block = blocks[nextBlock];
					nextBlock = (nextBlock + 1) % (FILES_WAITING + 2);
					block.blit(0, bytes, 0, length);
				}
				files.push({header: header, bytes: block, length: length});
				wakeUp();
				mutex.release();
				return true;
			}
			mutex.release();
			space.wait(0.25);
		}
	}

	function write():Void
	{
		var lastPing:Float = 0;
		try
		{
			while(!dropped)
			{
				var now:Float = haxe.Timer.stamp();
				if(now - lastPing >= PING_EVERY)
				{
					lastPing = now;
					put('PING|' + (now * 1000) + '\n');
				}

				var texts:Array<String> = null;
				var file = null;
				var over:Bool = false;
				mutex.acquire();
				if(messages.length > 0)
				{
					texts = messages;
					messages = [];
					waiting = 0;
				}
				else if(files.length > 0) file = files.shift();
				else
				{
					over = closing;
					sleeping = !over;
				}
				mutex.release();

				if(texts != null) put(texts.join('\n') + '\n');
				else if(file != null)
				{
					space.release();
					put(file.header + '\n');
					if(file.bytes != null) socket.output.writeFullBytes(file.bytes, 0, file.length);
					fileWritten = haxe.Timer.stamp();
				}
				else if(over) break;
				else wake.wait(0.5);
			}
			// (only this way is closed: the other game still reads what was sent, and closes its side)
			if(!dropped) socket.shutdown(false, true);
		}
		catch(e:Dynamic)
		{
			drop(); //(the reading thread sees it end)
		}
		written.release();
		leave();
	}

	inline function put(text:String):Void
	{
		var bytes:Bytes = Bytes.ofString(text);
		socket.output.writeFullBytes(bytes, 0, bytes.length);
	}

	// ------------------------------------------------------------------------------------------
	// Reading (only the thread of the connection)
	// ------------------------------------------------------------------------------------------

	/** The next line (throws once the connection ends, or if it's longer than `MAX_LINE`). */
	public function readLine():String
	{
		var before:BytesBuffer = null;
		while(true)
		{
			if(input.available == 0) fill();
			var start:Int = input.pos;
			var end:Int = start + input.available;
			var at:Int = start;
			while(at < end && input.buf.get(at) != 10) at++; //("\n")
			if((before != null ? before.length : 0) + at - start > MAX_LINE) throw 'line too long';
			input.pos = (at < end) ? at + 1 : at;
			input.available = end - input.pos;
			if(at < end && before == null) return input.buf.getString(start, at - start);
			if(before == null) before = new BytesBuffer();
			before.addBytes(input.buf, start, at - start);
			if(at < end) return before.getBytes().toString();
		}
	}

	/** Fills `bytes` with the next `length` ones. */
	public function readBlock(bytes:Bytes, length:Int):Void
	{
		var at:Int = 0;
		while(at < length)
		{
			if(input.available == 0) fill();
			at += input.readBytes(bytes, at, length - at);
		}
	}

	inline function fill():Void
	{
		input.refill();
		heard = haxe.Timer.stamp();
	}

	/** Nothing came from the other game in a long time (a file going slowly isn't that: its answers wait behind the file). */
	public function silent():Bool
		return haxe.Timer.stamp() - Math.max(heard, fileWritten + silence * 0.5) > silence;

	// ------------------------------------------------------------------------------------------
	// The end
	// ------------------------------------------------------------------------------------------

	/**
	 * Ends it from this side: what was left to write goes (with `last`), without the files, and it's closed. Doesn't wait.
	 */
	public function finish(?last:String):Void
	{
		mutex.acquire();
		if(closing || dropped)
		{
			mutex.release();
			return;
		}
		if(last != null) messages.push(last);
		files = [];
		ticket++;
		closing = true;
		sleeping = false;
		mutex.release();
		wake.release();
		space.release();
		Thread.create(function() {
			// (a network that doesn't take it anymore: a moment, and it's cut)
			written.wait(1.5);
			Sys.sleep(0.5);
			drop();
		});
	}

	/** Cuts it right away: whoever is reading or writing stops. */
	public function drop():Void
	{
		mutex.acquire();
		var first:Bool = !dropped;
		dropped = true;
		messages = [];
		files = [];
		sleeping = false;
		mutex.release();
		if(!first) return;
		wake.release();
		space.release();
		try socket.shutdown(true, true) catch(e:Dynamic) {}
		// On Windows closing it is what wakes up who's waiting on it. On the others shutdown() does, and the number of a closed socket could
		// be another one's while a thread still uses it: the last one out closes it
		#if windows
		close();
		#end
	}

	// (once: the number of a closed socket can be the next one's already)
	function close():Void
	{
		mutex.acquire();
		var first:Bool = !closed;
		closed = true;
		mutex.release();
		if(first) try socket.close() catch(e:Dynamic) {}
	}

	/** The reading thread is done with it. */
	public function doneReading():Void
	{
		drop();
		leave();
	}

	function leave():Void
	{
		mutex.acquire();
		var last:Bool = (--threads == 0);
		mutex.release();
		if(last) close();
	}
}
#end
