namespace uiprobe

priv const ABNT2: str = r#"xkb_keymap {
    xkb_keycodes { include "evdev+aliases(qwerty)" };
    xkb_types { include "complete" };
    xkb_compatibility { include "complete" };
    xkb_symbols { include "pc+br(abnt2)+inet(evdev)" };
};"#

test "ABNT2 composes ação in the official title field and cancels a dead key on blur" {
    provide { wlxkb.Xkb } {
        // Start in US layout. Only the .Keymap event enables ABNT2.
        let keyboard = wlxkb.Keyboard.open(ABNT2.replace("br(abnt2)","us"))?
        defer keyboard.close()
        let surface = wlui.Surface.open<Msg>(1)?
        defer surface.close()
        let paint = wlui.Software.new(240,120,120)?
        let counter = Counter { title: "" }
        surface.scene.input(mut counter,.Resize { width: 240.0, height: 120.0 })
        let _ = surface.scene.step(counter,mut paint,ui.OutlineText {})
        surface.xkb_event(mut counter,mut keyboard,.Keymap(std.bytes.of_str(ABNT2)))?
        surface.xkb_event(mut counter,mut keyboard,.Focus { id: 1, entered: true, serial: 1 })?
        surface.xkb_event(mut counter,mut keyboard,.Modifiers { depressed: 1, latched: 0, locked: 0, group: 0 })?
        surface.xkb_event(mut counter,mut keyboard,.Key { id: 1, key: 15, down: true, serial: 2 })?
        assert surface.scene.focused() == ui.key("root").child("details").child("title")
        let keys = [39u32,14,30,39,40,30,24,14,40]
        let expected = ["Ç","","a","aç","aç","açã","ação","açã","açã"]
        for i in 0..keys.len() {
            if i == 1 {
                surface.xkb_event(mut counter,mut keyboard,.Modifiers { depressed: 0, latched: 0, locked: 0, group: 0 })?
            }
            let key = keys[i]
            let serial = i.to_u32()*2+3
            surface.xkb_event(mut counter,mut keyboard,.Key { id: 1, key, down: true, serial })?
            surface.xkb_event(mut counter,mut keyboard,.Key { id: 1, key, down: false, serial: serial+1 })?
            let _ = surface.scene.step(counter,mut paint,ui.OutlineText {})
            assert counter.title == expected[i]
        }
        surface.xkb_event(mut counter,mut keyboard,.Focus { id: 1, entered: false, serial: 21 })?
        surface.xkb_event(mut counter,mut keyboard,.Repeat { id: 1, key: 30 })?
        surface.xkb_event(mut counter,mut keyboard,.Focus { id: 1, entered: true, serial: 22 })?
        surface.xkb_event(mut counter,mut keyboard,.Key { id: 1, key: 24, down: true, serial: 23 })?
        assert counter.title == "ação" && counter.value == 0
    }
}
