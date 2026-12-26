module cosmosgfx

import math
import x.ttf

// outline.v: glyph outlines and Slug band building.
//
// Pure functions: TrueType contours become quadratic curves, and curves are
// sorted into the horizontal and vertical bands the fragment shader walks.
// Nothing here touches the GPU, which keeps it easy to test.

const text_line_epsilon = f32(0.125)

struct TextBounds {
mut:
	x_min f32
	y_min f32
	x_max f32
	y_max f32
}

struct TextQuadCurve {
	p0x f32
	p0y f32
	p1x f32
	p1y f32
	p2x f32
	p2y f32
}

struct TextOutline {
	curves []TextQuadCurve
	bounds TextBounds
}

struct TextBandEntry {
mut:
	curve_indices []int
}

struct TextGlyphBands {
mut:
	h_bands []TextBandEntry
	v_bands []TextBandEntry
	h_count int
	v_count int
}

fn text_f32_min3(a f32, b f32, c f32) f32 {
	if a < b {
		return if a < c { a } else { c }
	}
	return if b < c { b } else { c }
}

fn text_f32_max3(a f32, b f32, c f32) f32 {
	if a > b {
		return if a > c { a } else { c }
	}
	return if b > c { b } else { c }
}

fn text_imax(a int, b int) int {
	return if a > b { a } else { b }
}

fn text_imin(a int, b int) int {
	return if a < b { a } else { b }
}

// line_to_quadratic represents a straight line as a quadratic. Perfectly
// degenerate quadratics confuse Slug's root-eligibility test on diagonal
// segments, so diagonal lines are bowed by an imperceptible amount.
fn line_to_quadratic(x0 f32, y0 f32, x1 f32, y1 f32) TextQuadCurve {
	mx := (x0 + x1) * 0.5
	my := (y0 + y1) * 0.5
	dx := x1 - x0
	dy := y1 - y0

	if math.abs(dx) > 0.1 && math.abs(dy) > 0.1 {
		length := f32(math.sqrt(dx * dx + dy * dy))
		if length > 0.0 {
			inv_length := text_line_epsilon / length
			return TextQuadCurve{
				p0x: x0
				p0y: y0
				p1x: mx - dy * inv_length
				p1y: my + dx * inv_length
				p2x: x1
				p2y: y1
			}
		}
	}

	return TextQuadCurve{
		p0x: x0
		p0y: y0
		p1x: mx
		p1y: my
		p2x: x1
		p2y: y1
	}
}

fn extract_text_outline(points []ttf.Point, contour_ends []u16) TextOutline {
	if points.len == 0 || contour_ends.len == 0 {
		return TextOutline{}
	}

	mut x_min := f32(1.0e30)
	mut y_min := f32(1.0e30)
	mut x_max := f32(-1.0e30)
	mut y_max := f32(-1.0e30)
	for p in points {
		fx := f32(p.x)
		fy := f32(p.y)
		if fx < x_min {
			x_min = fx
		}
		if fy < y_min {
			y_min = fy
		}
		if fx > x_max {
			x_max = fx
		}
		if fy > y_max {
			y_max = fy
		}
	}

	mut curves := []TextQuadCurve{}
	mut start := 0
	for end_u16 in contour_ends {
		end := int(end_u16)
		if end < start || end >= points.len {
			start = end + 1
			continue
		}
		extract_text_contour(points[start..end + 1], mut curves)
		start = end + 1
	}

	if x_min > x_max {
		// No points at all (should not happen because of the early return).
		x_min = 0.0
		y_min = 0.0
		x_max = 0.0
		y_max = 0.0
	}

	return TextOutline{
		curves: curves
		bounds: TextBounds{
			x_min: x_min
			y_min: y_min
			x_max: x_max
			y_max: y_max
		}
	}
}

// extract_text_contour walks one TrueType contour and appends quadratic
// segments. Off-curve points are controls; runs of two off-curve points use
// their midpoint as an implied on-curve point.
fn extract_text_contour(points []ttf.Point, mut curves []TextQuadCurve) {
	n := points.len
	if n < 2 {
		return
	}

	mut first_on := -1
	for i, p in points {
		if p.on_curve {
			first_on = i
			break
		}
	}

	mut start_x := f32(0)
	mut start_y := f32(0)
	if first_on >= 0 {
		start_x = f32(points[first_on].x)
		start_y = f32(points[first_on].y)
	} else {
		// Every point is off-curve: the implied start is the midpoint between
		// the last and the first control point.
		start_x = (f32(points[n - 1].x) + f32(points[0].x)) * 0.5
		start_y = (f32(points[n - 1].y) + f32(points[0].y)) * 0.5
	}

	mut cur_x := start_x
	mut cur_y := start_y
	mut i := if first_on >= 0 { first_on } else { 0 }
	mut steps := 0

	for steps < n {
		p1 := points[i % n]
		if p1.on_curve {
			x1 := f32(p1.x)
			y1 := f32(p1.y)
			dx := x1 - cur_x
			dy := y1 - cur_y
			if math.abs(dx) > 0.1 || math.abs(dy) > 0.1 {
				curves << line_to_quadratic(cur_x, cur_y, x1, y1)
			}
			cur_x = x1
			cur_y = y1
			i++
			steps++
		} else {
			p2 := points[(i + 1) % n]
			ctrl_x := f32(p1.x)
			ctrl_y := f32(p1.y)
			mut end_x := f32(0)
			mut end_y := f32(0)
			if p2.on_curve {
				end_x = f32(p2.x)
				end_y = f32(p2.y)
				i += 2
				steps += 2
			} else {
				end_x = (ctrl_x + f32(p2.x)) * 0.5
				end_y = (ctrl_y + f32(p2.y)) * 0.5
				i++
				steps++
			}
			curves << TextQuadCurve{
				p0x: cur_x
				p0y: cur_y
				p1x: ctrl_x
				p1y: ctrl_y
				p2x: end_x
				p2y: end_y
			}
			cur_x = end_x
			cur_y = end_y
		}
	}

	// Close the contour back to the starting point.
	dx := start_x - cur_x
	dy := start_y - cur_y
	if math.abs(dx) > 0.1 || math.abs(dy) > 0.1 {
		curves << line_to_quadratic(cur_x, cur_y, start_x, start_y)
	}
}

fn build_text_bands(curves []TextQuadCurve, bounds TextBounds, band_count int) TextGlyphBands {
	width := bounds.x_max - bounds.x_min
	height := bounds.y_max - bounds.y_min

	mut h_bands := []TextBandEntry{len: band_count}
	mut v_bands := []TextBandEntry{len: band_count}

	for ci, c in curves {
		cy_min := text_f32_min3(c.p0y, c.p1y, c.p2y)
		cy_max := text_f32_max3(c.p0y, c.p1y, c.p2y)
		cx_min := text_f32_min3(c.p0x, c.p1x, c.p2x)
		cx_max := text_f32_max3(c.p0x, c.p1x, c.p2x)

		if height > 0.0 {
			b0 := text_imax(0, int(math.floor((cy_min - bounds.y_min) / height * f32(band_count))))
			b1 := text_imin(band_count - 1, int(math.floor((cy_max - bounds.y_min) / height *
				f32(band_count))))
			for b := b0; b <= b1; b++ {
				h_bands[b].curve_indices << ci
			}
		}

		if width > 0.0 {
			b0 := text_imax(0, int(math.floor((cx_min - bounds.x_min) / width * f32(band_count))))
			b1 := text_imin(band_count - 1, int(math.floor((cx_max - bounds.x_min) / width *
				f32(band_count))))
			for b := b0; b <= b1; b++ {
				v_bands[b].curve_indices << ci
			}
		}
	}

	return TextGlyphBands{
		h_bands: h_bands
		v_bands: v_bands
		h_count: band_count
		v_count: band_count
	}
}
