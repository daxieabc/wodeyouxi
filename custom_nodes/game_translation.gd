extends Translation
## Chinese remains the canonical text in scenes, resources and save files.
## Godot calls this resource when a control needs its translated display text.
## Existing interpolated HUD text is supported without rewriting scene nodes.

const CACHE_LIMIT := 8192
var entries: Dictionary = {}
var invalid_templates: Array[String] = []
var _templates: Array[Dictionary] = []
var _numeric_fragments: Array[Dictionary] = []
var _cache: Dictionary = {}
var _placeholders := RegEx.new()
var _fragments := RegEx.new()
var _tags := RegEx.new()
var _traditional := false
var _characters: Dictionary = {}

func configure(catalog: Dictionary, code := "en", characters := {}) -> void:
	locale = code
	_traditional = code == "zh_TW"
	_characters = characters
	entries = catalog.duplicate()
	_templates.clear()
	_numeric_fragments.clear()
	_cache.clear()
	invalid_templates.clear()
	# All formatter flags in the catalogs are adjacent to the percent sign.
	# A literal percentage followed by a word (e.g. "20% de") isn't "% d".
	_placeholders.compile("%(?:[-+0#]*[0-9]*(?:\\.[0-9]+)?[sdif]|%)")
	_tags.compile("(\\[[^\\]]+\\])")
	var fragment_keys: Array[String] = []
	for source: String in entries:
		var tokens := _placeholders.search_all(source)
		if tokens.is_empty():
			if _has_chinese(source):
				fragment_keys.append(source)
			continue
		var translated := String(entries[source])
		if _signature(source) != _signature(translated):
			invalid_templates.append(source)
			continue
		var expression := "\\A"
		var offset := 0
		var weight := 0
		var has_string_argument := false
		for token: RegExMatch in tokens:
			var literal := source.substr(offset, token.get_start() - offset)
			expression += _escape(literal)
			weight += literal.length()
			var specifier := token.get_string()
			if specifier == "%%":
				expression += "%"
			elif specifier.ends_with("s"):
				has_string_argument = true
				expression += "([\\s\\S]*?)"
			else:
				expression += "([+-]?[0-9]+(?:\\.[0-9]+)?)"
			offset = token.get_end()
		var tail := source.substr(offset)
		expression += _escape(tail) + "\\z"
		weight += tail.length()
		# Pure '%s' would match itself forever; it supplies no translation context.
		if weight == 0:
			continue
		var pattern := RegEx.new()
		if pattern.compile(expression) == OK:
			_templates.append({"regex": pattern, "target": translated, "weight": weight, "args": tokens.size()})
			# Numeric fragments have unambiguous finite captures and can safely be
			# translated inside composed HUD lines (e.g. '1费' or '占地 1×1').
			if not has_string_argument and _has_chinese(source):
				var fragment_pattern := RegEx.new()
				var fragment_expression := expression.substr(2, expression.length() - 4)
				# '%d 金' must not consume the beginning of '%d 金币'.
				if _has_chinese(source.right(1)):
					fragment_expression += "(?![\\x{3400}-\\x{9fff}])"
				if fragment_pattern.compile(fragment_expression) == OK:
					_numeric_fragments.append({"regex": fragment_pattern, "target": translated, "weight": weight})
	# Prefer "合计 %d" to "%s合计 %d" with an empty capture. Both have
	# identical literal weight, but the latter can leave a dangling separator.
	_templates.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.args) < int(b.args) if a.weight == b.weight else int(a.weight) > int(b.weight))
	_numeric_fragments.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.weight) > int(b.weight))
	# Longest exact fragments support BBCode, lists and concatenated data text.
	# This is a single pass: replacement words can never trigger more replacements.
	fragment_keys.sort_custom(func(a: String, b: String): return a.length() > b.length())
	var escaped := PackedStringArray()
	for key: String in fragment_keys:
		escaped.append(_escape(key))
	_fragments.compile("|".join(escaped) if not escaped.is_empty() else "(?!)")

func _get_message(source: StringName, _context: StringName) -> StringName:
	var original := String(source)
	var translated := translate_text(original)
	return StringName(translated) if translated != original else &""

func translate_text(source: String, depth := 0) -> String:
	if entries.has(source):
		return String(entries[source])
	if depth >= 12 or source.is_empty() or not _has_chinese(source):
		return source
	if _cache.has(source):
		return _cache[source]
	var result := source
	var matched_template := false
	for entry: Dictionary in _templates:
		var matched: RegExMatch = entry.regex.search(source)
		if matched == null:
			continue
		var groups: Array[String] = []
		var valid := true
		for index in range(1, matched.get_group_count() + 1):
			var captured := matched.get_string(index)
			if captured == source:
				valid = false
				break
			groups.append(translate_text(captured, depth + 1))
		if valid:
			result = _substitute(entry.target, groups)
			matched_template = true
			break
	# Both Chinese scripts contain Han characters. For Traditional Chinese a
	# successful match is conclusive even when the glyph count did not change.
	var needs_segments := not matched_template if _traditional else _has_chinese(result)
	if needs_segments and "\n" in source:
		var lines := source.split("\n")
		for index in lines.size():
			lines[index] = translate_text(lines[index], depth + 1)
		var translated_lines := "\n".join(lines)
		if _traditional or _chinese_count(translated_lines) < _chinese_count(result):
			result = translated_lines
			needs_segments = not _traditional and _has_chinese(result)
	if needs_segments:
		# Preserve BBCode tags byte for byte, only translating visible text spans.
		var pieces := PackedStringArray()
		var offset := 0
		for tag: RegExMatch in _tags.search_all(source):
			pieces.append(_replace_fragments(source.substr(offset, tag.get_start() - offset)))
			pieces.append(tag.get_string())
			offset = tag.get_end()
		pieces.append(_replace_fragments(source.substr(offset)))
		var fragmented := "".join(pieces)
		# A generic '%s：%s' must not hide a more precise '下级共享：' entry.
		if _traditional or _chinese_count(fragmented) < _chinese_count(result):
			result = fragmented
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	# An incomplete recursive result may be caused by the depth guard. Do not let
	# that context-dependent partial answer poison a later top-level lookup.
	if depth == 0 or not _has_chinese(result):
		_cache[source] = result
	return result

func _replace_fragments(source: String) -> String:
	var candidates: Array[Dictionary] = []
	for entry: Dictionary in _numeric_fragments:
		var matches: Array[RegExMatch] = entry.regex.search_all(source)
		for matched: RegExMatch in matches:
			var groups: Array[String] = []
			for capture in range(1, matched.get_group_count() + 1):
				groups.append(matched.get_string(capture))
			candidates.append({"start": matched.get_start(), "end": matched.get_end(), "text": _substitute(entry.target, groups)})
	for matched: RegExMatch in _fragments.search_all(source):
		candidates.append({"start": matched.get_start(), "end": matched.get_end(), "text": String(entries[matched.get_string()])})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.end) > int(b.end) if a.start == b.start else int(a.start) < int(b.start))
	var result := ""
	var offset := 0
	for matched: Dictionary in candidates:
		if int(matched.start) < offset:
			continue
		result += _unmatched(source.substr(offset, int(matched.start) - offset))
		result += String(matched.text)
		offset = int(matched.end)
	result += _unmatched(source.substr(offset))
	if _traditional:
		return result
	# Chinese list separators often come from join() rather than a message key.
	# This operates only on visible spans; markup attributes are never touched.
	return result.replace("、", ", ").replace("，", ", ").replace("：", ": ").replace("；", "; ").replace("。", ".").replace("（", " (").replace("）", ")")

func _unmatched(value: String) -> String:
	if not _traditional:
		return value
	var result := ""
	for character in value:
		result += _characters.get(character, character)
	return result

func _substitute(template: String, values: Array[String]) -> String:
	var result := ""
	var offset := 0
	var index := 0
	for token: RegExMatch in _placeholders.search_all(template):
		result += template.substr(offset, token.get_start() - offset)
		if token.get_string() == "%%":
			result += "%"
		else:
			result += values[index] if index < values.size() else token.get_string()
			index += 1
		offset = token.get_end()
	return result + template.substr(offset)

func _signature(source: String) -> PackedStringArray:
	var signature := PackedStringArray()
	for token: RegExMatch in _placeholders.search_all(source):
		if token.get_string() != "%%":
			signature.append(token.get_string())
	return signature

static func _escape(value: String) -> String:
	var escaped := ""
	for character in value:
		if character in "\\.^$|?*+()[]{}":
			escaped += "\\"
		escaped += character
	return escaped

static func _has_chinese(value: String) -> bool:
	for index in value.length():
		var code := value.unicode_at(index)
		if code >= 0x3400 and code <= 0x9fff:
			return true
	return false

static func _chinese_count(value: String) -> int:
	var count := 0
	for index in value.length():
		var code := value.unicode_at(index)
		if code >= 0x3400 and code <= 0x9fff:
			count += 1
	return count
