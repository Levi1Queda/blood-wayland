namespace wlui

/// Opt-in variant of event(). Keep a separate keyboard for each surface.
/// Feed the complete event stream so map changes and focus loss reset compose.
pub fn Surface.xkb_event<A: ui.App<Msg>, Msg: std.Clone>(mut s: Surface<Msg>, mut model: A,
        mut keyboard: wlxkb.Keyboard, e: wlwindow.Event) needs { wlxkb.Xkb } fails { wlxkb.Error } {
    match e {
        .Keymap(bytes) => keyboard.replace_map(bytes)?
        .Modifiers { depressed, latched, locked, group } if s.focused => {
            keyboard.modifiers(depressed,latched,locked,group)
        }
        .Focus { id, entered: false, .. } if id == s.id => {
            keyboard.reset()
            keyboard.modifiers(0,0,0,0)
        }
        .Key { id, key, down: true, .. } if id == s.id && s.focused => {
            // Keep traversal, editing keys and button activation in ui.Scene.
            // Space inside the field can complete a dead key.
            let field = s.scene.field_route(s.scene.focused()).is_some()
            if field && (named_key(key).is_none() || key == 57) && !s.mods.ctrl && !s.mods.cmd && !s.mods.opt {
                let text = keyboard.press(key)?
                if !text.is_empty() && text.byte(0) >= 32 && text.byte(0) != 127 {
                    s.commit(mut model,id,move text)
                }
                return
            }
            keyboard.reset()
        }
        _ => ()
    }
    let focus = s.scene.focused()
    s.event(mut model,e)
    if focus != s.scene.focused() { keyboard.reset() }
}
