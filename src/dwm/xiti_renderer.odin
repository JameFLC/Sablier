package dwm

import win "core:sys/windows"
import d3d "vendor:directx/d3d11"
import dxcomp "vendor:directx/d3d_compiler"
import dxgi "vendor:directx/dxgi"

import "core:strings"

compile_shader :: proc(
	src: string,
	entry: string,
	profile: string,
	out_blob: ^^d3d.IBlob,
) -> win.HRESULT {
	error_blob: ^d3d.IBlob

	c_entry := strings.clone_to_cstring(entry)
	defer delete(c_entry)
	c_profile := strings.clone_to_cstring(profile)
	defer delete(c_profile)

	hr := dxcomp.Compile(
		raw_data(src),
		len(src),
		nil,
		nil,
		nil,
		c_entry,
		c_profile,
		0,
		0,
		out_blob,
		&error_blob,
	)

	if win.FAILED(hr) && error_blob != nil {
		win.OutputDebugStringA(cast(cstring)error_blob->GetBufferPointer())

		error_blob->Release()
	}

	return hr
}

RGBA :: struct {
	r, g, b, a: f32,
}

draw_simple_rectangle :: proc(renderer: ^Renderer, left, top, right, bottom: f32, color: RGBA) {
	// ------------------------------------------------------------
	// Pipeline
	// ------------------------------------------------------------

	Pipeline :: struct {
		vertex_shader: ^d3d.IVertexShader,
		pixel_shader:  ^d3d.IPixelShader,
		input_layout:  ^d3d.IInputLayout,
		vertex_buffer: ^d3d.IBuffer,
		blend_state:   ^d3d.IBlendState,
	}

	@(static) pipeline: Pipeline

	// ------------------------------------------------------------
	// Create shaders / input layout
	// ------------------------------------------------------------

	if pipeline.vertex_shader == nil {
		vs_source := `
            struct VS_IN {
                float3 pos : POSITION;
                float4 col : COLOR;
            };

            struct VS_OUT {
                float4 pos : SV_POSITION;
                float4 col : COLOR;
            };

            VS_OUT main(VS_IN input) {
                VS_OUT output;
                output.pos = float4(input.pos, 1.0);
                output.col = input.col;
                return output;
            }
        `

		vs_blob: ^d3d.IBlob
		hr := compile_shader(vs_source, "main", "vs_4_0", &vs_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreateVertexShader(
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			nil,
			&pipeline.vertex_shader,
		)

		assert(win.SUCCEEDED(hr))

		// POSITION only.
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				SemanticIndex = 0,
				Format = .R32G32B32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
			{
				SemanticName = "COLOR",
				SemanticIndex = 0,
				Format = .R32G32B32A32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
		}

		hr = renderer.device->CreateInputLayout(
			&input_elements[0],
			u32(len(input_elements)),
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			&pipeline.input_layout,
		)

		assert(win.SUCCEEDED(hr))

		vs_blob->Release()
	}

	if pipeline.pixel_shader == nil {
		// Hard-coded red for the first test.
		ps_source := `
            struct PS_IN {
                float4 pos : SV_POSITION;
                float4 col : COLOR;
            };

            float4 main(PS_IN input) : SV_TARGET {
                return input.col;
            }
        `

		ps_blob: ^d3d.IBlob

		hr := compile_shader(ps_source, "main", "ps_4_0", &ps_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreatePixelShader(
			ps_blob->GetBufferPointer(),
			ps_blob->GetBufferSize(),
			nil,
			&pipeline.pixel_shader,
		)

		assert(win.SUCCEEDED(hr))

		ps_blob->Release()
	}

	// ------------------------------------------------------------
	// Create dynamic vertex buffer
	// ------------------------------------------------------------

	if pipeline.vertex_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = u32(size_of(f32) * 7 * 6),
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

	// ------------------------------------------------------------
	// Convert screen coordinates to clip space
	// ------------------------------------------------------------

	w := f32(renderer.width)
	h := f32(renderer.height)

	l := (left / w) * 2.0 - 1.0
	rr := (right / w) * 2.0 - 1.0

	t := 1.0 - (top / h) * 2.0
	b := 1.0 - (bottom / h) * 2.0

	// Two triangles.
	vertices := [6][7]f32 {
		{l, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, color.r, color.g, color.b, color.a},
		{l, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, color.r, color.g, color.b, color.a},
		{l, b, 0.0, color.r, color.g, color.b, color.a},
	}

	// ------------------------------------------------------------
	// Upload vertices
	// ------------------------------------------------------------

	mapped: d3d.MAPPED_SUBRESOURCE

	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)

	assert(win.SUCCEEDED(hr))

	src := (cast([^]u8)raw_data(vertices[:]))[:size_of(vertices)]
	dst := (cast([^]u8)mapped.pData)[:size_of(vertices)]

	copy(dst, src)

	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)


	// ------------------------------------------------------------
	// Set pipeline
	// ------------------------------------------------------------

	stride: u32 = u32(size_of(f32) * 7)
	offset: u32 = 0

	renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)

	renderer.ctx->IASetInputLayout(pipeline.input_layout)

	renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)

	renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)

	renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)

	renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)

	// ------------------------------------------------------------
	// Viewport
	// ------------------------------------------------------------

	viewport := d3d.VIEWPORT {
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.width),
		Height   = f32(renderer.height),
		MinDepth = 0.0,
		MaxDepth = 1.0,
	}

	renderer.ctx->RSSetViewports(1, &viewport)

	// ------------------------------------------------------------
	// Render target
	// ------------------------------------------------------------

	renderer.ctx->OMSetRenderTargets(1, &renderer.rtv, nil)

	// ------------------------------------------------------------
	// Draw
	// ------------------------------------------------------------

	renderer.ctx->Draw(6, 0)
}


draw_simple_rectangle_relative :: proc(
	renderer: ^Renderer,
	left, right, top, bottom: f32,
	color: RGBA,
) {
	// ------------------------------------------------------------
	// Pipeline
	// ------------------------------------------------------------

	Pipeline :: struct {
		vertex_shader: ^d3d.IVertexShader,
		pixel_shader:  ^d3d.IPixelShader,
		input_layout:  ^d3d.IInputLayout,
		vertex_buffer: ^d3d.IBuffer,
		blend_state:   ^d3d.IBlendState,
	}

	@(static) pipeline: Pipeline

	// ------------------------------------------------------------
	// Create shaders / input layout
	// ------------------------------------------------------------

	if pipeline.vertex_shader == nil {
		vs_source := `
            struct VS_IN {
                float3 pos : POSITION;
                float4 col : COLOR;
            };

            struct VS_OUT {
                float4 pos : SV_POSITION;
                float4 col : COLOR;
            };

            VS_OUT main(VS_IN input) {
                VS_OUT output;
                output.pos = float4(input.pos, 1.0);
                output.col = input.col;
                return output;
            }
        `

		vs_blob: ^d3d.IBlob
		hr := compile_shader(vs_source, "main", "vs_4_0", &vs_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreateVertexShader(
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			nil,
			&pipeline.vertex_shader,
		)

		assert(win.SUCCEEDED(hr))

		// POSITION only.
		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				SemanticIndex = 0,
				Format = .R32G32B32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
			{
				SemanticName = "COLOR",
				SemanticIndex = 0,
				Format = .R32G32B32A32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
		}

		hr = renderer.device->CreateInputLayout(
			&input_elements[0],
			u32(len(input_elements)),
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			&pipeline.input_layout,
		)

		assert(win.SUCCEEDED(hr))

		vs_blob->Release()
	}

	if pipeline.pixel_shader == nil {
		// Hard-coded red for the first test.
		ps_source := `
            struct PS_IN {
                float4 pos : SV_POSITION;
                float4 col : COLOR;
            };

            float4 main(PS_IN input) : SV_TARGET {
                return input.col;
            }
        `

		ps_blob: ^d3d.IBlob

		hr := compile_shader(ps_source, "main", "ps_4_0", &ps_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreatePixelShader(
			ps_blob->GetBufferPointer(),
			ps_blob->GetBufferSize(),
			nil,
			&pipeline.pixel_shader,
		)

		assert(win.SUCCEEDED(hr))

		ps_blob->Release()
	}

	// ------------------------------------------------------------
	// Create dynamic vertex buffer
	// ------------------------------------------------------------

	if pipeline.vertex_buffer == nil {
		buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = u32(size_of(f32) * 7 * 6),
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

	// ------------------------------------------------------------
	// Convert screen coordinates to clip space
	// ------------------------------------------------------------

	l := (left) * 2.0 - 1.0
	rr := (right) * 2.0 - 1.0

	t := 1.0 - (top) * 2.0
	b := 1.0 - (bottom) * 2.0

	// Two triangles.
	vertices := [6][7]f32 {
		{l, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, color.r, color.g, color.b, color.a},
		{l, t, 0.0, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, color.r, color.g, color.b, color.a},
		{l, b, 0.0, color.r, color.g, color.b, color.a},
	}

	// ------------------------------------------------------------
	// Upload vertices
	// ------------------------------------------------------------

	mapped: d3d.MAPPED_SUBRESOURCE

	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)

	assert(win.SUCCEEDED(hr))

	src := (cast([^]u8)raw_data(vertices[:]))[:size_of(vertices)]
	dst := (cast([^]u8)mapped.pData)[:size_of(vertices)]

	copy(dst, src)

	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)


	// ------------------------------------------------------------
	// Set pipeline
	// ------------------------------------------------------------

	stride: u32 = u32(size_of(f32) * 7)
	offset: u32 = 0

	renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)

	renderer.ctx->IASetInputLayout(pipeline.input_layout)

	renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)

	renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)

	renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)

	renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)

	// ------------------------------------------------------------
	// Viewport
	// ------------------------------------------------------------

	viewport := d3d.VIEWPORT {
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.width),
		Height   = f32(renderer.height),
		MinDepth = 0.0,
		MaxDepth = 1.0,
	}

	renderer.ctx->RSSetViewports(1, &viewport)

	// ------------------------------------------------------------
	// Render target
	// ------------------------------------------------------------

	renderer.ctx->OMSetRenderTargets(1, &renderer.rtv, nil)

	// ------------------------------------------------------------
	// Draw
	// ------------------------------------------------------------

	renderer.ctx->Draw(6, 0)
}


draw_simple_texture :: proc(
	renderer: ^Renderer,
	image: ^Texture_2D,
	left, right, top, bottom: f32,
	uv_left, uv_right, uv_top, uv_bottom: f32,
	color: RGBA = {1, 1, 1, 1},
) {
	// ------------------------------------------------------------
	// Pipeline
	// ------------------------------------------------------------

	Pipeline :: struct {
		vertex_shader: ^d3d.IVertexShader,
		pixel_shader:  ^d3d.IPixelShader,
		input_layout:  ^d3d.IInputLayout,
		vertex_buffer: ^d3d.IBuffer,
		blend_state:   ^d3d.IBlendState,
		sampler_state: ^d3d.ISamplerState,
	}

	@(static) pipeline: Pipeline

	// ------------------------------------------------------------
	// Create shaders / input layout
	// ------------------------------------------------------------

	if pipeline.vertex_shader == nil {
		vs_source := `
            struct VS_IN {
                float3 pos : POSITION;
                float2 uv  : TEXCOORD0;
                float4 col : COLOR;
            };

            struct VS_OUT {
                float4 pos : SV_POSITION;
                float2 uv  : TEXCOORD0;
                float4 col : COLOR;
            };

            VS_OUT main(VS_IN input) {
                VS_OUT output;
                output.pos = float4(input.pos, 1.0);
                output.uv  = input.uv;
                output.col = input.col;
				return output;
            }
        `

		vs_blob: ^d3d.IBlob
		hr := compile_shader(vs_source, "main", "vs_4_0", &vs_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreateVertexShader(
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			nil,
			&pipeline.vertex_shader,
		)

		assert(win.SUCCEEDED(hr))

		input_elements := [?]d3d.INPUT_ELEMENT_DESC {
			{
				SemanticName = "POSITION",
				SemanticIndex = 0,
				Format = .R32G32B32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = 0,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
			{
				SemanticName = "TEXCOORD",
				SemanticIndex = 0,
				Format = .R32G32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
			{
				SemanticName = "COLOR",
				SemanticIndex = 0,
				Format = .R32G32B32A32_FLOAT,
				InputSlot = 0,
				AlignedByteOffset = d3d.APPEND_ALIGNED_ELEMENT,
				InputSlotClass = .VERTEX_DATA,
				InstanceDataStepRate = 0,
			},
		}

		hr = renderer.device->CreateInputLayout(
			&input_elements[0],
			u32(len(input_elements)),
			vs_blob->GetBufferPointer(),
			vs_blob->GetBufferSize(),
			&pipeline.input_layout,
		)

		assert(win.SUCCEEDED(hr))

		vs_blob->Release()
	}

	if pipeline.pixel_shader == nil {
		ps_source := `
            Texture2D image : register(t0);
			SamplerState tex_sampler : register(s0);

			struct PS_IN {
				float4 pos : SV_POSITION;
				float2 uv  : TEXCOORD0;
				float4 col : COLOR;
			};

			float4 main(PS_IN input) : SV_TARGET {
				return image.Sample(tex_sampler, input.uv) * input.col;
			}
			`

		ps_blob: ^d3d.IBlob

		hr := compile_shader(ps_source, "main", "ps_4_0", &ps_blob)

		assert(win.SUCCEEDED(hr))

		hr = renderer.device->CreatePixelShader(
			ps_blob->GetBufferPointer(),
			ps_blob->GetBufferSize(),
			nil,
			&pipeline.pixel_shader,
		)

		assert(win.SUCCEEDED(hr))

		ps_blob->Release()
	}

	// ------------------------------------------------------------
	// Create dynamic vertex buffer
	// ------------------------------------------------------------

	if pipeline.vertex_buffer == nil {
		// pos (3) + uv (2) + color (4) = 9 floats
		// 6 vertices
		buffer_desc := d3d.BUFFER_DESC {
			ByteWidth      = u32(size_of(f32) * 9 * 6),
			Usage          = .DYNAMIC,
			BindFlags      = {.VERTEX_BUFFER},
			CPUAccessFlags = {.WRITE},
		}

		hr := renderer.device->CreateBuffer(&buffer_desc, nil, &pipeline.vertex_buffer)

		assert(win.SUCCEEDED(hr))
	}

	// ------------------------------------------------------------
	// Blend state
	// ------------------------------------------------------------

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

	// ------------------------------------------------------------
	// Sampler state
	// ------------------------------------------------------------

	if pipeline.sampler_state == nil {
		sampler_desc := d3d.SAMPLER_DESC {
			Filter         = .MIN_MAG_MIP_LINEAR,
			AddressU       = .CLAMP,
			AddressV       = .CLAMP,
			AddressW       = .CLAMP,
			MipLODBias     = 0,
			MaxAnisotropy  = 1,
			ComparisonFunc = .ALWAYS,
			MinLOD         = 0,
			MaxLOD         = 3.402823466e+38,
		}

		hr := renderer.device->CreateSamplerState(&sampler_desc, &pipeline.sampler_state)

		assert(win.SUCCEEDED(hr))
	}

	// ------------------------------------------------------------
	// Convert screen coordinates to clip space
	// ------------------------------------------------------------

	w := f32(renderer.width)
	h := f32(renderer.height)

	l := (left) * 2.0 - 1.0
	rr := (right) * 2.0 - 1.0

	t := 1.0 - (top) * 2.0
	b := 1.0 - (bottom) * 2.0

	// ------------------------------------------------------------
	// Two triangles
	//
	// Vertex layout:
	//     x, y, z, u, v, r, g, b, a
	// ------------------------------------------------------------

	vertices := [6][9]f32 {
		{l, t, 0.0, uv_left, uv_top, color.r, color.g, color.b, color.a},
		{rr, t, 0.0, uv_right, uv_top, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, uv_right, uv_bottom, color.r, color.g, color.b, color.a},
		{l, t, 0.0, uv_left, uv_top, color.r, color.g, color.b, color.a},
		{rr, b, 0.0, uv_right, uv_bottom, color.r, color.g, color.b, color.a},
		{l, b, 0.0, uv_left, uv_bottom, color.r, color.g, color.b, color.a},
	}

	// ------------------------------------------------------------
	// Upload vertices
	// ------------------------------------------------------------

	mapped: d3d.MAPPED_SUBRESOURCE

	hr := renderer.ctx->Map(pipeline.vertex_buffer, 0, .WRITE_DISCARD, {}, &mapped)

	assert(win.SUCCEEDED(hr))

	src := (cast([^]u8)raw_data(vertices[:]))[:size_of(vertices)]
	dst := (cast([^]u8)mapped.pData)[:size_of(vertices)]

	copy(dst, src)

	renderer.ctx->Unmap(pipeline.vertex_buffer, 0)

	// ------------------------------------------------------------
	// Set pipeline
	// ------------------------------------------------------------

	stride: u32 = u32(size_of(f32) * 9)
	offset: u32 = 0

	renderer.ctx->OMSetBlendState(pipeline.blend_state, nil, 0xFFFFFFFF)

	renderer.ctx->IASetInputLayout(pipeline.input_layout)

	renderer.ctx->IASetVertexBuffers(0, 1, &pipeline.vertex_buffer, &stride, &offset)

	renderer.ctx->IASetPrimitiveTopology(.TRIANGLELIST)

	renderer.ctx->VSSetShader(pipeline.vertex_shader, nil, 0)

	renderer.ctx->PSSetShader(pipeline.pixel_shader, nil, 0)

	// Texture + sampler
	renderer.ctx->PSSetShaderResources(0, 1, &image.shader_resource_view)

	renderer.ctx->PSSetSamplers(0, 1, &pipeline.sampler_state)

	// ------------------------------------------------------------
	// Viewport
	// ------------------------------------------------------------

	viewport := d3d.VIEWPORT {
		TopLeftX = 0,
		TopLeftY = 0,
		Width    = f32(renderer.width),
		Height   = f32(renderer.height),
		MinDepth = 0.0,
		MaxDepth = 1.0,
	}

	renderer.ctx->RSSetViewports(1, &viewport)

	// ------------------------------------------------------------
	// Render target
	// ------------------------------------------------------------

	renderer.ctx->OMSetRenderTargets(1, &renderer.rtv, nil)

	// ------------------------------------------------------------
	// Draw
	// ------------------------------------------------------------

	renderer.ctx->Draw(6, 0)
}
