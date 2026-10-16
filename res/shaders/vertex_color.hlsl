struct vertex_input
{
    float2 position : POSITION;
    float4 color : COLOR;
};

struct pixel_input
{
    float4 position : SV_POSITION;
    float4 color : COLOR;
};

pixel_input vs_main(vertex_input input)
{
    pixel_input output = {
        float4(input.position, 0, 1.0),
        input.color
    };
    return output;
}

float4 ps_main(pixel_input input) : SV_TARGET {
    return float4(input.color);
}