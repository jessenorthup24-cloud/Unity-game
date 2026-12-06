class_name Wallet
## The player's coins and the vehicles they own, saved with the settings (user://settings.cfg,
## section "wallet"). Everyone starts with the Backroads Wagon and buys the rest with coins.

const START_VEHICLE := "classic"
static var _dirty := false
static var _save_at := 0.0


static func coins() -> int:
	return int(Settings._c().get_value("wallet", "coins", 0))


static func add(n: int) -> void:
	if n == 0:
		return
	Settings._c().set_value("wallet", "coins", maxi(0, coins() + n))
	_dirty = true
	_save_at = Time.get_ticks_msec() / 1000.0 + 3.0


## Saves pending coin changes a few seconds after the last one (called every frame by Coins).
static func tick() -> void:
	if _dirty and Time.get_ticks_msec() / 1000.0 > _save_at:
		flush()


static func flush() -> void:
	if _dirty:
		_dirty = false
		Settings.save()


static func owned() -> PackedStringArray:
	return PackedStringArray(Settings._c().get_value("wallet", "owned", PackedStringArray([START_VEHICLE])))


static func owns(id: String) -> bool:
	return id == START_VEHICLE or owned().has(id)


## Buys a vehicle if there are enough coins. Returns false (and changes nothing) otherwise.
static func buy(id: String) -> bool:
	var price := VehicleCatalog.price(id)
	if owns(id) or coins() < price:
		return false
	var o := owned()
	o.append(id)
	Settings._c().set_value("wallet", "owned", o)
	Settings._c().set_value("wallet", "coins", coins() - price)
	_dirty = true
	flush()
	return true
