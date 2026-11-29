# Helmod Foundations

A Factorio 2.1 mod that lets you plan with [Stable Foundations](https://mods.factorio.com/mod/StableFoundations)'
floor-tile bonus in [Helmod](https://mods.factorio.com/mod/helmod).

Mod portal: <https://mods.factorio.com/mod/helmod-foundations>

Stable Foundations gives machines that stand fully on paving a speed, productivity and energy bonus. Helmod doesn't
know about it, so a plan for a paved factory comes out wrong. This mod adds each distinct foundation bonus to
Helmod as a **Foundation beacon**, with Stable Foundations' own values.

## Using it in Helmod

1. In the recipe editor, add a beacon and pick the **Foundation** beacon for the floor the machines stand on. The
   beacons are named after their floor tiles ("Foundation: Refined concrete, ..."), strongest first, and the
   tooltip lists the bonus and the tiles that give it.
2. Click its module. One module carries the whole bonus.
3. Set the beacon amount to 1 and **beacons per factory to 0**, so Helmod doesn't count beacons to build or power.

On recipes that don't allow productivity, Helmod refuses the full module and offers only the **"no productivity"**
module. It still gives the speed and energy bonus, as Stable Foundations does in game.

Helmod's "apply on block / line" buttons in the beacon panel copy the recipe's whole beacon list, so they
**replace the beacons the other recipes already have**. Use them to spread the Foundation beacon only when the
other recipes have no beacons of their own (or the same ones); otherwise add it recipe by recipe. "Set default"
(the star) makes this recipe's beacons the default for new recipes.

## What it follows

The values are computed with Stable Foundations' own code for every floor tile when the game loads, so they follow
its startup settings:

- the tier bonuses (stone, concrete, refined concrete) and tile whitelists;
- walking-speed scaling (Stable Foundations 1.7, on by default): modded paving with its own walking speed gets
  a Foundation beacon of its own (in Krastorio 2, the reinforced plates);
- the experimental local-effects mode.

Change a Stable Foundations startup setting and the beacons follow on the next start.

## Notes

- Planning only. The beacons have no item and the modules no recipe, so nothing can be built or crafted, and none
  of it appears in Factoriopedia.
- Needs Stable Foundations 1.7.0 or newer. Without it, the mod adds nothing. Helmod is optional, but the mod does
  nothing useful without it.
- Helmod checks a beacon module against the recipe, not the machine. In local-effects mode, a machine that doesn't
  accept local effects still gets the bonus in Helmod but not in game.

## Tests

`mod/helmod-foundations/tests/` holds a [FactorioTest](https://mods.factorio.com/mod/factorio-test) suite. It
compares every Foundation beacon with the bonus Stable Foundations' runtime code gives each tile, and builds paved
machines to check the effect in game. `tests/autotest.json` lists the mod sets it runs with.

## Licence

MIT, see [LICENSE](LICENSE).
