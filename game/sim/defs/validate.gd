extends RefCounted
## Checks values against the type language in schema.gd. Collects every problem rather
## than stopping at the first, plus the references and tags it saw, which defs.gd checks
## once every file has loaded.

const Vocab := preload("res://sim/defs/vocab.gd")
const Schema := preload("res://sim/defs/schema.gd")

var errors := PackedStringArray()
var refs: Array = []       # [kind, id, where]
var tag_uses: Array = []   # [tag kind ("station" | "terrain"), tag, where]

var _id_re := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
var _colour_re := RegEx.create_from_string("^#[0-9a-fA-F]{6}$")
var _vocab_script: Script = Vocab
var _vocab: Dictionary = _vocab_script.get_script_constant_map()


func error(where: String, msg: String) -> void:
	errors.append("%s: %s" % [where, msg])


func check(value, spec, where: String) -> void:
	if spec is Array:
		if not value is Array:
			error(where, "should be a list")
			return
		for i in value.size():
			check(value[i], spec[0], "%s[%d]" % [where, i])
			value[i] = _as_int(value[i], spec[0])
	elif spec is Dictionary:
		_check_object(value, spec, where)
	else:
		_check_type(value, spec, where)


func _check_object(value, spec: Dictionary, where: String) -> void:
	if not value is Dictionary:
		error(where, "should be an object")
		return
	if spec.has("@switch"):
		var field: String = spec["@switch"]
		var choice = value.get(field)
		if not (choice is String and spec.cases.has(choice)):
			error(where, "\"%s\" should be one of: %s" % [field, ", ".join(spec.cases.keys())])
			return
		_check_object(value, spec.cases[choice], where)
		return
	for key: String in spec:
		if not key.begins_with("?") and not value.has(key):
			error(where, "missing \"%s\"" % key)
	for key in value:
		if not key is String:
			error(where, "keys must be strings")
		elif spec.has(key) or spec.has("?" + key):
			var s = spec[key] if spec.has(key) else spec["?" + key]
			check(value[key], s, where + "." + key)
			value[key] = _as_int(value[key], s)
		else:
			error(where, "unknown key \"%s\" (allowed: %s)" % [key, ", ".join(_names(spec))])


## JSON reads every number as a float; fields typed "int" are stored as ints, so code
## can count with them. Fields typed "number" stay floats.
func _as_int(value, spec):
	if spec is String and spec.begins_with("int") and value is float and value == floorf(value):
		return int(value)
	return value


func _names(spec: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for k: String in spec:
		out.append(k.trim_prefix("?"))
	return out


func _check_type(value, t: String, where: String) -> void:
	if t.begins_with("@"):
		check(value, Schema.SUB[t.substr(1)], where)
		return
	var colon := t.find(":")
	var base := t if colon < 0 else t.substr(0, colon)
	var arg := "" if colon < 0 else t.substr(colon + 1)
	match base:
		"id":
			if not _is_id(value):
				error(where, "should be an id (lower_snake_case), got %s" % _show(value))
		"string":
			if not (value is String and value.strip_edges() != ""):
				error(where, "should be non-empty text")
		"text":
			if not value is String:
				error(where, "should be text")
		"texts":   # 0.86: one text, or a list of them (a goal's dream variants)
			if not (value is String or (value is Array and not value.is_empty() and value.all(func(x): return x is String))):
				error(where, "should be text or a list of texts")
		"bool":
			if not value is bool:
				error(where, "should be true or false")
		"char":
			if not (value is String and value.length() == 1):
				error(where, "should be a single character")
		"colour":
			if not (value is String and _colour_re.search(value) != null):
				error(where, "should be a colour like \"#a0b0c0\"")
		"number", "int":
			if not ((value is float or value is int) and not value is bool):
				error(where, "should be a number")
			elif base == "int" and float(value) != floorf(float(value)):
				error(where, "should be a whole number")
			elif arg != "":
				var bad := _out_of_range(float(value), arg)
				if bad != "":
					error(where, "should be %s, got %s" % [bad, _show(value)])
		"enum":
			var words: Array = _vocab[arg]
			if not (value is String and value in words):
				error(where, "%s is not a known word; allowed: %s" % [_show(value), ", ".join(words)])
		"ref":
			if _is_id(value):
				refs.append([arg, value, where])
			else:
				error(where, "should be the id of a %s definition" % arg)
		"tag":
			if _is_id(value):
				tag_uses.append([arg, value, where])
			else:
				error(where, "should be a %s tag" % arg)
		"map":
			if not value is Dictionary or value.is_empty():
				error(where, "should be an object keyed by id")
				return
			for k in value:
				if not _is_id(k):
					error(where, "key %s should be an id" % _show(k))
				check(value[k], arg, where + "." + str(k))
		"tool_mults":   # 0.54.2: item id -> a labour multiplier (systems/tools.gd)
			if not value is Dictionary or value.is_empty():
				error(where, "should be an object of item id: labour multiplier")
				return
			for k in value:
				_check_type(k, "ref:items", where + "." + str(k))
				_check_type(value[k], "number:>0", where + "." + str(k))
		"props":
			_check_keyed(value, where, Vocab.PROPERTIES, "number:0..", "property")
		"dice":
			if not (value is String and RegEx.create_from_string("^[1-9]?d(4|6|8|10|12|20)$").search(value) != null):
				error(where, "should be dice like \"d6\" or \"2d6\"")
		"disease_effects":
			if not value is Dictionary:
				error(where, "should be an object")
				return
			for k in value:
				if not Vocab.DISEASE_EFFECTS.has(k):
					error(where, "%s is not a disease effect; allowed: %s" % [_show(k), ", ".join(Vocab.DISEASE_EFFECTS.keys())])
				else:
					_check_type(value[k], Vocab.DISEASE_EFFECTS[k], where + "." + k)
		"injury_effects":
			if not value is Dictionary:
				error(where, "should be an object")
				return
			for k in value:
				if not Vocab.INJURY_EFFECTS.has(k):
					error(where, "%s is not an injury effect; allowed: %s" % [_show(k), ", ".join(Vocab.INJURY_EFFECTS.keys())])
				elif Vocab.INJURY_EFFECTS[k] == "attr_delta":
					if not value[k] is Dictionary:
						error(where + "." + k, "should be an object of attribute: change")
					else:
						for a in value[k]:
							if not a in Vocab.ATTRIBUTES:
								error(where + "." + k, "%s is not an attribute" % _show(a))
							else:
								_check_type(value[k][a], "number", where + "." + k + "." + a)
				else:
					_check_type(value[k], Vocab.INJURY_EFFECTS[k], where + "." + k)
		"building_effects":   # 0.40 (systems/buildings.gd)
			if not value is Dictionary:
				error(where, "should be an object")
				return
			for k in value:
				if not Vocab.BUILDING_EFFECTS.has(k):
					error(where, "%s is not a building effect; allowed: %s" % [_show(k), ", ".join(Vocab.BUILDING_EFFECTS.keys())])
				else:
					_check_type(value[k], Vocab.BUILDING_EFFECTS[k], where + "." + k)
		"effects":
			_check_keyed(value, where, Vocab.STAGE_EFFECTS.keys(), "", "stage effect")
		_:
			error(where, "schema bug: unknown type \"%s\"" % t)


## An object whose keys come from a vocabulary list: properties or stage effects.
func _check_keyed(value, where: String, words: Array, spec: String, what: String) -> void:
	if not value is Dictionary:
		error(where, "should be an object")
		return
	for k in value:
		if not k in words:
			error(where, "%s is not a known %s; allowed: %s" % [_show(k), what, ", ".join(words)])
		else:
			_check_type(value[k], spec if spec != "" else Vocab.STAGE_EFFECTS[k], where + "." + k)


## "" when n is in the range written as "a..b", "a..", "..b" or ">a"; else a description.
func _out_of_range(n: float, r: String) -> String:
	if r.begins_with(">"):
		var lo := r.substr(1).to_float()
		return "" if n > lo else "more than %s" % r.substr(1)
	var parts := r.split("..")
	if parts[0] != "" and n < parts[0].to_float():
		return "at least %s" % parts[0] if parts[1] == "" else "between %s and %s" % [parts[0], parts[1]]
	if parts[1] != "" and n > parts[1].to_float():
		return "at most %s" % parts[1] if parts[0] == "" else "between %s and %s" % [parts[0], parts[1]]
	return ""


func _is_id(value) -> bool:
	return value is String and _id_re.search(value) != null


func _show(value) -> String:
	return JSON.stringify(value) if value != null else "nothing"
