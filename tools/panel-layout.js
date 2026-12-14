// Windows 11 taskbar: [weather] ... [Start Search TaskView | apps] ... [tray][clock][show desktop]
var old = panels();
for (var i = 0; i < old.length; ++i) old[i].remove();

var p = new Panel;
p.location = "bottom";
p.height = 48;
p.floating = false;
p.hiding = "none";
p.alignment = "center";
p.lengthMode = "fill";

var w = p.addWidget("org.kde.plasma.weather");
// weather: pick your town in the widget settings
w.currentConfigGroup = ["Appearance"];
w.writeConfig("showTemperatureInCompactMode", true);
w.writeConfig("showTemperatureInBadge", false);

p.addWidget("org.kde.plasma.panelspacer");

var s = p.addWidget("org.local.win11start");

var t = p.addWidget("org.kde.plasma.icontasks");
t.currentConfigGroup = ["General"];
t.writeConfig("launchers", ["preferred://filemanager", "preferred://browser", "applications:org.telegram.desktop.desktop", "applications:systemsettings.desktop"]);
t.writeConfig("indicateAudioStreams", true);
t.writeConfig("maxStripes", 1);
t.writeConfig("iconSpacing", 1);
t.writeConfig("showToolTips", true);
t.writeConfig("highlightWindows", false);
t.writeConfig("groupedTaskVisualization", 1);

p.addWidget("org.kde.plasma.panelspacer");

var tray = p.addWidget("org.kde.plasma.systemtray");

var c = p.addWidget("org.kde.plasma.digitalclock");
c.currentConfigGroup = ["Appearance"];
c.writeConfig("showDate", true);
c.writeConfig("dateDisplayFormat", "BelowTime");
c.writeConfig("dateFormat", "shortDate");
c.writeConfig("use24hFormat", 2);
c.writeConfig("showSeconds", 0);

p.addWidget("org.local.win11showdesktop");
print("panel " + p.id + " tray " + tray.id);
