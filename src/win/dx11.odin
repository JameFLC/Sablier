package win

import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import dxgi "vendor:directx/dxgi"

import "dcomp"

Vec2i :: [2]int
Vec2 :: [2]f32

Renderer :: struct {
	device:       ^d3d.IDevice,
	ctx:          ^d3d.IDeviceContext,
	swap_chain:   ^dxgi.ISwapChain1,
	rtv:          ^d3d.IRenderTargetView,
	dcomp_device: ^dcomp.IDevice,
	dcomp_target: ^dcomp.ITarget,
	dcomp_visual: ^dcomp.IVisual,
	size:         Vec2i,
}

make_renderer :: proc(window: ^Window, size: Vec2i) -> (renderer: ^Renderer, succeeded: bool) {
	size := size
	renderer = new(Renderer)

	dxgi_device: ^dxgi.IDevice
	dxgi_adapter: ^dxgi.IAdapter
	dxgi_factory: ^dxgi.IFactory2

	ok := true

	if size.x < 1 do size.x = 2
	if size.y < 1 do size.y = 2
	renderer.size = size

	if FAILED(
		d3d.CreateDevice(
			nil,
			d3d.DRIVER_TYPE.HARDWARE,
			nil,
			{d3d.CREATE_DEVICE_FLAG.DEBUG},
			nil,
			0,
			d3d.SDK_VERSION,
			&renderer.device,
			nil,
			&renderer.ctx,
		),
	) {
		return
	}

	ok &= SUCCEEDED(renderer.device->QueryInterface(dxgi.IDevice_UUID, (^rawptr)(&dxgi_device)))
	ok &= SUCCEEDED(dxgi_device->GetAdapter(&dxgi_adapter))
	ok &= SUCCEEDED(dxgi_adapter->GetParent(dxgi.IFactory2_UUID, (^rawptr)(&dxgi_factory)))

	if ok {
		description := dxgi.SWAP_CHAIN_DESC1 {
			Width = win32.UINT(size.x),
			Height = win32.UINT(size.y),
			Format = dxgi.FORMAT.B8G8R8A8_UNORM,
			SampleDesc = {Count = 1},
			BufferUsage = {dxgi.USAGE.RENDER_TARGET_OUTPUT},
			BufferCount = 2,
			SwapEffect = dxgi.SWAP_EFFECT.FLIP_SEQUENTIAL,
			AlphaMode = dxgi.ALPHA_MODE.PREMULTIPLIED,
		}

		ok &= SUCCEEDED(
			dxgi_factory->CreateSwapChainForComposition(
				dxgi_device,
				&description,
				nil,
				&renderer.swap_chain,
			),
		)
		ok &= SUCCEEDED(
			dcomp.CreateDevice(dxgi_device, dcomp.IDevice_UUID, (^rawptr)(&renderer.dcomp_device)),
		)
		ok &= SUCCEEDED(
			renderer.dcomp_device->CreateTargetForHwnd(window.hwnd, true, &renderer.dcomp_target),
		)
		ok &= SUCCEEDED(renderer.dcomp_device->CreateVisual(&renderer.dcomp_visual))
		ok &= SUCCEEDED(renderer.dcomp_visual->SetContent(renderer.swap_chain))
		ok &= SUCCEEDED(renderer.dcomp_target->SetRoot(renderer.dcomp_visual))
		ok &= SUCCEEDED(renderer.dcomp_device->Commit())
	}

	safe_release(dxgi_factory)
	safe_release(dxgi_adapter)
	safe_release(dxgi_device)

	if !ok do return

	if !create_render_target_view(renderer) do return

	return renderer, ok
}

create_render_target_view :: proc(renderer: ^Renderer) -> (succeeded: bool) {
	back_buffer: ^d3d.ITexture2D
	if FAILED(renderer.swap_chain->GetBuffer(0, d3d.ITexture2D_UUID, (^rawptr)(&back_buffer))) {
		return false
	}
	result := renderer.device->CreateRenderTargetView(back_buffer, nil, &renderer.rtv)
	safe_release(back_buffer)
	return SUCCEEDED(result)
}

release_render_target_view :: proc(renderer: ^Renderer) {
	safe_release(renderer.rtv)
}

resize_renderer :: proc(renderer: ^Renderer, size: Vec2i) -> (succeded: bool) {
	if renderer == nil do return
	if size.x == 0 || size.y == 0 do return
	if renderer.size.x == size.x && renderer.size.y == size.y do return true

	release_render_target_view(renderer)
	if FAILED(renderer.swap_chain->ResizeBuffers(0, u32(size.x), u32(size.y), .UNKNOWN, {})) do return

	renderer.size = size
	create_render_target_view(renderer)

	return true
}

setup_render_to_viewport :: proc(renderer: ^Renderer) {
	viewport := d3d.VIEWPORT {
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.size.x),
		Height   = f32(renderer.size.y),
		MinDepth = 0.0,
		MaxDepth = 1.0,
	}
	renderer.ctx->RSSetViewports(1, &viewport)
	renderer.ctx->OMSetRenderTargets(1, &renderer.rtv, nil)
}

place_renderer :: proc(window: ^Window) {
	// window_rect: RECT; win32.GetWindowRect(window.hwnd, &window_rect)
	// client_origin: POINT; win32.ClientToScreen(window.hwnd, &client_origin)
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.x - window_rect.left))
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.y - window_rect.top))
	window.renderer.dcomp_device->Commit()
}
