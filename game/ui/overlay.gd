extends Control
## Immediate-mode native HUD; coordinates are viewport units, independent of pixel resolution.
const F=preload('res://ui/Text.ttf')
const HEAD=preload('res://ui/Titling.ttf')
const WHITE=Color('fff5df')
const GOLD=Color('ffbc62')
const FIRE=Color('ff8450')
const MUTE=Color('b6c7c6')
const INK=Color('10242b')
const BLACK=Color('0d1a20')
const SHADE=Color(.012,.022,.024,.68)
const SOFT=Color(.02,.06,.075,.82)
const DARK=Color(.024,.036,.039,.91)
const GRADIENT=preload('res://ui/vignette.png')
var app
var actions:=[]
var hover:=-1
var pointer:=Vector2.ZERO
var focus:=0
var last_mode:=-1
var old_focus:=-1
var motor:=0.
func init(program):
    app=program;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_IGNORE

func text(s:String,x:float,y:float,px:int=24,color:=WHITE,center:=false,display:=false,shadow:=false):
    var f:Font=HEAD if display else F
    if center:x-=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x/2.
    if shadow:draw_string_outline(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,6,Color(0,0,0,.56))
    draw_string(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func box(x:float,y:float,w:float,h:float,c:Color):draw_rect(Rect2(x,y,w,h),c)
func stroke(p:Vector2,q:Vector2,c:Color,w:=1.):draw_line(p,q,c,w,true)
func circle(p:Vector2,r:float,c:Color,w:=2.):draw_arc(p,r,0,TAU,100,c,w,true)
func cross(p:Vector2,c:Color,r:=8.,w:=2.):
    stroke(p-Vector2(r,r),p+Vector2(r,r),c,w);stroke(p-Vector2(-r,r),p+Vector2(-r,r),c,w)
func button(id:String,s:String,x:float,y:float,w:=322.,h:=65.,prime:=false):
    var rect:=Rect2(x,y,w,h)
    var over:=actions.size()==focus
    actions.append([id,rect])
    var highlighted:=over or prime
    draw_rect(rect,(Color('ffd18b') if over else GOLD) if highlighted else Color(.98,.98,.94,.098))
    if not highlighted:draw_rect(rect,Color(.85,.9,.9,.24),false,1.)
    text(s,x+21,y+h*.5+8,23,INK if highlighted else WHITE)
    if over:
        stroke(Vector2(x+w-39,y+h*.5-6),Vector2(x+w-31,y+h*.5),INK,2.)
        stroke(Vector2(x+w-39,y+h*.5+6),Vector2(x+w-31,y+h*.5),INK,2.)

func mouse_pos(pos:Vector2):
    pointer=pos
    for i in actions.size():
        if actions[i][1].has_point(pos):focus=i;return

func key(code:int):
    if actions.is_empty():return
    if code in [KEY_UP,KEY_LEFT]:focus=posmod(focus-1,actions.size())
    elif code in [KEY_DOWN,KEY_RIGHT,KEY_TAB]:focus=posmod(focus+1,actions.size())
    elif code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:app.action(actions[clampi(focus,0,actions.size()-1)][0])

func press(pos:Vector2):
    for item in actions:
        if item[1].has_point(pos):app.action(item[0]);return

func _draw():
    if app==null or not app.loaded:return
    actions.clear()
    if last_mode!=app.mode:focus=0;last_mode=app.mode
    var cx:=size.x*.5;var cy:=size.y*.5
    var x:=cx-960.;var y:=cy-540.
    if app.mode==app.PLAY:
        hud(cx,cy);return
    box(0,0,size.x,size.y,Color(.018,.035,.047,.19))
    if app.mode==app.INTRO:
        # The background is live terrain with the same sunlight as the mission.
        var gradient:=PackedVector2Array([Vector2(0,0),Vector2(size.x*.74,0),Vector2(size.x*.74,size.y),Vector2(0,size.y)])
        var end:=Color(.014,.027,.038,.0);var edge:=Color(.014,.032,.045,.95)
        draw_polygon(gradient,PackedColorArray([edge,end,end,edge]))
        box(x+117,y+132,64,4,GOLD);text('VESPER BASIN     /     01',x+199,y+142,21,GOLD)
        text('SALTWAKE',x+108,y+321,189,WHITE,false,true)
        text('THE VESPER CUT',x+118,y+394,57,GOLD,false,true)
        text('A rescue crew is waiting for a clear channel.',x+120,y+468,28)
        text('Silence two mobile jammers. Reach the mast.',x+120,y+509,28)
        text('Three and a half minutes once you start at Split.',x+120,y+550,28)
        button('start','Begin approach',x+119,y+616,417,75,true)
        button('manual','Mission & controls',x+119,y+705,417,64)
        button('options','Settings',x+119,y+781,203,60)
        button('exit','Exit',x+335,y+781,201,60)
        text('NATIVE LINUX     /     '+RenderingServer.get_video_adapter_name().to_upper()+'     /     '+RenderingServer.get_current_rendering_driver_name().to_upper(),x+120,y+992,17,MUTE)
        if app.best>0.:text('Personal best   %s'%clock_text(app.best),x+120,y+893,23,GOLD)
        text('F1   Field notes',x+1675,y+1000,21,WHITE,false,false,true)
        return
    box(0,0,size.x,size.y,Color(.012,.022,.027,.55))
    if app.mode==app.PAUSE or app.mode==app.END:
        var ended:bool=app.mode==app.END
        box(cx-387,cy-379,774,758,DARK);box(cx-387,cy-379,774,4,GOLD)
        text('S A L T W A K E     /     0 1',cx,cy-293,22,GOLD,true)
        text(app.run.result.to_upper() if ended else 'MISSION PAUSED',cx,cy-185,72,WHITE,true,true)
        text('%s   /   %d of 2 offline   /   %d shots'%[clock_text(maxf(app.run.t,0)/60.),app.count_down(),app.run.shots],cx,cy-119,23,MUTE,true)
        if ended:
            text('Coordinates received. The crew is moving.' if app.run.result=='Rescue confirmed' else 'Try a different position or a faster disable.',cx,cy-62,24,WHITE,true)
        var top:=cy-12 if ended else cy-65
        button('retry' if ended else 'resume','Play again' if ended else 'Resume',cx-225,top,450,63,true)
        if not ended:button('retry','Restart encounter',cx-225,top+75,450,62);top+=75
        button('manual','Mission & controls',cx-225,top+75,450,62)
        button('options','Settings',cx-225,top+150,450,62)
        button('menu','Return to title',cx-225,top+225,450,62)
        return
    box(cx-782,cy-462,1564,924,DARK);box(cx-782,cy-462,1564,4,GOLD)
    if app.mode==app.MANUAL:
        text('THE VESPER CUT',cx-709,cy-330,76,WHITE,false,true)
        text('01   /   CROSS THE RIDGE',cx-704,cy-251,24,GOLD)
        paragraph(['Follow the orange stakes to Split. Interact to start.','Look for paired pulses on the convoy. A single steady','bar marks the decoy. The second unit unfolds at 01:02.'],cx-704,cy-206)
        text('02   /   TWO WAYS TO DISABLE',cx-704,cy-36,24,GOLD)
        paragraph(['Clean: hit the glowing square during its bright phase.','Overload: hit the orange side panel twice. Smoke can','obscure the next unit. Crouch or break sight to evade.'],cx-704,cy+9)
        text('03   /   REPORT IN',cx-704,cy+178,24,GOLD)
        paragraph(['Move east to Veil for the second view. Beat the 03:06','uplink. Hold interact for 2 s near the mast before 03:30.','Hold interact at a shelf for 3 s to refill your reserve.'],cx-704,cy+221)
        text('FIELD CONTROLS',cx+140,cy-339,43,WHITE,false,true)
        var labels=['Move','Look','Sprint / crouch','Go prone / stand','Aim / fire','Zoom','Reload','Interact','Focus on objective','Pause / field notes','Fullscreen']
        var keys=[app.keys('walk'), 'Mouse',app.keys('sprint')+'  /  '+app.keys('crouch'),app.keys('prone'),'RMB  /  LMB','Wheel  /  1–3',app.keys('reload'),app.keys('use'),app.keys('focus'),'Esc  /  F1','F11']
        for i in labels.size():
            text(labels[i],cx+140,cy-254+i*50,23,MUTE);text(keys[i],cx+494,cy-254+i*50,23,WHITE)
        button('back','Back',cx+147,cy+327,246,65,true);button('credits','Credits',cx+411,cy+327,246,65)
    elif app.mode==app.CREDITS:
        text('CREDITS & SOURCES',cx-698,cy-326,73,WHITE,false,true)
        var i:=0
        for line in FileAccess.get_file_as_string('res://credits.txt').split('\n'):
            text(line,cx-690,cy-252+25*i,19,GOLD if i==0 else WHITE);i+=1
        button('manual','Field notes',cx-690,cy+338,341,65,true)
    else:
        text('SETTINGS',cx-715,cy-337,73,WHITE,false,true)
        text('AIM & ACCESS',cx-710,cy-273,21,GOLD);text('KEY BINDINGS',cx+65,cy-273,21,GOLD)
        for i in app.options.size():
            var k:String=app.options.keys()[i]
            button('opt:'+k,app.options[k]+'     /     '+app.option_label(k),cx-710,cy-259+i*56,644,48)
        var idx:=0
        for k in app.bindings:
            var col:int=idx/5;var row:int=idx%5
            button('bind:'+k,app.bindings[k]+'   ·   '+('Press key' if app.waiting==k else app.keys(k)),cx+65+col*336,cy-243+row*66,321,56);idx+=1
        text(app.note if app.note!='' else 'Select an action, then press a key.',cx+65,cy+153,21,MUTE)
        text(RenderingServer.get_video_adapter_name()+'   /   '+RenderingServer.get_current_rendering_method(),cx+65,cy+200,21,GOLD)
        button('defaults','Restore defaults',cx+65,cy+309,308,62)
        button('back','Save & back',cx+398,cy+309,308,62,true)

func paragraph(lines:Array,x:float,y:float):
    for i in lines.size():text(lines[i],x,y+i*36,24)
func clock_text(seconds:float) -> String:
    var t:=maxi(0,roundi(seconds));return '%02d:%02d'%[t/60,t%60]

func hud(cx:float,cy:float):
    var lens=app.camera;var run=app.run;var c:=Vector2(cx,cy)
    var f:float=lens.optic;var high:bool=app.prefs.contrast
    if f>.01:
        if f>.63:
            var s:=smoothstep(.63,.91,f)
            var centre:Vector2=lens.pupil*size
            var span:float=lens.radius*size.y
            var factor:float=span/(cy*lens.FIELD)
            var opened:float=lens.opening
            var col:=Color(.019,.014,.01,(.98 if high else .84)*s);var width:=2.65 if high else 1.27
            for ax in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
                var side:Vector2=ax.orthogonal()
                var edge:float=cx if ax.x!=0. else cy
                var extent:float=lerpf(minf(lens.iris*size.y*.985,edge),edge,opened)
                stroke(centre+ax*8.*factor,centre+ax*extent,col,width)
                stroke(centre+ax*extent*.765,centre+ax*extent,col,width*(1.82 if high else 1.52))
                for j in range(1,18):
                    if j*42.*factor>=extent*.742:break
                    var d:Vector2=centre+ax*j*42.*factor;var a:float=(7. if j%2==0 else 3.5)*factor
                    stroke(d-side*a,d+side*a,col,width)
            draw_circle(centre,(3.5 if high else 2.36)*factor,Color(.84,.17,.048,s))
            if app.confirm>0:
                for i in 4:
                    var u:=Vector2.RIGHT.rotated(PI*.25+PI*.5*i)
                    stroke(c+u*14,c+u*27,Color(1,.82,.28,app.confirm),3.)
            if f>.93:text(['SCAN','TRACK','INSPECT'][lens.zoom_idx]+'   /   '+str(lens.target_fov)+'°',size.x-165,53.+15.,19,WHITE,true,false,true)
            if f>.93 and app.range_text!='':text(app.range_text,size.x-165,53.+47.,19,GOLD,true,false,true)
    else:
        draw_circle(c,3.8,Color(0,0,0,.44));draw_circle(c,2.4,Color(1.,1.,.91,.9))
    if lens.hitpulse>0.:draw_texture_rect(GRADIENT,Rect2(Vector2.ZERO,size),false,Color(1.,.08,.02,.67*lens.hitpulse))
    if lens.flash>.01 and not lens.reduced:box(0,0,size.x,size.y,Color(1.,.69,.32,lens.flash*.08))
    var top:=45.;var x:=47.;var y:=size.y-57
    if run.t>=0:
        var left:float=(210. if run.complete else 186.)-run.t/60.
        text(clock_text(ceil(left)),x,top+25,34,FIRE if left<30 else WHITE,false,true,true)
        text(('SEND' if run.complete else 'UPLINK')+'   /   %d OF 2 OFFLINE'%app.count_down(),x+88,top+22,17,WHITE,false,false,true)
        var state:=PackedStringArray()
        for i in 2:
            var st:=str(run.state[i]).to_upper()
            if st=='LIVE':st=('OPEN' if run.open_at(i) else 'GUARDED') if run.up(i) else 'FOLDED'
            state.append('R%d  %s'%[i+1,st])
        text('     '.join(state),x,top+54,18,WHITE,false,false,true)
    if f<=.09:
        var aim:Vector3=app.goal()
        var dist:=roundi(aim.distance_to(app.player.position))
        var marker:Vector2=lens.unproject_position(aim+Vector3.UP*1.7)
        if lens.is_position_behind(aim):marker=Vector2(95. if (aim-lens.position).dot(lens.global_basis.x)<0 else size.x-95.,cy)
        marker.x=clampf(marker.x,131,size.x-131);marker.y=clampf(marker.y,181,size.y-189)
        if dist>3:
            var poly:=PackedVector2Array([marker+Vector2(0,-11),marker+Vector2(11,0),marker+Vector2(0,11),marker+Vector2(-11,0),marker+Vector2(0,-11)])
            draw_polyline(poly,BLACK,6.,true);draw_polyline(poly,GOLD,3.,true)
            text(('%s   %d m'%[app.goal_name(),dist]),marker.x,marker.y-23,21,WHITE,true,false,true)
        if run.t>=0 and not run.complete:text('FIND CONVOY   /   '+app.keys('focus'),cx,top+25,18,WHITE,true,false,true)
    if app.fleet.danger>0:
        text('INCOMING   /   CROUCH OR BREAK SIGHT',cx,top+59,22,FIRE,true,false,true)
    if run.t>=0:
        text('%02d  /  %02d   ·   HP %d'%[run.mag,run.reserve,run.hp],size.x-166,y+1,21,WHITE,true,false,true)
        box(size.x-273,y+12,219,2.,SHADE)
        box(size.x-273,y+12,219*run.hp/100.,2.,GOLD)
    var prompt:String=app.prompt()
    if prompt!='':
        var width:float=maxf(350,F.get_string_size(prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x+64)
        text(prompt,cx,y,22,WHITE,true,false,true)
        var bar:float=maxf(run.transmit/float(app.spec.timing.sendHoldTicks),run.refill/float(app.spec.actor.cacheHoldTicks))
        if bar>0:box(cx-width/2,y+5,width*bar,4.,GOLD)
    if app.info_time>0.:text(app.info,cx,y-43,22,GOLD,true,false,true)
    if app.prefs.captions and app.caption_time>0.:text(app.caption,x,y-51,22,WHITE,false,false,true)
    text('F1  NOTES    /    ESC  PAUSE',x,y+1,17,WHITE,false,false,true)
    if app.stats:text('%d fps  ·  %s'%[Engine.get_frames_per_second(),RenderingServer.get_video_adapter_name()],size.x-264,68,20,WHITE,true,false,true)
