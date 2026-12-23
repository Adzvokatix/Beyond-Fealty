separate (Castle.Colony)
procedure Place_Bed (I : Positive) is
   M      : Member renames Band (I);
   Turn   : constant Float := (if I mod 2 = 1 then 1.0 else -1.0);
   Best   : Float := Float'Last;
   Wood_P : constant Vec3 := Firewood_Place;
   Families : constant Boolean := Household_Start and then Camp_Square and then Square_Is_Fifteen;

   --  The rendered mat is 1.90 by 0.80 m, centred 1.05 m back from
   --  the feet. Leave 5 cm beside each edge. Rounded line ends would
   --  reject neighbouring mats that meet at an angle without touching.
   function Mat_Area (Feet : Vec3; Dir : Float) return Castle.Nav.Kept_Corners is
      U : constant Vec3 := (Cos (Dir), Sin (Dir), 0.0);
      V : constant Vec3 := (-U.Y, U.X, 0.0) * (Bed_Apart_M / 2.0);
      C : constant Vec3 := Feet - U * 1.05;
   begin
      return [C + U + V, C - U + V, C - U - V, C + U - V];
   end Mat_Area;

   procedure Try_Bed (C, At_Feet, U : Vec3; R : Float) is
      Feet : Vec3 := At_Feet;
      Dir  : constant Float := Arctan (U.Y, U.X);
      Sz   : constant Float := Castle.Nav.Surface_Z (C.X, C.Y);
      Ok   : Boolean;
      Lo, Hi : Integer;
   begin
      if Sz < 0.0 or else Flat_Dist (C, Wood_P) <= 1.6 then
         return;
      end if;
      Lie_Ground (C, U.X, U.Y, B (Sz) - 1, Ok, Lo, Hi);
      if not Ok or else Hi - Lo > Bed_Uneven_B or else R + Bed_Step_M * Float (Hi - Lo) >= Best then
         return;
      end if;
      Feet.Z := Float (Hi + 1) * 0.25;
      for J in 1 .. N_Members loop
         if J /= I and then (Band (J).Placed or else Band (J).Bed)
           and then (if Families then Castle.Nav.Overlap (Mat_Area (Feet, Dir),
                                                          Mat_Area (Band (J).Bed_At, Band (J).Bed_Dir))
                     else Lie_Gap (Feet, Dir, Band (J).Bed_At, Band (J).Bed_Dir) < Bed_Apart_M)
         then
            return;
         end if;
      end loop;
      declare
         Way : constant Castle.Nav.Route := Castle.Nav.Plan (Cook_Side, Feet, Budget => 20_000, Within => Own_Region);
      begin
         if Castle.Nav."=" (Way.Result, Castle.Nav.Found) and then Way.N > 0
           and then Flat_Dist (Way.Pts (Way.N).P, Feet) <= 0.6
         then
            Best := R + Bed_Step_M * Float (Hi - Lo);
            M.Bed_At := Feet;
            M.Bed_Dir := Dir;
            M.Bed_Lo := Lo;
            M.Bed_Hi := Hi;
         end if;
      end;
   end Try_Bed;

   procedure Try_Place (R, A : Float) is
      C : constant Vec3 := (Camp_At.X + R * Cos (A), Camp_At.Y + R * Sin (A), 0.0);
      U : constant Vec3 := (-Sin (A) * Turn, Cos (A) * Turn, 0.0);
   begin
      Try_Bed (C, C + U, U, R);
   end Try_Place;

   --  For the older rings, take the first arc with room. Work this out
   --  from the roster so each child keeps the same place on growing
   --  up or when a parent is away. Leave slot zero open on every ring for
   --  the way to the firewood. Two outer places remain in reserve.
   procedure Family_Place is
      Capacity : constant array (1 .. 3) of Positive := [7, 10, 12];
      Used : array (Capacity'Range) of Natural := [others => 0];
      Size : array (1 .. Max_Members) of Natural := [others => 0];
      Place : Positive := 1;
   begin
      for J in 1 .. N_Members loop
         Size (Household_Of (J)) := Size (Household_Of (J)) + 1;
         if Offspring (I) and then J < I and then Offspring (J) and then Household_Of (J) = M.Household then
            Place := Place + 1;
         end if;
      end loop;
      if Offspring (I) then
         Place := Place + 1;
      elsif M.Role = Working_Spouse then
         Place := Size (M.Household);
      end if;
      --  First fit by whole household. Single workers fill the spare
      --  places after the families. Keep a blocked row off the plan,
      --  including the ground under the uprights at both ends.
      declare
         Taken : array (Pitch_Number) of Natural := [others => 0];
         function Open_Row (T : Tent_View) return Boolean is
            Z : constant Integer := B (T.Centre.Z) - 1;
            Free : Boolean := True;

            --  The first sleepers arrive before the bank is faced.
            --  Project the whole block onto both axes of the fly.
            Pad : constant Float := (abs T.Outward.X + abs T.Outward.Y) * 0.125;
            procedure Check_Step (Bx, By, Top, Stone, Level : Integer) is
               pragma Unreferenced (Stone);
            begin
               if Free and then Top /= Level then
                  declare
                     D : constant Vec3 := ((Float (Bx) + 0.5) * 0.25 - T.Centre.X,
                                           (Float (By) + 0.5) * 0.25 - T.Centre.Y, 0.0);
                  begin
                     if abs Dot (D, T.Outward) < Tent_Depth * 0.5 + Pad
                       and then abs Dot (D, T.Across) < Float (T.Places) * Tent_Spacing * 0.5 + Pad
                     then
                        Free := False;
                     end if;
                  end;
               end if;
            end Check_Step;
         begin
            For_Wall_Plan (Check_Step'Access);
            if not Free then
               return False;
            end if;
            for X in -8 .. 8 loop
               for Y in -5 .. 5 loop
                  declare
                     P : constant Vec3 :=
                       T.Centre + T.Across * (Float (X * T.Places) * Tent_Spacing / 16.0)
                       + T.Outward * (Float (Y) * Tent_Depth / 10.0);
                     Bx : constant Integer := B (P.X);
                     By : constant Integer := B (P.Y);
                  begin
                     if Zone_Of_Block (Bx, By) /= Camp_Zone_N or else Near_Path (P.X, P.Y, 0.0)
                       or else Mat (Bx, By, Z) not in Grass | Dirt | Sand | Gravel | Clay | Placer_Gravel | Bog_Iron
                       or else Mat (Bx, By, Z + 1) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
                       or else (for some Up in 2 .. 11 => Class_Of (Mat (Bx, By, Z + Up)) = Solid)
                     then
                        return False;
                     end if;
                  end;
               end loop;
            end loop;
            return True;
         end Open_Row;
      begin
         if Tent_Camp then
            for Family in 1 .. M.Household loop
               for K in Taken'Range loop
                  if Taken (K) + Size (Family) <= Berths (K) then
                     if Family = M.Household then
                        declare
                           T : constant Tent_View := Pitch (K);
                           Feet : constant Vec3 := Berth (T, Taken (K) + Place);
                        begin
                           if T.Outside or else Open_Row (T) then
                              Try_Bed (Feet + T.Outward, Feet, T.Outward * (-1.0), Radius_M (K));
                              if Best < Float'Last then
                                 return;
                              end if;
                           end if;
                        end;
                     end if;
                     Taken (K) := Taken (K) + Size (Family);
                     exit;
                  end if;
               end loop;
            end loop;
         end if;
      end;
      for Family in 1 .. M.Household loop
         for Ring in Capacity'Range loop
            if Used (Ring) + Size (Family) <= Capacity (Ring) then
               if Family = M.Household then
                  Try_Place (Bed_Near_M + 1.15 * Float (Ring - 1),
                             Camp_Turn - Ada.Numerics.Pi / 4.0
                             + 2.0 * Ada.Numerics.Pi * Float (Used (Ring) + Place) / Float (Capacity (Ring) + 1));
                  return;
               end if;
               Used (Ring) := Used (Ring) + Size (Family);
               exit;
            end if;
         end loop;
      end loop;
   end Family_Place;

   R : Float := Bed_Near_M;
begin
   if Families then
      Family_Place;
   end if;
   --  A path, a stair or uneven ground can take the preferred place.
   if Best = Float'Last then
      while R <= Bed_Far_M + 0.001 and then Best > R loop
         declare
            N : constant Positive := Positive'Max (8, Integer (2.0 * Ada.Numerics.Pi * R / Bed_Ring_M));
         begin
            for K in 0 .. N - 1 loop
               Try_Place (R, Camp_Turn + 2.0 * Ada.Numerics.Pi * (Float (K) + 0.5) / Float (N));
            end loop;
         end;
         R := R + Bed_Ring_M;
      end loop;
   end if;
   if Best = Float'Last then
      M.Bed_At := Bed_Spot (I);
      M.Bed_Dir := Arctan (Camp_At.Y - M.Bed_At.Y, Camp_At.X - M.Bed_At.X);
      M.Bed_Lo := -1;
      M.Bed_Hi := -1;
   end if;
   M.Placed := True;
end Place_Bed;
