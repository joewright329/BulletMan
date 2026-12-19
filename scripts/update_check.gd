extends Node
## On start, fetches servers.json from the download page (ServerConfig.SERVERS_URL),
## with the cloud server's address for the Join screen, and asks GitHub for the newest
## release (tag "build-<Version.BUILD>", tools/publish_release.sh), so an old copy can
## say "a new version is out". main.gd adds it to the root as "UpdateCheck".
## The last answer is kept in user://servers_cache.json for when the page can't be reached.

signal checked   # servers / latest are ready (from the page or the cache)

const ServerConfig := preload("res://scripts/server_config.gd")
const Version := preload("res://scripts/version.gd")
const CACHE := "user://servers_cache.json"

var servers: Array = []      # [{"name": ..., "address": "1.2.3.4:24680"}]
var latest := ""             # newest build id, "" if unknown
var download := ServerConfig.DOWNLOAD_PAGE
var _http: HTTPRequest
var _rel: HTTPRequest


func _ready() -> void:
	_use(_read_cache())
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_done)
	if _http.request(ServerConfig.SERVERS_URL + "?v=" + Version.BUILD) != OK:
		checked.emit()
	_rel = HTTPRequest.new()
	_rel.timeout = 8.0
	add_child(_rel)
	_rel.request_completed.connect(_on_release)
	_rel.request(ServerConfig.LATEST_RELEASE_API, ["Accept: application/vnd.github+json", "User-Agent: BulletMan"])


func _on_release(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if d is Dictionary and str(d.get("tag_name", "")).begins_with("build-"):
		latest = str(d["tag_name"]).trim_prefix("build-").substr(0, 40)
		checked.emit()


## True when the page says there's a newer build than this one.
func update_available() -> bool:
	return latest != "" and Version.BUILD != "dev" and latest != Version.BUILD


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var d = JSON.parse_string(body.get_string_from_utf8())
		if d is Dictionary:
			_use(d)
			var f := FileAccess.open(CACHE, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(d))
	checked.emit()


func _use(d: Variant) -> void:
	if not d is Dictionary:
		return
	var list: Array = []
	for s in d.get("servers", []):
		if s is Dictionary and str(s.get("address", "")) != "":
			list.append({"name": str(s.get("name", "BulletMan server")).substr(0, 40), "address": str(s["address"]).substr(0, 80)})
	servers = list
	if str(d.get("latest", "")) != "":
		latest = str(d["latest"]).substr(0, 40)
	var dl := str(d.get("download", ""))
	if dl.begins_with("https://"):
		download = dl


func _read_cache() -> Variant:
	if not FileAccess.file_exists(CACHE):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(CACHE))
