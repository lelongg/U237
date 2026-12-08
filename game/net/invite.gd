class_name Invite
extends RefCounted

const QR := preload("res://addons/qr_code/qr_code.gd")
const QR_LIGHT := Color(0.95, 0.91, 0.82)
const QR_DARK := Color(0.07, 0.05, 0.04)
const QR_QUIET_ZONE := 3
const PARAM := "salon"
const ALPHABET := "BCDFGHJKLMNPQRSTVWXZ"
const LENGTH := 4
const MAX_LENGTH := 8
const TITLE := "U237"
const TEXT_WITH_LINK := "Rejoins ma partie de U237 (salon %s) : %s"
const TEXT_WITHOUT_LINK := (
	"Rejoins ma partie de U237 (salon %s) : " + "ouvre le jeu et touche « Jouer en ligne »."
)

const PAGE_JS := """
(function (fallback) {
	var framed = window.top !== window.self;
	var page = new URL(window.location.href);
	if (framed) {
		try {
			var ref = new URL(document.referrer);
			if (ref.pathname.length > 1) { page = ref; }
			else if (fallback) { page = new URL(fallback); }
		} catch (e) {
			if (fallback) { page = new URL(fallback); }
		}
	}
	return page;
})
"""

const CODE_JS := """
(function (param) {
	var urls = [window.location.href, document.referrer];
	for (var i = 0; i < urls.length; i++) {
		try {
			var value = new URL(urls[i]).searchParams.get(param);
			if (value) { return value; }
		} catch (e) {}
	}
	return '';
})(%s)
"""

const LINK_JS := """
(function () {
	var u = %s(%s);
	u.searchParams.set(%s, %s);
	u.hash = '';
	return u.href;
})()
"""

const SHARE_JS := """
(function (title, text, url) {
	var coarse = window.matchMedia && window.matchMedia('(pointer: coarse)').matches;
	if (coarse && navigator.share) {
		try {
			navigator.share({ title: title, text: text, url: url }).catch(function () {});
			return 'shared';
		} catch (e) {}
	}
	var area = document.createElement('textarea');
	area.value = text;
	area.setAttribute('readonly', '');
	area.style.position = 'fixed';
	area.style.opacity = '0';
	document.body.appendChild(area);
	area.select();
	var copied = false;
	try { copied = document.execCommand('copy'); } catch (e) {}
	document.body.removeChild(area);
	if (!copied && navigator.clipboard) {
		navigator.clipboard.writeText(text).catch(function () {});
	}
	return copied ? 'copied' : 'shown';
})(%s, %s, %s)
"""


static func new_code(rng: RandomNumberGenerator) -> String:
	var code := ""
	for i in LENGTH:
		code += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
	return code


static func clean_code(value: String) -> String:
	var code := ""
	for c in value.to_upper():
		if (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
			code += c
	return code.left(MAX_LENGTH)


static func code_from_page() -> String:
	if not OS.has_feature("web"):
		return ""
	var value: Variant = JavaScriptBridge.eval(CODE_JS % JSON.stringify(PARAM), true)
	return clean_code(str(value)) if value != null else ""


static func link(code: String) -> String:
	if not OS.has_feature("web") or code.is_empty():
		return ""
	var expression := (
		LINK_JS
		% [
			PAGE_JS,
			JSON.stringify(Network.SETTINGS.invite_page_url),
			JSON.stringify(PARAM),
			JSON.stringify(code),
		]
	)
	var value: Variant = JavaScriptBridge.eval(expression, true)
	return str(value) if value != null else ""


static func qr_link(code: String) -> String:
	var url := link(code)
	var page := Network.SETTINGS.invite_page_url
	if url.is_empty() and code and page:
		url = "%s?%s=%s" % [page, PARAM, code]
	return url


static func qr_texture(url: String) -> ImageTexture:
	var qr := QR.new(QR.ErrorCorrection.MEDIUM)
	qr.put_byte(url.to_utf8_buffer())
	var image := qr.generate_image(1, QR_LIGHT, QR_DARK, QR_QUIET_ZONE)
	return ImageTexture.create_from_image(image)


static func message(code: String, url: String) -> String:
	return TEXT_WITH_LINK % [code, url] if url else TEXT_WITHOUT_LINK % code


static func share(code: String, url: String) -> String:
	var text := message(code, url)
	if not OS.has_feature("web"):
		DisplayServer.clipboard_set(text)
		return "copied"
	var expression := SHARE_JS % [JSON.stringify(TITLE), JSON.stringify(text), JSON.stringify(url)]
	var value: Variant = JavaScriptBridge.eval(expression, true)
	return str(value) if value != null else "shown"
