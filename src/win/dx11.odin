package win

import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import dxgi "vendor:directx/dxgi"

import "dcomp"

Renderer :: struct {
	device:            ^d3d.IDevice,
	ctx:               ^d3d.IDeviceContext,
	swap_chain:        ^dxgi.ISwapChain1,
	render_target:     Render_Target,
	dcomp_device:      ^dcomp.IDevice,
	dcomp_target:      ^dcomp.ITarget,
	dcomp_visual:      ^dcomp.IVisual,
	dcomp_rtv:         ^d3d.IRenderTargetView,
	dcomp_back_buffer: ^d3d.ITexture2D,
	size:              Vec2i,
}

Render_Target :: struct {
	msaa_tex: ^d3d.ITexture2D,
	msaa_rtv: ^d3d.IRenderTargetView,
	msaa_srv: ^d3d.IShaderResourceView,
	size:     Vec2i,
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
	if size.x % 2 != 0 do size.x += 1
	if size.y % 2 != 0 do size.y += 1
	renderer.size = size

	creation_flags : d3d.CREATE_DEVICE_FLAGS
	when ODIN_DEBUG {
		creation_flags = {d3d.CREATE_DEVICE_FLAG.BGRA_SUPPORT, d3d.CREATE_DEVICE_FLAG.DEBUG}
	} else {
		creation_flags = {d3d.CREATE_DEVICE_FLAG.BGRA_SUPPORT}
	}

	if FAILED(
		d3d.CreateDevice(
			nil,
			d3d.DRIVER_TYPE.HARDWARE,
			nil,
			creation_flags,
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

	safe_release(&dxgi_factory)
	safe_release(&dxgi_adapter)
	safe_release(&dxgi_device)

	if !ok do return
	if !create_render_target_view(renderer) do return
	renderer.render_target, ok = create_render_target(renderer.device, renderer.size)

	rasterizer_desc := d3d.RASTERIZER_DESC {
		FillMode = .SOLID,
		CullMode = .NONE,
		FrontCounterClockwise = false,
		DepthClipEnable = true,	
	}
	rasterizer_state : ^d3d.IRasterizerState
	renderer.device->CreateRasterizerState(&rasterizer_desc, &rasterizer_state)
	renderer.ctx->RSSetState(rasterizer_state)


	return renderer, ok
}

create_render_target_view :: proc(renderer: ^Renderer) -> (succeeded: bool) {
	safe_release(&renderer.dcomp_back_buffer)
	if FAILED(
		renderer.swap_chain->GetBuffer(
			0,
			d3d.ITexture2D_UUID,
			(^rawptr)(&renderer.dcomp_back_buffer),
		),
	) {
		return false
	}
	result := renderer.device->CreateRenderTargetView(
		renderer.dcomp_back_buffer,
		nil,
		&renderer.dcomp_rtv,
	)
	return SUCCEEDED(result)
}

release_render_target_view :: proc(renderer: ^Renderer) {
	safe_release(&renderer.dcomp_back_buffer)
	safe_release(&renderer.dcomp_rtv)
}

resize_renderer :: proc(renderer: ^Renderer, size: Vec2i) -> (succeded: bool) {
	size := size
	if renderer == nil do return
	if size.x == 0 || size.y == 0 do return
	if renderer.size.x == size.x && renderer.size.y == size.y do return true
	if size.x % 2 != 0 do size.x += 1
	if size.y % 2 != 0 do size.y += 1

	release_render_target_view(renderer)
	if FAILED(renderer.swap_chain->ResizeBuffers(0, u32(size.x), u32(size.y), .UNKNOWN, {})) do return

	renderer.size = size
	create_render_target_view(renderer)
	resize_render_target(renderer.device, &renderer.render_target, size)
	return true
}

recalculate_viewport :: proc(renderer: ^Renderer) {
	viewport := d3d.VIEWPORT {
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.size.x),
		Height   = f32(renderer.size.y),
		MinDepth = 0.0,
		MaxDepth = 1.0,
	}
	renderer.ctx->RSSetViewports(1, &viewport)
}

place_renderer :: proc(window: ^Window) {
	// window_rect: RECT; win32.GetWindowRect(window.hwnd, &window_rect)
	// client_origin: POINT; win32.ClientToScreen(window.hwnd, &client_origin)
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.x - window_rect.left))
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.y - window_rect.top))
	window.renderer.dcomp_device->Commit()
}

create_render_target :: proc(
	device: ^d3d.IDevice,
	size: Vec2i,
) -> (
	render_target: Render_Target,
	ok: bool,
) {
	render_target.size = size

	description := d3d.TEXTURE2D_DESC {
		Width = u32(size.x),
		Height = u32(size.y),
		MipLevels = 1,
		ArraySize = 1,
		Format = dxgi.FORMAT.B8G8R8A8_UNORM,
		SampleDesc = {
			Count = 8, // MSAA
		},
		Usage = d3d.USAGE.DEFAULT,
		BindFlags = {.RENDER_TARGET, .SHADER_RESOURCE},
	}

	SUCCEEDED(device->CreateTexture2D(&description, nil, &render_target.msaa_tex)) or_return
	SUCCEEDED(
		device->CreateRenderTargetView(render_target.msaa_tex, nil, &render_target.msaa_rtv),
	) or_return
	SUCCEEDED(
		device->CreateShaderResourceView(render_target.msaa_tex, nil, &render_target.msaa_srv),
	) or_return

	description.SampleDesc = {
		Count = 1,
	}
	description.BindFlags = {.SHADER_RESOURCE}

	ok = true
	return
}

release_render_target :: proc(render_target: ^Render_Target) {
	safe_release(&render_target.msaa_rtv)
	safe_release(&render_target.msaa_tex)
	safe_release(&render_target.msaa_srv)
	render_target.size = {}
}

resize_render_target :: proc(
	device: ^d3d.IDevice,
	render_target: ^Render_Target,
	size: Vec2i,
) -> (
	ok: bool,
) {
	release_render_target(render_target)
	render_target^, ok = create_render_target(device, size)
	return
}

unbind_shader_resources :: proc(ctx: ^d3d.IDeviceContext) {
	null_srv: [d3d.COMMONSHADER_INPUT_RESOURCE_SLOT_COUNT]^d3d.IShaderResourceView
	ctx->VSSetShaderResources(0, d3d.COMMONSHADER_INPUT_RESOURCE_SLOT_COUNT, &null_srv[0])
	ctx->PSSetShaderResources(0, d3d.COMMONSHADER_INPUT_RESOURCE_SLOT_COUNT, &null_srv[0])
}

activate_render_target_view :: proc(ctx: ^d3d.IDeviceContext, rtv: ^d3d.IRenderTargetView) {
	unbind_shader_resources(ctx)
	// ctx->OMSetRenderTargets(1, &rtv, nil)
	// ctx->ClearRenderTargetView(rtv, &{})
}

resolve_render_target :: proc(renderer: ^Renderer, render_target: ^Render_Target) {
	desc: d3d.TEXTURE2D_DESC
	render_target.msaa_tex->GetDesc(&desc)
	renderer.ctx->ResolveSubresource(
		renderer.dcomp_back_buffer,
		0,
		render_target.msaa_tex,
		0,
		desc.Format,
	)
}
