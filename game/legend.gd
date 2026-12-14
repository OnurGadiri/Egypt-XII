extends Control
var level
var last_low := false
const DISPLAY=preload("res://Cinzel.ttf")
const BODY=preload("res://Lato.ttf")
const CREAM=Color("fff3d6")
const GOLD=Color("e9c07a")
const DUST=Color("d3c6ae")
const INK=Color("0d191a")
var buttons={}
var hovered=-1

func _ready():
    mouse_filter=Control.MOUSE_FILTER_IGNORE

func shade(rect,axis,stops):
    var corners=PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
    var colors=PackedColorArray([stops[0],stops[axis],stops[1],stops[1-axis]])
    draw_polygon(corners,colors)

func label(pos,words,px=21,color=CREAM,display=false):
    draw_string(DISPLAY if display else BODY,pos,words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func emblem(center):
    for s in [-1,1]:
        for i in 4:
            var p=center+Vector2(5*s,i*5)
            draw_line(p,p+Vector2((27-i*5)*s,-11.),GOLD,1.8,true)
    draw_circle(center+Vector2(0,-8.),6.5,GOLD)
    draw_line(center+Vector2.UP*3,center+Vector2.DOWN*18,GOLD,2.,true)

func chip(rect,code,words,active=false):
    buttons[code]=rect
    var fill=active or code==hovered
    var col=INK if fill else DUST
    if fill:draw_rect(rect,GOLD)
    else:
        draw_rect(rect,Color(.05,.072,.077,.67))
        draw_rect(rect,Color(GOLD,.49),false,1.)
    var w=BODY.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
    label(rect.get_center()+Vector2(-w*.5,6),words,19,col)

func _draw():
    if not level:return
    last_low = level.wants_low()
    buttons.clear()
    var dim=size
    var h=dim.y
    var w=dim.x
    if level.walking:
        shade(Rect2(0,0,w,171),0,[Color(.025,.044,.063,.8),Color(0,0,0,0)])
        label(Vector2(60,56),"R I V E R    C O U R T",16,GOLD)
        label(Vector2(60,98),level.task(),29,CREAM,true)
        shade(Rect2(0,h-119,w,119),0,[Color(0,0,0,0),Color(.018,.03,.041,.86)])
        var keys="WASD   Move    Alt   Run    Shift   Sprint    Space   Jump    Q   Cover    C   Crouch    Ctrl   Hold low    Mouse   Look    Tab   Character    M   Sound    H   Hide"
        if level.transfer.active:
            keys="Q   Cancel move      Mouse   Look"
        elif level.cover.active:
            keys="A / D   Sidestep · Hold at edge to peek      F   Move to cover      Q   Leave      Mouse   Look      Space   Jump out"
            if not level.cover.low:keys+="      C   Crouch"
        var width=BODY.get_string_size(keys,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
        label(Vector2(60,h-37),keys,mini(20,floori(20.*(w-120.)/width)))
        if level.cover.active and not level.transfer.target.is_empty():
            var goal=level.transfer.target.goal+Vector3.UP*1.32
            if not level.cam.is_position_behind(goal):
                var screen=level.cam.unproject_position(goal)
                var at=Vector2(clampf(screen.x,104.,w-104.),clampf(screen.y,162.,h-226.))
                var meters=roundi(level.hero.global_position.distance_to(level.transfer.target.goal))
                var msg="F   %d m" % meters
                draw_line(at+Vector2.DOWN*17,at+Vector2.DOWN*33,GOLD,2.,true)
                draw_circle(at+Vector2.DOWN*34,4.,GOLD)
                draw_rect(Rect2(at-Vector2(49,18),Vector2(98,36)),Color(.025,.04,.045,.9))
                draw_rect(Rect2(at-Vector2(49,18),Vector2(98,36)),GOLD,false,1.4)
                label(at+Vector2(-30,7),msg,20,GOLD)
        elif not level.transfer.active and not level.cover.active and level.delivery<2 and level.cam.is_position_in_frustum(level.destination+Vector3.UP*2.16):
            var point=level.cam.unproject_position(level.destination+Vector3.UP*2.16)
            var diamond=PackedVector2Array([point+Vector2.UP*16,point+Vector2.RIGHT*13,point+Vector2.DOWN*16,point+Vector2.LEFT*13])
            draw_colored_polygon(diamond,Color(.055,.068,.064,.84))
            diamond.append(diamond[0])
            draw_polyline(diamond,GOLD,2.,true)
            draw_circle(point,3.8,GOLD)
        if not level.notice.is_empty():
            var msg=level.notice
            var span=BODY.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
            draw_rect(Rect2(w*.5-span*.5-27,h-167,span+54,52),Color(.02,.035,.039,.84))
            label(Vector2(w*.5-span*.5,h-133),msg,23,GOLD)
        return
    shade(Rect2(0,0,w*.61,h),1,[Color(.018,.036,.045,.974),Color(.013,.027,.032,.0)])
    shade(Rect2(0,0,w*.388,h),1,[Color(.008,.017,.027,.65),Color(.013,.027,.032,.0)])
    shade(Rect2(0,h-176,w,176),0,[Color(0,0,0,0),Color(.01,.019,.025,.85)])
    emblem(Vector2(106,83))
    label(Vector2(164,93),"E G Y P T   XII",28,GOLD,true)
    var y=h*.32
    label(Vector2(76,y),"C H A R A C T E R     /     0 1",16,GOLD)
    label(Vector2(71,y+106),"Hori",100,CREAM,true)
    label(Vector2(77,y+155),"The Wayfarer",30)
    draw_line(Vector2(77,y+184),Vector2(422,y+184),Color(GOLD,.6),1.)
    draw_colored_polygon(PackedVector2Array([Vector2(77,y+179),Vector2(82,y+184),Vector2(77,y+189),Vector2(72,y+184)]),GOLD)
    var desc=[["C    Crouch or stand", "Ctrl    Hold to stay low"],["Space    Change pace", "C    Stand or move in a crouch"],["A stitched mantle, waxed leather", "boots and a compact satchel."]][level.view]
    for i in 2:label(Vector2(77,y+229+32*i),desc[i],23,DUST)
    for i in 3:
        chip(Rect2(77+i*157,h-253,149,46),KEY_1+i,str(i+1)+"    "+level.looks[i],i==level.view)
    chip(Rect2(77,h-195,231,46),KEY_SPACE,"Space    /    "+("Crouch" if level.wants_low() and level.pose==0 else level.modes[level.pose]))
    chip(Rect2(316,h-195,224,46),KEY_L,"L    /    "+level.court.hours[level.court.period])
    chip(Rect2(77,h-131,463,61),KEY_ENTER,"ENTER      Walk the river court     ›",true)
    label(Vector2(w-470,h-40),"Drag to turn      Scroll to zoom      H   Hide UI",19,CREAM)

func _input(event):
    if not level or level.walking or not visible:return
    if event is InputEventMouseMotion or event is InputEventMouseButton:
        var hit=-1
        for k in buttons:
            if buttons[k].has_point(event.position):hit=k
        if hit!=hovered:
            hovered=hit
            queue_redraw()
        if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and hit!=-1:
            level.action(hit)
            get_viewport().set_input_as_handled()
