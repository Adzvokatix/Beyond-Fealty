with Ada.Numerics;
with Castle.Equipment;
with Castle.Math;

--  Packed freight, excluding what the party wears and the horses' tack.
--  Planning allowances for this game. The catalogue gives examples of
--  packing and harness, but no common load standard for these roads.
package Castle.Caravan is
   --  One load of each kind per row of sleepers. Blanket bundles
   --  travel by row, three for the short tent and four otherwise.
   type Camp_Load is (Fly, Poles, Blankets);
   type Stacks is array (Camp_Load) of Natural;
   Full_Rack : constant Stacks := [Fly => 7, Poles => 7, Blankets => 27];
   Bed_M : constant := 0.77;
   Roll_M : constant := 0.115;
   function Lowering (Kind : Camp_Load) return Float is (if Kind = Poles then 0.24 else 0.42);
   function Packed_At (Base : Math.Vec3; Turn : Float; Kind : Camp_Load; Slot : Positive) return Math.Vec3;
   --  Bottom centre on the baggage rack, counted from the bed up.

   function Packed_Turn (Turn : Float; Kind : Camp_Load; Slot : Positive) return Float is
     (if Kind = Blankets or else (Kind = Fly and then Slot < 7) then Turn + Ada.Numerics.Pi / 2.0 else Turn);
   function Grip (Kind : Camp_Load) return Float is
     (case Kind is when Fly => 0.19, when Poles => 0.11, when Blankets => 0.155);

   --  The tool rack and spare tools on the kit cart, one trip each, in
   --  unloading order. Each row of posts is one upright with half of
   --  both rails and the cap. The sill board is halved the same way.
   type Rack_Load is (Pail_1, Pail_2, Pail_3, Pail_4, Outer_Posts, Inner_Posts, Shelf_Kit, Upper_Sill, Lower_Sill,
                      Roll_1, Roll_2, Pick_Bundle, Spade_Bundle, Edge_Bundle, Axe_Bundle, Bow_Bundle, Spoon_Bundle);
   type Rack_Cargo is array (Rack_Load) of Boolean;
   function Rack_At (Base : Math.Vec3; Turn : Float; Kind : Rack_Load) return Math.Vec3;
   --  Bottom centre on the kit cart, lengthwise along Turn. Pails and
   --  timber leave over the +Y board. The spares come up through the
   --  open chest beside the -Y board, all from the same place.

   function Rack_Grip (Kind : Rack_Load) return Float is
     (case Kind is
         when Pail_1 .. Pail_4 => 0.27,             --  the bail, in one hand
         when Outer_Posts | Inner_Posts => 0.15,    --  over the cords
         when Shelf_Kit .. Lower_Sill => 0.05,
         when Roll_1 | Roll_2 => 0.10,              --  a palm at each end
         when Pick_Bundle => 0.066,                 --  round the hafts
         when Spade_Bundle => 0.155,                --  the top of each cord
         when Edge_Bundle => 0.05,                  --  the handles
         when Axe_Bundle => 0.072,
         when Bow_Bundle => 0.223,                  --  the middle stave
         when Spoon_Bundle => 0.05);
   --  Palms above the load's base. Apart from a pail, take each load
   --  19 cm either side of the middle, on its lengthwise centre line.

   --  Width across a carrier's shoulder, independent of where the
   --  palms meet the cords. A thin sill is much wider than it is high.
   function Rack_Half_Width (Kind : Rack_Load) return Float is
     (case Kind is
         when Pail_1 .. Inner_Posts => 0.105,
         when Shelf_Kit .. Lower_Sill => 0.225,
         when Pick_Bundle => 0.155,
         when Spoon_Bundle => 0.05,
         when others => 0.205);

   type Freight is (Provisions, Implements, Baggage);
   type Vehicle is (Handy_Cart, Long_Cart);
   type Load is record
      Grams, Litres, Longest_Cm : Natural := 0;
   end record;
   type Manifest is array (Freight) of Load;
   Limit : constant array (Vehicle) of Load :=
     [Handy_Cart => (300_000, 1_400, 200),     --  2 m bed, boards to 70 cm
      Long_Cart  => (360_000, 2_600, 260)];    --  2.6 m bolsters and 1 m racks
   type Train is array (Freight) of Vehicle;

   function Pack (Salt_Lb, Rations, Grain, Seeds, People, Tents : Natural;
                  Kit : Equipment.Counts; Cask : Boolean) return Manifest;
   function Fits (Cargo : Load; Bed : Vehicle) return Boolean;
   function Choose (Loads : Manifest) return Train;
   function Fewest (Loads : Manifest) return Natural;
   --  Lower bound even if we were willing to mix loads, use only the
   --  biggest carts, and fill every last space between the bundles.
end Castle.Caravan;
