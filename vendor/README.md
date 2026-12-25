# Embedded library sources

These GitHub snapshots preserve the runtime files from AngryEra v3.3.0.
The original SVN checkouts expanded revision keywords used at runtime.
The GitHub distributions below already contain the expanded values.

| Library | Revision | GitHub source | License |
| --- | --- | --- | --- |
| LibWindow-1.1 | 18 | [Pet Battle Scripts](https://github.com/axc450/pbs/tree/1fb881309d99565ee3a682c2585c4f6aebae5fe9/Libs/LibWindow-1.1/LibWindow-1.1) | Public domain |
| AceGUI-3.0-SharedMediaWidgets | 9004 | [Pet Battle Scripts](https://github.com/axc450/pbs/tree/1fb881309d99565ee3a682c2585c4f6aebae5fe9/Libs/AceGUI-3.0-SharedMediaWidgets) | [Yssaril BSD](https://www.wowace.com/project/13380/license) |
| LibSharedMedia-3.0 | 12000001 | [BetterCooldownManager](https://github.com/DaleHuntGB/BetterCooldownManager/blob/5a677b76abbebee1fdf9af9418bad71501b66f6c/Libraries/LibSharedMedia-3.0/LibSharedMedia-3.0.lua) | LGPL 2.1 |

To update, review the upstream changes and license, copy just the listed
libraries and update the pinned links. Preserve the load order in
`embeds.xml`. Normalize line endings, the UTF-8 BOM and trailing whitespace.
Run the strict checks and verify both TOCs against the packaged archive.
