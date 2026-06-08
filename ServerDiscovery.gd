extends Node
# LAN sunucu otomatik bulma — UDP broadcast.
# Host: 1.5sn'de bir "ben buradayım" yayar (port 8091).
# Client: aynı portta dinler, alınan paketleri found_servers'a yazar.
# Lobby aynı subnet'teki sunucuları YEŞİL liste olarak gösterir, dokun → katıl.

const BROADCAST_PORT := 8091
const BROADCAST_INTERVAL := 1.5
const SERVER_TIMEOUT := 5.0   # bu süreden uzun süre yayın almazsak listeden sil

var udp_tx: PacketPeerUDP = null  # gönderim için (host)
var udp_rx: PacketPeerUDP = null  # dinleme için (client)
var is_broadcasting := false
var is_listening := false
var broadcast_timer := 0.0
var server_label := ""

# ip → {"name": String, "last_seen_ms": int, "port": int}
var found_servers := {}

signal servers_changed

func start_broadcasting(label: String) -> void:
	if is_broadcasting: return
	server_label = label
	udp_tx = PacketPeerUDP.new()
	udp_tx.set_broadcast_enabled(true)
	# Bir gelen port aç (yanıt almak için lazım değil ama bind şart)
	var err := udp_tx.bind(0, "*")
	if err != OK:
		push_warning("[Discovery] tx bind hata: %d" % err)
		return
	udp_tx.set_dest_address("255.255.255.255", BROADCAST_PORT)
	is_broadcasting = true
	broadcast_timer = 0.0
	print("[Discovery] HOST yayın başladı: %s" % label)

func stop_broadcasting() -> void:
	is_broadcasting = false
	if udp_tx:
		udp_tx.close()
		udp_tx = null

func start_listening() -> void:
	if is_listening: return
	udp_rx = PacketPeerUDP.new()
	var err := udp_rx.bind(BROADCAST_PORT, "*")
	if err != OK:
		push_warning("[Discovery] rx bind hata (port %d): %d" % [BROADCAST_PORT, err])
		return
	is_listening = true
	found_servers.clear()
	servers_changed.emit()
	print("[Discovery] CLIENT dinleme başladı (port %d)" % BROADCAST_PORT)

func stop_listening() -> void:
	is_listening = false
	if udp_rx:
		udp_rx.close()
		udp_rx = null
	found_servers.clear()
	servers_changed.emit()

func _process(delta: float) -> void:
	if is_broadcasting and udp_tx:
		broadcast_timer -= delta
		if broadcast_timer <= 0.0:
			broadcast_timer = BROADCAST_INTERVAL
			var msg := {"t": "saklambac", "name": server_label, "port": GameConfig.port}
			udp_tx.put_packet(JSON.stringify(msg).to_utf8_buffer())

	if is_listening and udp_rx:
		while udp_rx.get_available_packet_count() > 0:
			var packet := udp_rx.get_packet()
			var sender_ip := udp_rx.get_packet_ip()
			var txt := packet.get_string_from_utf8()
			var data = JSON.parse_string(txt)
			if data == null or typeof(data) != TYPE_DICTIONARY: continue
			if data.get("t") != "saklambac": continue
			var existed := found_servers.has(sender_ip)
			found_servers[sender_ip] = {
				"name": str(data.get("name", "?")),
				"port": int(data.get("port", GameConfig.port)),
				"last_seen_ms": Time.get_ticks_msec(),
			}
			if not existed:
				print("[Discovery] Sunucu bulundu: %s (%s)" % [sender_ip, data.get("name")])
				servers_changed.emit()
		# Süresi geçenleri temizle
		var now := Time.get_ticks_msec()
		var to_remove := []
		for ip in found_servers.keys():
			if now - found_servers[ip].last_seen_ms > int(SERVER_TIMEOUT * 1000):
				to_remove.append(ip)
		if not to_remove.is_empty():
			for ip in to_remove: found_servers.erase(ip)
			servers_changed.emit()
