<p align="center"><a href="https://www.curseforge.com/wow/addons/seal-timers-forever"><img src="https://raw.githubusercontent.com/Pirson-s-Addons/.github/main/profile/assets/readme-st-es.svg" width="100%" alt="Seal Timers Forever"/></a></p>

<p align="center"><a href="README.md">English</a> · <b>Español</b></p>

<p align="center">
<a href="https://www.curseforge.com/wow/addons/seal-timers-forever"><b>CurseForge</b></a> ·
<a href="https://github.com/Pirson-s-Addons/SealTimersForever/releases/latest"><b>Descargar</b></a>
</p>

## Capturas

<table>
<tr>
<td align="center" width="50%"><img src="https://media.forgecdn.net/attachments/1975/669/screenshot_1-png.png" alt="Seal timer bar"><br><sub>Barra del sello</sub></td>
<td align="center" width="50%"><img src="https://media.forgecdn.net/attachments/1975/670/opcions-menu-seal-timers-forever-png.png" alt="Options"><br><sub>Opciones</sub></td>
</tr>
</table>

## Qué hace

**Seal Timers Forever** muestra tu sello de paladín activo como un icono con cuenta atrás, para que sepas siempre cuánto le queda, en combate y fuera de él.

Funciona con **todos los sellos de WoW Forever**: Sello de Furia, de Orden, de Rectitud, del Cruzado, de Sabiduría, de Luz, de Justicia... y cualquier sello nuevo que aprendas, en cualquier idioma del cliente.

## Funciones

- Icono del sello activo con su **tiempo restante**, actualizado en combate y fuera de él.
- **Relanzar** un sello reinicia su tiempo; **cambiar** de sello sustituye el icono (en Forever solo hay un sello activo).
- Detecta todos los sellos de tu libro de hechizos, incluidos los nuevos de Forever como el **Sello de Furia**.
- **Aviso al acabarse**: el icono se ilumina en los últimos segundos del sello (5 s por defecto) para que lo renueves a tiempo. Eliges el tipo de aviso (brillo rojo que late, brillo rojo fijo, icono que parpadea o el destello de Blizzard), su intensidad y cuándo empieza, con vista previa en vivo.
- **Aviso de cambio de sello**: con el talento Cólera desellada, enseña el sello que toca lanzar cuando tienes las cargas (3 por defecto), y otra vez el primero cuando se han gastado.
- **Cargas reales en combate**: con el talento añadido al Gestor de reutilizaciones de Blizzard, el icono del Eco enseña el número de cargas del propio juego. La pestaña **Cargas** comprueba cada paso.
- **Arco del sello**: media luna opcional junto a tu personaje que se vacía con el sello, a la izquierda, a la derecha o a los dos lados. Se pone rojo y late cuando el sello se acaba y, si quieres, sigue el zoom de la cámara.
- **Un color para cada sello**, en el arco y, si quieres, en el borde.
- **Borde**: borde opcional alrededor de los iconos, con su grosor (1–6 px) y su color.
- Se puede **mover** a cualquier parte de la pantalla y **cambiar de tamaño** del 50 % al 300 %: iconos de sellos, barra de golpe, icono de golpe, icono del Eco, aviso de cambio y arco, cada uno por separado.
- Solo se activa en paladines. Ligero, sin librerías. Los ajustes están en el panel del propio juego: **Opciones → AddOns**.

## Uso

- `/stf` abre los ajustes: **Bloquear posición** (desmárcalo para arrastrar los iconos) y **Tamaño**, una pestaña **Cargas** para el aviso de cambio y las cargas reales, una pestaña **Arco**, una pestaña **Aviso** para el aviso al acabarse, una pestaña **Borde** y una pestaña **Posición** con deslizadores y muestra en vivo.
- `/stf check` lista los sellos de tu libro de hechizos y cómo se sigue cada uno en combate.
- `/stf debug` escribe en el chat cada lanzamiento de sello, cambio de auras, el daño que recibe tu objetivo y tus Ecos (para reportar fallos).
- `/stf reset` borra las duraciones de sellos aprendidas.

## Instalación

1. Descarga el zip de la [última release](https://github.com/Pirson-s-Addons/SealTimersForever/releases/latest).
2. Extrae la carpeta `SealTimersForever` en `World of Warcraft/_forever_/Interface/AddOns/`.
3. Reinicia el juego y activa el addon.

Solo se carga en WoW Forever: su único `.toc` es `SealTimersForever_Camelot.toc` (`Camelot` es el game type de Forever), así que ningún otro cliente lo muestra.

## Notas

En WoW Forever los datos de las auras son **secretos** para los addons en combate, así que el addon no puede leer sin más el bufo del sello. En su lugar sigue **tus propios lanzamientos de sello**, que nunca son secretos, y cuenta la duración del sello (30 s en Forever) desde que lo lanzas. Cuando el juego deja leer la duración real del aura, se usa esa.

**Autor**: Pirson · [GitHub](https://github.com/Pirson-s-Addons) · [CurseForge](https://www.curseforge.com/members/pirson/projects) · Licencia MIT

## Para autores de addons

<details>
<summary><b>API pública</b></summary>

De solo lectura y con versión. Añade `## OptionalDeps: SealTimersForever` a tu TOC.

```lua
local api = SealTimersForeverAPI
if api and api.version == 1 then
    local seal = api.GetActiveSeal() -- { name, texture, castAt, duration, expiresAt, canTwist } o nil
    if seal and seal.expiresAt then
        print(seal.name, seal.expiresAt - GetTime()) -- segundos que le quedan
    end
    api.GetKnownSeals()              -- { { spellID, name }, ... }
    api.IsSeal("Sello de orden")     -- true (idioma del cliente)
end
```

`expiresAt` (en tiempo de `GetTime()`) solo se da cuando se vio el lanzamiento. Tras un `/reload` el tiempo sale del aura, que Forever puede mantener secreta, así que va a `nil` aunque el icono lo pinte.
</details>

<br/>

<p align="center"><a href="https://github.com/Pirson-s-Addons"><img src="https://raw.githubusercontent.com/Pirson-s-Addons/.github/main/profile/assets/readme-footer-es.svg" width="100%" alt="Parte de Pirson's Addons. Ver todos los addons."/></a></p>
