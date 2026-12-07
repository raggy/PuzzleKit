@tool
class_name PuzzleKitEditor3D
extends VBoxContainer

# Written heavily referencing the GridMap editor plugin
# With thanks to Godot contributors
# https://github.com/godotengine/godot/blob/master/modules/gridmap/editor/grid_map_editor_plugin.cpp

signal board_edit_requested(board: Board3D)

const PieceOutline3D := preload("res://addons/puzzle_kit/3d/editor/display/piece_outline_3d.gd")
const TileOutline3D := preload("res://addons/puzzle_kit/3d/editor/display/tile_outline_3d.gd")

const PalettePreview := preload("res://addons/puzzle_kit/3d/editor/palette_preview.gd")
const PalettePreviewGenerator := preload("res://addons/puzzle_kit/3d/editor/palette_preview_generator.gd")

const PuzzleKitSync3D := preload("res://addons/puzzle_kit/3d/editor/puzzle_kit_sync_3d.gd")

const SETTING_PIECE_DIRECTORY := "puzzle_kit/editor/piece_directory"
const SETTING_PAINT_OVERWRITES := "puzzle_kit/editor/paint_overwrites"
const SETTING_PICK_COPIES_ROTATION := "puzzle_kit/editor/pick_copies_rotation"
const SETTING_PICK_COPIES_OFFSET := "puzzle_kit/editor/pick_copies_offset"
const SETTING_PICK_COPIES_GROUPS := "puzzle_kit/editor/pick_copies_groups"

const CONFIG_FILE_PATH := "res://.godot/puzzle_kit/editor.cfg"

const CONFIG_SECTION_FOLDED_PALETTE_PATHS := "folded_palette_paths"

const GRID_CURSOR_SIZE := 50

const GIZMO_BASE_LAYER := 27
const GIZMO_EDIT_LAYER := 26
const GIZMO_GRID_LAYER := 25
const MISC_TOOL_LAYER := 24

const CUBE_CORNERS: Array[Vector3] = [
    Vector3(-0.5, -0.5, -0.5),
    Vector3( 0.5, -0.5, -0.5),
    Vector3(-0.5,  0.5, -0.5),
    Vector3( 0.5,  0.5, -0.5),
    Vector3(-0.5, -0.5,  0.5),
    Vector3( 0.5, -0.5,  0.5),
    Vector3(-0.5,  0.5,  0.5),
    Vector3( 0.5,  0.5,  0.5),
]

const OUTLINE_COLOR_MULT := Color(1, 1, 1, 0.8)
const FILL_COLOR_MULT := Color(1, 1, 1, 0.2)

const VALID_COLOR := Color(1, 1, 1)
const INVALID_COLOR := Color(0.8, 0.8, 0.8, 0.6)
const ERASE_COLOR := Color(1, 0.2, 0.2)
const BOARD_COLOR := Color(0.8, 0.6, 1)
const CHILD_BOARD_COLOR := Color(0.8, 0.6, 1, 0.6)

@export var transform_mode_button: Button
@export var paint_mode_button: Button
@export var fill_mode_button: Button
@export var erase_mode_button: Button
@export var pick_mode_button: Button
@export var select_mode_button: Button

@export var rotate_x_button: Button
@export var rotate_y_button: Button
@export var rotate_z_button: Button

@export var flip_x_button: Button
@export var flip_y_button: Button
@export var flip_z_button: Button

@export var group_button: Button
@export var ungroup_button: Button

@export var viewport_shortcut_buttons: Array[BaseButton]

@export var draw_offset_spin_box: SpinBox

@export var piece_directory_input: TextEdit
@export var piece_directory_pick_button: Button
@export var piece_directory_pick_dialog: FileDialog

@export var path_to_board: Container

@export var palette_scene: PackedScene
@export var palette_container: Container

@export var group_name_filter: LineEdit
@export var groups_clear_button: Button
@export var groups_container: Container
var group_checkboxes: Array[CheckBox] = []
var groups_to_add: Array[StringName] = []
var groups_on_draw_preview: Array[StringName] = []

@export var options_button: MenuButton

@export var container_board: Container
@export var info_no_board: Control

enum InputAction {
    INPUT_NONE,
    INPUT_PAINT,
    INPUT_FILL,
    INPUT_ERASE,
    INPUT_PICK,
    INPUT_SELECT,
}

enum Menu {
    MENU_OPTION_X_AXIS,
    MENU_OPTION_Y_AXIS,
    MENU_OPTION_Z_AXIS,
    MENU_OPTION_PAINT_OVERWRITE,
    MENU_OPTION_PICK_COPY_ROTATION,
    MENU_OPTION_PICK_COPY_OFFSET,
    MENU_OPTION_PICK_COPY_GROUPS,
    MENU_OPTION_CURSOR_ROTATE_X,
    MENU_OPTION_CURSOR_ROTATE_Y,
    MENU_OPTION_CURSOR_ROTATE_Z,
    MENU_OPTION_CURSOR_BACK_ROTATE_X,
    MENU_OPTION_CURSOR_BACK_ROTATE_Y,
    MENU_OPTION_CURSOR_BACK_ROTATE_Z,
    MENU_OPTION_CURSOR_FLIP_X,
    MENU_OPTION_CURSOR_FLIP_Y,
    MENU_OPTION_CURSOR_FLIP_Z,
    MENU_OPTION_GROUP,
    MENU_OPTION_UNGROUP,
}

enum PickTargetting {
    PICK_TARGET_PLANE,
    PICK_TARGET_RAYCAST,
}

enum SelectionMode {
    SELECTION_MODE_REPLACE,
    SELECTION_MODE_ADD,
    SELECTION_MODE_REMOVE,
}

enum SelectionDragMode {
    SELECTION_DRAG_MODE_BOX_SELECT,
    SELECTION_DRAG_MODE_TRANSLATE,
}

static var _instance: PuzzleKitEditor3D

var config: ConfigFile

var options_axis_ids: Array[Menu] = [Menu.MENU_OPTION_X_AXIS, Menu.MENU_OPTION_Y_AXIS, Menu.MENU_OPTION_Z_AXIS]

var mode_buttons_group: ButtonGroup
var last_selected_mode_button: BaseButton

var edit_axis: Vector3.Axis
var draw_offset: int
var _accumulated_draw_offset_delta: float = 0.0

var input_action: InputAction = InputAction.INPUT_NONE
var input_mouse_button: MouseButton = MOUSE_BUTTON_NONE

var undo_redo: EditorUndoRedoManager

var palettes: Dictionary[String, ItemList] = {}
var palette_selected_callbacks: Dictionary[String, Callable] = {}
var palette_foldables: Dictionary[String, FoldableContainer] = {}
var palette_foldable_changed_callbacks: Dictionary[String, Callable] = {}
var palette_preview_generator: PalettePreviewGenerator
var _scenes_paths_by_palette_path_and_index: Dictionary[String, Dictionary] = {}

var valid_draw_outline_material: Material
var valid_draw_outline_xray_material: Material
var valid_draw_fill_material: Material
var invalid_draw_outline_material: Material
var invalid_draw_outline_xray_material: Material
var invalid_draw_fill_material: Material
var erase_draw_outline_material: Material
var erase_draw_outline_xray_material: Material
var erase_draw_fill_material: Material
var board_outline_material: Material
var board_outline_xray_material: Material
var board_fill_material: Material
var child_board_outline_material: Material
var child_board_outline_xray_material: Material
var child_board_fill_material: Material
var grid_material: Material
var outline_material_by_group_hash: Dictionary[int, Material]
var outline_xray_material_by_group_hash: Dictionary[int, Material]
var fill_material_by_group_hash: Dictionary[int, Material]

var _draw_preview: Node3D
var _draw_preview_root_node: Node3D
var _draw_preview_pieces: Array[Piece3D]
var _draw_preview_extra_pieces: Array[Piece3D]
var _draw_scene: PackedScene
var _draw_extra_scenes: Array[PackedScene] = []
var _draw_is_unique: bool
var _drawing_board: Board3D
var _preview_blank: ImageTexture

var _board: Board3D
var _board_outline: PieceOutline3D
var _board_outline_will_redraw: bool
var _child_board_outlines: Dictionary[Board3D, PieceOutline3D] = {}

var _additional_group_piece_outlines: Dictionary[Piece3D, PieceOutline3D] = {}
var _additional_groups_label: Label = Label.new()

var _cursor: Node3D
var _cursor_piece_container: Node3D
var _cursor_piece_outline: PieceOutline3D
var _cursor_tile_outline: TileOutline3D
var _cursor_grid_position: Vector3i
var _cursor_grid_direction: Vector3i
var _cursor_plane_position: Vector3
var _cursor_piece: WeakRef
var _cursor_root_node: WeakRef

var _paint_overwrite: bool
var _paint_changes: Array[AddRemoveChange]
var _paint_plane_position: Vector3
var _painted_positions: Array[Vector3i] = []

var _pick_copy_rotation: bool
var _pick_copy_offset: bool
var _pick_copy_groups: bool
var _pick_targetting: PickTargetting = PickTargetting.PICK_TARGET_RAYCAST

var _box_selection_preview_by_viewport: Dictionary[Viewport, BoxSelectionPreview]
var _selection_mode: SelectionMode
var _selection_drag_mode: SelectionDragMode
var _selection_movement_threshold_passed: bool
var _selection_original_mouse_position: Vector2
var _selection_root_nodes: Dictionary[Node3D, int] = {}
var _selection_root_node_bounding_boxes: Dictionary[Node3D, Rect2] = {}
var _selection_bounding_boxes_cached_camera_global_transform: Transform3D
var _selection_bounding_boxes_cached_camera_size: float
var _selection_piece_outlines: Dictionary[Node3D, PieceOutline3D] = {}
var _selection_1x1_piece_multimesh_outline: MultiMeshInstance3D
var _selection_first_click_time: int = 0
var _selection_translate_nodes: Array[Node3D] = []
var _selection_translate_clicked_node: Node3D
var _selection_translate_plane_offset: float = 0.0
var _selection_translate_previous_world_position: Vector3
var _selection_translate_index: int = 0
var _initial_selection: Array[Node] = []
var _new_selection_set: Dictionary[Node, int] = {}

var _grid: Array[ArrayMesh]
var _grid_instances: Array[MeshInstance3D]

func _enter_tree() -> void:
    if is_part_of_edited_scene():
        return
    
    _update_theme()

    ProjectSettings.settings_changed.connect(_on_settings_changed)
    EditorInterface.get_selection().selection_changed.connect(_on_editor_selection_changed)
    undo_redo.history_changed.connect(_update_selection_outlines)
    undo_redo.history_changed.connect(_update_child_board_outlines)
    undo_redo.history_changed.connect(_queue_board_outline_redraw)
    undo_redo.version_changed.connect(_update_selection_outlines)
    undo_redo.version_changed.connect(_update_child_board_outlines)
    undo_redo.version_changed.connect(_queue_board_outline_redraw)
    
    _box_selection_preview_by_viewport = {}
    for i in range(4):
        var viewport := EditorInterface.get_editor_viewport_3d(i)
        var box_selection_preview := BoxSelectionPreview.new()
        viewport.add_child(box_selection_preview)
        _box_selection_preview_by_viewport[viewport] = box_selection_preview
    
    for button in extension_buttons:
        extension_buttons_container.add_child(button)
        button.disabled = not _board
    extension_buttons_container.visible = not extension_buttons.is_empty()
    
    _instance = self

func _exit_tree() -> void:
    if is_part_of_edited_scene():
        return

    ProjectSettings.settings_changed.disconnect(_on_settings_changed)
    EditorInterface.get_selection().selection_changed.disconnect(_on_editor_selection_changed)
    undo_redo.history_changed.disconnect(_update_selection_outlines)
    undo_redo.history_changed.disconnect(_update_child_board_outlines)
    undo_redo.history_changed.disconnect(_queue_board_outline_redraw)
    undo_redo.version_changed.disconnect(_update_selection_outlines)
    undo_redo.version_changed.disconnect(_update_child_board_outlines)
    undo_redo.version_changed.disconnect(_queue_board_outline_redraw)

    # Make sure we leave editor viewport camera culling masks as we found them
    _set_editor_layer_visible(GIZMO_BASE_LAYER, true)
    _set_editor_layer_visible(GIZMO_EDIT_LAYER, true)
    _set_editor_layer_visible(GIZMO_GRID_LAYER, true)

    _clear_additional_group_outlines()

    for viewport: Viewport in _box_selection_preview_by_viewport.keys():
        var box_selection_preview := _box_selection_preview_by_viewport[viewport]
        viewport.remove_child(box_selection_preview)
        box_selection_preview.queue_free()
    _box_selection_preview_by_viewport.clear()
    
    for button in extension_buttons:
        extension_buttons_container.remove_child(button)
    
    _instance = null

func _ready() -> void:
    if is_part_of_edited_scene():
        return

    config = ConfigFile.new()
    config.load(CONFIG_FILE_PATH)

    valid_draw_outline_material = create_tool_material(VALID_COLOR * OUTLINE_COLOR_MULT)
    valid_draw_outline_xray_material = create_xray_tool_material(VALID_COLOR * OUTLINE_COLOR_MULT)
    valid_draw_fill_material = create_tool_material(VALID_COLOR * FILL_COLOR_MULT)
    invalid_draw_outline_material = create_tool_material(INVALID_COLOR * OUTLINE_COLOR_MULT)
    invalid_draw_outline_xray_material = create_xray_tool_material(INVALID_COLOR * OUTLINE_COLOR_MULT)
    invalid_draw_fill_material = create_tool_material(INVALID_COLOR * FILL_COLOR_MULT)
    erase_draw_outline_material = create_tool_material(ERASE_COLOR * OUTLINE_COLOR_MULT)
    erase_draw_outline_xray_material = create_xray_tool_material(ERASE_COLOR * OUTLINE_COLOR_MULT)
    erase_draw_fill_material = create_tool_material(ERASE_COLOR * FILL_COLOR_MULT)
    board_outline_material = create_tool_material(BOARD_COLOR * OUTLINE_COLOR_MULT)
    board_outline_xray_material = create_xray_tool_material(BOARD_COLOR * OUTLINE_COLOR_MULT)
    board_fill_material = create_tool_material(Color(BOARD_COLOR, 0))
    child_board_outline_material = create_tool_material(CHILD_BOARD_COLOR * OUTLINE_COLOR_MULT)
    child_board_outline_xray_material = create_xray_tool_material(CHILD_BOARD_COLOR * OUTLINE_COLOR_MULT)
    child_board_fill_material = create_tool_material(CHILD_BOARD_COLOR * FILL_COLOR_MULT)
    grid_material = create_tool_material(Color(0.5, 0.5, 0.5, 1))
    
    _cursor = Node3D.new()
    add_child(_cursor)

    _cursor_piece_container = Node3D.new()
    _cursor.add_child(_cursor_piece_container)

    _cursor_piece_outline = PieceOutline3D.new()
    _cursor_piece_outline.outline_material = invalid_draw_outline_material
    _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
    _cursor_piece_outline.fill_material = invalid_draw_fill_material
    _cursor_piece_container.add_child(_cursor_piece_outline)

    _cursor_tile_outline = TileOutline3D.new()
    _cursor_tile_outline.outline_material = erase_draw_outline_material
    _cursor_tile_outline.outline_xray_material = erase_draw_outline_xray_material
    _cursor_tile_outline.fill_material = erase_draw_fill_material
    _cursor.add_child(_cursor_tile_outline)

    _drawing_board = Board3D.new()
    add_child(_drawing_board)

    _board_outline = PieceOutline3D.new()
    _board_outline.outline_material = board_outline_material
    _board_outline.outline_xray_material = board_outline_xray_material
    _board_outline.fill_material = board_fill_material
    _board_outline.visible = false
    add_child(_board_outline)

    _selection_1x1_piece_multimesh_outline = MultiMeshInstance3D.new()
    _selection_1x1_piece_multimesh_outline.multimesh = MultiMesh.new()
    _selection_1x1_piece_multimesh_outline.multimesh.transform_format = MultiMesh.TRANSFORM_3D
    var mesh_1x1 := ArrayMesh.new()
    PieceOutline3D.populate_mesh(mesh_1x1, Vector3.ZERO, Vector3.ZERO, {Vector3.ZERO: 1}, Transform3D.IDENTITY)
    mesh_1x1.surface_set_material(0, valid_draw_outline_material)
    mesh_1x1.surface_set_material(1, valid_draw_outline_xray_material)
    mesh_1x1.surface_set_material(2, valid_draw_fill_material)
    _selection_1x1_piece_multimesh_outline.multimesh.mesh = mesh_1x1
    add_child(_selection_1x1_piece_multimesh_outline)

    _grid = []
    _grid_instances = []
    for i in range(3):
        var grid_mesh := ArrayMesh.new()
        var grid_instance := MeshInstance3D.new()
        grid_instance.mesh = grid_mesh
        grid_instance.layers = 1 << MISC_TOOL_LAYER
        add_child(grid_instance)
        _grid.append(grid_mesh)
        _grid_instances.append(grid_instance)
    _draw_grids(Vector3.ONE)
    _hide_all_grids()

    var preview_blank_image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
    preview_blank_image.fill(Color(0, 0, 0, 0))
    _preview_blank = ImageTexture.create_from_image(preview_blank_image)

    _add_shortcuts_to_editor_settings()

    transform_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/transform_mode")
    paint_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/paint_mode")
    fill_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/fill_mode")
    erase_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/erase_mode")
    pick_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/pick_mode")
    select_mode_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/select_mode")
    rotate_x_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_rotate_x")
    rotate_y_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_rotate_y")
    rotate_z_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_rotate_z")
    flip_x_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_flip_x")
    flip_y_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_flip_y")
    flip_z_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/cursor_flip_z")
    group_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/group")
    ungroup_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/ungroup")
    piece_directory_pick_button.shortcut = EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/pick_piece_directory")

    mode_buttons_group = ButtonGroup.new()
    transform_mode_button.button_group = mode_buttons_group
    paint_mode_button.button_group = mode_buttons_group
    fill_mode_button.button_group = mode_buttons_group
    erase_mode_button.button_group = mode_buttons_group
    pick_mode_button.button_group = mode_buttons_group
    select_mode_button.button_group = mode_buttons_group

    last_selected_mode_button = select_mode_button

    transform_mode_button.pressed.connect(_on_tool_mode_changed)
    paint_mode_button.pressed.connect(_on_tool_mode_changed)
    fill_mode_button.pressed.connect(_on_tool_mode_changed)
    erase_mode_button.pressed.connect(_on_tool_mode_changed)
    pick_mode_button.pressed.connect(_on_tool_mode_changed)
    select_mode_button.pressed.connect(_on_tool_mode_changed)

    rotate_x_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_ROTATE_X))
    rotate_y_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_ROTATE_Y))
    rotate_z_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_ROTATE_Z))

    flip_x_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_FLIP_X))
    flip_y_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_FLIP_Y))
    flip_z_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_CURSOR_FLIP_Z))
    
    group_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_GROUP))
    ungroup_button.pressed.connect(_menu_option.bind(Menu.MENU_OPTION_UNGROUP))

    visibility_changed.connect(_on_visibility_changed)

    draw_offset_spin_box.value_changed.connect(_set_draw_offset)

    piece_directory_pick_button.pressed.connect(_on_piece_directory_pick_button_pressed)
    piece_directory_pick_dialog.dir_selected.connect(_on_piece_directory_pick_dialog_dir_selected)
    
    palette_preview_generator = PalettePreviewGenerator.new()
    add_child(palette_preview_generator)

    group_name_filter.text_changed.connect(_on_group_name_filter_text_changed)
    groups_clear_button.pressed.connect(_on_clear_groups_pressed)
    _update_groups_list()

    _additional_groups_label.add_theme_color_override("font_color", Color.WHITE)
    _additional_groups_label.add_theme_font_size_override("font_size", 16)
    _additional_groups_label.add_theme_constant_override("outline_size", 8)

    edit_axis = Vector3.AXIS_Y
    draw_offset = 0

    options_button.get_popup().add_radio_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/edit_x_axis"), Menu.MENU_OPTION_X_AXIS)
    options_button.get_popup().add_radio_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/edit_y_axis"), Menu.MENU_OPTION_Y_AXIS)
    options_button.get_popup().add_radio_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/edit_z_axis"), Menu.MENU_OPTION_Z_AXIS)
    options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(Menu.MENU_OPTION_Y_AXIS), true);
    options_button.get_popup().add_separator("Paint")
    options_button.get_popup().add_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/paint_overwrites"), Menu.MENU_OPTION_PAINT_OVERWRITE)
    options_button.get_popup().add_separator("Pick")
    options_button.get_popup().add_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/pick_copies_rotation"), Menu.MENU_OPTION_PICK_COPY_ROTATION)
    options_button.get_popup().add_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/pick_copies_offset"), Menu.MENU_OPTION_PICK_COPY_OFFSET)
    options_button.get_popup().add_check_shortcut(EditorInterface.get_editor_settings().get_shortcut("puzzle_kit/pick_copies_groups"), Menu.MENU_OPTION_PICK_COPY_GROUPS)
    options_button.get_popup().id_pressed.connect(_menu_option)

    _load_project_settings()
    _on_editor_selection_changed()

func _add_shortcuts_to_editor_settings() -> void:
    # Toolbar
    var shortcut_transform_mode := Shortcut.new()
    shortcut_transform_mode.resource_name = "Transform"
    var input_event_transform_mode := InputEventKey.new()
    input_event_transform_mode.physical_keycode = KEY_T
    shortcut_transform_mode.events.append(input_event_transform_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/transform_mode", shortcut_transform_mode)
    var shortcut_paint_mode := Shortcut.new()
    shortcut_paint_mode.resource_name = "Paint"
    var input_event_paint_mode := InputEventKey.new()
    input_event_paint_mode.physical_keycode = KEY_Q
    shortcut_paint_mode.events.append(input_event_paint_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/paint_mode", shortcut_paint_mode)
    var shortcut_fill_mode := Shortcut.new()
    shortcut_fill_mode.resource_name = "Fill"
    var input_event_fill_mode := InputEventKey.new()
    input_event_fill_mode.physical_keycode = KEY_W
    shortcut_fill_mode.events.append(input_event_fill_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/fill_mode", shortcut_fill_mode)
    var shortcut_erase_mode := Shortcut.new()
    shortcut_erase_mode.resource_name = "Erase"
    var input_event_erase_mode := InputEventKey.new()
    input_event_erase_mode.physical_keycode = KEY_E
    shortcut_erase_mode.events.append(input_event_erase_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/erase_mode", shortcut_erase_mode)
    var shortcut_pick_mode := Shortcut.new()
    shortcut_pick_mode.resource_name = "Pick"
    var input_event_pick_mode := InputEventKey.new()
    input_event_pick_mode.physical_keycode = KEY_R
    shortcut_pick_mode.events.append(input_event_pick_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/pick_mode", shortcut_pick_mode)
    var shortcut_select_mode := Shortcut.new()
    shortcut_select_mode.resource_name = "Select"
    var input_event_select_mode := InputEventKey.new()
    input_event_select_mode.physical_keycode = KEY_V
    shortcut_select_mode.events.append(input_event_select_mode)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/select_mode", shortcut_select_mode)
    var shortcut_cursor_rotate_x := Shortcut.new()
    shortcut_cursor_rotate_x.resource_name = "Cursor Rotate X"
    var input_event_cursor_rotate_x := InputEventKey.new()
    input_event_cursor_rotate_x.physical_keycode = KEY_A
    shortcut_cursor_rotate_x.events.append(input_event_cursor_rotate_x)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_rotate_x", shortcut_cursor_rotate_x)
    var shortcut_cursor_rotate_y := Shortcut.new()
    shortcut_cursor_rotate_y.resource_name = "Cursor Rotate Y"
    var input_event_cursor_rotate_y := InputEventKey.new()
    input_event_cursor_rotate_y.physical_keycode = KEY_S
    shortcut_cursor_rotate_y.events.append(input_event_cursor_rotate_y)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_rotate_y", shortcut_cursor_rotate_y)
    var shortcut_cursor_rotate_z := Shortcut.new()
    shortcut_cursor_rotate_z.resource_name = "Cursor Rotate Z"
    var input_event_cursor_rotate_z := InputEventKey.new()
    input_event_cursor_rotate_z.physical_keycode = KEY_D
    shortcut_cursor_rotate_z.events.append(input_event_cursor_rotate_z)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_rotate_z", shortcut_cursor_rotate_z)
    var shortcut_cursor_flip_x := Shortcut.new()
    shortcut_cursor_flip_x.resource_name = "Cursor Flip X"
    var input_event_cursor_flip_x := InputEventKey.new()
    input_event_cursor_flip_x.physical_keycode = KEY_Z
    shortcut_cursor_flip_x.events.append(input_event_cursor_flip_x)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_flip_x", shortcut_cursor_flip_x)
    var shortcut_cursor_flip_y := Shortcut.new()
    shortcut_cursor_flip_y.resource_name = "Cursor Flip Y"
    var input_event_cursor_flip_y := InputEventKey.new()
    input_event_cursor_flip_y.physical_keycode = KEY_X
    shortcut_cursor_flip_y.events.append(input_event_cursor_flip_y)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_flip_y", shortcut_cursor_flip_y)
    var shortcut_cursor_flip_z := Shortcut.new()
    shortcut_cursor_flip_z.resource_name = "Cursor Flip Z"
    var input_event_cursor_flip_z := InputEventKey.new()
    input_event_cursor_flip_z.physical_keycode = KEY_C
    shortcut_cursor_flip_z.events.append(input_event_cursor_flip_z)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/cursor_flip_z", shortcut_cursor_flip_z)
    var shortcut_group := Shortcut.new()
    shortcut_group.resource_name = "Group"
    var input_event_group := InputEventKey.new()
    input_event_group.physical_keycode = KEY_G
    input_event_group.ctrl_pressed = true
    shortcut_group.events.append(input_event_group)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/group", shortcut_group)
    var shortcut_ungroup := Shortcut.new()
    shortcut_ungroup.resource_name = "Ungroup"
    var input_event_ungroup := InputEventKey.new()
    input_event_ungroup.physical_keycode = KEY_G
    input_event_ungroup.ctrl_pressed = true
    input_event_ungroup.shift_pressed = true
    shortcut_ungroup.events.append(input_event_ungroup)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/ungroup", shortcut_ungroup)
    var shortcut_piece_directory_pick := Shortcut.new()
    shortcut_piece_directory_pick.resource_name = "Pick Piece Directory"
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/pick_piece_directory", shortcut_piece_directory_pick)
    # Options menu
    var shortcut_edit_x_axis := Shortcut.new()
    shortcut_edit_x_axis.resource_name = "Edit X Axis"
    var input_event_edit_x_axis := InputEventKey.new()
    input_event_edit_x_axis.physical_keycode = KEY_Z
    input_event_edit_x_axis.shift_pressed = true
    shortcut_edit_x_axis.events.append(input_event_edit_x_axis)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/edit_x_axis", shortcut_edit_x_axis)
    var shortcut_edit_y_axis := Shortcut.new()
    shortcut_edit_y_axis.resource_name = "Edit Y Axis"
    var input_event_edit_y_axis := InputEventKey.new()
    input_event_edit_y_axis.physical_keycode = KEY_X
    input_event_edit_y_axis.shift_pressed = true
    shortcut_edit_y_axis.events.append(input_event_edit_y_axis)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/edit_y_axis", shortcut_edit_y_axis)
    var shortcut_edit_z_axis := Shortcut.new()
    shortcut_edit_z_axis.resource_name = "Edit Z Axis"
    var input_event_edit_z_axis := InputEventKey.new()
    input_event_edit_z_axis.physical_keycode = KEY_C
    input_event_edit_z_axis.shift_pressed = true
    shortcut_edit_z_axis.events.append(input_event_edit_z_axis)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/edit_z_axis", shortcut_edit_z_axis)
    var shortcut_paint_overwrite := Shortcut.new()
    shortcut_paint_overwrite.resource_name = "Overwrite"
    # var input_event_paint_overwrite := InputEventKey.new()
    # shortcut_paint_overwrite.events.append(input_event_paint_overwrite)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/paint_overwrites", shortcut_paint_overwrite)
    var shortcut_pick_copy_rotation := Shortcut.new()
    shortcut_pick_copy_rotation.resource_name = "Copy Rotation"
    # var input_event_pick_copy_rotation := InputEventKey.new()
    # shortcut_pick_copy_rotation.events.append(input_event_pick_copy_rotation)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/pick_copies_rotation", shortcut_pick_copy_rotation)
    var shortcut_pick_copy_offset := Shortcut.new()
    shortcut_pick_copy_offset.resource_name = "Copy Offset"
    # var input_event_pick_copy_offset := InputEventKey.new()
    # shortcut_pick_copy_offset.events.append(input_event_pick_copy_offset)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/pick_copies_offset", shortcut_pick_copy_offset)
    var shortcut_pick_copy_groups := Shortcut.new()
    shortcut_pick_copy_groups.resource_name = "Copy Groups"
    # var input_event_pick_copy_groups := InputEventKey.new()
    # shortcut_pick_copy_groups.events.append(input_event_pick_copy_groups)
    EditorInterface.get_editor_settings().add_shortcut("puzzle_kit/pick_copies_groups", shortcut_pick_copy_groups)

func _process(_delta: float) -> void:
    if is_part_of_edited_scene():
        return
    
    var viewport := EditorInterface.get_editor_viewport_3d()

    update_cursor_state(viewport.get_camera_3d(), viewport.get_mouse_position())

func _notification(what: int) -> void:
    if is_part_of_edited_scene():
        return
    
    match what:
        NOTIFICATION_THEME_CHANGED:
            _update_theme()
        NOTIFICATION_APPLICATION_FOCUS_OUT:
            emulate_release_input()

func _update_theme() -> void:
    var editor_theme := EditorInterface.get_editor_theme()

    transform_mode_button.icon = editor_theme.get_icon("ToolMove", "EditorIcons")
    paint_mode_button.icon = editor_theme.get_icon("Paint", "EditorIcons")
    fill_mode_button.icon = editor_theme.get_icon("Bucket", "EditorIcons")
    erase_mode_button.icon = editor_theme.get_icon("Eraser", "EditorIcons")
    pick_mode_button.icon = editor_theme.get_icon("ColorPick", "EditorIcons")
    select_mode_button.icon = editor_theme.get_icon("ToolSelect", "EditorIcons")
    rotate_x_button.icon = editor_theme.get_icon("RotateLeft", "EditorIcons")
    rotate_y_button.icon = editor_theme.get_icon("ToolRotate", "EditorIcons")
    rotate_z_button.icon = editor_theme.get_icon("RotateRight", "EditorIcons")
    flip_x_button.icon = editor_theme.get_icon("MirrorX", "EditorIcons")
    flip_y_button.icon = editor_theme.get_icon("GuiSliderGrabberHl", "EditorIcons")
    flip_z_button.icon = editor_theme.get_icon("MirrorY", "EditorIcons")
    group_button.icon = editor_theme.get_icon("Group", "EditorIcons")
    ungroup_button.icon = editor_theme.get_icon("Ungroup", "EditorIcons")
    piece_directory_pick_button.icon = editor_theme.get_icon("Folder", "EditorIcons")
    options_button.icon = editor_theme.get_icon("Tools", "EditorIcons")
    group_name_filter.right_icon = editor_theme.get_icon("Search", "EditorIcons")
    groups_clear_button.icon = editor_theme.get_icon("Clear", "EditorIcons")

func edit(board: Board3D) -> void:
    if board and _board == board:
        return
    
    if _board:
        emulate_release_input()
        if not board:
            transform_mode_button.button_pressed = true
            _on_tool_mode_changed()
        _clear_additional_group_outlines()
        _board.piece_added.disconnect(_draw_additional_group_outline_for_piece)
        _board.piece_removed.disconnect(_clear_additional_group_outline_for_piece)

    _board = board

    if _board:
        if not mode_buttons_group.get_pressed_button():
            transform_mode_button.button_pressed = true
        _on_tool_mode_changed()
        set_process(true)
        _set_interactable(true)
        container_board.visible = true
        info_no_board.visible = false
        _draw_additional_group_outlines()
        _board.piece_added.connect(_draw_additional_group_outline_for_piece)
        _board.piece_removed.connect(_clear_additional_group_outline_for_piece)
    else:
        set_process(false)
        _set_interactable(false)
        transform_mode_button.disabled = true
        container_board.visible = false
        info_no_board.visible = true
        _cursor_piece_outline.visible = false
        _cursor_tile_outline.visible = false
        _hide_all_grids()
    
    _update_path_to_board()
    _update_board_outline()
    _update_child_board_outlines()
    _update_selection_outlines()

func _set_interactable(interactable: bool) -> void:
    transform_mode_button.disabled = not interactable
    paint_mode_button.disabled = not interactable
    fill_mode_button.disabled = not interactable
    erase_mode_button.disabled = not interactable
    pick_mode_button.disabled = not interactable
    select_mode_button.disabled = not interactable
    rotate_x_button.disabled = not interactable
    rotate_y_button.disabled = not interactable
    rotate_z_button.disabled = not interactable
    flip_x_button.disabled = not interactable
    flip_y_button.disabled = not interactable
    flip_z_button.disabled = not interactable
    draw_offset_spin_box.editable = interactable
    piece_directory_pick_button.disabled = not interactable
    options_button.disabled = not interactable

    for button in extension_buttons:
        button.disabled = not interactable

func _on_visibility_changed() -> void:
    if is_part_of_edited_scene():
        return

    if is_visible_in_tree():
        _update_palette()

func _on_settings_changed() -> void:
    if is_part_of_edited_scene():
        return

    _load_project_settings()
    if is_visible_in_tree():
        _update_palette()
    
    if ProjectSettings.check_changed_settings_in_group("global_group"):
        ProjectSettings.save()
        _update_groups_list()

func _load_project_settings() -> void:
    piece_directory_input.text = ProjectSettings.get_setting(SETTING_PIECE_DIRECTORY, "")
    _paint_overwrite = ProjectSettings.get_setting(SETTING_PAINT_OVERWRITES, false)
    options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(Menu.MENU_OPTION_PAINT_OVERWRITE), _paint_overwrite)
    _pick_copy_rotation = ProjectSettings.get_setting(SETTING_PICK_COPIES_ROTATION, false)
    options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(Menu.MENU_OPTION_PICK_COPY_ROTATION), _pick_copy_rotation)
    _pick_copy_offset = ProjectSettings.get_setting(SETTING_PICK_COPIES_OFFSET, false)
    options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(Menu.MENU_OPTION_PICK_COPY_OFFSET), _pick_copy_offset)
    _pick_copy_groups = ProjectSettings.get_setting(SETTING_PICK_COPIES_GROUPS, false)
    options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(Menu.MENU_OPTION_PICK_COPY_GROUPS), _pick_copy_groups)

func _on_editor_selection_changed() -> void:
    edit(_get_board_to_edit_from_scene())
    _update_selection_outlines()
    _auto_enable_group_buttons()

func _get_board_to_edit_from_scene() -> Board3D:
    var edited_scene_root := EditorInterface.get_edited_scene_root()

    if not edited_scene_root:
        return null
    
    # Keep editing same board if edited_scene_root hasn't changed
    if _board and (_board == edited_scene_root or edited_scene_root.is_ancestor_of(_board)):
        return _board

    # Allow editing where scene root is a Board3D
    if edited_scene_root is Board3D:
        return edited_scene_root
    
    var nodes := edited_scene_root.get_children()
    
    # Search through nodes, first Board3D found, at most shallow depth possible
    while not nodes.is_empty():
        for node in nodes:
            if node is Board3D and _is_board_editable(node as Board3D):
                # Found a Board3D
                return node
        
        var children: Array[Node] = []
        for node in nodes:
            children.append_array(node.get_children())
        # Search next depth
        nodes = children

    return null

func _update_path_to_board() -> void:
    # Clear existing buttons
    for node in path_to_board.get_children():
        node.queue_free()
    
    if _board:
        var edited_scene_root := EditorInterface.get_edited_scene_root()
        var board_node_path := edited_scene_root.get_path_to(_board)
        var node_count := board_node_path.get_name_count()
        # Add a button for the root node
        var root_button := Button.new()
        root_button.text = edited_scene_root.name
        root_button.disabled = not edited_scene_root is Board3D
        root_button.z_index = node_count
        root_button.pressed.connect(edit.bind(edited_scene_root as Board3D))
        path_to_board.add_child(root_button)
        # Add buttons for each descendent node in the path to the board
        for i in range(node_count):
            var node_name := board_node_path.get_name(i)
            # If node name is "." then this is the scene root and we already have a button for it
            if node_name == ".":
                continue
            var node_path := board_node_path.slice(0, i + 1)
            var node := edited_scene_root.get_node(node_path)
            var node_button := Button.new()
            node_button.text = node_name
            node_button.disabled = not node is Board3D
            node_button.z_index = node_count - i - 1
            node_button.pressed.connect(edit.bind(node as Board3D))
            path_to_board.add_child(node_button)

func _queue_board_outline_redraw() -> void:
    if _board_outline_will_redraw:
        return

    _board_outline_will_redraw = true
    call_deferred("_update_board_outline")

func _update_board_outline() -> void:
    _board_outline_will_redraw = false

    if not _board or not _board.parent_board:
        _board_outline.visible = false
        return
    
    _board_outline.visible = true
    _board_outline.generate_from(_board, true)
    _board_outline.global_transform = _board.global_transform

func _update_child_board_outlines() -> void:
    if not _board:
        # Clear all outlines
        for board: Board3D in _child_board_outlines.keys().duplicate():
            _remove_child_board_outline_for(board)
        return

    # Remove invalid outlines
    for board: Board3D in _child_board_outlines.keys().duplicate():
        if board.parent_board == _board:
            continue
        _remove_child_board_outline_for(board)
    
    # Create or update valid outlines
    for board in _board._child_boards:
        if board in _child_board_outlines:
            var board_outline := _child_board_outlines[board]
            board_outline.global_transform = board.global_transform
        else:
            var board_outline := PieceOutline3D.new()
            add_child(board_outline)
            board_outline.generate_from(board)
            board_outline.fill_material = child_board_fill_material
            board_outline.outline_material = child_board_outline_material
            board_outline.outline_xray_material = child_board_outline_xray_material
            board_outline.global_transform = board.global_transform
            _child_board_outlines[board] = board_outline
            board.tree_exiting.connect(_remove_child_board_outline_for.bind(board))

func _remove_child_board_outline_for(board: Board3D) -> void:
    if not board:
        return

    var board_outline := _child_board_outlines[board]
    board_outline.free()
    _child_board_outlines.erase(board)
    board.tree_exiting.disconnect(_remove_child_board_outline_for)

func _redraw_child_board_outline_for(board: Board3D) -> void:
    if not board in _child_board_outlines:
        return
    var board_outline := _child_board_outlines[board]
    board_outline.generate_from(board, true)

static func _find_nearest_ancestor_board(node: Node) -> Board3D:
    if not node.is_inside_tree():
        return null
    var search_parent := node.get_parent()
    # Search our parent and parent of parent, etc
    while search_parent:
        # Found a board
        if search_parent is Board3D:
            return search_parent
        # Update which node we're looking at for next iteration
        search_parent = search_parent.get_parent()
    # Reached the root without finding anything
    return null

static func _is_board_editable(board: Board3D) -> bool:
    if not board:
        return false

    var edited_scene_root := EditorInterface.get_edited_scene_root()

    if board == edited_scene_root:
        return true

    if not board.scene_file_path.is_empty() and not edited_scene_root.is_editable_instance(board):
        return false

    if board.parent_board:
        return _is_board_editable(board.parent_board)
    
    return true

func _on_tool_mode_changed() -> void:
    if mode_buttons_group.get_pressed_button() != transform_mode_button:
        last_selected_mode_button = mode_buttons_group.get_pressed_button()
    auto_setup_draw_preview()
    _update_selection_outlines()
    # Hide by default
    _cursor_piece_outline.visible = false
    _cursor_tile_outline.visible = false
    _hide_all_grids()
    # Hide some editor stuff when we don't need it
    _set_editor_layer_visible(GIZMO_BASE_LAYER, mode_buttons_group.get_pressed_button() == transform_mode_button)
    _set_editor_layer_visible(GIZMO_EDIT_LAYER, mode_buttons_group.get_pressed_button() == transform_mode_button)
    _set_editor_layer_visible(GIZMO_GRID_LAYER, mode_buttons_group.get_pressed_button() == transform_mode_button || mode_buttons_group.get_pressed_button() == pick_mode_button || mode_buttons_group.get_pressed_button() == select_mode_button)
    # Reset pick mode
    if mode_buttons_group.get_pressed_button() == pick_mode_button:
        _pick_targetting = PickTargetting.PICK_TARGET_RAYCAST

func _set_draw_offset(value: float) -> void:
    draw_offset = roundi(value)

func _menu_option(id: Menu) -> void:
    match id:
        Menu.MENU_OPTION_X_AXIS, Menu.MENU_OPTION_Y_AXIS, Menu.MENU_OPTION_Z_AXIS:
            for axis_id in options_axis_ids:
                var index := options_button.get_popup().get_item_index(axis_id)
                options_button.get_popup().set_item_checked(index, axis_id == id)
                edit_axis = (id - Menu.MENU_OPTION_X_AXIS) as Vector3.Axis
        Menu.MENU_OPTION_PAINT_OVERWRITE, \
        Menu.MENU_OPTION_PICK_COPY_ROTATION, \
        Menu.MENU_OPTION_PICK_COPY_OFFSET, \
        Menu.MENU_OPTION_PICK_COPY_GROUPS:
            var setting_name := _menu_option_to_setting_name(id)
            if setting_name.is_empty():
                printerr("No setting name for id: %s" % id)
                return
            var property_name := _menu_option_to_property_name(id)
            if property_name.is_empty():
                printerr("No property name for id: %s" % id)
                return
            var value: Variant = get(property_name)
            if not value is bool:
                printerr("Property %s was not a bool for id: %s" % [property_name, id])
                return
            var bool_value: bool = value
            var checked := not bool_value
            set(property_name, checked)
            options_button.get_popup().set_item_checked(options_button.get_popup().get_item_index(id), checked)
            ProjectSettings.set_setting(setting_name, checked)
            ProjectSettings.save()
        Menu.MENU_OPTION_CURSOR_ROTATE_X, Menu.MENU_OPTION_CURSOR_ROTATE_Y, Menu.MENU_OPTION_CURSOR_ROTATE_Z, \
        Menu.MENU_OPTION_CURSOR_BACK_ROTATE_X, Menu.MENU_OPTION_CURSOR_BACK_ROTATE_Y, Menu.MENU_OPTION_CURSOR_BACK_ROTATE_Z:
            var rotation_axis := Vector3()
            if id == Menu.MENU_OPTION_CURSOR_ROTATE_X or id == Menu.MENU_OPTION_CURSOR_BACK_ROTATE_X:
                rotation_axis.x = 1 if id == Menu.MENU_OPTION_CURSOR_ROTATE_X else -1
            elif id == Menu.MENU_OPTION_CURSOR_ROTATE_Y or id == Menu.MENU_OPTION_CURSOR_BACK_ROTATE_Y:
                rotation_axis.y = 1 if id == Menu.MENU_OPTION_CURSOR_ROTATE_Y else -1
            elif id == Menu.MENU_OPTION_CURSOR_ROTATE_Z or id == Menu.MENU_OPTION_CURSOR_BACK_ROTATE_Z:
                rotation_axis.z = 1 if id == Menu.MENU_OPTION_CURSOR_ROTATE_Z else -1
            if mode_buttons_group.get_pressed_button() == paint_mode_button:
                _cursor_piece_container.rotate(rotation_axis, -PI / 2.0)
            elif mode_buttons_group.get_pressed_button() == select_mode_button:
                transform_selection("PuzzleKit Rotate", rotation_axis, -PI / 2.0, Vector3.ONE)
        Menu.MENU_OPTION_CURSOR_FLIP_X, Menu.MENU_OPTION_CURSOR_FLIP_Y, Menu.MENU_OPTION_CURSOR_FLIP_Z:
            var scale_factor := Vector3.ONE
            if id == Menu.MENU_OPTION_CURSOR_FLIP_X:
                scale_factor.x = -1
            elif id == Menu.MENU_OPTION_CURSOR_FLIP_Y:
                scale_factor.y = -1
            elif id == Menu.MENU_OPTION_CURSOR_FLIP_Z:
                scale_factor.z = -1
            if mode_buttons_group.get_pressed_button() == paint_mode_button:
                _cursor_piece_container.scale_object_local(scale_factor)
            elif mode_buttons_group.get_pressed_button() == select_mode_button:
                transform_selection("PuzzleKit Flip", Vector3.ZERO, 0.0, scale_factor)
        Menu.MENU_OPTION_GROUP:
            _group_selection()
        Menu.MENU_OPTION_UNGROUP:
            _ungroup_selection()

func _menu_option_to_setting_name(id: Menu) -> String:
    match id:
        Menu.MENU_OPTION_PAINT_OVERWRITE: return SETTING_PAINT_OVERWRITES
        Menu.MENU_OPTION_PICK_COPY_ROTATION: return SETTING_PICK_COPIES_ROTATION
        Menu.MENU_OPTION_PICK_COPY_OFFSET: return SETTING_PICK_COPIES_OFFSET
        Menu.MENU_OPTION_PICK_COPY_GROUPS: return SETTING_PICK_COPIES_GROUPS
    return ""

func _menu_option_to_property_name(id: Menu) -> StringName:
    match id:
        Menu.MENU_OPTION_PAINT_OVERWRITE: return &"_paint_overwrite"
        Menu.MENU_OPTION_PICK_COPY_ROTATION: return &"_pick_copy_rotation"
        Menu.MENU_OPTION_PICK_COPY_OFFSET: return &"_pick_copy_offset"
        Menu.MENU_OPTION_PICK_COPY_GROUPS: return &"_pick_copy_groups"
    return ""

func transform_selection(action_name: String, rotation_axis: Vector3, rotation_angle: float, scale_factor: Vector3) -> void:
    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes: Dictionary[Node, int] = {}
    for node in editor_selection.get_selected_nodes():
        editor_selected_nodes[node] = 1
    # Get a list of all selected root nodes
    var selected_root_nodes: Dictionary[Node3D, int] = {}
    var selection_aabb := AABB()
    for piece in _board.get_pieces():
        var piece_root_node := _get_piece_root_in_board(piece, _board) as Node3D
        if not piece_root_node:
            continue
        if not piece_root_node in editor_selected_nodes:
            # Not selected
            continue
        if piece_root_node in selected_root_nodes:
            # Already found
            continue
        selected_root_nodes[piece_root_node] = 1
        var node_aabb := AABB(Vector3(piece.grid_position) - Vector3(0.5, 0.5, 0.5), Vector3.ONE)
        if piece_root_node is Board3D:
            var board_node := piece_root_node as Board3D
            node_aabb = board_node._aabb
        if not selection_aabb.has_volume():
            # This is the first piece, centre AABB on it
            selection_aabb = node_aabb
            continue
        selection_aabb = selection_aabb.merge(node_aabb)
    if selected_root_nodes.is_empty():
        return
    var rotating := rotation_axis != Vector3.ZERO and rotation_angle != 0.0
    var selection_center: Vector3 = round(selection_aabb.get_center())
    undo_redo.create_action(action_name, UndoRedo.MERGE_DISABLE, get_node_owner(_board), true, true)
    for selected_root_node in selected_root_nodes:
        var selected_root_node_transformed_basis := selected_root_node.basis.scaled(scale_factor)
        if rotating:
            selected_root_node_transformed_basis = selected_root_node_transformed_basis.rotated(rotation_axis, rotation_angle)
        undo_redo.add_do_property(selected_root_node, "basis", selected_root_node_transformed_basis)
        undo_redo.add_undo_property(selected_root_node, "basis", selected_root_node.basis)
        var selected_root_node_offset := selected_root_node.position - selection_center
        var selected_root_node_offset_length := selected_root_node_offset.length()
        if selected_root_node_offset_length == 0.0:
            continue
        var selected_root_node_offset_normalized := selected_root_node_offset / selected_root_node_offset_length
        var selected_root_node_offset_normalized_transformed := selected_root_node_offset_normalized * scale_factor
        if rotating:
            selected_root_node_offset_normalized_transformed = selected_root_node_offset_normalized_transformed.rotated(rotation_axis, rotation_angle)
        undo_redo.add_do_property(selected_root_node, "position", round(selection_center + selected_root_node_offset_normalized_transformed * selected_root_node_offset_length))
        undo_redo.add_undo_property(selected_root_node, "position", selected_root_node.position)
        var path_to_selected_root_node := EditorInterface.get_edited_scene_root().get_path_to(selected_root_node)
        undo_redo.add_do_method(PuzzleKitSync3D, "reset_piece_state", path_to_selected_root_node)
        undo_redo.add_undo_method(PuzzleKitSync3D, "reset_piece_state", path_to_selected_root_node)
    undo_redo.commit_action(true)
    _queue_board_outline_redraw()
    _update_child_board_outlines()

func _set_editor_layer_visible(layer: int, value: bool) -> void:
    for i in range(4):
        var viewport_camera := EditorInterface.get_editor_viewport_3d(i).get_camera_3d()
        var viewport_layer := layer
        if layer == GIZMO_BASE_LAYER:
            viewport_layer = layer + i
        if value:
            viewport_camera.cull_mask |= (1 << viewport_layer)
        else:
            viewport_camera.cull_mask &= ~(1 << viewport_layer)

func _update_selection_outlines(selected_nodes: Array[Node] = EditorInterface.get_selection().get_selected_nodes()) -> void:
    if not _board or mode_buttons_group.get_pressed_button() == transform_mode_button:
        # Clear all outlines
        for piece_outline: PieceOutline3D in _selection_piece_outlines.values():
            piece_outline.free()
        _selection_piece_outlines.clear()
        return
    
    var selected_root_node_set: Dictionary[Node3D, int] = {}
    var selected_1x1_piece_transforms: Array[Transform3D] = []
    
    for node in selected_nodes:
        var root_node := _get_node_root_in_ancestor(node, _board) as Node3D

        if not root_node:
            continue

        if root_node in selected_root_node_set:
            # Already processed this root node
            continue
        
        if root_node == _board:
            continue
        
        selected_root_node_set[root_node] = 1

        if root_node is Piece3D and (root_node as Piece3D).get_child_piece_count() == 0:
            # Render selection for simple pieces in a multi-mesh instead
            selected_1x1_piece_transforms.append(root_node.global_transform)
            # Remove outline for piece if it exists
            if root_node in _selection_piece_outlines:
                var piece_outline := _selection_piece_outlines[root_node]
                piece_outline.free()
                _selection_piece_outlines.erase(root_node)
            continue
        
        if root_node in _selection_piece_outlines:
            var piece_outline := _selection_piece_outlines[root_node]
            piece_outline.global_transform = root_node.global_transform
        else:
            var piece_outline := PieceOutline3D.new()
            piece_outline.generate_from(root_node)
            piece_outline.global_transform = root_node.global_transform
            piece_outline.fill_material = valid_draw_fill_material
            piece_outline.outline_material = valid_draw_outline_material
            piece_outline.outline_xray_material = valid_draw_outline_xray_material
            add_child(piece_outline)
            _selection_piece_outlines[root_node] = piece_outline
    
    # Remove piece outlines that are no longer selected
    for root_node: Node3D in _selection_piece_outlines.keys().duplicate():
        if root_node in selected_root_node_set:
            continue
        
        var piece_outline := _selection_piece_outlines[root_node]
        piece_outline.free()
        _selection_piece_outlines.erase(root_node)
    
    # Setup multi-mesh
    _selection_1x1_piece_multimesh_outline.multimesh.instance_count = selected_1x1_piece_transforms.size()
    for i in range(selected_1x1_piece_transforms.size()):
        _selection_1x1_piece_multimesh_outline.multimesh.set_instance_transform(i, selected_1x1_piece_transforms[i])

func _redraw_selection_outline_for(node: Node3D) -> void:
    if not node in _selection_piece_outlines:
        return
    var node_outline := _selection_piece_outlines[node]
    node_outline.generate_from(node, true)

#region Grid
func _draw_grids(cell_size: Vector3) -> void:
    for i in range(3):
        var grid := _grid[i]

        grid.clear_surfaces()

        var axis_n1 := Vector3()
        axis_n1[(i + 1) % 3] = cell_size[(i + 1) % 3]
        var axis_n2 := Vector3()
        axis_n2[(i + 2) % 3] = cell_size[(i + 2) % 3]

        var grid_points := PackedVector3Array()
        var grid_colors := PackedColorArray()

        for j in range(-GRID_CURSOR_SIZE, GRID_CURSOR_SIZE + 1):
            for k in range(-GRID_CURSOR_SIZE, GRID_CURSOR_SIZE + 1):
                var p := axis_n1 * (j - 0.5) + axis_n2 * (k - 0.5)
                var trans := pow(maxf(0, 1.0 - (Vector2(j - 0.5, k - 0.5).length() / GRID_CURSOR_SIZE)), 2)

                var pj := axis_n1 * (j + 0.5) + axis_n2 * (k - 0.5)
                var transj := pow(maxf(0, 1.0 - (Vector2(j + 0.5, k - 0.5).length() / GRID_CURSOR_SIZE)), 2)

                var pk := axis_n1 * (j - 0.5) + axis_n2 * (k + 0.5)
                var transk := pow(maxf(0, 1.0 - (Vector2(j - 0.5, k + 0.5).length() / GRID_CURSOR_SIZE)), 2)

                grid_points.push_back(p)
                grid_points.push_back(pk)
                grid_colors.push_back(Color(1, 1, 1, trans))
                grid_colors.push_back(Color(1, 1, 1, transk))

                grid_points.push_back(p)
                grid_points.push_back(pj)
                grid_colors.push_back(Color(1, 1, 1, trans))
                grid_colors.push_back(Color(1, 1, 1, transj))

        var d := Array()
        d.resize(Mesh.ARRAY_MAX)
        d[Mesh.ARRAY_VERTEX] = grid_points
        d[Mesh.ARRAY_COLOR] = grid_colors
        grid.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, d)
        grid.surface_set_material(0, grid_material)

func _hide_all_grids() -> void:
    for i in range(3):
        _grid_instances[i].visible = false
#endregion

#region Piece palette
func _on_piece_directory_pick_button_pressed() -> void:
    piece_directory_pick_dialog.show()

func _on_piece_directory_pick_dialog_dir_selected(dir: String) -> void:
    piece_directory_input.text = dir
    ProjectSettings.set_setting(SETTING_PIECE_DIRECTORY, dir)
    ProjectSettings.save()
    _update_palette()

func _on_palette_item_selected(index: int, palette_subdirectory: String) -> void:
    for other_palette_subdirectory in palettes:
        if other_palette_subdirectory == palette_subdirectory:
            continue
        palettes[other_palette_subdirectory].deselect_all()
    _draw_scene = _get_scene_for_palette_index(index, palette_subdirectory)
    auto_setup_draw_preview()
    _cursor_piece_container.basis = Basis.IDENTITY
    _on_clear_groups_pressed()
    # Automatically change tool when palette item is manually selected
    if not _draw_scene:
        erase_mode_button.set_pressed(true)
        _on_tool_mode_changed()
    elif mode_buttons_group.get_pressed_button() != paint_mode_button and mode_buttons_group.get_pressed_button() != fill_mode_button:
        paint_mode_button.set_pressed(true)
        _on_tool_mode_changed()

func _select_scene_in_palettes(selected_scene_file_path: String) -> void:
    for palette_subdirectory in palettes:
        var palette := palettes[palette_subdirectory]
        var index := _get_palette_index_for_path(selected_scene_file_path, palette_subdirectory)
        if index == -1:
            # Scene not in this palette
            palette.deselect_all()
            continue
        # Found scene to select
        palette.select(index)
        _on_palette_item_selected(index, palette_subdirectory)

func _get_scene_for_palette_index(index: int, palette_subdirectory: String) -> PackedScene:
    if not palette_subdirectory in _scenes_paths_by_palette_path_and_index:
        return null
    var scene_paths_by_index: Dictionary = _scenes_paths_by_palette_path_and_index[palette_subdirectory]
    if not index in scene_paths_by_index:
        return null
    var scene_path: String = scene_paths_by_index[index]
    return load(scene_path) as PackedScene

func _get_palette_index_for_path(file_path: String, palette_subdirectory: String) -> int:
    if not palette_subdirectory in _scenes_paths_by_palette_path_and_index:
        return -1
    var scene_paths_by_index: Dictionary = _scenes_paths_by_palette_path_and_index[palette_subdirectory]
    for index: int in scene_paths_by_index:
        if scene_paths_by_index[index] == file_path:
            return index
    return -1

func _update_palette() -> void:
    var piece_palette_base_directory: String = ProjectSettings.get_setting(SETTING_PIECE_DIRECTORY, "")
    if piece_palette_base_directory.is_empty():
        # Default to all resources
        piece_palette_base_directory = "res://"
    
    if not DirAccess.dir_exists_absolute(piece_palette_base_directory):
        # Keep existing palette by default
        return
    
    for palette_subdirectory: String in palettes.keys():
        # if not palette_subdirectory.begins_with(piece_palette_base_directory):
        _remove_palette(palette_subdirectory)

    _add_to_palette_from_dir(piece_palette_base_directory, piece_palette_base_directory)

    if palettes.size() == 1:
        for palette_subdirectory in palettes:
            palette_container.add_child(palettes[palette_subdirectory])
    else:
        for palette_subdirectory in palettes:
            var foldable := FoldableContainer.new()
            palette_foldables[palette_subdirectory] = foldable
            if palette_subdirectory == piece_palette_base_directory:
                foldable.title = "."
            else:
                foldable.title = palette_subdirectory.substr(piece_palette_base_directory.length() + 1)
            if config.get_value(CONFIG_SECTION_FOLDED_PALETTE_PATHS, palette_subdirectory, false) == true:
                foldable.fold()
            var foldable_changed_callback := _foldable_changed.bind(palette_subdirectory)
            foldable.folding_changed.connect(foldable_changed_callback)
            palette_foldable_changed_callbacks[palette_subdirectory] = foldable_changed_callback
            foldable.add_child(palettes[palette_subdirectory])
            palette_container.add_child(foldable)

func _create_palette(palette_subdirectory: String) -> ItemList:
    if palette_subdirectory in palettes:
        return palettes[palette_subdirectory]
    
    var palette := palette_scene.instantiate() as ItemList
    if not palette:
        printerr("Failed to create palette ItemList")
        return null

    palettes[palette_subdirectory] = palette

    var palette_selected_callback := _on_palette_item_selected.bind(palette_subdirectory)
    palette_selected_callbacks[palette_subdirectory] = palette_selected_callback
    palette.item_selected.connect(palette_selected_callback)

    return palette

func _remove_palette(palette_subdirectory: String) -> void:
    var palette := palettes[palette_subdirectory]
    palettes.erase(palette_subdirectory)
    var palette_selected_callback := palette_selected_callbacks[palette_subdirectory]
    palette_selected_callbacks.erase(palette_subdirectory)
    palette.item_selected.disconnect(palette_selected_callback)
    palette.queue_free()
    if palette_subdirectory in palette_foldables:
        var foldable := palette_foldables[palette_subdirectory]
        palette_foldables.erase(palette_subdirectory)
        var palette_foldable_changed_callback := palette_foldable_changed_callbacks[palette_subdirectory]
        foldable.folding_changed.disconnect(palette_foldable_changed_callback)
        foldable.queue_free()

func _add_to_palette_from_dir(path: String, base_path: String) -> void:
    for dir_name in DirAccess.get_directories_at(path):
        if dir_name.begins_with("."):
            # Ignore hidden directories
            continue
        _add_to_palette_from_dir(path.path_join(dir_name), base_path)
    var scenes_by_path: Dictionary[String, PackedScene] = {}
    for filename in DirAccess.get_files_at(path):
        if not filename.ends_with(".scn") and not filename.ends_with(".tscn"):
            # Only interested in scenes
            continue
        var file_path := path.path_join(filename)
        var packed_scene := load(file_path) as PackedScene
        if not packed_scene:
            # Failed to load scene
            continue
        scenes_by_path[file_path] = packed_scene
    if not scenes_by_path.is_empty():
        var palette := _create_palette(path)
        if not palette:
            printerr("Could not create palette for path: %s" % path)
            return
        palette.clear()
        for file_path in scenes_by_path:
            var packed_scene := scenes_by_path[file_path]
            var scene_state := packed_scene.get_state()
            var scene_root_name := scene_state.get_node_name(0)
            var item_index := palette.add_item(scene_root_name, _preview_blank)
            var scene_paths_by_index: Dictionary = _scenes_paths_by_palette_path_and_index.get_or_add(path, {})
            scene_paths_by_index[item_index] = file_path
            _setup_palette_item_icon(file_path, palette, path)

func _setup_palette_item_icon(file_path: String, palette: ItemList, palette_subdirectory: String) -> void:
    var palette_preview := await palette_preview_generator.generate_from_path(file_path)
    if not palette:
        return
    var palette_index := _get_palette_index_for_path(file_path, palette_subdirectory)
    if palette_index == -1:
        # File path no longer in palette (e.g. was removed before preview was generated)
        return
    palette.set_item_icon(palette_index, palette_preview.texture)

func _foldable_changed(is_folded: bool, palette_subdirectory: String) -> void:
    config.set_value(CONFIG_SECTION_FOLDED_PALETTE_PATHS, palette_subdirectory, is_folded)
    config.save(CONFIG_FILE_PATH)
#endregion

#region Add to Groups
func _on_group_name_filter_text_changed(filter: String) -> void:
    _update_filtered_groups(filter)

func _update_groups_list() -> void:
    var global_groups := _load_global_groups_from_config_file()
    var global_groups_to_add := global_groups.duplicate()

    # Remove checkboxes for deleted groups
    for group_checkbox: CheckBox in group_checkboxes.duplicate():
        if group_checkbox.text in global_groups:
            # CheckBox still valid
            global_groups_to_add.erase(group_checkbox.text)
            continue
        groups_to_add.erase(group_checkbox.text)
        group_checkbox.pressed.disconnect(_on_group_checkbox_pressed)
        groups_container.remove_child(group_checkbox)
        group_checkboxes.erase(group_checkbox)
        group_checkbox.queue_free()
    
    # Add new checkboxes for created groups
    for group_name in global_groups_to_add:
        var group_checkbox := CheckBox.new()
        group_checkbox.text = group_name
        group_checkbox.pressed.connect(_on_group_checkbox_pressed)
        groups_container.add_child(group_checkbox)
        group_checkboxes.append(group_checkbox)
    
    global_groups.sort()
    # Reorder
    for group_checkbox in group_checkboxes:
        groups_container.move_child(group_checkbox, global_groups.find(group_checkbox.text))

    _update_filtered_groups(group_name_filter.text)

func _load_global_groups_from_config_file() -> PackedStringArray:
    var project_config := ConfigFile.new()

    if project_config.load("res://project.godot") != OK:
        return []

    if not project_config.has_section("global_group"):
        return []
    
    var _global_groups := project_config.get_section_keys("global_group")
    _global_groups.sort()
    return _global_groups

func _on_group_checkbox_pressed() -> void:
    for group_checkbox in group_checkboxes:
        if group_checkbox.text in groups_on_draw_preview:
            continue
        if group_checkbox.button_pressed and not group_checkbox.text in groups_to_add:
            groups_to_add.append(group_checkbox.text)
        elif not group_checkbox.button_pressed and group_checkbox.text in groups_to_add:
            groups_to_add.erase(group_checkbox.text)
    _update_filtered_groups(group_name_filter.text)
    auto_setup_draw_preview()

func _sync_group_checkboxes() -> void:
    for group_checkbox in group_checkboxes:
        var group_is_on_draw_preview := group_checkbox.text in groups_on_draw_preview
        group_checkbox.button_pressed = group_is_on_draw_preview or group_checkbox.text in groups_to_add
        group_checkbox.disabled = group_is_on_draw_preview

func _update_filtered_groups(filter: String) -> void:
    for group_checkbox in group_checkboxes:
        group_checkbox.visible = group_checkbox.button_pressed or filter.is_empty() or group_checkbox.text.contains(filter)

func _on_clear_groups_pressed() -> void:
    groups_to_add.clear()
    _sync_group_checkboxes()
    _update_filtered_groups(group_name_filter.text)

func _get_additional_groups_outline_material(value: int) -> Material:
    if value in outline_material_by_group_hash:
        return outline_material_by_group_hash[value]
    var outline_material := create_tool_material(get_color_for_hash(value) * OUTLINE_COLOR_MULT)
    outline_material_by_group_hash[value] = outline_material
    return outline_material

func _get_additional_groups_outline_xray_material(value: int) -> Material:
    if value in outline_xray_material_by_group_hash:
        return outline_xray_material_by_group_hash[value]
    var outline_xray_material := create_xray_tool_material(get_color_for_hash(value) * OUTLINE_COLOR_MULT)
    outline_xray_material_by_group_hash[value] = outline_xray_material
    return outline_xray_material

func _get_additional_groups_fill_material(value: int) -> Material:
    if value in fill_material_by_group_hash:
        return fill_material_by_group_hash[value]
    var fill_material := create_tool_material(get_color_for_hash(value) * FILL_COLOR_MULT)
    fill_material_by_group_hash[value] = fill_material
    return fill_material

func _clear_additional_group_outlines() -> void:
    for outline: PieceOutline3D in _additional_group_piece_outlines.values():
        outline.queue_free()
    _additional_group_piece_outlines.clear()

func _draw_additional_group_outlines() -> void:
    if not _board:
        return
    for piece in _board._pieces:
        _draw_additional_group_outline_for_piece(piece)

func _clear_additional_group_outline_for_piece(piece: Piece3D) -> void:
    if not piece in _additional_group_piece_outlines:
        return
    
    var outline := _additional_group_piece_outlines[piece]
    outline.queue_free()
    _additional_group_piece_outlines.erase(piece)

func _draw_additional_group_outline_for_piece(piece: Piece3D) -> void:
    var additional_groups := get_additional_groups(piece)
    if additional_groups.is_empty():
        return

    var additional_groups_hash := get_hash_for_groups(additional_groups)
    var outline := PieceOutline3D.new()
    piece.add_child(outline)
    outline.generate_from(piece)
    outline.fill_material = _get_additional_groups_fill_material(additional_groups_hash)
    outline.outline_material = _get_additional_groups_outline_material(additional_groups_hash)
    outline.outline_xray_material = _get_additional_groups_outline_xray_material(additional_groups_hash)
    outline.transform = Transform3D.IDENTITY
    _additional_group_piece_outlines[piece] = outline

static func get_additional_groups(node: Node) -> Array[StringName]:
    if node.scene_file_path.is_empty():
        return []
    var packed_scene := load(node.scene_file_path) as PackedScene
    if not packed_scene:
        return []
    var groups := node.get_groups()
    var scene_state := packed_scene.get_state()
    while scene_state:
        for group in scene_state.get_node_groups(0):
            groups.erase(group)
        scene_state = scene_state.get_base_scene_state()
    return groups

static func get_hash_for_groups(groups: Array[StringName]) -> int:
    groups.sort()
    return ",".join(groups).hash()

static func get_color_for_hash(value: int) -> Color:
    var h := ((value & 0xFF0000) >> 16) / 256.0
    var sv := remap(value & 0x00FFFF, 0, 65536, 0.0, 1.0)
    return Color.from_hsv(h, remap(sv, 0, 1, 0.75, 1), remap(sv, 0, 1, 1, 0.75))
#endregion

#region Input
func forward_spatial_input_event(viewport_camera: Camera3D, event: InputEvent) -> int:
    # Don't do anything if we don't have an active board to edit
    if not _board:
        return EditorPlugin.AFTER_GUI_INPUT_PASS

    # If the mouse is currently captured, we are most likely in freelook mode.
    # In this case, disable shortcuts to avoid conflicts with freelook navigation.
    if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
        return EditorPlugin.AFTER_GUI_INPUT_PASS

    if event is InputEventKey:
        var k := event as InputEventKey
        if k.is_pressed() and not k.is_echo():
            # Transform mode (toggle button):
            # If we are in Transform mode we pass the events to the 3D editor,
            # but if the Transform mode shortcut is pressed again, we go back to the last-selected mode button
            if mode_buttons_group.get_pressed_button() == transform_mode_button:
                if transform_mode_button.shortcut.has_valid_event() and transform_mode_button.shortcut.matches_event(event):
                    last_selected_mode_button.set_pressed(true)
                    _on_tool_mode_changed()
                    accept_event()
                    return EditorPlugin.AFTER_GUI_INPUT_STOP
                return EditorPlugin.AFTER_GUI_INPUT_PASS
            # Tool modes and tool actions:
            for button in viewport_shortcut_buttons:
                if button.shortcut and button.shortcut.has_valid_event() and button.shortcut.matches_event(event):
                    if not button.disabled:
                        if button.toggle_mode:
                            button.button_pressed = button.button_group or not button.pressed
                            if button.button_group == mode_buttons_group:
                                _on_tool_mode_changed()
                        else:
                            # Can't press a button without toggle mode, so just emit the signal directly.
                            button.pressed.emit()
                    accept_event()
                    return EditorPlugin.AFTER_GUI_INPUT_STOP

    if event is InputEventMouseButton:
        var mb := event as InputEventMouseButton

        # Change draw offset with Ctrl + Scroll Wheel
        if mode_buttons_group.get_pressed_button() != transform_mode_button:
            if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.is_command_or_control_pressed():
                if mb.is_pressed():
                    draw_offset_spin_box.value += mb.factor
                return EditorPlugin.AFTER_GUI_INPUT_STOP
            if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.is_command_or_control_pressed():
                if mb.is_pressed():
                    draw_offset_spin_box.value -= mb.factor
                return EditorPlugin.AFTER_GUI_INPUT_STOP
        
        if mb.is_pressed():
            # Ignore input in transform mode
            if mode_buttons_group.get_pressed_button() == transform_mode_button:
                return EditorPlugin.AFTER_GUI_INPUT_PASS

            if input_action != InputAction.INPUT_NONE:
                # Already performing an input
                return EditorPlugin.AFTER_GUI_INPUT_PASS
            if mb.button_index == MOUSE_BUTTON_LEFT:
                if mode_buttons_group.get_pressed_button() == paint_mode_button:
                    input_action = InputAction.INPUT_PAINT
                elif mode_buttons_group.get_pressed_button() == fill_mode_button:
                    input_action = InputAction.INPUT_FILL
                elif mode_buttons_group.get_pressed_button() == erase_mode_button:
                    input_action = InputAction.INPUT_ERASE
                elif mode_buttons_group.get_pressed_button() == pick_mode_button:
                    input_action = InputAction.INPUT_PICK
                elif mode_buttons_group.get_pressed_button() == select_mode_button:
                    input_action = InputAction.INPUT_SELECT
                    if mb.is_command_or_control_pressed():
                        _selection_mode = SelectionMode.SELECTION_MODE_REMOVE
                    elif mb.shift_pressed:
                        _selection_mode = SelectionMode.SELECTION_MODE_ADD
                    else:
                        _selection_mode = SelectionMode.SELECTION_MODE_REPLACE
            elif mb.button_index == MOUSE_BUTTON_RIGHT:
                if Input.is_key_pressed(KEY_SHIFT):
                    if _cursor_piece and _cursor_piece.get_ref() and _cursor_piece.get_ref() is Piece3D:
                        for piece_action in extension_piece_actions:
                            var piece: Piece3D = _cursor_piece.get_ref()
                            if piece_action.group_filter and not piece_action.group_filter.matches_3d(piece):
                                continue
                            var context := get_callback_context()
                            context.piece = piece
                            piece_action.callback.call(context)
                            break
                    return EditorPlugin.AFTER_GUI_INPUT_STOP
                input_action = InputAction.INPUT_PICK
                if mode_buttons_group.get_pressed_button() == pick_mode_button or mode_buttons_group.get_pressed_button() == select_mode_button:
                    _pick_targetting = PickTargetting.PICK_TARGET_RAYCAST
                else:
                    _pick_targetting = PickTargetting.PICK_TARGET_PLANE
            else:
                return EditorPlugin.AFTER_GUI_INPUT_PASS
            
            if input_action != InputAction.INPUT_NONE:
                input_mouse_button = mb.button_index
            
            if do_input_action(viewport_camera, mb.position, true):
                return EditorPlugin.AFTER_GUI_INPUT_STOP
            return EditorPlugin.AFTER_GUI_INPUT_PASS
        else:
            if mb.button_index == input_mouse_button:
                if input_action == InputAction.INPUT_PAINT || input_action == InputAction.INPUT_FILL:
                    _commit_paint_changes("PuzzleKit Paint" if input_action == InputAction.INPUT_PAINT else "PuzzleKit Fill")
                elif input_action == InputAction.INPUT_ERASE:
                    _commit_paint_changes("PuzzleKit Erase")
                elif input_action == InputAction.INPUT_SELECT:
                    for box_selection_preview: BoxSelectionPreview in _box_selection_preview_by_viewport.values():
                        box_selection_preview.clear()
                    _selection_translate_nodes.clear()
                    _selection_root_nodes.clear()
                    _selection_root_node_bounding_boxes.clear()
                    _initial_selection.clear()
                    _selection_translate_clicked_node = null
                    var editor_selection := EditorInterface.get_selection()
                    if _selection_movement_threshold_passed and _selection_drag_mode == SelectionDragMode.SELECTION_DRAG_MODE_BOX_SELECT:
                        # Box selection
                        var current_editor_selection := editor_selection.get_selected_nodes()
                        # Deselect nodes that should no longer be selected
                        for node in current_editor_selection:
                            if node in _new_selection_set:
                                continue
                            editor_selection.remove_node(node)
                        # Select nodes that should now be selected
                        for node in _new_selection_set:
                            editor_selection.add_node(node)
                    elif not _selection_movement_threshold_passed:
                        # Select what's under cursor
                        update_cursor_state_raycast_piece(viewport_camera, mb.position)
                        var is_double_click := Time.get_ticks_msec() - _selection_first_click_time <= 500
                        var new_selection: Node = null
                        var select_node: Variant = _cursor_root_node.get_ref() if _cursor_root_node else null
                        if select_node is Node3D:
                            new_selection = select_node
                        if _selection_mode == SelectionMode.SELECTION_MODE_REMOVE:
                            if new_selection in editor_selection.get_selected_nodes():
                                editor_selection.remove_node(new_selection)
                        elif _selection_mode == SelectionMode.SELECTION_MODE_ADD:
                            if new_selection:
                                editor_selection.add_node(new_selection)
                        elif is_double_click and new_selection is Board3D and new_selection in editor_selection.get_selected_nodes():
                            # Edit double-clicked Board3D
                            board_edit_requested.emit(new_selection as Board3D)
                        elif is_double_click and not new_selection and editor_selection.get_selected_nodes().is_empty():
                            # Back out to current Board3D's parent
                            if _board.parent_board:
                                board_edit_requested.emit(_board.parent_board)
                        else: # _selection_mode == SelectionMode.SELECTION_MODE_REPLACE
                            editor_selection.clear()
                            if new_selection:
                                editor_selection.add_node(new_selection)
                            _selection_first_click_time = Time.get_ticks_msec()

                input_action = InputAction.INPUT_NONE
                input_mouse_button = MOUSE_BUTTON_NONE

    if event is InputEventMouseMotion:
        var mm := event as InputEventMouseMotion

        if do_input_action(viewport_camera, mm.position, false):
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        return EditorPlugin.AFTER_GUI_INPUT_PASS

    if event is InputEventPanGesture:
        # Ignore input in transform mode
        if mode_buttons_group.get_pressed_button() == transform_mode_button:
            return EditorPlugin.AFTER_GUI_INPUT_PASS

        var pg := event as InputEventPanGesture
        # Change draw offset with Ctrl + Pan Gesture
        if pg.is_command_or_control_pressed():
            var delta := pg.delta.y * 0.5
            _accumulated_draw_offset_delta += delta
            var step := 0
            if abs(_accumulated_draw_offset_delta) > 1.0:
                step = signi(roundi(_accumulated_draw_offset_delta))
                _accumulated_draw_offset_delta -= step
            if step:
                draw_offset_spin_box.value += step
            return EditorPlugin.AFTER_GUI_INPUT_STOP

    return EditorPlugin.AFTER_GUI_INPUT_PASS

func _commit_paint_changes(action_name: String) -> void:
    if _paint_changes.is_empty():
        return

    var to_board_transform := _board.transform.affine_inverse()
    # Setup undo history
    # `backward_undo_ops` is set to true in `create_action` so we don't need to add undo methods in reverse
    undo_redo.create_action(action_name, UndoRedo.MERGE_DISABLE, get_node_owner(_board), true, true)
    undo_redo.add_undo_method(self, "_queue_board_outline_redraw")
    # Perform all remove actions first to keep running session in-sync
    for change in _paint_changes:
        if change.action == AddRemoveChange.Action.REMOVE:
            change.register_with_undo_redo(undo_redo)
    for change in _paint_changes:
        if change.action == AddRemoveChange.Action.ADD:
            _drawing_board.remove_child(change.node)
            change.node.transform = to_board_transform * change.node.transform
            _board.add_child(change.node, true)
            change.node.owner = get_node_owner(_board)
            change.owner = change.node.owner
            change.parent = change.node.get_parent()
            change.index = change.node.get_index(false)
            change.register_with_undo_redo(undo_redo)
    undo_redo.add_do_method(self, "_queue_board_outline_redraw")
    undo_redo.commit_action(false)
    _paint_changes.clear()
    _queue_board_outline_redraw()

func do_input_action(camera: Camera3D, mouse_position: Vector2, click: bool) -> bool:
    if input_action == InputAction.INPUT_PAINT:
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        var cursor_positions: Array[Vector3i]
        if click:
            _paint_changes = []
            _painted_positions = []
            # Always try to draw once under cursor on click
            cursor_positions = [_cursor_grid_position]
        else:
            # Get positions between position we previously painted at and new position (in case of fast mouse movement)
            cursor_positions = get_cells_entered(_paint_plane_position, _cursor_plane_position)
        _paint_plane_position = _cursor_plane_position
        # Nothing to draw
        if not _draw_scene:
            return true
        for cursor_position in cursor_positions:
            _cursor.global_position = cursor_position
            if cursor_position in _painted_positions:
                # Don't paint same position twice
                continue
            _painted_positions.append(cursor_position)
            if _paint_overwrite and not erase_pieces_overlapping_preview():
                continue
            if not can_paint_at_preview_position():
                continue
            # Remove same-scene nodes if there's a piece marked as unique
            if _draw_is_unique:
                var nodes_to_erase: Array[Node3D] = []
                for piece in _board.get_root_board().get_pieces(null, true):
                    var piece_root_node := _get_piece_root_in_board(piece, piece._board)
                    if not piece_root_node is Node3D:
                        continue
                    var piece_root_node3d: Node3D = piece_root_node
                    if piece_root_node3d.scene_file_path != _draw_scene.resource_path:
                        # Not a piece from the same draw scene
                        continue
                    if nodes_to_erase.has(piece_root_node3d):
                        continue
                    if not _is_board_editable(piece._board):
                        continue
                    nodes_to_erase.append(piece_root_node3d)
                for node_to_erase in nodes_to_erase:
                    var erase_change := AddRemoveChange.create_from(node_to_erase, AddRemoveChange.Action.REMOVE)
                    _paint_changes.append(erase_change)
                    node_to_erase.get_parent().remove_child(node_to_erase)
            var node := _draw_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
            var node3d := node as Node3D
            if not node3d:
                node.queue_free()
                return true
            # Add to custom groups
            for group in groups_to_add:
                if node3d.is_in_group(group):
                    continue
                node3d.add_to_group(group, true)
            _drawing_board.add_child(node3d, true)
            node3d.global_transform = _cursor_piece_container.global_transform
            if node3d is Piece3D and _draw_preview_root_node is Piece3D:
                var piece := node3d as Piece3D
                var preview_piece := _draw_preview_root_node as Piece3D
                var preview_extra_properties := preview_piece.get_property_values()
                for property_path in piece._extra_property_paths:
                    piece.set_value(property_path, preview_extra_properties.get(property_path, null))
                    piece.set_previous_value(property_path, preview_extra_properties.get(property_path, null))
            var change := AddRemoveChange.create_from(node3d, AddRemoveChange.Action.ADD)
            _paint_changes.append(change)
            for extra_scene in _draw_extra_scenes:
                var extra_node := extra_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
                var extra_node3d := extra_node as Node3D
                if not extra_node3d:
                    extra_node.queue_free()
                    continue
                _drawing_board.add_child(extra_node3d, true)
                extra_node3d.global_transform = _cursor_piece_container.global_transform
                if not can_paint_here(Piece3D.find_descendant_pieces(extra_node3d), Piece3D.find_descendant_pieces(node3d)):
                    # Cannot paint extra node here
                    _drawing_board.remove_child(extra_node3d)
                    extra_node.queue_free()
                    continue
                var extra_change := AddRemoveChange.create_from(extra_node3d, AddRemoveChange.Action.ADD)
                _paint_changes.append(extra_change)

        return true
    if input_action == InputAction.INPUT_FILL:
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        var cursor_positions: Array[Vector3i]
        if click:
            _paint_changes = []
            _painted_positions = []
            # Always try to draw once under cursor on click
            cursor_positions = [_cursor_grid_position]
        else:
            # Get positions between position we previously painted at and new position (in case of fast mouse movement)
            cursor_positions = get_cells_entered(_paint_plane_position, _cursor_plane_position)
        _paint_plane_position = _cursor_plane_position
        # Nothing to draw
        if not _draw_scene:
            return true
        # Doesn't make sense to fill with a unique-marked scene
        if _draw_is_unique:
            return true
        for cursor_position in cursor_positions:
            _cursor.global_position = cursor_position
            if cursor_position in _painted_positions:
                # Don't paint same position twice
                continue
            for fill_position in get_fill_positions():
                _cursor.global_position = fill_position
                if not can_paint_at_preview_position():
                    continue
                var node := _draw_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
                var node3d := node as Node3D
                if not node3d:
                    node.queue_free()
                    return true
                # Add to custom groups
                for group in groups_to_add:
                    if node3d.is_in_group(group):
                        continue
                    node3d.add_to_group(group, true)
                _drawing_board.add_child(node3d, true)
                node3d.global_transform = _cursor_piece_container.global_transform
                if node3d is Piece3D and _draw_preview_root_node is Piece3D:
                    var piece := node3d as Piece3D
                    var preview_piece := _draw_preview_root_node as Piece3D
                    var preview_extra_properties := preview_piece.get_property_values()
                    for property_path in piece._extra_property_paths:
                        piece.set_value(property_path, preview_extra_properties.get(property_path, null))
                        piece.set_previous_value(property_path, preview_extra_properties.get(property_path, null))
                var change := AddRemoveChange.create_from(node3d, AddRemoveChange.Action.ADD)
                _paint_changes.append(change)
                for extra_scene in _draw_extra_scenes:
                    var extra_node := extra_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
                    var extra_node3d := extra_node as Node3D
                    if not extra_node3d:
                        extra_node.queue_free()
                        continue
                    _drawing_board.add_child(extra_node3d, true)
                    extra_node3d.global_transform = _cursor_piece_container.global_transform
                    if not can_paint_here(Piece3D.find_descendant_pieces(extra_node3d), Piece3D.find_descendant_pieces(node3d)):
                        # Cannot paint extra node here
                        _drawing_board.remove_child(extra_node3d)
                        extra_node.queue_free()
                        continue
                    var extra_change := AddRemoveChange.create_from(extra_node3d, AddRemoveChange.Action.ADD)
                    _paint_changes.append(extra_change)
        return true
    if input_action == InputAction.INPUT_ERASE:
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        var erase_positions: Array[Vector3i]
        if click:
            _paint_changes = []
            # Always try to draw once under cursor on click
            erase_positions = [_cursor_grid_position]
        else:
            # Get positions between position we previously painted at and new position (in case of fast mouse movement)
            erase_positions = get_cells_entered(_paint_plane_position, _cursor_plane_position)
        _paint_plane_position = _cursor_plane_position
        for erase_position in erase_positions:
            for piece_under_cursor: Piece3D in _board.get_pieces_at(erase_position).duplicate():
                var piece_root_node := _get_piece_root_in_board(piece_under_cursor, _board)
                if piece_root_node is Board3D:
                    # Don't erase whole boards
                    continue
                if piece_root_node is Node3D:
                    var piece_root_node3d := piece_root_node as Node3D
                    var change := AddRemoveChange.create_from(piece_root_node3d, AddRemoveChange.Action.REMOVE)
                    _paint_changes.append(change)
                    piece_root_node3d.get_parent().remove_child(piece_root_node3d)
        return true
    if input_action == InputAction.INPUT_PICK:
        update_cursor_state(camera, mouse_position)
        var found_palette_item := false
        var pick_node: Variant = _cursor_root_node.get_ref() if _cursor_root_node else null
        if pick_node is Node3D:
            var node3d: Node3D = pick_node
            _select_scene_in_palettes(node3d.scene_file_path)
            if pick_node is Piece3D and _draw_preview_root_node is Piece3D:
                var pick_piece := pick_node as Piece3D
                var preview_piece := _draw_preview_root_node as Piece3D
                var pick_extra_properties := pick_piece.get_property_values()
                for property_path in preview_piece._extra_property_paths:
                    preview_piece.set_value(property_path, pick_extra_properties.get(property_path, null))
                    preview_piece.set_previous_value(property_path, pick_extra_properties.get(property_path, null))
            if _pick_copy_rotation:
                _cursor_piece_container.global_rotation = node3d.global_rotation
            if _pick_copy_offset:
                draw_offset_spin_box.value = round(node3d.global_position[edit_axis])
            if _pick_copy_groups:
                groups_to_add.clear()
                for group in node3d.get_groups():
                    if group in groups_to_add or group in groups_on_draw_preview:
                        continue
                    groups_to_add.append(group)
                _sync_group_checkboxes()
                _update_filtered_groups(group_name_filter.text)
        if input_mouse_button == MOUSE_BUTTON_RIGHT:
            if found_palette_item:
                if mode_buttons_group.get_pressed_button() != paint_mode_button and mode_buttons_group.get_pressed_button() != fill_mode_button:
                    paint_mode_button.set_pressed(true)
                _on_tool_mode_changed()
            elif not pick_node:
                _select_scene_in_palettes("")
                erase_mode_button.set_pressed(true)
                _on_tool_mode_changed()
                if _pick_copy_groups:
                    for group_checkbox in group_checkboxes:
                        group_checkbox.button_pressed = false
                    _update_filtered_groups(group_name_filter.text)
        return true
    if input_action == InputAction.INPUT_SELECT:
        var box_selection_preview := _box_selection_preview_by_viewport[camera.get_viewport()]
        var editor_selection := EditorInterface.get_selection()
        if click:
            _selection_movement_threshold_passed = false
            _selection_original_mouse_position = mouse_position
            # Get a list of all selectable nodes
            _selection_root_nodes.clear()
            for piece in _board.get_pieces():
                var piece_root_node := _get_piece_root_in_board(piece, _board) as Node3D
                if not piece_root_node:
                    continue
                if piece_root_node in _selection_root_nodes:
                    # Already found
                    continue
                _selection_root_nodes[piece_root_node] = 1
            # Save initial selection
            _initial_selection = editor_selection.get_selected_nodes()
            # Calculate screen-space bounding boxes for selectable nodes
            _update_box_selection_bounding_boxes(camera, true)
            # Default to box select
            _selection_drag_mode = SelectionDragMode.SELECTION_DRAG_MODE_BOX_SELECT
            if _selection_mode == SelectionMode.SELECTION_MODE_REPLACE:
                update_cursor_state_raycast_piece(camera, mouse_position)
                var node_under_cursor: Node3D = null
                var cursor_node: Variant = _cursor_root_node.get_ref() if _cursor_root_node else null
                if cursor_node is Node3D:
                    node_under_cursor = cursor_node
                if node_under_cursor:
                    # Dragging from a piece, start translating selection on drag
                    _selection_drag_mode = SelectionDragMode.SELECTION_DRAG_MODE_TRANSLATE
                    _selection_translate_clicked_node = node_under_cursor
                    _selection_translate_previous_world_position = node_under_cursor.global_position
                    match edit_axis:
                        Vector3.AXIS_X: _selection_translate_plane_offset = _selection_translate_clicked_node.global_position.x
                        Vector3.AXIS_Y: _selection_translate_plane_offset = _selection_translate_clicked_node.global_position.y
                        Vector3.AXIS_Z: _selection_translate_plane_offset = _selection_translate_clicked_node.global_position.z
                    var translate_plane := _create_plane(edit_axis, _selection_translate_plane_offset)
                    var translate_plane_intersection: Variant = translate_plane.intersects_ray(camera.project_ray_origin(mouse_position), camera.project_ray_normal(mouse_position))
                    if translate_plane_intersection:
                        _selection_translate_previous_world_position = translate_plane_intersection
        # Start box-selecting when mouse has moved enough from starting position
        if not _selection_movement_threshold_passed:
            _selection_movement_threshold_passed = _selection_original_mouse_position.distance_to(mouse_position) > 8 * EditorInterface.get_editor_theme().get_constant("scale", "Editor")
            if _selection_movement_threshold_passed and _selection_drag_mode == SelectionDragMode.SELECTION_DRAG_MODE_TRANSLATE:
                _selection_translate_index += 1
                if not _selection_translate_clicked_node in editor_selection.get_selected_nodes():
                    # Dragging from an unselected piece, replace the selection with it and then drag
                    editor_selection.clear()
                    editor_selection.add_node(_selection_translate_clicked_node)
                # Save list of translateable nodes
                var editor_selected_nodes := editor_selection.get_selected_nodes()
                _selection_translate_nodes.clear()
                for node in editor_selected_nodes:
                    if node in _selection_root_nodes:
                        _selection_translate_nodes.append(node)
        if _selection_movement_threshold_passed:
            match _selection_drag_mode:
                SelectionDragMode.SELECTION_DRAG_MODE_BOX_SELECT:
                    # Draw box selection
                    box_selection_preview.rect = Rect2(_selection_original_mouse_position, mouse_position - _selection_original_mouse_position).abs()
                    # Box selection
                    _update_box_selection_bounding_boxes(camera)
                    _new_selection_set.clear()
                    # Reset to initial selection if we're not just replacing
                    if _selection_mode == SelectionMode.SELECTION_MODE_ADD or _selection_mode == SelectionMode.SELECTION_MODE_REMOVE:
                        for node in _initial_selection:
                            _new_selection_set[node] = 1
                    # Find nodes contained in the selection box and modify their selection state
                    for node: Node3D in _selection_root_node_bounding_boxes.keys():
                        var node_bounding_box := _selection_root_node_bounding_boxes[node]
                        if box_selection_preview.rect.encloses(node_bounding_box):
                            if _selection_mode == SelectionMode.SELECTION_MODE_REMOVE:
                                _new_selection_set.erase(node)
                            elif not node in _new_selection_set:
                                _new_selection_set[node] = 1
                    _update_selection_outlines(_new_selection_set.keys())
                SelectionDragMode.SELECTION_DRAG_MODE_TRANSLATE:
                    var translate_plane := _create_plane(edit_axis, _selection_translate_plane_offset)
                    var translate_plane_intersection: Variant = translate_plane.intersects_ray(camera.project_ray_origin(mouse_position), camera.project_ray_normal(mouse_position))
                    if translate_plane_intersection:
                        var mouse_world_position: Vector3 = translate_plane_intersection
                        var mouse_world_offset: Vector3 = round(mouse_world_position - _selection_translate_previous_world_position)
                        if mouse_world_offset:
                            _selection_translate_previous_world_position += mouse_world_offset
                            undo_redo.create_action("PuzzleKit Translate (%s)" % _selection_translate_index, UndoRedo.MERGE_ALL, get_node_owner(_board), true, true)
                            for node in _selection_translate_nodes:
                                var parent := node.get_parent_node_3d()
                                if parent:
                                    undo_redo.add_do_property(node, "position", node.get_parent_node_3d().to_local(node.global_position + mouse_world_offset))
                                else:
                                    undo_redo.add_do_property(node, "position", node.position + mouse_world_offset)
                                undo_redo.add_undo_property(node, "position", node.position)
                                var path_to_node := EditorInterface.get_edited_scene_root().get_path_to(node)
                                undo_redo.add_do_method(PuzzleKitSync3D, "reset_piece_state", path_to_node)
                                undo_redo.add_undo_method(PuzzleKitSync3D, "reset_piece_state", path_to_node)
                            undo_redo.commit_action(true)
        return true
    return false

func emulate_release_input() -> void:
    if input_action == InputAction.INPUT_NONE or input_mouse_button == MOUSE_BUTTON_NONE:
        return
    var release_event := InputEventMouseButton.new()
    release_event.button_index = input_mouse_button
    forward_spatial_input_event(null, release_event)

func _update_box_selection_bounding_boxes(camera: Camera3D, force: bool = false) -> void:
    if not force and camera.global_transform == _selection_bounding_boxes_cached_camera_global_transform and camera.size == _selection_bounding_boxes_cached_camera_size:
        return

    # Cache values to skip recalculating if camera hasn't changed
    _selection_bounding_boxes_cached_camera_global_transform = camera.global_transform
    _selection_bounding_boxes_cached_camera_size = camera.size

    _selection_root_node_bounding_boxes.clear()
    for node in _selection_root_nodes:
        var node_pieces: Array[Piece3D] = []
        Piece3D.find_descendant_pieces(node, node_pieces)
        var node_bounding_box := Rect2()
        var first_corner := true
        # Calculate root node bounding box from unprojecting its corners to screen space
        for piece in node_pieces:
            var piece_position: Vector3 = piece.grid_position
            for corner in CUBE_CORNERS:
                var corner_position := piece_position + corner
                var corner_screen_position := camera.unproject_position(corner_position)
                if first_corner:
                    node_bounding_box = Rect2(corner_screen_position, Vector2())
                    first_corner = false
                else:
                    node_bounding_box = node_bounding_box.expand(corner_screen_position)
        _selection_root_node_bounding_boxes[node] = node_bounding_box

func _get_piece_root_in_board(piece: Piece3D, board: Board3D) -> Node:
    if not board or not piece:
        return null
    
    if piece._board != board:
        var search_board := piece._board

        # Walk back through piece board's ancestry to find a direct child board of the one we're editing (or null if it's not a child)
        while search_board and search_board.parent_board != board:
            search_board = search_board.parent_board
        
        return search_board
    
    # Piece is from the specified board
    return _get_node_root_in_ancestor(piece, board)

static func _get_node_root_in_ancestor(node: Node, ancestor: Node) -> Node:
    if not node:
        return null

    if not node.owner:
        # Node is temporary
        return null
    
    if node.owner == ancestor.owner or node.owner == ancestor:
        # Found node owned by ancestor's scene
        return node
    
    # Search from node's owner
    return _get_node_root_in_ancestor(node.owner, ancestor)

static func _create_plane_aabb(axis: Vector3.Axis, plane_offset: float) -> AABB:
    match axis:
        Vector3.AXIS_X: return AABB(Vector3(plane_offset - 0.5, -500000, -500000), Vector3(1.0, 1000000, 1000000))
        Vector3.AXIS_Y: return AABB(Vector3(-500000, plane_offset - 0.5, -500000), Vector3(1000000, 1.0, 1000000))
        Vector3.AXIS_Z: return AABB(Vector3(-500000, -500000, plane_offset - 0.5), Vector3(1000000, 1000000, 1.0))

    return AABB()

static func _create_plane(axis: Vector3.Axis, plane_offset: float) -> Plane:
    match axis:
        Vector3.AXIS_X: return Plane(Vector3.RIGHT, plane_offset)
        Vector3.AXIS_Y: return Plane(Vector3.UP, plane_offset)
        Vector3.AXIS_Z: return Plane(Vector3.BACK, plane_offset)

    return Plane()

static func _get_grid_position_from_intersection(intersection_point: Vector3, axis: Vector3.Axis, plane_offset: float) -> Vector3:
    match axis:
        Vector3.AXIS_X: return Vector3(plane_offset, roundf(intersection_point.y), roundf(intersection_point.z))
        Vector3.AXIS_Y: return Vector3(roundf(intersection_point.x), plane_offset, roundf(intersection_point.z))
        Vector3.AXIS_Z: return Vector3(roundf(intersection_point.x), roundf(intersection_point.y), plane_offset)
    
    return Vector3()

static func _get_plane_position_from_intersection(intersection_point: Vector3, axis: Vector3.Axis, plane_offset: float) -> Vector3:
    match axis:
        Vector3.AXIS_X: return Vector3(plane_offset, intersection_point.y, intersection_point.z)
        Vector3.AXIS_Y: return Vector3(intersection_point.x, plane_offset, intersection_point.z)
        Vector3.AXIS_Z: return Vector3(intersection_point.x, intersection_point.y, plane_offset)
    
    return Vector3()

func update_cursor_state(camera: Camera3D, mouse_position: Vector2) -> void:
    _cursor_piece = null
    _cursor_root_node = null
    _additional_groups_label.visible = false

    if input_action == InputAction.INPUT_PICK or mode_buttons_group.get_pressed_button() == pick_mode_button:
        _cursor_piece_container.transform = Transform3D.IDENTITY
        _cursor_piece_outline.visible = true
        _cursor_tile_outline.visible = false
        _hide_all_grids()
        if input_action == InputAction.INPUT_PICK:
            _cursor_piece_outline.outline_material = valid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = valid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = valid_draw_fill_material
        else:
            _cursor_piece_outline.outline_material = invalid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = invalid_draw_fill_material
        # Using pick mode tool or right-clicking with select mode tool
        # if mode_buttons_group.get_pressed_button() == pick_mode_button or mode_buttons_group.get_pressed_button() == select_mode_button:
        if _pick_targetting == PickTargetting.PICK_TARGET_RAYCAST:
            update_cursor_state_raycast_piece(camera, mouse_position, true)
        # Right-click quick-pick
        # else:
        elif _pick_targetting == PickTargetting.PICK_TARGET_PLANE:
            update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
            var piece_under_cursor := get_piece_on_highest_paint_layer(_board.get_root_board().get_pieces_at(_cursor_grid_position))
            if piece_under_cursor:
                var piece_root_node := _get_piece_root_in_board(piece_under_cursor, piece_under_cursor._board)
                if piece_root_node is Board3D:
                    var piece_root_board3d := piece_root_node as Node3D
                    _cursor_piece_container.global_transform = piece_root_board3d.global_transform
                    _cursor_piece_outline.generate_from(piece_root_board3d)
                    _cursor_piece_outline.outline_material = invalid_draw_outline_material
                    _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
                    _cursor_piece_outline.fill_material = invalid_draw_fill_material
                elif piece_root_node is Node3D:
                    var piece_root_node3d := piece_root_node as Node3D
                    _cursor_piece = weakref(piece_under_cursor)
                    _cursor_root_node = weakref(piece_root_node3d)
                    _cursor_piece_container.global_transform = piece_root_node3d.global_transform
                    _cursor_piece_outline.generate_from(piece_root_node3d)
                    _cursor_piece_outline.outline_material = valid_draw_outline_material
                    _cursor_piece_outline.outline_xray_material = valid_draw_outline_xray_material
                    _cursor_piece_outline.fill_material = valid_draw_fill_material
            else:
                _cursor_piece_outline.visible = false
                _cursor_tile_outline.visible = true
                _cursor_tile_outline.outline_material = invalid_draw_outline_material
                _cursor_tile_outline.outline_xray_material = invalid_draw_outline_xray_material
                _cursor_tile_outline.fill_material = invalid_draw_fill_material
        return

    if mode_buttons_group.get_pressed_button() == paint_mode_button:
        _cursor_piece_container.position = Vector3.ZERO
        _cursor_piece_outline.visible = true
        _cursor_tile_outline.visible = false
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        if can_paint_at_preview_position():
            _cursor_piece_outline.outline_material = valid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = valid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = valid_draw_fill_material
        else:
            _cursor_piece_outline.outline_material = invalid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = invalid_draw_fill_material
        return

    if mode_buttons_group.get_pressed_button() == fill_mode_button:
        _cursor_piece_container.position = Vector3.ZERO
        _cursor_piece_outline.visible = true
        _cursor_tile_outline.visible = false
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        if can_paint_at_preview_position():
            _cursor_piece_outline.outline_material = valid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = valid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = valid_draw_fill_material
        else:
            _cursor_piece_outline.outline_material = invalid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = invalid_draw_fill_material
        return

    if mode_buttons_group.get_pressed_button() == erase_mode_button:
        _cursor_piece_outline.visible = false
        _cursor_tile_outline.visible = true
        _cursor_tile_outline.axis = edit_axis
        update_cursor_state_on_plane(camera, mouse_position, edit_axis, draw_offset)
        var piece_under_cursor := _board.get_piece_at(_cursor_grid_position)
        if piece_under_cursor:
            var piece_root_node := _get_piece_root_in_board(piece_under_cursor, _board)
            if piece_root_node is Board3D:
                var piece_root_board3d := piece_root_node as Node3D
                _cursor_piece_container.global_transform = piece_root_board3d.global_transform
                _cursor_piece_outline.generate_from(piece_root_board3d)
                _cursor_piece_outline.visible = true
                _cursor_tile_outline.visible = false
                _cursor_piece_outline.outline_material = invalid_draw_outline_material
                _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
                _cursor_piece_outline.fill_material = invalid_draw_fill_material
            elif piece_root_node is Node3D:
                var piece_root_node3d := piece_root_node as Node3D
                _cursor_piece = weakref(piece_under_cursor)
                _cursor_root_node = weakref(piece_root_node3d)
                _cursor_piece_container.global_transform = piece_root_node3d.global_transform
                _cursor_piece_outline.generate_from(piece_root_node3d)
                _cursor_piece_outline.visible = true
                _cursor_tile_outline.visible = false
                _cursor_piece_outline.outline_material = erase_draw_outline_material
                _cursor_piece_outline.outline_xray_material = erase_draw_outline_xray_material
                _cursor_piece_outline.fill_material = erase_draw_fill_material
        return

    if mode_buttons_group.get_pressed_button() == select_mode_button:
        _cursor_tile_outline.visible = false
        _hide_all_grids()
        if input_action == InputAction.INPUT_SELECT and _selection_movement_threshold_passed:
            _cursor_piece_outline.visible = false
        else:
            _cursor_piece_container.transform = Transform3D.IDENTITY
            _cursor_piece_outline.visible = true
            _cursor_piece_outline.outline_material = invalid_draw_outline_material
            _cursor_piece_outline.outline_xray_material = invalid_draw_outline_xray_material
            _cursor_piece_outline.fill_material = invalid_draw_fill_material
            update_cursor_state_raycast_piece(camera, mouse_position)
            if _cursor_piece and _cursor_piece.get_ref():
                var hover_piece := _cursor_piece.get_ref() as Piece3D
                if hover_piece._board == _board:
                    var additional_groups := get_additional_groups(hover_piece)
                    if not additional_groups.is_empty():
                        if _additional_groups_label.get_parent() != camera.get_viewport():
                            if _additional_groups_label.get_parent():
                                _additional_groups_label.get_parent().remove_child(_additional_groups_label)
                            camera.get_viewport().add_child(_additional_groups_label)
                        _additional_groups_label.visible = true
                        _additional_groups_label.text = "(%s)" % [", ".join(additional_groups)]
                        _additional_groups_label.add_theme_color_override("font_outline_color", get_color_for_hash(get_hash_for_groups(additional_groups)))
                        _additional_groups_label.position = mouse_position
        return

func update_cursor_state_on_plane(camera: Camera3D, mouse_position: Vector2, axis: Vector3.Axis, offset: int) -> void:
    var plane_a := _create_plane(axis, offset - 0.5)
    var plane_b := _create_plane(axis, offset + 0.5)

    var mouse_origin := camera.project_ray_origin(mouse_position)
    var mouse_normal := camera.project_ray_normal(mouse_position)

    var intersection_a: Variant = plane_a.intersects_ray(mouse_origin, mouse_normal)
    var intersection_b: Variant = plane_b.intersects_ray(mouse_origin, mouse_normal)
    var intersection_point := Vector3()

    match axis:
        Vector3.AXIS_X: _cursor_grid_direction = Vector3(1, 0, 0)
        Vector3.AXIS_Y: _cursor_grid_direction = Vector3(0, 1, 0)
        Vector3.AXIS_Z: _cursor_grid_direction = Vector3(0, 0, 1)

    if not intersection_a and not intersection_b:
        # Ray didn't intersect
        _cursor.visible = false
        return
    elif intersection_a and intersection_b:
        var ia: Vector3 = intersection_a
        var ib: Vector3 = intersection_b
        if mouse_origin.distance_squared_to(ib) > mouse_origin.distance_squared_to(ia):
            intersection_point = ib
            _cursor_grid_direction *= -1
            _cursor_tile_outline.flipped = true
        else:
            intersection_point = ia
            _cursor_tile_outline.flipped = false
    elif intersection_a:
        intersection_point = intersection_a
        _cursor_tile_outline.flipped = false
    elif intersection_b:
        intersection_point = intersection_b
        _cursor_grid_direction *= -1
        _cursor_tile_outline.flipped = true
    
    var grid_position := _get_grid_position_from_intersection(intersection_point, axis, offset)

    _cursor.visible = true
    _cursor.global_position = grid_position
    _cursor_tile_outline.position = _cursor_grid_direction * 0.0001
    _cursor_grid_position = grid_position
    _cursor_plane_position = _get_plane_position_from_intersection(intersection_point, axis, offset)

    for i in range(3):
        if i == axis:
            _grid_instances[i].visible = true
            _grid_instances[i].global_position = grid_position - _cursor_grid_direction * 0.5
        else:
            _grid_instances[i].visible = false

func update_cursor_state_raycast_face(camera: Camera3D, mouse_position: Vector2, offset: int) -> void:
    pass
    
func update_cursor_state_raycast_piece(camera: Camera3D, mouse_position: Vector2, from_any_board: bool = false) -> void:
    var mouse_origin := camera.project_ray_origin(mouse_position)
    var mouse_normal := camera.project_ray_normal(mouse_position)

    var board := _board.get_root_board() if from_any_board else _board

    if not board:
        _cursor.visible = false
        return

    var piece := get_piece_on_highest_paint_layer(board.raycast_pieces(mouse_origin, mouse_normal))

    if not piece:
        # Ray didn't intersect
        _cursor.visible = false
        return
    
    var piece_root_node := _get_piece_root_in_board(piece, piece._board if from_any_board else _board)

    if not piece_root_node or not piece_root_node is Node3D:
        _cursor.visible = false
        return
    
    var piece_root_node3d := piece_root_node as Node3D
    _cursor.visible = true
    _cursor.global_position = piece_root_node3d.global_position
    _cursor_piece_container.global_transform = piece_root_node3d.global_transform
    _cursor_piece_outline.generate_from(piece_root_node3d)
    _cursor_piece = weakref(piece)
    _cursor_root_node = weakref(piece_root_node3d)

func can_paint_at_preview_position() -> bool:
    if not _draw_preview or _draw_preview_pieces.size() == 0:
        return false
    
    return can_paint_here(_draw_preview_pieces)

func can_paint_here(pieces: Array[Piece3D], pieces_to_ignore_overlap: Array[Piece3D] = []) -> bool:
    for piece in pieces:
        if piece.editor_paint_allow_overlap:
            continue
        for drawn_piece_overlapping in _drawing_board.get_pieces_at(piece.grid_position):
            if drawn_piece_overlapping in pieces or drawn_piece_overlapping in pieces_to_ignore_overlap:
                continue
            if piece.editor_paint_layer and drawn_piece_overlapping.editor_paint_layer and piece.editor_paint_layer & drawn_piece_overlapping.editor_paint_layer == 0:
                # Piece doesn't collide with our paint layer
                continue
            # Already painted here this time
            return false
        for piece_overlapping in _board.get_pieces_at(piece.grid_position):
            if piece.editor_paint_layer and piece_overlapping.editor_paint_layer and piece.editor_paint_layer & piece_overlapping.editor_paint_layer == 0:
                # Piece doesn't collide with our paint layer
                continue
            return false
    return true

func erase_pieces_overlapping_preview() -> bool:
    if not _draw_preview or _draw_preview_pieces.size() == 0:
        return false
    
    var should_paint := true
    var nodes_to_erase: Array[Node3D] = []
    for piece in _draw_preview_pieces:
        for drawn_piece_overlapping in _drawing_board.get_pieces_at(piece.grid_position):
            if piece.editor_paint_layer and drawn_piece_overlapping.editor_paint_layer and piece.editor_paint_layer & drawn_piece_overlapping.editor_paint_layer == 0:
                # Piece doesn't collide with our paint layer
                continue
            # Already painted here this time
            return false

        for piece_overlapping in _board.get_pieces_at(piece.grid_position):
            if piece_overlapping._board != _board:
                # There's a piece we can't erase (from a nested board)
                if piece.editor_paint_allow_overlap:
                    continue
                else:
                    return false
            if piece.editor_paint_layer and piece_overlapping.editor_paint_layer and piece.editor_paint_layer & piece_overlapping.editor_paint_layer == 0:
                # Piece doesn't collide with our paint layer
                continue
            var piece_root_node := _get_piece_root_in_board(piece_overlapping, _board)
            if not piece_root_node:
                continue
            if piece_root_node is Board3D:
                # Don't erase whole boards
                if piece.editor_paint_allow_overlap:
                    continue
                else:
                    return false
            if not piece_root_node is Node3D:
                # Don't know how to erase this
                if piece.editor_paint_allow_overlap:
                    continue
                else:
                    return false
            if not piece_root_node.scene_file_path.is_empty() and piece_root_node.scene_file_path == _draw_scene.resource_path and does_node_match_draw_preview_groups(piece_root_node):
                # Don't overwrite piece with same piece
                should_paint = false
                continue
            var piece_root_node3d: Node3D = piece_root_node
            if nodes_to_erase.has(piece_root_node3d):
                continue
            nodes_to_erase.append(piece_root_node3d)

    # Erase any pieces that overlap extra pieces if we can
    for piece in _draw_preview_extra_pieces:
        for piece_overlapping in _board.get_pieces_at(piece.grid_position):
            if piece_overlapping._board != _board:
                continue
            if piece.editor_paint_layer and piece_overlapping.editor_paint_layer and piece.editor_paint_layer & piece_overlapping.editor_paint_layer == 0:
                # Piece doesn't collide with our paint layer
                continue
            var piece_root_node := _get_piece_root_in_board(piece_overlapping, _board)
            if piece_root_node is Board3D:
                # Don't erase whole boards
                continue
            if not piece_root_node is Node3D:
                # Don't know how to erase this
                continue
            var piece_root_node3d: Node3D = piece_root_node
            if nodes_to_erase.has(piece_root_node3d):
                continue
            nodes_to_erase.append(piece_root_node3d)

    for node in nodes_to_erase:
        var change := AddRemoveChange.create_from(node, AddRemoveChange.Action.REMOVE)
        _paint_changes.append(change)
        node.get_parent().remove_child(node)

    return should_paint

func does_node_match_draw_preview_groups(node: Node) -> bool:
    var draw_preview_groups := _draw_preview.get_groups()
    var node_groups := node.get_groups()
    
    if draw_preview_groups.size() != node_groups.size():
        return false

    for group in draw_preview_groups:
        if not group in node_groups:
            return false
    
    return true

func get_piece_on_highest_paint_layer(pieces: Array[Piece3D]) -> Piece3D:
    if pieces.is_empty():
        return null
    pieces.sort_custom(func(a: Piece3D, b: Piece3D) -> bool:
        return most_significant_bit(a.editor_paint_layer) > most_significant_bit(b.editor_paint_layer)
    )
    return pieces[0]

func most_significant_bit(integer: int) -> int:
    for i in range(64):
        if integer == 0:
            return i
        integer = integer >> 1
    return 64

func get_fill_positions() -> Array[Vector3i]:
    if not can_paint_at_preview_position():
        return []
    var fill_positions: Array[Vector3i] = []
    var positions_to_check: Array[Vector3i] = [_cursor_grid_position]
    var checked_positions: Dictionary[Vector3i, bool] = {}
    while not positions_to_check.is_empty():
        var p: Vector3i = positions_to_check.pop_back()
        if not _board.is_empty(p):
            checked_positions[p] = true
            continue
        checked_positions[p] = false
        fill_positions.append(p)
        if p.x < _board._aabb.position.x or p.y < _board._aabb.position.y or p.z < _board._aabb.position.z or p.x > _board._aabb.end.x or p.y > _board._aabb.end.y or p.z > _board._aabb.end.z:
            # Found an empty edge of the board
            return []
        if edit_axis != Vector3.AXIS_X:
            var w := p + Vector3i.LEFT
            if not w in checked_positions:
                positions_to_check.append(w)
            var e := p + Vector3i.RIGHT
            if not e in checked_positions:
                positions_to_check.append(e)
        if edit_axis != Vector3.AXIS_Y:
            var d := p + Vector3i.DOWN
            if not d in checked_positions:
                positions_to_check.append(d)
            var u := p + Vector3i.UP
            if not u in checked_positions:
                positions_to_check.append(u)
        if edit_axis != Vector3.AXIS_Z:
            var n := p + Vector3i.FORWARD
            if not n in checked_positions:
                positions_to_check.append(n)
            var s := p + Vector3i.BACK
            if not s in checked_positions:
                positions_to_check.append(s)
    return fill_positions

func clear_draw_preview() -> void:
    if not _draw_preview:
        return
    
    _draw_preview.queue_free()
    _draw_preview = null
    _draw_preview_root_node = null
    _draw_preview_pieces.clear()
    _draw_preview_extra_pieces.clear()

func setup_draw_preview(scene: PackedScene) -> void:
    clear_draw_preview()

    if not scene:
        return
    
    var node := scene.instantiate()
    if not node is Node3D:
        node.queue_free()
        return
    
    _draw_preview = Node3D.new()
    _cursor_piece_container.add_child(_draw_preview)

    _draw_preview_root_node = node as Node3D
    _draw_preview.add_child(_draw_preview_root_node)
    _draw_preview_root_node.transform = Transform3D.IDENTITY
    groups_on_draw_preview.clear()
    for group in _draw_preview_root_node.get_groups():
        groups_on_draw_preview.append(group)
    # Add to custom groups
    for group in groups_to_add:
        if _draw_preview_root_node.is_in_group(group):
            continue
        _draw_preview_root_node.add_to_group(group, true)
    _sync_group_checkboxes()
    _draw_preview.transform = Transform3D.IDENTITY
    _draw_preview_pieces = Piece3D.find_descendant_pieces(_draw_preview_root_node)

    _draw_is_unique = false
    for preview_piece in _draw_preview_pieces:
        if preview_piece.editor_paint_unique:
            _draw_is_unique = true
            break

    _draw_extra_scenes.clear()
    for piece in _draw_preview_pieces:
        if piece.editor_paint_extra_scene_path.is_empty():
            continue
        var extra_scene := load(piece.editor_paint_extra_scene_path)
        if not extra_scene:
            continue
        if extra_scene in _draw_extra_scenes:
            continue
        _draw_extra_scenes.append(extra_scene)
    
    for extra_scene in _draw_extra_scenes:
        var extra_node := extra_scene.instantiate()
        if not extra_node is Node3D:
            extra_node.queue_free()
            continue
        var extra_node3d := extra_node as Node3D
        _draw_preview.add_child(extra_node3d)
        extra_node3d.transform = Transform3D.IDENTITY
        Piece3D.find_descendant_pieces(extra_node3d, _draw_preview_extra_pieces)

    _cursor_piece_outline.generate_from(_draw_preview)

    var editor_selection := EditorInterface.get_selection()
    editor_selection.clear()
    editor_selection.add_node(_draw_preview_root_node)

func auto_setup_draw_preview() -> void:
    if _draw_scene and (mode_buttons_group.get_pressed_button() == paint_mode_button or mode_buttons_group.get_pressed_button() == fill_mode_button):
        setup_draw_preview(_draw_scene)
    else:
        clear_draw_preview()
#endregion

#region Grouping
func _auto_enable_group_buttons() -> void:
    group_button.disabled = not _can_group_selection()
    ungroup_button.disabled = not _can_ungroup_selection()

func _can_group_selection() -> bool:
    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()

    if editor_selected_nodes.size() < 2:
        # Not enough selected to group
        return false
    
    var common_node_parent: Node = null
    for node in editor_selected_nodes:
        if not common_node_parent:
            common_node_parent = node.get_parent()
        
        if node.get_parent() != common_node_parent:
            # Selected nodes must share their parent
            return false

    return true

func _can_ungroup_selection() -> bool:
    return _can_ungroup_selected_boards() or _can_ungroup_selected_nodes_from_edited_nested_board()

func _can_ungroup_selected_boards() -> bool:
    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()

    if editor_selected_nodes.is_empty():
        # No selection to ungroup
        return false

    for node in editor_selected_nodes:
        if not node is Board3D:
            # Non-board selected
            return false
        
        if not node.scene_file_path.is_empty():
            # Selected board has its own scene
            return false
        
        var selected_board := node as Board3D

        if not selected_board.parent_board:
            # Selected board has no parent board
            return false

    return true

func _can_ungroup_selected_nodes_from_edited_nested_board() -> bool:
    if not _board:
        return false

    if not _board.parent_board:
        return false

    if _board.scene_file_path:
        # Currently-edited board is an instance of a scene
        return false

    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()

    if editor_selected_nodes.is_empty():
        # No selection to ungroup
        return false

    for node in editor_selected_nodes:
        if node is Board3D:
            # Board selected
            return false
        
        if not _board.is_ancestor_of(node):
            # Selected node is not a descendant of edited board
            return false

    return true

func _group_selection() -> void:
    if not _can_group_selection():
        return

    # Setup undo history
    undo_redo.create_action("PuzzleKit Group", UndoRedo.MERGE_DISABLE, get_node_owner(_board), false, true)

    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()
    editor_selected_nodes.sort_custom(func(a: Node, b: Node) -> bool: return a.get_index() < b.get_index())

    var group_board: Board3D = null
    # If exactly one board in selection, save it and add other nodes to it
    for node in editor_selected_nodes:
        if not node is Board3D:
            continue
        if group_board:
            # Found more than one board, need to create a new one to group up instead
            group_board = null
            break
        group_board = node
    
    if group_board:
        # Remove existing board from editor_selected_nodes so we don't try to add it to itself
        editor_selected_nodes.erase(group_board)

    var first_node := editor_selected_nodes[0]
    var parent_node := first_node.get_parent()
    var create_new_board := not group_board

    if create_new_board:
        group_board = Board3D.new()
        group_board.name = _generate_serial_child_name(parent_node, group_board, &"Board3D")
        # Add created board to the selected nodes' parent
        undo_redo.add_do_method(parent_node, "add_child", group_board)
        undo_redo.add_do_method(parent_node, "move_child", group_board, first_node.get_index())
        undo_redo.add_do_property(group_board, "owner", get_node_owner(parent_node))
        undo_redo.add_do_method(PuzzleKitSync3D, "create_board_3d", EditorInterface.get_edited_scene_root().get_path_to(parent_node), group_board.name, group_board.get_index())

    var path_to_parent_node := EditorInterface.get_edited_scene_root().get_path_to(parent_node)
    var path_to_group_board := NodePath(path_to_parent_node.get_concatenated_names().path_join(group_board.name))
    var transform_mult := group_board.global_transform.affine_inverse() if group_board.is_inside_tree() else Transform3D.IDENTITY
    
    for node in editor_selected_nodes:
        # Move the selected nodes into the board
        undo_redo.add_do_method(PuzzleKitSync3D, "reparent_node", node, path_to_group_board, node.name)
        undo_redo.add_do_method(parent_node, "remove_child", node)
        undo_redo.add_do_method(group_board, "add_child", node, true)
        _add_do_set_owner_node_and_children(node)
        undo_redo.add_undo_method(PuzzleKitSync3D, "reparent_node", node, path_to_parent_node, node.name)
        undo_redo.add_undo_method(group_board, "remove_child", node)
        undo_redo.add_undo_method(parent_node, "add_child", node)
        undo_redo.add_undo_method(parent_node, "move_child", node, node.get_index() + 1)
        undo_redo.add_undo_property(node, "name", node.name)
        _add_undo_set_owner_node_and_children(node)
        if node is Node3D:
            var node3d := node as Node3D
            var node_next_transform := transform_mult * node3d.global_transform
            undo_redo.add_do_property(node3d, "transform", node_next_transform)
            undo_redo.add_do_method(PuzzleKitSync3D, "property_changed", node3d, &"transform", node_next_transform)
            undo_redo.add_undo_property(node3d, "transform", node3d.transform)
            undo_redo.add_undo_method(PuzzleKitSync3D, "property_changed", node3d, &"transform", node3d.transform)

    if create_new_board:
        # When undoing, remove the created board
        undo_redo.add_undo_method(PuzzleKitSync3D, "remove_node", group_board)
        undo_redo.add_undo_method(parent_node, "remove_child", group_board)
        undo_redo.add_do_reference(group_board)
    else:
        undo_redo.add_do_method(self, "_redraw_child_board_outline_for", group_board)
        undo_redo.add_do_method(self, "_redraw_selection_outline_for", group_board)
        undo_redo.add_undo_method(self, "_redraw_child_board_outline_for", group_board)
        undo_redo.add_undo_method(self, "_redraw_selection_outline_for", group_board)

    # Commit undo history (and call the do methods)
    undo_redo.commit_action(true)

    if create_new_board:
        _update_child_board_outlines()
    elif group_board in _child_board_outlines:
        var group_board_outline := _child_board_outlines[group_board]
        group_board_outline.generate_from(group_board, true)

func _add_do_set_owner_node_and_children(node: Node) -> void:
    undo_redo.add_do_property(node, "owner", get_node_owner(node))
    for i in range(node.get_child_count()):
        _add_do_set_owner_node_and_children(node.get_child(i))

func _add_undo_set_owner_node_and_children(node: Node) -> void:
    undo_redo.add_undo_property(node, "owner", get_node_owner(node))
    for i in range(node.get_child_count()):
        _add_undo_set_owner_node_and_children(node.get_child(i))

func _ungroup_selection() -> void:
    if _can_ungroup_selected_boards():
        _ungroup_selected_boards()
        return
    
    if _can_ungroup_selected_nodes_from_edited_nested_board():
        _ungroup_selected_nodes_from_edited_nested_board()
        return

func _ungroup_selected_boards() -> void:
    # Setup undo history
    undo_redo.create_action("PuzzleKit Ungroup", UndoRedo.MERGE_DISABLE, get_node_owner(_board), false, true)

    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()

    for node in editor_selected_nodes:
        if not node is Board3D:
            # Non-board selected
            continue
        
        if not node.scene_file_path.is_empty():
            # Selected board has its own scene
            continue
        
        var selected_board := node as Board3D

        if not selected_board.parent_board:
            # Selected board has no parent board
            continue
        
        var selected_board_node_children := selected_board.get_children()
        var selected_board_node_parent := selected_board.get_parent()
        var parent_board := selected_board.parent_board
        var previous_sibling: Node = selected_board

        # When undoing, need to add board back to scene first
        undo_redo.add_undo_method(selected_board_node_parent, "add_child", selected_board)
        undo_redo.add_undo_method(selected_board_node_parent, "move_child", selected_board, selected_board.get_index())
        undo_redo.add_undo_property(selected_board, "owner", get_node_owner(selected_board))
        undo_redo.add_undo_method(PuzzleKitSync3D, "restore_node", selected_board.get_instance_id(), EditorInterface.get_edited_scene_root().get_path_to(selected_board_node_parent))

        var path_to_selected_board := EditorInterface.get_edited_scene_root().get_path_to(selected_board)
        var path_to_selected_board_node_parent := EditorInterface.get_edited_scene_root().get_path_to(selected_board_node_parent)

        var selected_board_node_3d_parent := selected_board.get_parent_node_3d()
        var transform_mult := selected_board_node_3d_parent.global_transform.affine_inverse() if selected_board_node_3d_parent else Transform3D.IDENTITY

        for child in selected_board_node_children:
            # Move the selected board's children into the parent board
            undo_redo.add_do_method(PuzzleKitSync3D, "reparent_node", child, path_to_selected_board_node_parent, child.name)
            undo_redo.add_do_method(selected_board, "remove_child", child)
            undo_redo.add_do_method(previous_sibling, "add_sibling", child)
            undo_redo.add_do_property(child, "owner", get_node_owner(child))
            undo_redo.add_undo_method(PuzzleKitSync3D, "reparent_node", child, path_to_selected_board, child.name)
            undo_redo.add_undo_method(parent_board, "remove_child", child)
            undo_redo.add_undo_method(selected_board, "add_child", child)
            undo_redo.add_undo_property(child, "name", child.name)
            undo_redo.add_undo_property(child, "owner", get_node_owner(child))
            if child is Node3D:
                var child_node3d := child as Node3D
                var child_next_transform := transform_mult * child_node3d.global_transform
                undo_redo.add_do_property(child_node3d, "transform", child_next_transform)
                undo_redo.add_do_method(PuzzleKitSync3D, "property_changed", child_node3d, &"transform", child_next_transform)
                undo_redo.add_undo_property(child_node3d, "transform", child_node3d.transform)
                undo_redo.add_undo_method(PuzzleKitSync3D, "property_changed", child_node3d, &"transform", child_node3d.transform)
            previous_sibling = child

        # Remove the selected board from its parent
        undo_redo.add_do_method(PuzzleKitSync3D, "remove_and_keep_node", path_to_selected_board, selected_board.get_instance_id())
        undo_redo.add_do_method(selected_board_node_parent, "remove_child", selected_board)
        undo_redo.add_undo_reference(selected_board)

    # Commit undo history (and call the do methods)
    undo_redo.commit_action(true)
    _update_child_board_outlines()

func _ungroup_selected_nodes_from_edited_nested_board() -> void:
    # Setup undo history
    undo_redo.create_action("PuzzleKit Ungroup", UndoRedo.MERGE_DISABLE, get_node_owner(_board), false, true)

    var editor_selection := EditorInterface.get_selection()
    var editor_selected_nodes := editor_selection.get_selected_nodes()

    var parent_board := _board.parent_board
    var previous_sibling: Node = _board

    var path_to_board := EditorInterface.get_edited_scene_root().get_path_to(_board)
    var path_to_parent_board := EditorInterface.get_edited_scene_root().get_path_to(parent_board)

    var transform_mult := parent_board.global_transform.affine_inverse()

    for node in editor_selected_nodes:
        # Move the selected board's children into the parent board
        undo_redo.add_do_method(PuzzleKitSync3D, "reparent_node", node, path_to_parent_board, node.name)
        undo_redo.add_do_method(_board, "remove_child", node)
        undo_redo.add_do_method(previous_sibling, "add_sibling", node)
        undo_redo.add_do_property(node, "owner", get_node_owner(node))
        undo_redo.add_undo_method(PuzzleKitSync3D, "reparent_node", node, path_to_board, node.name)
        undo_redo.add_undo_method(parent_board, "remove_child", node)
        undo_redo.add_undo_method(_board, "add_child", node)
        undo_redo.add_undo_property(node, "name", node.name)
        undo_redo.add_undo_property(node, "owner", get_node_owner(node))
        if node is Node3D:
            var node3d := node as Node3D
            var node_next_transform := transform_mult * node3d.global_transform
            undo_redo.add_do_property(node3d, "transform", node_next_transform)
            undo_redo.add_do_method(PuzzleKitSync3D, "property_changed", node3d, &"transform", node_next_transform)
            undo_redo.add_undo_property(node3d, "transform", node3d.transform)
            undo_redo.add_undo_method(PuzzleKitSync3D, "property_changed", node3d, &"transform", node3d.transform)
        previous_sibling = node

    undo_redo.add_do_method(self, "_redraw_child_board_outline_for", _board)
    undo_redo.add_undo_method(self, "_redraw_child_board_outline_for", _board)

    # Commit undo history (and call the do methods)
    undo_redo.commit_action(true)

func _generate_serial_child_name(parent: Node, child: Node, suggested_name: StringName = child.name) -> StringName:
    # Translated from node.cpp's _generate_serial_child_name
    var name_string := suggested_name

    if name_string.is_empty():
        name_string = child.get_class()
    
    if not parent.has_node(NodePath(name_string)) or parent.get_node(NodePath(name_string)) == child:
        return name_string
    
    var nums := ""
    for i in range(name_string.length() - 1, -1, -1):
        var end := name_string.substr(i)
        if end.is_valid_int():
            nums = end
        else:
            break
    
    var nnsep := _get_name_num_separator()
    var name_last_index := name_string.length() - nnsep.length() - nums.length()

    if not nums.is_empty() and name_string.substr(name_last_index, nnsep.length()) == nnsep:
        name_string = name_string.substr(0, name_last_index + nnsep.length())
    else:
        name_string += nnsep
        nums = "1"

    var nums_int := nums.to_int()

    for i in range(parent.get_child_count()):
        nums_int += 1

        var attempt := name_string + str(nums_int)
        
        if not parent.has_node(NodePath(attempt)) or parent.get_node(NodePath(attempt)) == child:
            name_string = attempt
            break
    
    return name_string

func _get_name_num_separator() -> String:
    match ProjectSettings.get_setting_with_override("editor/naming/node_name_num_separator"):
        1: return " "
        2: return "_"
        3: return "-"
    return ""
#endregion

static func get_node_owner(node: Node) -> Node:
    if node == EditorInterface.get_edited_scene_root():
        return node
    return node.owner

static func get_cells_entered(from: Vector3, to: Vector3) -> Array[Vector3i]:
    var points: Array[Vector3i] = []

    var direction := (to - from).normalized()
    var start: Vector3i = from.round()
    var end: Vector3i = to.round()
    var offset := end - start
    var p := start
    var dt := Vector3(1.0 / absf(direction.x), 1.0 / absf(direction.y), 1.0 / absf(direction.z))
    var step := Vector3i()
    var next_edge := Vector3()

    for i in range(3):
        if direction[i] == 0:
            step[i] = 0
            next_edge[i] = dt[i]
        elif direction[i] > 0:
            step[i] = 1
            next_edge[i] = (p[i] + 0.5 - from[i]) * dt[i]
        else:
            step[i] = -1
            next_edge[i] = (from[i] + 0.5 - p[i]) * dt[i]

    for i in range(absi(offset.x) + absi(offset.y) + absi(offset.z)):
        # Find the closest edge and move towards it
        if next_edge.x < next_edge.y and next_edge.x < next_edge.z:
            p.x += step.x
            next_edge.x += dt.x
        elif next_edge.y < next_edge.x and next_edge.y < next_edge.z:
            p.y += step.y
            next_edge.y += dt.y
        else:
            p.z += step.z
            next_edge.z += dt.z

        points.append(p)
    return points

static func create_tool_material(color: Color) -> BaseMaterial3D:
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.vertex_color_use_as_albedo = true
    m.disable_fog = true
    m.albedo_color = color
    return m

static func create_xray_tool_material(color: Color) -> BaseMaterial3D:
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.vertex_color_use_as_albedo = true
    m.disable_fog = true
    m.set_flag(BaseMaterial3D.FLAG_DISABLE_DEPTH_TEST, true)
    m.albedo_color = color * Color(Color.WHITE, 0.15)
    return m

#region Extensions
static var extension_buttons: Array[Button] = []
static var extension_piece_actions: Array[ExtensionPieceAction] = []

@export var extension_buttons_container: HBoxContainer

static func add_editor_button(callback: Callable) -> Button:
    var button := Button.new()
    button.theme_type_variation = "FlatButton"
    button.pressed.connect(func() -> void: callback.call(get_callback_context()))
    extension_buttons.append(button)
    if _instance:
        _instance.extension_buttons_container.add_child(button)
        _instance.extension_buttons_container.visible = true
        button.disabled = not _instance._board
    return button

static func remove_editor_button(button: Button) -> void:
    if button in extension_buttons:
        button.queue_free()
        extension_buttons.erase(button)
        if _instance:
            _instance.extension_buttons_container.visible = not extension_buttons.is_empty()

static func add_editor_piece_action(callback: Callable, action_name: StringName, group_filter: GroupFilter = null) -> void:
    var editor_piece_action := ExtensionPieceAction.new()
    editor_piece_action.callback = callback 
    editor_piece_action.action_name = action_name
    editor_piece_action.group_filter = group_filter
    extension_piece_actions.append(editor_piece_action)

static func remove_editor_piece_action(callback: Callable) -> void:
    for editor_piece_action in extension_piece_actions:
        if editor_piece_action.callback == callback:
            extension_piece_actions.erase(editor_piece_action)
            break

static func get_callback_context() -> CallbackContext:
    var context := CallbackContext.new()

    if not _instance:
        return context

    context.board = _instance._board
    context.selected_boards = []
    context.selected_pieces = []
    var editor_selection := EditorInterface.get_selection()
    for node in editor_selection.get_selected_nodes():
        if node is Board3D:
            context.selected_boards.append(node as Board3D)
        elif node is Piece3D:
            context.selected_pieces.append(node as Piece3D)

    return context

class ExtensionPieceAction extends RefCounted:
    var callback: Callable
    var action_name: StringName
    var group_filter: GroupFilter

class CallbackContext extends RefCounted:
    var board: Board3D
    var piece: Piece3D
    var selected_boards: Array[Board3D]
    var selected_pieces: Array[Piece3D]

    func get_selected_piece_positions() -> Array[Vector3i]:
        var positions: Array[Vector3i] = []
        for selected_piece in selected_pieces:
            positions.append(selected_piece.grid_position)
        return positions
#endregion

class AddRemoveChange:
    enum Action {
        INVALID,
        ADD,
        REMOVE,
    }

    var action: Action
    var node: Node3D
    var node_path: NodePath
    var owner: Node
    var parent: Node
    var parent_node_path: NodePath
    var index: int
    var global_transform: Transform3D

    static func create_from(n: Node3D, a: Action) -> AddRemoveChange:
        var change := AddRemoveChange.new()
        change.action = a
        change.node = n
        change.node_path = EditorInterface.get_edited_scene_root().get_path_to(n)
        change.owner = n.owner
        change.parent = n.get_parent()
        change.parent_node_path = EditorInterface.get_edited_scene_root().get_path_to(change.parent)
        change.index = n.get_index(false)
        change.global_transform = n.global_transform
        return change

    func register_with_undo_redo(undo_redo: EditorUndoRedoManager) -> void:
        match action:
            Action.ADD:
                undo_redo.add_do_method(self, "do_add")
                undo_redo.add_do_method(PuzzleKitSync3D, "instantiate_node_3d", node)
                undo_redo.add_undo_method(self, "do_remove")
                undo_redo.add_undo_method(PuzzleKitSync3D, "remove_node", node)
                undo_redo.add_do_reference(node)
                PuzzleKitSync3D.instantiate_node_3d(node)
                var packed_scene := load(node.scene_file_path) as PackedScene
                var scene_state := packed_scene.get_state()
                var scene_node_groups := scene_state.get_node_groups(0)
                for group in node.get_groups():
                    if group in scene_node_groups:
                        continue
                    PuzzleKitSync3D.add_to_group(node, group)
                    undo_redo.add_do_method(PuzzleKitSync3D, "add_to_group", node, group)
            Action.REMOVE:
                undo_redo.add_do_method(self, "do_remove")
                undo_redo.add_do_method(PuzzleKitSync3D, "remove_and_keep_node", node_path, node.get_instance_id())
                undo_redo.add_undo_method(self, "do_add")
                undo_redo.add_undo_method(PuzzleKitSync3D, "restore_node", node.get_instance_id(), parent_node_path)
                undo_redo.add_undo_reference(node)
                PuzzleKitSync3D.remove_and_keep_node(node_path, node.get_instance_id())

    func do_add() -> void:
        parent.add_child(node, true)
        parent.move_child(node, index)
        node.owner = owner
        node.global_transform = global_transform

    func do_remove() -> void:
        parent.remove_child(node)
