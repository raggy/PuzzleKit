class_name PieceHistory3D
extends Node

var piece: Piece3D: set = _set_piece

var _has_entered_tree: bool = false

var _checkpoint_active: bool
var _checkpoint_parent_piece: Piece3D
var _checkpoint_transform: Transform3D
var _checkpoint_properties: Dictionary[NodePath, Variant] = {}: set = _set_checkpoint_properties

var _checkpoint_active_has_changed: bool = false
var _checkpoint_parent_piece_has_changed: bool = false
var _checkpoint_transform_has_changed: bool = false
var _changed_checkpoint_properties: Dictionary[NodePath, bool] = {}

func _enter_tree() -> void:
    piece = get_parent() as Piece3D

    if piece and not _has_entered_tree:
        _has_entered_tree = true
        _checkpoint_active = piece._original_active
        _checkpoint_parent_piece = piece._original_parent_piece
        _checkpoint_transform = piece._original_transform
        _checkpoint_properties = piece.get_property_values()

func _exit_tree() -> void:
    piece = null

## Get checkpoint value for a tracked property registered with `Piece3D.register_property`
func get_checkpoint_value(property_path: NodePath) -> Variant:
    return _checkpoint_properties.get(property_path)

## Set checkpoint value for a tracked property registered with `Piece3D.register_property`
func set_checkpoint_value(property_path: NodePath, value: Variant) -> void:
    _checkpoint_properties.set(property_path, value)
    if get_checkpoint_value(property_path) != piece.get_original_value(property_path):
        _changed_checkpoint_properties[property_path] = true
    else:
        _changed_checkpoint_properties.erase(property_path)

## Save current state for checkpoint
func set_checkpoint() -> void:
    _checkpoint_active = piece.active
    _checkpoint_parent_piece = piece.parent_piece
    _checkpoint_transform = piece.global_transform
    _checkpoint_properties = piece.get_property_values()

    _checkpoint_active_has_changed = _checkpoint_active != piece._original_active
    _checkpoint_parent_piece_has_changed = _checkpoint_parent_piece != piece._original_parent_piece
    _checkpoint_transform_has_changed = _checkpoint_transform != piece._original_transform

## Reset to checkpoint state
func reset_to_checkpoint() -> void:
    piece._teleport(_checkpoint_active, _checkpoint_parent_piece, _checkpoint_transform, _checkpoint_properties)

## Returns true if either piece's current state, or the checkpoint state, differ from the original state
func has_changes_to_save() -> bool:
    if piece._active_has_changed or piece._parent_piece_has_changed or piece._transform_has_changed:
        return true
    if _checkpoint_active_has_changed or _checkpoint_parent_piece_has_changed or _checkpoint_transform_has_changed:
        return true
    if not _changed_checkpoint_properties.is_empty():
        return true
    for property_path in piece._extra_property_paths:
        var original_value: Variant = piece.get_original_value(property_path)
        if piece.get_value(property_path) != original_value:
            return true
    
    return false

func _set_piece(value: Piece3D) -> void:
    if piece:
        piece.history = null
        piece.property_registered.disconnect(_on_property_registered)
    piece = value
    if value:
        value.history = self
        piece.property_registered.connect(_on_property_registered)

func _on_property_registered(property_path: NodePath) -> void:
    set_checkpoint_value(property_path, piece.get_value(property_path))

func _set_checkpoint_properties(value: Dictionary[NodePath, Variant]) -> void:
    _checkpoint_properties = value
    _changed_checkpoint_properties.clear()
    for property_path in value:
        if value[property_path] != piece.get_original_value(property_path):
            _changed_checkpoint_properties[property_path] = true
