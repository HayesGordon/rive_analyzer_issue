#include "rive_native/rive_binding.hpp"
#include "rive_native/external.hpp"
#include "lua.h"
#include "lualib.h"
#include "rive/lua/rive_lua_libs.hpp"
#include "rive/renderer.hpp"

#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#include <emscripten/bind.h>
#include <emscripten/val.h>
#include <emscripten/html5.h>
#endif

using namespace rive;

static void* l_alloc(void* ud, void* ptr, size_t osize, size_t nsize)
{
    (void)ud;
    (void)osize;
    if (nsize == 0)
    {
        free(ptr);
        return NULL;
    }
    else
    {
        return realloc(ptr, nsize);
    }
}

class DartExposedScriptingContext : public ScriptingContext
{
public:
#ifdef __EMSCRIPTEN__
    std::vector<emscripten::val> closures;
#endif
};

EXPORT lua_State* riveLuaNewState(void* factory)
{
    auto context = new DartExposedScriptingContext();
    context->factory = (Factory*)factory;
    auto state = lua_newstate(l_alloc, nullptr);
    ScriptingVM::init(state, context);
    return state;
}

EXPORT void riveLuaCloseState(lua_State* state)
{
    DartExposedScriptingContext* context =
        static_cast<DartExposedScriptingContext*>(lua_getthreaddata(state));
    lua_close(state);
    delete context;
}

EXPORT void riveLuaCall(lua_State* state, int nargs, int nresults)
{
    try
    {
        lua_call(state, nargs, nresults);
    }
    catch (const std::exception& ex)
    {
        fprintf(stderr, "got lua exception %s\n", ex.what());
    }
}

EXPORT bool riveLuaRegisterModule(lua_State* state,
                                  const char* name,
                                  const char* data,
                                  size_t size)
{
    return ScriptingVM::registerModule(state,
                                       name,
                                       Span<uint8_t>((uint8_t*)data, size));
}

EXPORT int riveLuaPCall(lua_State* state, int nargs, int nresults, int errfunc)
{
    return lua_pcall(state, nargs, nresults, errfunc);
}

EXPORT ScriptedRenderer* riveLuaPushRenderer(lua_State* state,
                                             Renderer* renderer)
{
    return lua_newrive<ScriptedRenderer>(state, renderer);
}

EXPORT void riveLuaScriptedRendererEnd(ScriptedRenderer* renderer)
{
    if (renderer == nullptr)
    {
        return;
    }
    renderer->end();
}

EXPORT void riveStackDump(lua_State* state)
{
    int i;
    int top = lua_gettop(state);
    for (i = 1; i <= top; i++)
    { /* repeat for each level */
        int t = lua_type(state, i);
        switch (t)
        {

            case LUA_TSTRING: /* strings */
                fprintf(stderr,
                        "  (%i)[STRING] %s\n",
                        i,
                        lua_tostring(state, i));
                break;

            case LUA_TBOOLEAN: /* booleans */
                fprintf(stderr,
                        "  (%i)[BOOLEAN] %s\n",
                        i,
                        lua_toboolean(state, i) ? "true" : "false");
                break;

            case LUA_TNUMBER: /* numbers */
                fprintf(stderr,
                        "  (%i)[NUMBER] %g\n",
                        i,
                        lua_tonumber(state, i));
                break;

            default: /* other values */
                fprintf(stderr, "  (%i)[%s]\n", i, lua_typename(state, t));
                break;
        }
    }
    fprintf(stderr, "\n"); /* end the listing */
}
#ifdef __EMSCRIPTEN__

static int lua_callback(lua_State* L)
{
    DartExposedScriptingContext* context =
        static_cast<DartExposedScriptingContext*>(lua_getthreaddata(L));
    unsigned functionIndex = lua_tounsignedx(L, lua_upvalueindex(1), nullptr);
    emscripten::val result =
        context->closures[functionIndex]((WasmPtr)L, functionIndex);
    return result.as<int>();
}

EXPORT void riveLuaPushClosure(WasmPtr state,
                               emscripten::val fn,
                               WasmPtr debugname)
{
    lua_State* L = (lua_State*)state;
    const char* name = (const char*)debugname;

    if (L == nullptr)
    {
        return;
    }

    DartExposedScriptingContext* context =
        static_cast<DartExposedScriptingContext*>(lua_getthreaddata(L));

    int upvalue = (int)context->closures.size();
    context->closures.push_back(fn);
    lua_pushinteger(L, upvalue);
    lua_pushcclosurek(L, lua_callback, name, 2, nullptr);
}

EMSCRIPTEN_BINDINGS(RiveLuauBinding)
{
    function("riveLuaPushClosure", &riveLuaPushClosure);
}
#endif