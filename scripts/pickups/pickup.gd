class_name Pickup
extends MeshInstance3D
## Something lying around to pick up: a soul (XP), a heap of gold, a health globe, a potion or an
## item. PickupManager moves them all in one loop.

var kind := 0
## XP for a soul, gold for a heap; unused for the rest.
var value := 1
## The item lying there (items only).
var item: Item
var velocity := Vector3.ZERO
## Landed (gold, globes) or risen and sunk to its hover height (souls).
var settled := false
var age := 0.0
var hover := 0.0
var is_magnetized := false
var speed := 0.0
## Dropped by the hero: it isn't pulled in until the hero has been out of its reach once.
var held_off := false
