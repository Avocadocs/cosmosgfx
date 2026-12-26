module cosmosgfx

import math
import strconv

// Color with components between 0 and 1 (sRGB encoded)
pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1.0
}

pub fn rgb(r u8, g u8, b u8) Color {
	return Color{
		r: f32(r) / 255.0
		g: f32(g) / 255.0
		b: f32(b) / 255.0
	}
}

pub fn rgba(r f32, g f32, b f32, a f32) Color {
	return Color{
		r: f32(r) / 255.0
		g: f32(g) / 255.0
		b: f32(b) / 255.0
		a: f32(a) / 255.0
	}
}

pub fn hex(value u32) Color {
	return Color{
		r: f32((value >> 16) & 0xFF) / 255.0
		g: f32((value >> 8) & 0xFF) / 255.0
		b: f32(value & 0xFF) / 255.0
	}
}

pub fn hexa(value u32) Color {
	return Color{
		r: f32((value >> 24) & 0xFF) / 255.0
		g: f32((value >> 16) & 0xFF) / 255.0
		b: f32((value >> 8) & 0xFF) / 255.0
		a: f32(value & 0xFF) / 255.0
	}
}

pub fn hex_str(s string) !Color {
	mut h := s.trim_space().trim_left('#')

	if h.len == 3 || h.len == 4 {
		mut expanded := ''
		for c in h {
			expanded += c.ascii_str() + c.ascii_str()
		}
		h = expanded
	}

	if h.len != 6 && h.len != 8 {
		return error('invalid hex color: "${s}"')
	}

	v := strconv.parse_uint(h, 16, 64)!

	if h.len == 6 {
		return hex(u32(v))
	}

	return hexa(u32(v))
}

fn hsl_channel(n f64, h f64, amp f64, l f64) f64 {
	k := math.fmod(n + h / 30.0, 12.0)
	return l - amp * math.max(-1.0, math.min(math.min(k - 3.0, 9.0 - k), 1.0))
}

pub fn hsl(h f32, s f32, l f32) Color {
	return hsla(h, s, l, 1.0)
}

pub fn hsla(h f32, s f32, l f32, a f32) Color {
	mut hh := math.fmod(f64(h), 360.0)

	if hh < 0 {
		hh += 360.0
	}

	ss := clamp01(f64(s))
	ll := clamp01(f64(l))
	amp := ss * math.min(ll, 1.0 - ll)

	return Color{
		r: f32(hsl_channel(0, hh, amp, ll))
		g: f32(hsl_channel(8, hh, amp, ll))
		b: f32(hsl_channel(4, hh, amp, ll))
		a: a
	}
}

pub fn oklab(l f32, a f32, b f32) Color {
	return oklaba(l, a, b, 1.0)
}

pub fn oklaba(l f32, a f32, b f32, alpha f32) Color {
	ll := f64(l)
	aa := f64(a)
	bb := f64(b)

	l_ := ll + 0.3963377774 * aa + 0.2158037573 * bb
	m_ := ll - 0.1055613458 * aa - 0.0638541728 * bb
	s_ := ll - 0.0894841775 * aa - 1.2914855480 * bb

	lc := l_ * l_ * l_
	mc := m_ * m_ * m_
	sc := s_ * s_ * s_

	// linear sRGB
	lr := 4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc
	lg := -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc
	lb := -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc

	return Color{
		r: f32(clamp01(srgb_encode(lr)))
		g: f32(clamp01(srgb_encode(lg)))
		b: f32(clamp01(srgb_encode(lb)))
		a: alpha
	}
}

pub fn oklch(l f32, c f32, h f32) Color {
	return oklcha(l, c, h, 1.0)
}

pub fn oklcha(l f32, c f32, h f32, alpha f32) Color {
	hr := math.radians(f64(h))
	return oklaba(l, f32(f64(c) * math.cos(hr)), f32(f64(c) * math.sin(hr)), alpha)
}

fn clamp01(x f64) f64 {
	if x < 0.0 {
		return 0.0
	}
	if x > 1.0 {
		return 1.0
	}
	return x
}

fn srgb_encode(c f64) f64 {
	if c <= 0.0031308 {
		return 12.92 * c
	}
	return 1.055 * math.pow(c, 1.0 / 2.4) - 0.055
}

fn unorm8(x f32) u8 {
	if x <= 0.0 {
		return 0
	}
	if x >= 1.0 {
		return 255
	}
	return u8(x * 255.0 + 0.5)
}
