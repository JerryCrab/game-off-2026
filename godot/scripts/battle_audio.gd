class_name ShooterBattleAudio
extends Node

signal cue_played(cue: Cue)

enum Cue {
	KNIFE, SWORD, PISTOL, AUTOMATIC, SHOTGUN, RAINBOW, SPIN,
	ENEMY_FIRE, ENEMY_HIT, PLAYER_HURT, LASER_WARNING, LASER_FIRE,
	GUARD_BREAK, COLOR_SHIFT, WEAPON_PICKUP, BOSS_DEFEAT,
}

const BUS := &"SFX"
const PREFERENCES := "user://colorfort-audio.cfg"
const DEFAULT_VOLUME := 75.0
const WEAPON_CUES := {
	ShooterWeapon.Kind.KNIFE: Cue.KNIFE,
	ShooterWeapon.Kind.SWORD: Cue.SWORD,
	ShooterWeapon.Kind.PISTOL: Cue.PISTOL,
	ShooterWeapon.Kind.AUTOMATIC: Cue.AUTOMATIC,
	ShooterWeapon.Kind.SHOTGUN: Cue.SHOTGUN,
	ShooterWeapon.Kind.RAINBOW: Cue.RAINBOW,
}
const CAPTIONS := {
	Cue.KNIFE: "小刀", Cue.SWORD: "剑", Cue.PISTOL: "手枪", Cue.AUTOMATIC: "自动枪",
	Cue.SHOTGUN: "散弹枪", Cue.RAINBOW: "彩虹枪", Cue.SPIN: "旋剑起手",
	Cue.ENEMY_FIRE: "敌人射击", Cue.ENEMY_HIT: "敌人受击", Cue.PLAYER_HURT: "玩家受伤",
	Cue.LASER_WARNING: "激光预警", Cue.LASER_FIRE: "激光释放", Cue.GUARD_BREAK: "破韧",
	Cue.COLOR_SHIFT: "换色", Cue.WEAPON_PICKUP: "武器拾取", Cue.BOSS_DEFEAT: "Boss 击败",
}
const CLIPS := {
	Cue.KNIFE: preload("res://resources/audio/sfx/knife_swing.wav"),
	Cue.SWORD: preload("res://resources/audio/sfx/sword_swing.wav"),
	Cue.PISTOL: preload("res://resources/audio/sfx/pistol_fire.wav"),
	Cue.AUTOMATIC: preload("res://resources/audio/sfx/automatic_fire.wav"),
	Cue.SHOTGUN: preload("res://resources/audio/sfx/shotgun_fire.wav"),
	Cue.RAINBOW: preload("res://resources/audio/sfx/rainbow_fire.wav"),
	Cue.SPIN: preload("res://resources/audio/sfx/sword_spin.wav"),
	Cue.ENEMY_FIRE: preload("res://resources/audio/sfx/enemy_fire.wav"),
	Cue.ENEMY_HIT: preload("res://resources/audio/sfx/enemy_hit.wav"),
	Cue.PLAYER_HURT: preload("res://resources/audio/sfx/player_hurt.wav"),
	Cue.LASER_WARNING: preload("res://resources/audio/sfx/laser_warning.wav"),
	Cue.LASER_FIRE: preload("res://resources/audio/sfx/laser_fire.wav"),
	Cue.GUARD_BREAK: preload("res://resources/audio/sfx/guard_break.wav"),
	Cue.COLOR_SHIFT: preload("res://resources/audio/sfx/color_shift.wav"),
	Cue.WEAPON_PICKUP: preload("res://resources/audio/sfx/weapon_pickup.wav"),
	Cue.BOSS_DEFEAT: preload("res://resources/audio/sfx/boss_defeat.wav"),
}
const ALTERNATE_CLIPS := {
	Cue.ENEMY_HIT: preload("res://resources/audio/sfx/kenney_chop.ogg"),
	Cue.WEAPON_PICKUP: preload("res://resources/audio/sfx/kenney_draw_knife.ogg"),
	Cue.LASER_FIRE: preload("res://resources/audio/sfx/kenney_phaser_down.mp3"),
}
const VOLUME_DB := {
	Cue.KNIFE: -14.0, Cue.SWORD: -13.0, Cue.PISTOL: -12.0, Cue.AUTOMATIC: -16.0,
	Cue.SHOTGUN: -10.0, Cue.RAINBOW: -15.0, Cue.SPIN: -14.0, Cue.ENEMY_FIRE: -24.0,
	Cue.ENEMY_HIT: -25.0, Cue.PLAYER_HURT: -8.0, Cue.LASER_WARNING: -12.0, Cue.LASER_FIRE: -9.0,
	Cue.GUARD_BREAK: -12.0, Cue.COLOR_SHIFT: -22.0, Cue.WEAPON_PICKUP: -18.0, Cue.BOSS_DEFEAT: -9.0,
}
const MIN_INTERVAL_MS := {Cue.ENEMY_FIRE: 90, Cue.ENEMY_HIT: 55, Cue.PLAYER_HURT: 100}
const POLYPHONY := {Cue.AUTOMATIC: 3, Cue.RAINBOW: 3, Cue.LASER_WARNING: 2, Cue.LASER_FIRE: 2}

static var _volume := -1.0

var _voices: Dictionary[Cue, AudioStreamPlayer] = {}
var _last_played: Dictionary[Cue, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	volume_percent()


func play_weapon(kind: ShooterWeapon.Kind) -> void:
	play_cue(WEAPON_CUES[kind])


func play_cue(cue: Cue) -> void:
	if get_tree().paused:
		return
	var now := Time.get_ticks_msec()
	if now - _last_played.get(cue, -1000) < int(MIN_INTERVAL_MS.get(cue, 0)):
		return
	_last_played[cue] = now
	var voice := _voices.get(cue) as AudioStreamPlayer
	if voice == null:
		voice = AudioStreamPlayer.new()
		voice.bus = BUS
		voice.volume_db = VOLUME_DB[cue]
		voice.max_polyphony = POLYPHONY.get(cue, 1)
		var sample: AudioStream = CLIPS[cue]
		if cue in WEAPON_CUES.values() or ALTERNATE_CLIPS.has(cue):
			var variations := AudioStreamRandomizer.new()
			variations.random_pitch = 1.05
			variations.add_stream(0, sample, 2.0)
			if ALTERNATE_CLIPS.has(cue):
				variations.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM
				variations.add_stream(1, ALTERNATE_CLIPS[cue])
			sample = variations
		voice.stream = sample
		add_child(voice)
		_voices[cue] = voice
	voice.play()
	cue_played.emit(cue)


static func volume_percent() -> float:
	if _volume < 0.0:
		var settings := ConfigFile.new()
		settings.load(PREFERENCES)
		set_volume(float(settings.get_value("audio", "sfx_volume", DEFAULT_VOLUME)))
	return _volume


static func set_volume(percent: float) -> void:
	_volume = clampf(percent, 0.0, 100.0)
	var bus := AudioServer.get_bus_index(BUS)
	if bus >= 0:
		AudioServer.set_bus_mute(bus, is_zero_approx(_volume))
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(_volume / 100.0, 0.001)))


static func save_volume() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var settings := ConfigFile.new()
	settings.set_value("audio", "sfx_volume", _volume)
	settings.save(PREFERENCES)
