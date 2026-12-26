module cosmosgfx

import sokol.gfx

fn make_nearest_sampler(label string) gfx.Sampler {
	return gfx.make_sampler(&gfx.SamplerDesc{
		min_filter: .nearest
		mag_filter: .nearest
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
		label:      &char(label.str)
	})
}

fn make_linear_sampler(label string) gfx.Sampler {
	return gfx.make_sampler(&gfx.SamplerDesc{
		min_filter: .linear
		mag_filter: .linear
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
		label:      &char(label.str)
	})
}
