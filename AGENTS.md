# Mark to Vendor — AI Development Handoff

Last updated: 2026-12-25
Canonical version: **0.1.7** (World of Warcraft **Forever** `16001` & **Retail** `120100, 120105, 120107`)
Display name: **Mark to Vendor**
Addon folder: `MarkToVendor`
Repository: local git only. GitHub repo has not been created. Keep the local project at `C:\Users\Smith\source\repos\ICC-Addons\VendorMark`.
Owner: Brian Smith

This file is the entry point for an AI agent picking up Mark to Vendor. Read it before changing code, and keep it current when behavior, test commands, or deploy paths change.

## What Mark to Vendor does

Mark to Vendor lets the player mark bag and bank items for vendor sale, then sell the marked bag items from a merchant window. It supports World of Warcraft **Forever** (`16001`) and **Retail** (`120100, 120105, 120107`). The in-game name is **Mark to Vendor**. Do not label it VendorMark or ICC VendorMark.

- Mark mode: `/mtv mark` or the **Mark mode** button anchored below the bottom-right edge of the bags window (attached to each Baganator backpack view frame as well as Blizzard's `ContainerFrameCombinedBags` / `ContainerFrame1`, hiding the old floating `UIParent` button whenever a bag-attached button exists). While it is on, hover a bag or bank item and press Space to toggle the sale mark. The addon finds the item button with `GetMouseFoci` and consumes Space only while the mouse is over an item. While hovering a bag or bank item in mark mode (out of combat, not dragging an item or typing in chat), the cursor changes to `BUY_CURSOR` for markable/marked items and `BUY_ERROR_CURSOR` for unmarkable items, and resets with `ResetCursor()` when leaving the item or exiting mark mode. Bag clicks keep their normal pickup behavior. The SELL overlay is visual only and does not take mouse clicks.
- Space stays with the game while chat or another edit box is focused, and while the mouse is away from bag and bank items. In combat, Space stays with the game because `SetPropagateKeyboardInput` is blocked.
- Marks are stored per character in `VendorMarkCharDB.marks`, keyed by item GUID from `C_Item.GetItemGUID`. Those saved-variable names are kept so existing marks survive the rename.
- **Sell marked** sits just below `MerchantFrame`'s `BOTTOMRIGHT` (`-6, -4`, with a solid dark backdrop and gold accent border) so it never overlaps the Buyback/Repair strip, and `T.TextButton:SetLabel` auto-resizes button width to fit the label text. Selling uses `C_Container.UseContainerItem` on bag slots, one item every 0.20 seconds.
- Merchants sell from bags. Marked bank items stay marked until **Withdraw marked** moves them into free bag slots while the bank is open.
- Quest items and items with no vendor value cannot be marked.
- Rare or better items require a second sell click within 8 seconds when `VendorMarkDB.confirmRare` is true.
- Bag refresh must skip a nil item button. Forever can enumerate a bag slot before that slot's button exists.
- Baganator hides the default bags. Mark mode finds Baganator live item buttons under the mouse with `GetMouseFoci`, the same way Baganator lock mode does. SELL labels still paint onto visible `BGRisLive` buttons. Find Baganator backpack and bank views by their global frame names and cache them in `baganatorViews` (with `HookScript("OnShow")`) so `_G` is never scanned on every bag update. `DiscoverBaganatorViews` must filter with `IsTopLevelBaganatorView` (requiring `IsObjectType("Frame")` and `parent == UIParent`, and rejecting `Texture`, `FontString`, `Button`, `EditBox`, `ScrollFrame`, `Slider`, `StatusBar`, etc.) so named child widgets like `Baganator_SingleViewBackpackViewFrameblizzard_blackSearchIcon` (a `Texture`) are never treated as views or passed as a `CreateFrame` parent. Mark each seen button in `baganatorButtons` **before** calling `hooksecurefunc(button, "SetItemDetails", ...)` (and skip `button.isDummy`), so buttons whose slot reads invalid (keyring bag `-2`, main bank `-1`, unassigned slots) are never hooked repeatedly and never cause a `C stack overflow`. Detach `OnUpdate` completely when mark mode is off; only throttle hover cursor checks at 20 Hz while mark mode is on, and never poll `ns.Refresh()` in `OnUpdate`.
- The minimap button is created in `Core.lua` as `Mark_to_VendorMinimapButton`. Do not label this addon, its buttons, tooltips, chat text, or slash commands as ICC or ICC Addons.
- Clicking the minimap button opens a MenuUtil options menu: mark mode, list, clear, sell, and withdraw. Drag moves the button. Position is saved in `VendorMarkDB.minimapAngle`. The button stays visible; an old right-click hide is cleared on load.

## Repository layout

| Path | Responsibility |
| --- | --- |
| `MarkToVendor/MarkToVendor.toc` | Load order and version. Interfaces `16001, 120100, 120105, 120107`. Title is `Mark to Vendor`. |
| `MarkToVendor/Theme.lua` | Window theme for this local addon. Do not add ICC labels, `/icc`, or `ICCAddons` frame names. |
| `MarkToVendor/Logic.lua` | Pure mark, sell-queue, confirm, and slash parsing. No WoW API calls. |
| `MarkToVendor/Core.lua` | Saved marks, bag/bank scans, Space-to-mark, overlays, merchant and bank buttons, sell and withdraw queues. |
| `tests/run.lua` | Headless logic tests. |
| `install.ps1` | Copies `MarkToVendor/` to the Forever AddOns folder (or Retail via `-AddOnsPath`). |
| `README.md` | User-facing install and command notes. |

`MarkToVendor/` is the only folder that ships.

## Coding conventions

- Lua 5.1. Every addon file starts with `local ADDON, ns = ...`.
- Keep `Logic.lua` pure. Container, bank, merchant, and frame calls belong in `Core.lua`.
- Guard Forever reads with `Logic.SafeNumber`, `Logic.SafeString`, `Logic.SafeBool`, and `Logic.SafeTable`. Do not do arithmetic or boolean tests on a secret value.
- Bag slots are backpack `0`, bags `1`–`4`, and reagent bag `5`. Bank tabs come from `C_Bank.FetchPurchasedBankTabIDs` and use container IDs `6` and up.
- Sell only from bags, and only while `MERCHANT_SHOW` is active. Refuse selling and withdrawing in combat.
- Do not mark or sell quest items. Do not sell an item whose vendor price is missing or zero.
- Use `Theme.lua` for window buttons. The minimap button stays in `Core.lua` so its frame name reads as Mark to Vendor.
- User-facing text says **Mark to Vendor**. Slash commands are `/mtv`, `/marktovendor`, and `/vm`.
- Do not label or call this addon ICC or ICC Addons. Change only addons that have a local repo. An addon that exists only in the ICC GitHub org is out of scope unless that repo is also checked out locally.

## Tests

```powershell
cd C:\Users\Smith\source\repos\ICC-Addons\VendorMark
node C:\Users\Smith\source\repos\.review-tools\lua-run.js tests\run.lua
```

Expected result for 0.1.7: **50/50**.

Parse Lua 5.1 before shipping:

```powershell
cd C:\Users\Smith\source\repos
node -e "const fs=require('fs'), luaparse=require('./.review-tools/node_modules/luaparse'); for (const f of process.argv.slice(1)) { luaparse.parse(fs.readFileSync(f,'utf8'), {luaVersion:'5.1'}); console.log('OK', f); }" ICC-Addons\VendorMark\MarkToVendor\Logic.lua ICC-Addons\VendorMark\MarkToVendor\Core.lua
```

## Deploy

```powershell
cd C:\Users\Smith\source\repos\ICC-Addons\VendorMark
.\install.ps1
# Retail (Midnight):
.\install.ps1 -AddOnsPath 'E:\World of Warcraft\_retail_\Interface\AddOns'
```

By default that copies `MarkToVendor\` to:

`H:\WOW Classic\World of Warcraft\_forever_\Interface\AddOns\MarkToVendor`

And with `-AddOnsPath` to Retail:

`E:\World of Warcraft\_retail_\Interface\AddOns\MarkToVendor`

Remove any leftover `AddOns\VendorMark` folder so the old name does not stay in the addon list.

After deploying, `/reload` and enable **Mark to Vendor**. In-game validation is still required: hover a bag item and press Space to mark it, mark a bank item the same way, sell at a merchant, and withdraw a marked bank item.

## Known gaps

- Selling from the bank directly is not supported by the merchant. Bank items must be withdrawn first.
- Mark mode finds the hovered bag or bank button with `GetMouseFoci`. SELL labels still depend on finding those buttons. If a future Forever UI stops exposing `GetMouseFoci`, `ContainerFrameUtil_EnumerateContainerFrames`, or `BankFrame.BankPanel.itemButtonPool`, marking and labels need a new hook. Space is consumed only while mark mode is on and the mouse is over an item.
- Space-to-mark, merchant sell, and bank withdraw still need an in-game pass after `/reload`.
- The GitHub repo has not been created. Do not push until Brian asks.

## AI handoff checklist

1. Read `README.md`, this file, and `Logic.lua` before editing.
2. Keep sell and mark rules in `Logic.lua` and cover them with `tests/run.lua`.
3. Run the logic tests and the Lua 5.1 parse check.
4. Update `README.md` and this file when user-visible behavior changes.
5. Deploy with `.\install.ps1` only when the change is meant for the local Forever client.
6. Do not commit or push unless Brian asks.
7. Do not call `GetName` on every `UIParent` child. Look up Baganator views by their global frame names.
