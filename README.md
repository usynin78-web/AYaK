# AYaK

**AYaK (Are You a Killer?)** is a 2D game in active development, built with **Godot 4.7** and primarily written in **GDScript**.

AYaK is a work in progress. Features, controls, and technical requirements may change between releases.

## Project status

<!-- AYaK:VERSION:START -->
The latest published release is **v0.1.4.dev**.
<!-- AYaK:VERSION:END -->

AYaK is currently in an early prototype stage. The repository's main branch contains ongoing development and may be newer than the latest published release.

### Current prototype

The project currently includes the following foundations:

- 2D player movement;
- an NPC prototype, with ongoing work on NPC vision and behaviour;
- a basic attack system;
- health and damage functionality;
- a motivation bar and notifications related to health changes;
- main-menu settings, including screen and graphics options.

These are development features; the game is not complete or feature-frozen.

## Latest release

<!-- AYaK:RELEASE:START -->
**v0.1.4.dev** · 2026-12-30 · Release

[Open release page](https://github.com/usynin78-web/AYaK/releases/tag/v0.1.4.dev)

### Changes

### A major update has been released, focusing primarily on the inventory system!

What’s been added:

> 1. A nearly complete **inventory** system:
> 
> > 1. Items can now be rearranged and rotated within the **inventory**.
> > 2. Items can be picked **up** and **dropped**.
> > 3. Item positions are **saved** after being moved (this was the most challenging part to implement).
> > 4. New tooltips have been added near the test item.
> 
>  2. A new experimental **"Pseudo-3D"** mode: The game is no longer strictly 2D; a 3D perspective effect is applied to the test room as the player moves. Note that this effect is not yet optimized, which causes a significant drop in FPS.
>  3. Gamepad controls are nearly finished—everything works except for the settings menu.
>  4. Mobile controls have been improved for a better user experience.
>  5. The game logo has been updated and added to the main menu.


Potential future additions:

>  1. Optimization of the Pseudo-3D effect.
>  2. A new stat: Reputation.
>  3. An initial prototype of a dialogue system.
>  4. Inventory refactoring: The current codebase is overly bloated and handles too many responsibilities, which makes it difficult to implement different types of inventory systems.
>  5. Further improvements to gamepad controls.

### Downloads

_No files attached to this release._
<!-- AYaK:RELEASE:END -->

[Browse all releases](https://github.com/usynin78-web/AYaK/releases)

## Development

- **Engine:** Godot 4.7
- **Language:** GDScript
- **Project type:** 2D
- **Rendering mode:** Compatibility (GL Compatibility)

To open the project, install Godot 4.7 or a compatible newer version, clone or download this repository, and import the project by opening its project.godot file in Godot.

The project is under active development, so the current source may contain unfinished systems or temporary issues.

## Source code and license

The source code is available for viewing, study, experimentation, modification, and non-commercial use under the **Temporary Non-Commercial Source Code License, Version 1.0**.

The license is temporary and may be revised for future versions of the project. Read [LICENSE.md](LICENSE.md) for the complete terms before using or redistributing the source code.

### AI-assisted development

At the time of the current license, **100% of the project's source code has been generated with the assistance of artificial intelligence**.

The project is directed by its developer, who determines its functionality and architecture, integrates generated code, reviews the resulting project, and decides how the code is used.

This note is provided for transparency about the development process. The legal status of individual portions of AI-generated code may depend on applicable law and the specific circumstances of their creation and modification.

## Artwork and other creative assets

The game's artwork, character designs, story, dialogue, music, sound effects, logos, and other creative assets are **not covered by the source-code license**, unless a separate license explicitly states otherwise.

They are not automatically available for reuse merely because the source code is public.

## Contributing

This repository is primarily the development space for AYaK. Public forks and non-commercial modifications are permitted under the current source-code license.

If you publish a fork or a substantial derivative project, please provide a link to the original repository. Notifying the author is appreciated, but is not required by the current license.

## Author

**uizynin**  
GitHub: [@usynin78-web](https://github.com/usynin78-web)
