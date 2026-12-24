extends RefCounted

var isolated := false
var fuse_installed := false
var energized := false


func isolate() -> String:
	if isolated:
		return "already_isolated"
	isolated = true
	return "isolated"


func install_fuse() -> String:
	if not isolated:
		return "needs_isolation"
	if fuse_installed:
		return "already_installed"
	fuse_installed = true
	return "installed"


# Balancing the load is the last job: it needs the fuse, and it switches the branch on at once.
func balance() -> String:
	if not fuse_installed:
		return "needs_fuse"
	if energized:
		return "already_done"
	energized = true
	return "done"


func capture_state() -> Dictionary:
	return {
		"isolated": isolated, "fuse_installed": fuse_installed, "energized": energized,
	}


func restore_state(state: Dictionary) -> void:
	isolated = state["isolated"]
	fuse_installed = state["fuse_installed"]
	energized = state["energized"]
