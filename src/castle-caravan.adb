with Ada.Numerics.Elementary_Functions;
package body Castle.Caravan is
   function Packed_At (Base : Math.Vec3; Turn : Float; Kind : Camp_Load; Slot : Positive) return Math.Vec3 is
      use Ada.Numerics.Elementary_Functions, Castle.Math;
      X : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Y : constant Vec3 := (-X.Y, X.X, 0.0);
      J : constant Natural := Slot - 1;
      function Place (Along, Across, Height : Float) return Vec3 is
        (Base + X * Along + Y * Across + (0.0, 0.0, Bed_M + Height));
   begin
      case Kind is
         when Fly =>
            return (if Slot = 7 then Place (0.02, 0.0, 1.061)
                    else Place (-0.975 + 0.39 * Float (J), 0.0, 0.716));
         when Poles =>
            return (if Slot <= 4 then Place (0.0, (Float (J) - 1.5) * 0.23, 0.462)
                    else Place (0.0, (Float (J) - 5.0) * 0.23, 0.588));
         when Blankets =>
            --  Stack each row's rolls across the bed. Leave the top
            --  space empty on the three-place north row. A carrier can
            --  take the entire stack without drawing from another.
            declare
               Bay : constant Natural := (if Slot >= 20 then J + 1 else J);
            begin
               return Place (Float (Bay / 4 - 3) * 0.34, 0.0, Float (Bay mod 4) * Roll_M);
            end;
      end case;
   end Packed_At;

   function Rack_At (Base : Math.Vec3; Turn : Float; Kind : Rack_Load) return Math.Vec3 is
      use Ada.Numerics.Elementary_Functions, Castle.Math;
      X : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Y : constant Vec3 := (-X.Y, X.X, 0.0);
      function Place (Along, Across, Height : Float) return Vec3 is
        (Base + X * Along + Y * Across + (0.0, 0.0, Bed_M + Height));
   begin
      --  The timber fills 1.30 x 0.45 x 0.30 m between the chest and
      --  the +Y board. The pails stand on both rows of posts.
      return (case Kind is
                 when Pail_1 .. Pail_4 => Place (0.775 - 0.30 * Float (Rack_Load'Pos (Kind)), 0.33, 0.30),
                 when Outer_Posts => Place (0.31, 0.395, 0.15),
                 when Inner_Posts => Place (0.31, 0.165, 0.15),
                 when Shelf_Kit   => Place (0.31, 0.275, 0.10),
                 when Upper_Sill  => Place (0.31, 0.275, 0.05),
                 when Lower_Sill  => Place (0.31, 0.275, 0.0),
                 --  Longer than the chest, so across its rim.
                 when Spade_Bundle | Bow_Bundle => Place (0.24, -0.22, 0.40),
                 when others => Place (0.24, -0.22, 0.34));
   end Rack_At;

   use Equipment;
   Packed : constant array (Tool) of Load :=
     [Axe           => (1_900, 12,  98),
      Builders_Roll => (5_500, 32,  80),
      Bow           => (1_200, 15, 177),
      Bucket        => (2_400, 29,  38),
      Pickaxe       => (3_200, 16, 102),
      Ladle         => (  400,  2,  55),
      Shovel        => (2_400, 24, 135),
      Sickle        => (  900,  6,  48)];

   function Pack (Salt_Lb, Rations, Grain, Seeds, People, Tents : Natural;
                  Kit : Counts; Cask : Boolean) return Manifest is
      Loads : Manifest;
      procedure Add (To : Freight; N, Grams, Litres, Cm : Natural) is
         L : Load renames Loads (To);
      begin
         if N > 0 then
            L.Grams := L.Grams + N * Grams;
            L.Litres := L.Litres + N * Litres;
            L.Longest_Cm := Natural'Max (L.Longest_Cm, Cm);
         end if;
      end Add;
   begin
      Add (Provisions, Salt_Lb, 454, 1, 50);
      Add (Provisions, Rations, 1_000, 3, 42);
      Add (Provisions, Grain, 1_000, 2, 50);
      Add (Provisions, Seeds, 200, 1, 30);
      Add (Provisions, 1, 14_000, 130, 98);  --  chests, baskets and sacks
      Add (Provisions, People, 500, 2, 26);    --  bowls, spoons and cups
      for T in Tool loop
         Add (Implements, Kit (T), Packed (T).Grams, Packed (T).Litres, Packed (T).Longest_Cm);
      end loop;
      Add (Implements, 1, 68_000, 176, 125);  --  tool rack in 32 pieces, 135 L of timber
      Add (Implements, 1, 16_000, 105, 87);   --  iron pot, bail and hearth gear
      Add (Implements, 2, 500, 1, 18);         --  tinderboxes
      Add (Implements, 60, 60, 1, 82);         --  arrows in quivers
      Add (Implements, 2, 800, 9, 184);        --  rod sections and line
      Add (Implements, 1, 15_000, 145, 96);    --  tool chest, cords and covers
      if Cask then
         Add (Implements, 1, 24_000, 245, 80); --  filled locally
      end if;
      Add (Baggage, Tents, 16_000, 88, 120);   --  dry canvas
      Add (Baggage, Tents, 18_000, 118, 248);  --  jointed poles, pegs and guys
      Add (Baggage, People, 4_000, 34, 76);    --  blanket and personal bundle
      return Loads;
   end Pack;

   function Fits (Cargo : Load; Bed : Vehicle) return Boolean is
     (Cargo.Grams <= Limit (Bed).Grams and then Cargo.Litres <= Limit (Bed).Litres
      and then Cargo.Longest_Cm <= Limit (Bed).Longest_Cm);

   function Choose (Loads : Manifest) return Train is
      Result : Train;
   begin
      for F in Freight loop
         if Fits (Loads (F), Handy_Cart) then
            Result (F) := Handy_Cart;
         elsif Fits (Loads (F), Long_Cart) then
            Result (F) := Long_Cart;
         else
            raise Constraint_Error with "Split the opening load for " & F'Image;
         end if;
      end loop;
      return Result;
   end Choose;

   function Fewest (Loads : Manifest) return Natural is
      Mass, Bulk : Natural := 0;
      L : Load renames Limit (Long_Cart);
   begin
      for Cargo of Loads loop
         Mass := Mass + Cargo.Grams;
         Bulk := Bulk + Cargo.Litres;
      end loop;
      return Natural'Max ((Mass + L.Grams - 1) / L.Grams, (Bulk + L.Litres - 1) / L.Litres);
   end Fewest;
end Castle.Caravan;
