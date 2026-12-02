cbuffer Draw : register(b0) {
    float4 bounds;   // left, top, width, height in physical pixels
    float4 ink;
    float2 viewport;
    float radius;
    float padding;
};
struct Vertex { float4 position : SV_Position; float2 uv : TEXCOORD0; };
Vertex vertexMain(uint id : SV_VertexID) {
    Vertex v;
    v.uv = float2(id & 1, id >> 1);
    float2 p = (bounds.xy + bounds.zw * v.uv) / viewport;
    v.position = float4(p * float2(2, -2) + float2(-1, 1), 0, 1);
    return v;
}
float4 pixelMain(Vertex v) : SV_Target {
    float alpha = 1;
    if (radius > 0) {
        float2 q = abs((v.uv - 0.5) * bounds.zw) - (bounds.zw * 0.5 - radius);
        float distance = length(max(q, 0)) + min(max(q.x, q.y), 0) - radius;
        alpha = saturate(0.5 - distance);
    }
    return float4(ink.rgb, alpha);
}
