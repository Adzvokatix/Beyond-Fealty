with Castle.Blocks;
with Castle.Fields;  use Castle.Fields;
with Castle.Flora;   use Castle.Flora;
with Castle.Geology; use Castle.Geology;

package body Castle.Deer_Habitat is
   use Castle.Dims;
   use Castle.Hash;
   use Castle.Maps;
   use Castle.Math;
   use type Castle.Blocks.Material;
   use type Castle.Hash.U64;

   function At_Point (X, Y : Float) return Site_Id is
      function Sector (V : Float) return Natural is
        (if V <= 0.0 then 0 elsif V >= Float (Size_M) then Sites_Across - 1
         else Natural (Float'Floor (V / Float (Sector_M))));
   begin
      return Sector (Y) * Sites_Across + Sector (X) + 1;
   end At_Point;

   function Distance_2 (A, B : Vec3) return Float is
     ((A.X - B.X) ** 2 + (A.Y - B.Y) ** 2);

   --  Rank possible clearings on the metre fields first. A silted
   --  basin can have no standing water but only 40 cm to its table.
   function Quality (W : World; X, Y : Float) return Float is
      K : constant Cell_Range := Idx (Integer (Float'Floor (X)), Integer (Float'Floor (Y)));
      Cover, Edge, Water : Float;
   begin
      if W.Kind (K) /= Dry or else W.Slope (K) > 0.25
        or else W.Height (K) - W.Water_Table (K) < 0.5
        or else W.Moisture (K) < 0.1 or else W.Dist_Water (K) < 3.0
      then
         return 0.0;
      end if;
      Cover := Forest_Density (W, X, Y);
      if Cover > 0.65 then
         return 0.0;
      end if;
      Edge := Float'Max
        (Float'Max (Forest_Density (W, X - 16.0, Y), Forest_Density (W, X + 16.0, Y)),
         Float'Max (Forest_Density (W, X, Y - 16.0), Forest_Density (W, X, Y + 16.0)));
      Water := Float'Max (0.0, 1.0 - W.Dist_Water (K) / 180.0);
      return 0.34 * (1.0 - Cover) + 0.32 * Edge + 0.20 * Water + 0.14 * (1.0 - 4.0 * W.Slope (K));
   end Quality;

   --  Half-metre cells about the central one. Keep the highest of
   --  the four quarter-metre columns for a step. Require a level
   --  footing over all four for each animal and the centre.
   Radius : constant := 14;
   subtype Offset is Integer range -Radius .. Radius;
   subtype Index is Natural range 0 .. 2 * Radius;
   type Ground_Cell is record
      Row   : Integer := -1;  --  unknown, or 0 for an obstruction
      Level : Boolean := False;
   end record;
   type Patch is array (Index, Index) of Ground_Cell;

   --  Use the same trees, bushes and boulders as a generated stack,
   --  including those rooted outside this patch. Keep clear of their
   --  entire possible footprint. This also excludes low branches
   --  without constructing each tree's crown.
   procedure Mark_Cover (W : World; X0, Y0 : Integer; Ground : in out Patch) is
      Width : constant := (2 * Radius + 1) * 2;
      Margin : constant := 2;  --  half a metre beyond the walking cell
      procedure Block (X, Y, Reach : Integer) is
      begin
         for I in Integer'Max (0, Floor_Div (X - Reach - Margin - X0, 2)) ..
           Integer'Min (Index'Last, Floor_Div (X + Reach + Margin - X0, 2))
         loop
            for J in Integer'Max (0, Floor_Div (Y - Reach - Margin - Y0, 2)) ..
              Integer'Min (Index'Last, Floor_Div (Y + Reach + Margin - Y0, 2))
            loop
               Ground (I, J).Row := 0;
            end loop;
         end loop;
      end Block;
      Tree_Pad : constant := Tree_Reach + 2 + Margin;
      Rock_Pad : constant := Rock_Reach + Margin;
      Bush_Pad : constant := 4 + Margin;
   begin
      for I in Floor_Div (X0 - Tree_Pad, Tree_Cell) .. (X0 + Width + Tree_Pad) / Tree_Cell loop
         for J in Floor_Div (Y0 - Tree_Pad, Tree_Cell) .. (Y0 + Width + Tree_Pad) / Tree_Cell loop
            declare
               T : constant Tree := Tree_At (W, I, J);
            begin
               if T.Valid then
                  Block (T.Bx, T.By, Tree_Reach + T.Trunk_W);
                  if Ground (Radius, Radius).Row = 0 then
                     return;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      for I in Floor_Div (X0 - Rock_Pad, Rock_Cell) .. (X0 + Width + Rock_Pad) / Rock_Cell loop
         for J in Floor_Div (Y0 - Rock_Pad, Rock_Cell) .. (Y0 + Width + Rock_Pad) / Rock_Cell loop
            declare
               L : constant Lump := Boulder_At (W, I, J);
            begin
               if L.Valid then
                  Block (L.Cx, L.Cy, Rock_Reach_Of (L));
               end if;
            end;
         end loop;
      end loop;
      for I in Floor_Div (X0 - Bush_Pad, Bush_Cell) .. (X0 + Width + Bush_Pad) / Bush_Cell loop
         for J in Floor_Div (Y0 - Bush_Pad, Bush_Cell) .. (Y0 + Width + Bush_Pad) / Bush_Cell loop
            declare
               L : constant Lump := Bush_At (W, I, J);
            begin
               if L.Valid then
                  Block (L.Cx, L.Cy, L.Rh + 1);
               end if;
            end;
         end loop;
      end loop;
   end Mark_Cover;

   function Family (W : World; X, Y : Integer; Seed : U64) return Site is
      X0 : constant Integer := 2 * (X - Radius);
      Y0 : constant Integer := 2 * (Y - Radius);
      Ground : Patch;
      Group : Site;
      Count : Natural := 0;
      function Point (I, J, Z : Integer) return Vec3 is
        ((Float (X + I) + 0.5) * 0.5, (Float (Y + J) + 0.5) * 0.5, Float (Z) * 0.25);

      function Row_At (I, J : Offset; Stand : Boolean := False) return Natural is
         Spot : Ground_Cell renames Ground (I + Radius, J + Radius);
         Hi : Natural := 0;
         Lo : Natural := Height_B;
      begin
         if Spot.Row < 0 then
            Spot.Row := 0;
            for Bx in 2 * (X + I) .. 2 * (X + I) + 1 loop
               for By in 2 * (Y + J) .. 2 * (Y + J) + 1 loop
                  declare
                     C : constant Column := Prepare_Column (W, Bx, By);
                     K : constant Cell_Range := Idx (Bx / Blocks_Per_Meter, By / Blocks_Per_Meter);
                  begin
                     if C.Kind /= Dry or else C.Water_Top > C.Solid or else C.Slope > 0.32
                       or else W.Height (K) - W.Water_Table (K) < 0.5
                       or else Top_Material (W, C, Bx, By) /= Castle.Blocks.Grass
                     then
                        return 0;
                     end if;
                     Hi := Integer'Max (Hi, C.Solid);
                     Lo := Integer'Min (Lo, C.Solid);
                  end;
               end loop;
            end loop;
            if Hi - Lo <= 1 then
               Spot := (Hi, Hi = Lo);
            end if;
         end if;
         return (if Stand and then not Spot.Level then 0 else Spot.Row);
      end Row_At;

      --  A stair-step line on the ground to the common centre.
      --  One row each way at most. Each step is reversible.
      function Joined (I, J : Offset; Z : Positive) return Boolean is
         A : Offset := I;
         B : Offset := J;
         Last : Positive := Z;
         Row : Natural;
      begin
         while A /= 0 or else B /= 0 loop
            if abs A > abs B then
               A := A + (if A < 0 then 1 else -1);
            else
               B := B + (if B < 0 then 1 else -1);
            end if;
            Row := Row_At (A, B);
            if Row = 0 or else abs (Row - Last) > 1 then
               return False;
            end if;
            Last := Row;
         end loop;
         return True;
      end Joined;

      --  The resting herd may move slowly between two points.
      --  Keep the entire box of each short line on the same floor,
      --  clear of every other box independently of the grazing phase.
      procedure Grazing is
         function Gap (A, B, C, D : Float) return Float is
           (Float'Max (0.0, Float'Max (Float'Min (A, B) - Float'Max (C, D),
                                       Float'Min (C, D) - Float'Max (A, B))));
         function Gap_2 (A, B, C, D : Vec3) return Float is
           (Gap (A.X, B.X, C.X, D.X) ** 2 + Gap (A.Y, B.Y, C.Y, D.Y) ** 2);
      begin
         Group.Graze := Group.Feet;
         for M in Member_Id loop
            declare
               P : constant Vec3 := Group.Feet (M);
               I : constant Offset := Integer ((P.X - Group.Centre.X) * 2.0);
               J : constant Offset := Integer ((P.Y - Group.Centre.Y) * 2.0);
               Z : constant Natural := Integer (P.Z * 4.0);
               Key : constant U64 := Derive (Seed, U64 (M));
            begin
               for Try in 1 .. 24 loop
                  declare
                     Dx : constant Integer := Integer (Hash_2 (Key, Try, 0) mod 9) - 4;
                     Dy : constant Integer := Integer (Hash_2 (Key, Try, 1) mod 9) - 4;
                     A : constant Integer := I + Dx;
                     B : constant Integer := J + Dy;
                     Q : constant Vec3 := Point (A, B, Z);
                  begin
                     if Dx * Dx + Dy * Dy in 4 .. 16 and then A * A + B * B <= Radius ** 2
                       and then (for all N in Member_Id =>
                         M = N or else Gap_2 (P, Q, Group.Feet (N), Group.Graze (N)) >= 1.75 ** 2)
                       --  Retain a six metre exit from the whole line.
                       and then (for some V of Group.Feet => Gap_2 (P, Q, V, V) >= 6.0 ** 2)
                       and then (for all U in Integer'Min (I, A) .. Integer'Max (I, A) =>
                         (for all V in Integer'Min (J, B) .. Integer'Max (J, B) =>
                           Row_At (U, V, Stand => True) = Z))
                     then
                        Group.Graze (M) := Q;
                        exit;
                     end if;
                  end;
               end loop;
            end;
         end loop;
      end Grazing;

      Centre_Row : Natural;
   begin
      Mark_Cover (W, X0, Y0, Ground);
      Centre_Row := Row_At (0, 0, Stand => True);
      if Centre_Row = 0 then
         return (others => <>);
      end if;
      Group.Centre := Point (0, 0, Centre_Row);
      for Try in 1 .. 56 loop
         declare
            I : constant Offset := Integer (Hash_2 (Seed, Try, 0) mod (2 * Radius + 1)) - Radius;
            J : constant Offset := Integer (Hash_2 (Seed, Try, 1) mod (2 * Radius + 1)) - Radius;
            P : Vec3 := Point (I, J, 0);
            Z : Natural;
         begin
            if I * I + J * J in (if Count = 0 then 12 ** 2 else 6 ** 2) .. Radius ** 2
              and then (for all M in 1 .. Count => Distance_2 (P, Group.Feet (M)) >= 2.5 ** 2)
            then
               Z := Row_At (I, J, Stand => True);
               if Z > 0 and then Joined (I, J, Z) then
                  P.Z := Float (Z) * 0.25;
                  Count := Count + 1;
                  Group.Feet (Count) := P;
                  exit when Count = Initial_Size;
               end if;
            end if;
         end;
      end loop;
      --  From each animal, at least one of the others must be
      --  six metres away by a route through the clearing.
      if Count = Initial_Size and then
        (for all A of Group.Feet => (for some B of Group.Feet => Distance_2 (A, B) >= 6.0 ** 2))
      then
         Grazing;
         Group.Present := True;
         Group.Seed := Seed;
         return Group;
      end if;
      return (others => <>);
   end Family;

   function Choose (W : World; Sx, Sy : Natural; Seed : U64) return Site is
      Chance : constant Float := Unit (Mix (Seed));
      --  One jittered position per 16 m square. A home can be close
      --  to a sector line. Only the real map edge needs a margin.
      Samples : constant := 4;
      Reach : constant := Sector_M * 2 / Samples;
      type Candidate is record
         X, Y : Natural;
         Score : Float;
      end record;
      Choices : array (1 .. Samples ** 2) of Candidate;
      Best : Positive;
      Group : Site;
   begin
      if Chance >= 0.90 then
         return (others => <>);
      end if;
      for N in Choices'Range loop
         declare
            X : constant Natural := (Sx * Samples + (N - 1) mod Samples) * Reach + Integer (Hash_2 (Seed, N, 2) mod Reach);
            Y : constant Natural := (Sy * Samples + (N - 1) / Samples) * Reach + Integer (Hash_2 (Seed, N, 3) mod Reach);
         begin
            Choices (N) := (X, Y, (if X in Radius .. Size_M * 2 - Radius - 1 and then Y in Radius .. Size_M * 2 - Radius - 1
                                   then Quality (W, Float (X) * 0.5 + 0.25, Float (Y) * 0.5 + 0.25) else 0.0));
         end;
      end loop;
      for Try in Choices'Range loop
         Best := Choices'First;
         for N in Choices'Range loop
            if Choices (N).Score > Choices (Best).Score then
               Best := N;
            end if;
         end loop;
         exit when Choices (Best).Score = 0.0 or else Chance >= 0.35 + 0.55 * Choices (Best).Score;
         Group := Family (W, Choices (Best).X, Choices (Best).Y, Seed);
         if Group.Present then
            return Group;
         end if;
         Choices (Best).Score := 0.0;
      end loop;
      return (others => <>);
   end Choose;

   procedure Survey (W : World; Sites : out Range_Map) is
      Key : constant U64 := Derive (W.Seed, 16#4445_4552#);
      Lost : array (Site_Id) of Boolean := [others => False];
   begin
      for Id in Sites'Range loop
         declare
            X : constant Natural := (Id - 1) mod Sites_Across;
            Y : constant Natural := (Id - 1) / Sites_Across;
         begin
            Sites (Id) := Choose (W, X, Y, Hash_2 (Key, X, Y));
         end;
      end loop;
      --  A neighbouring sector can be too close. Resolve all ties
      --  against the original proposals before removing any family.
      for Id in Sites'Range loop
         if Sites (Id).Present then
            for Other in Id + 1 .. Natural'Min (Id + Sites_Across + 1, Max_Sites) loop
               if Sites (Other).Present and then
                 Distance_2 (Sites (Id).Centre, Sites (Other).Centre) < Separation_M ** 2
               then
                  Lost (if Sites (Id).Seed < Sites (Other).Seed then Id else Other) := True;
               end if;
            end loop;
         end if;
      end loop;
      for Id in Sites'Range loop
         if Lost (Id) then
            Sites (Id) := (others => <>);
         end if;
      end loop;
   end Survey;
end Castle.Deer_Habitat;
