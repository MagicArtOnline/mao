extends "res://shell/menu_page.gd"
## The settings, a page at a time. Everything is built from the table in settings_book.gd and takes effect while it is changed.
const Book = preload("res://shell/settings_book.gd")
const Row = preload("res://shell/setting_row.gd")

var book
var rows := {}
var _tabs := {}
var _body: VBoxContainer
var _page := ""

func _init(ui_tokens, settings_book, in_world: bool) -> void:
	super(ui_tokens)
	name = "settings"
	book = settings_book
	# in the world the picture stays visible around the sheet, to judge a change by
	shade(0.2 if in_world else SHADE)
	var parts := sheet(Text.t("menu_settings"))
	_body = parts[0]
	var tabs := HBoxContainer.new()
	tabs.name = "tabs"
	var column := parts[1].get_parent()
	column.add_child(tabs)
	column.move_child(tabs, 1)
	var group := ButtonGroup.new()
	for page in Book.PAGES:
		if Book.on_page(page).is_empty(): continue
		var tab := button(tabs, Text.t("page_" + page), show_page.bind(page), MenuTheme.TAB)
		tab.toggle_mode = true
		tab.button_group = group
		_tabs[page] = tab
	button(parts[1], Text.t("menu_defaults"), func() -> void: book.reset(_page))
	back_button(parts[1])
	book.changed.connect(_refresh)
	show_page(_tabs.keys()[0])
	first = _tabs.values()[0]

func show_page(page: String) -> void:
	_page = page
	for tab in _tabs: _tabs[tab].set_pressed_no_signal(tab == page)
	rows.clear()
	for old in _body.get_children():
		_body.remove_child(old)
		old.queue_free()
	for id in Book.on_page(page):
		rows[id] = Row.new(tokens, book, id)
		_body.add_child(rows[id])

## A setting can change without its control: F11, or the page's defaults.
func _refresh(id: String) -> void:
	if rows.has(id): rows[id].refresh()
