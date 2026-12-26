# Mark to Vendor

World of Warcraft addon for **Forever** (`16001`) and **Retail** (`120100, 120105, 120107`), version `0.1.7`. It works like Diablo IV salvage marking, except the marked items are sold to a vendor.

Mark items in your bags and bank. When a merchant window is open, **Sell marked** vendors every marked item that is currently in your bags.

## Use

1. Open your bags and click **Mark mode: off** at the bottom-right edge of the bags window (or type `/mtv mark`) so mark mode is on.
2. Open your bags, hover an item (the cursor changes to vendor coins for markable items, or dimmed coins for items that cannot be marked), and press **Space**. Chat says it was marked, and a gold **SELL** label appears on it. Bag clicks keep their normal pickup behavior.
3. Hover the item and press **Space** again to unmark it. Space jumps when the mouse is away from bag and bank items.
4. Open a merchant and click **Sell marked**.
5. If a marked item is still in the bank, open the bank and click **Withdraw marked**, then sell again.

Rare, epic, and legendary marked items need a second **Sell marked** click within 8 seconds.

Quest items and items a vendor will not buy cannot be marked.

## Commands

| Command | What it does |
| --- | --- |
| `/mtv` | Show how many items are marked |
| `/mtv mark` | Turn mark mode on or off |
| `/mtv sell` | Sell marked bag items at the open merchant |
| `/mtv list` | Print the marked items |
| `/mtv clear` | Remove every sale mark |
| `/mtv minimap` | Show the minimap button |
| `/mtv help` | Show the command list |

`/marktovendor` and `/vm` work the same way.

The minimap button is labeled **Mark to Vendor**. Click it to open the options menu: mark mode, list marks, clear marks, sell marked, and withdraw marked. Drag moves the button.

## Install

Copy the `MarkToVendor` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\
World of Warcraft\_retail_\Interface\AddOns\
```

The game loads the addon only when the folder name and `MarkToVendor.toc` match. Restart the client or type `/reload`, then enable **Mark to Vendor**.

Marks are saved per character.

## Bank and merchant

A merchant sells items from your bags. Marked bank items stay marked until you withdraw them. **Withdraw marked** is available while the bank is open and moves those items into free bag slots.
