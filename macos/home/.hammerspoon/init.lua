local dir = os.getenv("HOME") .. "/.config/hammerspoon/"
Define = dofile(dir .. "define.lua")
dofile(dir .. "forward-pdfs.lua")
hs.autoLaunch(true)
