class_name HubPanel
extends PanelContainer
## Shared base for the camp screen's tabs: each on a sheet of dark canvas over the camp, unless it says it needs none.
## refresh() is called when the profile changes or the tab is opened.

## Asks the camp to open another tab; focus names what to show there (a skill id, an item slot).
signal navigate_requested(tab: int, focus: String)

const DIM_COLOR := UiTheme.TEXT_MUTED
const GOLD_COLOR := UiTheme.GOLD_COIN
const SHEET_PADDING := 30.0

## The camp behind the menu, with the hero standing in it.
var camp: CampView
## How wide the tab's sheet is (px); 0: as wide as the screen lets it be.
var width := 0.0


## bare: no sheet of its own; the camp shows through.
func _init(bare := false) -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new() if bare else UiTheme.plate(Color.TRANSPARENT, true, SHEET_PADDING))
	if bare:
		mouse_filter = Control.MOUSE_FILTER_IGNORE


## Subclasses rebuild their content here.
func refresh() -> void:
	pass


## Subclasses show the thing named by focus (from navigate_requested) here.
func focus_on(_focus: String) -> void:
	pass


static func heading(text: String) -> Label:
	return UiKit.heading(text)
