.pragma library

function choice(key, label, labels, values) {
    return {key, label, kind:"choice", labels, values:values || labels.map(x => x.toLowerCase())}
}
function toggle(key,label) { return {key, label, kind:"switch"} }
function range(key,label,min,max,unit) { return {key,label,min,max,unit:unit ?? "%",kind:"range"} }
const fonts = ["Flex","Inter","Geist","Mono"]
const identities = [
    ["Abyss","#8eaff1",14,-30,12,"raised","glow","clean","soft","capsule",106],
    ["Afterglow","#edaf99",34,48,0,"soft","inset","frost","liquid","capsule",92],
    ["Crimson","#ff8c95",30,10,32,"pop","line","clean","pop","rounded",116],
    ["Frost","#b1deef",18,-45,7,"soft","line","frost","liquid","squircle",95],
    ["Solstice","#edb968",42,56,8,"raised","auto","paper","expressive","capsule",100],
    ["Verdant","#82b89e",25,-6,4,"soft","inset","grain","soft","squircle",96]
].map(([name,color,materialTint,materialWarmth,materialContrast,materialElevation,materialEdge,materialTexture,buttonLook,islandShape,stylePace]) =>
    ({name,color,values:{materialTint,materialWarmth,materialContrast,materialElevation,materialEdge,materialTexture,buttonLook,islandShape,stylePace}}))

function sections() {
    return [
        {id:"island", icon:"page_control", title:"Island", rows:[
            choice("islandShape","Shape",["Capsule","Squircle","Rounded"]),
            toggle("barAttached","Attach to screen edge"),
            choice("islandDensity","Spacing",["Compact","Balanced","Spacious"]),
            choice("islandClock","Clock face",["Flex","Nothing","Iris","Mono"]),
            choice("clockPunctuation","Separator",["Static","Breathe","Blink","Minimal"]),
            choice("islandWorkspace","Workspaces",["Dots","Liquid","Dashes","Numbers"]),
            choice("islandBattery","Battery",["Capsule","Ring","Percent","Segments"]),
            toggle("fluidMotion","Fluid motion"),
            range("stylePace","Animation speed",75,130)
        ]},
        {id:"buttons",icon:"buttons_alt",title:"Buttons",rows:[
            choice("buttonLook","Button style",["M3 Expressive","Sekai Pop","Soft","Liquid","Minimal"],["expressive","pop","soft","liquid","minimal"]),
            toggle("buttonRipple","Ripple on press"),toggle("buttonLift","Lift on hover")
        ]},
        {id:"surface",icon:"layers",title:"Surfaces",rows:[
            range("materialTint","Tint",0,100),range("materialWarmth","Warmth",-100,100,""),range("materialContrast","Contrast",-100,100,""),
            choice("materialAccent","Accent emphasis",["Auto","Controls","Icons","Text","Cards"]),
            choice("materialElevation","Elevation",["Flat","Soft","Raised","Pop"]),
            choice("materialTexture","Texture",["Clean","Grain","Paper","Frost"]),
            choice("materialEdge","Edge",["Auto","None","Line","Glow","Inset"]),
            toggle("barGlassEnabled","Glass"),choice("barGlassBehind","Glass source",["Dynamic","Wallpaper"],["compositor","wallpaper"]),
            range("dynamicGlassBlur","Dynamic blur",0,250,"×"),range("dockGlassBlur","Wallpaper blur",0,64," px"),
            range("dockGlassTint","Opacity",0,95),range("glassSaturation","Saturation",0,175),range("dockGlassRim","Rim",0,200),
            range("dockGlassBevel","Bevel",4,160," px"),range("dockGlassDepth","Depth",0,400,""),
            range("dockGlassIor","Refraction",100,250,"×"),range("dockGlassDispersion","Dispersion",0,100),
            range("dockGlassBulge","Bulge",0,20),range("dockGlassAdapt","Adaptation",0,100)
        ]},
        {id:"type",icon:"text_fields",title:"Typography",rows:[
            choice("styleFamily","Interface typeface",fonts),range("styleWeight","Weight",300,650,""),
            range("styleTracking","Letter spacing",-5,12,""),range("styleRound","Roundness",0,100),
            choice("styleNumbers","Numerals",["Tabular","Natural","Mono"]),
            choice("lyricFamily","Lyrics typeface",fonts),range("lyricSize","Lyrics size",11,17," px")
        ]},
        {id:"lock",icon:"lock",title:"Lock screen",rows:[
            choice("lockScene","Background",["Mountains","Wallpaper"]),
            toggle("lockDepth","Foreground depth"),
            choice("lockTypeface","Clock face",fonts),range("lockClockSize","Clock size",65,140),
            range("lockWidth","Clock width",72,125),range("lockWeight","Weight adjustment",-150,250,""),
            choice("lockPosition","Clock position",["Left","Center","Right"]),
            choice("lockWeather","Weather",["Above","Below","Hidden"]),
            choice("lockDetails","Status area",["Both","Battery","Network","Hidden"]),
            choice("lockAlerts","Notifications",["Stack","Compact","Count"])
        ]},
        {id:"audio",icon:"graphic_eq",title:"Visualizer",rows:[
            toggle("wingEnabled","Audio visualizer"),
            choice("wingStyle","Style",["Bars","Filled","Mirror","Ribbon","Line"],["bars","hybrid","mirror","ribbon","line"]),
            choice("wingSpan","Coverage",["Bounded","Screen","Behind bar"],["bounded","screen","bleed"]),
            choice("wingPalette","Gradient",["Theme","Album","Custom"]),
            choice("wingDirection","Direction",["Outward","Inward","Across"],["out","in","across"]),
            range("wingColorA","First hue",0,359,"°"),range("wingColorB","Middle hue",0,359,"°"),range("wingColorC","Last hue",0,359,"°"),
            choice("wingTips","Bar tips",["Round","Sharp","Taper"]),
            range("wingGlow","Glow",0,100),choice("wingRest","When paused",["Fade","Line"]),
            range("wingLow","Bass",0,200),range("wingMid","Midrange",0,200),range("wingHigh","Treble",0,200),
            range("wingResponse","Response",0,100),range("wingSmoothing","Smoothing",0,6,""),
            range("wingLength","Length",60,520," px"),range("wingGap","Gap",0,64," px"),
            range("wingHeight","Height",10,100),range("wingOpacity","Opacity",10,100),range("wingFade","Edge fade",0,100),
            range("wingDensity","Spacing",4,20," px")
        ]},
        {id:"notifications",icon:"notifications",title:"Notifications",rows:[
            choice("bannerLook","Notification style",["Liquid","Compact","Expressive","Glass","Minimal"]),
            range("bannerWidth","Maximum width",320,480," px"),
            range("bannerSeconds","Display time",3,15," s")
        ]},
        {id:"dock",icon:"dock_to_bottom",title:"Dock",rows:[
            toggle("dockEnabled","Show dock"),toggle("dockAutoHide","Auto-hide"),
            toggle("dockShowRunning","Running apps"),toggle("dockShowTooltips","Tooltips"),
            choice("dockPlacement","Position",["Floating","Attached","Clear"]),
            choice("dockAnimation","Entrance",["Slide","Rise","Fade"]),toggle("dockMagnify","Magnify on hover"),range("dockZoom","Magnification",100,145),
            toggle("dockShowIndicators","Running indicators"),choice("dockMark","Indicator",["Dots","Underline","Glow","Pill"]),
            toggle("dockIconTiles","Icon backgrounds"),choice("dockTileShape","Tile shape",["Rounded","Circle","Square"]),
            range("dockIconSize","Icon size",28,64," px"),range("dockIconPadding","Icon padding",0,14," px"),
            range("dockSpacing","Spacing",2,28," px"),
            range("dockRadius","Corner radius",6,44," px"),range("dockBottomMargin","Bottom gap",0,40," px"),
            toggle("dockGlassEnabled","Dock glass"),choice("dockGlassBehind","Glass source",["Dynamic","Wallpaper"],["compositor","wallpaper"])
        ]},
        {id:"identities",icon:"palette",title:"Theme identities",rows:[toggle("followIdentity","Follow the selected theme")]},
        {id:"presets",icon:"bookmarks",title:"My presets",rows:[]}
    ]
}
