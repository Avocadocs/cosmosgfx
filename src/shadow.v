module cosmosgfx

pub struct Shadow {
pub:
	offset_x f32
	offset_y f32
	blur     f32
	spread   f32
	color    Color = Color{
		a: 0
	}
}

pub fn (s Shadow) enabled() bool {
	return s.color.a > 0
}

fn (s Shadow) sigma() f32 {
	sigma := s.blur * 0.5

	return if sigma < 0.5 { 0.5 } else { sigma }
}

struct ShadowGeometry {
	x      f32
	y      f32
	w      f32
	h      f32
	half_w f32
	half_h f32
	radius f32
	sigma  f32
}

fn shadow_geometry(sx f32, sy f32, sw f32, sh f32, radius f32, s Shadow) ShadowGeometry {
	sigma := s.sigma()
	half_w := sw * 0.5 + s.spread
	half_h := sh * 0.5 + s.spread
	margin := sigma + 1.0
	cx := sx + sw * 0.5 + s.offset_x
	cy := sy + sh * 0.5 + s.offset_y
	mut r := radius + s.spread
	if r < 0.0 {
		r = 0.0
	}
	return ShadowGeometry{
		x:      cx - half_w - margin
		y:      cy - half_h - margin
		w:      (half_w + margin) * 2.0
		h:      (half_h + margin) * 2.0
		half_w: half_w
		half_h: half_h
		radius: r
		sigma:  sigma
	}
}

fn shadow_color_parts(c Color) (f32, f32, f32, f32) {
	return f32(c.r) / 255.0, f32(c.g) / 255.0, f32(c.b) / 255.0, f32(c.a) / 255.0
}

// draw_shadow_rect emits a rounded-box silhouette shadow. It does not draw the
// source rectangle; use draw_rect_with_shadow for shadow + object.
pub fn (mut ctx Context) draw_shadow_rect(x f32, y f32, w f32, h f32, radius f32, s Shadow) {
	if !s.enabled() || w <= 0.0 || h <= 0.0 {
		return
	}
	g := shadow_geometry(x, y, w, h, radius, s)
	ctx.emit_shadow(g, .shadow_rect, s)
}

// draw_shadow_circle emits an exact circular silhouette shadow.
pub fn (mut ctx Context) draw_shadow_circle(cx f32, cy f32, r f32, s Shadow) {
	if !s.enabled() || r <= 0.0 {
		return
	}
	g := shadow_geometry(cx - r, cy - r, r * 2.0, r * 2.0, 0.0, s)
	ctx.emit_shadow(g, .shadow_circle, s)
}

fn (mut ctx Context) emit_shadow(g ShadowGeometry, kind PrimitiveKind, s Shadow) {
	if g.w <= 0.0 || g.h <= 0.0 || g.half_w <= 0.0 || g.half_h <= 0.0 {
		return
	}
	ctx.emit(new_shadow_primitive(g, kind, s))
}
