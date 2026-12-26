module cosmosgfx

import sokol.gfx
import sokol.sapp

#include "@VMODROOT/src/shaders/primitive.h"

fn C.primitive_shader_desc(gfx.Backend) &gfx.ShaderDesc

// renderer.v: the GPU side of a frame.
//
//   Renderer          owns the pipeline, buffers and bindings
//   init()            creates them once, after gfx.setup()
//   prepare_frame()   uploads what the CPU built into ctx.frame (before begin_pass)
//   draw_frame()      issues the single instanced draw call, then resets the frame
//
// Nothing here knows about rectangles, text or images: it only moves
// Primitives, paints, clips and transforms to the GPU.

// QuadVertex is one corner of the static unit quad shared by every instance.
struct QuadVertex {
	x f32
	y f32
}

struct Renderer {
mut:
	pipeline        gfx.Pipeline
	bindings        gfx.Bindings
	vertex_buffer   gfx.Buffer
	instance_buffer gfx.Buffer

	paint_buffer  gfx.Buffer
	paint2_buffer gfx.Buffer
	clip_buffer   gfx.Buffer

	transform_image   gfx.Image
	transform_sampler gfx.Sampler
}

fn create_primitive_pipeline() gfx.Pipeline {
	mut pipeline_desc := gfx.PipelineDesc{}
	unsafe { vmemset(&pipeline_desc, 0, int(sizeof(pipeline_desc))) }

	pipeline_desc.shader = gfx.make_shader(voidptr(C.primitive_shader_desc(gfx.query_backend())))

	// --- Buffer 0: static quad vertices (per vertex) ---
	pipeline_desc.layout.buffers[0] = gfx.VertexBufferLayoutState{
		stride:    int(sizeof(QuadVertex))
		step_func: .per_vertex
		step_rate: 1
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_pos] = gfx.VertexAttrDesc{
		buffer_index: 0
		offset:       0
		format:       .float2
	}

	// --- Buffer 1: primitives (per instance, 5x vec4 = 80 bytes) ---
	pipeline_desc.layout.buffers[1] = gfx.VertexBufferLayoutState{
		stride:    int(sizeof(Primitive))
		step_func: .per_instance
		step_rate: 1
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_p0] = gfx.VertexAttrDesc{
		buffer_index: 1
		offset:       0
		format:       .float4
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_p1] = gfx.VertexAttrDesc{
		buffer_index: 1
		offset:       16
		format:       .float4
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_p2] = gfx.VertexAttrDesc{
		buffer_index: 1
		offset:       32
		format:       .float4
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_p3] = gfx.VertexAttrDesc{
		buffer_index: 1
		offset:       48
		format:       .float4
	}
	pipeline_desc.layout.attrs[C.ATTR_vs_p4] = gfx.VertexAttrDesc{
		buffer_index: 1
		offset:       64
		format:       .float4
	}

	// Premultiplied alpha: shaders/primitive.glsl finish() outputs rgb * a, so the
	// source factor is ONE. If you set OUTPUT_PREMULTIPLIED to 0 in the shader,
	// switch the two source factors back to .src_alpha.
	pipeline_desc.colors[0].blend.enabled = true
	pipeline_desc.colors[0].blend.src_factor_rgb = .one
	pipeline_desc.colors[0].blend.dst_factor_rgb = .one_minus_src_alpha
	pipeline_desc.colors[0].blend.src_factor_alpha = .one
	pipeline_desc.colors[0].blend.dst_factor_alpha = .one_minus_src_alpha

	return gfx.make_pipeline(&pipeline_desc)
}

// Layout must match the vs_params uniform block in shaders/primitive.glsl.
@[packed]
struct VsParams {
mut:
	proj [16]f32
}

// ---------------------------------------------------------------------------
// Creation
// ---------------------------------------------------------------------------

// init creates the pipeline, buffers and bindings. It must run after
// gfx.setup() and after the textures it binds exist: the image atlas, the
// Slug glyph caches and the gradient texture.
fn (mut r Renderer) init(images &ImageManager, glyphs &GlyphStore, gradients &GradientCache) {
	r.pipeline = create_primitive_pipeline()

	quad_vertices := [
		QuadVertex{0.0, 0.0}, // top-left
		QuadVertex{1.0, 0.0}, // top-right
		QuadVertex{1.0, 1.0}, // bottom-right
		QuadVertex{0.0, 0.0}, // top-left
		QuadVertex{1.0, 1.0}, // bottom-right
		QuadVertex{0.0, 1.0}, // bottom-left
	]

	vertex_buf_desc := gfx.BufferDesc{
		data:  gfx.Range{
			ptr:  quad_vertices.data
			size: uint(6 * int(sizeof(QuadVertex)))
		}
		usage: .immutable
		type:  .vertexbuffer
	}
	r.vertex_buffer = gfx.make_buffer(&vertex_buf_desc)

	instance_buf_desc := gfx.BufferDesc{
		size:  uint(max_primitives * int(sizeof(Primitive)))
		usage: .dynamic
		type:  .vertexbuffer
	}
	r.instance_buffer = gfx.make_buffer(&instance_buf_desc)

	paint_buf_desc := gfx.BufferDesc{
		size:  uint(max_primitives * int(sizeof(PaintRecord)))
		usage: .dynamic
		type:  .storagebuffer
	}
	r.paint_buffer = gfx.make_buffer(&paint_buf_desc)
	r.paint2_buffer = gfx.make_buffer(&paint_buf_desc)

	clip_buf_desc := gfx.BufferDesc{
		size:  uint(max_clip_nodes * int(sizeof(ClipNode)))
		usage: .dynamic
		type:  .storagebuffer
	}
	r.clip_buffer = gfx.make_buffer(&clip_buf_desc)

	mut xform_img_desc := gfx.ImageDesc{
		width:        2
		height:       max_transforms
		pixel_format: .rgba32f
		usage:        .dynamic
		label:        &char(c'transform-texture')
	}
	r.transform_image = gfx.make_image(&xform_img_desc)
	r.transform_sampler = gfx.make_sampler(&gfx.SamplerDesc{
		min_filter: .nearest
		mag_filter: .nearest
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
		label:      &char(c'transform-sampler')
	})

	r.bindings.vertex_buffers[0] = r.vertex_buffer
	r.bindings.vertex_buffers[1] = r.instance_buffer
	r.bindings.fs.storage_buffers[C.SLOT_clipss] = r.clip_buffer
	r.bindings.fs.storage_buffers[C.SLOT_paintss] = r.paint_buffer
	r.bindings.fs.storage_buffers[C.SLOT_paint2ss] = r.paint2_buffer

	// Textures and samplers that never change after creation.
	r.bindings.fs.images[C.SLOT_grad_tex] = gradients.texture
	r.bindings.fs.samplers[C.SLOT_smp] = images.sampler
	r.bindings.fs.samplers[C.SLOT_curve_smp] = glyphs.curve_sampler
	r.bindings.fs.samplers[C.SLOT_band_smp] = glyphs.band_sampler

	r.bind_growing_textures(images, glyphs)
}

// The atlas and the Slug glyph textures are recreated when they grow, so these
// bindings are refreshed every frame. This is a cheap struct assignment.
fn (mut r Renderer) bind_growing_textures(images &ImageManager, glyphs &GlyphStore) {
	r.bindings.fs.images[C.SLOT_atlas_tex] = images.atlas.texture
	r.bindings.fs.images[C.SLOT_curve_tex] = glyphs.curve_image
	r.bindings.fs.images[C.SLOT_band_tex] = glyphs.band_image
	r.bindings.vs.images[C.SLOT_xform_tex] = r.transform_image
	r.bindings.vs.samplers[C.SLOT_xform_smp] = r.transform_sampler
}

// ---------------------------------------------------------------------------
// Upload
// ---------------------------------------------------------------------------

// prepare_frame performs every GPU upload before the render pass starts:
// pending images/atlas growth, gradient updates, the instance stream, paints,
// clips and transforms.
fn (mut ctx Context) prepare_frame() {
	ctx.images.prepare()
	ctx.gradients.update_gpu_texture()
	ctx.glyph_store.prepare()

	ctx.upload_instances()
	ctx.upload_paints()
	ctx.upload_clips()
	ctx.upload_transforms()
	ctx.renderer.bind_growing_textures(&ctx.images, &ctx.glyph_store)
}

fn (mut ctx Context) upload_instances() {
	if ctx.frame.instances.len == 0 {
		return
	}
	gfx.update_buffer(ctx.renderer.instance_buffer, gfx.Range{
		ptr:  ctx.frame.instances.data
		size: uint(ctx.frame.instances.len * int(sizeof(Primitive)))
	})
}

fn (mut ctx Context) upload_paints() {
	if ctx.frame.paints.len == 0 {
		return
	}
	gfx.update_buffer(ctx.renderer.paint_buffer, gfx.Range{
		ptr:  ctx.frame.paints.data
		size: uint(ctx.frame.paints.len * int(sizeof(PaintData)))
	})
	gfx.update_buffer(ctx.renderer.paint2_buffer, gfx.Range{
		ptr:  ctx.frame.paints2.data
		size: uint(ctx.frame.paints2.len * int(sizeof(PaintData)))
	})
}

fn (mut ctx Context) upload_clips() {
	if !ctx.frame.clip_dirty {
		return
	}
	if ctx.frame.clip_nodes.len > 0 {
		gfx.update_buffer(ctx.renderer.clip_buffer, gfx.Range{
			ptr:  ctx.frame.clip_nodes.data
			size: uint(ctx.frame.clip_nodes.len * int(sizeof(ClipNode)))
		})
	}
	ctx.frame.clip_dirty = false
}

fn (mut ctx Context) upload_transforms() {
	if !ctx.frame.transform_dirty {
		return
	}
	mut xform_data := []Transform2D{len: max_transforms}
	for i, t in ctx.frame.transforms {
		xform_data[i] = t
	}
	mut image_data := gfx.ImageData{}
	image_data.subimage[0][0] = gfx.Range{
		ptr:  xform_data.data
		size: uint(max_transforms * int(sizeof(Transform2D)))
	}
	gfx.update_image(ctx.renderer.transform_image, &image_data)
	ctx.frame.transform_dirty = false
}

// ---------------------------------------------------------------------------
// Draw
// ---------------------------------------------------------------------------

// draw_frame emits the single instanced draw call. It must be called between
// begin_pass/end_pass after prepare_frame(). It ends the frame: every list the
// primitives pointed into is cleared afterwards.
fn (mut ctx Context) draw_frame() {
	if ctx.frame.instances.len > 0 {
		gfx.apply_pipeline(ctx.renderer.pipeline)

		proj := ortho(0, f32(sapp.width()), f32(sapp.height()), 0, -1, 1)
		params := VsParams{
			proj: proj
		}

		gfx.apply_bindings(ctx.renderer.bindings)
		gfx.apply_uniforms(.vs, 0, gfx.Range{
			ptr:  &params
			size: uint(sizeof(VsParams))
		})
		gfx.draw(0, 6, ctx.frame.instances.len)
	}

	ctx.reset_frame()
}

fn ortho(left f32, right f32, bottom f32, top f32, near f32, far f32) [16]f32 {
	mut m := [16]f32{}
	m[0] = 2.0 / (right - left)
	m[5] = 2.0 / (top - bottom)
	m[10] = -2.0 / (far - near)
	m[12] = -(right + left) / (right - left)
	m[13] = -(top + bottom) / (top - bottom)
	m[14] = -(far + near) / (far - near)
	m[15] = 1.0
	return m
}
