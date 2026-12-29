' StanArt's sign-off and clock, run: the compiled component script with its nodes and the clock stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function lit() as integer
    count = 0
    for each block in m.blocks.items
        if instr(1, block.uri, "block-on") > 0
            count = count + 1
        end if
    end for
    return count
end function

sub frame(shown as boolean, width as integer)
    m.top.visible = shown
    m.top.width = width
    onFrame()
end sub

' A node that keeps what is observed on it.
function fakeNode() as object
    return { observed: {}, text: "", observeField: sub(field, handler)
            m.observed[field] = handler
        end sub, observeFieldScoped: sub(field, handler)
            m.observed[field] = handler
        end sub }
end function

sub main()
    m.total = 0
    m.failed = 0
    m.top = fakeNode()
    m.top.nodes = { signOff: fakeNode(), clock: fakeNode(), clockTick: fakeNode(), blocks: fakeNode(), blockTick: fakeNode(), figure: fakeNode(), stan: fakeNode(), sway: fakeNode(), stanPath: fakeNode(), stanTurn: fakeNode(), stanSquash: fakeNode(), fizz: fakeNode(), face: fakeNode(), limbs: fakeNode(), aerial: fakeNode(), static: fakeNode(), staticTick: fakeNode(), sparkle: fakeNode(), smoke: fakeNode(), zs: fakeNode(), drift: fakeNode(), twinkle: fakeNode(), question: fakeNode(), ask: fakeNode(), questionPath: fakeNode(), questionSize: fakeNode() }
    for each name in ["spark0", "spark1", "spark2", "spark3", "puff0", "puff1", "puff2"]
        m.top.nodes[name] = fakeNode()
        for each part in ["Path", "Size", "Fade"]
            m.top.nodes[name + part] = fakeNode()
        end for
    end for
    for i = 0 to 4
        m.top.nodes["star" + i.toStr()] = fakeNode()
        m.top.nodes["star" + i.toStr() + "Fade"] = fakeNode()
    end for
    for i = 0 to 2
        m.top.nodes["z" + i.toStr()] = fakeNode()
        for each part in ["Path", "Size", "Fade"]
            m.top.nodes["z" + i.toStr() + part] = fakeNode()
        end for
    end for
    m.top.findNode = function(id)
        return m.nodes[id]
    end function
    init()
    check("showing and resizing redraw the corner, and the tick reads the time", m.top.observed["visible"] = "onFrame" and m.top.observed["width"] = "onFrame" and m.clockTick.observed["fire"] = "showTime" and m.signOff.text = "StationBreak")
    m.top = { visible: false, width: 0, art: "" }
    m.signOff = { visible: false }
    m.clock = { visible: false, text: "" }
    m.clockTick = { control: "" }
    m.blocks = { visible: false, items: [], getChild: function(i)
            return m.items[i]
        end function }
    for i = 0 to 6
        m.blocks.items.push({ uri: "" })
    end for
    m.blockTick = { control: "" }
    m.figure = { visible: false }
    m.stan = { uri: "" }
    m.sway = { control: "" }
    m.fizz = { visible: false }
    m.face = { visible: false, items: [{}, {}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.limbs = { visible: false, items: [{}, {}, {}, {}, {}, {}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.aerial = { visible: false, items: [{}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.static = { visible: false, opacity: 0, items: [{}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.staticTick = { control: "" }
    m.sparkle = { control: "" }
    m.smoke = { control: "" }
    m.question = { visible: false }
    m.ask = { control: "" }
    m.zs = { visible: false }
    m.drift = { control: "" }
    m.twinkle = { control: "" }
    m.now = { log: [], mark: sub()
            m.log.push("mark")
        end sub, toLocalTime: sub()
            m.log.push("local")
        end sub, asTimeStringLoc: function(format as string) as string
            m.log.push(format)
            return "11:25 pm"
        end function }
    frame(true, 1920)
    check("the full screen has the sign-off and the time", m.signOff.visible and m.clock.visible and m.clock.text = "11:25 pm" and m.clockTick.control = "start")
    showTime()
    check("each reading is marked afresh before it is made local", m.now.log.join(",") = "mark,local,short,mark,local,short")
    frame(true, 640)
    check("the guide's corner window has neither, and the clock stops", not m.signOff.visible and not m.clock.visible and m.clockTick.control = "stop")
    m.top.art = "tuning"
    frame(true, 1920)
    check("the standby picture starts with seven empty blocks", m.blocks.visible and m.blockTick.control = "start" and lit() = 0)
    check("his screen starts full of static", m.static.visible and m.static.opacity = 1 and m.staticTick.control = "start" and m.static.items[0].uri = "pkg:/images/stan/static0.png")
    onStaticTick()
    check("a tick shows the next frame", m.static.items[1].visible and not m.static.items[0].visible)
    check("then clears until the picture is lost again", abs(StanStatic("tuning", 1.5) - 0.5) < 0.001 and StanStatic("tuning", 2.5) = 0 and StanStatic("tuning", 5.0) = 1)
    check("shrugging he flickers late in six seconds, in trouble twice in 3.2", StanStatic("no-signal", 1) = 0 and StanStatic("no-signal", 5.5) > 0 and StanStatic("difficulties", 0.1) > 0 and StanStatic("difficulties", 1.45) = 0.5 and StanStatic("difficulties", 1) = 0)
    check("Stan is over it, bobbing", m.figure.visible and m.stan.uri = "pkg:/images/stan/tuning-stan.png" and m.sway.control = "start" and abs(m.sway.duration - 2.0944) < 0.001)
    check("his aerial is over him from the start", m.aerial.visible and m.aerial.items[3].uri = "pkg:/images/stan/aerial3.png" and m.aerial.items[0].visible and not m.aerial.items[1].visible)
    m.staticStep = 3
    drawStatic()
    check("and jiggles in the static", m.aerial.items[1].visible and not m.aerial.items[0].visible)
    m.staticStep = 35
    drawStatic()
    check("but is still on a clear screen", m.aerial.items[0].visible and not m.aerial.items[1].visible)
    m.staticStep = 1
    drawStatic()
    check("working the aerial, his picture's own face shows", m.face.visible and not m.face.items[0].visible and m.face.items[0].uri = "pkg:/images/stan/face-tuning0.png")
    m.staticStep = 40
    drawStatic()
    check("then he looks out at you for a bit of the loop", m.face.items[0].visible and StanLook("tuning", 2.2) = -1 and StanLook("tuning", 3.6) = -1 and StanLook("tuning", 8.0) = 0)
    check("with no signal his eyes go side to side", StanLook("no-signal", 0) = 2 and StanLook("no-signal", 1.428) = 4 and StanLook("no-signal", 4.284) = 0 and StanLook("difficulties", 1) = -1)
    onBlockTick()
    onBlockTick()
    check("a tick lights the next block", lit() = 2 and m.blocks.items[1].uri = "pkg:/images/stan/block-on.png")
    onFrame()
    check("a redraw while it shows does not restart the count", lit() = 2)
    for i = 1 to 7
        onBlockTick()
    end for
    check("all seven hold", lit() = 7)
    onBlockTick()
    check("and it starts again", lit() = 0)
    m.top.art = "off-air"
    onFrame()
    check("another picture has no blocks", not m.blocks.visible and m.blockTick.control = "stop")
    check("he changes with the picture, and its movement", m.stan.uri = "pkg:/images/stan/off-air-stan.png" and abs(m.sway.duration - 4.1888) < 0.001 and m.stan.scaleRotateCenter[1] = 606)
    check("nor any static", not m.static.visible and m.staticTick.control = "stop")
    check("or another face", not m.face.visible)
    m.top.art = "no-signal"
    onFrame()
    check("no signal loads all five looks and shows the middle one", m.face.visible and m.face.items[4].uri = "pkg:/images/stan/face-no-signal4.png" and m.face.items[2].visible and not m.face.items[0].visible)
    check("a sleeper has no sparks or smoke", not m.fizz.visible and m.sparkle.control = "stop" and m.smoke.control = "stop")
    m.top.art = "no-signal"
    onFrame()
    bob = StanQuestion()
    check("with no signal the question mark bobs over him", m.question.visible and m.ask.control = "start" and abs(bob.places[3][1] - 178.9) < 0.1 and abs(bob.places[9][1] - 165.1) < 0.1 and abs(bob.scales[3][0] - 1.05) < 0.001)
    check("shrugging, his arms are their own pictures", m.limbs.visible and m.limbs.items[5].uri = "pkg:/images/stan/shrug-right2.png" and m.limbs.items[3].translation[0] = 600 and m.limbs.items[1].visible and not m.limbs.items[7].visible)
    m.staticStep = 10
    drawStatic()
    check("and rise and fall", m.limbs.items[2].visible and m.limbs.items[5].visible and not m.limbs.items[1].visible)
    m.top.art = "difficulties"
    onFrame()
    check("and no other picture has it", not m.question.visible and m.ask.control = "stop")
    check("in trouble the static is turned with him", m.static.items[0].uri = "pkg:/images/stan/static-tilt0.png" and m.static.items[3].translation[0] = 224)
    check("his arms and leg start mid swing", m.limbs.visible and m.limbs.items[8].uri = "pkg:/images/stan/kick2.png" and m.limbs.items[1].visible and m.limbs.items[4].visible and m.limbs.items[7].visible and not m.limbs.items[0].visible)
    m.staticStep = 4
    drawStatic()
    check("then both arms go up and the leg with them", m.limbs.items[2].visible and m.limbs.items[5].visible and m.limbs.items[8].visible and not m.limbs.items[1].visible)
    check("in trouble the sparks twinkle and the smoke rises", m.fizz.visible and m.sparkle.control = "start" and m.smoke.control = "start")
    puff = StanPuff(1)
    check("a puff thins to nothing, then starts again at once", puff.keys.count() = 14 and puff.fades[8] = 0 and abs(puff.fades[9] - 0.5) < 0.001 and puff.keys[9] > puff.keys[8])
    first = StanPuff(0)
    check("the first ends the loop thinned out", first.keys.count() = 13 and first.fades[12] = 0 and abs(first.fades[0] - 0.5) < 0.001)
    m.top.art = "off-air"
    onFrame()
    check("off air he has no limbs to swing", not m.limbs.visible)
    check("nor an aerial laid over him", not m.aerial.visible)
    check("off air the Zs drift", m.zs.visible and m.drift.control = "start")
    check("and the stars twinkle", m.twinkle.control = "start")
    frame(true, 640)
    check("in the corner window too, shrunk with the picture", m.zs.visible and abs(m.zs.scale[0] - 0.3333) < 0.001)
    frame(false, 1920)
    check("hidden, they stop", not m.zs.visible and m.drift.control = "stop" and m.twinkle.control = "stop")
    check("Stan stops too", not m.figure.visible and m.sway.control = "stop")
    breath = StanSway("off-air")
    check("a sleeper grows as he breathes and stays on his shadow", abs(breath.scales[15][1] - 1.014) < 0.0001 and abs(breath.places[15][1] + 0.014 * 230) < 0.001)
    shake = StanSway("difficulties")
    check("in trouble he rocks 2.5 degrees and shakes, ending where he began", abs(shake.turns[15] + 0.04363) < 0.0001 and abs(shake.places[3][0] - 151.5) < 0.001 and abs(shake.places[60][0] - shake.places[0][0]) < 0.001)
    f = StanStarFade(0)
    check("a star's fade starts and ends alike, within Fire's range", abs(f.values[0] - 0.55) < 0.001 and abs(f.values[12] - f.values[0]) < 0.001 and abs(f.values[3] - 1) < 0.001 and abs(f.values[9] - 0.1) < 0.001)
    z = StanOffAirZ(0)
    check("they start by the sleeper's head, turned with him", abs(z.places[0][0] - 766.2) < 1 and abs(z.places[0][1] - 317.3) < 1)
    m.top.art = "tuning"
    frame(true, 640)
    check("nor has the guide's corner window", not m.blocks.visible)
    frame(false, 1920)
    check("hidden, it stays stopped", not m.clock.visible and m.clockTick.control = "stop")
    first = StanSpark(0)
    check("the first spark starts at its place, at Fire's size", abs(first.places[0][0] + 0.05) < 0.1 and abs(first.places[0][1] - 321) < 0.1 and abs(first.scales[0][0] - 0.731) < 0.001)
    rising = StanPuff(0)
    check("the first puff starts off his ear, small", abs(rising.places[0][0] - 470.2) < 0.1 and abs(rising.places[0][1] - 143.4) < 0.1 and abs(rising.scales[0][0] - 0.3969) < 0.001)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
