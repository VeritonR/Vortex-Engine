package haxe.atomic;

// VORTEX ENGINE: Haxe keeps the address of the number (`cpp.Pointer.ofArray([value])`), and the garbage collector doesn't look at those:
// it saw that nobody held the array, and gave its memory to something else. From then on, each write went over whatever was there now
// (the video player writes twice per picture, so games with a video open closed without any error). Now the array itself is what's kept
#if cppia
extern
#end
abstract AtomicInt(Array<Int>) {
	#if cppia
	public function new(value:Int):Void;

	public function add(b:Int):Int;

	public function sub(b:Int):Int;

	public function and(b:Int):Int;

	public function or(b:Int):Int;

	public function xor(b:Int):Int;

	public function compareExchange(expected:Int, replacement:Int):Int;

	public function exchange(value:Int):Int;

	public function load():Int;

	public function store(value:Int):Int;
	#else
	public #if !scriptable inline #end function new(value:Int) {
		this = [value];
	}

	public #if !scriptable inline #end function add(b:Int):Int {
		return untyped __cpp__("_hx_atomic_add((int *)({0}->GetBase()), {1})", this, b);
	}

	public #if !scriptable inline #end function sub(b:Int):Int {
		return untyped __cpp__("_hx_atomic_sub((int *)({0}->GetBase()), {1})", this, b);
	}

	public #if !scriptable inline #end function and(b:Int):Int {
		return untyped __cpp__("_hx_atomic_and((int *)({0}->GetBase()), {1})", this, b);
	}

	public #if !scriptable inline #end function or(b:Int):Int {
		return untyped __cpp__("_hx_atomic_or((int *)({0}->GetBase()), {1})", this, b);
	}

	public #if !scriptable inline #end function xor(b:Int):Int {
		return untyped __cpp__("_hx_atomic_xor((int *)({0}->GetBase()), {1})", this, b);
	}

	public #if !scriptable inline #end function compareExchange(expected:Int, replacement:Int):Int {
		return untyped __cpp__("_hx_atomic_compare_exchange((int *)({0}->GetBase()), {1}, {2})", this, expected, replacement);
	}

	public #if !scriptable inline #end function exchange(value:Int):Int {
		return untyped __cpp__("_hx_atomic_exchange((int *)({0}->GetBase()), {1})", this, value);
	}

	public #if !scriptable inline #end function load():Int {
		return untyped __cpp__("_hx_atomic_load((int *)({0}->GetBase()))", this);
	}

	public #if !scriptable inline #end function store(value:Int):Int {
		return untyped __cpp__("_hx_atomic_store((int *)({0}->GetBase()), {1})", this, value);
	}
	#end
}
