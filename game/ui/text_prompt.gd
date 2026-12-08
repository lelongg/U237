class_name TextPrompt
extends RefCounted

const OK_TEXT := "Valider"
const CANCEL_TEXT := "Annuler"

const SETUP_JS := """
(function () {
	if (window.u237Prompt) { return; }
	window.u237Prompt = function (title, value, maxLength, upper, okText, cancelText, done) {
		var old = document.getElementById('u237-prompt');
		if (old) { old.remove(); }
		var wrap = document.createElement('div');
		wrap.id = 'u237-prompt';
		wrap.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;z-index:2147483647;'
			+ 'display:flex;align-items:flex-start;justify-content:center;padding-top:8vh;'
			+ 'background:rgba(0,0,0,0.65);';
		var form = document.createElement('form');
		form.style.cssText = 'background:#1d1712;border:2px solid #9a7440;border-radius:10px;'
			+ 'padding:18px;width:min(88vw,440px);box-sizing:border-box;display:flex;'
			+ 'flex-direction:column;gap:14px;font-family:Georgia,serif;color:#f0e2c4;';
		var label = document.createElement('label');
		label.textContent = title;
		label.style.cssText = 'font-size:20px;color:#f5b861;';
		var input = document.createElement('input');
		input.type = 'text';
		input.value = value;
		input.maxLength = maxLength;
		input.autocomplete = 'off';
		input.spellcheck = false;
		input.setAttribute('autocapitalize', upper ? 'characters' : 'words');
		input.setAttribute('enterkeyhint', 'done');
		input.style.cssText = 'font-size:22px;padding:10px;border-radius:6px;border:1px solid #9a7440;'
			+ 'background:#0f0c0a;color:#f0e2c4;width:100%;box-sizing:border-box;'
			+ (upper ? 'text-transform:uppercase;letter-spacing:0.2em;text-align:center;' : '');
		label.htmlFor = input.id = 'u237-prompt-input';
		var row = document.createElement('div');
		row.style.cssText = 'display:flex;gap:12px;justify-content:flex-end;';
		var button = function (text, type) {
			var b = document.createElement('button');
			b.type = type;
			b.textContent = text;
			b.style.cssText = 'font-size:18px;padding:10px 18px;border-radius:6px;'
				+ 'border:1px solid #9a7440;background:#3a2b1c;color:#f0e2c4;';
			return b;
		};
		var cancel = button(cancelText, 'button');
		var ok = button(okText, 'submit');
		var stop = function (e) { e.stopPropagation(); };
		['keydown', 'keyup', 'keypress', 'pointerdown', 'pointerup', 'touchstart', 'touchend',
			'mousedown', 'mouseup'].forEach(function (name) { wrap.addEventListener(name, stop); });
		var finished = false;
		var finish = function (result) {
			if (finished) { return; }
			finished = true;
			wrap.remove();
			done(result);
		};
		form.onsubmit = function (e) {
			e.preventDefault();
			finish(upper ? input.value.toUpperCase() : input.value);
		};
		cancel.onclick = function () { finish(null); };
		wrap.onclick = function (e) { if (e.target === wrap) { finish(null); } };
		row.appendChild(cancel);
		row.appendChild(ok);
		form.appendChild(label);
		form.appendChild(input);
		form.appendChild(row);
		wrap.appendChild(form);
		document.body.appendChild(wrap);
		input.focus();
		input.select();
	};
})();
"""

static var _callback: JavaScriptObject
static var _target: LineEdit
static var _submit := true


static func needed() -> bool:
	return OS.has_feature("web") and DisplayServer.is_touchscreen_available()


static func attach(edit: LineEdit, title: String, upper := false, submit := true) -> void:
	if not needed():
		return
	edit.virtual_keyboard_enabled = false
	edit.context_menu_enabled = false
	edit.gui_input.connect(
		func(event: InputEvent) -> void:
			var tap := event is InputEventScreenTouch or event is InputEventMouseButton
			if tap and event.is_pressed() and edit.editable:
				edit.accept_event()
				open(edit, title, upper, submit)
	)


static func open(edit: LineEdit, title: String, upper := false, submit := true) -> void:
	JavaScriptBridge.eval(SETUP_JS, true)
	_target = edit
	_submit = submit
	_callback = JavaScriptBridge.create_callback(_on_done)
	edit.release_focus()
	var window := JavaScriptBridge.get_interface("window")
	window.u237Prompt(title, edit.text, edit.max_length, upper, OK_TEXT, CANCEL_TEXT, _callback)


static func _on_done(args: Array) -> void:
	var edit := _target
	_target = null
	if edit == null or not is_instance_valid(edit) or args.is_empty() or args[0] == null:
		return
	var value := str(args[0])
	if edit.max_length > 0:
		value = value.left(edit.max_length)
	edit.text = value
	edit.text_changed.emit(value)
	if _submit:
		edit.text_submitted.emit(edit.text)
