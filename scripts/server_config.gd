extends RefCounted
## Where the BulletMan cloud server and the download page are. The game asks
## SERVERS_URL (a small file on the download page) when it starts, so the server's
## address can change without everyone downloading a new copy. FALLBACK_SERVERS is
## used when that can't be reached.
##
## servers.json looks like:
##   {"servers": [{"name": "BulletMan Sydney", "address": "203.0.113.7:24680"}],
##    "download": "https://joewright329.github.io/bulletman/"}
## One address covers a cloud server's games (ports 24680-24682, 2 used by default): the Join list asks all three.
## The newest build comes from GitHub's latest release (update_check.gd): older copies
## show "new version out" on the title screen.

const DOWNLOAD_PAGE := "https://joewright329.github.io/bulletman/"
const SERVERS_URL := "https://joewright329.github.io/bulletman/servers.json"
const LATEST_RELEASE_API := "https://api.github.com/repos/joewright329/bulletman/releases/latest"
const FALLBACK_SERVERS: Array = []   # e.g. [{"name": "BulletMan Sydney", "address": "203.0.113.7:24680"}]
## The open-match list (scripts/match_finder.gd) asks these. Filled from FALLBACK_SERVERS.
const DEFAULT_SERVERS: Array = []    # ["host:port"]


## "host:port" of every known server, for the open-match list (asks each one every cycle).
static func server_addresses() -> Array:
	var out: Array = []
	if OS.has_environment("BM_SERVERS"):  # testing: BM_SERVERS=127.0.0.1:25720,other:24680
		out.append_array(Array(OS.get_environment("BM_SERVERS").split(",", false)))
	for s in known_servers():
		var a := str(s.get("address", ""))
		if a != "" and not a in out:
			out.append(a if ":" in a else a + ":24680")
	for a in DEFAULT_SERVERS:
		if not a in out:
			out.append(a)
	return out


## Is this address (as typed or picked on Join) one of the known servers?
static func is_known_server(addr: String) -> bool:
	if addr == "":
		return false
	var host := addr.get_slice(":", 0)
	for s in known_servers():
		if str(s.get("address", "")).get_slice(":", 0) == host:
			return true
	return false


## The servers to show on Join: from servers.json (fetched by update_check.gd), else the fallback.
static func known_servers() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var check: Node = tree.root.get_node_or_null("UpdateCheck") if tree else null
	if check and check.get("servers") is Array and not (check.get("servers") as Array).is_empty():
		return check.servers
	return FALLBACK_SERVERS
