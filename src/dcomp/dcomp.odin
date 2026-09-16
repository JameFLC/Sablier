// DirectComposition bindings for Odin.
//
// Follows the binding conventions used by vendor:directx/dxgi:
//   - Each COM interface is a `#raw_union` of its base (`#subtype`) and a
//     `using` pointer to its own vtable. This gives implicit upcasting on
//     procedure arguments and `obj->Method(...)` call syntax.
//   - Each vtable `using`-embeds its base vtable by value.
//   - Interface UUIDs are package-level *variables* (so they can be addressed).
//
// C++ overloads (e.g. `SetOffsetX(float)` / `SetOffsetX(IDCompositionAnimation*)`)
// are disambiguated with a suffix. THE VTABLE ORDER IS THE ABI -- do not reorder
// fields, and add new methods only at the end of the derived vtable.
package dcomp

import "vendor:directx/dxgi"
import win32 "core:sys/windows"

when ODIN_OS != .Windows {
	#panic("package dcomp is Windows-only")
}

foreign import dcomp_lib "system:dcomp.lib"

// ---------------------------------------------------------------------------
// Type aliases
// ---------------------------------------------------------------------------

IUnknown        :: win32.IUnknown
IUnknown_VTable :: win32.IUnknown_VTable
GUID            :: win32.GUID
IID             :: win32.IID
HRESULT         :: win32.HRESULT
HWND            :: win32.HWND
HANDLE          :: win32.HANDLE
BOOL            :: win32.BOOL
RECT            :: win32.RECT
POINT           :: win32.POINT

// D2D types used by dcomp.h. Passed as `const T&` in C++, i.e. by pointer in the ABI.
RECT_F :: struct {
	left, top, right, bottom: f32,
}

COLOR_F :: struct {
	r, g, b, a: f32,
}

MATRIX_3X2_F :: struct {
	_11, _12: f32,
	_21, _22: f32,
	_31, _32: f32,
}

MATRIX_4X4_F :: struct {
	_11, _12, _13, _14: f32,
	_21, _22, _23, _24: f32,
	_31, _32, _33, _34: f32,
	_41, _42, _43, _44: f32,
}

// ---------------------------------------------------------------------------
// Enums & structs
// ---------------------------------------------------------------------------

// All `INHERIT` members are 0xFFFFFFFF in the header; the backing type is a
// signed int in the ABI, so they are -1 here.

BITMAP_INTERPOLATION_MODE :: enum i32 {
	NEAREST_NEIGHBOR = 0,
	LINEAR           = 1,
	INHERIT          = -1,
}

BORDER_MODE :: enum i32 {
	SOFT    = 0,
	HARD    = 1,
	INHERIT = -1,
}

COMPOSITE_MODE :: enum i32 {
	SOURCE_OVER        = 0,
	DESTINATION_INVERT = 1,
	MIN_BLEND          = 2,
	INHERIT            = -1,
}

BACKFACE_VISIBILITY :: enum i32 {
	VISIBLE = 0,
	HIDDEN  = 1,
	INHERIT = -1,
}

OPACITY_MODE :: enum i32 {
	LAYER    = 0,
	MULTIPLY = 1,
	INHERIT  = -1,
}

DEPTH_MODE :: enum i32 {
	TREE    = 0,
	SPATIAL = 1,
	SORTED  = 3,
	INHERIT = -1,
}

FRAME_STATISTICS :: struct {
	lastFrameTime:          i64, // LARGE_INTEGER
	currentCompositionRate: dxgi.RATIONAL,
	currentTime:            i64,
	timeFrequency:          i64,
	nextEstimatedFrameTime: i64,
}

// Flags for IFilterEffect.SetInput
EFFECT_INPUT_FLAG_NONE :: u32(0)

// ---------------------------------------------------------------------------
// Free functions (dcomp.lib)
// ---------------------------------------------------------------------------

@(default_calling_convention = "system")
foreign dcomp_lib {
	// `dxgiDevice` must be an IDXGIDevice from the D3D device you will render with.
	// `iid` is typically IDevice_UUID; the returned object is AddRef'd -- you own it.
	@(link_name = "DCompositionCreateDevice")
	CreateDevice :: proc(dxgiDevice: ^dxgi.IDevice, iid: ^IID, dcompositionDevice: ^rawptr) -> HRESULT ---

	// Accepts an IDXGIDevice *or* an ID2D1Device. Use with IDevice2 / IDesktopDevice.
	@(link_name = "DCompositionCreateDevice2")
	CreateDevice2 :: proc(renderingDevice: ^IUnknown, iid: ^IID, dcompositionDevice: ^rawptr) -> HRESULT ---

	// Use with IDevice3 (filter effects).
	@(link_name = "DCompositionCreateDevice3")
	CreateDevice3 :: proc(renderingDevice: ^IUnknown, iid: ^IID, dcompositionDevice: ^rawptr) -> HRESULT ---

	@(link_name = "DCompositionCreateSurfaceHandle")
	CreateSurfaceHandle :: proc(desiredAccess: u32, securityAttributes: ^win32.SECURITY_ATTRIBUTES, surfaceHandle: ^HANDLE) -> HRESULT ---

	@(link_name = "DCompositionAttachMouseWheelToHwnd")
	AttachMouseWheelToHwnd :: proc(visual: ^IVisual, hwnd: HWND, enable: BOOL) -> HRESULT ---

	@(link_name = "DCompositionAttachMouseDragToHwnd")
	AttachMouseDragToHwnd :: proc(visual: ^IVisual, hwnd: HWND, enable: BOOL) -> HRESULT ---

	// Windows 10 1809+. Lets you pace a render thread off the compositor clock
	// instead of the swapchain -- useful for a decoupled UI thread.
	@(link_name = "DCompositionBoostCompositorClock")
	BoostCompositorClock :: proc(enable: BOOL) -> HRESULT ---

	@(link_name = "DCompositionWaitForCompositorClock")
	WaitForCompositorClock :: proc(count: u32, handles: [^]HANDLE, timeoutInMs: u32) -> u32 ---
}

// ---------------------------------------------------------------------------
// IDCompositionDevice
// ---------------------------------------------------------------------------

IDevice_UUID_STRING :: "C37EA93A-E7AA-450D-B16F-9746CB0407F3"
IDevice_UUID := &IID{0xC37EA93A, 0xE7AA, 0x450D, {0xB1, 0x6F, 0x97, 0x46, 0xCB, 0x04, 0x07, 0xF3}}

IDevice :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using idevice_vtable: ^IDevice_VTable,
}

IDevice_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	Commit:                  proc "system" (this: ^IDevice) -> HRESULT,
	WaitForCommitCompletion: proc "system" (this: ^IDevice) -> HRESULT,
	GetFrameStatistics:      proc "system" (this: ^IDevice, statistics: ^FRAME_STATISTICS) -> HRESULT,
	CreateTargetForHwnd:     proc "system" (this: ^IDevice, hwnd: HWND, topmost: BOOL, target: ^^ITarget) -> HRESULT,
	CreateVisual:            proc "system" (this: ^IDevice, visual: ^^IVisual) -> HRESULT,
	CreateSurface:           proc "system" (this: ^IDevice, width, height: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, surface: ^^ISurface) -> HRESULT,
	CreateVirtualSurface:    proc "system" (this: ^IDevice, initialWidth, initialHeight: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, virtualSurface: ^^IVirtualSurface) -> HRESULT,
	CreateSurfaceFromHandle: proc "system" (this: ^IDevice, handle: HANDLE, surface: ^^IUnknown) -> HRESULT,
	CreateSurfaceFromHwnd:   proc "system" (this: ^IDevice, hwnd: HWND, surface: ^^IUnknown) -> HRESULT,
	CreateTranslateTransform: proc "system" (this: ^IDevice, translateTransform: ^^ITranslateTransform) -> HRESULT,
	CreateScaleTransform:     proc "system" (this: ^IDevice, scaleTransform: ^^IScaleTransform) -> HRESULT,
	CreateRotateTransform:    proc "system" (this: ^IDevice, rotateTransform: ^^IRotateTransform) -> HRESULT,
	CreateSkewTransform:      proc "system" (this: ^IDevice, skewTransform: ^^ISkewTransform) -> HRESULT,
	CreateMatrixTransform:    proc "system" (this: ^IDevice, matrixTransform: ^^IMatrixTransform) -> HRESULT,
	CreateTransformGroup:     proc "system" (this: ^IDevice, transforms: [^]^ITransform, elements: u32, transformGroup: ^^ITransform) -> HRESULT,
	CreateTranslateTransform3D: proc "system" (this: ^IDevice, translateTransform3D: ^^ITranslateTransform3D) -> HRESULT,
	CreateScaleTransform3D:     proc "system" (this: ^IDevice, scaleTransform3D: ^^IScaleTransform3D) -> HRESULT,
	CreateRotateTransform3D:    proc "system" (this: ^IDevice, rotateTransform3D: ^^IRotateTransform3D) -> HRESULT,
	CreateMatrixTransform3D:    proc "system" (this: ^IDevice, matrixTransform3D: ^^IMatrixTransform3D) -> HRESULT,
	CreateTransform3DGroup:     proc "system" (this: ^IDevice, transforms3D: [^]^ITransform3D, elements: u32, transform3DGroup: ^^ITransform3D) -> HRESULT,
	CreateEffectGroup:          proc "system" (this: ^IDevice, effectGroup: ^^IEffectGroup) -> HRESULT,
	CreateRectangleClip:        proc "system" (this: ^IDevice, clip: ^^IRectangleClip) -> HRESULT,
	CreateAnimation:            proc "system" (this: ^IDevice, animation: ^^IAnimation) -> HRESULT,
	CheckDeviceState:           proc "system" (this: ^IDevice, pfValid: ^BOOL) -> HRESULT,
}

// ---------------------------------------------------------------------------
// IDCompositionDevice2 / IDCompositionDesktopDevice / IDCompositionDevice3
// NOTE: IDevice2 does NOT derive from IDevice. Separate hierarchy.
// ---------------------------------------------------------------------------

IDevice2_UUID_STRING :: "75F6468D-1B8E-447C-9BC6-75FEA80B5B25"
IDevice2_UUID := &IID{0x75F6468D, 0x1B8E, 0x447C, {0x9B, 0xC6, 0x75, 0xFE, 0xA8, 0x0B, 0x5B, 0x25}}

IDevice2 :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using idevice2_vtable: ^IDevice2_VTable,
}

IDevice2_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	Commit:                  proc "system" (this: ^IDevice2) -> HRESULT,
	WaitForCommitCompletion: proc "system" (this: ^IDevice2) -> HRESULT,
	GetFrameStatistics:      proc "system" (this: ^IDevice2, statistics: ^FRAME_STATISTICS) -> HRESULT,
	CreateVisual:            proc "system" (this: ^IDevice2, visual: ^^IVisual2) -> HRESULT,
	CreateSurfaceFactory:    proc "system" (this: ^IDevice2, renderingDevice: ^IUnknown, surfaceFactory: ^^ISurfaceFactory) -> HRESULT,
	CreateSurface:           proc "system" (this: ^IDevice2, width, height: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, surface: ^^ISurface) -> HRESULT,
	CreateVirtualSurface:    proc "system" (this: ^IDevice2, initialWidth, initialHeight: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, virtualSurface: ^^IVirtualSurface) -> HRESULT,
	CreateTranslateTransform: proc "system" (this: ^IDevice2, translateTransform: ^^ITranslateTransform) -> HRESULT,
	CreateScaleTransform:     proc "system" (this: ^IDevice2, scaleTransform: ^^IScaleTransform) -> HRESULT,
	CreateRotateTransform:    proc "system" (this: ^IDevice2, rotateTransform: ^^IRotateTransform) -> HRESULT,
	CreateSkewTransform:      proc "system" (this: ^IDevice2, skewTransform: ^^ISkewTransform) -> HRESULT,
	CreateMatrixTransform:    proc "system" (this: ^IDevice2, matrixTransform: ^^IMatrixTransform) -> HRESULT,
	CreateTransformGroup:     proc "system" (this: ^IDevice2, transforms: [^]^ITransform, elements: u32, transformGroup: ^^ITransform) -> HRESULT,
	CreateTranslateTransform3D: proc "system" (this: ^IDevice2, translateTransform3D: ^^ITranslateTransform3D) -> HRESULT,
	CreateScaleTransform3D:     proc "system" (this: ^IDevice2, scaleTransform3D: ^^IScaleTransform3D) -> HRESULT,
	CreateRotateTransform3D:    proc "system" (this: ^IDevice2, rotateTransform3D: ^^IRotateTransform3D) -> HRESULT,
	CreateMatrixTransform3D:    proc "system" (this: ^IDevice2, matrixTransform3D: ^^IMatrixTransform3D) -> HRESULT,
	CreateTransform3DGroup:     proc "system" (this: ^IDevice2, transforms3D: [^]^ITransform3D, elements: u32, transform3DGroup: ^^ITransform3D) -> HRESULT,
	CreateEffectGroup:          proc "system" (this: ^IDevice2, effectGroup: ^^IEffectGroup) -> HRESULT,
	CreateRectangleClip:        proc "system" (this: ^IDevice2, clip: ^^IRectangleClip) -> HRESULT,
	CreateAnimation:            proc "system" (this: ^IDevice2, animation: ^^IAnimation) -> HRESULT,
}

IDesktopDevice_UUID_STRING :: "5F4633FE-1E08-4CB8-8C75-CE24333F5602"
IDesktopDevice_UUID := &IID{0x5F4633FE, 0x1E08, 0x4CB8, {0x8C, 0x75, 0xCE, 0x24, 0x33, 0x3F, 0x56, 0x02}}

IDesktopDevice :: struct #raw_union {
	#subtype idevice2: IDevice2,
	using idesktopdevice_vtable: ^IDesktopDevice_VTable,
}

IDesktopDevice_VTable :: struct {
	using idevice2_vtable: IDevice2_VTable,
	CreateTargetForHwnd:     proc "system" (this: ^IDesktopDevice, hwnd: HWND, topmost: BOOL, target: ^^ITarget) -> HRESULT,
	CreateSurfaceFromHandle: proc "system" (this: ^IDesktopDevice, handle: HANDLE, surface: ^^IUnknown) -> HRESULT,
	CreateSurfaceFromHwnd:   proc "system" (this: ^IDesktopDevice, hwnd: HWND, surface: ^^IUnknown) -> HRESULT,
}

IDevice3_UUID_STRING :: "0987CB06-F916-48BF-8D35-CE7641781BD9"
IDevice3_UUID := &IID{0x0987CB06, 0xF916, 0x48BF, {0x8D, 0x35, 0xCE, 0x76, 0x41, 0x78, 0x1B, 0xD9}}

IDevice3 :: struct #raw_union {
	#subtype idevice2: IDevice2,
	using idevice3_vtable: ^IDevice3_VTable,
}

IDevice3_VTable :: struct {
	using idevice2_vtable: IDevice2_VTable,
	CreateGaussianBlurEffect:         proc "system" (this: ^IDevice3, gaussianBlurEffect: ^^IGaussianBlurEffect) -> HRESULT,
	CreateBrightnessEffect:           proc "system" (this: ^IDevice3, brightnessEffect: ^^IBrightnessEffect) -> HRESULT,
	CreateColorMatrixEffect:          proc "system" (this: ^IDevice3, colorMatrixEffect: ^^IColorMatrixEffect) -> HRESULT,
	CreateShadowEffect:               proc "system" (this: ^IDevice3, shadowEffect: ^^IShadowEffect) -> HRESULT,
	CreateHueRotationEffect:          proc "system" (this: ^IDevice3, hueRotationEffect: ^^IHueRotationEffect) -> HRESULT,
	CreateSaturationEffect:           proc "system" (this: ^IDevice3, saturationEffect: ^^ISaturationEffect) -> HRESULT,
	CreateTurbulenceEffect:           proc "system" (this: ^IDevice3, turbulenceEffect: ^^ITurbulenceEffect) -> HRESULT,
	CreateLinearTransferEffect:       proc "system" (this: ^IDevice3, linearTransferEffect: ^^ILinearTransferEffect) -> HRESULT,
	CreateTableTransferEffect:        proc "system" (this: ^IDevice3, tableTransferEffect: ^^ITableTransferEffect) -> HRESULT,
	CreateCompositeEffect:            proc "system" (this: ^IDevice3, compositeEffect: ^^ICompositeEffect) -> HRESULT,
	CreateBlendEffect:                proc "system" (this: ^IDevice3, blendEffect: ^^IBlendEffect) -> HRESULT,
	CreateArithmeticCompositeEffect:  proc "system" (this: ^IDevice3, arithmeticCompositeEffect: ^^IArithmeticCompositeEffect) -> HRESULT,
	CreateAffineTransform2DEffect:    proc "system" (this: ^IDevice3, affineTransform2dEffect: ^^IAffineTransform2DEffect) -> HRESULT,
}

// ---------------------------------------------------------------------------
// IDCompositionTarget
// ---------------------------------------------------------------------------

ITarget_UUID_STRING :: "eacdd04c-117e-4e17-88f4-d1b12b0e3d89"
ITarget_UUID := &IID{0xeacdd04c, 0x117e, 0x4e17, {0x88, 0xf4, 0xd1, 0xb1, 0x2b, 0x0e, 0x3d, 0x89}}

ITarget :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using itarget_vtable: ^ITarget_VTable,
}

ITarget_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	SetRoot: proc "system" (this: ^ITarget, visual: ^IVisual) -> HRESULT,
}

// ---------------------------------------------------------------------------
// IDCompositionVisual / Visual2 / VisualDebug / Visual3
// ---------------------------------------------------------------------------

IVisual_UUID_STRING :: "4d93059d-097b-4651-9a60-f0f25116e2f3"
IVisual_UUID := &IID{0x4d93059d, 0x097b, 0x4651, {0x9a, 0x60, 0xf0, 0xf2, 0x51, 0x16, 0xe2, 0xf3}}

IVisual :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using ivisual_vtable: ^IVisual_VTable,
}

IVisual_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	SetOffsetX_Animation:      proc "system" (this: ^IVisual, animation: ^IAnimation) -> HRESULT,
	SetOffsetX:                proc "system" (this: ^IVisual, offsetX: f32) -> HRESULT,
	SetOffsetY_Animation:      proc "system" (this: ^IVisual, animation: ^IAnimation) -> HRESULT,
	SetOffsetY:                proc "system" (this: ^IVisual, offsetY: f32) -> HRESULT,
	SetTransform:              proc "system" (this: ^IVisual, transform: ^ITransform) -> HRESULT,
	SetTransform_Matrix:       proc "system" (this: ^IVisual, mat: ^MATRIX_3X2_F) -> HRESULT,
	SetTransformParent:        proc "system" (this: ^IVisual, visual: ^IVisual) -> HRESULT,
	SetEffect:                 proc "system" (this: ^IVisual, effect: ^IEffect) -> HRESULT,
	SetBitmapInterpolationMode: proc "system" (this: ^IVisual, interpolationMode: BITMAP_INTERPOLATION_MODE) -> HRESULT,
	SetBorderMode:             proc "system" (this: ^IVisual, borderMode: BORDER_MODE) -> HRESULT,
	SetClip:                   proc "system" (this: ^IVisual, clip: ^IClip) -> HRESULT,
	SetClip_Rect:              proc "system" (this: ^IVisual, rect: ^RECT_F) -> HRESULT,
	// `content` may be an IDXGISwapChain, an ISurface, or an IVirtualSurface.
	SetContent:                proc "system" (this: ^IVisual, content: ^IUnknown) -> HRESULT,
	AddVisual:                 proc "system" (this: ^IVisual, visual: ^IVisual, insertAbove: BOOL, referenceVisual: ^IVisual) -> HRESULT,
	RemoveVisual:              proc "system" (this: ^IVisual, visual: ^IVisual) -> HRESULT,
	RemoveAllVisuals:          proc "system" (this: ^IVisual) -> HRESULT,
	SetCompositeMode:          proc "system" (this: ^IVisual, compositeMode: COMPOSITE_MODE) -> HRESULT,
}

IVisual2_UUID_STRING :: "E8DE1639-4331-4B26-BC5F-6A321D347A85"
IVisual2_UUID := &IID{0xE8DE1639, 0x4331, 0x4B26, {0xBC, 0x5F, 0x6A, 0x32, 0x1D, 0x34, 0x7A, 0x85}}

IVisual2 :: struct #raw_union {
	#subtype ivisual: IVisual,
	using ivisual2_vtable: ^IVisual2_VTable,
}

IVisual2_VTable :: struct {
	using ivisual_vtable: IVisual_VTable,
	SetOpacityMode:        proc "system" (this: ^IVisual2, mode: OPACITY_MODE) -> HRESULT,
	SetBackFaceVisibility: proc "system" (this: ^IVisual2, visibility: BACKFACE_VISIBILITY) -> HRESULT,
}

IVisualDebug_UUID_STRING :: "fed2b808-5eb4-43a0-aea3-35f65280f91b"
IVisualDebug_UUID := &IID{0xfed2b808, 0x5eb4, 0x43a0, {0xae, 0xa3, 0x35, 0xf6, 0x52, 0x80, 0xf9, 0x1b}}

IVisualDebug :: struct #raw_union {
	#subtype ivisual2: IVisual2,
	using ivisualdebug_vtable: ^IVisualDebug_VTable,
}

IVisualDebug_VTable :: struct {
	using ivisual2_vtable: IVisual2_VTable,
	EnableHeatMap:        proc "system" (this: ^IVisualDebug, color: ^COLOR_F) -> HRESULT,
	DisableHeatMap:       proc "system" (this: ^IVisualDebug) -> HRESULT,
	EnableRedrawRegions:  proc "system" (this: ^IVisualDebug) -> HRESULT,
	DisableRedrawRegions: proc "system" (this: ^IVisualDebug) -> HRESULT,
}

IVisual3_UUID_STRING :: "2775F462-B6C1-4015-B0BE-B3E7D6A4976D"
IVisual3_UUID := &IID{0x2775F462, 0xB6C1, 0x4015, {0xB0, 0xBE, 0xB3, 0xE7, 0xD6, 0xA4, 0x97, 0x6D}}

IVisual3 :: struct #raw_union {
	#subtype ivisualdebug: IVisualDebug,
	using ivisual3_vtable: ^IVisual3_VTable,
}

// `SetTransform` from IVisual_VTable would collide, so the 3D overloads are
// renamed. They occupy their own slots at the end of the vtable regardless.
IVisual3_VTable :: struct {
	using ivisualdebug_vtable: IVisualDebug_VTable,
	SetDepthMode:            proc "system" (this: ^IVisual3, mode: DEPTH_MODE) -> HRESULT,
	SetOffsetZ_Animation:    proc "system" (this: ^IVisual3, animation: ^IAnimation) -> HRESULT,
	SetOffsetZ:              proc "system" (this: ^IVisual3, offsetZ: f32) -> HRESULT,
	SetOpacity_Animation:    proc "system" (this: ^IVisual3, animation: ^IAnimation) -> HRESULT,
	SetOpacity:              proc "system" (this: ^IVisual3, opacity: f32) -> HRESULT,
	SetTransform3D:          proc "system" (this: ^IVisual3, transform: ^ITransform3D) -> HRESULT,
	SetTransform3D_Matrix:   proc "system" (this: ^IVisual3, mat: ^MATRIX_4X4_F) -> HRESULT,
	SetVisible:              proc "system" (this: ^IVisual3, visible: BOOL) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

ISurface_UUID_STRING :: "BB8A4953-2C99-4F5A-96F5-4819027FA3AC"
ISurface_UUID := &IID{0xBB8A4953, 0x2C99, 0x4F5A, {0x96, 0xF5, 0x48, 0x19, 0x02, 0x7F, 0xA3, 0xAC}}

ISurface :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using isurface_vtable: ^ISurface_VTable,
}

ISurface_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	// `iid` is usually ID3D11Texture2D or ID2D1DeviceContext. The returned texture
	// is a tile in a shared atlas -- you MUST offset all drawing by `updateOffset`.
	BeginDraw:   proc "system" (this: ^ISurface, updateRect: ^RECT, iid: ^IID, updateObject: ^rawptr, updateOffset: ^POINT) -> HRESULT,
	EndDraw:     proc "system" (this: ^ISurface) -> HRESULT,
	SuspendDraw: proc "system" (this: ^ISurface) -> HRESULT,
	ResumeDraw:  proc "system" (this: ^ISurface) -> HRESULT,
	Scroll:      proc "system" (this: ^ISurface, scrollRect: ^RECT, clipRect: ^RECT, offsetX, offsetY: i32) -> HRESULT,
}

IVirtualSurface_UUID_STRING :: "AE471C51-5F53-4A24-8D3E-D0C39C30B3F0"
IVirtualSurface_UUID := &IID{0xAE471C51, 0x5F53, 0x4A24, {0x8D, 0x3E, 0xD0, 0xC3, 0x9C, 0x30, 0xB3, 0xF0}}

IVirtualSurface :: struct #raw_union {
	#subtype isurface: ISurface,
	using ivirtualsurface_vtable: ^IVirtualSurface_VTable,
}

IVirtualSurface_VTable :: struct {
	using isurface_vtable: ISurface_VTable,
	Resize: proc "system" (this: ^IVirtualSurface, width, height: u32) -> HRESULT,
	Trim:   proc "system" (this: ^IVirtualSurface, rectangles: [^]RECT, count: u32) -> HRESULT,
}

ISurfaceFactory_UUID_STRING :: "E334BC12-3937-4E02-85EB-FCF4EB30D2C8"
ISurfaceFactory_UUID := &IID{0xE334BC12, 0x3937, 0x4E02, {0x85, 0xEB, 0xFC, 0xF4, 0xEB, 0x30, 0xD2, 0xC8}}

ISurfaceFactory :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using isurfacefactory_vtable: ^ISurfaceFactory_VTable,
}

ISurfaceFactory_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	CreateSurface:        proc "system" (this: ^ISurfaceFactory, width, height: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, surface: ^^ISurface) -> HRESULT,
	CreateVirtualSurface: proc "system" (this: ^ISurfaceFactory, initialWidth, initialHeight: u32, pixelFormat: dxgi.FORMAT, alphaMode: dxgi.ALPHA_MODE, virtualSurface: ^^IVirtualSurface) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Effects & transforms
// ---------------------------------------------------------------------------

IEffect_UUID_STRING :: "EC81B08F-BFCB-4e8d-B193-A915587999E8"
IEffect_UUID := &IID{0xEC81B08F, 0xBFCB, 0x4e8d, {0xB1, 0x93, 0xA9, 0x15, 0x58, 0x79, 0x99, 0xE8}}

IEffect :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using ieffect_vtable: ^IEffect_VTable,
}

IEffect_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
}

ITransform_UUID_STRING :: "FD55FAA7-37E0-4c20-95D2-9BE45BC33F55"
ITransform_UUID := &IID{0xFD55FAA7, 0x37E0, 0x4c20, {0x95, 0xD2, 0x9B, 0xE4, 0x5B, 0xC3, 0x3F, 0x55}}

ITransform :: struct #raw_union {
	#subtype ieffect: IEffect,
	using itransform_vtable: ^ITransform_VTable,
}

ITransform_VTable :: struct {
	using ieffect_vtable: IEffect_VTable,
}

ITransform3D_UUID_STRING :: "71185722-246B-41f2-AAD1-0443F7F4BFC2"
ITransform3D_UUID := &IID{0x71185722, 0x246B, 0x41f2, {0xAA, 0xD1, 0x04, 0x43, 0xF7, 0xF4, 0xBF, 0xC2}}

ITransform3D :: struct #raw_union {
	#subtype ieffect: IEffect,
	using itransform3d_vtable: ^ITransform3D_VTable,
}

ITransform3D_VTable :: struct {
	using ieffect_vtable: IEffect_VTable,
}

IEffectGroup_UUID_STRING :: "A7929A74-E6B2-4bd6-8B95-4040119CA34D"
IEffectGroup_UUID := &IID{0xA7929A74, 0xE6B2, 0x4bd6, {0x8B, 0x95, 0x40, 0x40, 0x11, 0x9C, 0xA3, 0x4D}}

IEffectGroup :: struct #raw_union {
	#subtype ieffect: IEffect,
	using ieffectgroup_vtable: ^IEffectGroup_VTable,
}

IEffectGroup_VTable :: struct {
	using ieffect_vtable: IEffect_VTable,
	SetOpacity_Animation: proc "system" (this: ^IEffectGroup, animation: ^IAnimation) -> HRESULT,
	SetOpacity:           proc "system" (this: ^IEffectGroup, opacity: f32) -> HRESULT,
	SetTransform3D:       proc "system" (this: ^IEffectGroup, transform3D: ^ITransform3D) -> HRESULT,
}

ITranslateTransform_UUID_STRING :: "06791122-C6F0-417D-8323-269E987F5954"
ITranslateTransform_UUID := &IID{0x06791122, 0xC6F0, 0x417D, {0x83, 0x23, 0x26, 0x9E, 0x98, 0x7F, 0x59, 0x54}}

ITranslateTransform :: struct #raw_union {
	#subtype itransform: ITransform,
	using itranslatetransform_vtable: ^ITranslateTransform_VTable,
}

ITranslateTransform_VTable :: struct {
	using itransform_vtable: ITransform_VTable,
	SetOffsetX_Animation: proc "system" (this: ^ITranslateTransform, animation: ^IAnimation) -> HRESULT,
	SetOffsetX:           proc "system" (this: ^ITranslateTransform, offsetX: f32) -> HRESULT,
	SetOffsetY_Animation: proc "system" (this: ^ITranslateTransform, animation: ^IAnimation) -> HRESULT,
	SetOffsetY:           proc "system" (this: ^ITranslateTransform, offsetY: f32) -> HRESULT,
}

IScaleTransform_UUID_STRING :: "71FDE914-40EF-45EF-BD51-68B037C339F9"
IScaleTransform_UUID := &IID{0x71FDE914, 0x40EF, 0x45EF, {0xBD, 0x51, 0x68, 0xB0, 0x37, 0xC3, 0x39, 0xF9}}

IScaleTransform :: struct #raw_union {
	#subtype itransform: ITransform,
	using iscaletransform_vtable: ^IScaleTransform_VTable,
}

IScaleTransform_VTable :: struct {
	using itransform_vtable: ITransform_VTable,
	SetScaleX_Animation:  proc "system" (this: ^IScaleTransform, animation: ^IAnimation) -> HRESULT,
	SetScaleX:            proc "system" (this: ^IScaleTransform, scaleX: f32) -> HRESULT,
	SetScaleY_Animation:  proc "system" (this: ^IScaleTransform, animation: ^IAnimation) -> HRESULT,
	SetScaleY:            proc "system" (this: ^IScaleTransform, scaleY: f32) -> HRESULT,
	SetCenterX_Animation: proc "system" (this: ^IScaleTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterX:           proc "system" (this: ^IScaleTransform, centerX: f32) -> HRESULT,
	SetCenterY_Animation: proc "system" (this: ^IScaleTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterY:           proc "system" (this: ^IScaleTransform, centerY: f32) -> HRESULT,
}

IRotateTransform_UUID_STRING :: "641ED83C-AE96-46c5-90DC-32774CC5C6D5"
IRotateTransform_UUID := &IID{0x641ED83C, 0xAE96, 0x46c5, {0x90, 0xDC, 0x32, 0x77, 0x4C, 0xC5, 0xC6, 0xD5}}

IRotateTransform :: struct #raw_union {
	#subtype itransform: ITransform,
	using irotatetransform_vtable: ^IRotateTransform_VTable,
}

IRotateTransform_VTable :: struct {
	using itransform_vtable: ITransform_VTable,
	SetAngle_Animation:   proc "system" (this: ^IRotateTransform, animation: ^IAnimation) -> HRESULT,
	SetAngle:             proc "system" (this: ^IRotateTransform, angle: f32) -> HRESULT,
	SetCenterX_Animation: proc "system" (this: ^IRotateTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterX:           proc "system" (this: ^IRotateTransform, centerX: f32) -> HRESULT,
	SetCenterY_Animation: proc "system" (this: ^IRotateTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterY:           proc "system" (this: ^IRotateTransform, centerY: f32) -> HRESULT,
}

ISkewTransform_UUID_STRING :: "E57AA735-DCDB-4c72-9C61-0591F58889EE"
ISkewTransform_UUID := &IID{0xE57AA735, 0xDCDB, 0x4c72, {0x9C, 0x61, 0x05, 0x91, 0xF5, 0x88, 0x89, 0xEE}}

ISkewTransform :: struct #raw_union {
	#subtype itransform: ITransform,
	using iskewtransform_vtable: ^ISkewTransform_VTable,
}

ISkewTransform_VTable :: struct {
	using itransform_vtable: ITransform_VTable,
	SetAngleX_Animation:  proc "system" (this: ^ISkewTransform, animation: ^IAnimation) -> HRESULT,
	SetAngleX:            proc "system" (this: ^ISkewTransform, angleX: f32) -> HRESULT,
	SetAngleY_Animation:  proc "system" (this: ^ISkewTransform, animation: ^IAnimation) -> HRESULT,
	SetAngleY:            proc "system" (this: ^ISkewTransform, angleY: f32) -> HRESULT,
	SetCenterX_Animation: proc "system" (this: ^ISkewTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterX:           proc "system" (this: ^ISkewTransform, centerX: f32) -> HRESULT,
	SetCenterY_Animation: proc "system" (this: ^ISkewTransform, animation: ^IAnimation) -> HRESULT,
	SetCenterY:           proc "system" (this: ^ISkewTransform, centerY: f32) -> HRESULT,
}

IMatrixTransform_UUID_STRING :: "16CDFF07-C503-419C-83F2-0965C7AF1FA6"
IMatrixTransform_UUID := &IID{0x16CDFF07, 0xC503, 0x419C, {0x83, 0xF2, 0x09, 0x65, 0xC7, 0xAF, 0x1F, 0xA6}}

IMatrixTransform :: struct #raw_union {
	#subtype itransform: ITransform,
	using imatrixtransform_vtable: ^IMatrixTransform_VTable,
}

IMatrixTransform_VTable :: struct {
	using itransform_vtable: ITransform_VTable,
	SetMatrix:                  proc "system" (this: ^IMatrixTransform, mat: ^MATRIX_3X2_F) -> HRESULT,
	SetMatrixElement_Animation: proc "system" (this: ^IMatrixTransform, row, column: i32, animation: ^IAnimation) -> HRESULT,
	SetMatrixElement:           proc "system" (this: ^IMatrixTransform, row, column: i32, value: f32) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Clips
// ---------------------------------------------------------------------------

IClip_UUID_STRING :: "64AC3703-9D3F-45ec-A109-7CAC0E7A13A7"
IClip_UUID := &IID{0x64AC3703, 0x9D3F, 0x45ec, {0xA1, 0x09, 0x7C, 0xAC, 0x0E, 0x7A, 0x13, 0xA7}}

IClip :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using iclip_vtable: ^IClip_VTable,
}

IClip_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
}

IRectangleClip_UUID_STRING :: "9842AD7D-D9CF-4908-AED7-48B51DA5E7C2"
IRectangleClip_UUID := &IID{0x9842AD7D, 0xD9CF, 0x4908, {0xAE, 0xD7, 0x48, 0xB5, 0x1D, 0xA5, 0xE7, 0xC2}}

IRectangleClip :: struct #raw_union {
	#subtype iclip: IClip,
	using irectangleclip_vtable: ^IRectangleClip_VTable,
}

IRectangleClip_VTable :: struct {
	using iclip_vtable: IClip_VTable,
	SetLeft_Animation:                proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetLeft:                          proc "system" (this: ^IRectangleClip, left: f32) -> HRESULT,
	SetTop_Animation:                 proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetTop:                           proc "system" (this: ^IRectangleClip, top: f32) -> HRESULT,
	SetRight_Animation:               proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetRight:                         proc "system" (this: ^IRectangleClip, right: f32) -> HRESULT,
	SetBottom_Animation:              proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetBottom:                        proc "system" (this: ^IRectangleClip, bottom: f32) -> HRESULT,
	SetTopLeftRadiusX_Animation:      proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetTopLeftRadiusX:                proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetTopLeftRadiusY_Animation:      proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetTopLeftRadiusY:                proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetTopRightRadiusX_Animation:     proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetTopRightRadiusX:               proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetTopRightRadiusY_Animation:     proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetTopRightRadiusY:               proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetBottomLeftRadiusX_Animation:   proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetBottomLeftRadiusX:             proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetBottomLeftRadiusY_Animation:   proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetBottomLeftRadiusY:             proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetBottomRightRadiusX_Animation:  proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetBottomRightRadiusX:            proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
	SetBottomRightRadiusY_Animation:  proc "system" (this: ^IRectangleClip, animation: ^IAnimation) -> HRESULT,
	SetBottomRightRadiusY:            proc "system" (this: ^IRectangleClip, radius: f32) -> HRESULT,
}

// ---------------------------------------------------------------------------
// IDCompositionAnimation
// ---------------------------------------------------------------------------

IAnimation_UUID_STRING :: "CBFD91D9-51B2-45e4-B3DE-D19CCFB863C5"
IAnimation_UUID := &IID{0xCBFD91D9, 0x51B2, 0x45e4, {0xB3, 0xDE, 0xD1, 0x9C, 0xCF, 0xB8, 0x63, 0xC5}}

IAnimation :: struct #raw_union {
	#subtype iunknown: IUnknown,
	using ianimation_vtable: ^IAnimation_VTable,
}

IAnimation_VTable :: struct {
	using iunknown_vtable: IUnknown_VTable,
	Reset:                proc "system" (this: ^IAnimation) -> HRESULT,
	SetAbsoluteBeginTime: proc "system" (this: ^IAnimation, beginTime: i64) -> HRESULT,
	AddCubic:             proc "system" (this: ^IAnimation, beginOffset: f64, constantCoefficient, linearCoefficient, quadraticCoefficient, cubicCoefficient: f32) -> HRESULT,
	AddSinusoidal:        proc "system" (this: ^IAnimation, beginOffset: f64, bias, amplitude, frequency, phase: f32) -> HRESULT,
	AddRepeat:            proc "system" (this: ^IAnimation, beginOffset: f64, durationToRepeat: f64) -> HRESULT,
	End:                  proc "system" (this: ^IAnimation, endOffset: f64, endValue: f32) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Filter effects (IDevice3).
// ---------------------------------------------------------------------------

IFilterEffect_UUID_STRING :: "30C421D5-8CB2-4E9F-B133-37BE270D4AC2"
IFilterEffect_UUID := &IID{0x30C421D5, 0x8CB2, 0x4E9F, {0xB1, 0x33, 0x37, 0xBE, 0x27, 0x0D, 0x4A, 0xC2}}

IFilterEffect :: struct #raw_union {
	#subtype ieffect: IEffect,
	using ifiltereffect_vtable: ^IFilterEffect_VTable,
}

IFilterEffect_VTable :: struct {
	using ieffect_vtable: IEffect_VTable,
	SetInput: proc "system" (this: ^IFilterEffect, index: u32, input: ^IUnknown, flags: u32) -> HRESULT,
}

IGaussianBlurEffect_UUID_STRING :: "45D4D0B7-1BD4-454E-8894-2BFA68443033"
IGaussianBlurEffect_UUID := &IID{0x45D4D0B7, 0x1BD4, 0x454E, {0x88, 0x94, 0x2B, 0xFA, 0x68, 0x44, 0x30, 0x33}}

IGaussianBlurEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using igaussianblureffect_vtable: ^IGaussianBlurEffect_VTable,
}

IGaussianBlurEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetStandardDeviation_Animation: proc "system" (this: ^IGaussianBlurEffect, animation: ^IAnimation) -> HRESULT,
	SetStandardDeviation:           proc "system" (this: ^IGaussianBlurEffect, amount: f32) -> HRESULT,
	SetBorderMode:                  proc "system" (this: ^IGaussianBlurEffect, mode: D2D1_BORDER_MODE) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Direct2D types pulled in by the filter effects. There is no vendor:directx/d2d1
// in Odin, so the handful dcomp.h actually needs are declared here.
// ---------------------------------------------------------------------------

VECTOR_2F :: struct { x, y: f32 }
VECTOR_4F :: struct { x, y, z, w: f32 }

MATRIX_5X4_F :: struct {
	_11, _12, _13, _14: f32,
	_21, _22, _23, _24: f32,
	_31, _32, _33, _34: f32,
	_41, _42, _43, _44: f32,
	_51, _52, _53, _54: f32,
}

D2D1_BORDER_MODE :: enum i32 { SOFT = 0, HARD = 1 }
D2D1_COLORMATRIX_ALPHA_MODE :: enum i32 { PREMULTIPLIED = 1, STRAIGHT = 2 }
D2D1_TURBULENCE_NOISE :: enum i32 { FRACTAL_SUM = 0, TURBULENCE = 1 }

D2D1_2DAFFINETRANSFORM_INTERPOLATION_MODE :: enum i32 {
	NEAREST_NEIGHBOR = 0, LINEAR = 1, CUBIC = 2,
	MULTI_SAMPLE_LINEAR = 3, ANISOTROPIC = 4, HIGH_QUALITY_CUBIC = 5,
}

D2D1_COMPOSITE_MODE :: enum i32 {
	SOURCE_OVER = 0, DESTINATION_OVER = 1, SOURCE_IN = 2, DESTINATION_IN = 3,
	SOURCE_OUT = 4, DESTINATION_OUT = 5, SOURCE_ATOP = 6, DESTINATION_ATOP = 7,
	XOR = 8, PLUS = 9, SOURCE_COPY = 10, BOUNDED_SOURCE_COPY = 11, MASK_INVERT = 12,
}

D2D1_BLEND_MODE :: enum i32 {
	MULTIPLY = 0, SCREEN = 1, DARKEN = 2, LIGHTEN = 3, DISSOLVE = 4,
	COLOR_BURN = 5, LINEAR_BURN = 6, DARKER_COLOR = 7, LIGHTER_COLOR = 8,
	COLOR_DODGE = 9, LINEAR_DODGE = 10, OVERLAY = 11, SOFT_LIGHT = 12,
	HARD_LIGHT = 13, VIVID_LIGHT = 14, LINEAR_LIGHT = 15, PIN_LIGHT = 16,
	HARD_MIX = 17, DIFFERENCE = 18, EXCLUSION = 19, HUE = 20, SATURATION = 21,
	COLOR = 22, LUMINOSITY = 23, SUBTRACT = 24, DIVISION = 25,
}

// ---------------------------------------------------------------------------
// 3D transforms
// ---------------------------------------------------------------------------

ITranslateTransform3D_UUID_STRING :: "91636D4B-9BA1-4532-AAF7-E3344994D788"
ITranslateTransform3D_UUID := &IID{0x91636D4B, 0x9BA1, 0x4532, {0xAA, 0xF7, 0xE3, 0x34, 0x49, 0x94, 0xD7, 0x88}}

ITranslateTransform3D :: struct #raw_union {
	#subtype itransform3d: ITransform3D,
	using itranslatetransform3d_vtable: ^ITranslateTransform3D_VTable,
}

ITranslateTransform3D_VTable :: struct {
	using itransform3d_vtable: ITransform3D_VTable,
	SetOffsetX_Animation: proc "system" (this: ^ITranslateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetOffsetX:           proc "system" (this: ^ITranslateTransform3D, value: f32) -> HRESULT,
	SetOffsetY_Animation: proc "system" (this: ^ITranslateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetOffsetY:           proc "system" (this: ^ITranslateTransform3D, value: f32) -> HRESULT,
	SetOffsetZ_Animation: proc "system" (this: ^ITranslateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetOffsetZ:           proc "system" (this: ^ITranslateTransform3D, value: f32) -> HRESULT,
}

IScaleTransform3D_UUID_STRING :: "2A9E9EAD-364B-4B15-A7C4-A1997F78B389"
IScaleTransform3D_UUID := &IID{0x2A9E9EAD, 0x364B, 0x4B15, {0xA7, 0xC4, 0xA1, 0x99, 0x7F, 0x78, 0xB3, 0x89}}

IScaleTransform3D :: struct #raw_union {
	#subtype itransform3d: ITransform3D,
	using iscaletransform3d_vtable: ^IScaleTransform3D_VTable,
}

IScaleTransform3D_VTable :: struct {
	using itransform3d_vtable: ITransform3D_VTable,
	SetScaleX_Animation:  proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetScaleX:            proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
	SetScaleY_Animation:  proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetScaleY:            proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
	SetScaleZ_Animation:  proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetScaleZ:            proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
	SetCenterX_Animation: proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterX:           proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
	SetCenterY_Animation: proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterY:           proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
	SetCenterZ_Animation: proc "system" (this: ^IScaleTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterZ:           proc "system" (this: ^IScaleTransform3D, value: f32) -> HRESULT,
}

IRotateTransform3D_UUID_STRING :: "D8F5B23F-D429-4A91-B55A-D2F45FD75B18"
IRotateTransform3D_UUID := &IID{0xD8F5B23F, 0xD429, 0x4A91, {0xB5, 0x5A, 0xD2, 0xF4, 0x5F, 0xD7, 0x5B, 0x18}}

IRotateTransform3D :: struct #raw_union {
	#subtype itransform3d: ITransform3D,
	using irotatetransform3d_vtable: ^IRotateTransform3D_VTable,
}

IRotateTransform3D_VTable :: struct {
	using itransform3d_vtable: ITransform3D_VTable,
	SetAngle_Animation:   proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetAngle:             proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetAxisX_Animation:   proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetAxisX:             proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetAxisY_Animation:   proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetAxisY:             proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetAxisZ_Animation:   proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetAxisZ:             proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetCenterX_Animation: proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterX:           proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetCenterY_Animation: proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterY:           proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
	SetCenterZ_Animation: proc "system" (this: ^IRotateTransform3D, animation: ^IAnimation) -> HRESULT,
	SetCenterZ:           proc "system" (this: ^IRotateTransform3D, value: f32) -> HRESULT,
}

IMatrixTransform3D_UUID_STRING :: "4B3363F0-643B-41B7-B6E0-CCF22D34467C"
IMatrixTransform3D_UUID := &IID{0x4B3363F0, 0x643B, 0x41B7, {0xB6, 0xE0, 0xCC, 0xF2, 0x2D, 0x34, 0x46, 0x7C}}

IMatrixTransform3D :: struct #raw_union {
	#subtype itransform3d: ITransform3D,
	using imatrixtransform3d_vtable: ^IMatrixTransform3D_VTable,
}

IMatrixTransform3D_VTable :: struct {
	using itransform3d_vtable: ITransform3D_VTable,
	SetMatrix:                  proc "system" (this: ^IMatrixTransform3D, mat: ^MATRIX_4X4_F) -> HRESULT,
	SetMatrixElement_Animation: proc "system" (this: ^IMatrixTransform3D, row, column: i32, animation: ^IAnimation) -> HRESULT,
	SetMatrixElement:           proc "system" (this: ^IMatrixTransform3D, row, column: i32, value: f32) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Filter effects (IDevice3)
// ---------------------------------------------------------------------------

IBrightnessEffect_UUID_STRING :: "6027496E-CB3A-49AB-934F-D798DA4F7DA6"
IBrightnessEffect_UUID := &IID{0x6027496E, 0xCB3A, 0x49AB, {0x93, 0x4F, 0xD7, 0x98, 0xDA, 0x4F, 0x7D, 0xA6}}

IBrightnessEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using ibrightnesseffect_vtable: ^IBrightnessEffect_VTable,
}

IBrightnessEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetWhitePoint:            proc "system" (this: ^IBrightnessEffect, whitePoint: ^VECTOR_2F) -> HRESULT,
	SetBlackPoint:            proc "system" (this: ^IBrightnessEffect, blackPoint: ^VECTOR_2F) -> HRESULT,
	SetWhitePointX_Animation: proc "system" (this: ^IBrightnessEffect, animation: ^IAnimation) -> HRESULT,
	SetWhitePointX:           proc "system" (this: ^IBrightnessEffect, value: f32) -> HRESULT,
	SetWhitePointY_Animation: proc "system" (this: ^IBrightnessEffect, animation: ^IAnimation) -> HRESULT,
	SetWhitePointY:           proc "system" (this: ^IBrightnessEffect, value: f32) -> HRESULT,
	SetBlackPointX_Animation: proc "system" (this: ^IBrightnessEffect, animation: ^IAnimation) -> HRESULT,
	SetBlackPointX:           proc "system" (this: ^IBrightnessEffect, value: f32) -> HRESULT,
	SetBlackPointY_Animation: proc "system" (this: ^IBrightnessEffect, animation: ^IAnimation) -> HRESULT,
	SetBlackPointY:           proc "system" (this: ^IBrightnessEffect, value: f32) -> HRESULT,
}

IColorMatrixEffect_UUID_STRING :: "C1170A22-3CE2-4966-90D4-55408BFC84C4"
IColorMatrixEffect_UUID := &IID{0xC1170A22, 0x3CE2, 0x4966, {0x90, 0xD4, 0x55, 0x40, 0x8B, 0xFC, 0x84, 0xC4}}

IColorMatrixEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using icolormatrixeffect_vtable: ^IColorMatrixEffect_VTable,
}

IColorMatrixEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetMatrix:                  proc "system" (this: ^IColorMatrixEffect, mat: ^MATRIX_5X4_F) -> HRESULT,
	SetMatrixElement_Animation: proc "system" (this: ^IColorMatrixEffect, row, column: i32, animation: ^IAnimation) -> HRESULT,
	SetMatrixElement:           proc "system" (this: ^IColorMatrixEffect, row, column: i32, value: f32) -> HRESULT,
	SetAlphaMode:               proc "system" (this: ^IColorMatrixEffect, mode: D2D1_COLORMATRIX_ALPHA_MODE) -> HRESULT,
	SetClampOutput:             proc "system" (this: ^IColorMatrixEffect, clamp: BOOL) -> HRESULT,
}

IShadowEffect_UUID_STRING :: "4AD18AC0-CFD2-4C2F-BB62-96E54FDB6879"
IShadowEffect_UUID := &IID{0x4AD18AC0, 0xCFD2, 0x4C2F, {0xBB, 0x62, 0x96, 0xE5, 0x4F, 0xDB, 0x68, 0x79}}

IShadowEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using ishadoweffect_vtable: ^IShadowEffect_VTable,
}

IShadowEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetStandardDeviation_Animation: proc "system" (this: ^IShadowEffect, animation: ^IAnimation) -> HRESULT,
	SetStandardDeviation:           proc "system" (this: ^IShadowEffect, amount: f32) -> HRESULT,
	SetColor:                       proc "system" (this: ^IShadowEffect, color: ^VECTOR_4F) -> HRESULT,
	SetRed_Animation:               proc "system" (this: ^IShadowEffect, animation: ^IAnimation) -> HRESULT,
	SetRed:                         proc "system" (this: ^IShadowEffect, value: f32) -> HRESULT,
	SetGreen_Animation:             proc "system" (this: ^IShadowEffect, animation: ^IAnimation) -> HRESULT,
	SetGreen:                       proc "system" (this: ^IShadowEffect, value: f32) -> HRESULT,
	SetBlue_Animation:              proc "system" (this: ^IShadowEffect, animation: ^IAnimation) -> HRESULT,
	SetBlue:                        proc "system" (this: ^IShadowEffect, value: f32) -> HRESULT,
	SetAlpha_Animation:             proc "system" (this: ^IShadowEffect, animation: ^IAnimation) -> HRESULT,
	SetAlpha:                       proc "system" (this: ^IShadowEffect, value: f32) -> HRESULT,
}

IHueRotationEffect_UUID_STRING :: "6DB9F920-0770-4781-B0C6-381912F9D167"
IHueRotationEffect_UUID := &IID{0x6DB9F920, 0x0770, 0x4781, {0xB0, 0xC6, 0x38, 0x19, 0x12, 0xF9, 0xD1, 0x67}}

IHueRotationEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using ihuerotationeffect_vtable: ^IHueRotationEffect_VTable,
}

IHueRotationEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetAngle_Animation: proc "system" (this: ^IHueRotationEffect, animation: ^IAnimation) -> HRESULT,
	SetAngle:           proc "system" (this: ^IHueRotationEffect, amountDegrees: f32) -> HRESULT,
}

ISaturationEffect_UUID_STRING :: "A08DEBDA-3258-4FA4-9F16-9174D3FE93B1"
ISaturationEffect_UUID := &IID{0xA08DEBDA, 0x3258, 0x4FA4, {0x9F, 0x16, 0x91, 0x74, 0xD3, 0xFE, 0x93, 0xB1}}

ISaturationEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using isaturationeffect_vtable: ^ISaturationEffect_VTable,
}

ISaturationEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetSaturation_Animation: proc "system" (this: ^ISaturationEffect, animation: ^IAnimation) -> HRESULT,
	SetSaturation:           proc "system" (this: ^ISaturationEffect, ratio: f32) -> HRESULT,
}

ITurbulenceEffect_UUID_STRING :: "A6A55BDA-C09C-49F3-9193-A41922C89715"
ITurbulenceEffect_UUID := &IID{0xA6A55BDA, 0xC09C, 0x49F3, {0x91, 0x93, 0xA4, 0x19, 0x22, 0xC8, 0x97, 0x15}}

ITurbulenceEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using iturbulenceeffect_vtable: ^ITurbulenceEffect_VTable,
}

ITurbulenceEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetOffset:        proc "system" (this: ^ITurbulenceEffect, offset: ^VECTOR_2F) -> HRESULT,
	SetBaseFrequency: proc "system" (this: ^ITurbulenceEffect, frequency: ^VECTOR_2F) -> HRESULT,
	SetSize:          proc "system" (this: ^ITurbulenceEffect, size: ^VECTOR_2F) -> HRESULT,
	SetNumOctaves:    proc "system" (this: ^ITurbulenceEffect, numOctaves: u32) -> HRESULT,
	SetSeed:          proc "system" (this: ^ITurbulenceEffect, seed: u32) -> HRESULT,
	SetNoise:         proc "system" (this: ^ITurbulenceEffect, noise: D2D1_TURBULENCE_NOISE) -> HRESULT,
	SetStitchable:    proc "system" (this: ^ITurbulenceEffect, stitchable: BOOL) -> HRESULT,
}

ILinearTransferEffect_UUID_STRING :: "4305EE5B-C4A0-4C88-9385-67124E017683"
ILinearTransferEffect_UUID := &IID{0x4305EE5B, 0xC4A0, 0x4C88, {0x93, 0x85, 0x67, 0x12, 0x4E, 0x01, 0x76, 0x83}}

ILinearTransferEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using ilineartransfereffect_vtable: ^ILinearTransferEffect_VTable,
}

ILinearTransferEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetRedYIntercept_Animation:   proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetRedYIntercept:             proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetRedSlope_Animation:        proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetRedSlope:                  proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetRedDisable:                proc "system" (this: ^ILinearTransferEffect, disable: BOOL) -> HRESULT,
	SetGreenYIntercept_Animation: proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetGreenYIntercept:           proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetGreenSlope_Animation:      proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetGreenSlope:                proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetGreenDisable:              proc "system" (this: ^ILinearTransferEffect, disable: BOOL) -> HRESULT,
	SetBlueYIntercept_Animation:  proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetBlueYIntercept:            proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetBlueSlope_Animation:       proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetBlueSlope:                 proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetBlueDisable:               proc "system" (this: ^ILinearTransferEffect, disable: BOOL) -> HRESULT,
	SetAlphaYIntercept_Animation: proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetAlphaYIntercept:           proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetAlphaSlope_Animation:      proc "system" (this: ^ILinearTransferEffect, animation: ^IAnimation) -> HRESULT,
	SetAlphaSlope:                proc "system" (this: ^ILinearTransferEffect, value: f32) -> HRESULT,
	SetAlphaDisable:              proc "system" (this: ^ILinearTransferEffect, disable: BOOL) -> HRESULT,
	SetClampOutput:               proc "system" (this: ^ILinearTransferEffect, clamp: BOOL) -> HRESULT,
}

ITableTransferEffect_UUID_STRING :: "9B7E82E2-69C5-4EB4-A5F5-A7033F5132CD"
ITableTransferEffect_UUID := &IID{0x9B7E82E2, 0x69C5, 0x4EB4, {0xA5, 0xF5, 0xA7, 0x03, 0x3F, 0x51, 0x32, 0xCD}}

ITableTransferEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using itabletransfereffect_vtable: ^ITableTransferEffect_VTable,
}

ITableTransferEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetRedTable:                  proc "system" (this: ^ITableTransferEffect, tableValues: [^]f32, count: u32) -> HRESULT,
	SetGreenTable:                proc "system" (this: ^ITableTransferEffect, tableValues: [^]f32, count: u32) -> HRESULT,
	SetBlueTable:                 proc "system" (this: ^ITableTransferEffect, tableValues: [^]f32, count: u32) -> HRESULT,
	SetAlphaTable:                proc "system" (this: ^ITableTransferEffect, tableValues: [^]f32, count: u32) -> HRESULT,
	SetRedDisable:                proc "system" (this: ^ITableTransferEffect, disable: BOOL) -> HRESULT,
	SetGreenDisable:              proc "system" (this: ^ITableTransferEffect, disable: BOOL) -> HRESULT,
	SetBlueDisable:               proc "system" (this: ^ITableTransferEffect, disable: BOOL) -> HRESULT,
	SetAlphaDisable:              proc "system" (this: ^ITableTransferEffect, disable: BOOL) -> HRESULT,
	SetClampOutput:               proc "system" (this: ^ITableTransferEffect, clamp: BOOL) -> HRESULT,
	SetRedTableValue_Animation:   proc "system" (this: ^ITableTransferEffect, index: u32, animation: ^IAnimation) -> HRESULT,
	SetRedTableValue:             proc "system" (this: ^ITableTransferEffect, index: u32, value: f32) -> HRESULT,
	SetGreenTableValue_Animation: proc "system" (this: ^ITableTransferEffect, index: u32, animation: ^IAnimation) -> HRESULT,
	SetGreenTableValue:           proc "system" (this: ^ITableTransferEffect, index: u32, value: f32) -> HRESULT,
	SetBlueTableValue_Animation:  proc "system" (this: ^ITableTransferEffect, index: u32, animation: ^IAnimation) -> HRESULT,
	SetBlueTableValue:            proc "system" (this: ^ITableTransferEffect, index: u32, value: f32) -> HRESULT,
	SetAlphaTableValue_Animation: proc "system" (this: ^ITableTransferEffect, index: u32, animation: ^IAnimation) -> HRESULT,
	SetAlphaTableValue:           proc "system" (this: ^ITableTransferEffect, index: u32, value: f32) -> HRESULT,
}

ICompositeEffect_UUID_STRING :: "576616C0-A231-494D-A38D-00FD5EC4DB46"
ICompositeEffect_UUID := &IID{0x576616C0, 0xA231, 0x494D, {0xA3, 0x8D, 0x00, 0xFD, 0x5E, 0xC4, 0xDB, 0x46}}

ICompositeEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using icompositeeffect_vtable: ^ICompositeEffect_VTable,
}

ICompositeEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetMode: proc "system" (this: ^ICompositeEffect, mode: D2D1_COMPOSITE_MODE) -> HRESULT,
}

IBlendEffect_UUID_STRING :: "33ECDC0A-578A-4A11-9C14-0CB90517F9C5"
IBlendEffect_UUID := &IID{0x33ECDC0A, 0x578A, 0x4A11, {0x9C, 0x14, 0x0C, 0xB9, 0x05, 0x17, 0xF9, 0xC5}}

IBlendEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using iblendeffect_vtable: ^IBlendEffect_VTable,
}

IBlendEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetMode: proc "system" (this: ^IBlendEffect, mode: D2D1_BLEND_MODE) -> HRESULT,
}

IArithmeticCompositeEffect_UUID_STRING :: "3B67DFA8-E3DD-4E61-B640-46C2F3D739DC"
IArithmeticCompositeEffect_UUID := &IID{0x3B67DFA8, 0xE3DD, 0x4E61, {0xB6, 0x40, 0x46, 0xC2, 0xF3, 0xD7, 0x39, 0xDC}}

IArithmeticCompositeEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using iarithmeticcompositeeffect_vtable: ^IArithmeticCompositeEffect_VTable,
}

IArithmeticCompositeEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetCoefficients:           proc "system" (this: ^IArithmeticCompositeEffect, coefficients: ^VECTOR_4F) -> HRESULT,
	SetClampOutput:            proc "system" (this: ^IArithmeticCompositeEffect, clamp: BOOL) -> HRESULT,
	SetCoefficient1_Animation: proc "system" (this: ^IArithmeticCompositeEffect, animation: ^IAnimation) -> HRESULT,
	SetCoefficient1:           proc "system" (this: ^IArithmeticCompositeEffect, value: f32) -> HRESULT,
	SetCoefficient2_Animation: proc "system" (this: ^IArithmeticCompositeEffect, animation: ^IAnimation) -> HRESULT,
	SetCoefficient2:           proc "system" (this: ^IArithmeticCompositeEffect, value: f32) -> HRESULT,
	SetCoefficient3_Animation: proc "system" (this: ^IArithmeticCompositeEffect, animation: ^IAnimation) -> HRESULT,
	SetCoefficient3:           proc "system" (this: ^IArithmeticCompositeEffect, value: f32) -> HRESULT,
	SetCoefficient4_Animation: proc "system" (this: ^IArithmeticCompositeEffect, animation: ^IAnimation) -> HRESULT,
	SetCoefficient4:           proc "system" (this: ^IArithmeticCompositeEffect, value: f32) -> HRESULT,
}

IAffineTransform2DEffect_UUID_STRING :: "0B74B9E8-CDD6-492F-BBBC-5ED32157026D"
IAffineTransform2DEffect_UUID := &IID{0x0B74B9E8, 0xCDD6, 0x492F, {0xBB, 0xBC, 0x5E, 0xD3, 0x21, 0x57, 0x02, 0x6D}}

IAffineTransform2DEffect :: struct #raw_union {
	#subtype ifiltereffect: IFilterEffect,
	using iaffinetransform2deffect_vtable: ^IAffineTransform2DEffect_VTable,
}

IAffineTransform2DEffect_VTable :: struct {
	using ifiltereffect_vtable: IFilterEffect_VTable,
	SetInterpolationMode:                proc "system" (this: ^IAffineTransform2DEffect, mode: D2D1_2DAFFINETRANSFORM_INTERPOLATION_MODE) -> HRESULT,
	SetBorderMode:                       proc "system" (this: ^IAffineTransform2DEffect, mode: D2D1_BORDER_MODE) -> HRESULT,
	SetTransformMatrix:                  proc "system" (this: ^IAffineTransform2DEffect, mat: ^MATRIX_3X2_F) -> HRESULT,
	SetTransformMatrixElement_Animation: proc "system" (this: ^IAffineTransform2DEffect, row, column: i32, animation: ^IAnimation) -> HRESULT,
	SetTransformMatrixElement:           proc "system" (this: ^IAffineTransform2DEffect, row, column: i32, value: f32) -> HRESULT,
	SetSharpness_Animation:              proc "system" (this: ^IAffineTransform2DEffect, animation: ^IAnimation) -> HRESULT,
	SetSharpness:                        proc "system" (this: ^IAffineTransform2DEffect, value: f32) -> HRESULT,
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

SUCCEEDED :: #force_inline proc "contextless" (hr: HRESULT) -> bool {
	return i32(hr) >= 0
}

FAILED :: #force_inline proc "contextless" (hr: HRESULT) -> bool {
	return i32(hr) < 0
}

// COM has no RAII. Pair every Create*/QueryInterface with this, usually via `defer`.
release :: proc "contextless" (obj: ^$T) {
	if obj != nil {
		unk := cast(^IUnknown)obj
		unk->Release()
	}
}
