class_name WebDoor
extends RefCounted

## Lets a browser on the home network into a game hosted by the native version. One secure port
## serves the web build, and passes the page's WebSocket on to the game itself, so the visitor
## accepts our home-made certificate once and is in. (Browsers give a game sound only on a secure
## page, and some remember an accepted certificate for one port only.) A plain port next to it
## sends whoever types the bare address on to the secure one.
##
## Runs on its own thread: the traffic doesn't wait for frames, and a loading host still answers.

const PLAIN_PORT := 8062
const SECURE_PORT := 8063
const MAX_VISITS := 48
const HEAD_LIMIT := 8192
const CHUNK := 32768
const PATIENCE := 20000           ## ms for a visitor to get its request across
const KEY_PATH := "user://web_door.key"
const CERT_PATH := "user://web_door.crt"
const TYPES := {"html": "text/html; charset=utf-8", "js": "text/javascript", "wasm": "application/wasm", "png": "image/png"}

enum Stage { HANDSHAKE, HEAD, SEND, TUNNEL }

class Visit:
	var tcp: StreamPeerTCP
	var wire: StreamPeer             # tcp itself, or TLS on top of it
	var stage := Stage.HANDSHAKE
	var since := 0
	var head := PackedByteArray()
	var out := PackedByteArray()     # still to be sent to the visitor
	var file: FileAccess
	var game: StreamPeerTCP          # the other end of a tunnel
	var to_game := PackedByteArray()

var plain_port := PLAIN_PORT
var secure_port := SECURE_PORT

var _game_port := 0
var _files := {}                  # name -> path; nothing else can be asked for
var _plain := TCPServer.new()
var _secure := TCPServer.new()
var _tls: TLSOptions
var _thread: Thread
var _stop := false                # only ever set, so the thread may read it without a lock


## Where the web build is: next to an exported game, or in the project's build folder.
static func site() -> String:
	for dir in [OS.get_executable_path().get_base_dir().path_join("web"), ProjectSettings.globalize_path("res://build/web")]:
		if FileAccess.file_exists(dir.path_join("index.html")):
			return dir
	return ""


func open(game_port: int) -> Error:
	var dir := site()
	if dir == "":
		return ERR_FILE_NOT_FOUND
	for name in DirAccess.get_files_at(dir):
		if TYPES.has(name.get_extension()) or name.get_extension() == "pck":
			_files[name] = dir.path_join(name)
	_game_port = game_port
	_tls = _certificate()
	if _tls == null:
		return ERR_CANT_CREATE
	var err := _secure.listen(secure_port)
	if err == OK:
		err = _plain.listen(plain_port)
	if err != OK:
		_secure.stop()
		return err
	_thread = Thread.new()
	return _thread.start(_run)


func close() -> void:
	_stop = true
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null
	_secure.stop()
	_plain.stop()


## Made once and kept, so a visitor's browser recognises it the next time.
static func _certificate() -> TLSOptions:
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	var fresh := FileAccess.file_exists(CERT_PATH) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(CERT_PATH) < 300 * 86400
	if not (fresh and key.load(KEY_PATH) == OK and cert.load(CERT_PATH) == OK):
		var crypto := Crypto.new()
		key = crypto.generate_rsa(2048)
		var now := int(Time.get_unix_time_from_system())
		cert = crypto.generate_self_signed_certificate(key, "CN=Dirtrace,O=Dirtrace,C=SE", _stamp(now - 86400), _stamp(now + 365 * 86400))
		if cert == null or key.save(KEY_PATH) != OK or cert.save(CERT_PATH) != OK:
			return null
		if OS.get_name() != "Windows":
			FileAccess.set_unix_permissions(KEY_PATH, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	return TLSOptions.server(key, cert)


static func _stamp(unix: int) -> String:
	return Time.get_datetime_string_from_unix_time(unix).replace("-", "").replace(":", "").replace("T", "")


# --- The thread ----------------------------------------------------------------------

func _run() -> void:
	var visits: Array[Visit] = []
	while not _stop:
		for server: TCPServer in [_plain, _secure]:
			while server.is_connection_available():
				var tcp := server.take_connection()
				if visits.size() >= MAX_VISITS:
					tcp.disconnect_from_host()
					continue
				tcp.set_no_delay(true)
				var v := Visit.new()
				v.tcp = tcp
				v.since = Time.get_ticks_msec()
				v.wire = tcp
				if server == _secure:
					var tls := StreamPeerTLS.new()
					if tls.accept_stream(tcp, _tls) != OK:
						continue
					v.wire = tls
				else:
					v.stage = Stage.HEAD
				visits.append(v)
		var busy := false
		for v: Visit in visits.duplicate():
			var moved := _serve(v)
			if moved < 0:
				if v.wire is StreamPeerTLS:
					v.wire.disconnect_from_stream()
				v.tcp.disconnect_from_host()
				if v.game:
					v.game.disconnect_from_host()
				visits.erase(v)
			busy = busy or moved > 0
		OS.delay_usec(200 if busy else 1500)
	for v in visits:
		v.tcp.disconnect_from_host()
		if v.game:
			v.game.disconnect_from_host()


## Move one visit along. Returns bytes moved, or -1 when it is over.
func _serve(v: Visit) -> int:
	v.tcp.poll()
	if v.tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return -1
	if v.wire is StreamPeerTLS:
		v.wire.poll()
		var status: int = v.wire.get_status()
		if status == StreamPeerTLS.STATUS_CONNECTED:
			if v.stage == Stage.HANDSHAKE:
				v.stage = Stage.HEAD
		elif status != StreamPeerTLS.STATUS_HANDSHAKING:
			return -1
	if v.stage <= Stage.HEAD and Time.get_ticks_msec() - v.since > PATIENCE:
		return -1
	match v.stage:
		Stage.HEAD:
			return _read_head(v)
		Stage.SEND:
			var sent := _send(v)
			if sent < 0 or (v.out.is_empty() and v.file == null):
				return -1
			return sent
		Stage.TUNNEL:
			return _tunnel(v)
	return 0


func _take(from: StreamPeer) -> PackedByteArray:
	var n := from.get_available_bytes()
	if n <= 0:
		return PackedByteArray()
	var got := from.get_partial_data(mini(n, CHUNK))
	return got[1] if got[0] == OK else PackedByteArray()


func _read_head(v: Visit) -> int:
	var got := _take(v.wire)
	if got.is_empty():
		return 0
	v.head.append_array(got)
	var text := v.head.get_string_from_ascii()
	var end := text.find("\r\n\r\n")
	if end < 0:
		return -1 if v.head.size() > HEAD_LIMIT or not text.begins_with("GET ".left(text.length())) else got.size()
	var lines := text.left(end).split("\r\n")
	var ask := lines[0].split(" ")
	if ask.size() != 3 or ask[0] != "GET":
		return -1
	var headers := {}
	for line in lines.slice(1):
		var colon := line.find(":")
		if colon > 0:
			headers[line.left(colon).to_lower()] = line.substr(colon + 1).strip_edges()
	v.stage = Stage.SEND
	if v.wire == v.tcp:
		var host := str(headers.get("host", "")).get_slice(":", 0)
		if not host.is_valid_ip_address() and not host.is_valid_identifier() and not host.trim_suffix(".local").is_valid_identifier():
			host = v.tcp.get_local_host() if v.tcp.has_method("get_local_host") else "127.0.0.1"
		_answer(v, "302 Found", "Location: https://%s:%d/?join\r\n" % [host, secure_port], 0)
		return 1
	if str(headers.get("upgrade", "")).to_lower() == "websocket":
		v.game = StreamPeerTCP.new()
		if v.game.connect_to_host("127.0.0.1", _game_port) != OK:
			return -1
		v.to_game = v.head      # the game's own WebSocket server does the greeting
		v.stage = Stage.TUNNEL
		return 1
	var name := ask[1].get_slice("?", 0).trim_prefix("/")
	if name == "":
		name = "index.html"
	v.file = FileAccess.open(_files[name], FileAccess.READ) if _files.has(name) else null
	if v.file:
		_answer(v, "200 OK", "Content-Type: %s\r\n" % TYPES.get(name.get_extension(), "application/octet-stream"), v.file.get_length())
	else:
		_answer(v, "404 Not Found", "", 0)
	return 1


func _answer(v: Visit, status: String, extra: String, length: int) -> void:
	v.out = ("HTTP/1.1 %s\r\n%sContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" % [status, extra, length]).to_ascii_buffer()


## Send what is waiting. A few pieces a turn, so one download doesn't hold up the rest.
func _send(v: Visit) -> int:
	var total := 0
	for i in 8:
		if v.out.is_empty() and v.file:
			v.out = v.file.get_buffer(CHUNK)
			if v.file.get_position() >= v.file.get_length():
				v.file = null
		if v.out.is_empty():
			break
		var result := v.wire.put_partial_data(v.out)
		if result[0] != OK:
			return -1
		var sent: int = result[1]
		total += sent
		if sent < v.out.size():
			v.out = v.out.slice(sent)
			break
		v.out = PackedByteArray()
	return total


func _tunnel(v: Visit) -> int:
	v.game.poll()
	var status := v.game.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTING:
		return 0
	if status != StreamPeerTCP.STATUS_CONNECTED:
		return -1
	if v.head.size() > 0:
		v.game.set_no_delay(true)
		v.head = PackedByteArray()
	var moved := 0
	if v.to_game.size() < CHUNK * 8:
		v.to_game.append_array(_take(v.wire))
	if not v.to_game.is_empty():
		var result := v.game.put_partial_data(v.to_game)
		if result[0] != OK:
			return -1
		moved += result[1]
		v.to_game = v.to_game.slice(result[1])
	if v.out.is_empty():
		v.out = _take(v.game)
	if not v.out.is_empty():
		var result := v.wire.put_partial_data(v.out)
		if result[0] != OK:
			return -1
		moved += result[1]
		v.out = v.out.slice(result[1])
	return moved
