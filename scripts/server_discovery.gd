extends Node
## Dedicated server: answers "is there a game here?" so the Join screen's open-match
## list can show this server (name, map, mode, players, password).
##
## Same protocol as scripts/match_finder.gd: a game asks with the UDP packet
## "BULLETMAN?1" to the server's game port + 10 (24690 by default) and gets back
## "BULLETMAN!1" followed by one match as JSON (Server.info()).

const ASK := "BULLETMAN?1"
const ANSWER := "BULLETMAN!1"
const PORT_OFFSET := 10

var server: Node   # server.gd
var _udp := PacketPeerUDP.new()
var _ok := false


func _ready() -> void:
	var port := Net.test_port + PORT_OFFSET
	_ok = _udp.bind(port) == OK
	if not _ok:
		push_warning("Server discovery: couldn't open UDP port %d (the open-match list won't see this server)" % port)


func _process(_delta: float) -> void:
	if not _ok:
		return
	var n := 0
	while _udp.get_available_packet_count() > 0 and n < 32:  # a few each frame, so a flood can't stall the game
		n += 1
		var pkt := _udp.get_packet()
		if pkt.get_string_from_utf8().begins_with(ASK):
			_udp.set_dest_address(_udp.get_packet_ip(), _udp.get_packet_port())
			_udp.put_packet((ANSWER + JSON.stringify(server.info())).to_utf8_buffer())


func _exit_tree() -> void:
	_udp.close()
