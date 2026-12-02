#include "optimizer.h"
#include "gpu.h"
#include <d3d11.h>
#include <dxgi.h>
#include <d3dcompiler.h>
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "dxguid.lib")

#define DROP(type, ptr)                                                                                      \
    do {                                                                                                     \
        if (ptr) {                                                                                           \
            type##_Release(ptr);                                                                             \
            ptr = NULL;                                                                                      \
        }                                                                                                    \
    } while (0)

typedef struct {
    ID3D11RenderTargetView *target;
    IDXGISurface1 *surface;
    UINT width, height;
} Canvas;
typedef struct {
    RECT bounds;
    HFONT font;
    COLORREF color;
    UINT flags;
    wchar_t *text;
} Label;
// Separate surfaces avoid copying the entire dashboard for small owner-drawn controls.
static Canvas surfaces[2], *current;
static Label labels[48];
static size_t labelCount;
static ID3D11Device *device;
static ID3D11DeviceContext *context;
static ID3D11VertexShader *vertex;
static ID3D11PixelShader *pixel;
static ID3D11Buffer *constants;
static ID3D11BlendState *blend;
static RECT frame;
static HDC destination;
static HRESULT frameResult;
static BOOL disabled, reported;
static wchar_t adapterName[128];

static void free_canvas(Canvas *c) {
    DROP(ID3D11RenderTargetView, c->target);
    DROP(IDXGISurface1, c->surface);
    c->width = c->height = 0;
}
static void clear_labels(void) {
    for (size_t i = 0; i < labelCount; ++i)
        free(labels[i].text);
    labelCount = 0;
}
static void draw_labels(HDC dc) {
    if (!labelCount)
        return;
    int saved = SaveDC(dc);
    SetBkMode(dc, TRANSPARENT);
    for (size_t i = 0; i < labelCount; ++i) {
        Label *label = &labels[i];
        SelectObject(dc, label->font);
        SetTextColor(dc, label->color);
        DrawTextW(dc, label->text, -1, &label->bounds, label->flags);
    }
    if (saved)
        RestoreDC(dc, saved);
    clear_labels();
}
void gpu_close(void) {
    destination = NULL;
    current = NULL;
    if (context)
        ID3D11DeviceContext_ClearState(context);
    clear_labels();
    for (unsigned i = 0; i < COUNT(surfaces); ++i)
        free_canvas(&surfaces[i]);
    DROP(ID3D11BlendState, blend);
    DROP(ID3D11Buffer, constants);
    DROP(ID3D11PixelShader, pixel);
    DROP(ID3D11VertexShader, vertex);
    DROP(ID3D11DeviceContext, context);
    DROP(ID3D11Device, device);
}
static BOOL fallback(HRESULT hr) {
    say(tr(L"renderSoftware"), (DWORD)hr);
    gpu_close();
    disabled = TRUE; // Retry hardware on the next application launch, never in a paint loop.
    return FALSE;
}
static HRESULT load_shaders(void) {
    HRSRC res = FindResourceW(NULL, MAKEINTRESOURCEW(103), RT_RCDATA);
    if (!res)
        return HRESULT_FROM_WIN32(ERROR_RESOURCE_DATA_NOT_FOUND);
    const void *source = LockResource(LoadResource(NULL, res));
    DWORD size = SizeofResource(NULL, res);
    if (!source || !size)
        return E_FAIL;
    HMODULE compiler = LoadLibraryExW(L"d3dcompiler_47.dll", NULL, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!compiler)
        return HRESULT_FROM_WIN32(GetLastError());
    pD3DCompile compile = (pD3DCompile)(void *)GetProcAddress(compiler, "D3DCompile");
    ID3DBlob *code = NULL;
    HRESULT hr = compile ? compile(source, size, NULL, NULL, NULL, "vertexMain", "vs_4_0",
                                   D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, &code, NULL)
                         : E_NOINTERFACE;
    if (SUCCEEDED(hr))
        hr = ID3D11Device_CreateVertexShader(device, ID3D10Blob_GetBufferPointer(code),
                                             ID3D10Blob_GetBufferSize(code), NULL, &vertex);
    DROP(ID3D10Blob, code);
    if (SUCCEEDED(hr))
        hr = compile(source, size, NULL, NULL, NULL, "pixelMain", "ps_4_0", D3DCOMPILE_OPTIMIZATION_LEVEL3, 0,
                     &code, NULL);
    if (SUCCEEDED(hr))
        hr = ID3D11Device_CreatePixelShader(device, ID3D10Blob_GetBufferPointer(code),
                                            ID3D10Blob_GetBufferSize(code), NULL, &pixel);
    DROP(ID3D10Blob, code);
    FreeLibrary(compiler);
    return hr;
}
typedef struct {
    float bounds[4], ink[4], viewport[2], radius, padding;
} Parameters;
static HRESULT identify_adapter(void) {
    IDXGIDevice *dxgi = NULL;
    IDXGIAdapter *adapter = NULL;
    IDXGIAdapter1 *adapter1 = NULL;
    DXGI_ADAPTER_DESC1 desc;
    HRESULT hr = ID3D11Device_QueryInterface(device, &IID_IDXGIDevice, (void **)&dxgi);
    if (SUCCEEDED(hr))
        hr = IDXGIDevice_GetAdapter(dxgi, &adapter);
    if (SUCCEEDED(hr))
        hr = IDXGIAdapter_QueryInterface(adapter, &IID_IDXGIAdapter1, (void **)&adapter1);
    if (SUCCEEDED(hr))
        hr = IDXGIAdapter1_GetDesc1(adapter1, &desc);
    if (SUCCEEDED(hr)) {
        if (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)
            hr = DXGI_ERROR_UNSUPPORTED;
        else
            StringCchCopyW(adapterName, COUNT(adapterName), desc.Description);
    }
    DROP(IDXGIAdapter1, adapter1);
    DROP(IDXGIAdapter, adapter);
    DROP(IDXGIDevice, dxgi);
    return hr;
}
static HRESULT initialize(void) {
    D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0};
    HRESULT hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
                                   levels, COUNT(levels), D3D11_SDK_VERSION, &device, NULL, &context);
    if (SUCCEEDED(hr))
        hr = identify_adapter();
    if (SUCCEEDED(hr))
        hr = load_shaders();
    D3D11_BUFFER_DESC buf = {0};
    buf.ByteWidth = sizeof(Parameters);
    buf.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
    if (SUCCEEDED(hr))
        hr = ID3D11Device_CreateBuffer(device, &buf, NULL, &constants);
    D3D11_BLEND_DESC desc = {0};
    desc.RenderTarget[0] = (D3D11_RENDER_TARGET_BLEND_DESC){TRUE,
                                                            D3D11_BLEND_SRC_ALPHA,
                                                            D3D11_BLEND_INV_SRC_ALPHA,
                                                            D3D11_BLEND_OP_ADD,
                                                            D3D11_BLEND_ONE,
                                                            D3D11_BLEND_INV_SRC_ALPHA,
                                                            D3D11_BLEND_OP_ADD,
                                                            D3D11_COLOR_WRITE_ENABLE_ALL};
    if (SUCCEEDED(hr))
        hr = ID3D11Device_CreateBlendState(device, &desc, &blend);
    if (FAILED(hr))
        return hr;
    ID3D11DeviceContext_IASetPrimitiveTopology(context, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP);
    ID3D11DeviceContext_VSSetShader(context, vertex, NULL, 0);
    ID3D11DeviceContext_PSSetShader(context, pixel, NULL, 0);
    ID3D11DeviceContext_VSSetConstantBuffers(context, 0, 1, &constants);
    ID3D11DeviceContext_PSSetConstantBuffers(context, 0, 1, &constants);
    ID3D11DeviceContext_OMSetBlendState(context, blend, NULL, ~0u);
    return S_OK;
}
static HRESULT size_canvas(Canvas *c, UINT width, UINT height) {
    if (c->width >= width && c->height >= height)
        return S_OK;
    width = max(width, c->width);
    height = max(height, c->height);
    free_canvas(c);
    D3D11_TEXTURE2D_DESC desc = {0};
    desc.Width = width;
    desc.Height = height;
    desc.MipLevels = desc.ArraySize = 1;
    desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.BindFlags = D3D11_BIND_RENDER_TARGET;
    desc.MiscFlags = D3D11_RESOURCE_MISC_GDI_COMPATIBLE;
    ID3D11Texture2D *texture = NULL;
    HRESULT hr = ID3D11Device_CreateTexture2D(device, &desc, NULL, &texture);
    if (SUCCEEDED(hr))
        hr = ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource *)texture, NULL, &c->target);
    if (SUCCEEDED(hr))
        hr = ID3D11Texture2D_QueryInterface(texture, &IID_IDXGISurface1, (void **)&c->surface);
    DROP(ID3D11Texture2D, texture);
    if (SUCCEEDED(hr)) {
        c->width = width;
        c->height = height;
    }
    return hr;
}
BOOL gpu_begin(HDC dc, RECT area) {
    int w = area.right - area.left, h = area.bottom - area.top;
    if (disabled || destination || !dc || w <= 0 || h <= 0 || GetDeviceCaps(dc, TECHNOLOGY) != DT_RASDISPLAY)
        return FALSE;
    HRESULT hr = device ? S_OK : initialize();
    current = &surfaces[h > 180];
    if (SUCCEEDED(hr))
        hr = size_canvas(current, w, h);
    if (FAILED(hr))
        return fallback(hr);
    frame = area;
    destination = dc;
    frameResult = S_OK;
    D3D11_VIEWPORT viewport = {0, 0, (float)w, (float)h, 0, 1};
    ID3D11DeviceContext_RSSetViewports(context, 1, &viewport);
    ID3D11DeviceContext_OMSetRenderTargets(context, 1, &current->target, NULL);
    return TRUE;
}
// Draw text only on the destination DC, so the system font rasterizer sees the actual
// background and pixel order. Preserve paint order if a later shape overlaps a label:
// present the GPU-drawn prefix, then let the native painter finish this item.
BOOL gpu_fill(HDC dc, RECT r, COLORREF color, int diameter) {
    if (!destination || dc != destination)
        return FALSE;
    if (FAILED(frameResult) || IsRectEmpty(&r))
        return TRUE;
    for (size_t i = 0; i < labelCount; ++i) {
        RECT overlap;
        if (IntersectRect(&overlap, &r, &labels[i].bounds)) {
            gpu_finish();
            return FALSE;
        }
    }
    int w = r.right - r.left, h = r.bottom - r.top;
    Parameters p = {{(float)(r.left - frame.left), (float)(r.top - frame.top), (float)w, (float)h},
                    {GetRValue(color) / 255.f, GetGValue(color) / 255.f, GetBValue(color) / 255.f, 1.f},
                    {(float)(frame.right - frame.left), (float)(frame.bottom - frame.top)},
                    min(diameter, min(w, h)) * 0.5f,
                    0};
    ID3D11DeviceContext_UpdateSubresource(context, (ID3D11Resource *)constants, 0, NULL, &p, 0, 0);
    ID3D11DeviceContext_Draw(context, 4, 0);
    return TRUE;
}
BOOL gpu_label(HDC dc, RECT r, const wchar_t *s, HFONT font, COLORREF color, UINT flags) {
    if (!destination || dc != destination)
        return FALSE;
    if (FAILED(frameResult) || !s || !*s || IsRectEmpty(&r))
        return TRUE;
    if (labelCount == COUNT(labels)) {
        gpu_finish();
        return FALSE;
    }
    wchar_t *copy = _wcsdup(s);
    if (!copy) {
        frameResult = E_OUTOFMEMORY;
        return TRUE;
    }
    labels[labelCount++] = (Label){r, font, color, flags, copy};
    return TRUE;
}
BOOL gpu_finish(void) {
    if (!destination)
        return !disabled;
    HRESULT hr = frameResult;
    ID3D11DeviceContext_OMSetRenderTargets(context, 0, NULL, NULL);
    HDC source = NULL;
    if (SUCCEEDED(hr))
        hr = IDXGISurface1_GetDC(current->surface, FALSE, &source);
    if (SUCCEEDED(hr)) {
        BOOL copied = BitBlt(destination, frame.left, frame.top, frame.right - frame.left,
                             frame.bottom - frame.top, source, 0, 0, SRCCOPY);
        RECT unchanged = {0};
        hr = IDXGISurface1_ReleaseDC(current->surface, &unchanged);
        if (!copied && SUCCEEDED(hr))
            hr = E_FAIL;
    }
    if (SUCCEEDED(hr))
        hr = ID3D11Device_GetDeviceRemovedReason(device);
    if (FAILED(hr))
        return fallback(hr);
    draw_labels(destination);
    destination = NULL;
    if (!reported) {
        say(tr(L"renderHardware"), adapterName);
        reported = TRUE;
    }
    return TRUE;
}
