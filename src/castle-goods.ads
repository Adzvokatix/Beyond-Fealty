--  A thing from its row of John's design document (Castle.Design, through the ties of Castle.Rows):
--  where the stockyard keeps it, and what it is shown as where it has no model of its own.
--
--  The things the stores hold are still the colony's own list (Castle.Colony.Item_Kind, saved by
--  position).  What is here is keyed by the document's row, so that every thing of the document has
--  its answer whether the build has it yet or not (design_dump prints all of them, and
--  tools/mechanics_goods.py reads the same from the document: tools/design_tables.sh), and by the
--  colony's kind for the kinds that stand.
--
--    where it is kept   the row's "stored_in": the open yard (in the build: under the stockyard's
--                       coverings), the stock-house (inside the storehouse), nowhere.  That is the
--                       first level; the fitting inside (a shelf for hides, the barrels, the wall a
--                       ladder leans on) is the build's own and stays in the colony
--                       (Castle.Colony's Own_Fit).
--    its stand-in       what it is drawn as where it lies and on a shoulder, for a thing with no
--                       model of its own: by its category.  THE MAPPING IS CLAUDE'S (2026-12-09), not
--                       John's: his rows and his asset guide name each thing and say nothing of how
--                       one without a model is shown.  No kind the game has today lacks a model, so
--                       nothing in the game is drawn by it yet.
--
--  WHERE THE BUILD IS NOT THE ROW, the build's stays and is said here by hand, in Kept_As_Built and
--  Kept_Built and nowhere else (each a "Differ" line of docs/design/Mechanics_crosswalk.md, his to
--  rule).  A kind tied to a row kept at a place the build has none of (a granary, the manor), with
--  no word here of the build's own, stops every program at its start with the kind named.
--
--  A thing added to the build: its literal on the end of Item_Kind, its tie in Castle.Rows, and its
--  line in each table here and in the colony that names every kind (the compiler asks for each: the
--  pragma under this makes a table one short at its end an error, as in src/castle-rows.ads).
pragma Warning_As_Error ("too few elements*");
with Castle.Colony;
with Castle.Design;
with Castle.Rows;

package Castle.Goods is

   use Castle.Colony;
   use all type Castle.Design.Store_Place;
   use all type Castle.Design.Thing_Category;

   --  A purpose limits new deposits. Goods already there can still be collected.
   function Accepts (Purpose : Pile_Purpose; K : Item_Kind) return Boolean is
     ((K /= Earth or else Earth_Loads)
      and then (Purpose = No_Purpose
                or else (Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id
                         and then Castle.Design.Zone_Rows (Castle.Rows.Of_Purpose (Purpose)).Stores
                           (Castle.Rows.Of_Item (K)))));

   ------------------------------------------------------------------ where it is kept

   --  Yard: under the stockyard's coverings.  House: inside the storehouse.  Nowhere: not kept by
   --  the stockyard in a place of its own (it lies on ordinary ground, or is never stored).
   --  Elsewhere: at a place that is not the stockyard's, which the build may or may not have.
   type Keeping is (Yard, House, Nowhere, Elsewhere);

   function Place (T : Castle.Design.Thing_Id) return Keeping is
     (case Castle.Design.Thing_Rows (T).Stored_In is
         when In_Open_Yard   => Yard,
         when In_Stock_House => House,
         when In_None        => Nowhere,
         when In_Granary | In_Manor | In_Pasture | In_Stable | In_Staging_Area => Elsewhere);

   --  By hand: the build, where it is not the row.
   Kept_As_Built : constant array (Item_Kind) of Boolean :=
     [Nothing    => False,
      Berries    => False,
      Wood       => False,
      Stone      => False,
      Water      => True,    --  the row: nowhere ("drawn on demand from wells and sources"); the build: the
                             --  storehouse's water barrels
      Straw      => False,
      Meat       => False,
      Hide       => False,
      Carcass    => False,
      Vegetables => False,
      Apples     => False,
      Sticks     => False,
      Grain      => True,    --  the row: the granary, which a stockyard has none of (a farmstead may: In_Granary,
                             --  below); the build: the storehouse's floor
      Earth      => False,
      Salt       => False,
      Ladder     => False,
      Ration_Bread => False,
      Seed_Grain | Vegetable_Seed => True, Hay | Hive_Goods | Fish => False];
   Kept_Built : constant array (Item_Kind) of Keeping :=
     [Nothing    => Nowhere,
      Berries    => Nowhere,
      Wood       => Nowhere,
      Stone      => Nowhere,
      Water      => House,
      Straw      => Nowhere,
      Meat       => Nowhere,
      Hide       => Nowhere,
      Carcass    => Nowhere,
      Vegetables => Nowhere,
      Apples     => Nowhere,
      Sticks     => Nowhere,
      Grain      => House,
      Earth      => Nowhere,
      Salt       => Nowhere,
      Ladder     => Nowhere,
      Ration_Bread => Nowhere,
      Seed_Grain | Vegetable_Seed => House, Hay | Hive_Goods | Fish => Nowhere];   --  (seed sacks as grain)
   --  (read only where Kept_As_Built says so; a kind with no row at all, a carcass, sticks, a ladder,
   --  is kept nowhere: what a ladder leans on is its fitting, the colony's own)

   function Row_Place (K : Item_Kind) return Keeping is
     (if Castle.Rows.Of_Item (K) not in Castle.Design.Thing_Id then Nowhere
      elsif Place (Castle.Rows.Of_Item (K)) = Elsewhere
      then raise Program_Error
             with "Castle.Goods: " & K'Image & " is kept by its row at a place the build has none of ("
                  & Castle.Design.Thing_Rows (Castle.Rows.Of_Item (K)).Stored_In'Image
                  & "): say where the build keeps it in Kept_As_Built"
      else Place (Castle.Rows.Of_Item (K)));

   Kept : constant array (Item_Kind) of Keeping :=
     [for K in Item_Kind => (if Kept_As_Built (K) then Kept_Built (K) else Row_Place (K))];

   --  What a farmstead's granary takes: what its row keeps in one (the document has flour, flax seed and herb
   --  seed besides, which the build has none of).
   function In_Granary (K : Item_Kind) return Boolean is
     (Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id
      and then Castle.Design.Thing_Rows (Castle.Rows.Of_Item (K)).Stored_In = Castle.Design.In_Granary);

   ------------------------------------------------------------------ its stand-in

   --  What a thing with no model of its own is shown as.  By its category (the mapping is mine):
   --  a drink in a barrel; food, seed and what is raw or used up in a sack; what is made (tools,
   --  arms, clothes, worked goods, trade goods) in a crate; furniture, fixtures, vehicles and
   --  livestock are not goods carried and heaped, and have none.
   type Stand_In is (No_Stand_In, Sack, Barrel, Crate);

   function Shown_As (T : Castle.Design.Thing_Id) return Stand_In is
     (case Castle.Design.Thing_Rows (T).Category is
         when Cat_Drink                                        => Barrel,
         when Cat_Food | Cat_Seed | Cat_Raw | Cat_Consumable   => Sack,
         when Cat_Tool | Cat_Weapon | Cat_Armor | Cat_Clothing | Cat_Improved | Cat_Advanced | Cat_Trade
            | Cat_Decoration                                   => Crate,
         when Cat_Furniture | Cat_Fixture | Cat_Vehicle | Cat_Livestock => No_Stand_In);

   --  By hand: the kinds the game draws its own way where they lie and when carried (logs stacked,
   --  baskets, joints, sheaves ...: game/castle_game.adb, Show_Stockpiles).  False: the kind has no
   --  model of its own yet and is drawn as its stand-in.  Every kind the game has today is True.
   Own_Look : constant array (Item_Kind) of Boolean :=
     [Nothing    => True,
      Berries    => True,
      Wood       => True,
      Stone      => True,
      Water      => True,
      Straw      => True,
      Meat       => True,
      Hide       => True,
      Carcass    => True,
      Vegetables => True,
      Apples     => True,
      Sticks     => True,
      Grain      => True,
      Earth      => True,
      Salt       => True,
      Ladder     => True,
      Cart_Provision | Hay | Hive_Goods | Fish => True];

   --  For a kind of the colony's: its row's; a kind with no row has none.
   function Shown_As (K : Item_Kind) return Stand_In is
     (if Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id then Shown_As (Castle.Rows.Of_Item (K)) else No_Stand_In);

   --  Kind K is drawn as a stand-in (it has no model of its own, and its row gives it one).
   function Stood_In (K : Item_Kind) return Boolean is (not Own_Look (K) and then Shown_As (K) /= No_Stand_In);

end Castle.Goods;
