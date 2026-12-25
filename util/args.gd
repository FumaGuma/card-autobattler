class_name Args
extends RefCounted


## Parses user args after a bare `--`: `--key=value` pairs into a Dictionary.
static func parse() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			out[parts[0]] = parts[1]
	return out
