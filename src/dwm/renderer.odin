package dwm

import "core:bytes"
import img "core:image"
import win "core:sys/windows"

import d3d "vendor:directx/d3d11"
import dxgi "vendor:directx/dxgi"

import dcomp "../dcomp"

Renderer :: struct {
	device:        ^d3d.IDevice,
	ctx:           ^d3d.IDeviceContext,
	swap_chain:    ^dxgi.ISwapChain1,
	rtv:           ^d3d.IRenderTargetView,
	dcomp_device:  ^dcomp.IDevice,
	dcomp_target:  ^dcomp.ITarget,
	dcomp_visual:  ^dcomp.IVisual,
	width, height: uint,
}

init_renderer :: proc(window: ^Window, width, height: uint) -> (succeeded: bool) {
	width, height := width, height
	renderer: ^Renderer = &window.renderer

	dxgi_device: ^dxgi.IDevice
	dxgi_adapter: ^dxgi.IAdapter
	dxgi_factory: ^dxgi.IFactory2

	ok := true

	if width < 1 do width = 2
	if height < 1 do height = 2
	renderer.width = width
	renderer.height = height

	if win.FAILED(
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
		return false
	}

	ok &= win.SUCCEEDED(
		renderer.device->QueryInterface(dxgi.IDevice_UUID, (^rawptr)(&dxgi_device)),
	)
	ok &= win.SUCCEEDED(dxgi_device->GetAdapter(&dxgi_adapter))
	ok &= win.SUCCEEDED(dxgi_adapter->GetParent(dxgi.IFactory2_UUID, (^rawptr)(&dxgi_factory)))

	if ok {
		description := dxgi.SWAP_CHAIN_DESC1 {
			Width = win.UINT(width),
			Height = win.UINT(height),
			Format = dxgi.FORMAT.B8G8R8A8_UNORM,
			SampleDesc = {Count = 1},
			BufferUsage = {dxgi.USAGE.RENDER_TARGET_OUTPUT},
			BufferCount = 2,
			SwapEffect = dxgi.SWAP_EFFECT.FLIP_SEQUENTIAL,
			AlphaMode = dxgi.ALPHA_MODE.PREMULTIPLIED,
		}

		ok &= win.SUCCEEDED(
			dxgi_factory->CreateSwapChainForComposition(
				dxgi_device,
				&description,
				nil,
				&renderer.swap_chain,
			),
		)
		ok &= win.SUCCEEDED(
			dcomp.CreateDevice(dxgi_device, dcomp.IDevice_UUID, (^rawptr)(&renderer.dcomp_device)),
		)
		ok &= win.SUCCEEDED(
			renderer.dcomp_device->CreateTargetForHwnd(window.hwnd, true, &renderer.dcomp_target),
		)
		ok &= win.SUCCEEDED(renderer.dcomp_device->CreateVisual(&renderer.dcomp_visual))
		ok &= win.SUCCEEDED(renderer.dcomp_visual->SetContent(renderer.swap_chain))
		ok &= win.SUCCEEDED(renderer.dcomp_target->SetRoot(renderer.dcomp_visual))
		ok &= win.SUCCEEDED(renderer.dcomp_device->Commit())
	}

	release(&dxgi_factory)
	release(&dxgi_adapter)
	release(&dxgi_device)

	if !ok do return false

	ok &= create_render_target_view(renderer)

	return ok
}

create_render_target_view :: proc(renderer: ^Renderer) -> (succeeded: bool) {
	back_buffer: ^d3d.ITexture2D
	if win.FAILED(
		renderer.swap_chain->GetBuffer(0, d3d.ITexture2D_UUID, (^rawptr)(&back_buffer)),
	) {
		return false
	}
	result := renderer.device->CreateRenderTargetView(back_buffer, nil, &renderer.rtv)
	release(&back_buffer)
	return win.SUCCEEDED(result)
}

release_render_target_view :: proc(renderer: ^Renderer) {
	// release(&renderer.rtv)
	renderer.rtv->Release()
	renderer.rtv = nil
}

resize_renderer :: proc(renderer: ^Renderer, width, height: uint) -> (succeded: bool) {
	if renderer == nil do return
	if width == 0 || height == 0 do return
	if renderer.width == width && renderer.height == height do return true

	release_render_target_view(renderer)
	if win.FAILED(renderer.swap_chain->ResizeBuffers(0, u32(width), u32(height), .UNKNOWN, {})) do return

	renderer.width = width
	renderer.height = height
	create_render_target_view(renderer)
	return true
}

release :: proc(com: ^(^$T)) {
	if com != nil {
		com^->Release()
		com^ = nil
	}
}

place_renderer :: proc(window: ^Window) {
	window_rect: win.RECT; win.GetWindowRect(window.hwnd, &window_rect)
	client_origin: win.POINT; win.ClientToScreen(window.hwnd, &client_origin)
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.x - window_rect.left))
	// window.renderer.dcomp_visual->SetOffsetX((f32)(client_origin.y - window_rect.top))
	window.renderer.dcomp_device->Commit()
}

reset_render :: proc(renderer: ^Renderer) {

}

/*
internal Texture2D LoadTexture2D(Renderer* d3d, Image image)
    {
        Texture2D result = {};
        result.size.width = image.width;
        result.size.height = image.height;
        D3D11_TEXTURE2D_DESC textureDescription = {};
        textureDescription.Width = image.width;
        textureDescription.Height = image.height;
        textureDescription.MipLevels = 1;
        textureDescription.ArraySize = 1;
        textureDescription.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
        textureDescription.SampleDesc.Count = 1;
        textureDescription.Usage = D3D11_USAGE_IMMUTABLE;
        textureDescription.BindFlags = D3D11_BIND_SHADER_RESOURCE;

        D3D11_SUBRESOURCE_DATA textureSRD = {};
        textureSRD.pSysMem = image.bytes;
        textureSRD.SysMemPitch = image.width * 4;

        d3d->device->CreateTexture2D(&textureDescription, &textureSRD, &result.texture);
        d3d->device->CreateShaderResourceView(result.texture, nullptr, &result.srv);

        return result;
    }
*/

Texture_2D :: struct {
	texture:              ^d3d.ITexture2D,
	shader_resource_view: ^d3d.IShaderResourceView,
}

upload_bitmap_to_gpu :: proc(
	renderer: ^Renderer,
	image: ^img.Image,
) -> (
	result: Texture_2D,
	ok: bool,
) {
	assert(image.channels == 3 || image.channels == 4)

	pixel_count := image.width * image.height

	// D3D texture is always RGBA8.
	rgba := make([]u8, pixel_count * 4)
	defer delete(rgba)

	if image.channels == 3 {
		for i in 0..<pixel_count {
			src := i * 3
			dst := i * 4

			rgba[dst + 0] = image.pixels.buf[src + 0]
			rgba[dst + 1] = image.pixels.buf[src + 1]
			rgba[dst + 2] = image.pixels.buf[src + 2]
			rgba[dst + 3] = 255
		}
	} else {
		copy(rgba, image.pixels.buf[:pixel_count * 4])
	}

	description := d3d.TEXTURE2D_DESC {
		Width     = u32(image.width),
		Height    = u32(image.height),
		MipLevels = 1,
		ArraySize = 1,
		Format    = .R8G8B8A8_UNORM,

		SampleDesc = {
			Count = 1,
		},

		Usage     = .IMMUTABLE,
		BindFlags = {.SHADER_RESOURCE},
	}

	sub_resource_data := d3d.SUBRESOURCE_DATA {
		pSysMem     = rawptr(&rgba[0]),
		SysMemPitch = u32(image.width * 4),
	}

	hr := renderer.device->CreateTexture2D(
		&description,
		&sub_resource_data,
		&result.texture,
	)

	if win.FAILED(hr) {
		return result, false
	}

	hr = renderer.device->CreateShaderResourceView(
		result.texture,
		nil,
		&result.shader_resource_view,
	)

	if win.FAILED(hr) {
		result.texture->Release()
		result.texture = nil
		return result, false
	}

	return result, true
}