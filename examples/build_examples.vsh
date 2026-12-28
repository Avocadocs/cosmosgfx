#!/usr/bin/env -S v run

import os

const examples_dir = './'
const build_dir = 'build'

os.mkdir_all(build_dir) or {
	eprintln('Failed to create ${build_dir}: ${err}')
	exit(1)
}

ext := if os.user_os() == 'windows' { '.exe' } else { '' }
files := os.walk_ext(examples_dir, '.v')

mut built := 0
mut failed := 0

for file in files {
	name := os.file_name(file)

	stem := name.all_before_last('.v')
	out_path := os.join_path(build_dir, '${stem}${ext}')

	res := os.exec(['v', '-o', out_path, file])

	if res.exit_code != 0 {
		eprintln('FAIL ${file}\n${res.output.trim_space()}')
		failed++
		continue
	}

	println('OK  ${file} -> ${out_path}')
	built++
}

println('\nDone: ${built} built, ${failed} failed.')

if failed > 0 {
	exit(1)
}
