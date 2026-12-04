shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#define CUTOUT
#include "include/wet_surface_body.gdshaderinc"
