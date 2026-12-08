class_name Fullscreen
extends RefCounted

enum State { UNSUPPORTED, WINDOWED, ACTIVE, INSTALLED }

const IPHONE_TEXT := (
	"Sur iPhone, Safari ne permet pas le plein écran dans la page.\n"
	+ "Touchez Partager puis « Sur l'écran d'accueil », "
	+ "et lancez U237 depuis son icône : il s'ouvrira en plein écran."
)
const STATE_JS := """
(function () {
	var d = document;
	if (d.fullscreenElement || d.webkitFullscreenElement) return 2;
	var app = '(display-mode: fullscreen), (display-mode: standalone)';
	if (navigator.standalone || matchMedia(app).matches) return 3;
	return (d.fullscreenEnabled || d.webkitFullscreenEnabled) ? 1 : 0;
})();
"""
const ENTER_JS := """
(function () {
	var lock = function () {
		var phone = /Android|iPhone|iPad/.test(navigator.userAgent);
		if (screen.orientation && screen.orientation.lock && phone) {
			screen.orientation.lock('landscape').catch(function () {});
		}
	};
	var root = document.documentElement;
	if (document.fullscreenElement || document.webkitFullscreenElement) {
		lock();
	} else if (root.requestFullscreen) {
		root.requestFullscreen({navigationUI: 'hide'}).then(lock).catch(lock);
	} else if (root.webkitRequestFullscreen) {
		root.webkitRequestFullscreen();
	}
})();
"""
const EXIT_JS := """
(function () {
	var d = document;
	if (d.exitFullscreen) d.exitFullscreen().catch(function () {});
	else if (d.webkitExitFullscreen) d.webkitExitFullscreen();
})();
"""


static func state() -> State:
	if OS.has_feature("web"):
		return JavaScriptBridge.eval(STATE_JS) as State
	if DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN:
		return State.ACTIVE
	return State.WINDOWED


static func enter() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(ENTER_JS)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


static func toggle() -> void:
	match state():
		State.UNSUPPORTED:
			OS.alert(IPHONE_TEXT, "Plein écran")
		State.ACTIVE:
			if OS.has_feature("web"):
				JavaScriptBridge.eval(EXIT_JS)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		State.WINDOWED:
			enter()
