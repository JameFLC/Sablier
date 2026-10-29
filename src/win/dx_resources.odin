package win
import "core:strings"
import win32 "core:sys/windows"
import d3d "vendor:directx/d3d11"
import "vendor:directx/d3d_compiler"
import dxgi "vendor:directx/dxgi"

import img "core:image"

////////////////////////////////////////////////////////////////////////////////
//// Resource Loading

Texture_2D :: struct {
	texture:              ^d3d.ITexture2D,
	shader_resource_view: ^d3d.IShaderResourceView,
	// Metadata
	width, height:        int,
}

upload_image_to_gpu :: proc(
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
		for i in 0 ..< pixel_count {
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
		Width = u32(image.width),
		Height = u32(image.height),
		MipLevels = 1,
		ArraySize = 1,
		Format = .R8G8B8A8_UNORM,
		SampleDesc = {Count = 1},
		Usage = .IMMUTABLE,
		BindFlags = {.SHADER_RESOURCE},
	}

	sub_resource_data := d3d.SUBRESOURCE_DATA {
		pSysMem     = rawptr(&rgba[0]),
		SysMemPitch = u32(image.width * 4),
	}

	hr := renderer.device->CreateTexture2D(&description, &sub_resource_data, &result.texture)

	if FAILED(hr) {
		return result, false
	}

	hr = renderer.device->CreateShaderResourceView(
		result.texture,
		nil,
		&result.shader_resource_view,
	)

	if FAILED(hr) {
		result.texture->Release()
		result.texture = nil
		return result, false
	}

	result.width = image.width
	result.height = image.height

	return result, true
}

////////////////////////////////////////////////////////////////////////////////
//// Shaders

compile_shader_to_byte_code :: proc(
	source: string,
	entry_point: string,
	profile: string,
) -> (
	shader_blob: ^d3d.IBlob,
	result: win32.HRESULT,
) {
	error_blob: ^d3d.IBlob

	c_entry := strings.clone_to_cstring(entry_point)
	defer delete(c_entry)
	c_profile := strings.clone_to_cstring(profile)
	defer delete(c_profile)

	c_source := strings.clone_to_cstring(source)
	defer delete(c_source)
	result = d3d_compiler.Compile(
		rawptr(c_source),
		len(source),
		nil,
		nil,
		nil,
		c_entry,
		c_profile,
		0,
		0,
		&shader_blob,
		&error_blob,
	)

	if FAILED(result) && error_blob != nil {
		win32.OutputDebugStringA(cast(cstring)error_blob->GetBufferPointer())
		error_blob->Release()
	}

	return
}

@(require_results)
compile_vertex_shader :: proc(
	device: ^d3d.IDevice,
	source: string,
	entry_point: string,
) -> (
	shader: ^d3d.IVertexShader,
	byte_code: ^d3d.IBlob,
	result: win32.HRESULT,
) {
	byte_code, result = compile_shader_to_byte_code(source, entry_point, "vs_5_0")
	if FAILED(result) do return

	result = device->CreateVertexShader(
		byte_code->GetBufferPointer(),
		byte_code->GetBufferSize(),
		nil,
		&shader,
	)

	return
}

compile_vertex_shader_with_input_layout :: proc(
	device: ^d3d.IDevice,
	source: string,
	entry_point: string,
	input_description: []d3d.INPUT_ELEMENT_DESC,
) -> (
	shader: ^d3d.IVertexShader,
	input_layout: ^d3d.IInputLayout,
	result: win32.HRESULT,
) {
	byte_code: ^d3d.IBlob
	shader, byte_code, result = compile_vertex_shader(device, source, entry_point)
	defer safe_release(&byte_code)
	if FAILED(result) do return

	result = device->CreateInputLayout(
		&input_description[0],
		u32(len(input_description)),
		byte_code->GetBufferPointer(),
		byte_code->GetBufferSize(),
		&input_layout,
	)

	return
}

compile_pixel_shader :: proc(
	device: ^d3d.IDevice,
	source: string,
	entry_point: string,
) -> (
	shader: ^d3d.IPixelShader,
	result: win32.HRESULT,
) {
	blob: ^d3d.IBlob
	blob, result = compile_shader_to_byte_code(source, entry_point, "ps_5_0")
	defer safe_release(&blob)
	if FAILED(result) do return

	result = device->CreatePixelShader(
		blob->GetBufferPointer(),
		blob->GetBufferSize(),
		nil,
		&shader,
	)

	return
}
