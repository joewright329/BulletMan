extends Node
## The vote for the next match, shown on the post-match screen. The host offers three
## options (playlists.gd), everyone presses 1, 2 or 3 (or clicks), and the host counts.
## Most votes wins; a tie (or nobody voting) is settled at random among the leaders.
## Playtest bots and the host's fill bots vote at random.

signal changed  # options or counts changed: the post-match screen redraws its cards

var options: Array = []      # [{map, mode}] while a vote is open, else []
var counts: Array = []       # votes per option
var my_vote := -1
var _votes := {}             # host: peer id -> option index
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("match_vote")
	_rng.randomize()


static func find(tree: SceneTree) -> Node:
	for n in tree.get_nodes_in_group("match_vote"):
		return n
	return null


func is_open() -> bool:
	return not options.is_empty()


## Host: start a vote on these options. Fill bots vote straight away.
func server_open(opts: Array, bot_ids: Array) -> void:
	if not multiplayer.is_server():
		return
	_votes.clear()
	for id in bot_ids:
		_votes[id] = _rng.randi_range(0, opts.size() - 1)
	_open.rpc(opts)
	_sync.rpc(_counts(opts.size()))


@rpc("authority", "call_local", "reliable")
func _open(opts: Array) -> void:
	options = opts
	counts = []
	counts.resize(opts.size())
	counts.fill(0)
	my_vote = -1
	changed.emit()
	if Net.bot and not opts.is_empty():  # playtest bot: vote after a moment
		get_tree().create_timer(_rng.randf_range(1.0, 4.0)).timeout.connect(
			func() -> void: cast(_rng.randi_range(0, opts.size() - 1)))


## Host: someone joined (or rejoined) while a vote is open: show them the cards.
func server_send_to(id: int) -> void:
	if not multiplayer.is_server() or not is_open() or id == 1:
		return
	_open.rpc_id(id, options)
	_sync.rpc_id(id, _counts(options.size()))


## Anyone: vote for option i (you can change your mind until it closes).
func cast(i: int) -> void:
	if not is_open() or i < 0 or i >= options.size():
		return
	my_vote = i
	changed.emit()
	_cast.rpc_id(1, i)


@rpc("any_peer", "call_local", "reliable")
func _cast(i: int) -> void:
	if not multiplayer.is_server() or not is_open() or i < 0 or i >= options.size():
		return
	var who := multiplayer.get_remote_sender_id()
	_votes[who] = i
	_sync.rpc(_counts(options.size()))


func _counts(n: int) -> Array:
	var c: Array = []
	c.resize(n)
	c.fill(0)
	for id in _votes.keys():
		c[int(_votes[id])] += 1
	return c


@rpc("authority", "call_local", "reliable")
func _sync(c: Array) -> void:
	counts = c
	changed.emit()


## Host: close the vote and return the winning option ({} if none was open).
func server_close() -> Dictionary:
	if not multiplayer.is_server() or not is_open():
		return {}
	var c := _counts(options.size())
	var best := -1
	var leaders: Array = []
	for i in c.size():
		if int(c[i]) > best:
			best = int(c[i])
			leaders = [i]
		elif int(c[i]) == best:
			leaders.append(i)
	var won: Dictionary = options[leaders[_rng.randi_range(0, leaders.size() - 1)]]
	if Net.bot:
		print("VOTE %s -> %s on %s" % [str(c), won["mode"], won["map"]])
	_close.rpc(won)
	return won


signal decided(choice: Dictionary)


@rpc("authority", "call_local", "reliable")
func _close(won: Dictionary) -> void:
	options = []
	counts = []
	decided.emit(won)
	changed.emit()
