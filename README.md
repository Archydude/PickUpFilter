# PickUp Filter

Auto loot that leaves the junk behind. Loot as usual: PickUp Filter picks up what's worth having and leaves the rest on the corpse, then closes the loot window (or leaves it open, if you'd rather). You decide what counts as worth having, by item quality and price, with your own lists of items to always or never pick up.

Made for WoW Forever and Retail.

## Getting started

PickUp Filter does the auto looting itself, so the game's own **Auto Loot** has to be off: with it on, the game takes everything first. The first time you log in with it on, PickUp Filter asks whether to turn it off. The options page shows a button for it too.

Then just loot. **Hold Shift while looting to take everything**, junk included (that's the game's own Auto Loot key, so it follows your key bindings).

Works with **TradeSkillMaster** and **Auctionator** for auction prices. Without them, the vendor price is used.

## Profiles

A profile is a whole filter: the rules table, prices, other rules and both item lists. Each character uses one profile, and characters can share one, so a change to a shared profile reaches every character on it. New characters start on **Default**.

At the top of the options page:
- **This character uses** picks this character's profile.
- **New** makes a profile with the default filter, **Copy** makes a copy of the current one, and both switch this character to it.
- **Rename** renames the profile for every character using it.
- **Delete** deletes it after asking. Characters using it switch to Default (or to another profile when Default is the one being deleted). Your last profile can't be deleted.

Below them, the page lists the other characters using the same profile.

Whether the filter is on, and the minimap button, aren't part of a profile: on/off is set for each character, and the minimap button for your whole account.

## Rules by quality

The options page (`/puf`) has a **Stackable items** choice and a table with a row for each item quality: Poor, Common, Uncommon, Rare, Epic, and Legendary and up.

- **Stackable items:** **Full stack** (default) judges stackable items by what a full stack is worth against the **Whole stack** column; **Per item** judges every item by what one of it is worth against the **Single item** column.

Each row has:

| Column | Choices |
|---|---|
| Action | **Check value**, **Always pick up** or **Never pick up** |
| Price | **Vendor price**, **Priority order** or **Highest price** (for Check value) |
| Single item | What a non-stackable item has to be worth (or any item, when **Stackable items** is set to **Per item**) |
| Whole stack | What a full stack of a stackable item has to be worth under **Full stack**, however many dropped: one cloth worth 30c that stacks to 20 is worth 6s |

Amounts are typed like `1g 20s 5c`, `50s` or `25c`. Clear a box to put it back to the default filter's amount.

The default filter uses **Full stack**:

| Quality | Action | Price | Single item | Whole stack |
|---|---|---|---|---|
| Poor (grey) | Check value | Vendor price | 1s | 5s |
| Common (white) | Check value | Priority order | 1s | 5s |
| Uncommon and better | Always pick up | | | |

**Reset to default filter** puts the table back to this. Your item lists and other rules stay as they are.

## Prices

- **Vendor price:** what a vendor pays.
- **Priority order:** the first source with a price for the item, in the order you set. The default is TSM, then Auctionator, then vendor price. Set a place to Nothing to skip it.
- **Highest price:** the highest of TSM, Auctionator and vendor price.
- **TSM price:** market value (default), lowest auction right now, historical price, region market average (the average of every realm's market value), or region sale average (what it actually sells for across the region).

TSM and Auctionator count only while they're loaded. The options page says which ones are.

## Other rules

| Rule | Choices | Default |
|---|---|---|
| Quest items | Always pick up (including regular items still needed for an active quest objective, until you have enough), or follow the quality rules | Always pick up |
| Crafting reagents | Follow the quality rules, always pick up all crafting reagents, or always pick up only the ones your character's professions craft with (with checkboxes to leave any profession out, such as Cooking) | Follow the quality rules |
| Currencies | Always pick up, or leave behind | Always pick up |
| Items with no price | Pick up, or leave behind (for Check value) | Pick up |
| Most valuable first | On or off | On |
| Take everything when gathering | On or off: herbs, ore, fishing and skinning are picked up whole, and so are lockboxes, other items you open, and beast, dragonkin, yeti and plaguehound corpses (except spiders, crabs and birds) when you have Skinning (world chests are filtered normally) | On |
| Always pick up appearances you haven't collected | On or off: gear with an appearance missing from your collection is picked up whatever its quality or price | On |
| Always pick up containers | On or off: clams, lockboxes, junkboxes, crates, bloated fish and other items you can open are picked up whatever their quality or price | On |
| Always pick up Mage comprehension scrolls | On or off: scrolls a Mage can decipher with Comprehension are picked up whatever their quality or price (WoW Forever only) | On |
| Always pick up what All The Things says you need | On or off: items **All The Things** counts as missing from your collection, or needed for something you haven't collected yet, are picked up until you have enough (counting bags and bank), whatever their quality or price. Follows your All The Things settings, and does nothing without it | On |
| Loot window afterwards | Close it, so the rest stays on the corpse, or leave it open so you can still take something yourself | Close it |
| Say what was left behind | On or off: a chat line after looting lists what stayed behind, its value and which price that was | Off |

Money is always picked up.

With **Most valuable first**, the most valuable items go into your bags first, so when they fill up, what's left behind is the cheap stuff. When something you wanted doesn't fit, the loot window stays open so you can make room and take it.

## Item lists

**Always pick up** and **Never pick up** lists win over every other rule, quest items, appearances, crafting reagents and All The Things included. To add an item, start typing its name: matching items show up under the box, the ones in your bags first and then any item in the game, so you can list things you've never had. Scroll the list with the mouse wheel, then click one, or pick it with Up and Down and press Enter. Items from the whole game are searched by their English names. You can also type an item ID or Shift-click an item into the box and press Enter, or drag an item from your bags onto the box. An item can only be on one list.

The options page shows how many items each list has. **Open list** opens a window with the whole list, however long:
- Switch between the two lists with the buttons at the top, which show how many items each has.
- Add items with the box at the top, the same way as on the options page.
- **Find in this list** narrows the rows by name or item ID.
- Each row shows the item and its ID, with two buttons: one moves the item to the other list, and the X takes it off. Hover over a row for the item's tooltip.
- **Remove all** empties the list after asking.

The window can be moved, and Esc closes it.

## Commands

- `/puf` opens the options (also Esc > Options > AddOns > PickUp Filter). `/pickupfilter` works too.
- `/puf on` and `/puf off` turn the filter on and off. When it's off, everything is picked up.
- `/puf always <item>`, `/puf never <item>`, `/puf remove <item>`: add an item to a list or take it off. Use an item ID or a Shift-clicked link.
- `/puf list` shows both lists.
- `/puf check <item>` says whether the item would be picked up, and why: `/puf check [Linen Cloth]`.
- `/puf profile` shows your profiles and which one this character uses. `/puf profile <name>` switches to another one.
- `/puf minimap` shows or hides the minimap button.

The minimap button's tooltip shows whether the filter is on and which profile this character uses. The button opens the options on click and turns the filter on or off on right-click. Minimap button collectors pick it up, and it's in the addon menu on the minimap too.

## Made with AI
This addon was made with AI.

## License

MIT, see [LICENSE](LICENSE).
