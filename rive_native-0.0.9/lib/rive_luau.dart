import 'dart:typed_data';

import 'package:rive_native/rive_native.dart';

import 'src/ffi/rive_luau_ffi.dart'
    if (dart.library.js_interop) 'src/web/rive_luau_web.dart';

typedef LuauFunction = int Function(LuauState state);

enum LuauType {
  nil,
  boolean,

  lightUserdata,
  number,
  vector,

  string, // all types above this must be value types, all types below this must be GC types - see iscollectable

  table,
  function,
  userdata,
  thread,
  buffer,
}

enum LuauStatus {
  ok,
  yielded,
  runtimeError,
  syntaxError, // legacy error code, preserved for compatibility
  memoryError,
  error,
  breaked,
  unknown
}

abstract class ScriptedRenderer {
  void end();
}

abstract class LuauState {
  void dispose();
  static LuauState init(Factory riveFactory) {
    return makeLuauState(riveFactory);
  }

  int integerAt(int index);
  int unsignedAt(int index);
  double numberAt(int index);
  String stringAt(int index);
  LuauType typeAt(int index);
  bool booleanAt(int index);

  bool isNil(int index) => typeAt(index) == LuauType.nil;
  bool isBoolean(int index) => typeAt(index) == LuauType.boolean;
  bool isLightUserdata(int index) => typeAt(index) == LuauType.lightUserdata;
  bool isNumber(int index) => typeAt(index) == LuauType.number;
  bool isVector(int index) => typeAt(index) == LuauType.vector;
  bool isString(int index) => typeAt(index) == LuauType.string;
  bool isTable(int index) => typeAt(index) == LuauType.table;
  bool isFunction(int index) => typeAt(index) == LuauType.function;
  bool isUserdata(int index) => typeAt(index) == LuauType.userdata;
  bool isThread(int index) => typeAt(index) == LuauType.thread;
  bool isBuffer(int index) => typeAt(index) == LuauType.buffer;

  void pushNil();
  void pushNumber(double value);
  void pushInteger(int value);
  void pushUnsigned(int value);
  void pushString(String value);
  void pushFunction(LuauFunction t, {String debugName = 'unknown'});
  ScriptedRenderer pushRenderer(Renderer renderer);
  void setGlobal(String name) => setField(luaGlobalsIndex, name);

  /// Pushes on the top of the stack a copy of the element at the given [index].
  void pushValue(int index);

  static const maxCStack = 8000;
  static const luaGlobalsIndex = -maxCStack - 2002;

  /// Pushes onto the stack the value of the global [name]. Returns the type of
  /// that value.
  LuauType getGlobal(String name) => getField(luaGlobalsIndex, name);

  /// Pushes onto the stack the value t[k], where t is the value at the given
  /// index. As in Lua, this function may trigger a metamethod for the "index"
  /// event.
  ///
  /// Returns the type of the pushed value.
  LuauType getField(int index, String name);

  /// Does the equivalent to t[k] = v, where t is the value at the given index
  /// and v is the value on the top of the stack.
  ///
  /// This function pops the value from the stack. As in Lua, this function may
  /// trigger a metamethod for the "newindex" event
  void setField(int index, String name);

  void setTop(int index);

  //  Returns the number of elements in the stack, which is also the index of
  //  the top element. Notice that a negative index -x is equivalent to the
  //  positive index gettop - x + 1.
  int getTop();

  void pop(int count) => setTop(-count - 1);

  // Moves the top element into the given valid index, shifting up the elements
  // above this index to open space. This function cannot be called with a
  // pseudo-index, because a pseudo-index is not an actual stack position.
  void insert(int index);

  void load(String name, Uint8List bytecode, {int env = 0});
  bool registerModule(String name, Uint8List bytecode);
  void call(int numArgs, int numResults);
  LuauStatus pcall(int numArgs, int numResults, int errFunc);

  void dumpStack();
}
