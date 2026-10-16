struct vertex_input
{
    float2 position : POSITION;
    float2 uv : TAMERE;
    float4 color : COLOR;
};

struct pixel_input
{
    float4 position : SV_POSITION;
    float2 uv : TAMERE;
    float4 color : COLOR;
};

Texture2D sprite : register(t0);
SamplerState texture_sampler : register(s0);

pixel_input vs_main(vertex_input input)
{
    pixel_input output = {
        float4(input.position, 0, 1.0),
        input.uv,
        input.color
    };
    return output;
}

// Regular sprite rendering
float4 ps_main(pixel_input input) : SV_TARGET {
    float4 la_texture = float4(sprite.Sample(texture_sampler, input.uv).rgb, 1);
    return float4(sprite.Sample(texture_sampler, input.uv).rgb, 1) * input.color;
}

// Takes the r channel of the texture as an alpha maks
float4 ps_mask_to_alpha_main(pixel_input input) : SV_TARGET {
    float mask = sprite.Sample(texture_sampler, input.uv).r;
    return float4(input.color.rgb, mask);
}