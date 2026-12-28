' Headless tests of StanArtHost.bs, the compiled component script with its nodes stood in for: when a doze starts, what wakes him, and that a hidden host runs no timer.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub reset()
    m.keyIdle = 0
    m.cueAge = 0
    m.cue = ""
    m.top = { visible: true, cue: "" }
    m.host = { visible: false }
    m.figure = { uri: "" }
    m.bubble = { visible: false }
    m.tail = { visible: false }
    m.line = { visible: false, boundingRect: function()
            return { width: 100 }
        end function }
    m.dozeTimer = { control: "" }
    m.motion = { control: "", state: "" }
    m.after = invalid
    m.lids = { visible: false }
    m.blinkTimer = { control: "", duration: 0 }
    m.blinking = false
    m.mouth = { uri: "", visible: false }
    m.talkTimer = { control: "" }
    m.eyes = { visible: false, items: [{}, {}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.glanceTimer = { control: "" }
    m.arms = { visible: false, items: [{}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.aerial = { visible: false, items: [{}, {}, {}, {}], getChild: function(i)
            return m.items[i]
        end function }
    m.glancing = ""
    m.glanceTicks = 0
    m.said = ""
    m.talkTicks = 0
    m.before = { uri: "" }
    m.change = { control: "" }
    m.pop = { control: "" }
    m.zs = { visible: false }
    m.breath = { control: "" }
    m.drift = { control: "" }
    m.snoring = false
    m.path = {}
    m.moving = ""
    ' The stand-ins read the test's own clocks: `idle` and `age` are set on them by at().
    m.device = { idle: 0, TimeSinceLastKeypress: function()
            return m.idle
        end function }
    m.sinceCue = { age: 0, TotalSeconds: function()
            return m.age
        end function, Mark: sub()
            m.age = 0
        end sub }
end sub

sub at(keyIdle as integer, cueAge as integer)
    m.device.idle = keyIdle
    m.sinceCue.age = cueAge
    onDozeTick()
end sub

sub say(cue as string)
    m.top.cue = cue
    onCue()
end sub

function asleep() as boolean
    return m.figure.uri = "pkg:/images/art/stan-asleep.png" and not m.bubble.visible
end function

sub main()
    m.total = 0
    m.failed = 0

    reset()
    say("serverIdle")
    check("awake he bobs, for as long as he shows", m.motion.control = "start" and m.motion.repeat and m.path.keyValue.count() = 9 and m.path.keyValue[2][1] > 645 and m.path.keyValue[6][1] < 645 and m.path.keyValue[0][1] = 645)
    m.motion.control = "running"
    say("serverIdle")
    check("the same cue again does not restart it", m.motion.control = "running")
    at(60, 60)
    check("asleep he is still, in his place", m.motion.control = "stop" and m.figure.translation[1] = 645)
    at(0, 100)
    check("a key starts him again", m.motion.control = "start")
    say("serverFound")
    check("content, he hops once, upward", not m.motion.repeat and m.path.keyValue[4][1] < 636)
    check("his hop is over by 0.3 s of the 0.6", m.motion.duration = 0.6 and m.path.key[8] = 0.5 and m.path.key[9] = 1 and m.path.keyValue[9][1] = 645)
    m.motion.state = "running"
    onMotionState()
    check("a late end of an earlier movement leaves the hop running", not m.motion.repeat)
    m.motion.state = "stopped"
    onMotionState()
    check("after the hop he bobs as at rest", m.motion.repeat and m.motion.control = "start" and m.path.keyValue.count() = 9 and m.path.keyValue[2][1] > 645)
    say("librariesIn")
    check("the cheer keeps bouncing", m.motion.repeat and m.path.keyValue[4][1] < 639 and m.path.keyValue[8][1] > 644)
    m.top.visible = false
    onShown()
    check("hidden, he stops", m.motion.control = "stop" and m.moving = "")

    reset()
    say("serverIdle")
    check("awake there are no Zs", not m.zs.visible and m.drift.control = "")
    at(60, 60)
    check("asleep he breathes and his Zs drift", m.zs.visible and m.drift.control = "start" and m.breath.control = "start")
    at(0, 100)
    check("waking clears them, at his full height", not m.zs.visible and m.drift.control = "stop" and m.breath.control = "stop" and m.figure.scale[1] = 1)
    at(120, 120)
    m.top.visible = false
    onShown()
    check("hidden, a sleeper is still", m.drift.control = "stop" and not m.zs.visible)

    ' The paths themselves: in order, no key twice, and no slide back down when a Z starts over.
    for i = 0 to 2
        z = StanZ(i)
        ok = z.keys[0] = 0 and z.keys[z.keys.count() - 1] = 1 and z.places.count() = z.keys.count() and z.scales.count() = z.keys.count() and z.fades.count() = z.keys.count()
        for k = 1 to z.keys.count() - 1
            if z.keys[k] <= z.keys[k - 1] then ok = false
            if z.places[k][1] > z.places[k - 1][1] and z.keys[k] - z.keys[k - 1] > 0.001 then ok = false
        end for
        check("Z " + i.toStr() + " rises through one drift", ok)
    end for
    b = StanBreath()
    check("a breath starts and ends at rest", abs(b.scales[0][1] - 1) < 0.001 and abs(b.scales[8][1] - 1) < 0.001 and abs(b.scales[2][1] - 1.014) < 0.001)

    reset()
    say("serverIdle")
    check("his first picture fades from nothing", m.change.control = "")
    say("serverFailed")
    check("a new mood fades from the old picture", m.change.control = "start" and m.before.uri = "pkg:/images/art/stan-awake.png")
    m.change.control = ""
    say("serverFailed")
    check("the same picture does not fade", m.change.control = "")

    reset()
    say("serverIdle")
    check("a new line starts him talking", m.talkTimer.control = "start" and m.mouth.uri = "pkg:/images/art/stan-awake-talk.png")
    onTalk()
    check("his mouth opens", m.mouth.visible)
    onTalk()
    check("and closes", not m.mouth.visible)
    for i = 3 to 12
        onTalk()
    end for
    check("after 1.2 s he stops", m.talkTimer.control = "stop" and not m.mouth.visible)
    m.pop.control = ""
    m.talkTimer.control = ""
    say("serverIdle")
    check("the same line again does not pop", m.pop.control = "")
    check("the same line again says nothing", m.talkTimer.control = "")
    m.talkTimer.control = ""
    say("serverTesting")
    check("a new line pops in, busy or not", m.pop.control = "start")
    check("busy with the aerial he does not talk", m.talkTimer.control <> "start")
    say("serverFailed")
    onTalk()
    m.top.visible = false
    onShown()
    check("hidden, he hushes", m.talkTimer.control = "stop" and not m.mouth.visible)

    reset()
    say("serverIdle")
    check("awake, a blink is due", m.blinkTimer.control = "start" and m.blinkTimer.duration > 3 and not m.lids.visible)
    onBlink()
    check("his eyes shut for a moment", m.lids.visible and m.blinkTimer.duration < 0.2)
    onBlink()
    check("and open again until the next", not m.lids.visible and m.blinkTimer.duration > 3)
    onBlink()
    at(60, 60)
    check("asleep he does not blink, and open lids are cleared", m.blinkTimer.control = "stop" and not m.lids.visible)

    reset()
    say("serverIdle")
    check("a cue shows him awake and starts the timer", not asleep() and m.dozeTimer.control = "start")
    at(59, 59)
    check("awake at 59 s", not asleep())
    at(60, 60)
    check("asleep at 60 s", asleep())
    at(0, 100)
    check("a key wakes him", not asleep() and m.bubble.visible)

    at(100, 100)
    say("serverTesting")
    say("serverFailed")
    check("a new cue wakes him though no key was pressed", not asleep())

    at(100, 100)
    say("")
    check("no cue stops the timer", m.dozeTimer.control = "stop" and not m.host.visible)
    say("serverFailed")
    check("the same cue after none does not wake him", asleep())

    m.top.visible = false
    onShown()
    check("a hidden host runs no timer", m.dozeTimer.control = "stop")
    say("serverFound")
    check("nor does a cue set while hidden", m.dozeTimer.control = "stop")
    m.figure.uri = ""
    m.top.visible = true
    onShown()
    check("shown again it redraws at once and runs", m.figure.uri = "pkg:/images/art/stan-content.png" and m.dozeTimer.control = "start")

    reset()
    say("serverFailed")
    check("lost, his arms are the shrug's", m.arms.visible and m.arms.items[1].uri = "pkg:/images/art/stan-lost-shrug1.png")
    check("lost, his eyes start in the middle", m.eyes.visible and m.glanceTimer.control = "start" and m.eyes.items[2].visible and not m.eyes.items[0].visible)
    for k = 1 to 14
        onGlance()
    end for
    check("his arms move with the shrug", m.arms.items[0].visible = false)
    check("and go to the right", m.eyes.items[4].visible and not m.eyes.items[2].visible)
    say("serverFailed")
    check("a redraw leaves them there", m.glanceTicks = 14)
    at(60, 60)
    check("asleep, no eyes are laid over him", not m.eyes.visible and m.glanceTimer.control = "stop")
    at(0, 100)
    say("serverIdle")
    check("nor in another mood", not m.eyes.visible)

    reset()
    say("librariesIn")
    check("cheering, he starts in the middle of the wave", m.arms.visible and not m.eyes.visible and not m.arms.items[0].visible and not m.arms.items[1].visible)
    for k = 1 to 2
        onGlance()
    end for
    check("then his arms go up", m.arms.items[1].visible and not m.arms.items[0].visible)
    for k = 1 to 4
        onGlance()
    end for
    check("and down", m.arms.items[0].visible and not m.arms.items[1].visible)
    say("serverIdle")
    check("another mood stops the wave", not m.arms.visible and m.glanceTimer.control = "stop")

    reset()
    say("serverTesting")
    check("busy, he holds the aerial still to start", m.aerial.visible and m.aerial.items[0].visible and not m.aerial.items[1].visible)
    for k = 1 to 2
        onGlance()
    end for
    check("then jiggles it", m.aerial.items[1].visible and not m.aerial.items[0].visible)
    check("four pictures a swing", StanAerial(0) = 0 and StanAerial(0.2) = 1 and StanAerial(0.4) = 2 and StanAerial(0.6) = 3 and StanAerial(0.71) = 0)
    say("serverIdle")
    check("another mood puts it down", not m.aerial.visible)

    reset()
    say("serverFailed")
    for k = 1 to 7
        onGlance()
    end for
    check("at the top of the shrug the higher arms show", m.arms.items[1].visible and not m.arms.items[0].visible)
    say("librariesIn")
    check("cheering, the arms are the wave's", m.arms.items[0].uri = "pkg:/images/art/stan-cheer-wave0.png")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
