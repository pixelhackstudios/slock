class_name Sounds
extends Node
## Sound effects (not positional) and the music. The pellet pops, ouches and steel woo were made in Audacity; the
## big pop and slug reload by art-work/sounds.py; the rest came ready mixed, the pickups' and the slugs' in
## sounds/selected/. The songs are in sounds/theme-music/. How loud each plays is set here. Where there are several of a
## kind, it picks one at random, never the same one twice in a row.

const PELLET_VOLUME := 0.5       # kept quiet: pellets go off constantly and mustn't become a distraction
const PELLET_TUNE := -8.0         # semitones: the pops play this far below how they were recorded
const PELLET_DETUNE := 0.55       # semitones of random pitch wobble, so repeats never sound copy-pasted
const VOICES := 6                 # pops can overlap; each gets its own player so detuning doesn't bleed
const OUCH_VOLUME := 0.4          # Slock hit by a swurm, or fallen (the clips are recorded near full volume)
const HIT_VOLUME := 0.3           # the slap of jelly when a swurm hits Slock: level with the walls, under the ouch
const HIT_DETUNE := 2.0           # semitones of random pitch wobble
const HIT_REST := 2               # others that play before a clip can come round again
const HIT_VOICES := 2
const OUCH_DELAY := 0.09          # seconds from the slap to the ouch, so you hear the one before the other
const POP_VOLUME := 0.5           # the big pop: leaving the title
const POWER_VOLUME := 0.42        # a power pellet: a touch over the other pickups, as it starts a hunt
const WOOHOO_VOLUME := 0.5        # Slock of Steel, in Slock's own voice: up front
const STEEL_VOLUME := 0.39        # ... and its metal. This and the next five are as loud as each other,
const LIFE_VOLUME := 0.38         # over the music but under the gate
const KEY_VOLUME := 0.41
const CLOCK_VOLUME := 0.42
const CLEAR_DOTS_VOLUME := 0.43
const TRAPS_VOLUME := 0.35
const EXTRA_SLUG_VOLUME := 0.37   # one slug, and the pack of three: level with the walls
const SLUG_PACK_VOLUME := 0.31
const MISS_VOLUME := 0.84         # a shot that misses: as loud as the pew, which it has to be heard over
const MISS_VOICES := 2
const SHOT_SWURM_VOLUME := 0.5    # a slug hitting a swurm: it has the pew to be heard over too
const NOPE_VOLUME := 0.66         # a shot that misses, or no slugs to fire: Slock's voice, so as loud as the pew
const PEW_NOPE := 0.55            # seconds from a pew to the nope if it misses: the longest pew is over by then
const EMPTY_MISS := 0.2           # seconds from the double click of an empty gun to the miss ...
const EMPTY_NOPE := 0.12          # ... and from that to the nope: it starts softly, so the miss would drown it
const RELOAD_VOLUME := 0.2        # lesson 4 handing you more slugs
const AIM_VOLUME := 0.3           # the double click as you start aiming a slug: about level with the walls
const FIRE_VOLUME := 0.64         # the pew as you fire it: Slock's voice, so up front
const SHOTS := ["01", "Original", "03"] # the takes, in sounds/launcher: each has a double click and its own pew
const WALL_VOLUME := 0.3          # a wall breaking, at its loudest: under the pickups, over the pellets
const WALL_DETUNE := 3.0          # semitones of random pitch wobble: the six clips are much alike, so it's this that
                                  # tells one break from the next
const WALL_REST := 3              # others that play before a clip can come round again
const WALL_VOICES := 10           # Slock of Steel breaks walls faster than the sounds end, so their tails overlap
const WALL_CROWD := 0.25          # ... and each plays quieter the more are still going (0: no quieter)
const CHOMP_VOLUME := 0.2         # a swurm eaten: level with the walls (a chain of them adds up)
const CHOMP_DETUNE := 2.0         # semitones of random pitch wobble
const CHOMP_REST := 2
const CHOMP_VOICES := 4
const GATE_VOLUME := 0.4          # the gate opening: just under Slock's voice
const RAMP_VOLUME := 0.35         # sliding down a side ramp, or up any ramp: level with the walls
const RAMP_FADE := 0.065          # seconds the slide up takes to fade as Slock leaves the ramp: nothing plays in the air
const LAND_VOLUME := 0.27         # the wobbly thud as it lands: level with the walls
const RAMP_DETUNE := 1.0          # semitones of random pitch wobble on both: there's a ramp on every floor
const BIG_POP_DETUNE := 1.0       # semitones of random pitch wobble on the big pop
const MUSIC_VOLUME := 0.7        # the music, under everything
const MUSIC_FADE := 2.0           # seconds the music takes to fade up
const MUSIC_DIR := "res://sounds/theme-music/"

var _pellets: Array[AudioStream] = []
var _ouches: Array[AudioStream] = []
var _nopes: Array[AudioStream] = [] # the longest since it played first
var _squishes: Array[AudioStream] = [] # likewise
var _slug_reload: AudioStream
var _big_pop: AudioStream
var _walls: Array[AudioStream] = [] # the longest since it played first
var _hits: Array[AudioStream] = [] # likewise
var _chomps: Array[AudioStream] = [] # likewise
var _quick_bite: AudioStream      # the one of the chomps for when walls are breaking too
var _big_gulp: AudioStream        # not one of them: it's kept for the last bite of a combo
var _last_chomp: AudioStream
var _gate: AudioStream
var _voices: Array[AudioStreamPlayer] = []
var _wall_voices: Array[AudioStreamPlayer] = [] # whose turn it is first
var _hit_voices: Array[AudioStreamPlayer] = [] # likewise
var _chomp_voices: Array[AudioStreamPlayer] = [] # likewise
var _ouch_player: AudioStreamPlayer # its own player, so a burst of pops can't cut it off
var _ouch_timer: Timer            # runs from a slap to its ouch
var _pickup_player: AudioStreamPlayer # its own too
var _woohoo: AudioStreamPlayer    # these each have the one clip, and play on while you aim (see _cue)
var _steel: AudioStreamPlayer
var _power: AudioStreamPlayer
var _life: AudioStreamPlayer
var _key: AudioStreamPlayer
var _clock: AudioStreamPlayer
var _clear_dots: AudioStreamPlayer
var _traps: AudioStreamPlayer
var _extra_slug: AudioStreamPlayer
var _slug_pack: AudioStreamPlayer
var _aims: Array[AudioStreamPlayer] = [] # one for each of SHOTS
var _fires: Array[AudioStreamPlayer] = [] # likewise
var _shot := -1                   # which of SHOTS was aimed with last ...
var _last_fired := -1             # ... and fired last
var _squish_player: AudioStreamPlayer
var _nope_player: AudioStreamPlayer # just the one: press again and the next cuts it off
var _nope_due: Tween              # runs from a pew, or an empty gun's click, to when he may say "nope" ...
var _failed := false              # ... and whether he has cause to
var _miss_voices: Array[AudioStreamPlayer] = [] # whose turn it is first
var _gate_player: AudioStreamPlayer # its own too
var _ramp_down: AudioStream
var _ramp_up: AudioStream
var _land: AudioStream
var _ramp_player: AudioStreamPlayer # its own too
var _land_player: AudioStreamPlayer # likewise
var _ramp_fade: Tween
var _music: AudioStreamPlayer
var _themes: Array[String] = []   # the theme-0xx songs
var _queue: Array[String] = []    # ... still to play this time round
var _last_song := ""
var _music_fade: Tween
static var _left_off := []        # the song the last scene was playing, and how far in
var _next_voice := 0
var _last_pellet := -1
var _last_ouch := -1


func _ready() -> void:
	for i in 6:
		_pellets.append(load("res://sounds/Pellet%d.wav" % (i + 1)))
	for i in 5:
		_ouches.append(load("res://sounds/Ouch%d.wav" % (i + 1)))
	_ouch_player = AudioStreamPlayer.new()
	add_child(_ouch_player)
	_ouch_timer = Timer.new()
	_ouch_timer.one_shot = true
	_ouch_timer.timeout.connect(ouch)
	add_child(_ouch_timer)
	for i in 6:
		_hits.append(load("res://sounds/SwurmHit%d.wav" % (i + 1)))
	for i in HIT_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_hit_voices.append(p)
	_woohoo = _cue("Steel.wav")
	_steel = _cue("selected/SteelPickup.wav")
	_power = _cue("selected/PowerPellet.wav")
	_life = _cue("selected/ExtraLife.wav")
	_key = _cue("selected/KeyPickup.wav")
	_clock = _cue("selected/Clock.wav")
	_clear_dots = _cue("selected/ClearDots.wav")
	_traps = _cue("selected/TrapsClosed.wav")
	_extra_slug = _cue("selected/ExtraSlug.wav")
	_slug_pack = _cue("selected/SlugPack.wav")
	for take: String in SHOTS:
		_aims.append(_cue("launcher/SlugAim%s.wav" % take))
		_fires.append(_cue("launcher/SlugFire%s.wav" % take))
	for i in MISS_VOICES:
		_miss_voices.append(_cue("selected/SlugMiss.wav"))
	for i in 3:
		_nopes.append(load("res://sounds/selected/NoSlugs0%d.wav" % (i + 1)))
		_squishes.append(load("res://sounds/selected/SwurmShot0%d.wav" % (i + 1)))
	_nopes.shuffle() # so any of them can come first
	_squishes.shuffle()
	_squish_player = _cue("selected/SwurmShot01.wav")
	_nope_player = _cue("selected/NoSlugs01.wav")
	_slug_reload = load("res://sounds/SlugReload.wav")
	_big_pop = load("res://sounds/BigPop.wav")
	_pickup_player = AudioStreamPlayer.new()
	add_child(_pickup_player)
	for i in 6:
		_walls.append(load("res://sounds/WallBreak%d.wav" % (i + 1)))
	for i in 5:
		_chomps.append(load("res://sounds/SwurmChomp%d.wav" % (i + 1)))
	_quick_bite = _chomps[1]
	_big_gulp = load("res://sounds/SwurmChomp6.wav")
	_gate = load("res://sounds/GateOpen.wav")
	_gate_player = AudioStreamPlayer.new()
	add_child(_gate_player)
	_ramp_down = load("res://sounds/RampDown.wav")
	_ramp_up = load("res://sounds/RampUp.wav")
	_land = load("res://sounds/WobbleLand.wav")
	_ramp_player = AudioStreamPlayer.new()
	add_child(_ramp_player)
	_land_player = AudioStreamPlayer.new()
	add_child(_land_player)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for i in WALL_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_wall_voices.append(p)
	for i in CHOMP_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_chomp_voices.append(p)
	for file in ResourceLoader.list_directory(MUSIC_DIR):
		if file.begins_with("theme-") and file.ends_with(".ogg"):
			_themes.append(MUSIC_DIR + file)
	_music = AudioStreamPlayer.new()
	_music.process_mode = Node.PROCESS_MODE_ALWAYS # it plays on through pauses and slug aiming
	_music.finished.connect(_next_song)
	_music.stream = load(MUSIC_DIR + "main-theme.ogg") # (now, as it would hold up the intro)
	add_child(_music)


## The music, fading up: the main theme, or the song the last scene left off in, from where it left off.
func start_music() -> void:
	var song := _music.stream
	var from := 0.0
	if not _left_off.is_empty():
		song = _left_off[0]
		from = _left_off[1]
		_left_off = []
		_last_song = song.resource_path
	_play(_music, song, MUSIC_VOLUME, 1.0)
	_music.seek(from)
	_music.volume_db = -60.0
	_fade_music(linear_to_db(MUSIC_VOLUME), MUSIC_FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Fade the music out (leaving for another scene, which picks it up again).
func stop_music(seconds: float) -> void:
	if _music.playing:
		_left_off = [_music.stream, _music.get_playback_position() + seconds]
		_fade_music(-60.0, seconds)


func _fade_music(to: float, seconds: float) -> PropertyTweener:
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return _music_fade.tween_property(_music, "volume_db", to, seconds)


## After the main theme, the theme-0xx songs in a shuffled order, reshuffled each time round (never the same song
## twice in a row).
func _next_song() -> void:
	if _themes.is_empty():
		_play(_music, _music.stream, MUSIC_VOLUME, 1.0)
		return
	if _queue.is_empty():
		_queue = _themes.duplicate()
		_queue.shuffle()
		if _queue.size() > 1 and _queue[0] == _last_song:
			_queue.reverse()
	_last_song = _queue.pop_front()
	_play(_music, load(_last_song), MUSIC_VOLUME, 1.0)


## A pellet eaten: one of the six pops, slightly detuned.
func pellet() -> void:
	_last_pellet = _pick(_pellets.size(), _last_pellet)
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	_play(p, _pellets[_last_pellet], PELLET_VOLUME * randf_range(0.8, 1.0),
		pow(2.0, (PELLET_TUNE + randf_range(-PELLET_DETUNE, PELLET_DETUNE)) / 12.0))


## Slock hit by a swurm: a slap of jelly on jelly, then the ouch.
func swurm_hit() -> void:
	_play(_turn(_hit_voices), _deal(_hits, HIT_REST), HIT_VOLUME, pow(2.0, randf_range(-HIT_DETUNE, HIT_DETUNE) / 12.0))
	if _ouch_timer.is_stopped(): # two at once share one ouch
		_ouch_timer.start(OUCH_DELAY)


## One of the five ouches: at once for a fall, just after the slap for a swurm.
func ouch() -> void:
	_ouch_timer.stop()
	_last_ouch = _pick(_ouches.size(), _last_ouch)
	_play(_ouch_player, _ouches[_last_ouch], OUCH_VOLUME, 1.0)


## A wall broken, by a slug or Slock of Steel: one of the six breaks, higher or lower and louder or softer each time.
func wall_break() -> void:
	var volume := WALL_VOLUME * randf_range(0.7, 1.0) * pow(1.0 + _walls_breaking(), -WALL_CROWD)
	_play(_turn(_wall_voices), _deal(_walls, WALL_REST), volume,
		pow(2.0, randf_range(-WALL_DETUNE, WALL_DETUNE) / 12.0))


## A swurm eaten, or smashed by Slock of Steel; `last` if that's the last bite of a combo.
func chomp(last: bool) -> void:
	var bite: AudioStream = _big_gulp if last else _quick_bite if _walls_breaking() > 0 else null
	if bite == null or bite == _last_chomp:
		bite = _deal(_chomps, CHOMP_REST)
	elif bite == _quick_bite:
		_chomps.erase(bite)
		_chomps.append(bite)
	_last_chomp = bite
	_play(_turn(_chomp_voices), bite, CHOMP_VOLUME, pow(2.0, randf_range(-CHOMP_DETUNE, CHOMP_DETUNE) / 12.0))


## The gate opens: always the same cue, so you know it without looking.
func gate_open() -> void:
	_play(_gate_player, _gate, GATE_VOLUME, 1.0)


## Slock on a ramp (its `ramp_cue`): a slide down or up, and a thud when it lands from the hop off the top.
func ramp(cue: Slock.RampCue) -> void:
	var pitch := pow(2.0, randf_range(-RAMP_DETUNE, RAMP_DETUNE) / 12.0)
	match cue:
		Slock.RampCue.DOWN, Slock.RampCue.UP:
			if _ramp_fade != null:
				_ramp_fade.kill()
			_play(_ramp_player, _ramp_down if cue == Slock.RampCue.DOWN else _ramp_up, RAMP_VOLUME, pitch)
		Slock.RampCue.JUMP:
			_ramp_fade = create_tween()
			_ramp_fade.tween_property(_ramp_player, "volume_linear", 0.0, RAMP_FADE)
			_ramp_fade.tween_callback(_ramp_player.stop)
		Slock.RampCue.LAND:
			_play(_land_player, _land, LAND_VOLUME, pitch)
		Slock.RampCue.RESET:
			_ramp_player.stop()
			_land_player.stop()


## Slock of Steel picked up: a clunk of metal and a woohoo.
func steel() -> void:
	_play(_woohoo, _woohoo.stream, WOOHOO_VOLUME, 1.0)
	_play(_steel, _steel.stream, STEEL_VOLUME, 1.0)


## A power pellet eaten.
func power() -> void:
	_play(_power, _power.stream, POWER_VOLUME, 1.0)


## An extra life picked up.
func life() -> void:
	_play(_life, _life.stream, LIFE_VOLUME, 1.0)


## The side room's key picked up (the gate it opens has its own sound).
func key() -> void:
	_play(_key, _key.stream, KEY_VOLUME, 1.0)


## The side room's clock picked up.
func clock() -> void:
	_play(_clock, _clock.stream, CLOCK_VOLUME, 1.0)


## Some of the section's pellets cleared.
func clear_dots() -> void:
	_play(_clear_dots, _clear_dots.stream, CLEAR_DOTS_VOLUME, 1.0)


## The section's traps closed.
func traps_closed() -> void:
	_play(_traps, _traps.stream, TRAPS_VOLUME, 1.0)


## One slug picked up.
func extra_slug() -> void:
	_play(_extra_slug, _extra_slug.stream, EXTRA_SLUG_VOLUME, 1.0)


## Three slugs picked up: the clip has all three clicks.
func slug_pack() -> void:
	_play(_slug_pack, _slug_pack.stream, SLUG_PACK_VOLUME, 1.0)


## More slugs in lesson 4, once you're out: a quick reload.
func slug_reload() -> void:
	_play(_pickup_player, _slug_reload, RELOAD_VOLUME, 1.0)


## A slug hitting a swurm: a wet squish, in one of three takes.
func swurm_shot() -> void:
	_play(_squish_player, _deal(_squishes, 1), SHOT_SWURM_VOLUME, 1.0)


## A slug that hit nothing: the miss, then "nope" once the pew's out of the way.
func slug_miss() -> void:
	_miss()
	_failed = true
	if not _nope_due.is_running(): # aiming again held the slug up
		_nope()


## Trying to fire with no slugs left: the double click, the miss, then "nope".
func no_slugs() -> void:
	slug_aim()
	_last_fired = _shot
	_failed = true
	if _nope_due != null and _nope_due.is_running(): # he's about to say it anyway
		return
	_nope_due = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_nope_due.tween_callback(_miss).set_delay(EMPTY_MISS)
	_nope_due.tween_callback(_nope).set_delay(EMPTY_NOPE)


func _miss() -> void:
	var p := _turn(_miss_voices)
	_play(p, p.stream, MISS_VOLUME, 1.0)


## "Nope", in one of three takes, if it came to nothing.
func _nope() -> void:
	if _failed:
		_play(_nope_player, _deal(_nopes, 1), NOPE_VOLUME, 1.0)


## Starting to aim a slug: a double click, from a different take than the last one aimed with or fired.
func slug_aim() -> void:
	var takes := range(SHOTS.size()).filter(func(t: int) -> bool: return t != _shot and t != _last_fired)
	_shot = takes.pick_random()
	_play(_aims[_shot], _aims[_shot].stream, AIM_VOLUME, 1.0)


## A slug fired, whatever it goes on to hit: the pew that goes with the click.
func slug_fire() -> void:
	_last_fired = _shot
	_failed = false
	if _nope_due != null:
		_nope_due.kill()
	_nope_player.stop() # it's the same mouth
	_nope_due = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_nope_due.tween_callback(_nope).set_delay(PEW_NOPE)
	_play(_fires[_shot], _fires[_shot].stream, FIRE_VOLUME, 1.0)


## Off from the title into the maze: a big bubble pop.
func big_pop() -> void:
	_play(_pickup_player, _big_pop, POP_VOLUME, pow(2.0, randf_range(-BIG_POP_DETUNE, BIG_POP_DETUNE) / 12.0))


## A random index below `count` that isn't `last`.
static func _pick(count: int, last: int) -> int:
	var i := randi_range(0, count - 2)
	if last >= 0 and i >= last:
		i += 1
	return i


## A clip at random, but not one of the last `rest` it dealt: it goes to the back of `clips`.
static func _deal(clips: Array[AudioStream], rest: int) -> AudioStream:
	var clip: AudioStream = clips.pop_at(randi() % (clips.size() - rest))
	clips.append(clip)
	return clip


## A new player for `clip` (in sounds/) that plays on while the game's frozen, as it is while you aim a slug.
func _cue(clip: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://sounds/" + clip)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	return p


## The player whose turn it is; it goes to the back.
static func _turn(players: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = players.pop_front()
	players.append(p)
	return p


## How many wall breaks can still be heard.
func _walls_breaking() -> int:
	return _wall_voices.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size()


func _play(p: AudioStreamPlayer, stream: AudioStream, volume: float, pitch: float) -> void:
	p.stream = stream
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch
	p.play()
