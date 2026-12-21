<p align="center"><a href="https://www.curseforge.com/wow/addons/seal-timers-forever"><img src="https://raw.githubusercontent.com/Pirson-s-Addons/.github/main/profile/assets/readme-st-en.svg" width="100%" alt="Seal Timers Forever"/></a></p>

<p align="center"><b>English</b> · <a href="README.es.md">Español</a></p>

<p align="center">
<a href="https://www.curseforge.com/wow/addons/seal-timers-forever"><b>CurseForge</b></a> ·
<a href="https://github.com/Pirson-s-Addons/SealTimersForever/releases/latest"><b>Download</b></a>
</p>

## Screenshots

<table>
<tr>
<td align="center" width="50%"><img src="https://media.forgecdn.net/attachments/1975/669/screenshot_1-png.png" alt="Seal timer bar"><br><sub>Seal timer bar</sub></td>
<td align="center" width="50%"><img src="https://media.forgecdn.net/attachments/1975/670/opcions-menu-seal-timers-forever-png.png" alt="Options"><br><sub>Options</sub></td>
</tr>
</table>

## What it does

**Seal Timers Forever** shows your active paladin seal as an icon with a countdown, so you always know how long it has left, in and out of combat.

It works with **every seal in WoW Forever**: Seal of Fury, Command, Righteousness, the Crusader, Wisdom, Light, Justice... and any new seal you learn, in any client language.

## Features

- Active seal icon with its **remaining time**, updated in and out of combat.
- **Recasting** a seal restarts its timer; **switching** seals replaces the icon (only one seal is active in Forever).
- Detects every seal in your spellbook, including new Forever seals like **Seal of Fury**.
- **Running-out alert**: the icon lights up in the last seconds of the seal (5 s by default) so you recast it in time. Pick the alert type (pulsing red glow, steady red glow, flashing icon or Blizzard's proc glow), its intensity and when it starts, with a live preview.
- **Seal switch alert**: with the Unsealed Wrath talent, shows the seal to cast next once you have the stacks (3 by default), and the first one again when they are spent.
- **Real stacks in combat**: with the talent added to Blizzard's Cooldown Manager, the Echo icon shows the game's own stack number. The **Stacks** tab checks each step for you.
- **Seal arc**: optional crescent next to your character that empties with your seal, on the left, the right or both sides. It turns red and pulses when the seal is about to end and can follow your camera zoom.
- **A colour for each seal**, on the arc and, if you want, on the border.
- **Border**: optional border around the icons, with its thickness (1–6 px) and colour.
- **Movable** anywhere on the screen and **resizable** from 50% to 300%: seal icons, swing bar, hit icon, Echo icon, switch alert and arc, each one on its own.
- Only runs for paladins. Lightweight, no libraries. Settings live in the game's own **Options → AddOns** panel.

## Usage

- `/stf` opens the settings: **Lock position** (untick it to drag the icons) and **Size**, a **Stacks** tab for the switch alert and the real stacks, an **Arc** tab, an **Alert** tab for the running-out alert, a **Border** tab and a **Position** tab with sliders and a live preview.
- `/stf check` lists the seals in your spellbook and how each one is tracked in combat.
- `/stf debug` writes every seal cast, aura change, the damage your target takes and your Echoes to the chat (for bug reports).
- `/stf reset` clears the learned seal durations.

## Installation

1. Download the zip from the [latest release](https://github.com/Pirson-s-Addons/SealTimersForever/releases/latest).
2. Extract the `SealTimersForever` folder into `World of Warcraft/_forever_/Interface/AddOns/`.
3. Restart WoW and enable the addon.

It only loads on WoW Forever: the only TOC is `SealTimersForever_Camelot.toc` (`Camelot` is Forever's game type), so no other client lists it.

## Notes

In WoW Forever, aura data is **secret** to addons during combat, so the addon cannot simply read the seal's buff. Instead it tracks **your own seal casts**, which are never secret, and counts the seal's duration (30 s in Forever) from the moment you cast it. When the game lets the addon read the real aura duration, that one is used.

## For addon authors

<details>
<summary><b>Public API</b></summary>

Read-only and versioned. Add `## OptionalDeps: SealTimersForever` to your TOC.

```lua
local api = SealTimersForeverAPI
if api and api.version == 1 then
    local seal = api.GetActiveSeal() -- { name, texture, castAt, duration, expiresAt, canTwist } or nil
    if seal and seal.expiresAt then
        print(seal.name, seal.expiresAt - GetTime()) -- seconds left
    end
    api.GetKnownSeals()              -- { { spellID, name }, ... }
    api.IsSeal("Seal of Command")    -- true (client language)
end
```

`expiresAt` (in `GetTime()` time) is only given when the cast was seen. After a `/reload` the time comes from the aura, which Forever may keep secret, so it is `nil` even though the icon shows it.
</details>

<br/>

<p align="center"><a href="https://github.com/Pirson-s-Addons"><img src="https://raw.githubusercontent.com/Pirson-s-Addons/.github/main/profile/assets/readme-footer-en.svg" width="100%" alt="Part of Pirson's Addons. See all addons."/></a></p>
