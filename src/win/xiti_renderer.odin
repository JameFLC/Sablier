package win

import win "core:sys/windows"
import d3d "vendor:directx/d3d11"
import dxgi "vendor:directx/dxgi"

import "core:math"

import "../tracy"

RGBA :: [4]f32

draw_rectangle :: proc(renderer: ^Renderer, pos, size: Vec2, color: RGBA) {
	draw_gradient(renderer, pos, size, color, color)
}

draw_gradient :: proc(renderer: ^Renderer, pos, size: Vec2, top_color, bottom_color: RGBA) {
	tracy.ZoneN("Gradient")
	Pipeline :: struct {
		vertex_shader: ^d3d.IVertexShader,
		pixel_shader:  ^d3d.IPixelShader,
		input_layout:  ^d3d.IInputLayout,
		vertex_buffer: ^d3d.IBuffer,
		blend_state:   ^d3d.IBlendState,
	}

	@(static) pipeline: Pipeline
	SHADER_SOURCE :: string(#load("../../res/shaders/vertex_color.hlsl"))
	INPUT_LAYOUT :: 2 + 4
	INPUT_LAYOUT_SIZE :: size_of(f32) * INPUT_LAYOUT
	VERTEX_COUNT :: 6
	if pipeline.vertex_shader == nil {
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				Format = .R32G32_FLOAT,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
			},
			{
				SemanticName = "COLOR",
				Format = .R32G32B32A32_FLOAT,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
			},
		}
		hr: win.HRESULT
		pipeline.vertex_shader, pipeline.input_layout, hr =
			compile_vertex_shader_with_input_layout(
				renderer.device,
				SHADER_SOURCE,
				"vs_main",
				input_elements[:],
			)
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.pixel_shader == nil {
		hr: win.HRESULT
		pipeline.pixel_shader, hr = compile_pixel_shader(renderer.device, SHADER_SOURCE, "ps_main")
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.vertex_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
				ByteWidth      = INPUT_LAYOUT_SIZE * VERTEX_COUNT,
				Usage          = .DYNAMIC,
				BindFlags      = {.VERTEX_BUFFER},
				CPUAccessFlags = {.WRITE},
			}
		hr := renderer.device->CreateBuffer(&buffer_desc, nil, &pipeline.vertex_buffer)

		assert(win.SUCCEEDED(hr))
	}

	if pipeline.blend_state == nil {
		blend_desc := d3d.BLEND_DESC {
				AlphaToCoverageEnable  = false,
				IndependentBlendEnable = false,
				RenderTarget           = [8]d3d.RENDER_TARGET_BLEND_DESC {
					{
						BlendEnable = true,
						SrcBlend = .SRC_ALPHA,
						DestBlend = .INV_SRC_ALPHA,
						BlendOp = .ADD,
						SrcBlendAlpha = .ONE,
						DestBlendAlpha = .INV_SRC_ALPHA,
						BlendOpAlpha = .ADD,
						RenderTargetWriteMask = u8(d3d.COLOR_WRITE_ENABLE_ALL),
					},
					{},
					{},
					{},
					{},
					{},
					{},
					{},
				},
			}

		hr := renderer.device->CreateBlendState(&blend_desc, &pipeline.blend_state)

		assert(win.SUCCEEDED(hr))
	}

	//// Convert to view/clip space
	left := (pos.x / f32(renderer.size.x)) * 2 - 1
	right := ((pos.x + size.x) / f32(renderer.size.x)) * 2 - 1
	top := 1 - (pos.y / f32(renderer.size.y)) * 2
	bottom := 1 - ((pos.y + size.y) / f32(renderer.size.y)) * 2

	// Generation of the two triangles
	vertices := [VERTEX_COUNT][INPUT_LAYOUT]f32 {
		{left, top, top_color.r, top_color.g, top_color.b, top_color.a},
		{right, top, top_color.r, top_color.g, top_color.b, top_color.a},
		{right, bottom, bottom_color.r, bottom_color.g, bottom_color.b, bottom_color.a},
		{left, top, top_color.r, top_color.g, top_color.b, top_color.a},
		{right, bottom, bottom_color.r, bottom_color.g, bottom_color.b, bottom_color.a},
		{left, bottom, bottom_color.r, bottom_color.g, bottom_color.b, bottom_color.a},
	}

	mapped: d3d.MAPPED_SUBRESOURCE
	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)
	{
		tracy.ZoneN("DX Memory Mapping")
		assert(win.SUCCEEDED(hr))
		src := (cast([^]u8)raw_data(vertices[:]))[:size_of(vertices)]
		dst := (cast([^]u8)mapped.pData)[:size_of(vertices)]
		copy(dst, src)
	}
	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)

	stride: u32 = INPUT_LAYOUT_SIZE
	offset: u32 = 0

	renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)
	renderer.ctx->IASetInputLayout(pipeline.input_layout)
	renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)
	renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)
	renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)
	renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)

	recalculate_viewport(renderer)
	renderer.ctx->Draw(VERTEX_COUNT, 0)
}

draw_texture :: proc(
	renderer: ^Renderer,
	pos, size: Vec2,
	texture: ^Texture_2D,
	uv_begin: Vec2 = {},
	uv_end: Vec2 = {1, 1},
	color: RGBA = {1, 1, 1, 1},
	custom_pixel_shader: ^d3d.IPixelShader = nil,
) {
	tracy.ZoneN("Texture")
	Pipeline :: struct {
		vertex_shader:        ^d3d.IVertexShader,
		default_pixel_shader: ^d3d.IPixelShader,
		input_layout:         ^d3d.IInputLayout,
		vertex_buffer:        ^d3d.IBuffer,
		blend_state:          ^d3d.IBlendState,
		sampler_state:        ^d3d.ISamplerState,
	}

	@(static) pipeline: Pipeline
	SHADER_SOURCE :: string(#load("../../res/shaders/sprite.hlsl"))
	INPUT_LAYOUT :: 2 + 2 + 4
	INPUT_LAYOUT_SIZE :: size_of(f32) * INPUT_LAYOUT
	VERTEX_COUNT :: 6
	if pipeline.vertex_shader == nil {
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				Format = .R32G32_FLOAT,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
			},
			{
				SemanticName = "TAMERE",
				Format = .R32G32_FLOAT,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
			},
			{
				SemanticName = "COLOR",
				Format = .R32G32B32A32_FLOAT,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
			},
		}
		hr: win.HRESULT
		pipeline.vertex_shader, pipeline.input_layout, hr =
			compile_vertex_shader_with_input_layout(
				renderer.device,
				SHADER_SOURCE,
				"vs_main",
				input_elements[:],
			)
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.default_pixel_shader == nil {
		hr: win.HRESULT
		pipeline.default_pixel_shader, hr = compile_pixel_shader(
			renderer.device,
			SHADER_SOURCE,
			"ps_main",
		)
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.vertex_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = INPUT_LAYOUT_SIZE * VERTEX_COUNT,
			Usage          = .DYNAMIC,
			BindFlags      = {.VERTEX_BUFFER},
			CPUAccessFlags = {.WRITE},
		}
		hr := renderer.device->CreateBuffer(&buffer_desc, nil, &pipeline.vertex_buffer)

		assert(win.SUCCEEDED(hr))
	}

	if pipeline.blend_state == nil {
		blend_desc := d3d.BLEND_DESC {
			AlphaToCoverageEnable  = false,
			IndependentBlendEnable = false,
			RenderTarget           = [8]d3d.RENDER_TARGET_BLEND_DESC {
				{
					BlendEnable = true,
					SrcBlend = .SRC_ALPHA,
					DestBlend = .INV_SRC_ALPHA,
					BlendOp = .ADD,
					SrcBlendAlpha = .ONE,
					DestBlendAlpha = .INV_SRC_ALPHA,
					BlendOpAlpha = .ADD,
					RenderTargetWriteMask = u8(d3d.COLOR_WRITE_ENABLE_ALL),
				},
				{},
				{},
				{},
				{},
				{},
				{},
				{},
			},
		}

		hr := renderer.device->CreateBlendState(&blend_desc, &pipeline.blend_state)

		assert(win.SUCCEEDED(hr))
	}
	if pipeline.sampler_state == nil {
		description := d3d.SAMPLER_DESC {
			Filter         = d3d.FILTER.MIN_MAG_MIP_LINEAR,
			AddressU       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			AddressV       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			AddressW       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			ComparisonFunc = d3d.COMPARISON_FUNC.ALWAYS,
			MinLOD         = 0,
			MaxLOD         = d3d.FLOAT32_MAX,
		}
		hr := renderer.device->CreateSamplerState(&description, &pipeline.sampler_state)
		assert(win.SUCCEEDED(hr))
	}

	//// Convert to view/clip space
	left := (pos.x / f32(renderer.size.x)) * 2 - 1
	right := ((pos.x + size.x) / f32(renderer.size.x)) * 2 - 1
	top := 1 - (pos.y / f32(renderer.size.y)) * 2
	bottom := 1 - ((pos.y + size.y) / f32(renderer.size.y)) * 2

	uv_left := uv_begin.x
	uv_right := uv_end.x
	uv_top := uv_begin.y
	uv_bottom := uv_end.y

	// Generation of the two triangles
	vertices := [VERTEX_COUNT][INPUT_LAYOUT]f32 {
		{left, top, uv_left, uv_top, color.r, color.g, color.b, color.a},
		{right, top, uv_right, uv_top, color.r, color.g, color.b, color.a},
		{right, bottom, uv_right, uv_bottom, color.r, color.g, color.b, color.a},
		{left, top, uv_left, uv_top, color.r, color.g, color.b, color.a},
		{right, bottom, uv_right, uv_bottom, color.r, color.g, color.b, color.a},
		{left, bottom, uv_left, uv_bottom, color.r, color.g, color.b, color.a},
	}

	mapped: d3d.MAPPED_SUBRESOURCE
	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)
	{
		tracy.ZoneN("DX Memory Mapping")
		assert(win.SUCCEEDED(hr))
		src := (cast([^]u8)raw_data(vertices[:]))[:size_of(vertices)]
		dst := (cast([^]u8)mapped.pData)[:size_of(vertices)]
		copy(dst, src)
	}
	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)

	stride: u32 = INPUT_LAYOUT_SIZE
	offset: u32 = 0
	{
		tracy.ZoneN("Render Setup")
		renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)
		renderer.ctx->IASetInputLayout(pipeline.input_layout)
		renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)
		renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)
		renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)
		pixel_shader :=
		pipeline.default_pixel_shader if custom_pixel_shader == nil else custom_pixel_shader
		renderer.ctx->PSSetShader(pixel_shader, nil, 0)
		renderer.ctx->PSSetShaderResources(0, 1, &texture.shader_resource_view)
		renderer.ctx->PSSetSamplers(0, 1, &pipeline.sampler_state)
		recalculate_viewport(renderer)
		{
			tracy.ZoneN("Render Draw")
			renderer.ctx->Draw(VERTEX_COUNT, 0)
		}
	}
}

Simple_Vertex :: struct #packed {
	pos:   Vec2,
	color: RGBA,
}

Vertex_Payload :: struct($Vertex: typeid) {
	vertices: [dynamic; 512]Vertex,
	indices:  [dynamic; 2048]u32,
}

Simple_Vertex_Payload :: Vertex_Payload(Simple_Vertex)

size_of_vertex :: proc(b: Vertex_Payload($Vertex)) -> u32 {
	return size_of(Vertex)
}

draw_rounded_rectangle :: proc(
	renderer: ^Renderer,
	pos, size: Vec2,
	radius: f32,
	color: RGBA = {1, 1, 1, 1},
) {
	tracy.ZoneN("Rounded Rectangle")
	payload: Simple_Vertex_Payload
	to_clip_space :: proc(screen_size, pos: Vec2) -> Vec2 {
		return {
			math.remap(pos.x, 0, screen_size.x, -1, 1),
			math.remap(pos.y, 0, screen_size.y, 1, -1),
		}
	}

	screen := Vec2(renderer.size)

	radius := max(0, min(radius, size.x / 2, size.y / 2))

	if radius <= 0 {
		append(&payload.vertices, Simple_Vertex{pos = to_clip_space(screen, pos), color = color})
		append(
			&payload.vertices,
			Simple_Vertex{pos = to_clip_space(screen, pos + {size.x, 0}), color = color},
		)
		append(
			&payload.vertices,
			Simple_Vertex{pos = to_clip_space(screen, pos + size), color = color},
		)
		append(
			&payload.vertices,
			Simple_Vertex{pos = to_clip_space(screen, pos + {0, size.y}), color = color},
		)

		append(&payload.indices, 0)
		append(&payload.indices, 1)
		append(&payload.indices, 2)
		append(&payload.indices, 2)
		append(&payload.indices, 3)
		append(&payload.indices, 0)
	} else {
		CORNER_COUNT :: 24

		turn_offset :: proc(turn: f32) -> Vec2 {
			return {-math.cos(turn * math.PI * 2), -math.sin(turn * math.PI * 2)}
		}

		tr_offset := Vec2{radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (0.0 / 4.0)
			clip_pos := to_clip_space(screen, radius * turn_offset(turn) + pos + tr_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos, color})
		}
		tl_offset := Vec2{size.x - radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (1.0 / 4.0)
			clip_pos := to_clip_space(screen, radius * turn_offset(turn) + pos + tl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos, color})
		}
		bl_offset := size - radius
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (2.0 / 4.0)
			clip_pos := to_clip_space(screen, radius * turn_offset(turn) + pos + bl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos, color})
		}
		br_offset := Vec2{radius, size.y - radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (3.0 / 4.0)
			clip_pos := to_clip_space(screen, radius * turn_offset(turn) + pos + br_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos, color})
		}

		VERTEX_COUNT :: CORNER_COUNT * 4
		for i in 0 ..< VERTEX_COUNT {
			append(&payload.indices, 0)
			append(&payload.indices, u32(i) % VERTEX_COUNT)
			append(&payload.indices, u32(i + 1) % VERTEX_COUNT)
		}
	}
	draw_simple_vertex_payload(renderer, payload)
}

draw_rounded_rectangle_ring :: proc(
	renderer: ^Renderer,
	pos, size: Vec2,
	radius: f32,
	thickness: f32,
	color: RGBA = {1, 1, 1, 1},
) {
	tracy.ZoneN("Rounded Rectangle Ring")
	payload: Simple_Vertex_Payload
	to_clip_space :: proc(screen_size, pos: Vec2) -> Vec2 {
		return {
			math.remap(pos.x, 0, screen_size.x, -1, 1),
			math.remap(pos.y, 0, screen_size.y, 1, -1),
		}
	}

	screen := Vec2(renderer.size)

	if radius <= 0 {
		panic("Not implemented yet")
	} else {
		CORNER_COUNT :: 24

		turn_offset :: proc(turn: f32) -> Vec2 {
			return {-math.cos(turn * math.PI * 2), -math.sin(turn * math.PI * 2)}
		}

		tr_offset := Vec2{radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (0.0 / 4.0)
			clip_pos_outer := to_clip_space(screen, radius * turn_offset(turn) + pos + tr_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_outer, color})
			
			clip_pos_inner := to_clip_space(screen, (radius - thickness) * turn_offset(turn) + pos + tr_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_inner, color})
		}
		tl_offset := Vec2{size.x - radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (1.0 / 4.0)
			clip_pos_outer := to_clip_space(screen, radius * turn_offset(turn) + pos + tl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_outer, color})
			
			clip_pos_inner := to_clip_space(screen, (radius - thickness) * turn_offset(turn) + pos + tl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_inner, color})
		}
		bl_offset := size - radius
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (2.0 / 4.0)
			clip_pos_outer := to_clip_space(screen, radius * turn_offset(turn) + pos + bl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_outer, color})
			
			clip_pos_inner := to_clip_space(screen, (radius - thickness) * turn_offset(turn) + pos + bl_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_inner, color})
		}
		br_offset := Vec2{radius, size.y - radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (3.0 / 4.0)
			clip_pos_outer := to_clip_space(screen, radius * turn_offset(turn) + pos + br_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_outer, color})
			
			clip_pos_inner := to_clip_space(screen, (radius - thickness) * turn_offset(turn) + pos + br_offset)
			append(&payload.vertices, Simple_Vertex{clip_pos_inner, color})
		}

		VERTEX_COUNT :: CORNER_COUNT * 4 * 2
		for i in 0 ..< VERTEX_COUNT {
			append(&payload.indices, u32(i) % VERTEX_COUNT)
			append(&payload.indices, u32(i + 1) % VERTEX_COUNT)
			append(&payload.indices, u32(i + 2) % VERTEX_COUNT)
			
			append(&payload.indices, u32(i + 2) % VERTEX_COUNT)
			append(&payload.indices, u32(i + 3) % VERTEX_COUNT)
			append(&payload.indices, u32(i) % VERTEX_COUNT)
		}
	}
	draw_simple_vertex_payload(renderer, payload)
}


draw_simple_vertex_payload :: proc(renderer: ^Renderer, payload: Simple_Vertex_Payload) {
	tracy.ZoneN("Simple Vertex Payload")
	payload := payload
	Pipeline :: struct {
		vertex_shader: ^d3d.IVertexShader,
		pixel_shader:  ^d3d.IPixelShader,
		input_layout:  ^d3d.IInputLayout,
		vertex_buffer: ^d3d.IBuffer,
		index_buffer:  ^d3d.IBuffer,
		blend_state:   ^d3d.IBlendState,
	}

	@(static) pipeline: Pipeline
	SHADER_SOURCE :: string(#load("../../res/shaders/vertex_color.hlsl"))

	if pipeline.vertex_shader == nil {
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				Format = .R32G32_FLOAT,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
			},
			{
				SemanticName = "COLOR",
				Format = .R32G32B32A32_FLOAT,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
			},
		}
		hr: win.HRESULT
		pipeline.vertex_shader, pipeline.input_layout, hr =
			compile_vertex_shader_with_input_layout(
				renderer.device,
				SHADER_SOURCE,
				"vs_main",
				input_elements[:],
			)
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.pixel_shader == nil {
		hr: win.HRESULT
		pipeline.pixel_shader, hr = compile_pixel_shader(renderer.device, SHADER_SOURCE, "ps_main")
		assert(win.SUCCEEDED(hr))
	}
	if pipeline.vertex_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
				ByteWidth      = size_of_vertex(payload) * cap(payload.vertices),
				Usage          = .DYNAMIC,
				BindFlags      = {.VERTEX_BUFFER},
				CPUAccessFlags = {.WRITE},
			}
		hr := renderer.device->CreateBuffer(&buffer_desc, nil, &pipeline.vertex_buffer)

		assert(win.SUCCEEDED(hr))
	}
	if pipeline.index_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
				ByteWidth      = size_of(u32) * cap(payload.indices),
				Usage          = .DYNAMIC,
				BindFlags      = {.INDEX_BUFFER},
				CPUAccessFlags = {.WRITE},
			}
		hr := renderer.device->CreateBuffer(&buffer_desc, nil, &pipeline.index_buffer)

		assert(win.SUCCEEDED(hr))
	}

	if pipeline.blend_state == nil {
		blend_desc := d3d.BLEND_DESC {
				AlphaToCoverageEnable  = false,
				IndependentBlendEnable = false,
				RenderTarget           = [8]d3d.RENDER_TARGET_BLEND_DESC {
					{
						BlendEnable = true,
						SrcBlend = .SRC_ALPHA,
						DestBlend = .INV_SRC_ALPHA,
						BlendOp = .ADD,
						SrcBlendAlpha = .ONE,
						DestBlendAlpha = .INV_SRC_ALPHA,
						BlendOpAlpha = .ADD,
						RenderTargetWriteMask = u8(d3d.COLOR_WRITE_ENABLE_ALL),
					},
					{},
					{},
					{},
					{},
					{},
					{},
					{},
				},
			}

		hr := renderer.device->CreateBlendState(&blend_desc, &pipeline.blend_state)

		assert(win.SUCCEEDED(hr))
	}

	to_clip_space :: proc(screen_size, pos: Vec2) -> Vec2 {
		return {
			math.remap(pos.x, 0, screen_size.x, -1, 1),
			math.remap(pos.y, 0, screen_size.y, 1, -1),
		}
	}

	screen := Vec2(renderer.size)

	mapped: d3d.MAPPED_SUBRESOURCE
	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)
	{
		tracy.ZoneN("DX Memory Mapping")
		assert(win.SUCCEEDED(hr))
		src := payload.vertices[:]
		dst := (cast([^]Simple_Vertex)mapped.pData)[:len(payload.vertices)]
		copy(dst, src)
	}
	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)
	hr = renderer.ctx->Map(pipeline.index_buffer, 0, .WRITE_DISCARD, {}, &mapped)
	{
		tracy.ZoneN("DX Memory Mapping")
		assert(win.SUCCEEDED(hr))
		src := payload.indices[:]
		dst := (cast([^]u32)mapped.pData)[:len(payload.indices)]
		copy(dst, src)
	}
	renderer.ctx->Unmap(pipeline.index_buffer, 0)

	stride: u32 = size_of_vertex(payload)
	offset: u32 = 0

	renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)
	renderer.ctx->IASetInputLayout(pipeline.input_layout)
	renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)
	renderer.ctx->IASetIndexBuffer(pipeline.index_buffer, dxgi.FORMAT.R32_UINT, 0)
	renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)
	renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)
	renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)

	recalculate_viewport(renderer)
	renderer.ctx->DrawIndexed(cast(u32)len(payload.indices), 0, 0)
}

pixels_to_uv :: proc(image_with, image_height: int, pos, size: Vec2) -> (uv_begin, uv_end: Vec2) {
	if image_with != 0 {
		uv_begin.x = pos.x / f32(image_with)
		uv_end.x = (pos.x + size.x) / f32(image_with)
	}
	if image_height != 0 {
		uv_begin.y = pos.y / f32(image_with)
		uv_end.y = (pos.y + size.y) / f32(image_with)
	}
	return
}

to_clip_space :: proc(screen_size, pos: Vec2) -> Vec2 {
	return {math.remap(pos.x, 0, screen_size.x, -1, 1), math.remap(pos.y, 0, screen_size.y, 1, -1)}
}