import Foundation
import CoreAudio
@main struct Tests {
    static func main()throws {
        let key="local.Detent.Tests.\(UUID())", defaults=UserDefaults(suiteName:key)!
        defer { defaults.removePersistentDomain(forName:key) }
        let settings=Settings(defaults), clock=Clock(), midi=FakeMIDI(), audio=FakeAudio()
        let b=try Bridge(midi:midi,audio:audio,settings:settings,now:{clock.time},startTimer:false)
        assert(b.synchronized && !b.enabled && midi.writes.isEmpty)
        try b.enable(); assert(b.enabled && audio.gate && audio.normal==2 && settings.wanted)
        audio.scalar=VolumeRange().scalar(-20); b.tick()
        assert(midi.state[3]?[12] == -200)
        midi.hardware(3,12,-150); assert(abs(audio.scalar-VolumeRange().scalar(-15))<0.0001)
        // Unrelated MIDI topology changes do not disturb the route.
        b.topologyChanged(); assert(b.enabled)
        // Device IDs may change across unplug/replug; match persistent UIDs, not old IDs.
        midi.present=false; audio.available=false; b.topologyChanged()
        assert(!b.enabled && b.wanted && !audio.gate)
        clock.time += 4; b.tick(); assert(!b.enabled)
        midi.present=true; audio.available=true; audio.deviceID=11; clock.time += 4; b.tick()
        assert(b.enabled && audio.normal==2 && midi.state[3]?[12] == -150)
        b.willSleep(); assert(!audio.gate && b.wanted)
        clock.time += 120; b.tick(); assert(!b.enabled)
        b.didWake(); b.tick(); assert(b.enabled)
        // Setting a ceiling only lowers hardware volume, never raises it.
        try b.setRange(VolumeRange(minimum:-60,maximum:-25)); assert(midi.state[3]?[12] == -250)
        clock.time += 1; b.tick(); assert(audio.gate)
        midi.hardware(3,12,-100); assert(midi.state[3]?[12] == -250)
        midi.hardware(3,12,-900); assert(audio.scalar>0 && midi.state[3]?[12] == -900)
        try b.setMuted(true); b.tick(); assert(midi.state[3]?[15] == 1 && midi.state[3]?[12] == -900)
        try b.setMuted(false); b.tick(); assert(midi.state[3]?[15] == 0 && midi.state[3]?[12] == -900)
        // User switching to another output cancels restoration.
        audio.normal=3; b.tick(); assert(!b.enabled && !b.wanted && audio.normal==3)
        try b.enable(); b.willSleep(); audio.normal=3; b.didWake(); b.tick(); assert(!b.enabled && !b.wanted && audio.normal==3)
        try b.enable(); b.select(channel:6); assert(b.enabled && b.channel==6 && midi.state[6]?[12] == -300)
        b.shutdown(); assert(settings.wanted && audio.normal==3)
        let b2=try Bridge(midi:midi,audio:audio,settings:settings,now:{clock.time},startTimer:false)
        b2.tick(); assert(b2.enabled && b2.channel==6)
        b2.disable(); assert(!settings.wanted)
        // Missing acknowledgement is a failure; never keep renewing a stale gain lease.
        try b2.enable(); midi.acknowledge=false; audio.scalar=0.4; b2.tick()
        clock.time+=2.6; b2.tick(); assert(!b2.wanted && !audio.gate)
        assert(!VolumeRange(minimum:-10,maximum:-12).valid)
        assert(!VolumeRange(minimum:.nan,maximum:0).valid)
        // A quiet connected DAC stays synchronized via read-only polling.
        midi.acknowledge=true;b2.disable();try b2.requestSettings();try b2.enable()
        for _ in 0..<600 { clock.time += 0.5;b2.tick();assert(b2.enabled && b2.synchronized && audio.gate) }
        // A failure remains visible even after healthy state packets return.
        midi.acknowledge=false;audio.scalar=0.35;b2.tick();clock.time += 2.6;b2.tick()
        assert(b2.failureMessage != nil)
        midi.acknowledge=true;midi.snapshot();assert(b2.failureMessage != nil && b2.controlSummary.contains("需要處理"))
        b2.disable();assert(b2.failureMessage == nil)
        // Range failures must stop renewal and retain the last accepted mapping.
        for volumeFailure in [false,true] {
            b2.disable();try b2.enable()
            let saved=b2.range
            audio.failRange = !volumeFailure;audio.failVolume=volumeFailure
            do { try b2.setRange(VolumeRange(minimum:-80,maximum:-60));assertionFailure("expected failure") } catch {}
            assert(!b2.enabled && !b2.wanted && !audio.gate && b2.range==saved && b2.failureMessage != nil)
            audio.failRange=false;audio.failVolume=false
            for _ in 0..<8 {clock.time += 0.5;b2.tick();assert(!audio.gate && !b2.enabled)}
        }
        // Asynchronous HAL errors must reach the UI and release the route.
        try b2.enable();audio.playbackError=true;clock.time += 1.1;b2.tick()
        assert(!b2.enabled && !b2.wanted && !audio.gate && b2.failureMessage != nil)
        audio.playbackError=false;try b2.enable();clock.time += 1.1;b2.tick();assert(b2.enabled && audio.gate)
        // Off-grid ceilings snap to the DAC's 0.1 dB grid instead of clamp-looping above the ceiling.
        b2.disable();midi.hardware(6,12,-100);try b2.setRange(VolumeRange(minimum:-80,maximum:-20.04))
        assert(b2.range.maximum == -20.0 && Settings(defaults).range(6).maximum == -20.0)
        defaults.set(-20.04,forKey:"maximum.6");assert(b2.range.maximum == -20.0)
        let sendsBefore=midi.writes.count;try b2.enable()
        assert(b2.enabled && midi.state[6]?[12] == -200 && midi.writes.count-sendsBefore < 6)
        // A continuous volume drag with acknowledgements in flight keeps renewing the lease.
        midi.acknowledge=false;clock.time += 1;b2.tick();audio.configurations.removeAll()
        for step in 1...40 { audio.scalar=0.5+Float(step)/200;clock.time += 0.05;b2.tick() }
        assert(b2.enabled && audio.configurations.filter { $0=="bridgeReady=1" }.count >= 4)
        // Unmuting still closes the gate until the DAC confirms.
        midi.acknowledge=true;midi.snapshot();audio.mute=true;b2.tick();midi.acknowledge=false;audio.configurations.removeAll()
        audio.mute=false;b2.tick();clock.time += 0.5;b2.tick()
        assert(!audio.gate && !audio.configurations.contains("bridgeReady=1"))
        midi.acknowledge=true;midi.snapshot();clock.time += 0.5;b2.tick();assert(audio.gate)
        // Balance survives syncing, and the louder side sets the DAC level.
        do {
            let suite="local.Detent.BalanceTests.\(UUID())",balanceDefaults=UserDefaults(suiteName:suite)!
            defer { balanceDefaults.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            let bb=try Bridge(midi:m,audio:a,settings:Settings(balanceDefaults),now:{t.time},startTimer:false)
            try bb.enable()
            a.scalar=0.6;a.rightScalar=0.3;t.time += 0.1;bb.tick()
            assert(m.state[3]?[12] == Int((VolumeRange().decibels(0.6)*10).rounded()) && a.rightScalar == 0.3)
            m.hardware(3,12,-200)
            let s=VolumeRange().scalar(-20)
            assert(abs(a.scalar-s)<0.0001 && abs((a.rightScalar ?? 0)-s/2)<0.0001)
            // Full balance to one side is a level, not mute.
            a.scalar=0.7;a.rightScalar=0;t.time += 0.1;bb.tick();assert(m.state[3]?[15] == 0)
        }
        print("PASS: left/right balance is preserved through sync and full balance does not mute")
        // The IEM jack flag arrives on the Line Out address and follows plugging.
        do {
            let m=FakeMIDI(),t=Clock(),suite="local.Detent.JackTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let jb=try Bridge(midi:m,audio:FakeAudio(),settings:Settings(d),now:{t.time},startTimer:false)
            assert(jb.iemPlugged == nil)
            m.hardware(3,2,1);assert(jb.iemPlugged == true)
            m.hardware(3,2,0);assert(jb.iemPlugged == false)
        }
        print("PASS: IEM jack state is read from the Line Out address")
        // Empty EQ presets are flagged on address 13, index 1 (as the hardware sends them), not index 2.
        do {
            let m=FakeMIDI(),t=Clock(),suite="local.Detent.PresetTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let pb=try Bridge(midi:m,audio:FakeAudio(),settings:Settings(d),now:{t.time},startTimer:false)
            m.hardware(13,1,15);m.hardware(13,1,31);m.hardware(13,1,2<<4)
            assert(pb.emptyPresets == [1,2])
            do { try pb.selectPreset(1);assertionFailure("selected an empty preset") } catch {}
            m.hardware(13,1,0);assert(pb.emptyPresets == [2])
        }
        print("PASS: empty DAC EQ presets are recognized and cannot be selected")
        // Saving to a DAC preset writes the buffers, commits with the flag word, and is verified by reading back.
        do {
            let m=FakeMIDI(),t=Clock(),suite="local.Detent.PresetSaveTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let eq:[Int:Int]=[2:1,3:1,4:0,5:100,6:5,7:0,8:500,9:10,10:0,11:1000,12:10,13:0,14:5000,15:10,16:1,17:0,18:10000,19:10,20:1,21:-2,22:85,23:9,24:0,25:6500,26:7,27:0,28:0]
            m.state[3]?[11]=0;m.state[4]=eq;m.state[5]=eq
            let sb=try Bridge(midi:m,audio:FakeAudio(),settings:Settings(d),now:{t.time},startTimer:false)
            for _ in 0..<30 { t.time += 0.2;sb.tick() }
            assert(sb.presetNames.count == 20 && sb.emptyPresets.count == 20)
            let state=EQTemplate.all.first { $0.presetName == "Vocals Fwd" }!.applied(to:sb.eqState!)
            let liveBefore=m.state[4]
            do { try sb.savePreset(3,name:"日本語",state:state);assertionFailure("accepted a non-ASCII name") } catch {}
            try sb.savePreset(3,name:"Vocals Fwd",state:state)
            assert(sb.presetWrite == .verifying(3) && m.state[4] == liveBefore) // The live EQ is untouched.
            for _ in 0..<10 { t.time += 0.2;sb.tick() }
            assert(sb.presetWrite == .saved(3) && !sb.emptyPresets.contains(3) && sb.presetNames[3] == "Vocals Fwd")
            assert(m.presets[3]?[13*32+4] == -4 && m.presets[3]?[13*32+5] == 120) // Band 1: -2.0 dB at 120 Hz.
            // A preset selected on any output cannot be replaced: the DAC would rewrite that output's live EQ.
            m.hardware(10,28,4);let writesBefore=m.writes.count
            do { try sb.savePreset(3,name:"Again",state:state);assertionFailure("replaced a preset in use") } catch {}
            assert(m.writes.count == writesBefore && sb.outputsUsingPreset(3) == ["IEM"]);m.hardware(10,28,0)
            // The loaded preset is shown by number and name; an empty slot the DAC points at reads as manual.
            m.hardware(4,28,4);assert(sb.loadedPreset == 3 && sb.loadedPresetTitle.hasSuffix("3. Vocals Fwd"))
            m.hardware(4,28,6);assert(sb.loadedPreset == nil && sb.selectedPreset == 6)
            m.hardware(4,28,1);assert(sb.loadedPreset == nil && sb.loadedPresetTitle == L("暫存", "Temp"))
            // A preset that reads back differently is reported, not claimed as saved.
            m.corruptPresets=true;try sb.savePreset(4,name:"Bad",state:state)
            for _ in 0..<30 { t.time += 0.2;sb.tick() }
            if case .failed(4,_)? = sb.presetWrite {} else { assertionFailure("mismatch not reported: \(String(describing:sb.presetWrite))") }
        }
        print("PASS: saving a DAC EQ preset commits with the flag word, leaves the live EQ alone, and is verified by read-back")
        // Below the slider floor, steps move from the real level instead of jumping to the floor.
        do {
            let suite="local.Detent.FloorTests.\(UUID())",floorDefaults=UserDefaults(suiteName:suite)!
            defer { floorDefaults.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            m.state[3]?[12] = -1000
            let fb=try Bridge(midi:m,audio:a,settings:Settings(floorDefaults),now:{t.time},startTimer:false)
            try fb.setRange(VolumeRange(minimum:-60,maximum:0));try fb.enable()
            a.scalar += 0.0625;t.time += 0.1;fb.tick()
            assert((-965...(-960)).contains(m.state[3]?[12] ?? 0) && a.scalar<0.001)
            let before=m.state[3]?[12] ?? 0;try fb.setVolume(-59.5);assert(m.state[3]?[12] == before+5)
            fb.disable();try fb.setVolume(-60.5);assert(m.state[3]?[12] == before)
            try fb.enable();m.hardware(3,12,-605);a.scalar += 0.0625;t.time += 0.1;fb.tick()
            assert((-570...(-565)).contains(m.state[3]?[12] ?? 0) && a.scalar>0.04)
        }
        print("PASS: below the slider floor, keys and buttons step from the real level; no jump to the floor")
        // Picking the proxy in Control Center while native control is off enables it, or falls back to the DAC.
        do {
            let suite="local.Detent.PickTests.\(UUID())",pickDefaults=UserDefaults(suiteName:suite)!
            defer { pickDefaults.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            let pb=try Bridge(midi:m,audio:a,settings:Settings(pickDefaults),now:{t.time},startTimer:false)
            assert(!pb.enabled && !pb.wanted)
            a.normal=2;a.system=2;t.time += 0.1;pb.tick()
            assert(pb.enabled && pb.wanted && a.gate && a.normal==2)
            pb.disable();assert(a.normal==a.deviceID)
            m.hardware(3,13,1);a.normal=2;a.system=2;t.time += 2.1;pb.tick()
            assert(!pb.enabled && !pb.wanted && a.normal==a.deviceID && a.system==a.deviceID && pb.status.contains("實體 DAC"))
        }
        print("PASS: selecting the proxy output with native control off enables it, or routes to the physical DAC when it cannot")
        // A locked output hands audio to the physical DAC instead of leaving a silent proxy, then resumes.
        do {
            let suite="local.Detent.LockTests.\(UUID())",lockDefaults=UserDefaults(suiteName:suite)!
            defer { lockDefaults.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            m.state[6]?[13]=1;a.normal=3;a.system=3
            let lb=try Bridge(midi:m,audio:a,settings:Settings(lockDefaults),now:{t.time},startTimer:false)
            try lb.enable();assert(lb.enabled && a.normal==2)
            lb.select(channel:6)
            assert(!lb.enabled && lb.wanted && a.normal==a.deviceID && a.system==a.deviceID && lb.controlSummary.contains("解鎖後"))
            t.time += 2.1;lb.tick();assert(!lb.enabled && a.normal==a.deviceID)
            m.hardware(6,13,0);t.time += 2.1;lb.tick();assert(lb.enabled && a.normal==2 && a.gate)
            // Locking while active pauses the same way.
            m.hardware(6,13,1);t.time += 0.1;lb.tick();assert(!lb.enabled && lb.wanted && a.normal==a.deviceID)
            m.hardware(6,13,0);t.time += 2.1;lb.tick();assert(lb.enabled && a.normal==2)
            // The user's original output is still what Disable restores.
            lb.disable();assert(a.normal==3 && a.system==3)
        }
        print("PASS: locked output plays through the physical DAC, resumes when unlocked, and Disable still restores the original output")
        // Quick steps add up although the DAC has not answered the first one, with native control off and on.
        assert(BridgeError.message("why").localizedDescription == "why" && (BridgeError.message("why") as Error).localizedDescription == "why")
        for native in [false,true] {
            let suite="local.Detent.StepTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            let sb=try Bridge(midi:m,audio:a,settings:Settings(d),now:{t.time},startTimer:false)
            if native { try sb.enable() }
            m.acknowledge=false
            for _ in 0..<20 { try sb.setVolume(sb.level!-0.5) }
            assert(sb.db == -10 && sb.level == -20);sb.tick();assert(m.state[3]?[12] == -200)
            try sb.setMuted(true);assert(sb.muted && !sb.hardwareMuted);sb.tick();assert(m.state[3]?[15] == 1)
            // Unanswered, the shown level falls back to what the DAC last reported.
            t.time += 0.6;assert(sb.level == -10 && !sb.muted)
            m.acknowledge=true;m.snapshot();assert(sb.level == -20 && sb.db == -20 && sb.muted)
            // The knob on the DAC wins at once over a request that has already been answered.
            m.hardware(3,12,-350);assert(sb.level == -35)
            sb.select(channel:6);assert(sb.level == -30 && !sb.muted)
        }
        print("PASS: quick volume steps add up before the DAC answers, and an unanswered step is not shown as the level")
        // Standing still is quiet: no news, no redraw, and no survey of every audio device twenty times a second.
        for native in [false,true] {
            let suite="local.Detent.IdleTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock()
            let ib=try Bridge(midi:m,audio:a,settings:Settings(d),now:{t.time},startTimer:false)
            if native { try ib.enable() }
            for _ in 0..<100 { t.time += 0.05;ib.tick() }
            var updates=0;ib.onUpdate={ updates += 1 };a.lookups=0;let polls=m.writes.count
            for _ in 0..<200 { t.time += 0.05;ib.tick() }
            assert(m.writes.count-polls<=10 && updates<=m.writes.count-polls && a.lookups<=20,"\(updates) updates, \(a.lookups) lookups in ten seconds")
            // The proxy is still noticed on the next tick, also under a new device ID.
            if !native { a.proxyID=12;a.normal=12;a.system=12;t.time += 0.05;ib.tick();assert(ib.enabled && a.gate) }
            // So is the user leaving it.
            a.normal=3;t.time += 0.05;ib.tick();assert(!ib.enabled && !ib.wanted && updates>0)
        }
        print("PASS: an idle bridge reports nothing and surveys the audio devices at most once a second; the proxy is noticed at once")
        // Between events the loop sleeps until something is due, and the lease is still renewed well within its two seconds.
        for (native,silent,least,most) in [(false,false,9,11),(true,false,20,26),(true,true,190,210)] {
            let suite="local.Detent.SleepTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),t=Clock();a.silent=silent
            let sb=try Bridge(midi:m,audio:a,settings:Settings(d),now:{t.time},startTimer:false)
            if native { try sb.enable();RunLoop.main.run(until:Date().addingTimeInterval(0.02)) }
            func rest(_ seconds:Double)->Int { let end=t.time+seconds;var wakes=0;while t.time<end { t.time += sb.idleTime;sb.tick();wakes += 1 };return wakes }
            _ = rest(5)
            a.configurations.removeAll();var last=t.time,longest=0.0,wakes=0
            for _ in 0..<most where t.time-last<2 { let n=a.configurations.count;t.time += sb.idleTime;sb.tick();if a.configurations.count>n { longest=max(longest,t.time-last);last=t.time } }
            assert(!native || (longest>0 && longest<0.6),"lease renewed after \(longest) s")
            wakes=rest(10);assert(wakes>=least && wakes<=most && sb.connected && sb.enabled==native && a.gate==native,"\(wakes) wake-ups in ten seconds, native \(native)")
            // Work in progress keeps it awake; a sleeping Mac does not wake it at all.
            try sb.setVolume(-33);m.acknowledge=false;try sb.setVolume(-34);assert(sb.idleTime==0.05)
            m.acknowledge=true;m.hardware(3,12,-340);sb.willSleep();assert(sb.idleTime>60)
        }
        // With the real timer: a change is acted on at once, although nothing is due for a while.
        do {
            let suite="local.Detent.TimerTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let m=FakeMIDI(),a=FakeAudio(),tb=try Bridge(midi:m,audio:a,settings:Settings(d))
            func wait(_ most:Double,_ done:()->Bool)->Double { let start=Date();while !done() && -start.timeIntervalSinceNow<most { RunLoop.main.run(until:Date().addingTimeInterval(0.002)) };return -start.timeIntervalSinceNow }
            _ = wait(0.3) { false }
            a.normal=2;a.announce(level:false);var took=wait(1) { tb.enabled };assert(took<0.2,"the proxy was noticed after \(took) s")
            // Until the DAC's presets have been read there is something to do. Then start each time right after
            // a renewal, when nothing is due for 0.4 s: only being told can be quicker than that.
            func rest() { _ = wait(6) { !tb.readingPresets && !tb.hasPending };_ = wait(0.6) { false };let n=a.configurations.count;_ = wait(1) { a.configurations.count>n };assert(tb.idleTime>0.3,"still polling") }
            rest()
            try a.setVolume(2,VolumeRange().scalar(-25));took=wait(1) { m.state[3]?[12] == -250 };assert(took<0.2,"a volume key took \(took) s")
            rest();a.mute=true;a.announce(level:false);took=wait(1) { m.state[3]?[15]==1 };assert(took<0.2,"mute took \(took) s")
            rest()
            // Unmuting shuts the gate until the DAC confirms; it must not then stay silent until the next renewal.
            a.mute=false;a.announce(level:false);took=wait(1) { m.state[3]?[15]==0 && a.gate };assert(took<0.25,"silent for \(took) s after unmuting")
            rest();m.hardware(3,13,1);took=wait(1) { a.normal==1 };assert(took<0.2,"the lock was noticed after \(took) s")
            m.hardware(3,13,0);took=wait(3) { tb.enabled };assert(tb.enabled)
            rest();a.normal=3;a.announce(level:false);took=wait(1) { !tb.enabled };assert(took<0.2,"leaving the proxy took \(took) s")
        }
        print("PASS: the loop sleeps between events, renews the lease on time, keeps asking a proxy that announces nothing, and acts on changes at once")
        // Sync now sees a preset that was stored on the DAC itself, so saving over it asks first.
        do {
            let m=FakeMIDI(),t=Clock(),suite="local.Detent.ResyncTests.\(UUID())",d=UserDefaults(suiteName:suite)!
            defer { d.removePersistentDomain(forName:suite) }
            let eq:[Int:Int]=[2:1,3:1,4:0,5:100,6:5,7:0,8:500,9:10,10:0,11:1000,12:10,13:0,14:5000,15:10,16:1,17:0,18:10000,19:10,20:1,21:-2,22:85,23:9,24:0,25:6500,26:7,27:0,28:0]
            m.state[3]?[11]=0;m.state[4]=eq;m.state[5]=eq
            let rb=try Bridge(midi:m,audio:FakeAudio(),settings:Settings(d),now:{t.time},startTimer:false)
            for _ in 0..<30 { t.time += 0.2;rb.tick() }
            assert(!rb.readingPresets && rb.emptyPresets.contains(7))
            m.presets[7]=[13*32+4:-2];m.presetNames[7]="Front panel"
            try rb.resync();assert(rb.readingPresets)
            do { try rb.savePreset(8,name:"Early",state:rb.eqState!);assertionFailure("saved while presets were being read") } catch {}
            let writes=m.writes.filter { $0[5] != 3 }.count
            for _ in 0..<30 { t.time += 0.2;rb.tick() }
            assert(!rb.emptyPresets.contains(7) && rb.presetNames[7] == "Front panel" && m.writes.filter { $0[5] != 3 }.count == writes)
            // While a save is being verified its read-back comes first.
            try rb.savePreset(8,name:"Now",state:rb.eqState!);try rb.resync()
            for _ in 0..<10 { t.time += 0.2;rb.tick() }
            assert(rb.presetWrite == .saved(8));rb.forgetPresetWrite();assert(rb.presetWrite == nil)
            // Offline, it reconnects right away or says why it cannot.
            m.present=false;rb.topologyChanged()
            do { try rb.resync();assertionFailure("no error offline") } catch {}
            m.present=true;try rb.resync();assert(rb.connected)
        }
        print("PASS: Sync now re-reads the DAC's presets without writing, never during a save, and reconnects when offline")
        print("PASS: off-grid ceiling snaps without a clamp loop; lease renews during a continuous drag; unmute holds the gate until confirmed")
        print("PASS: range configuration/scalar failures stop renewal and roll back preferences; driver failure stops control; explicit retry recovers")
        print("PASS: startup/handshake, two-way volume, unrelated topology, reconnect with new IDs, sleep/wake, ceiling, mute without gain jump, manual routing, target persistence, restart, acknowledgement timeout")
    }
}
