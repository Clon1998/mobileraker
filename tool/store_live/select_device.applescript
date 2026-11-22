-- Shows the simulator (name, OS version, e.g. "iPhone 17 Pro Max" "26.0") in DeviceHub's front window, opening one if
-- needed, so DeviceHub's Controls menu (Lock, Home) acts on it. Xcode 27 has no Simulator.app, DeviceHub replaces it.
-- Returns the window's name, or "not found: ..." when the simulator could not be shown (the caller must not lock then,
-- it would lock whichever simulator the window shows).
on run argv
  set deviceName to item 1 of argv
  set osVersion to item 2 of argv
  tell application "DeviceHub" to activate
  delay 0.5
  tell application "System Events" to tell process "DeviceHub"
    if (count of windows) is 0 then click menu item "New Window" of menu "File" of menu bar 1
    delay 1
    set o to outline 1 of scroll area 1 of group 1 of splitter group 1 of group 1 of splitter group 1 of group 1 of window 1
    -- The window is named "<device> – iOS <version>".
    set wanted to deviceName & " – iOS " & osVersion
    if name of window 1 is wanted then return wanted
    set targetIndex to 0
    set selectedIndex to 0
    set i to 0
    repeat with r in rows of o
      set i to i + 1
      try
        set texts to static texts of UI element 1 of r
        if (name of item 1 of texts is deviceName) and (name of item 2 of texts is osVersion) then set targetIndex to i
      end try
      if value of attribute "AXSelected" of r then set selectedIndex to i
    end repeat
    if targetIndex is 0 then return "not found: no row " & wanted
    -- Setting AXSelected or clicking the row no longer switches the device (DeviceHub of Xcode 27.1); the arrow keys
    -- in the focused sidebar do.
    set focused of o to true
    delay 0.3
    if selectedIndex is 0 then set selectedIndex to 1
    set steps to targetIndex - selectedIndex
    set n to steps
    if n < 0 then set n to -n
    repeat n times
      if steps > 0 then
        key code 125 -- down
      else
        key code 126 -- up
      end if
      delay 0.3
    end repeat
    delay 2
    if (count of windows) is 0 then return "not found: DeviceHub has no window (is the Mac screen locked?)"
    if name of window 1 is not wanted then return "not found: window shows " & (name of window 1)
    return wanted
  end tell
end run
