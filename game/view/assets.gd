extends RefCounted
## 1.4 (asset_manager; docs/ASSETS_140_PLAN.md): pictures made by an artist in place of the game's own.
## Every picture has an id, "kind:id" or "kind:id:variant" ("item:axe", "structure:hut:winter"). A made
## one is a PNG at art/made/<kind>/<id>[.<variant>].png with its row in art/made/index.json:
##   "item:axe": {"by": "<a maker of art/makers.json>", "licence": "CC-BY 4.0", "size": [34, 34]}
## The row is what counts: no row, no picture. Each family asks here once, where it makes its own
## picture, and keeps the answer in its own cache; with no rows nothing is drawn differently.
## `problem` is the one rule for what may stand in for a picture (the tool that takes work in, the
## tests, and the site's own copy of it hold to it).

const DIR := "res://art/made/"
const INDEX := "res://art/made/index.json"
const LARGEST := 2048          # no side longer than this (the title's skies are the widest)
const MARKS := [253, 254]      # alphas the map's own drawing uses as marks (TileArt): never in a picture

static var on := true          # (false: the game's own pictures only; the checks of the drawn looks)
static var _rows = null
static var _tried := {}        # id -> Image: `try_on`'s


static func rows() -> Dictionary:
	if _rows == null:
		_rows = {}
		if FileAccess.file_exists(INDEX):
			var read = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
			if read is Dictionary:
				_rows = read
			else:
				push_error("art/made/index.json isn't a table")
	return _rows


## A picture tried on, not kept (the previews, the checks): `img` stands for `id` until `take_off`.
## Call it before anything has drawn `id`: each family keeps what it first made.
static func try_on(id: String, img: Image) -> void:
	_tried[id] = img
	rows()[id] = {"by": "", "size": [img.get_width(), img.get_height()]}


static func take_off() -> void:
	_tried = {}
	_rows = null


## Whether an artist's picture stands for `id`.
static func has(id: String) -> bool:
	return on and rows().has(id)


static func row(id: String) -> Dictionary:
	return rows().get(id, {}) if on else {}


## Where `id`'s made picture lies ("" for a word that isn't an id).
static func path(id: String) -> String:
	var p := id.split(":")
	if p.size() < 2 or p.size() > 3:
		return ""
	for w in p:
		if not _plain(w):
			return ""
	return DIR + p[0] + "/" + p[1] + ("." + p[2] if p.size() == 3 else "") + ".png"


static func _plain(w: String) -> bool:
	if w == "":
		return false
	for ch in w:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"):
			return false
	return true


## The made picture for `id`, or null: as imported (what the screens show).
static func texture(id: String) -> Texture2D:
	if not has(id):
		return null
	if _tried.has(id):
		return ImageTexture.create_from_image(_tried[id])
	var at := path(id)
	return load(at) if at != "" and ResourceLoader.exists(at) else null


## The picture for `id`: the made one, else the game's own file.
static func file(id: String, ours: String) -> Texture2D:
	var made := texture(id)
	return made if made != null else load(ours)


## The same for a landscape ("scene:title_country_platform_back" for art/title/country-platform-back.png).
static func scene(ours: String) -> Texture2D:
	return file("scene:%s_%s" % [ours.get_base_dir().get_file(), ours.get_file().get_basename().replace("-", "_")], ours)


## The same as pixels, to draw on (a copy), or null.
static func image(id: String) -> Image:
	var tex := texture(id)
	if tex == null:
		return null
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


## Why `img` can't stand in for a picture of `size` ("" when it can).
static func problem(img: Image, size: Vector2i) -> String:
	if img == null or img.is_empty():
		return "it isn't a picture"
	if img.get_width() > LARGEST or img.get_height() > LARGEST:
		return "it is larger than %d pixels" % LARGEST
	if size != Vector2i.ZERO and img.get_size() != size:
		return "it is %d x %d, not %d x %d" % [img.get_width(), img.get_height(), size.x, size.y]
	var px := img
	if img.get_format() != Image.FORMAT_RGBA8:
		px = img.duplicate()
		px.convert(Image.FORMAT_RGBA8)
	var bytes := px.get_data()
	var seen := false
	for i in range(3, bytes.size(), 4):
		if bytes[i] in MARKS:
			return "a pixel at %d, %d is all but solid (alpha %d): make it solid" % [(i / 4) % px.get_width(), (i / 4) / px.get_width(), bytes[i]]
		seen = seen or bytes[i] > 0
	return "" if seen else "there is nothing on it"


## What the made pictures are, in short: part of the key of anything kept on disk that is drawn from them.
static func stamp() -> String:
	return "" if not on or rows().is_empty() else JSON.stringify(rows(), "", true).md5_text().left(12)
