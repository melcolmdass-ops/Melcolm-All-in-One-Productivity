import SwiftUI

// MARK: - Update Log: every version, in plain words, three tabs each

struct AppUpdate: Identifiable {
    var id: String { version }
    let version: String
    let date: String
    let title: String
    let improvements: [String]
    let fixes: [String]
    let features: [String]
    /// The picture under the tabs: a few icons that show what changed, in one colour.
    let icons: [String]
    let tint: Color
}

enum UpdateLog {
    static let perPage = 10
    private static let blue = Color(red: 0.36, green: 0.62, blue: 1.0), cyan = Color(red: 0.25, green: 0.88, blue: 1.0)
    private static let pink = Color(red: 1.0, green: 0.42, blue: 0.7), green = Color(red: 0.3, green: 0.92, blue: 0.5)
    private static let purple = Color(red: 0.7, green: 0.48, blue: 1.0), yellow = Color(red: 1.0, green: 0.82, blue: 0.3)
    private static let orange = Color(red: 1.0, green: 0.6, blue: 0.25)

    /// Newest first.
    static let all: [AppUpdate] = [
        AppUpdate(version: "2.70", date: "December 17th, 2026", title: "Clearer dragging, slimmer bar, steadier player and utility bar",
                  improvements: [
                      "Dragging a full-screen app now shows a big banner with two outlined zones, Desktop view and Bar slot. The zone under your pointer lights up and says in plain words what letting go will do.",
                      "A dashed slot opens on the bar exactly where the app will land.",
                      "The closed bar is only as wide as what is on it. Each side of the notch is sized on its own, so there is no empty black space and it stays clear of the app's menus (Chrome's File, Edit, View).",
                      "Settings > General: What's new and Master Rules are now sub-tabs, like the other settings tabs.",
                  ],
                  fixes: [
                      "Utility bar pop-ups (Clock, Sound and Microphone, Wi-Fi and Bluetooth, Battery) always open above the utility bar, inside the open bar, and stay open while you move the mouse into them. Click the button again, click outside, or press Esc to close.",
                      "Keys (Keyboard Block): if macOS switches the block off for a moment, it is switched back on within half a second. If a permission is missing, the Keys button now says so instead of doing nothing.",
                      "Play, pause, next and back for Spotify and Music go straight to that app. Jumping in the play bar now works for Spotify, Music and Apple Podcasts. On web players the real player video is picked, so YouTube, YouTube Music and Spotify on the web scrub and pause reliably.",
                      "Two players with the same length no longer move their play bars together while you drag.",
                  ],
                  features: [],
                  icons: ["hand.draw.fill", "keyboard", "play.fill"], tint: blue),
        AppUpdate(version: "2.69", date: "December 10th, 2026", title: "Hover bar buttons are instant again",
                  improvements: [],
                  fixes: [
                      "The hover bar buttons no longer lag for 2 to 3 seconds after you press play or pause (the extra re-reads added in 2.68 were blocking the bar).",
                      "Next and back show the new song and time soon after, and the re-reads now wait for each other, so they can never freeze a click.",
                      "Dragging the play bar to jump no longer waits for the browser: the bar moves first, the player follows.",
                  ],
                  features: [],
                  icons: ["pause.fill", "bolt.fill"], tint: green),
        AppUpdate(version: "2.68", date: "December 10th, 2026", title: "Instant player: the hover bar answers the moment you press",
                  improvements: [
                      "Next, back and play/pause on the hover bar now show at once: the button flips, the time goes back to the start, and the new song's name appears as soon as the player has it (it used to take a few seconds).",
                      "Pressing next or back no longer waits for the player, so nothing freezes.",
                      "Everything opens and closes faster: the open panel, the hover bar, hovering on and off, and the Home scroll bar now only shows while you scroll.",
                  ],
                  fixes: [],
                  features: [],
                  icons: ["forward.fill", "bolt.fill"], tint: green),
        AppUpdate(version: "2.67", date: "December 10th, 2026", title: "A narrower closed bar",
                  improvements: [
                      "While music plays, the closed bar shows just the song's icon (its artwork) instead of the name and wave, so the bar is much narrower and stays clear of the menu bar items.",
                  ],
                  fixes: [],
                  features: [],
                  icons: ["music.note", "menubar.rectangle"], tint: blue),
        AppUpdate(version: "2.66", date: "December 10th, 2026", title: "A centred bar, and a Pre-hover Bar tab",
                  improvements: [
                      "The closed bar is now centred on the screen and no longer sits over the menu bar icons on the right (Wi-Fi, clock, Control Centre). If space is tight, the song name gets shorter instead.",
                      "Settings ▸ Main Bar is now Pre-hover Bar: the bar you see before you hover. Beside the arrow moved there, next to the play controls.",
                      "The Page Bar tab is gone. Its Space reminder is now in Display & Colors, with On and Off pictures that show how it looks under the menu bar.",
                  ],
                  fixes: [],
                  features: [],
                  icons: ["menubar.rectangle", "arrow.left.arrow.right", "chevron.up.circle.fill"], tint: blue),
        AppUpdate(version: "2.65", date: "December 1st, 2026", title: "Simpler: one smart spot, every permission in one list, fewer words",
                  improvements: [
                      "Beside the arrow is now one smart spot with nothing to set: a running timer shows the timer, music playing shows the song's name, and otherwise it shows the time.",
                      "Settings search now opens the tab, scrolls straight to the setting you picked and makes it glow for a moment.",
                      "Hint lines (the Space reminder, \"Click the artwork\", the settings links at the bottom of pages, the picture at the top of each Settings tab) now go away by themselves after you've seen them 5 times.",
                  ],
                  fixes: [],
                  features: [
                      "General ▸ Start up and permissions lists every permission the app uses (Accessibility, Full Disk Access, Screen Recording, Control Google Chrome, Location) with a tick when it's allowed and a Fix button when it isn't.",
                      "Display & Colors ▸ Hints and small print: tick each hint on or off, see what it looks like, and bring them all back with one button.",
                  ],
                  icons: ["clock", "checklist", "text.bubble.fill"], tint: green),
        AppUpdate(version: "2.64", date: "December 1st, 2026", title: "A steady player, drag circles on the right screen, notifications that match your Mac",
                  improvements: [
                      "The play bar moves smoothly. It no longer jumps a second back and then a second forward while a song plays.",
                      "Play and Pause change the instant you press them, with no fade.",
                      "The drag circles only show on the display your pointer is on, and follow it to another display.",
                      "The drag circles now show over full-screen apps too. Drag a full-screen app onto a circle and it leaves full screen and snaps there.",
                  ],
                  fixes: [
                      "Pausing no longer flips the button back to Pause for a few seconds (the browser was still saying \"playing\").",
                      "A song that's playing no longer goes missing from the player for up to 30 seconds when the browser is slow to answer once.",
                      "Calendar, FaceTime and any other app you turned Off in System Settings ▸ Notifications no longer show on the Notifications page.",
                  ],
                  features: [
                      "New Settings tab: Notifications. Pick Match System Settings (shows each app's On or Off exactly as your Mac has it) or Choose apps (a switch for every app).",
                      "Sound from any other app (a video app, a site the player doesn't know) now shows on the player with the app's name and icon.",
                  ],
                  icons: ["play.circle.fill", "hand.draw.fill", "bell.badge.fill"], tint: blue),
        AppUpdate(version: "2.63", date: "November 29th, 2026", title: "Display & Colors: everything about how it looks, in one tab",
                  improvements: [
                      "Settings has a new tab, Display & Colors. It holds Colours, Box style, Beside the arrow (what shows on the bar: timer, music, their order) and Area names (main bar, page bar, utility bar), so everything about how it looks is in one place.",
                      "Main Bar is now just size, displays and how Spaces look. Page Bar is just the Space reminder.",
                  ],
                  fixes: [],
                  features: [],
                  icons: ["paintpalette.fill", "square.on.square"], tint: purple),
        AppUpdate(version: "2.62", date: "November 28th, 2026", title: "Settings, rebuilt: six tabs, one table for pages, search",
                  improvements: [
                      "Settings went from 8 tabs and 16 sub-pages to 6 tabs with no sub-tabs: Main Bar, Pages, Page Bar, Mouse & Pop-ups, Dragging and General. Each tab scrolls, in named sections.",
                      "Pages is now one table: every page once, with ticks for Home, Quick view, Page bar tab and Utility bar. It used to be three separate screens.",
                      "Every pop-up is in one list under Mouse & Pop-ups (they used to be in three places), and Mouse and Hover bar are together there.",
                      "Main Bar holds size, Spaces, what shows beside the arrow, box style and colours. Page Bar holds the Space reminder and the area names.",
                      "General has Start up and permissions, Keyboard shortcuts, About (Update Log and Master Rules open right there) and a Danger zone.",
                      "The lines between the main bar, page bar, page and utility bar now run the full width in your outline colour, joining the island's edge. The colour is now called Island and divider outlines, and its picture shows the lines.",
                  ],
                  fixes: [
                      "Reset all settings now asks first, and it sits in the Danger zone with Quit instead of next to Open at login.",
                  ],
                  features: [
                      "A search box at the top of Settings: type a word and jump straight to the tab with that setting.",
                      "Every section has its own Reset, which puts just that section back.",
                      "Focus Workflows are edited on the Focus page in the panel (pencil and New), no longer in Settings.",
                  ],
                  icons: ["gearshape.fill", "magnifyingglass", "square.grid.2x2.fill"], tint: blue),
        AppUpdate(version: "2.61", date: "November 28th, 2026", title: "A page bar you choose, and area labels",
                  improvements: [
                      "The row under the bar (Home, Notifications) is now a page bar. Home is fixed; Notifications, Connections (Wi-Fi and Bluetooth), Focus, Now Playing and every other page can be turned on or off as a tab in Settings > Page Bar. It starts with Notifications, Connections, Focus and Now Playing.",
                      "The main bar, the page bar and the utility bar now carry a small caption naming them, and each is a little taller. Each area has its own fixed tint (four half-step shades of black) with one clean divider line between them, and the old black gaps are gone. Turn each name on or off in Settings > Colors & Display > Display > Area names, with a live picture right there.",
                  ],
                  fixes: [
                      "Control-drag (from Stage Manager or any window) while the panel is open: the panel now folds away as the drag starts, so the page bar and pages no longer sit over the snap circles, especially New Space at the top middle.",
                  ],
                  features: [
                      "Settings > Page Bar: every page that can be a tab, each with a tick, and a Reset to default button.",
                  ],
                  icons: ["square.grid.2x2.fill", "tag.fill"], tint: purple),
        AppUpdate(version: "2.60", date: "November 27th, 2026", title: "Faster Stage Manager drags, maximized windows, clearer Wi-Fi and Bluetooth",
                  improvements: [
                      "Wi-Fi now shows three groups: the network you're connected to (with a green dot and its signal), saved networks in range that are not connected (one click joins), other networks nearby, and saved networks that aren't in range. A line at the top sums it up, like \"1 connected · 3 saved nearby · 12 saved in all\".",
                      "Bluetooth now splits Connected from Paired · not connected, shows when you last used each device, and sums it up at the top (\"2 connected · 6 paired, not connected\").",
                      "Joining a saved Wi-Fi network is quicker: it joins the network already found instead of searching again, and the list shows straight away from the last search while a fresh one runs.",
                      "Bluetooth connects try twice (a sleepy device often answers the second time), and the row says Connected the moment it is instead of after a fixed wait.",
                      "Wi-Fi and Bluetooth changes (joining, dropping, a device turning on) show on the bar and the page at once.",
                      "Control-drag from Stage Manager onto Right half, Split, Triple view or New Space is quicker: fixed waits were swapped for waiting only until the window is actually out.",
                  ],
                  fixes: [
                      "Control-drag from Stage Manager right after bringing the strip back out (it was still sliding in) now picks up the window, and the snap circles show.",
                      "If the app can't tell which window a Stage Manager thumbnail is, the snap circles still show and the window still snaps into the one you drop it on.",
                      "Control-drag on a maximized window: the snap circles no longer vanish when another display has a full-screen app (that display was making every display count as full screen).",
                      "Control-drag on a maximized window no longer fails when Stage Manager's see-through windows sit over it, and a slow app can't hold the press up for 2 seconds any more.",
                  ],
                  features: [],
                  icons: ["rectangle.split.2x1", "wifi", "dot.radiowaves.left.and.right"], tint: blue),
        AppUpdate(version: "2.59", date: "November 20th, 2026", title: "Control-drag from Stage Manager keeps what's on the desktop",
                  improvements: [
                      "Dropping a Stage Manager window on Split, Triple or Quad view: windows already open on the desktop stay on their own side, and the new window takes the free spot.",
                  ],
                  fixes: [
                      "A window taken out of the strip for a snap circle is now added to the stage (like a shift-click) instead of activated, so the app already on your desktop (for example Claude on one half) is no longer sent to the strip.",
                  ],
                  features: [],
                  icons: ["rectangle.split.2x1", "circle.dashed"], tint: blue),
        AppUpdate(version: "2.58", date: "November 20th, 2026", title: "Stage Manager drag, taken over for real; split and triple view fixed",
                  improvements: [],
                  fixes: [
                      "Control-drag from Stage Manager now works without relying on Stage Manager's own drag (Control+click is a right-click, so it never started). The app takes the press itself: the pointer circle with the app's icon rides with you, the snap circles show, and when you let go the window is brought onto the stage and snapped into the circle under the pointer.",
                      "Split, Triple and Quad view while holding Control: the clicks the app sends to pull the other windows out of Stage Manager no longer pick up the Control key you are still holding (which turned them into right-clicks), so the other windows now come in and fill the spots.",
                  ],
                  features: [],
                  icons: ["rectangle.split.3x1", "circle.dashed"], tint: blue),
        AppUpdate(version: "2.57", date: "November 20th, 2026", title: "Instant play/pause, Personal Hotspot, Control-drag from Stage Manager",
                  improvements: [
                      "Play and Pause now flip the button the instant you press them. The slow part (talking to the browser) happens in the background instead of before the button changes.",
                  ],
                  fixes: [
                      "Control-drag from Stage Manager: holding Control while pressing a thumbnail made macOS treat it as a right-click, so Stage Manager never picked the window up and no snap circles showed. The Control key is now taken off that press and drag, so the window comes out with the snap circles ready.",
                  ],
                  features: [
                      "Wi-Fi now has a Personal Hotspot section, like Control Center: hotspot networks in range and your paired iPhones and iPads, each with a Connect button.",
                  ],
                  icons: ["personalhotspot", "playpause.fill", "rectangle.lefthalf.inset.filled.arrow.left"], tint: cyan),
        AppUpdate(version: "2.56", date: "November 20th, 2026", title: "Control-drag from Stage Manager, rebuilt",
                  improvements: [
                      "The area that catches a drop is a little bigger than the (now smaller) drawn circle, so you don't have to hit it dead centre.",
                  ],
                  fixes: [
                      "Dragging a window out of Stage Manager's strip to a snap circle works again. The last version tried to take the drag over mid-way by sending a fake mouse-up, which made macOS stop reporting the drag, so nothing followed your pointer and nothing snapped. Now Stage Manager carries the window itself, the snap circles and the blue preview show while you carry it, and the moment you let go the app snaps it into the circle you're on. No fake clicks are sent.",
                      "A missed mouse-up can no longer leave the app stuck \"dragging\": every new press starts clean. This is what made a second Control-drag glitch after a first one.",
                      "Picking up a window by pressing on the strip no longer asks the Stage Manager process anything, so it can't stall.",
                  ],
                  features: [],
                  icons: ["rectangle.lefthalf.inset.filled.arrow.left", "circle.dashed"], tint: blue),
        AppUpdate(version: "2.55", date: "November 20th, 2026", title: "No more freeze when dragging out of Stage Manager",
                  improvements: [],
                  fixes: [
                      "Dragging a window out of Stage Manager's strip onto a snap circle could leave it frozen where it was, so you had to pick it up and place it by hand. Two causes are fixed: picking the window up waited on the app, which could stall the pointer for a moment, and the snap was applied while Stage Manager was still putting the window down, which undid it. Now the pick-up never waits, the snap waits for Stage Manager to finish, and with Stage Manager on the app keeps checking and re-placing the window until it really is in its spot.",
                  ],
                  features: [],
                  icons: ["snowflake", "rectangle.righthalf.inset.filled"], tint: blue),
        AppUpdate(version: "2.54", date: "November 20th, 2026", title: "Control-drag straight out of Stage Manager, smaller snap circles",
                  improvements: [
                      "The snap circles are 30% smaller (the labels shrink to fit), so they're still easy to see but cover less of the screen.",
                  ],
                  fixes: [
                      "Holding Control and dragging a window out of Stage Manager's side strip now works first time. Before, Stage Manager grabbed it, so you had to let go of Control, pick the window up again and press Control a second time. Now the app takes the drag over the moment the window is out on the desktop, with the ring and the snap circles ready.",
                  ],
                  features: [],
                  icons: ["rectangle.lefthalf.inset.filled.arrow.left", "circle.dashed"], tint: blue),
        AppUpdate(version: "2.53", date: "November 20th, 2026", title: "One clean move for every snap",
                  improvements: [
                      "The \"never cut off\" notice moved from the Dragging page to Master Rules, reworded to say what it really means: windows can sit in a corner, they just never hang off the screen.",
                  ],
                  fixes: [
                      "A snapped window no longer lands cut off and then fixes itself. The final spot is worked out first (from the size the app really allows) and the window goes straight there.",
                      "Triple, Split and Quad view with Stage Manager no longer shuffle windows: before, they went to the middle, swapped sides and were moved again two or three times. Other windows are now brought onto the stage first, then each one moves once.",
                  ],
                  features: [
                      "New Master Rule: One movement, then done.",
                  ],
                  icons: ["arrow.right.circle", "rectangle.split.3x1", "rectangle.dashed"], tint: blue),
        AppUpdate(version: "2.52", date: "November 20th, 2026", title: "Snaps fit the screen edge, views do exactly what you pick",
                  improvements: [],
                  fixes: [
                      "Snapping to the right third (or any spot) could leave part of the window past the screen edge. If an app can't get as small as the spot, it now grows leftwards and stays fully on the display, and the size is asked for again once it's inside.",
                      "Triple view with only two windows open made a Split view. It now makes exactly the view you drop on: the dropped window takes the first spot and the next window the second. The same goes for Split and Quad.",
                  ],
                  features: [],
                  icons: ["rectangle.righthalf.inset.filled", "rectangle.split.3x1"], tint: blue),
        AppUpdate(version: "2.51", date: "November 20th, 2026", title: "Two more snap circles and Minimize",
                  improvements: [],
                  fixes: [],
                  features: [
                      "Two new snap circles along the bottom edge, bottom left-middle and bottom right-middle, mirroring the two at the top. Pick what each one does in Dragging.",
                      "New drop action: Minimize. Drop a window on a circle set to Minimize and just that window goes to the Dock (like ⌘M). Hide is still there too. Bottom left-middle starts as Minimize; bottom right-middle starts as None.",
                  ],
                  icons: ["circle.dashed", "minus.rectangle", "eye.slash"], tint: blue),
        AppUpdate(version: "2.50", date: "November 20th, 2026", title: "Play bar, one-key Settings, cleaner window layouts",
                  improvements: [
                      "The Open Settings command is now \"Open or close Settings\": press (or double-tap) the same key again and Settings closes.",
                      "Split, Triple and Quad view now share the screen between the windows that are really there. Two windows in Triple view each take half; before, one took the left third, one the middle and the right third stayed empty.",
                  ],
                  fixes: [
                      "The play bar is easier to grab and always finishes the jump when you let go, so scrubbing works every time on Now Playing, not just sometimes.",
                      "A window snapped to a third (or any spot) could be cut off at the screen's edge when the app has a minimum size or Stage Manager was still moving things. The app now checks again and slides it back in.",
                      "Windows dragged out onto the desktop could end up in the screen corner, half cut off, especially with two monitors. A dropped window now always stays fully on the screen it was dropped on.",
                  ],
                  features: [
                      "Dragging settings: a fixed (can't be turned off) rule that windows never land in a corner or off the edge.",
                  ],
                  icons: ["slider.horizontal.below.rectangle", "gearshape", "rectangle.split.3x1"], tint: blue),
        AppUpdate(version: "2.49", date: "November 20th, 2026", title: "Same app in two Spaces, smoother arrows",
                  improvements: [],
                  fixes: [
                      "Clicking an app on the bar now always goes to THAT Space, even when the same app (like two Chromes) has more than one. Before, the click just opened the app, and macOS picked whichever of its windows it liked.",
                      "← and → now switch the display the bar is showing, even when your pointer is on another screen. macOS changes Spaces on the screen under the pointer, so the pointer hops over for a moment and comes straight back. Before, the arrows switched the wrong screen (or nothing) and kept retrying, which felt laggy.",
                      "Clicking a Space on another display goes to that exact Space too.",
                  ],
                  features: [],
                  icons: ["arrow.left.arrow.right", "square.on.square", "display.2"], tint: cyan),
        AppUpdate(version: "2.48", date: "November 19th, 2026", title: "Bug sweep: Stage Manager window views, quieter background work",
                  improvements: ["When the browser's JavaScript setting is off, the app stops re-asking every music tab every few seconds; it tries again every 30 seconds instead."],
                  fixes: [
                      "Split, Triple and Quad view with Stage Manager: bringing the dropped window forward made Stage Manager send the other apps back to its side strip, so only one window showed. Each one is now added back onto the same stage (the strip slides in if a window was covering it) and everything is put in its spot again.",
                      "With Stage Manager on, windows could end up the wrong size because Stage Manager was still animating. Window views now place everything a second time once it has settled.",
                      "A paused YouTube Music tab (or any player that doesn't say how long the song is) made the app re-check the music every half second, forever. It now re-checks a few times and then waits for the normal check, so the app uses about 2% of the processor instead of 10–20%.",
                  ],
                  features: [],
                  icons: ["ladybug.fill", "rectangle.split.2x1.fill", "checkmark.circle.fill"], tint: orange),
        AppUpdate(version: "2.47", date: "November 19th, 2026", title: "Smooth again: the bar stops re-measuring itself",
                  improvements: [],
                  fixes: [
                      "The bar was re-measuring itself about 8 times a second while music played (every tick of the song's progress), which used about 20% of the Mac's processor and made dragging, Stage Manager and New Space feel glitchy. It now only re-measures when music or the timer starts or stops.",
                      "Checked New Space end to end: hold the key, drag a window onto the top-middle circle, and it becomes its own Space.",
                  ],
                  features: [],
                  icons: ["speedometer", "plus.rectangle.on.rectangle", "checkmark.circle.fill"], tint: green),
        AppUpdate(version: "2.46", date: "November 19th, 2026", title: "Window views with Stage Manager, icon stays on the pointer",
                  improvements: ["While you drag a window, the app's icon sits at the bottom right of the circle around the pointer and moves exactly with it. It no longer drifts away in the middle of the window."],
                  fixes: ["With Stage Manager on, Split, Triple and Quad view now bring in the apps waiting at the edge of the screen too, most recent first, instead of only the window you dropped."],
                  features: [],
                  icons: ["rectangle.split.2x1.fill", "cursorarrow", "macwindow.on.rectangle"], tint: blue),
        AppUpdate(version: "2.45", date: "November 19th, 2026", title: "Window views, Keyboard Block, Feedback & Pop-ups",
                  improvements: [
                      "Dragging ▸ Drop at is now two groups: Window panes (None, Hide, halves, thirds, corners, full screen, centre) and Window views (Split, Triple and Quad view).",
                      "Next Space and Previous Space are fixed to → and ←. Click the key and a note says they can't be changed.",
                      "Go to desktop 1…9 is gone. ← and → move between desktops, so there's nothing to remember.",
                  ],
                  fixes: [
                      "Settings no longer lags when you click between tabs. Opening a tab used to make the whole bar re-measure itself and re-load every hotkey; now that only happens when a real setting changes.",
                  ],
                  features: [
                      "Two new window views: Triple view and Quad view. Drop a window on a view spot and it's arranged straight away with your most recent other windows on that display. No pop-up. Only one window open? Only that one moves.",
                      "Keep gaps between the windows: Split, Triple and Quad view always leave a small gap between windows (on by default).",
                      "Keyboard Block: a new page and a utility bar button. Turn it on and every key is blocked so you can clean the keyboard. Click again to turn it off.",
                      "Settings ▸ Feedback & Pop-ups: switch the Focus \"Workflow completed\" pop-up and the Keyboard Block key pop-up on or off, with a picture of where each shows and a Show me button.",
                  ],
                  icons: ["rectangle.split.3x1.fill", "keyboard", "bubble.middle.bottom.fill"], tint: purple),
        AppUpdate(version: "2.44", date: "November 18th, 2026", title: "Reliable Space arrows, cleaner hotkey setup",
                  improvements: ["Setting a Custom hotkey now says \"Press keys · click to cancel\". Press keys to set it, or click anywhere to back out."],
                  fixes: ["Left and right arrows now always change Space. Quick presses no longer get lost while macOS is still switching; the app checks where you really are and retries if a switch didn't land."],
                  features: ["While you are setting a Custom hotkey, all your other hotkeys, double-taps and arrow shortcuts are paused until it is saved or cancelled."],
                  icons: ["arrow.left.arrow.right", "keyboard", "hand.tap.fill"], tint: blue),
        AppUpdate(version: "2.43", date: "November 18th, 2026", title: "Settings tidy-up, Pages tab, more pictures",
                  improvements: [
                      "Settings: Master Rules and Update Log moved into General (they are things you read, not set). Pages is now its own tab next to Main Bar.",
                      "Dragging: \"Hold a key and drag any window\" now shows three steps (Hold, Drag, Drop). Snap to the edges says \"Click a dot to choose what that spot does\", and the dots softly pulse.",
                      "Pages and Utility Bar: every page has a small picture of what it looks like.",
                  ],
                  fixes: [],
                  features: [
                      "The utility bar is always at the bottom of Home. The option to hide it is gone; you only choose what is on it.",
                  ],
                  icons: ["slider.horizontal.3", "hand.tap.fill", "square.grid.2x2.fill"], tint: cyan),
        AppUpdate(version: "2.42", date: "November 18th, 2026", title: "Your own hotkeys, Settings hotkey, 10 snap spots, Split view",
                  improvements: [
                      "Commands is simpler: the \"Shortcuts use\" bar with the four modifier choices is gone. Every command is Off, a Custom hotkey, or a double-tap.",
                      "Pick Custom hotkey…, the button says \"Press your hotkey…\", press your keys, and it says \"Hotkey saved\". Esc cancels. Your old shortcuts were kept as custom hotkeys.",
                      "Next Space and Previous Space now say that ← and → work while the bar is open.",
                  ],
                  fixes: [],
                  features: [
                      "New command: Open Settings. Set a hotkey or double-tap for it and Settings opens from anywhere.",
                      "Two more snap spots on the top edge: Top left-middle and Top right-middle. They start as None, so pick what each one does.",
                      "New snap choice: Split view. Drop a window on that spot and a pop-up asks which app goes next to it. The dropped window takes the left, the one you pick takes the right.",
                  ],
                  icons: ["keyboard", "gearshape.fill", "rectangle.split.2x1.fill"], tint: blue),
        AppUpdate(version: "2.41", date: "November 17th, 2026", title: "Double-tap keys, Space hotkeys, Notifications",
                  improvements: [],
                  fixes: [
                      "The focus workflow message and the completed pop-up now sit above the bar even when it is open. Click either one to close it early.",
                      "The open panel no longer covers an app's menus (Chrome's, for example) and keeps the same size when you switch apps: it only grows when something new has to fit. New Master Rule: The bar only resizes when it has to.",
                      "Smoother, no blinking: when switching apps moves the displays across the notch the bar now glides instead of jumping, a menu reading that fails no longer flips the layout back and forth, the bar is no longer re-ordered in the middle of a Space switch, and Home to Notifications fades.",
                      "Dragging a full-screen app onto any display's space area now lands it in that display's Spaces. Only the number itself means \"go to this desktop\".",
                  ],
                  features: [
                      "Commands: every command can now also run when you double-tap a key (Left or Right ⌘, ⌥, ⌃, ⇧ or fn), including open or close the bar.",
                      "When you open the bar yourself (not on hover), a short line under the bar reminds you that ← → switch Spaces, with a Change keys link to Commands.",
                      "Switching Spaces with the arrows or the Next/Previous commands now wraps around: past the last Space you land on the first.",
                      "Settings ▸ Colors is now Colors & Display with two tabs. Display holds the Box style (Outlined, Soft, Minimal) and an on/off tick for the Space reminder, each with a picture.",
                      "Commands: each command now has a small picture and ONE trigger in a single dropdown: a hotkey, a double-tap, or Off (never both). Rows keep the same height.",
                      "New commands: Next Space and Previous Space, with your own key.",
                      "Notifications is now its own tab next to Home (Home | Notifications), grouped by app, newest app first, with Show more per app. Only apps that are turned on in System Settings ▸ Notifications appear. It needs Full Disk Access (quit and reopen the app after allowing it).",
                      "Notifications has Clear all (empties the list and dismisses the banners still showing) and a clear button on each app.",
                      "The Space-switch reminder now sits in an outlined box above the Home | Notifications tabs.",
                      "← → switch Spaces smoothly while the bar is open: the bar listens for the arrows even after a Space change moves the keyboard to another app, so every press works straight away.",
                  ],
                  icons: ["keyboard", "bell.badge.fill", "rectangle.on.rectangle"], tint: pink),
        AppUpdate(version: "2.40", date: "November 16th, 2026", title: "The bar stays put when you swipe",
                  improvements: [],
                  fixes: [
                      "Swiping between Spaces on the MacBook no longer makes the bar disappear and come back. The app now leaves it alone unless it is truly missing from the screen.",
                  ],
                  features: [],
                  icons: ["rectangle.on.rectangle", "hand.draw.fill"], tint: green),
        AppUpdate(version: "2.39", date: "November 16th, 2026", title: "See the whole workflow",
                  improvements: [],
                  fixes: [],
                  features: [
                      "When you edit a focus workflow, a small box at the top shows every step that will run, top to bottom, each in its own neat little box with its icon. It updates as you switch steps on and off or drag them into a new order.",
                  ],
                  icons: ["list.number", "rectangle.stack.fill"], tint: cyan),
        AppUpdate(version: "2.38", date: "November 16th, 2026", title: "Typing is just typing",
                  improvements: [],
                  fixes: [
                      "Pressing space while typing a name (or anything in a text box) no longer plays or pauses music. No shortcut fires while you type, except opening and closing the panel. Added as a Master Rule.",
                  ],
                  features: [],
                  icons: ["character.cursor.ibeam", "keyboard"], tint: green),
        AppUpdate(version: "2.37", date: "November 16th, 2026", title: "Focus Workflows crash fix",
                  improvements: [],
                  fixes: [
                      "Opening a focus workflow to edit it could close the app. Your Shortcuts list is now read quietly in the background instead.",
                  ],
                  features: [],
                  icons: ["wrench.and.screwdriver.fill"], tint: green),
        AppUpdate(version: "2.36", date: "November 16th, 2026", title: "Focus Workflows on the bar",
                  improvements: [
                      "Focus is now called Focus Workflows everywhere: Settings, Pages, Home and the pop-ups.",
                  ],
                  fixes: [],
                  features: [
                      "While a focus workflow runs, the bar shows it (its icon pulsing and its name) until it's done.",
                  ],
                  icons: ["brain.head.profile", "rectangle.topthird.inset.filled"], tint: purple),
        AppUpdate(version: "2.35", date: "November 16th, 2026", title: "Focus flows",
                  improvements: [
                      "Focus modes are now focus flows: press Run and it does its steps once, like a shortcut. No more Start and Stop.",
                      "Every step sits in its own box with a drag handle. Drag to choose the order; the flow runs in exactly that order (hide first, then minimize, and so on).",
                      "Removed Auto-arrange windows from focus.",
                  ],
                  fixes: [
                      "With Hide other apps and Minimize all windows both on, apps now get hidden, not just minimized.",
                  ],
                  features: [
                      "When a flow finishes, a short \"… flow completed\" pop-up shows at the bottom middle of the screen (switch it off in Settings ▸ Focus).",
                  ],
                  icons: ["line.3.horizontal", "checkmark.circle.fill", "brain.head.profile"], tint: purple),
        AppUpdate(version: "2.34", date: "November 16th, 2026", title: "Focus feedback",
                  improvements: [],
                  fixes: [],
                  features: [
                      "A focus can show feedback when it starts: your own message in the middle of the screen, or your message plus each thing it did, ticking in one by one (\"Hid all other apps for you\", \"Keeping the screen awake\").",
                      "Choose \"all apps\" wording or show each app it hid, minimized or quit, with their icons.",
                  ],
                  icons: ["text.bubble.fill", "list.bullet.rectangle.fill", "checkmark.circle.fill"], tint: purple),
        AppUpdate(version: "2.33", date: "November 16th, 2026", title: "Search with icons in focus pick lists",
                  improvements: [
                      "Adding apps or Shortcuts to a focus opens a list with a search box and each app's own icon. It stays open so you can add several.",
                      "Every chip shows its app icon; Shortcuts get a Shortcuts-style icon.",
                  ],
                  fixes: [], features: [],
                  icons: ["magnifyingglass", "square.grid.2x2.fill"], tint: purple),
        AppUpdate(version: "2.32", date: "November 16th, 2026", title: "Pick apps and Shortcuts from a list",
                  improvements: [
                      "Quit apps, Open apps and Run Shortcuts in a focus mode are now pick lists: choose from every app on your Mac or every Shortcut you have. Each one you add shows as its own outlined chip with its icon, and an ✕ to remove it.",
                      "Those boxes are twice as tall.",
                  ],
                  fixes: [],
                  features: [
                      "A focus mode can run more than one Shortcut.",
                  ],
                  icons: ["square.grid.2x2.fill", "square.stack.3d.up.fill"], tint: purple),
        AppUpdate(version: "2.31", date: "November 16th, 2026", title: "Cleaner focus modes, timer or stopwatch",
                  improvements: [
                      "Editing a focus mode is bigger and clearer: every option has its own picture and one line saying what it does.",
                      "Pick the icon for each focus mode from large buttons.",
                      "Removed the Dark / Light choice from focus modes to keep them simple.",
                  ],
                  fixes: [],
                  features: [
                      "A focus can run a Timer or a Stopwatch (or neither).",
                  ],
                  icons: ["stopwatch", "timer", "brain.head.profile"], tint: purple),
        AppUpdate(version: "2.30", date: "November 16th, 2026", title: "Focus in Settings, tabs on two rows",
                  improvements: [
                      "Settings tabs sit on two rows: General, Main Bar, Dragging, Utility Bar and Focus on top; Colors, Master Rules and Update Log below.",
                  ],
                  fixes: [],
                  features: [
                      "New Focus tab in Settings: edit your focus modes and choose how a focus ends (when its timer is done, show hidden apps, pop-up on/off).",
                  ],
                  icons: ["brain.head.profile", "gearshape.fill"], tint: purple),
        AppUpdate(version: "2.29", date: "November 16th, 2026", title: "Brighter drag circle",
                  improvements: [
                      "The circle around the pointer while you drag is bigger and brighter, with a dashed outer ring like the snap spots and a dark edge so it shows on white pages too.",
                  ],
                  fixes: [], features: [],
                  icons: ["circle.dashed", "smallcircle.filled.circle"], tint: cyan),
        AppUpdate(version: "2.28", date: "November 16th, 2026", title: "Snap spots really resize",
                  improvements: [],
                  fixes: [
                      "Dropping a window on a snap spot now makes it that size (left half is really half the screen, left third is a third), not just moves it there. Chrome and similar apps used to ignore the resize.",
                      "The spot under the pointer when you let go is the one used, even if you let go quickly.",
                  ],
                  features: [],
                  icons: ["rectangle.lefthalf.filled", "rectangle.split.3x1"], tint: blue),
        AppUpdate(version: "2.27", date: "November 16th, 2026", title: "Box style: Outlined, Soft or Minimal",
                  improvements: [
                      "The bar is calmer by default: display boxes and the Play / Open box use a faint fill instead of a glowing outline (Soft).",
                  ],
                  fixes: [],
                  features: [
                      "New Box style on the Colours page: Outlined (the old look), Soft, or Minimal (no boxes at all). A box still lights up while you drag something onto it.",
                  ],
                  icons: ["square.dashed", "square.fill", "square"], tint: purple),
        AppUpdate(version: "2.26", date: "November 16th, 2026", title: "One colour for all box outlines",
                  improvements: [
                      "Colours is simpler: the display boxes, the notch and the Play / Open box are all outlines, so one row, Box outlines, colours all of them.",
                  ],
                  fixes: [
                      "Removed the \"same as\" notes. They were more confusing than helpful.",
                  ],
                  features: [],
                  icons: ["paintpalette.fill", "square.dashed"], tint: purple),
        AppUpdate(version: "2.25", date: "November 16th, 2026", title: "Drop circle, smoother snapping, colour flash",
                  improvements: [
                      "Moving from one snap spot to another (left third to left half) switches at once. The old outline never hangs around.",
                      "Only one outline at a time: over a spot you see just the spot. Let go and the window shows again as it moves in.",
                  ],
                  fixes: [
                      "The snap outline no longer blinks or slides up and down while you drag between spots.",
                  ],
                  features: [
                      "A small circle sits around the pointer while you drag. It takes the spot's colour when you're over one, and sinks into it when you let go.",
                      "Picking a colour makes that part of the real bar glow for a second.",
                      "Colours shows a \"same as\" note when two parts share a colour, so you know why they blend.",
                  ],
                  icons: ["circle.dashed", "rectangle.split.3x1", "paintpalette.fill"], tint: cyan),
        AppUpdate(version: "2.24", date: "November 16th, 2026", title: "See what each colour changes",
                  improvements: [], fixes: [],
                  features: [
                      "Every row on the Colours page has a small picture of the bar. The part that row colours is lit in your chosen colour and the rest fades back, so you can see what you're changing as you pick.",
                  ],
                  icons: ["paintpalette.fill", "rectangle.topthird.inset.filled"], tint: purple),
        AppUpdate(version: "2.23", date: "November 16th, 2026", title: "Clearer drop onto a desktop",
                  improvements: [
                      "Dragging an app over a desktop number now says in words what will happen, under the bar: \"Let go: Claude leaves full screen onto Desktop 1\".",
                      "The desktop number gets a dashed white outline and a soft glow instead of a blinding block, so the number stays easy to read.",
                  ],
                  fixes: [], features: [],
                  icons: ["macwindow.and.arrow.down", "1.square"], tint: cyan),
        AppUpdate(version: "2.22", date: "November 16th, 2026", title: "Wi-Fi + Bluetooth pill, drag fixes",
                  improvements: [
                      "Dropping an app onto a desktop number on the bar now makes that number swell, fill bright and glow, so you can clearly see where it's going.",
                      "The New Space circle grows and glows when you drag over it, and its preview is much bigger and brighter.",
                  ],
                  fixes: [
                      "Dragging an app from the bar onto a desktop number now works on the MacBook too, not just the big display.",
                      "The drag spots now show on every display while you hold the drag key.",
                      "Dragging a window onto the bar no longer makes a second New Space. New Space is only the circle at the top.",
                  ],
                  features: [
                      "The Wi-Fi & Bluetooth button shows both icons. Tap one to open its tab straight away.",
                  ],
                  icons: ["wifi", "dot.radiowaves.left.and.right", "plus.rectangle.on.rectangle"], tint: cyan),
        AppUpdate(version: "2.21", date: "November 15th, 2026", title: "Play the right thing, Hide spot, Settings tabs",
                  improvements: [
                      "The Settings tabs (General, Main Bar, Dragging and the rest) have a solid button area, so every click lands.",
                  ],
                  fixes: [
                      "Dragging the play bar on YouTube / YouTube Music works without Chrome's \"Allow JavaScript from Apple Events\" setting: if the page won't move, the same song reopens at the spot you picked. The orange warning is gone.",
                      "With two things playing (say a song and a TV show), pressing Play on one row now plays that one, never the other.",
                      "Settings tabs that wouldn't switch when clicked now switch. The tab row always fits inside the panel, so the end tabs (General, Update Log) aren't half off the edge.",
                  ],
                  features: [
                      "New Hide option for snap spots: drag a window into that circle and the app hides, just like ⌘H.",
                      "New Master Rule: each Now Playing row only ever controls what it shows.",
                  ],
                  icons: ["play.circle.fill", "eye.slash.fill", "gearshape.fill"], tint: Color(red: 1.0, green: 0.42, blue: 0.7)),
        AppUpdate(version: "2.20", date: "November 15th, 2026", title: "Always shows what's playing, snap circles",
                  improvements: [
                      "Each snap spot is now a dashed circle you can see. Drop a window inside a circle to snap it; anywhere else it just moves.",
                      "Settings ▸ Dragging shows the same dashed circles around each spot.",
                  ],
                  fixes: [
                      "A song playing in the YouTube Music app on another display or Space now shows as playing, with its time moving and the wave on the bar.",
                      "Holding the drag key inside a full-screen app no longer shows the snap spots.",
                  ],
                  features: [
                      "Two new Master Rules: what you hear always shows as playing, and snap circles only appear on a desktop.",
                  ],
                  icons: ["waveform", "circle.dashed", "rectangle.3.group.fill"], tint: Color(red: 0.36, green: 0.62, blue: 1.0)),
        AppUpdate(version: "2.19", date: "November 15th, 2026", title: "Smoother, cleaner dragging",
                  improvements: [
                      "The snap dots are built once and just fade in and out, so they no longer flash when you tap or hold Option.",
                      "The window's picture fades into the dragged copy instead of popping in.",
                      "The blue snap box hides cleanly and never blinks when you move between spots quickly.",
                  ],
                  fixes: [
                      "The window no longer jumps a little at the very start of a drag.",
                      "Quickly pressing and releasing Option no longer leaves the dots half-shown.",
                  ],
                  features: [],
                  icons: ["sparkles", "wand.and.stars", "circle.grid.3x3.fill"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.18", date: "November 15th, 2026", title: "See the snap spots",
                  improvements: [
                      "A window dropped on the bar now always becomes the last Space, wherever you drop it, so other apps no longer open and close one after another to make room.",
                  ],
                  fixes: [],
                  features: [
                      "Hold Option and the snap spots appear on your screen as glowing dots with labels, so you know exactly where to drag.",
                      "The top-middle spot is now always \"New Space\": drag a window there and it becomes its own Space. It's locked in Settings so it can't be changed.",
                  ],
                  icons: ["circle.grid.3x3.fill", "plus.rectangle.on.rectangle", "lock.fill"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.17", date: "November 15th, 2026", title: "Better snapping",
                  improvements: [
                      "Snap spots are bigger and easier to hit, and once one shows it doesn't flicker off if your hand wobbles.",
                      "The blue snap box glides between spots and says what it'll do (like \"Left half\").",
                      "When you let go, the window glides into its spot instead of jumping.",
                      "The snap settings are now one big picture of your screen: tap a dot to pick a spot, see exactly where windows will go, and choose a layout from the tiles underneath.",
                  ],
                  fixes: [],
                  features: [],
                  icons: ["rectangle.3.group.fill", "hand.tap.fill", "sparkles"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.16", date: "November 15th, 2026", title: "Snap spots and drop spots",
                  improvements: [
                      "Dragging is lighter and smoother: the copy of the window no longer blurs what's behind it as it moves.",
                  ],
                  fixes: [],
                  features: [
                      "Drag a window into any edge or corner of the screen and a glowing box shows where it'll snap; let go and it takes that spot.",
                      "Settings ▸ Dragging has a picture of the screen with a picker on each of the 8 spots (corners and the middle of each edge). Choose a layout for each, or None.",
                      "Drop a window on a particular spot on the bar to choose where its new Space goes, between the apps already there and on whichever display you drop it.",
                  ],
                  icons: ["rectangle.3.group.fill", "macwindow.on.rectangle", "plus.rectangle.on.rectangle"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.15", date: "November 15th, 2026", title: "Dragging you can feel",
                  improvements: [
                      "A grabbed window lifts off the screen with a soft spring and a glow, and settles smoothly when you let go.",
                  ],
                  fixes: [],
                  features: [
                      "Drag a window over the bar and it shrinks into a glowing \"New Space\" tile, so you can see it's about to become a Space.",
                      "Let go on the bar and it zips into the bar, and the bar says \"App → new Space\".",
                  ],
                  icons: ["sparkles", "plus.rectangle.on.rectangle", "menubar.rectangle"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.14", date: "November 15th, 2026", title: "Instant dragging",
                  improvements: [
                      "Option-drag is now instant: a see-through copy of the window sticks to your pointer, and the window jumps there the moment you let go.",
                  ],
                  fixes: [
                      "No more lag while dragging, whatever app the window belongs to.",
                  ],
                  features: [],
                  icons: ["bolt.fill", "macwindow.on.rectangle", "cursorarrow.motionlines"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.13", date: "November 15th, 2026", title: "Even faster dragging",
                  improvements: [
                      "Option-drag now runs on its own, so the rest of the app can never slow your mouse or the window down.",
                  ],
                  fixes: [
                      "The ⌥ badge now shows the moment you hold the key while resting on something, and sticks to your pointer the whole time you drag.",
                  ],
                  features: [],
                  icons: ["hare.fill", "option", "cursorarrow.motionlines"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.12", date: "November 15th, 2026", title: "Fast, smooth window dragging",
                  improvements: [
                      "Holding Option and dragging a window is now fast and smooth: the window keeps up with your pointer instead of lagging behind.",
                      "Your mouse never slows down while you drag.",
                  ],
                  fixes: [],
                  features: [
                      "Hold the drag key and a small ⌥ badge appears beside your pointer, so you know you can grab any window.",
                  ],
                  icons: ["macwindow.and.cursorarrow", "hare.fill", "option"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.11", date: "November 15th, 2026", title: "Drag any window onto the bar",
                  improvements: [
                      "If the bar gets wider while the panel is open (like when you start the stopwatch), the panel now grows with it smoothly.",
                  ],
                  fixes: [
                      "Split View apps now show on the bar in the same order as on screen (left app on the left).",
                      "The bar now always shows on every Space, including full-screen apps like Claude and Premiere Pro and newly made Split Views.",
                  ],
                  features: [
                      "Hold Option and drag any window from anywhere on it, not just the top.",
                      "Drop that window on the bar and it becomes its own full-screen Space.",
                      "New Dragging page in Settings: turn it on or off and pick the key to hold (Option, Shift, Control or Command).",
                  ],
                  icons: ["macwindow.and.cursorarrow", "rectangle.split.2x1.fill", "stopwatch"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.10", date: "November 15th, 2026", title: "A smoother drop",
                  improvements: [
                      "When you let go, the app glides from your pointer straight into its new place in one smooth motion.",
                      "The other apps settle with the same motion, so nothing moves at a different speed.",
                      "An app dropped on another display fades out where you let go and grows into its new spot.",
                  ],
                  fixes: [
                      "The moved app no longer flashes when macOS finishes the move.",
                  ],
                  features: [],
                  icons: ["hand.draw.fill", "wind", "sparkles"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.9", date: "November 15th, 2026", title: "Apps slide aside while you drag",
                  improvements: [
                      "While you drag an app, the others slide aside to open a space exactly where it will land.",
                      "The space it came from closes up behind it, and a display's box stretches or shrinks as apps move in or out.",
                  ],
                  fixes: [
                      "The drop spot no longer jumps around while the apps are moving.",
                  ],
                  features: [
                      "Sliding apps replace the thin line that used to show the drop spot.",
                  ],
                  icons: ["arrow.left.and.right", "hand.draw.fill", "rectangle.split.3x1"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.8", date: "November 15th, 2026", title: "Faster swaps when you drag",
                  improvements: [
                      "Swapping two full-screen apps now moves just one of them, so it's about 2 seconds instead of 5 to 7.",
                      "Each step starts the moment macOS is ready instead of waiting a fixed time.",
                  ],
                  fixes: [
                      "An app no longer gets stuck out of full screen if macOS was still animating when it was asked to go back.",
                  ],
                  features: [
                      "New master rule: dragging is always smooth.",
                  ],
                  icons: ["hand.draw.fill", "bolt.fill", "arrow.left.arrow.right"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.7", date: "November 15th, 2026", title: "Drag your full-screen apps around the bar",
                  improvements: [
                      "While you drag, a cyan line shows exactly where the app will land.",
                      "The display box you're over glows brighter, so you always know which display you're dropping on.",
                  ],
                  fixes: [
                      "Split View pairs (two apps sharing one box) stay together: they can't be dragged, and moving another app never pulls them apart.",
                  ],
                  features: [
                      "Drag a full-screen app between two others to move it there, on the same display or another one.",
                      "Drop a full-screen app on a display number to take it out of full screen onto that desktop.",
                      "Settings ▸ Main Bar ▸ Spaces has a new Drag box with pictures of what you can and can't do, and one on/off switch.",
                  ],
                  icons: ["hand.draw.fill", "arrow.left.arrow.right", "rectangle.split.3x1"], tint: Color(red: 0.25, green: 0.88, blue: 1.0)),
        AppUpdate(version: "2.6", date: "November 15th, 2026", title: "Everything lights up when you rest on it",
                  improvements: [
                      "Play / Pause reacts right away: it reads the player's own button in a third of a second instead of waiting 1.5 seconds.",
                      "Scrubbing is instant: the bar jumps where you let go and the song catches up in the background.",
                      "The play bar is thicker and red.",
                      "Low Power Mode asks for your password only the first time.",
                  ],
                  fixes: [
                      "Play / Pause no longer shows the opposite state after a song changes.",
                      "Scrubbing no longer freezes the panel.",
                  ],
                  features: [
                      "Hover highlight: every part of the bar lifts up and glows in its own colour when you rest on it.",
                  ],
                  icons: ["cursorarrow.rays", "playpause.fill", "slider.horizontal.below.rectangle"], tint: Color(red: 1.0, green: 0.42, blue: 0.7)),
        AppUpdate(version: "2.5", date: "November 15th, 2026", title: "Play buttons that tell the truth, and much bigger icons",
                  improvements: [
                      "Icons on the bar are about twice as big, and the Small / Medium / Large sizes are all bigger.",
                      "Layouts on Home sit two per row, so every button shows its whole name.",
                      "\"Open on Home\" is now called Quick View.",
                  ],
                  fixes: [
                      "The Play / Pause button no longer shows the opposite of what's happening in YouTube Music.",
                      "Pressing Play no longer starts a different song from the queue by mistake.",
                      "Play / Pause works for YouTube Music without Chrome's JavaScript setting, so it doesn't matter when Chrome turns it off.",
                  ],
                  features: [],
                  icons: ["playpause.fill", "plus.magnifyingglass", "square.grid.2x2.fill"], tint: pink),
        AppUpdate(version: "2.4", date: "November 15th, 2026", title: "Sleek neon bar, smart arranging and Low Power Mode",
                  improvements: [
                      "Every box on the bar has a cleaner, stronger neon glow.",
                      "The highlight on the Space you're in is slimmer and neater.",
                      "Opening and closing the panel is smoother. It shrinks back into the notch instead of just vanishing.",
                  ],
                  fixes: [
                      "The panel no longer jumps back to Home halfway through closing.",
                      "When an app has lots of menus (like Chrome), the island never covers them. Your displays move to the right side instead.",
                  ],
                  features: [
                      "Display 1 sits left of the notch and your other displays sit right of it.",
                      "Auto-arrange has an arrow: pick an arrangement from pictures (centre, halves, thirds, quarters and more).",
                      "Low Power Mode switch on the Batteries page and in the battery pop-up (password only the first time).",
                      "Master Rules page: things the app always does, like closing when you open a link.",
                      "This Update Log!",
                  ],
                  icons: ["sparkles", "rectangle.split.3x1.fill", "bolt.badge.automatic.fill"], tint: cyan),
        AppUpdate(version: "2.3", date: "November 14th, 2026", title: "Wi-Fi lists, Minimize all Spaces and a live play bar",
                  improvements: ["Wi-Fi and Bluetooth show their lists right in the pop-up.", "Layouts in the dropdown each have a small picture."],
                  fixes: ["Minimize all (Spaces) visits each Space that won't close on its own.", "The notch outline and the boxes no longer touch."],
                  features: ["Drag the play bar to jump around in songs playing in web players.", "The notch is now the open button, with a glowing outline.", "Colors tab: pick the colour of every outline on the bar."],
                  icons: ["wifi", "arrow.down.right.and.arrow.up.left", "music.note"], tint: blue),
        AppUpdate(version: "2.2", date: "November 14th, 2026", title: "Minimize everything in one click",
                  improvements: ["Layouts sit in one tidy row on Home."],
                  fixes: [],
                  features: ["Minimize all (desktop) hides every window on your desktop.", "Minimize all (Spaces) closes every full-screen app on every display."],
                  icons: ["rectangle.compress.vertical", "arrow.down.right.and.arrow.up.left"], tint: purple),
        AppUpdate(version: "2.1", date: "November 14th, 2026", title: "Focus modes and smarter Spaces",
                  improvements: ["Layouts show in two rows, with a hidden section for ones you don't use.", "Two apps side by side share one Space box."],
                  fixes: ["The island moves out of the way of app menus."],
                  features: ["Wi-Fi and Bluetooth controls like Control Center.", "Focus modes."],
                  icons: ["moon.fill", "square.split.2x1.fill"], tint: purple),
        AppUpdate(version: "2.0", date: "November 14th, 2026", title: "The utility bar",
                  improvements: ["Settings has tabs inside tabs, so things are easier to find.", "Every Settings section has a little picture explaining it."],
                  fixes: ["Batteries no longer get cut off in the pop-up."],
                  features: ["Utility bar: small buttons at the bottom of Home that open a page as a pop-up.", "Choose what shows beside the arrow on the bar."],
                  icons: ["square.grid.3x1.below.line.grid.1x2.fill", "slider.horizontal.3"], tint: green),
        AppUpdate(version: "1.9", date: "November 14th, 2026", title: "Batteries bar and the Clock",
                  improvements: ["Timer is now called Clock.", "Pick which shows first on the bar: the clock or the music."],
                  fixes: ["Play and skip no longer pull the browser tab to the front."],
                  features: ["Batteries bar: your Mac, AirPods (left, right and case) and keyboard, with hide and show.", "The play bar works for YouTube Music."],
                  icons: ["battery.75percent", "airpodspro", "timer"], tint: green),
        AppUpdate(version: "1.8", date: "November 14th, 2026", title: "Now Playing page",
                  improvements: ["Every music player uses the same card.", "Smoother opening and closing."],
                  fixes: ["The Now Playing tile stopped blinking."],
                  features: ["Now Playing page with play, pause and skip for every tab.", "Hover bar: rest on the island for quick controls."],
                  icons: ["music.note.list", "play.fill"], tint: pink),
        AppUpdate(version: "1.7", date: "November 14th, 2026", title: "The island joins the notch",
                  improvements: ["New look: gradients, glass cards and glowing icons."],
                  fixes: ["The island is centred across the notch."],
                  features: [],
                  icons: ["capsule.fill", "paintbrush.fill"], tint: purple),
        AppUpdate(version: "1.6", date: "November 14th, 2026", title: "Apple-style Now Playing",
                  improvements: ["YouTube songs show their picture and the artist."],
                  fixes: ["On the MacBook the island sits right beside the notch."],
                  features: ["Pages settings: choose what's on Home."],
                  icons: ["music.note", "photo.fill"], tint: pink),
        AppUpdate(version: "1.5", date: "November 14th, 2026", title: "Music from your browser and window layouts",
                  improvements: ["Bigger arrow and brighter boxes."],
                  fixes: [],
                  features: ["Sees music playing in any browser tab or web app.", "A wave that moves to the beat.", "Layouts page: snap windows into halves and thirds."],
                  icons: ["waveform", "rectangle.split.2x1.fill"], tint: blue),
        AppUpdate(version: "1.4", date: "November 14th, 2026", title: "One page per button",
                  improvements: ["Faster Space switching (with a classic option)."],
                  fixes: [],
                  features: ["Pages for Sound, Mic, Brightness, Wi-Fi, Bluetooth, Keep Awake, Dark Mode and Timer."],
                  icons: ["square.grid.2x2.fill", "speaker.wave.2.fill"], tint: blue),
        AppUpdate(version: "1.3", date: "November 14th, 2026", title: "Cleaner Space boxes",
                  improvements: ["Boxes show the desktop number and your full-screen apps only."],
                  fixes: ["No more repeated Accessibility pop-ups."],
                  features: ["A glowing outline on the app you're using."],
                  icons: ["rectangle.on.rectangle", "sparkles"], tint: cyan),
        AppUpdate(version: "1.2", date: "November 14th, 2026", title: "Pop-ups and keyboard control",
                  improvements: ["One box per display."],
                  fixes: ["Permissions are remembered between updates."],
                  features: ["Little pop-ups when the song or speaker changes.", "Scroll on the island to change the volume.", "Control everything from the keyboard."],
                  icons: ["keyboard", "bell.fill"], tint: yellow),
        AppUpdate(version: "1.1", date: "November 14th, 2026", title: "App icons and Settings",
                  improvements: ["Sound, Now Playing and the mic are together."],
                  fixes: [],
                  features: ["Space boxes with app icons.", "Settings pages.", "Keyboard shortcuts."],
                  icons: ["gearshape.fill", "app.fill"], tint: orange),
        AppUpdate(version: "1.0", date: "November 14th, 2026", title: "Melcolm All-in-One is born",
                  improvements: [],
                  fixes: [],
                  features: ["A notch island showing your Spaces.", "Sound, now playing, a timer and your Mac's status in one place."],
                  icons: ["sparkles", "macbook"], tint: orange),
    ]
}

/// Which tab each update shows and which page you're on (kept while the app runs).
final class UpdateLogState: ObservableObject {
    static let shared = UpdateLogState()
    @Published var tab: [String: Int] = [:]
    @Published var page = 0
}

struct UpdateLogPage: View {
    @ObservedObject var m = UpdateLogState.shared

    var body: some View {
        let list = UpdateLog.all
        let pages = max(1, Int(ceil(Double(list.count) / Double(UpdateLog.perPage))))
        let page = min(m.page, pages - 1)
        let slice = Array(list.dropFirst(page * UpdateLog.perPage).prefix(UpdateLog.perPage))
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(list.count) updates").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                pager(page, pages)
            }
            ForEach(slice) { u in UpdateCard(u: u, tab: Binding(get: { m.tab[u.version] ?? Self.firstTab(u) }, set: { m.tab[u.version] = $0 })) }
            HStack { Spacer(); pager(page, pages) }
        }
    }

    static func firstTab(_ u: AppUpdate) -> Int { !u.improvements.isEmpty ? 0 : !u.fixes.isEmpty ? 1 : 2 }

    func pager(_ page: Int, _ pages: Int) -> some View {
        HStack(spacing: 6) {
            Button { m.page = max(0, page - 1) } label: { Image(systemName: "chevron.left") }.disabled(page == 0)
            ForEach(0 ..< pages, id: \.self) { i in
                Button { m.page = i } label: {
                    Text("\(i + 1)").font(.system(size: 11, weight: .bold, design: .rounded))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(i == page ? AnyShapeStyle(accent) : AnyShapeStyle(.white.opacity(0.07))))
                }
            }
            Button { m.page = min(pages - 1, page + 1) } label: { Image(systemName: "chevron.right") }.disabled(page >= pages - 1)
        }
        .buttonStyle(.plain).font(.system(size: 10, weight: .bold))
    }
}

/// One update: version, date, title, three tabs (Improvements · Fixes · New features), then its picture.
struct UpdateCard: View {
    let u: AppUpdate
    @Binding var tab: Int

    var body: some View {
        let groups: [(String, String, [String], Color)] = [
            ("Improvements", "arrow.up.circle.fill", u.improvements, Color(red: 0.25, green: 0.88, blue: 1.0)),
            ("Fixes", "wrench.and.screwdriver.fill", u.fixes, Color(red: 1.0, green: 0.62, blue: 0.3)),
            ("New features", "sparkles", u.features, Color(red: 0.75, green: 0.52, blue: 1.0)),
        ]
        let cur = groups[tab]
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("V\(u.version)").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(u.tint)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(u.tint.opacity(0.14)).overlay(Capsule().strokeBorder(u.tint.opacity(0.5), lineWidth: 1)))
                Spacer()
                Text(u.date).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
            }
            Text(u.title).font(.system(size: 14, weight: .heavy)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(0 ..< 3, id: \.self) { i in
                    let g = groups[i]; let on = i == tab
                    Button { tab = i } label: {
                        HStack(spacing: 5) {
                            Text(g.0).font(.system(size: 11, weight: .bold))
                            Text("\(g.2.count)").font(.system(size: 10, weight: .heavy, design: .rounded))
                                .frame(minWidth: 16, minHeight: 16)
                                .background(Circle().fill(on ? g.3.opacity(0.3) : .white.opacity(0.08)))
                        }
                        .foregroundStyle(on ? .white : .white.opacity(g.2.isEmpty ? 0.3 : 0.7))
                        .padding(.horizontal, 9).frame(height: 26)
                        .background {
                            let r = RoundedRectangle(cornerRadius: 8, style: .continuous)
                            r.fill(on ? g.3.opacity(0.16) : .white.opacity(0.04))
                            r.strokeBorder(on ? g.3 : .white.opacity(0.12), lineWidth: on ? 1.3 : 1)
                        }
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(g.2.isEmpty)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if cur.2.isEmpty {
                    Text("Nothing here in this update.").font(.system(size: 12)).foregroundStyle(.tertiary)
                }
                ForEach(Array(cur.2.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: cur.1).font(.system(size: 10, weight: .bold)).foregroundStyle(cur.3)
                        Text(line).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.18), value: tab)
            // The same picture for all three tabs.
            HStack(spacing: 10) {
                ForEach(u.icons, id: \.self) { ic in
                    Image(systemName: ic).font(.system(size: 20, weight: .semibold)).symbolRenderingMode(.hierarchical)
                        .foregroundStyle(u.tint)
                        .frame(width: 52, height: 44)
                        .background(NeonBox(color: u.tint, radius: 11, strength: 0.6))
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [u.tint.opacity(0.12), Color(white: 0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.085))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.09), lineWidth: 1)))
    }
}

// MARK: - Master Rules: things the app always does, everywhere

struct MasterRule: Identifiable {
    var id: String { title }
    let icon: String, title: String, detail: String
    static let all: [MasterRule] = [
        MasterRule(icon: "keyboard.badge.ellipsis", title: "The keyboard is never blocked by surprise",
                   detail: "Keyboard Block always starts off when the app opens, and the mouse or trackpad can always turn it off from the page or the utility bar."),
        MasterRule(icon: "character.cursor.ibeam", title: "Typing never fires a shortcut",
                   detail: "While you're typing in a text box (naming a focus workflow, a search box, a message), every key just types. Space won't play or pause music, numbers won't switch Spaces, arrows won't change the volume. The only shortcut that still works is the one that opens and closes the panel, whatever keys you set it to."),
        MasterRule(icon: "arrow.up.forward.app.fill", title: "Opening something outside closes the panel",
                   detail: "Click the artwork, a link, a settings button, a shortcut or anything that opens another app, and the panel closes while that thing opens."),
        MasterRule(icon: "cursorarrow.rays", title: "Whatever you rest on lights up",
                   detail: "Rest the pointer on anything in the bar (a display number, an app, the music, the arrow, the notch or the island itself) and it lifts up a little and glows in the colour you picked for it in Colors."),
        MasterRule(icon: "menubar.rectangle", title: "App menus are never covered",
                   detail: "If an app's menus (File, Edit, View…) would run under the island, your displays move to the right of the notch instead. The same goes for the open panel: it starts at the notch, so it never covers an app's menus."),
        MasterRule(icon: "arrow.up.left.and.arrow.down.right", title: "The bar only resizes when it has to",
                   detail: "The bar and the open panel keep the same size. They only grow when something new has to fit, like another display, a timer or a song. Switching apps never changes the size: when menus are in the way the bar slides over to the right side of the notch instead."),
        MasterRule(icon: "plus.rectangle.on.rectangle", title: "A dragged window always becomes the last Space",
                   detail: "Drop a window from your desktop onto the bar, or onto the top-middle New Space spot, and it always becomes the last Space on that display, wherever you let go. Nothing else opens, closes or moves to make room."),
        MasterRule(icon: "hand.draw.fill", title: "Dragging is always smooth",
                   detail: "Anything you drag on the bar follows your pointer, the other apps slide aside to make room where it will land, and the bar shows the new order the moment you let go while macOS catches up. Only what has to move moves, so a swap is one quick step."),
        MasterRule(icon: "waveform", title: "If you can hear it, it shows as playing",
                   detail: "Whenever sound is playing, its card shows the Pause button, its time keeps moving, and the bar shows the music note and wave. This holds even when the player is on another display or Space and its page stops reporting. When nothing has been playing for a few seconds, nothing shows as playing. A Pause you just pressed always wins: the button stays on Play even while the browser takes a few seconds to say the sound stopped."),
        MasterRule(icon: "slider.horizontal.below.rectangle", title: "The play bar only glides forward",
                   detail: "The time and the red bar move smoothly with the song. They never tick a second back and then forward again. They only jump when you jump (dragging the bar) or the song changes."),
        MasterRule(icon: "circle.dashed", title: "Snap circles show where your pointer is",
                   detail: "Holding the drag key always shows the dashed snap circles, full-screen apps included, but only on the display your pointer is on. Move the pointer to another display and the circles move with it. Drag a full-screen app onto a circle and it leaves full screen and takes that spot. A window only snaps when you drop it inside a circle."),
        MasterRule(icon: "play.circle.fill", title: "Each player controls only itself",
                   detail: "Play, Pause, Next, Back and the play bar on a Now Playing row only ever act on the exact thing that row shows. If the app can't reach that one directly, it does nothing rather than risk starting something else."),
        MasterRule(icon: "keyboard.badge.ellipsis", title: "Setting a hotkey pauses every other shortcut",
                   detail: "While a Custom hotkey is waiting for your keys, all hotkeys, double-taps and the arrow keys are off, so the keys you press only set the new hotkey. Press keys to save it, or click anywhere (or press Esc) to cancel. Everything switches back on straight away."),
        MasterRule(icon: "slider.horizontal.3", title: "Utility pop-ups open above and stay open",
                   detail: "A pop-up from the utility bar (Clock, Sound and Microphone, Wi-Fi and Bluetooth, Battery) always opens above the utility bar, never below the menu bar. It stays open while your mouse moves into it, until you click its button again, click outside it, or press Esc."),
        MasterRule(icon: "arrow.left.and.right.square", title: "The bar never wastes space or covers menus",
                   detail: "Each side of the notch is only as wide as what it holds. An empty side stays slim, so the bar never reaches over an app's menus (Chrome's File, Edit, View) and shows no empty black space."),
        MasterRule(icon: "rectangle.dashed", title: "A window is never cut off by the edge of the screen",
                   detail: "A window can land in a corner or against an edge, that's fine. What never happens is part of it hanging off the screen. Drop a window anywhere, snap it to a third, a half, a corner or into a Split, Triple or Quad view, and all of it stays visible on the screen you dropped it on. If an app can't get small enough for its spot, it takes a little more room towards the middle instead of sticking out."),
        MasterRule(icon: "arrow.right.circle.fill", title: "One movement, then done",
                   detail: "Snapping a window, or arranging a Split, Triple or Quad view, is always one clean move per window straight to its final spot. Windows never go to the middle first, swap sides or get moved again afterwards. You get exactly the layout you drop on, even if fewer windows are open than the view holds."),
    ]
}

struct MasterRulesPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("These always happen, everywhere in the app. More will be added as the app grows.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(MasterRule.all.enumerated()), id: \.offset) { i, r in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(accent)
                        .frame(width: 26, height: 26).background(NeonBox(color: accent, radius: 8, strength: 0.5))
                    VStack(alignment: .leading, spacing: 3) {
                        Label(r.title, systemImage: r.icon).font(.system(size: 13, weight: .bold))
                        Text(r.detail).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.04)))
            }
        }
    }
}
