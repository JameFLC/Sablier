#version 330

// Input vertex attributes (from vertex shader)
in vec2 fragTexCoord;
in vec4 fragColor;

// Input uniform values
uniform sampler2D texture0;
uniform vec4 colDiffuse;

// Output fragment color
out vec4 finalColor;

// NOTE: Add your custom variables here

void main()
{
    // Texel color fetching from texture sampler
    vec4 texture_mask = texture(texture0, fragTexCoord);
    vec4 texelColor = fragColor;

    // Calculate final fragment color
    finalColor = vec4(texelColor.rgb, texture_mask.r * fragColor.a);
}