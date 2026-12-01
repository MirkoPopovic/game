extends CanvasLayer
## Top-right debug readout: FPS and build version.
## On web, the version comes from version.txt, which CI writes next to index.html.
## In the editor, or in a local export without that file, it shows "dev".

const VERSION_FILE := "version.txt"
const DEV_VERSION := "dev"

var _version: String = DEV_VERSION
var _fps: int = -1

@onready var _label: Label = $Label


func _ready() -> void:
	_update_label()
	if OS.has_feature("web"):
		_fetch_version()


func _process(_delta: float) -> void:
	var fps := int(Engine.get_frames_per_second())
	if fps != _fps:
		_fps = fps
		_update_label()


func _update_label() -> void:
	_label.text = "FPS: %d\nBuild: %s" % [maxi(_fps, 0), _version]


func _fetch_version() -> void:
	# HTTPRequest needs an absolute URL. Resolving against the page's URL keeps it
	# working under a subpath (https://<user>.github.io/<repo>/). The timestamp
	# bypasses the browser cache so the label always shows the live build.
	var url: Variant = JavaScriptBridge.eval(
		"new URL('%s?t=' + Date.now(), document.baseURI).href" % VERSION_FILE
	)
	if typeof(url) != TYPE_STRING:
		return

	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_version_received.bind(http))
	if http.request(url) != OK:
		http.queue_free()


func _on_version_received(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	http: HTTPRequest,
) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return

	# version.txt: line 1 = commit SHA, line 2 = build time (UTC).
	var lines: PackedStringArray = body.get_string_from_utf8().strip_edges().split("\n")
	var sha: String = lines[0].strip_edges().left(7)
	if sha.is_empty():
		return
	_version = sha
	if lines.size() > 1:
		_version += " (%s)" % lines[1].strip_edges()
	_update_label()
