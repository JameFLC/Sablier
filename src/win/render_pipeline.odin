package win

import "vendor:directx/dxgi"
import d3d "vendor:directx/d3d11"
import "core:image"
import "core:image/png"

import "core:math"

VERTEX_BUFFER_CAPACITY :: 2048
INDEX_BUFFER_CAPACITY  :: 4096 + 1024

RGBA :: [4]f32

Texture_ID :: enum u32 {
	None,  // White image
	Atlas, // Font/Icon Atlas image
	Grain, // Grain(sand) image
}

Vertex :: struct #packed {
	pos:   Vec2,    // Position in clip space
	uv:    Vec2,    // UV
	color: RGBA,    // Color
	id: Texture_ID, // Texture ID to use in the shader
}

GPU_Buffer :: struct {
	// GPU side
	buffer:   ^d3d.IBuffer,
	// CPU side (this is basically fixed size dynamic array)
	mapped:   d3d.MAPPED_SUBRESOURCE,
	stride:   u32,
	capacity: u32,
	size:     u32,
}

Pipeline :: struct {
	// Settings
	input_layout:  ^d3d.IInputLayout,
	blend_state:   ^d3d.IBlendState,

	// Shaders
	vertex_shader: ^d3d.IVertexShader,
	pixel_shader:  ^d3d.IPixelShader,

	// Buffers
	vertex_buffer: GPU_Buffer,
	index_buffer:  GPU_Buffer,

	// Textures
	atlas_texture: Texture_2D,
	grain_texture: Texture_2D,
	sampler_state: ^d3d.ISamplerState,
}

////////////////////////////////////////////////////////////////////////////////
//// Pipeline and buffer handling

buffer_width :: proc(buffer: GPU_Buffer) -> u32 {
	return buffer.stride * buffer.capacity
}

init_pipeline :: proc(renderer: ^Renderer) -> (pipeline: Pipeline, ok: bool) {
	hr: HRESULT
	shaders: {
		SHADER :: string(#load("../../res/shaders/uber.hlsl"))

		// Vertex
		APPEND_ALIGNED :: d3d.APPEND_ALIGNED_ELEMENT
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{ SemanticName = "POSITION", Format = .R32G32_FLOAT      , AlignedByteOffset = 0             , InputSlotClass = .VERTEX_DATA },
			{ SemanticName = "TX_UV"   , Format = .R32G32_FLOAT      , AlignedByteOffset = APPEND_ALIGNED, InputSlotClass = .VERTEX_DATA },
			{ SemanticName = "COLOR"   , Format = .R32G32B32A32_FLOAT, AlignedByteOffset = APPEND_ALIGNED, InputSlotClass = .VERTEX_DATA },
			{ SemanticName = "TX_ID"   , Format = .R32_UINT          , AlignedByteOffset = APPEND_ALIGNED, InputSlotClass = .VERTEX_DATA },
		}
		pipeline.vertex_shader, pipeline.input_layout, hr = compile_vertex_shader_with_input_layout(renderer.device, SHADER, "vs_main", input_elements[:])
		assert(SUCCEEDED(hr))

		// Pixel
		pipeline.pixel_shader, hr = compile_pixel_shader(renderer.device, SHADER, "ps_main")
		assert(SUCCEEDED(hr))
	}
	buffers: {
		pipeline.vertex_buffer.capacity = VERTEX_BUFFER_CAPACITY
		pipeline.vertex_buffer.stride = size_of(Vertex)
		// Vertex
		vertex_buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = buffer_width(pipeline.vertex_buffer),
			Usage          = .DYNAMIC,
			BindFlags      = {.VERTEX_BUFFER},
			CPUAccessFlags = {.WRITE},
		}
		hr = renderer.device->CreateBuffer(&vertex_buffer_desc, nil, &pipeline.vertex_buffer.buffer)
		assert(SUCCEEDED(hr))

		// Index
		pipeline.index_buffer.capacity = INDEX_BUFFER_CAPACITY
		pipeline.index_buffer.stride = size_of(u32)
		index_buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = buffer_width(pipeline.index_buffer),
			Usage          = .DYNAMIC,
			BindFlags      = {.INDEX_BUFFER},
			CPUAccessFlags = {.WRITE},
		}
		hr = renderer.device->CreateBuffer(&index_buffer_desc, nil, &pipeline.index_buffer.buffer)
		assert(SUCCEEDED(hr))
	}
	blend_state: {
		blend_desc := d3d.BLEND_DESC {
			AlphaToCoverageEnable  = false,
			IndependentBlendEnable = false,
			RenderTarget           = [8]d3d.RENDER_TARGET_BLEND_DESC {
				{
					BlendEnable           = true,
					SrcBlend              = .SRC_ALPHA,
					DestBlend             = .INV_SRC_ALPHA,
					BlendOp               = .ADD,
					SrcBlendAlpha         = .ONE,
					DestBlendAlpha        = .INV_SRC_ALPHA,
					BlendOpAlpha          = .ADD,
					RenderTargetWriteMask = u8(d3d.COLOR_WRITE_ENABLE_ALL),
				}, {}, {}, {}, {}, {}, {}, {},
			},
		}
		hr = renderer.device->CreateBlendState(&blend_desc, &pipeline.blend_state)
		assert(SUCCEEDED(hr))
	}
	sampler_state: {
		sampler_desc := d3d.SAMPLER_DESC {
			Filter         = d3d.FILTER.MIN_MAG_MIP_LINEAR,
			AddressU       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			AddressV       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			AddressW       = d3d.TEXTURE_ADDRESS_MODE.WRAP,
			ComparisonFunc = d3d.COMPARISON_FUNC.ALWAYS,
			MinLOD         = 0,
			MaxLOD         = d3d.FLOAT32_MAX,
		}
		hr = renderer.device->CreateSamplerState(&sampler_desc, &pipeline.sampler_state)
		assert(SUCCEEDED(hr))
	}
	textures: {
		// Atlas
		atlas_image, atlas_error := png.load_from_bytes(
			#load("../../res/atlas.png"),
			{.alpha_add_if_missing},
		)
		defer image.destroy(atlas_image)
		assert(atlas_error == nil, "Failed to load atlas.png")
		uploaded_ok: bool
		pipeline.atlas_texture, uploaded_ok = upload_image_to_gpu(renderer, atlas_image)
		assert(uploaded_ok)
		
		// Grain
		grain_image, grain_error := png.load_from_bytes(
			#load("../../res/grain.png"),
			{.alpha_add_if_missing},
		)
		defer image.destroy(grain_image)
		assert(grain_error == nil, "Failed to load grain.png")
		pipeline.grain_texture, uploaded_ok = upload_image_to_gpu(renderer, grain_image)
		assert(uploaded_ok)
	}
	return pipeline, true
}

begin_frame :: proc(renderer: ^Renderer, pipeline: ^Pipeline) {
	buffers: {
		renderer.ctx->Map(
			pipeline.vertex_buffer.buffer,
			0,
			.WRITE_DISCARD,
			{},
			&pipeline.vertex_buffer.mapped,
		)
		pipeline.vertex_buffer.size = 0;
		renderer.ctx->Map(
			pipeline.index_buffer.buffer,
			0,
			.WRITE_DISCARD,
			{},
			&pipeline.index_buffer.mapped,
		)
		pipeline.index_buffer.size = 0;
	}
}

end_frame :: proc(renderer: ^Renderer, pipeline: ^Pipeline) {
	renderer.ctx->Unmap(pipeline.vertex_buffer.buffer, 0)
	renderer.ctx->Unmap(pipeline.index_buffer.buffer, 0)

	rendering: {
		renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)

		stride: u32 = pipeline.vertex_buffer.stride
		offset: u32 = 0
		renderer.ctx->IASetInputLayout(pipeline.input_layout)
		renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer.buffer, &stride, &offset)
		renderer.ctx->IASetIndexBuffer(pipeline.index_buffer.buffer, dxgi.FORMAT.R32_UINT, 0)
		renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)

		renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)

		renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)
		renderer.ctx->PSSetShaderResources(0, 1, &pipeline.atlas_texture.shader_resource_view)
		renderer.ctx->PSSetShaderResources(1, 1, &pipeline.grain_texture.shader_resource_view)
		renderer.ctx->PSSetSamplers(0, 1, &pipeline.sampler_state)

		recalculate_viewport(renderer)

		renderer.ctx->DrawIndexed(pipeline.index_buffer.size, 0, 0)
	}
}

append_vertex :: proc(pipeline: ^Pipeline, vertex: Vertex) -> (index: u32, ok: bool) {
	return append_to_buffer(&pipeline.vertex_buffer, vertex)
}

append_index :: proc(pipeline: ^Pipeline, index: u32) -> (index_index: u32, ok: bool) {
	return append_to_buffer(&pipeline.index_buffer, index)
}

append_to_buffer :: proc(buffer: ^GPU_Buffer, element: $E) -> (index: u32, ok: bool) {
	assert(size_of(E) == buffer.stride)
	index = buffer.size;
	if buffer.size + 1 >= buffer.capacity do return 0, false
	mapped := (cast([^]E)buffer.mapped.pData)[:buffer.capacity]
	mapped[buffer.size] = element
	buffer.size += 1
	return index, true
}

////////////////////////////////////////////////////////////////////////////////
//// Utils

to_clip_space :: proc(screen_size, pos: Vec2) -> Vec2 {
	return {
		math.remap(pos.x, 0, screen_size.x, -1, 1),
		math.remap(pos.y, 0, screen_size.y, 1, -1)
	}
}

render_size :: proc(renderer: Renderer) -> Vec2 {
	return Vec2(renderer.size)
}

x_of :: proc(vec: Vec2) -> Vec2 {
	return {vec.x, 0}
}

y_of :: proc(vec: Vec2) -> Vec2 {
	return {0, vec.y}
}

////////////////////////////////////////////////////////////////////////////////
//// Draw commands

draw_rectangle :: proc(pipeline: ^Pipeline,render_size, pos, size: Vec2, color: RGBA) -> (ok: bool) {
	return draw_texture(pipeline, render_size, pos, size, {}, {}, .None, color)
}

draw_gradient :: proc(pipeline: ^Pipeline, render_size, pos, size: Vec2, color_top, color_bottom: RGBA) -> (ok: bool) {
	return draw_texture_with_gradient(pipeline, render_size, pos, size, {}, {}, .None, color_top, color_bottom)
}

draw_texture :: proc(pipeline: ^Pipeline, render_size, pos, size, uv_begin, uv_end: Vec2, texture_id: Texture_ID, color: RGBA) -> (ok: bool) {
	return draw_texture_with_gradient(pipeline, render_size, pos, size, uv_begin, uv_end, texture_id, color, color)
}

draw_texture_with_gradient :: proc(pipeline: ^Pipeline, render_size, pos, size, uv_begin, uv_end: Vec2, texture_id: Texture_ID, color_top, color_bottom: RGBA) -> (ok: bool) {
	top_left, top_right, bottom_left, bottom_right: u32

	top_left,     ok = append_vertex(pipeline, { pos = to_clip_space(render_size, pos             ), uv = uv_begin              , id = texture_id , color = color_top })
	top_right,    ok = append_vertex(pipeline, { pos = to_clip_space(render_size, pos + x_of(size)), uv = {uv_end.x, uv_begin.y}, id = texture_id , color = color_top })
	bottom_right, ok = append_vertex(pipeline, { pos = to_clip_space(render_size, pos + size      ), uv = uv_end                , id = texture_id , color = color_bottom })
	bottom_left,  ok = append_vertex(pipeline, { pos = to_clip_space(render_size, pos + y_of(size)), uv = {uv_begin.x, uv_end.y}, id = texture_id , color = color_bottom })

	append_index(pipeline, top_left)
	append_index(pipeline, top_right)
	append_index(pipeline, bottom_right)
	append_index(pipeline, bottom_right)
	append_index(pipeline, bottom_left)
	append_index(pipeline, top_left)

	return ok
}

draw_rounded_rectangle :: proc(pipeline: ^Pipeline, render_size, pos, size: Vec2, radius: f32, color: RGBA = {1, 1, 1, 1}) -> (ok: bool) {
	radius := max(0, min(radius, size.x / 2, size.y / 2))

	if radius <= 0 {
		return draw_rectangle(pipeline, render_size, pos, size, color)
	} else {
		CORNER_COUNT :: 24

		turn_offset :: proc(turn: f32) -> Vec2 {
			return {-math.cos(turn * math.PI * 2), -math.sin(turn * math.PI * 2)}
		}

		first_index := pipeline.vertex_buffer.size

		tr_offset := Vec2{radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (0.0 / 4.0)
			clip_pos := to_clip_space(render_size, radius * turn_offset(turn) + pos + tr_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos, color= color})
		}
		tl_offset := Vec2{size.x - radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (1.0 / 4.0)
			clip_pos := to_clip_space(render_size, radius * turn_offset(turn) + pos + tl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos, color= color})
		}
		bl_offset := size - radius
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (2.0 / 4.0)
			clip_pos := to_clip_space(render_size, radius * turn_offset(turn) + pos + bl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos, color= color})
		}
		br_offset := Vec2{radius, size.y - radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (3.0 / 4.0)
			clip_pos := to_clip_space(render_size, radius * turn_offset(turn) + pos + br_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos, color= color})
		}

		VERTEX_COUNT :: CORNER_COUNT * 4
		
		for i in 0 ..< VERTEX_COUNT {
			_, ok = append_index(pipeline, first_index + 0)
			_, ok = append_index(pipeline, first_index + u32(i) % VERTEX_COUNT)
			_, ok = append_index(pipeline, first_index + u32(i + 1) % VERTEX_COUNT)
		}
	}
	return ok
}

draw_rounded_rectangle_ring :: proc(pipeline: ^Pipeline, render_size, pos, size: Vec2, radius: f32, thickness: f32, color: RGBA = {1, 1, 1, 1}) -> (ok: bool) {
	if radius <= 0 {
		panic("Not implemented yet")
	} else {
		CORNER_COUNT :: 24

		turn_offset :: proc(turn: f32) -> Vec2 {
			return {-math.cos(turn * math.PI * 2), -math.sin(turn * math.PI * 2)}
		}

		first_index := pipeline.vertex_buffer.size

		tr_offset := Vec2{radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (0.0 / 4.0)
			clip_pos_outer := to_clip_space(render_size, radius * turn_offset(turn) + pos + tr_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_outer, color = color})
			
			clip_pos_inner := to_clip_space(render_size, (radius - thickness) * turn_offset(turn) + pos + tr_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_inner, color = color})
		}
		tl_offset := Vec2{size.x - radius, radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (1.0 / 4.0)
			clip_pos_outer := to_clip_space(render_size, radius * turn_offset(turn) + pos + tl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_outer, color = color})
			
			clip_pos_inner := to_clip_space(render_size, (radius - thickness) * turn_offset(turn) + pos + tl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_inner, color = color})
		}
		bl_offset := size - radius
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (2.0 / 4.0)
			clip_pos_outer := to_clip_space(render_size, radius * turn_offset(turn) + pos + bl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_outer, color = color})
			
			clip_pos_inner := to_clip_space(render_size, (radius - thickness) * turn_offset(turn) + pos + bl_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_inner, color = color})
		}
		br_offset := Vec2{radius, size.y - radius}
		for i in 0 ..< CORNER_COUNT {
			turn := (f32(i) / (CORNER_COUNT - 1) / 4) + (3.0 / 4.0)
			clip_pos_outer := to_clip_space(render_size, radius * turn_offset(turn) + pos + br_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_outer, color = color})
			
			clip_pos_inner := to_clip_space(render_size, (radius - thickness) * turn_offset(turn) + pos + br_offset)
			_, ok = append_vertex(pipeline, {pos = clip_pos_inner, color = color})
		}

		VERTEX_COUNT :: CORNER_COUNT * 4 * 2
		for i in 0 ..< VERTEX_COUNT {
			_, ok = append_index(pipeline, first_index + u32(i) % VERTEX_COUNT)
			_, ok = append_index(pipeline, first_index + u32(i + 1) % VERTEX_COUNT)
			_, ok = append_index(pipeline, first_index + u32(i + 2) % VERTEX_COUNT)
		}
	}
	return ok
}