shader_type spatial;
render_mode cull_disabled;
#define TRIPO
// 비교용 glTF의 로컬 좌표를 키 1620mm 기준으로 변환한다. 카메라와 회전에 무관하다.
uniform int outfit; // 0 미시룩, 1 아이돌, 2 세일러, 3 치파오
varying vec3 model_mm;
void vertex() {
    model_mm = vec3(-VERTEX.z, VERTEX.y, VERTEX.x)*1620.79 + vec3(0,810,0);
}

float band_mask(float v, float lo, float hi, float edge) {
    return smoothstep(lo-edge,lo,v)*(1.0-smoothstep(hi,hi+edge,v));
}

vec3 repair_surface(vec3 c, vec3 p) {
    float x=abs(p.x), y=p.y, z=p.z;
    if (outfit==3) {
        // 스타킹의 양옆에 구워진 수직 반사선을 무릎 곡선을 따라 완화한다.
        if (y<850.0 && x>90.0) {
            float seam = mix(-41.0,1.0,smoothstep(340.0,688.0,y));
            float w = band_mask(y,190.0,792.0,36.0)*band_mask(z-seam,-9.0,10.0,10.0);
            c = mix(c,vec3(0.184,0.114,0.116),w*smoothstep(0.18,0.27,c.r));
        }
        // 팔 바깥쪽의 어두운 띠와 안쪽의 탈색. 소매와 손은 제외한다.
        if (y>870.0 && y<1270.0 && x>155.0) {
            float center = mix(-9.0,-25.0,smoothstep(890.0,1230.0,y));
            float w = band_mask(y,922.0,1250.0,18.0)*band_mask(z-center,-9.0,9.0,7.0);
            c = mix(c,vec3(0.954,0.838,0.734),w*(1.0-smoothstep(0.55,0.84,c.g)));
        }
        // 붉은 깃 위 목에 남은 두 번째 선만 덮는다.
        float collar = 1404.0-0.30*z;
        if (x<39.0 && z>-38.0 && z<20.0 && y>collar && y<1426.0) {
            float w=band_mask(y-collar,0.4,7.0,1.1)*band_mask(z,-27.0,9.0,7.0);
            c=mix(c,mix(vec3(0.97,0.76,0.64),vec3(0.80,0.53,0.44),smoothstep(-15.0,0.0,z)),w);
        }
    }
    if (outfit==2 && x>143.0) {
        float w=band_mask(y,1010.0,1310.0,25.0)*band_mask(z,-31.0,19.0,9.0);
        c=mix(c,vec3(0.108,0.117,0.205),w*smoothstep(0.14,0.245,c.g)*(1.0-smoothstep(0.4,0.65,c.r)));
    }
    if (outfit==2 && y<670.0 && x>120.0) {
        float seam = mix(-34.0,14.0,smoothstep(380.0,638.0,y));
        float w = band_mask(y,130.0,640.0,18.0)*band_mask(z-seam,-17.0,11.0,7.0);
        c=mix(c,vec3(0.067,0.06,0.09),w*smoothstep(0.085,0.22,c.g)*(1.0-smoothstep(0.4,0.62,c.r)));
    }
    if (outfit==1 && z>79.0) {
        float lip = band_mask(p.x,-10.0,15.0,5.0)*band_mask(y,1420.5,1423.0,1.4);
        c=mix(c,mix(vec3(0.96,0.87,0.77),vec3(0.95,0.68,0.61),smoothstep(1419.5,1424.5,y)),lip);
    }
    // 머리카락 바깥면과 옆머리의 피부색 번짐을 주변 갈색 가닥과 맞춘다.
    if (y>1200.0) {
        float hair=0.0;
        if (outfit==1) {
            hair=band_mask(x,53.0,82.0,1.0)*band_mask(y,1410.0,1462.0,6.0)*smoothstep(68.0,70.0,z)+band_mask(x,64.0,80.0,1.5)*band_mask(z,44.0,66.0,2.0)*band_mask(y,1410.0,1462.0,5.0);
            if (z < -98.0 && y>1230.0) hair=1.0;
        }
        if (outfit==2 && x>82.0 && z>28.0 && y<1440.0) hair=1.0;
        if (outfit==3 && y>1550.0 && x>64.0 && z<0.0) hair=1.0;
        if (outfit==0 && z < -102.0) hair=1.0;
        if (y>1515.0 && z < -48.0 && x<66.0) hair=1.0;
        c=mix(c,vec3(0.24,0.127,0.094)+c*0.055,hair*smoothstep(0.35,0.57,c.g));
    }
    return c;
}
#include "res://shaders/character_light.gdshaderinc"
