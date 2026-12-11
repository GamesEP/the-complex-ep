--!strict
--[[
	Single source of truth for desktop control schemes, preference sanitization, dynamic HUD
	keycaps, and pure ray-to-plane cursor aiming math (plans/gdd/systems.md, docs/controls.md).

	Shared across client and server so `ControlSettingsService` validates payloads with the exact
	same defaults and schema that `CombatInput`, `CombatHud`, and `ControlsModal` read.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Melee = require(script.Parent.Parent.combat.Melee)

local ControlSchemes = {}

export type SchemeId = "movement" | "mouseAim" | "keyboardOnly"

export type Settings = {
	scheme: SchemeId,
	mouseAimAssist: boolean,
	mouseDashToCursor: boolean,
	cursorReticle: boolean,
}

export type SchemeDef = {
	id: SchemeId,
	title: string,
	shortLabel: string,
	summary: string,
	badge: string,
}

export type Keycaps = {
	attack: string,
	block: string,
	dash: string,
	ability: string,
	slotCastKeys: { string }?,
	overcharge: string,
	controlsMenu: string,
	directSlotCast: boolean,
}

export type ControlRow = {
	action: string,
	keys: string,
}

ControlSchemes.ORDER = { "movement", "mouseAim", "keyboardOnly" } :: { SchemeId }

ControlSchemes.DEFS = {
	movement = {
		id = "movement",
		title = "Movimiento (Clásico)",
		shortLabel = "Movimiento",
		summary = "Atacas y apuntas hacia donde te mueves con asistencia de objetivo de 120°.",
		badge = "WASD + RATÓN",
	},
	mouseAim = {
		id = "mouseAim",
		title = "Apuntado con ratón",
		shortLabel = "Ratón",
		summary = "Mismo combate e impulso, pero el cursor del ratón dirige ataques y habilidades.",
		badge = "WASD + CURSOR",
	},
	keyboardOnly = {
		id = "keyboardOnly",
		title = "Solo teclado",
		shortLabel = "Solo teclado",
		summary = "Combate completo con ambas manos sin ratón: J/K/L para pelear y U/I/O por ranura.",
		badge = "WASD + JKL / UIO",
	},
} :: { [SchemeId]: SchemeDef }

function ControlSchemes.isValidScheme(value: any): boolean
	return type(value) == "string" and ControlSchemes.DEFS[value :: SchemeId] ~= nil
end

function ControlSchemes.defaults(): Settings
	local defaultScheme: SchemeId = if ControlSchemes.isValidScheme(Config.DEFAULT_CONTROL_SCHEME)
		then Config.DEFAULT_CONTROL_SCHEME :: SchemeId
		else "movement"
	return {
		scheme = defaultScheme,
		mouseAimAssist = Config.DEFAULT_MOUSE_AIM_ASSIST ~= false,
		mouseDashToCursor = Config.DEFAULT_MOUSE_DASH_TO_CURSOR == true,
		cursorReticle = Config.DEFAULT_CURSOR_RETICLE ~= false,
	}
end

function ControlSchemes.sanitize(raw: any): Settings
	local base = ControlSchemes.defaults()
	if type(raw) ~= "table" then
		return base
	end
	if ControlSchemes.isValidScheme(raw.scheme) then
		base.scheme = raw.scheme :: SchemeId
	end
	if type(raw.mouseAimAssist) == "boolean" then
		base.mouseAimAssist = raw.mouseAimAssist
	end
	if type(raw.mouseDashToCursor) == "boolean" then
		base.mouseDashToCursor = raw.mouseDashToCursor
	end
	if type(raw.cursorReticle) == "boolean" then
		base.cursorReticle = raw.cursorReticle
	end
	return base
end

-- Applies a client's partial patch onto `base`, field by field. A malformed field keeps the
-- current value rather than resetting to the default: sanitizing the merged table instead would
-- turn `{ scheme = "bogus" }` into "switch this Mouse Aim player back to Movement".
function ControlSchemes.merge(base: Settings, patch: any): Settings
	local out: Settings = table.clone(base)
	if type(patch) ~= "table" then
		return out
	end
	if ControlSchemes.isValidScheme(patch.scheme) then
		out.scheme = patch.scheme :: SchemeId
	end
	if type(patch.mouseAimAssist) == "boolean" then
		out.mouseAimAssist = patch.mouseAimAssist
	end
	if type(patch.mouseDashToCursor) == "boolean" then
		out.mouseDashToCursor = patch.mouseDashToCursor
	end
	if type(patch.cursorReticle) == "boolean" then
		out.cursorReticle = patch.cursorReticle
	end
	return out
end

function ControlSchemes.fromAttributes(scheme: any, assist: any, dashToCursor: any, reticle: any): Settings
	return ControlSchemes.sanitize({
		scheme = scheme,
		mouseAimAssist = assist,
		mouseDashToCursor = dashToCursor,
		cursorReticle = reticle,
	})
end

function ControlSchemes.keycaps(scheme: SchemeId): Keycaps
	if scheme == "keyboardOnly" then
		return {
			attack = "J",
			block = "K",
			dash = "L",
			ability = "U",
			slotCastKeys = { "U", "I", "O" },
			overcharge = "H",
			controlsMenu = "T",
			directSlotCast = true,
		}
	end
	return {
		attack = "LMB",
		block = "RMB",
		dash = "SH",
		ability = "E",
		slotCastKeys = nil,
		overcharge = "R",
		controlsMenu = "T",
		directSlotCast = false,
	}
end

function ControlSchemes.controlsRows(scheme: SchemeId): { ControlRow }
	if scheme == "keyboardOnly" then
		return {
			{ action = "Moverse / Saltar", keys = "W A S D  ·  Espacio" },
			{ action = "Ataque / Pesado (mantener)", keys = "J" },
			{ action = "Bloqueo / Parry", keys = "K" },
			{ action = "Dash", keys = "L  /  Shift" },
			{ action = "Habilidades (Ranura 1 / 2 / 3)", keys = "U  ·  I  ·  O" },
			{ action = "Sobrecarga", keys = "H  /  R" },
			{ action = "Mejoras 1-de-3", keys = "Q  ·  E  ·  F" },
			{ action = "Abrir / cerrar Controles", keys = "T" },
		}
	end
	local aimNote = if scheme == "mouseAim" then "Cursor del ratón" else "Dirección de movimiento"
	return {
		{ action = "Moverse / Saltar", keys = "W A S D  ·  Espacio" },
		{ action = "Dirección de ataque", keys = aimNote },
		{ action = "Ataque / Pesado (mantener)", keys = "Clic Izq." },
		{ action = "Bloqueo / Parry", keys = "Clic Der.  /  F" },
		{ action = "Dash", keys = "Shift  /  Q" },
		{ action = "Cambiar / lanzar habilidad", keys = "1 · 2 · 3  →  E" },
		{ action = "Sobrecarga", keys = "R" },
		{ action = "Mejoras 1-de-3 / Controles", keys = "Q · E · F  /  T" },
	}
end

-- Pure ray intersection with the horizontal plane `Y = planeY`. Used by `AimResolver` against
-- `CurrentCamera:ViewportPointToRay(mouseLoc.X, mouseLoc.Y)` so aiming never hits wall tops,
-- pillars, or VFX parts. Returns `nil` when the ray is horizontal or points away from the plane.
function ControlSchemes.intersectPlane(rayOrigin: Vector3, rayDirection: Vector3, planeY: number): Vector3?
	if math.abs(rayDirection.Y) < 1e-4 then
		return nil
	end
	local t = (planeY - rayOrigin.Y) / rayDirection.Y
	if t <= 0 then
		return nil
	end
	return rayOrigin + rayDirection * t
end

-- Flat unit direction from `origin` toward `targetPoint`, or `nil` when closer than `minDistance`
-- so clicking directly on top of the player's own feet falls back cleanly instead of spinning.
function ControlSchemes.aimFromPoint(origin: Vector3, targetPoint: Vector3, minDistance: number?): Vector3?
	local deadzone = if minDistance ~= nil then minDistance else (Config.MOUSE_AIM_MIN_DISTANCE or 0.5)
	local offset = Vector3.new(targetPoint.X - origin.X, 0, targetPoint.Z - origin.Z)
	if offset.Magnitude < deadzone then
		return nil
	end
	return Melee.flat(offset)
end

--=============================================================================
-- Self test
--=============================================================================

local function testSanitizeAndKeycaps()
	local def = ControlSchemes.defaults()
	assert(def.scheme == "movement", "default scheme is movement")
	assert(def.mouseAimAssist == true, "mouse aim assist defaults on")
	assert(def.mouseDashToCursor == false, "mouse dash to cursor defaults off")
	assert(def.cursorReticle == true, "cursor reticle defaults on")

	local clean = ControlSchemes.sanitize({
		scheme = "mouseAim",
		mouseAimAssist = false,
		mouseDashToCursor = true,
		cursorReticle = false,
	})
	assert(clean.scheme == "mouseAim" and clean.mouseAimAssist == false, "preserves valid overrides")
	assert(clean.mouseDashToCursor == true and clean.cursorReticle == false, "preserves booleans")

	local dirty = ControlSchemes.sanitize({
		scheme = "invalidScheme",
		mouseAimAssist = "yes",
		mouseDashToCursor = 123,
	})
	assert(dirty.scheme == "movement", "rejects unknown scheme")
	assert(dirty.mouseAimAssist == true and dirty.mouseDashToCursor == false, "ignores non-boolean garbage")
	assert(ControlSchemes.sanitize(nil).scheme == "movement", "handles nil safely")

	local current = ControlSchemes.sanitize({ scheme = "mouseAim", mouseAimAssist = false })
	local afterJunk = ControlSchemes.merge(current, { scheme = "bogus", mouseAimAssist = "yes" })
	assert(afterJunk.scheme == "mouseAim", "a bad scheme in a patch keeps the current scheme")
	assert(afterJunk.mouseAimAssist == false, "a bad boolean in a patch keeps the current value")
	local partial = ControlSchemes.merge(current, { cursorReticle = false })
	assert(partial.scheme == "mouseAim" and partial.cursorReticle == false, "a partial patch changes one field")
	assert(current.cursorReticle == true, "merge never mutates the base")

	local kb = ControlSchemes.keycaps("keyboardOnly")
	assert(kb.attack == "J" and kb.block == "K" and kb.dash == "L", "keyboard-only home-row combat keys")
	assert(kb.directSlotCast and kb.slotCastKeys and kb.slotCastKeys[1] == "U", "keyboard-only direct U/I/O")
	assert(kb.slotCastKeys[2] == "I" and kb.slotCastKeys[3] == "O", "keyboard-only slots 2 and 3")
	assert(kb.controlsMenu == "T", "controls menu shortcut is T, never Tab")

	local classic = ControlSchemes.keycaps("movement")
	assert(classic.attack == "LMB" and classic.block == "RMB" and not classic.directSlotCast, "classic mouse keycaps")
	assert(#ControlSchemes.controlsRows("mouseAim") >= 6, "mouseAim cheat-sheet populated")
	assert(#ControlSchemes.controlsRows("keyboardOnly") >= 6, "keyboardOnly cheat-sheet populated")
end

local function testPlaneAimMath()
	-- Camera 20 studs above looking 45 deg down toward +Z hits Y=3 at Z=17.
	local hit = ControlSchemes.intersectPlane(Vector3.new(0, 20, 0), Vector3.new(0, -1, 1).Unit, 3)
	assert(hit ~= nil, "downward ray intersects horizontal plane")
	assert(math.abs(hit.Y - 3) < 1e-4 and math.abs(hit.Z - 17) < 1e-4, "plane hit lands at expected XZ")

	-- Parallel ray and ray pointing away return nil.
	assert(ControlSchemes.intersectPlane(Vector3.new(0, 10, 0), Vector3.new(1, 0, 0), 3) == nil, "parallel ray is nil")
	assert(ControlSchemes.intersectPlane(Vector3.new(0, 10, 0), Vector3.new(0, 1, 0), 3) == nil, "upward ray is nil")

	local dir = ControlSchemes.aimFromPoint(Vector3.new(0, 3, 0), Vector3.new(10, 3, 0), 0.5)
	assert(dir ~= nil and (dir - Vector3.new(1, 0, 0)).Magnitude < 1e-5, "aimFromPoint returns flat unit vector")
	assert(
		ControlSchemes.aimFromPoint(Vector3.new(0, 3, 0), Vector3.new(0.2, 3, 0.2), 0.5) == nil,
		"aimFromPoint returns nil inside deadzone"
	)
end

function ControlSchemes.selfTest()
	testSanitizeAndKeycaps()
	testPlaneAimMath()
end

return ControlSchemes
