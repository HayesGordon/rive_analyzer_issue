#include "rive_native/external.hpp"
#include "rive_native/external_objc.h"
#include "rive_native/rive_binding.hpp"
#include "rive/renderer/metal/render_context_metal_impl.h"
#include "rive/renderer/rive_renderer.hpp"
#include "rive/renderer/rive_render_factory.hpp"
#include "rive/shapes/paint/color.hpp"
#include "rive/core/binary_reader.hpp"
#include <unordered_map>

/// Calls from the Flutter plugin come in on a different thread so we use a
// mutex to ensure we're destroying/creating rive renderers without concurrently
// changing our shared state.
std::mutex g_mutex;

#ifdef RIVE_NATIVE_SHARED
void preCommitCallback(id<MTLCommandBuffer> commandBuffer,
                       void* nativeRenderTexture,
                       void* renderer,
                       void* textureRegistry)
{
    // Intentionally empty/no-op for shared builds as they're used for testing.
}
#endif

class RiveNativeRendererContext : public rive::RefCnt<RiveNativeRendererContext>
{
public:
    RiveNativeRendererContext(
        std::unique_ptr<rive::gpu::RenderContext>&& context) :
        actual(std::move(context))
    {}

    std::unique_ptr<rive::gpu::RenderContext> actual;
};

class MetalTextureRenderer
{
public:
    MetalTextureRenderer(void* nativeRenderTexture,
                         void* textureRegistry,
                         RiveNativeRendererContext* rendererContext,
                         id<MTLCommandQueue> queue,
                         ReadWriteRing* ring,
                         id<MTLTexture> texture0,
                         id<MTLTexture> texture1,
                         id<MTLTexture> texture2,
                         uint32_t width,
                         uint32_t height) :
        m_textureRegistry(textureRegistry),
        m_ring(ring),
        m_nativeRenderTexture(nativeRenderTexture),
        m_renderContext(rive::ref_rcp(rendererContext)),
        m_queue(queue),
        m_width(width),
        m_height(height)
    {
        auto renderCtxImpl =
            m_renderContext->actual
                ->static_impl_cast<rive::gpu::RenderContextMetalImpl>();
        m_renderTarget[0] = renderCtxImpl->makeRenderTarget(
            MTLPixelFormatBGRA8Unorm, width, height);
        m_renderTarget[0]->setTargetTexture(texture0);
        m_renderTarget[1] = renderCtxImpl->makeRenderTarget(
            MTLPixelFormatBGRA8Unorm, width, height);
        m_renderTarget[1]->setTargetTexture(texture1);
        m_renderTarget[2] = renderCtxImpl->makeRenderTarget(
            MTLPixelFormatBGRA8Unorm, width, height);
        m_renderTarget[2]->setTargetTexture(texture2);
        m_renderer =
            std::make_unique<rive::RiveRenderer>(m_renderContext->actual.get());
    }

    uint32_t m_currentWriteIndex = 0;
    void begin(bool clear, uint32_t color)
    {
        uint32_t writeIndex = m_ring->nextWrite();
        m_currentWriteIndex = writeIndex;
        m_renderContext->actual->beginFrame({
            .renderTargetWidth = m_width,
            .renderTargetHeight = m_height,
            .loadAction = clear ? rive::gpu::LoadAction::clear
                                : rive::gpu::LoadAction::preserveRenderTarget,
            .clearColor = color,
        });
    }

    id<MTLTexture> currentTargetTexture()
    {
        return m_renderTarget[m_currentWriteIndex]->targetTexture();
    }

    void end(float devicePixelRatio)
    {
        id<MTLCommandBuffer> flushCommandBuffer = [m_queue commandBuffer];
        m_renderContext->actual->flush(
            {.renderTarget = m_renderTarget[m_currentWriteIndex].get(),
             .externalCommandBuffer = (__bridge void*)flushCommandBuffer});

        preCommitCallback(flushCommandBuffer,
                          m_nativeRenderTexture,
                          (void*)this,
                          m_textureRegistry);
        [flushCommandBuffer commit];
    }

    rive::RiveRenderer* renderer() { return m_renderer.get(); }

    uint32_t width() { return m_width; }
    uint32_t height() { return m_height; }

    RiveNativeRendererContext* renderContext() const
    {
        return m_renderContext.get();
    }

private:
    void* m_textureRegistry;
    ReadWriteRing* m_ring;
    void* m_nativeRenderTexture;
    id<MTLCommandQueue> m_queue;
    rive::rcp<RiveNativeRendererContext> m_renderContext;
    rive::rcp<rive::gpu::RenderTargetMetal> m_renderTarget[3];
    std::unique_ptr<rive::RiveRenderer> m_renderer;
    uint32_t m_width;
    uint32_t m_height;

public:
    ReadWriteRing* ring() { return m_ring; }
};

void* createRiveRendererContext(void* gpu)
{
    return (void*)new RiveNativeRendererContext(
        rive::gpu::RenderContextMetalImpl::MakeContext(
            (__bridge id<MTLDevice>)gpu));
}

void destroyRiveRendererContext(void* contextPtr)
{
    RiveNativeRendererContext* context = (RiveNativeRendererContext*)contextPtr;
    if (context == nullptr)
    {
        return;
    }
    context->unref();
}

PLUGIN_API void* factoryFromRiveRendererContext(void* context)
{
    if (context == nullptr)
    {
        return nullptr;
    }
    return ((RiveNativeRendererContext*)context)->actual.get();
}

PLUGIN_API void* createRiveRenderer(void* textureRegistry,
                                    void* riveRenderContext,
                                    void* nativeRenderTexture,
                                    void* queue,
                                    ReadWriteRing* ring,
                                    void* texture0,
                                    void* texture1,
                                    void* texture2,
                                    uint32_t width,
                                    uint32_t height)
{
    std::unique_lock<std::mutex> lock(g_mutex);
    MetalTextureRenderer* context =
        new MetalTextureRenderer(nativeRenderTexture,
                                 textureRegistry,
                                 (RiveNativeRendererContext*)riveRenderContext,
                                 (__bridge id<MTLCommandQueue>)queue,
                                 ring,
                                 (__bridge id<MTLTexture>)texture0,
                                 (__bridge id<MTLTexture>)texture1,
                                 (__bridge id<MTLTexture>)texture2,
                                 width,
                                 height);
    return context;
}

void destroyRiveRenderer(void* renderer)
{
    if (renderer == nullptr)
    {
        return;
    }
    MetalTextureRenderer* pls = static_cast<MetalTextureRenderer*>(renderer);
    delete pls;
}

EXPORT void* nativeTexture(MetalTextureRenderer* renderer)
{
    return (__bridge void*)renderer->currentTargetTexture();
}

EXPORT rive::Renderer* makeRenderer(MetalTextureRenderer* renderer)
{
    if (renderer == nullptr)
    {
        return nullptr;
    }
    return renderer->renderer();
}

void riveLock() { g_mutex.lock(); }
void riveUnlock() { g_mutex.unlock(); }

EXPORT bool clear(MetalTextureRenderer* renderer, bool clear, uint32_t color)
{
    if (renderer == nullptr)
    {
        return false;
    }
    renderer->begin(clear, color);
    return true;
}

EXPORT bool flush(MetalTextureRenderer* renderer, float devicePixelRatio)
{
    if (renderer == nullptr)
    {
        return false;
    }
    renderer->end(devicePixelRatio);
    return true;
}

id<MTLDevice> _metalDevice;
id<MTLCommandQueue> _metalCommandQueue;
void setGPU(void* gpu, void* queue)
{
    _metalDevice = (__bridge id<MTLDevice>)gpu;
    _metalCommandQueue = (__bridge id<MTLCommandQueue>)queue;
}

EXPORT void* getGPU() { return (__bridge void*)_metalDevice; }

EXPORT void* getQueue() { return (__bridge void*)_metalCommandQueue; }
