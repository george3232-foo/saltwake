extends Node
const FILES={
    'wind':preload('res://audio/wind.wav'), 'step':preload('res://audio/step.wav'),
    'cloth':preload('res://audio/cloth.wav'), 'action':preload('res://audio/action.wav'),
    'shot':preload('res://audio/shot.wav'), 'blast':preload('res://audio/blast.wav'),
    'impact':preload('res://audio/impact.wav'), 'radio':preload('res://audio/radio.wav'),
    'motor':preload('res://audio/motor.wav'), 'crackle':preload('res://audio/crackle.wav')}
var voices:Array=[]
var wind:AudioStreamPlayer
var engine:AudioStreamPlayer3D
var hot:Array=[]
var quiet:=false
var counter:=0
var rng:=RandomNumberGenerator.new()
func start():
    rng.seed=265
    for label in ['Ambience','Mechanism','World','Radio']:
        if AudioServer.get_bus_index(label)<0:
            AudioServer.add_bus()
            AudioServer.set_bus_name(AudioServer.bus_count-1,label)
            AudioServer.set_bus_send(AudioServer.bus_count-1,'Master')
    for n in 18:
        var a:=AudioStreamPlayer.new();add_child(a);voices.append(a)
    wind=AudioStreamPlayer.new();wind.bus='Ambience';wind.stream=FILES.wind;add_child(wind);wind.volume_db=-23
    engine=loop3d('motor',-12.)
func enter():
    if not wind.playing:wind.play()
    if not engine.playing:engine.play()
func loop3d(key:String,gain:float) -> AudioStreamPlayer3D:
    var node:=AudioStreamPlayer3D.new();node.stream=FILES[key];node.bus='World';node.volume_db=gain
    node.unit_size=80;node.max_distance=990;add_child(node);return node
func cue(key:String,gain:float=-9.,pitch:=1.):
    var voice:AudioStreamPlayer=voices[counter%18];counter+=1
    voice.bus='Radio' if key=='radio' else ('World' if key in ['impact','blast'] else 'Mechanism')
    voice.stream=FILES[key];voice.volume_db=gain-(7. if quiet and key in ['blast','shot','impact'] else 0.)
    voice.pitch_scale=pitch*rng.randf_range(.928,1.062);voice.play()
func fire(pos:Vector3)->AudioStreamPlayer3D:
    var v:=loop3d('crackle',-9.);v.position=pos;v.play();hot.append(v);return v
func clear():
    counter=0;rng.seed=265
    wind.stop();engine.stop()
    for p in voices:p.stop()
    for p in hot:p.stop();p.queue_free()
    hot.clear()
func pause_world(freeze:bool):
    for node in get_children():node.stream_paused=freeze
