--  What stands in the build, tied to its row of John's design document (Castle.Design).
--
--  For each list of the code that holds content (a job, a trade, a skill, a thing carried, a zone, a
--  building, a material, a deposit), which row of the document each of its literals is, or that it
--  has none and why.  Written by hand, and held by the compiler: a table here names every literal
--  of its list, so a literal added to the code without its row here does not compile (with the pragma
--  under this header: the note there), and neither
--  does a row the document no longer has (Castle.Design is made again from it) or a row of the
--  wrong kind.  Until 2026-12-08 this was tools/mechanics_map.json, which only a script read.
--
--  WHICH ROW A LITERAL IS, IS CLAUDE'S READING (2026-11-22), NOT JOHN'S RULING:
--  docs/design/Mechanics_crosswalk.md says where a reading could go either way.  A tie says that
--  the build has a thing of the same kind; it says nothing of whether the build's rules for it
--  are the document's.
--
--  The form is kept plain because two things read it: the compiler, and tools/mechanics_ties.py
--  (for tools/mechanics_check.py and tools/mechanics_order.py).  One association a line, the
--  list's own package before each literal, a note after it or on the lines under it.
--  tools/design_tables.sh sets what the script read beside what the compiler did.
--
--  The pragma under this: a list's new literals go on its end (they are saved by position), and a
--  table one short at its end is only a warning to this compiler ("too few elements", and
--  Constraint_Error when the program starts); a line left out of a table's middle is an error
--  without it.  Found 2026-12-09, by adding a thing in a scratch copy: until then this file said
--  "does not compile" of a case nobody had tried.
pragma Warning_As_Error ("too few elements*");
with Castle.Blocks;
with Castle.Buildings;
with Castle.Colony;
with Castle.Design; use Castle.Design;
with Castle.Maps;

package Castle.Rows is

   --  Castle.Colony.Job_Kind
   Of_Job : constant array (Colony.Job_Kind) of Job_Ref :=
     [Colony.Unassigned => No_Job,   --  no job yet
      Colony.Gatherer   => Job_Gatherer,
      Colony.Forester   => Job_Woodcutter,
        --  the document renamed the one who fells trees Woodcutter (its Forester is a noble who keeps the forest);
        --  the code, the logs and the interface still say forester
      Colony.Hunter     => Job_Hunter,
      Colony.Porter     => Job_Porter,
      Colony.Cook       => Job_Cook];
        --  a job the player gives in the build; in the document a peasant's job come to by skill (cooking 5), not an
        --  opening job

   --  Castle.Colony.Trade_Kind
   Of_Trade : constant array (Colony.Trade_Kind) of Job_Ref :=
     [Colony.No_Trade     => No_Job,   --  no trade
      Colony.Builder      => Job_Wright,
        --  the document's Wright, plain name Builder; in the build a forester's trade, in the document it rises from
        --  the woodcutter: the same
      Colony.As_Stockman  => Job_Stockman,
        --  a porter's trade; in the document it rises from the stock hand or the porter
      Colony.As_Carpenter => Job_Carpenter,   --  a forester's trade; in the document it rises from the wright
      Colony.As_Stockhand => Job_Stock_Hand,
        --  a porter's trade, up to two once the storehouse stands; in the document it rises from the porter: the
        --  same
      Colony.As_Fisher    => Job_Fisherman];   --  hunter working from a designated lake hut

   --  Castle.Colony.Skill_Kind
   Of_Skill : constant array (Colony.Skill_Kind) of Skill_Id :=
     [Colony.Gathering => Skill_Gathering,
      Colony.Forestry  => Skill_Woodcraft,   --  another name
      Colony.Hunting   => Skill_Hunting,
      Colony.Portering => Skill_Hauling,   --  another name
      Colony.Cooking   => Skill_Cooking,
      Colony.Building  => Skill_Building,
      Colony.Carpentry => Skill_Carpentry,
      Colony.Stonework => Skill_Stonework,
      Colony.Farming   => Skill_Farming,
      Colony.Tanning   => Skill_Leatherwork,   --  another name
      Colony.Taming    => Skill_Husbandry];   --  another name

   --  Castle.Colony.Item_Kind
   Of_Item : constant array (Colony.Item_Kind) of Thing_Ref :=
     [Colony.Nothing    => No_Thing,   --  empty hands
      Colony.Berries    => Thing_Berry,
      Colony.Wood       => Thing_Wood,
      Colony.Stone      => Thing_Rock,
      Colony.Water      => Thing_Water,
      Colony.Straw      => Thing_Straw,
      Colony.Meat       => Thing_Meat,
      Colony.Hide       => Thing_Hide,
      Colony.Carcass    => No_Thing,   --  a kill carried home to be butchered: never stored
      Colony.Vegetables => Thing_Vegetable,
      Colony.Apples     => Thing_Fruit,
      Colony.Sticks     => No_Thing,   --  an armful of dead wood for the fire: never stored
      Colony.Grain      => Thing_Grain,
      Colony.Earth      => Thing_Dirt,
      Colony.Salt       => Thing_Salt,
      Colony.Ladder     => No_Thing,   --  made at a stockpile for thatching a roof
      Colony.Ration_Bread => Thing_Rations,
      Colony.Seed_Grain => Thing_Grain,
      Colony.Vegetable_Seed => Thing_Vegetable_Seed,
      Colony.Hay => Thing_Hay,
      Colony.Honey => Thing_Honey,
      Colony.Wax => Thing_Wax, Colony.Fish => Thing_Fish];

   --  Physical lots and boxes keep their saved identities. A plain stockpile has no
   --  specialised row until designated. The stable's separate lot serves the stockyard.
   Of_Zone : constant array (Colony.Zone_Kind) of Zone_Ref :=
     [Colony.Stockpile_Zone  => No_Zone,
      Colony.Camp_Zone       => Zone_Village_Stake,
      Colony.Habitation_Zone => Zone_Habitation,
      Colony.Stable_Zone     => Zone_Stockyard,
      Colony.Fisher_Zone     => Zone_Waterside];

   --  Castle.Colony.Box_Kind
   Of_Box : constant array (Colony.Box_Kind) of Zone_Ref :=
     [Colony.Stockpile_Box => No_Zone,
      Colony.Stockyard_Box => Zone_Stockyard,
      Colony.Stable_Box    => Zone_Stockyard];

   Of_Purpose : constant array (Colony.Pile_Purpose) of Zone_Ref :=
     [Colony.No_Purpose  => No_Zone,
      Colony.Lumber_Yard => Zone_Forest,
      Colony.Farmstead   => Zone_Farm,
      Colony.Orchard     => Zone_Orchard,
      Colony.Hunting_Lodge => Zone_Hunting_Ground];

   --  Castle.Colony.Fitting
   Of_Fitting : constant array (Colony.Fitting) of Thing_Ref :=
     [Colony.Ground       => No_Thing,   --  an ordinary place
      Colony.Floor        => No_Thing,   --  a place on the storehouse's floor
      Colony.Shelf        => Thing_Shelves,
      Colony.Meat_Barrel  => Thing_Barrel,
      Colony.Water_Barrel => Thing_Barrel,
      Colony.Cover        => No_Thing,
        --  a place under a covering in the yard (the document's open yard, tier 2: lean-tos)
      Colony.Lean         => No_Thing,   --  a ladder's place against the wall
      Colony.Kept_Clear   => No_Thing,   --  no place
      Colony.Staging      => No_Thing,
        --  a place on the staging before the storehouse, where the band brings things (the document's staging area,
        --  a building of the stockyard's)
      Colony.Crib         => No_Thing];  --  a place within a farmstead's granary

   --  Castle.Colony.Tree_Kind
   Of_Tree : constant array (Colony.Tree_Kind) of Source_Ref :=
     [Colony.Broadleaf => Src_Tree,
      Colony.Conifer   => Src_Tree,
      Colony.Apple     => Src_Fruit_Tree];

   --  Castle.Buildings.Building_Kind
   Of_Building : constant array (Buildings.Building_Kind) of Building_Ref :=
     [Buildings.Hovel      => Bld_Serf_Dwelling,   --  the document's tier 1 of the serf's dwelling
      Buildings.Storehouse => Bld_Stock_House,
        --  the document's stock-house; its fenced yard and coverings are the document's open yard, the ground before
        --  it the staging area (built_otherwise)
      Buildings.Shelter    => Bld_Stable,
        --  The horse shelter and pen can be placed separately from the storehouse.
      Buildings.Granary    => Bld_Granary];
        --  the document's tier 1 of the granary, the raised crib, at a farm

   --  Castle.Maps.Deposit_Kind
   Of_Deposit : constant array (Maps.Deposit_Kind) of Source_Ref :=
     [Maps.Coal_Vein      => Src_Coal_Vein,
      Maps.Iron_Vein      => Src_Iron_Vein,
      Maps.Salt_Vein      => Src_Salt_Vein,
      Maps.Bog_Iron_Patch => No_Source];
        --  bog iron in wet ground: the generator's; the document has iron in veins only

   Of_Deposit_World_Only : constant array (Maps.Deposit_Kind) of Boolean :=
     [Maps.Coal_Vein | Maps.Iron_Vein | Maps.Salt_Vein => True, others => False];

   --  Castle.Maps.Water_Kind
   Of_Water : constant array (Maps.Water_Kind) of Source_Ref :=
     [Maps.Dry    => No_Source,   --  no water
      Maps.Shore  => No_Source,   --  a bank
      Maps.Stream => Src_Stream,
      Maps.River  => Src_Stream,
      Maps.Lake   => Src_Lake];

   --  Castle.Blocks.Material: the thing a block is or is laid from, the source it is a part of, the zone it is
   --  laid as.  The first names every material; the other two only those that have one.
   Material_Thing : constant array (Blocks.Material) of Thing_Ref :=
     [Blocks.Air             => No_Thing,
      Blocks.Deep            => No_Thing,
      Blocks.Bedrock         => No_Thing,
      Blocks.Granite         => No_Thing,   --  the ground's rock: nothing quarries it (stone comes off boulders)
      Blocks.Limestone       => No_Thing,   --  as granite
      Blocks.Sandstone       => No_Thing,   --  as granite
      Blocks.Dirt            => Thing_Dirt,
      Blocks.Grass           => No_Thing,   --  turf
      Blocks.Sand            => No_Thing,
      Blocks.Gravel          => No_Thing,
      Blocks.Clay            => Thing_Clay,
      Blocks.Water           => Thing_Water,
      Blocks.Coal            => Thing_Coal,
      Blocks.Iron_Ore        => Thing_Iron_Ore,
      Blocks.Bog_Iron        => No_Thing,   --  the generator's; no id
      Blocks.Silver_Ore      => Thing_Silver_Ore,
      Blocks.Gold_Ore        => Thing_Gold_Ore,
      Blocks.Rock_Salt       => Thing_Salt,
        --  generated; the band's salt comes from the lord's cart, as the document has it until a vein is mined
      Blocks.Placer_Gravel   => No_Thing,   --  gold in river gravel: the generator's; no id
      Blocks.Boulder         => No_Thing,
        --  where the build's stone comes from: prised off by porters; the document's rock is cut by quarrymen in a
        --  quarry
      Blocks.Log             => Thing_Wood,
      Blocks.Aspen_Log       => Thing_Wood,
      Blocks.Pine_Log        => Thing_Wood,
      Blocks.Leaves          => No_Thing,
      Blocks.Dark_Leaves     => No_Thing,
      Blocks.Aspen_Leaves    => No_Thing,
      Blocks.Pine_Needles    => No_Thing,
      Blocks.Apple_Leaves    => No_Thing,
      Blocks.Berry_Bush      => No_Thing,
      Blocks.Bare_Bush       => No_Thing,
      Blocks.Tall_Grass      => No_Thing,
      Blocks.Wild_Grain      => No_Thing,
      Blocks.Wild_Vegetables => No_Thing,
      Blocks.Plank           => No_Thing,
        --  what a floor, a door or a fence is laid as: made of logs, no item of its own
      Blocks.Shingle         => No_Thing,   --  a roof's material, not used by the hovel
      Blocks.Footpath        => No_Thing,
      Blocks.Thatch          => Thing_Straw,   --  laid from straw
      Blocks.Daub            => No_Thing,
        --  laid from straw at one rate with thatch; the document's tier with daub names clay
      Blocks.Fieldstone      => Thing_Rock];   --  stone laid: a retaining wall, a stair, a step

   Material_Source : constant array (Blocks.Material) of Source_Ref :=
     [Blocks.Clay            => Src_Clay_Bed,
      Blocks.Silver_Ore      => Src_Silver_Vein,
      Blocks.Gold_Ore        => Src_Gold_Vein,
      Blocks.Boulder         => Src_Rock_Outcrop,
      Blocks.Leaves          => Src_Tree,
      Blocks.Dark_Leaves     => Src_Tree,
      Blocks.Aspen_Leaves    => Src_Tree,
      Blocks.Pine_Needles    => Src_Tree,
      Blocks.Apple_Leaves    => Src_Fruit_Tree,
      Blocks.Berry_Bush      => Src_Shrub,
      Blocks.Bare_Bush       => Src_Shrub,
      Blocks.Tall_Grass      => Src_Grass,
      Blocks.Wild_Grain      => Src_Wild_Grain,
      Blocks.Wild_Vegetables => Src_Wild_Vegetable,
      others => No_Source];

   Material_Zone : constant array (Blocks.Material) of Zone_Ref :=
     [Blocks.Footpath => Zone_Pathway,
      others => No_Zone];

   Material_World_Only : constant array (Blocks.Material) of Boolean :=
     [Blocks.Clay | Blocks.Coal | Blocks.Iron_Ore | Blocks.Silver_Ore | Blocks.Gold_Ore | Blocks.Rock_Salt => True,
      others => False];

   --  A _World_Only table marks what the world's generator makes and nothing in the colony uses yet
   --  (a coal vein lies in the ground; nobody mines it).  tools/mechanics_check.py counts those apart.

   --  Rows the build has a thing for that no list above names.
   Built_Otherwise_Buildings : constant Building_Set :=
     [Bld_Open_Yard | Bld_Staging_Area | Bld_Fisher_Hut => True, others => False];
   Built_Otherwise_Things : constant Thing_Set :=
     [Thing_Cart | Thing_Straw_Pallet | Thing_Campfire | Thing_Fishing_Rod => True, others => False];
   Built_Otherwise_Sources : constant Source_Set :=
     [Src_Deer => True, others => False];
   World_Only_Sources : constant Source_Set :=
     [Src_Aquifer => True, others => False];
   Built_Recipes : constant Recipe_Set :=
     [Rec_Fell_Tree | Rec_Forage_Berries | Rec_Forage_Vegetables | Rec_Pick_Fruit | Rec_Cut_Grass |
      Rec_Reap_Wild_Grain | Rec_Hunt_Deer | Rec_Fish_Stream | Rec_Fish_Lake |
      Rec_Draw_Water | Rec_Quarry_Rock | Rec_Cook_Pottage | Rec_Salt_Meat |
      Rec_Make_Campfire | Rec_Make_Straw_Pallet | Rec_Make_Barrel | Rec_Make_Shelves => True, others => False];

end Castle.Rows;
