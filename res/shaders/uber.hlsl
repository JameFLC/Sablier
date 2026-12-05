struct vertex_input
{
    float2 position : POSITION;
    float2 uv       : TX_UV;
    float4 color    : COLOR;
    uint   id       : TX_ID;
};

struct pixel_input
{
    float4 position : SV_POSITION;
    float2 uv       : TX_UV;
    float4 color    : COLOR;
    nointerpolation uint   id       : TX_ID;
};

Texture2D atlas : register(t0);
Texture2D grain : register(t1);
SamplerState texture_sampler : register(s0);

pixel_input vs_main(vertex_input input)
{
    pixel_input output = {
        float4(input.position, 0, 1.0),
        input.uv,
        input.color,
        input.id
    };
    return output;
}


float4 ps_main(pixel_input input) : SV_TARGET {
    [forcecase] switch (input.id) {
        case 0:  return input.color;
        case 1:  return input.color * float4(1, 1, 1, atlas.SampleLevel(texture_sampler, input.uv, 0).r);
        default: return input.color * float4(1, 1, 1, grain.SampleLevel(texture_sampler, input.uv, 0).r);
    }
}