import 'dart:collection';
import 'dart:js_interop' as js;
import 'dart:js_interop_unsafe';

import 'dart:typed_data';
import 'package:rive_native/rive_luau.dart';
import 'package:rive_native/rive_native.dart';
import 'package:rive_native/src/rive_native_web.dart';
import 'package:rive_native/src/web/rive_renderer_web.dart';
import 'package:rive_native/src/web/rive_web.dart';

late js.JSFunction _riveLuaNewState;
late js.JSFunction _riveLuaClose;
late js.JSFunction _riveLuaLoad;
late js.JSFunction _riveLuaRegisterModule;
late js.JSFunction _riveLuaSetField;
late js.JSFunction _riveLuaGetField;
late js.JSFunction _riveLuaToNumber;
late js.JSFunction _riveLuaToInteger;
late js.JSFunction _riveLuaToBoolean;
late js.JSFunction _riveLuaType;
late js.JSFunction _riveLuaToUnsigned;
late js.JSFunction _riveLuaToString;
late js.JSFunction _riveLuaPushNumber;
late js.JSFunction _riveLuaPushValue;
late js.JSFunction _riveLuaPushRenderer;
late js.JSFunction _riveLuaScriptedRendererEnd;
late js.JSFunction _riveLuaSetTop;
late js.JSFunction _riveLuaGetTop;
late js.JSFunction _riveLuaInsert;
late js.JSFunction _riveLuaPushNil;
late js.JSFunction _riveLuaPushUnsigned;
late js.JSFunction _riveLuaPushInteger;
late js.JSFunction _riveLuaPushString;
late js.JSFunction _riveLuaPushClosure;
late js.JSFunction _riveLuaCall;
late js.JSFunction _riveLuaPCall;
late js.JSFunction _riveStackDump;

bool _wasmBool(js.JSAny? value) => (value as js.JSNumber).toDartInt == 1;

class LuauStateWasm extends LuauState {
  static void link(js.JSObject module) {
    _riveLuaNewState = module['_riveLuaNewState'] as js.JSFunction;
    _riveLuaClose = module['_riveLuaCloseState'] as js.JSFunction;
    _riveLuaLoad = module['_luau_load'] as js.JSFunction;
    _riveLuaRegisterModule = module['_riveLuaRegisterModule'] as js.JSFunction;
    _riveLuaSetField = module['_lua_setfield'] as js.JSFunction;
    _riveLuaGetField = module['_lua_getfield'] as js.JSFunction;
    _riveLuaToNumber = module['_lua_tonumberx'] as js.JSFunction;
    _riveLuaToInteger = module['_lua_tointegerx'] as js.JSFunction;
    _riveLuaToBoolean = module['_lua_toboolean'] as js.JSFunction;
    _riveLuaType = module['_lua_type'] as js.JSFunction;
    _riveLuaToUnsigned = module['_lua_tounsignedx'] as js.JSFunction;
    _riveLuaToString = module['_lua_tolstring'] as js.JSFunction;
    _riveLuaPushNumber = module['_lua_pushnumber'] as js.JSFunction;
    _riveLuaPushValue = module['_lua_pushvalue'] as js.JSFunction;
    _riveLuaPushRenderer = module['_riveLuaPushRenderer'] as js.JSFunction;
    _riveLuaScriptedRendererEnd =
        module['_riveLuaScriptedRendererEnd'] as js.JSFunction;
    _riveLuaSetTop = module['_lua_settop'] as js.JSFunction;
    _riveLuaGetTop = module['_lua_gettop'] as js.JSFunction;
    _riveLuaInsert = module['_lua_insert'] as js.JSFunction;
    _riveLuaPushNil = module['_lua_pushnil'] as js.JSFunction;
    _riveLuaPushUnsigned = module['_lua_pushunsigned'] as js.JSFunction;
    _riveLuaPushInteger = module['_lua_pushinteger'] as js.JSFunction;
    _riveLuaPushString = module['_lua_pushstring'] as js.JSFunction;
    _riveLuaPushClosure = module['riveLuaPushClosure'] as js.JSFunction;
    _riveLuaCall = module['_riveLuaCall'] as js.JSFunction;
    _riveLuaPCall = module['_riveLuaPCall'] as js.JSFunction;
    _riveStackDump = module['_riveStackDump'] as js.JSFunction;
  }

  js.JSAny _nativePtr = 0.toJS;
  int get _nativeIntegerPointer => (_nativePtr as js.JSNumber).toDartInt;
  LuauStateWasm(WebFactory riveFactory) {
    _nativePtr = _riveLuaNewState.callAsFunction(
      null,
      riveFactory.pointer,
    ) as js.JSAny;
    _states[_nativeIntegerPointer] = this;
  }

  @override
  void dispose() {
    _states.remove(_nativeIntegerPointer);
    _riveLuaClose.callAsFunction(null, _nativePtr);
    _nativePtr = 0.toJS;
  }

  @override
  bool booleanAt(int index) =>
      _wasmBool(_riveLuaToBoolean.callAsFunction(null, _nativePtr, index.toJS));

  @override
  void call(int numArgs, int numResults) => _riveLuaCall.callAsFunction(
      null, _nativePtr, numArgs.toJS, numResults.toJS);

  @override
  void dumpStack() => _riveStackDump.callAsFunction(null, _nativePtr);

  @override
  LuauType getField(int index, String name) => RiveWasm.toNativeString(
        name,
        (namePointer) {
          final type = (_riveLuaGetField.callAsFunction(
                  null, _nativePtr, index.toJS, namePointer) as js.JSNumber)
              .toDartInt;
          return LuauType.values[type];
        },
      );

  @override
  int getTop() =>
      (_riveLuaGetTop.callAsFunction(null, _nativePtr) as js.JSNumber)
          .toDartInt;

  @override
  void insert(int index) =>
      _riveLuaInsert.callAsFunction(null, _nativePtr, index.toJS);

  @override
  int integerAt(int index) =>
      (_riveLuaToInteger.callAsFunction(null, _nativePtr, index.toJS, 0.toJS)
              as js.JSNumber)
          .toDartInt;

  @override
  void load(String name, Uint8List bytecode, {int env = 0}) =>
      RiveWasm.toNativeString(
        name,
        (namePointer) {
          final bytecodeBuffer = WasmBuffer.fromBytes(bytecode);
          _riveLuaLoad.callAsFunctionEx(null, _nativePtr, namePointer,
              bytecodeBuffer.pointer, bytecode.length.toJS, env.toJS);
          bytecodeBuffer.dispose();
        },
      );

  @override
  bool registerModule(
    String name,
    Uint8List bytecode,
  ) =>
      RiveWasm.toNativeString(
        name,
        (namePointer) {
          final bytecodeBuffer = WasmBuffer.fromBytes(bytecode);
          final result = _wasmBool(_riveLuaRegisterModule.callAsFunctionEx(
              null,
              _nativePtr,
              namePointer,
              bytecodeBuffer.pointer,
              bytecode.length.toJS));
          bytecodeBuffer.dispose();
          return result;
        },
      );

  @override
  double numberAt(int index) =>
      (_riveLuaToNumber.callAsFunction(null, _nativePtr, index.toJS, 0.toJS)
              as js.JSNumber)
          .toDartDouble;

  @override
  LuauStatus pcall(int numArgs, int numResults, int errFunc) {
    int code = (_riveLuaPCall.callAsFunction(
                null, _nativePtr, numArgs.toJS, numResults.toJS, errFunc.toJS)
            as js.JSNumber)
        .toDartInt;
    if (code < LuauStatus.values.length) {
      return LuauStatus.values[code];
    }
    return LuauStatus.unknown;
  }

  static js.JSNumber _callback(int luaState, int index) {
    final state = _states[luaState];
    if (state == null) {
      return 0.toJS;
    }
    final callback = state._registeredFunctions[index];
    return callback(state).toJS;
  }

  final List<LuauFunction> _registeredFunctions = [];
  static final HashMap<int, LuauStateWasm> _states =
      HashMap<int, LuauStateWasm>();

  @override
  void pushFunction(LuauFunction t, {String debugName = 'unknown'}) =>
      RiveWasm.toNativeString(
        debugName,
        (debugNamePointer) {
          _registeredFunctions.add(t);
          _riveLuaPushClosure.callAsFunctionEx(
            null,
            _nativePtr,
            _callback.toJS,
            debugNamePointer,
          );
        },
      );

  @override
  void pushInteger(int value) =>
      _riveLuaPushInteger.callAsFunction(null, _nativePtr, value.toJS);

  @override
  void pushNil() => _riveLuaPushNil.callAsFunction(null, _nativePtr);

  @override
  void pushNumber(double value) =>
      _riveLuaPushNumber.callAsFunction(null, _nativePtr, value.toJS);

  @override
  ScriptedRenderer pushRenderer(covariant WebRiveRenderer renderer) =>
      ScriptedRendererWasm(_riveLuaPushRenderer.callAsFunction(
          null, _nativePtr, renderer.jsRendererPtr) as js.JSAny);

  @override
  void pushString(String value) => RiveWasm.toNativeString(
        value,
        (valuePointer) => _riveLuaPushString.callAsFunction(
          null,
          _nativePtr,
          valuePointer,
        ),
      );

  @override
  void pushUnsigned(int value) {
    assert(value > 0);
    _riveLuaPushUnsigned.callAsFunction(null, _nativePtr, value.toJS);
  }

  @override
  void pushValue(int index) =>
      _riveLuaPushValue.callAsFunction(null, _nativePtr, index.toJS);

  @override
  void setField(int index, String name) => RiveWasm.toNativeString(
        name,
        (namePointer) => _riveLuaSetField.callAsFunction(
          null,
          _nativePtr,
          index.toJS,
          namePointer,
        ),
      );

  @override
  void setTop(int index) =>
      _riveLuaSetTop.callAsFunction(null, _nativePtr, index.toJS);

  @override
  String stringAt(int index) => RiveWasm.toDartString((_riveLuaToString
          .callAsFunction(null, _nativePtr, index.toJS, 0.toJS) as js.JSNumber)
      .toDartInt);

  @override
  LuauType typeAt(int index) => LuauType.values[
      (_riveLuaType.callAsFunction(null, _nativePtr, index.toJS) as js.JSNumber)
          .toDartInt];

  @override
  int unsignedAt(int index) =>
      (_riveLuaToUnsigned.callAsFunction(null, _nativePtr, index.toJS, 0.toJS)
              as js.JSNumber)
          .toDartInt;
}

class ScriptedRendererWasm extends ScriptedRenderer {
  js.JSAny pointer;
  ScriptedRendererWasm(this.pointer);
  @override
  void end() {
    _riveLuaScriptedRendererEnd.callAsFunction(null, pointer);
    pointer = 0.toJS;
  }
}

LuauState makeLuauState(Factory riveFactory) =>
    LuauStateWasm(riveFactory as WebFactory);
