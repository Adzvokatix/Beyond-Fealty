separate (Castle.Colony)
package body Tillage is
   use type Agr.Plan;
   use type Agr.Course;
   use type Agr.Crop_Kind;
   --  The headlands and balks are a courtesy to the player. They do
   --  not go into the walking map or the placement refusal tests.
   function Claimed (S : Agr.Strip) return Boolean is
      X : constant Integer := B (S.Centre.X);
      Y : constant Integer := B (S.Centre.Y);
      Reach : constant Integer := Integer'Max (40, Integer (Float'Ceiling (4.0 * Agr.Reach_M (S))) + 7);
   begin
      for L of Path_List (1 .. N_Paths) loop
         if Agr.Crosses (S, L.A, L.B, Path_Width_M / 2.0 + 0.75) then
            return True;
         end if;
      end loop;
      for R of Zones (1 .. N_Zones) loop
         if X in R.Bx0 - Reach .. R.Bx1 + Reach and then Y in R.By0 - Reach .. R.By1 + Reach then
            for K in R.First + 1 .. R.First + R.N loop
               declare
                  Row : constant Integer := Integer (Runs (K).Y);
               begin
                  if abs (Row - Y) <= Reach
                    and then Agr.Crosses (S, (Center_M (Integer (Runs (K).X0)), Center_M (Row), 0.0),
                                          (Center_M (Integer (Runs (K).X1)), Center_M (Row), 0.0), 1.0)
                  then
                     return True;
                  end if;
               end;
            end loop;
         end if;
      end loop;
      return False;
   end Claimed;

   function On_Map (X, Y : Integer) return Boolean is
     (X in 0 .. Size_B - 1 and then Y in 0 .. Size_B - 1 and then On_Own (X / Chunk_B, Y / Chunk_B));

   --  A half-metre walking cell takes the higher of its two middle
   --  columns. Confirm each quarter-metre column on either side of it.
   function Soil (X, Y : Integer) return Integer is
      Top : constant Integer := B (Castle.Nav.Surface_Z (Center_M (X), Center_M (Y))) - 1;
   begin
      for R in reverse Integer'Max (0, Top - 1) .. Top + 1 loop
         if Mat (X, Y, R) in Grass | Dirt and then Mat (X, Y, R + 1) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
           and then Mat (X, Y, R + 2) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables then
            return R;
         end if;
      end loop;
      return -1;
   end Soil;

   --  Compare the rise in the direction of the furrows before comparing
   --  distance. A level run across a hillside can have quite a fall across
   --  it. Check the full footprint of a promising site before taking it.
   function Relief (S : Agr.Strip) return Float is
      Low : Float := Float'Last;
      High : Float := 0.0;
      Rise : Float := 0.0;
   begin
      for V in -1 .. 1 loop
         declare
            Bottom : Float := Float'Last;
            Top : Float := 0.0;
         begin
            for U in -2 .. 2 loop
               declare
                  P : constant Vec3 := Agr.Point (S, (Agr.Length_M (S) / 4.0 - 0.15) * Float (U), 3.25 * Float (V));
                  X : constant Integer := B (P.X);
                  Y : constant Integer := B (P.Y);
                  Z : constant Integer := (if On_Map (X, Y) then Soil (X, Y) else -1);
                  H : constant Float := Float (Z + 1) * 0.25;
               begin
                  if Z < 0 or else abs (H - S.Centre.Z) > 1.5 then
                     return -1.0;
                  end if;
                  Bottom := Float'Min (Bottom, H);
                  Top := Float'Max (Top, H);
               end;
            end loop;
            Rise := Float'Max (Rise, Top - Bottom);
            Low := Float'Min (Low, Bottom);
            High := Float'Max (High, Top);
         end;
      end loop;
      return (if High - Low > 2.0 then -1.0 else 10.0 * Rise + 3.0 * (High - Low));
   end Relief;

   function Workable (S : Agr.Strip) return Boolean is
      Radius : constant Float := Agr.Reach_M (S) + 0.25;
      Low : Integer := Integer'Last;
      High : Integer := 0;
      P : Vec3;
   begin
      for X in B (S.Centre.X - Radius) .. B (S.Centre.X + Radius) loop
         for Y in B (S.Centre.Y - Radius) .. B (S.Centre.Y + Radius) loop
            P := (Center_M (X), Center_M (Y), S.Centre.Z);
            if Agr.Inside (S, P) then
               if not On_Map (X, Y) or else By_Canvas (P) or else Cart_On_Block (X, Y, Margin => 2)
                 or else House_On_Block (X, Y) /= 0 or else Castle.Nav.Kept_At (P.X, P.Y)
               then
                  return False;
               end if;
               declare
                  Row : constant Integer := Soil (X, Y);
               begin
                  if Row < 0 or else abs (Row + 1 - B (P.Z)) > 6 then
                     return False;
                  end if;
                  --  A hollow between samples on a long run can hide
                  --  more than the two metres allowed by Relief.
                  if S.Bays > Agr.Short_Bays then
                     Low := Integer'Min (Low, Row);
                     High := Integer'Max (High, Row);
                     if High - Low > 8 then
                        return False;
                     end if;
                  end if;
               end;
            end if;
         end loop;
      end loop;
      return True;
   end Workable;

   --  Look for a water's edge near enough to carry pails. A barrel
   --  standing on the farm is not a permanent source of irrigation.
   function Beside_Water (P : Vec3) return Boolean is
   begin
      for I in -9 .. 9 loop
         for J in -9 .. 9 loop
            declare
               X : constant Integer := B (P.X) + 8 * I;
               Y : constant Integer := B (P.Y) + 8 * J;
            begin
               if I * I + J * J <= 81 and then On_Map (X, Y) then
                  declare
                     R : constant Integer := B (Castle.Nav.Surface_Z (Center_M (X), Center_M (Y)));
                  begin
                     if R > 0 and then abs (R - B (P.Z)) <= 12 and then Mat (X, Y, R) = Water then
                        return True;
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
      return False;
   end Beside_Water;

   --  Only dry ground in reach of both headlands is worth a long run.
   --  Short parcels retain the original walk to the middle.
   function Accessible (S : Agr.Strip; From : Vec3) return Boolean is
      function Walkable (Src, Dst : Vec3) return Boolean is
        (Castle.Nav.Plan (Src, Dst, Budget => 8_000, Within => Own_Region,
                          Refuse => True).Result = Castle.Nav.Found);
   begin
      if not Walkable (From, S.Centre) then
         return False;
      end if;
      if S.Bays > Agr.Short_Bays then
         --  Follow the same seven runs as the shovel, including each
         --  turn. A reachable middle alone can conceal an outside ledge.
         declare
            Previous : Vec3 := Agr.Row_Centre (S, 0);
            Last : Integer := B (Castle.Nav.Surface_Z (Previous.X, Previous.Y));
         begin
            for Patch in 1 .. Agr.Area (S) - 1 loop
               declare
                  Next : constant Vec3 := Agr.Row_Centre (S, Patch);
                  Mid : constant Vec3 := (Next + Previous) * 0.5;
                  Half : constant Integer := B (Castle.Nav.Surface_Z (Mid.X, Mid.Y));
                  Here : constant Integer := B (Castle.Nav.Surface_Z (Next.X, Next.Y));
               begin
                  if abs (Last - Half) > Castle.Nav.Climb_B or else abs (Half - Here) > Castle.Nav.Climb_B then
                     return False;
                  end if;
                  Previous := Next;
                  Last := Here;
               end;
            end loop;
         end;
         for Sign in -1 .. 1 loop
            if Sign /= 0 then
               declare
                  End_P : Vec3 := Agr.Point (S, Float (Sign) * (Agr.Length_M (S) * 0.5 - 0.5), 0.0);
               begin
                  End_P.Z := Castle.Nav.Surface_Z (End_P.X, End_P.Y);
                  if not Walkable (S.Centre, End_P) or else not Walkable (End_P, From) then
                     return False;
                  end if;
               end;
            end if;
         end loop;
      end if;
      return True;
   end Accessible;

   function Find (Z : Positive; N : Agr.Number; From : Vec3) return Agr.Strip is
      Farm : Zone_Rec renames Zones (Z);
      Origin : constant Vec3 := (Farm.Lo + Farm.Hi) * 0.5;
      Best : Agr.Strip;
      Cost : Float := Float'Last;
      Limit : constant Agr.Bay_Count := (if Farm.Fields.Longer then Agr.Bay_Count'Last else Agr.Short_Bays);
      Original : Agr.Strip renames Farm.Fields.Strips (N);

      procedure Consider (P : Vec3; Way : Way_Index; Bays : Agr.Bay_Count) is
         S : Agr.Strip := (Centre => P, Way => Way, Bays => Bays, others => <>);
         Score : Float := Flat_Dist (P, Origin) + 6.0 * Float (Limit - Bays);
         R : Float;
      begin
         if Score - 8.0 >= Cost or else not On_Map (B (P.X), B (P.Y))
           or else Flat_Dist (P, Origin) > 47.0
         then
            return;
         end if;
         S.Centre.Z := Castle.Nav.Surface_Z (P.X, P.Y);
         if not Agr.Marked (S) or else abs (S.Centre.Z - From.Z) > 5.0 then
            return;
         end if;
         for J in 1 .. N_Zones loop
            if Zones (J).Purpose = Farmstead then
               for K in 1 .. Agr.Limit (Zones (J).Fields) loop
                  if (J /= Z or else K /= N) and then Agr.Marked (Zones (J).Fields.Strips (K))
                    and then Agr.Overlap (S, Zones (J).Fields.Strips (K))
                  then
                     return;
                  end if;
               end loop;
            end if;
         end loop;
         for Other of Farm.Fields.Strips (1 .. Agr.Limit (Farm.Fields)) loop
            if Agr.Marked (Other) and then Other.Way mod 4 = Way mod 4
              and then abs Dot (S.Centre - Other.Centre, Agr.Along (Way)) < 0.5
              and then Flat_Dist (Other.Centre, P) < 9.0
            then
               Score := Score - 8.0;
            end if;
         end loop;
         if Way mod 2 /= Farm.Way mod 2 then
            Score := Score + 2.0;
         end if;
         if Score >= Cost or else Claimed (S) then
            return;
         end if;
         R := Relief (S);
         if R < 0.0 or else Score + R >= Cost then
            return;
         end if;
         Score := Score + R;
         if S.Bays <= Agr.Short_Bays then
            declare
               Wet : constant Boolean := Beside_Water (S.Centre);
            begin
               S.Water := [others => Wet];
            end;
         else
            --  At the far end of a sloping field a pail may need to go
            --  further uphill than the strip centre suggests.
            for K in 1 .. S.Bays loop
               declare
                  Pail : Vec3 := Agr.Point (S, Agr.Bay_M * (Float (K) - 0.5) - Agr.Length_M (S) / 2.0, 0.0);
               begin
                  Pail.Z := Castle.Nav.Surface_Z (Pail.X, Pail.Y);
                  S.Water (K) := Beside_Water (Pail);
               end;
            end loop;
         end if;
         Score := Score + (case Agr.Coverage (S) is
                             when Agr.Rainfed => 5.0, when Agr.Part => 2.5, when Agr.All_Bays => 0.0);
         if Score < Cost and then Workable (S) and then Accessible (S, From) then
            Best := S;
            Cost := Score;
         end if;
      end Consider;
   begin
      if Agr.Marked (Original) then
         --  Extend in whole four-metre lengths, leaving the previous
         --  footprint inside the new one. A road can stop either end.
         for More in reverse 1 .. Limit - Original.Bays loop
            for Before in 0 .. More loop
               Consider (Original.Centre + Agr.Along (Original.Way)
                           * (0.5 * Agr.Bay_M * Float (More - 2 * Before)), Original.Way, Original.Bays + More);
            end loop;
            exit when Agr.Marked (Best);
         end loop;
         return Best;
      end if;
      if Farm.Fields.Groups > 1 then
         --  Look along an existing headland before widening the search.
         --  Leave one metre for the balk between adjacent strips.
         for Other of Farm.Fields.Strips (1 .. Agr.Limit (Farm.Fields)) loop
            if Agr.Marked (Other) then
               for Side in -1 .. 1 loop
                  if Side /= 0 then
                     declare
                        P : constant Vec3 := Other.Centre + Agr.Across (Other.Way) * ((Agr.Width_M + 1.0) * Float (Side));
                     begin
                        if Flat_Dist (P, Origin) <= 47.0 then
                           for Bays in reverse Agr.Bay_Count'First .. Limit loop
                              Consider (P, Other.Way, Bays);
                           end loop;
                        end if;
                     end;
                  end if;
               end loop;
            end if;
         end loop;
      end if;
      for Radius in 3 .. (if Farm.Fields.Groups > 1 then 10 else 7) loop
         for Turn in Way_Index loop
            declare
               W : constant Way_Index := (Farm.Way + Turn) mod 8;
               Foot : constant Vec3 := Origin + Agr.Along (W) * (4.0 * Float (Radius));
            begin
               --  Try intermediate offsets close to home before taking
               --  a strip on the far side of a neighbouring settlement.
               for J in -2 .. 2 loop
                  declare
                     Offset : constant Float := (if Radius <= 5 then 4.0 else 8.0);
                     P : constant Vec3 := Foot + Agr.Across (W) * (Offset * Float (J));
                  begin
                     for Bays in reverse Agr.Bay_Count'First .. Limit loop
                        Consider (P, W, Bays);
                        Consider (P, (W + 2) mod 8, Bays);
                     end loop;
                  end;
               end loop;
            end;
         end loop;
      end loop;
      return Best;
   end Find;

   --  The member carries the claim. A job or need that releases the
   --  member also frees the strip. Count an unfinished handful as still
   --  in the pouch until the last pace across its section.
   Field_Fail : constant := 31_023;
   Dig_S : constant Float := 1.65;

   package Dressing is
      function Offer (I : Positive) return Boolean;
      procedure Step (I : Positive);
      function Valid (M : Member; S : Agr.Strip) return Boolean;
   end Dressing;

   package body Dressing is separate;

   procedure Withdraw (Z : Positive; N : Natural := 0) is
   begin
      for I in 1 .. N_Members loop
         if Band (I).Farm_Z = Z and then (N = 0 or else Band (I).Land = N) then
            Interrupt (Band (I), I);
         end if;
      end loop;
   end Withdraw;

   function Valid (I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      if M.Farm_Z = 0 then
         return M.State not in Field_Trip;
      end if;
      if M.Farm_Z > N_Zones or else Zones (M.Farm_Z).Purpose /= Farmstead then
         return False;
      end if;
      declare
         S : Agr.Strip renames Zones (M.Farm_Z).Fields.Strips (M.Land);
      begin
         if M.Muck_From > 0 and then not Dressing.Valid (M, S) then
            return False;
         end if;
         if not Agr.Marked (S)
           or else (S.Bed.Sown >= S.Bays and then not Agr.Ripe (S, Farm_Day))
           or else (M.Carried = 0 and then M.Pass /= 0)
           or else (M.Carried > 0 and then (S.Bed.Turned < Agr.Area (S) or else M.Carried > S.Bays - S.Bed.Sown
                    or else (S.Bed.Crop = Agr.Roots and then M.Carry /= Vegetable_Seed)
                    or else (S.Bed.Crop = Agr.Corn and then M.Carry /= Seed_Grain)))
           or else (M.State = Turning_Soil and then S.Bed.Turned = Agr.Area (S))
           or else (M.State = Mowing and then Field_Work (M.Farm_Z, M.Land) /= Agr.Closing_Cut)
           or else (M.State = Lifting_Hay and then Field_Work (M.Farm_Z, M.Land) /= Agr.Gather_Hay)
           or else (M.State = Pulling_Roots and then Field_Work (M.Farm_Z, M.Land) /= Agr.Lift_Roots)
           or else (M.State = Cutting_Grain and then Field_Work (M.Farm_Z, M.Land) /= Agr.Reap_Grain)
         then
            return False;
         end if;
      end;
      return not M.Is_Dead and then M.Job = Gatherer
        and then (for all J in 1 .. I - 1 => Band (J).Farm_Z /= M.Farm_Z or else Band (J).Land /= M.Land)
        and then (M.Carried = 0 or else M.Carry in Sowing_Seed)
        and then (if M.State in Turning_Soil | Mowing | Lifting_Hay | Pulling_Roots | Cutting_Grain then M.Carried = 0
                  elsif M.State = Casting_Seed then M.Carry in Sowing_Seed and then M.Carried > 0
                  elsif M.State in To_Take | Taking then M.Cell in 1 .. N_Cells
                    and then Cells (M.Cell).Zone = M.Farm_Z and then Cells (M.Cell).Kind in Sowing_Seed
                  else M.State in Idle | To_Kit | Exchanging | Servicing | To_Field);
   end Valid;

   function Needed_Seed (Job : Agr.Plan) return Item_Kind is
     (case Job is
         when Agr.Quick_Vegetables => Vegetable_Seed,
         when Agr.Spring_Grain | Agr.Autumn_Grain => Seed_Grain,
         when others => Nothing);

   function Can_Work (M : Member; S : Agr.Strip; Job : Agr.Plan) return Boolean is
     (case Job is
         when Agr.Closing_Cut | Agr.Reap_Grain => Can_Reap (M),
         when Agr.Gather_Hay | Agr.Lift_Roots => True,
         when others => Needed_Seed (Job) /= Nothing and then S.Bed.Sown < S.Bays
           and then (S.Bed.Turned = Agr.Area (S) or else Can_Dig (M)));

   function Walk_Out (M : in out Member; S : Agr.Strip; Job : Agr.Plan) return Boolean is
      P : Vec3 := (if Job in Agr.Lift_Roots | Agr.Reap_Grain then Agr.Reap_Point (S, S.Bed.Reaped)
                   elsif Job = Agr.Closing_Cut then Agr.Row_Centre (S, S.Cut.Mown)
                   elsif Job = Agr.Gather_Hay then S.Centre
                   elsif M.Carry in Sowing_Seed then Agr.Cast_Point (S, M.Pass)
                   else Agr.Row_Centre (S, S.Bed.Turned));
   begin
      P.Z := Castle.Nav.Surface_Z (P.X, P.Y);
      if abs (P.Z - S.Centre.Z) <= 1.5 and then Route_To (M, P, Refuse => True) then
         M.Spot := P;
         M.State := To_Field;
         M.Work := 0.0;
         return True;
      end if;
      return False;
   end Walk_Out;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : Natural := M.Farm_Z;
      N : Agr.Number := M.Land;
      D : Float := Float'Last;
   begin
      if not Field_Work_On or else M.Job /= Gatherer or else Failed (M, Field_Fail) then
         M.Farm_Z := 0;
         return False;
      end if;
      if Z = 0 then
         for J in 1 .. N_Zones loop
            if Seeds.Farm (J) then
               for K in 1 .. Agr.Limit (Zones (J).Fields) loop
                  declare
                     S : Agr.Strip renames Zones (J).Fields.Strips (K);
                  begin
                     if Agr.Marked (S) and then (S.Bed.Sown < S.Bays or else Agr.Ripe (S, Farm_Day))
                       and then Flat_Dist (M.Pos, S.Centre) < D
                       and then (for all H of Band (1 .. N_Members) => H.Farm_Z /= J or else H.Land /= K)
                       and then Can_Work (M, S, Field_Work (J, K))
                     then
                        Z := J;
                        N := K;
                        D := Flat_Dist (M.Pos, S.Centre);
                     end if;
                  end;
               end loop;
            end if;
         end loop;
         if Z = 0 then
            --  Finish ordinary work, especially gathering the hay,
            --  before a spare hand goes back out with the shovel.
            return Dressing.Offer (I);
         end if;
         M.Pass := 0;
      end if;
      declare
         S : Agr.Strip renames Zones (Z).Fields.Strips (N);
         Job : constant Agr.Plan := Field_Work (Z, N);
         K : constant Item_Kind := Needed_Seed (Job);
         Dig : constant Boolean := K /= Nothing and then S.Bed.Turned < Agr.Area (S);
      begin
         if not Seeds.Farm (Z) or else not Can_Work (M, S, Job) or else Claimed (S)
           or else (M.Carried > 0 and then (Dig or else M.Carry /= K))
         then
            M.Farm_Z := 0;
            return False;
         end if;
         M.Farm_Z := Z;
         M.Land := N;
         M.Use_For := For_Store;
         if Task_Tools then
            M.Duty := (if Dig and then Site_Tools then Level_Ground
                       elsif Job in Agr.Closing_Cut | Agr.Reap_Grain and then Sickles then Cut_Straw
                       else Hands_Free);
            if Needs_Kit (M) then
               Seek_Kit (I, In_Person => True);
               if M.State /= To_Kit then
                  M.Farm_Z := 0;
               end if;
               return True;
            end if;
         end if;
         if not Dig and then K /= Nothing and then M.Carried = 0 then
            for J in 1 .. N_Cells loop
               declare
                  C : Cell renames Cells (J);
               begin
                  if C.Zone = Z and then C.Kind = K and then C.Count > C.Outgoing
                    and then Seeds.Kept (C) and then not Failed (M, Cell_Base + J)
                    and then Go_Take (I, K, S.Bays - S.Bed.Sown, For_Store, Source => J)
                  then
                     --  Go_Take releases previous reservations before
                     --  attaching its own. Keep this one with the pouch.
                     M.Farm_Z := Z;
                     M.Land := N;
                     return True;
                  end if;
               end;
            end loop;
         elsif Walk_Out (M, S, Job) then
            return True;
         end if;
      end;
      M.Farm_Z := 0;
      Remember_Failure (M, Field_Fail);
      return False;
   end Offer;

   --  The same transform serves straight and diagonal beds. Cut only
   --  the grass under this stroke. Never flatten a step or award dirt.
   function Work_Patch (S : in out Agr.Strip; Mow : Boolean) return Boolean is
      Patch : constant Natural := (if Mow then S.Cut.Mown else S.Bed.Turned);
      P : constant Vec3 := Agr.Row_Centre (S, Patch);
      Standing : Boolean := False;
      --  Check the entire stroke before changing any of it. A cart can
      --  have moved over the last column since the hand set out.
      type Column is record
         X, Y, R : Integer;
      end record;
      Ground : array (1 .. 7 * 7) of Column;
      Last : Natural := 0;
   begin
      for X in B (P.X - 0.75) .. B (P.X + 0.75) loop
         for Y in B (P.Y - 0.75) .. B (P.Y + 0.75) loop
            declare
               Q : constant Vec3 := (Center_M (X), Center_M (Y), P.Z);
            begin
               if Agr.Patch_At (S, Q) = Patch then
                  declare
                     R : constant Integer := Soil (X, Y);
                  begin
                     if R < 0 or else By_Canvas (Q) or else Cart_On_Block (X, Y) or else House_On_Block (X, Y) > 0 then
                        return False;
                     end if;
                     Last := Last + 1;
                     Ground (Last) := (X, Y, R);
                  end;
               end if;
            end;
         end loop;
      end loop;
      if Last = 0 then
         return False;
      end if;
      for C of Ground (1 .. Last) loop
         if Mow then
            if Mat (C.X, C.Y, C.R + 1) = Tall_Grass then
               Standing := True;
               Cut_Plants (C.X, C.Y, C.R);
            end if;
         else
            Cut_Plants (C.X, C.Y, C.R);
            if Mat (C.X, C.Y, C.R) = Grass then
               Write_Src (C.X, C.Y, C.R, (Mat => Dirt, State => 0));
            end if;
         end if;
      end loop;
      if Mow then
         if S.Cut.Summer = 0 then
            S.Cut.Summer := Agr.Summer_No (Farm_Day);
         end if;
         S.Cut.Mown := S.Cut.Mown + 1;
         S.Cut.Green := S.Cut.Green + Boolean'Pos (Standing);
         if S.Cut.Mown = Agr.Area (S) then
            if S.Cut.Green = 0 then
               S.Cut.Cleared := True;
            else
               S.Cut.Dry_At := Tick_N / Tick_Hz + Agr.Drying_S;
            end if;
         end if;
      else
         S.Last_Harvest := 0;
         S.Bed.Turned := S.Bed.Turned + 1;
      end if;
      return True;
   end Work_Patch;

   --  Sample the last four growing days, even if the hand is late.
   --  Forecasts use the saved world seed, independent of a camera's
   --  weather override. A nearby source protects the crop in a dry spell.
   function Short_Crop (S : Agr.Strip; Bay : Positive) return Boolean is
      Ripe : constant Natural := Agr.Ripe_Day (S.Bed.Crop, S.Bed.When_Sown (Bay));
      Rain_Hours : Natural := 0;
   begin
      if S.Water (Bay) then
         return False;
      end if;
      for H in 1 .. 96 loop
         if Castle.Climate.Weather_At (Band_Seed, Long_Float (Ripe) * 24.0 - Long_Float (H)).Rain >= 0.2 then
            Rain_Hours := Rain_Hours + 1;
            if Rain_Hours >= 6 then
               return False;
            end if;
         end if;
      end loop;
      return True;
   end Short_Crop;

   procedure Reap (M : in out Member; S : in out Agr.Strip) is
      Crop : Agr.Yield;
   begin
      S.Bed.Reaped := S.Bed.Reaped + 1;
      if S.Bed.Reaped mod Agr.Area_Per_Bay /= 0 then
         return;
      end if;
      declare
         Bay : constant Positive := S.Bed.Reaped / Agr.Area_Per_Bay;
      begin
         Crop := Agr.Per_Bay (S.Bed.Crop, Short_Crop (S, Bay), S.Dressed (Bay));
         S.Dressed (Bay) := False;
      end;
      M.Produce := (Farm => M.Farm_Z, Pips => Crop.Seed, Sheaves => Crop.Sheaves);
      M.Carry := (if S.Bed.Crop = Agr.Roots then Vegetables else Grain);
      pragma Assert (Crop.Food in 1 .. Carry_Limit (M.Carry));
      M.Carried := Crop.Food;
      M.Farm_Z := 0;
      if S.Bed.Reaped = S.Bed.Sown * Agr.Area_Per_Bay then
         S.Last_Harvest := Farm_Day;
         S.Bed := (others => <>);
      end if;
   end Reap;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      S : Agr.Strip renames Zones (M.Farm_Z).Fields.Strips (M.Land);
      Ok : Boolean;
      Dig : constant Boolean := M.State = Turning_Soil;
      Mow : constant Boolean := M.State = Mowing;
      Lift : constant Boolean := M.State = Lifting_Hay;
      Grain_Cut : constant Boolean := M.State = Cutting_Grain;
      Pull : constant Boolean := M.State = Pulling_Roots;
      Goal : constant Vec3 := M.Spot;

      procedure Stop is
      begin
         Interrupt (M, I);
         Remember_Failure (M, Field_Fail);
      end Stop;
   begin
      if M.Muck_From > 0 then
         Dressing.Step (I);
         return;
      end if;
      if not Field_Work_On then
         Interrupt (M, I);
         return;
      end if;
      if M.State = To_Field then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Stop;
         elsif Walk (M, Goal, 0.42) then
            case Field_Work (M.Farm_Z, M.Land) is
               when Agr.Reap_Grain | Agr.Lift_Roots =>
                  if M.Carried > 0 then
                     Stop;
                     return;
                  end if;
                  M.State := (if S.Bed.Crop = Agr.Roots then Pulling_Roots else Cutting_Grain);
               when Agr.Closing_Cut => M.State := Mowing;
               when Agr.Gather_Hay => M.State := Lifting_Hay;
               when Agr.Quick_Vegetables | Agr.Spring_Grain | Agr.Autumn_Grain =>
                  M.State := (if M.Carried = 0 then Turning_Soil else Casting_Seed);
               when others =>
                  Stop;
                  return;
            end case;
            M.Work := 0.0;
         end if;
         return;
      end if;
      M.Work := M.Work + Tick_S * Work_Rate
        (M, (if Dig then Site_Work elsif Mow or else Grain_Cut then Reaping else Picking));
      if M.Work < (if Dig then Dig_S elsif Mow or else Grain_Cut then Mow_S
                   elsif Pull then Pull_S elsif Lift then Take_S else Cast_S) then
         return;
      end if;
      if Claimed (S) then
         Stop;
         return;
      end if;
      if Pull or else Grain_Cut then
         if not Agr.Ripe (S, Farm_Day) or else (Grain_Cut and then Sickles and then not M.Gear (EQ.Sickle)) then
            Stop;
            return;
         end if;
         if Grain_Cut and then Sickles then
            Used_Tool (M, EQ.Sickle);
         end if;
         Reap (M, S);
      elsif Dig or else Mow then
         if (Dig and then Site_Tools and then not M.Gear (EQ.Shovel))
           or else (Mow and then Sickles and then not M.Gear (EQ.Sickle))
           or else not Work_Patch (S, Mow)
         then
            Stop;
            return;
         end if;
         if Dig and then Site_Tools then
            Used_Tool (M, EQ.Shovel);
         elsif Mow and then Sickles then
            Used_Tool (M, EQ.Sickle);
         end if;
         if Mow and then S.Cut.Mown = Agr.Area (S) then
            M.Farm_Z := 0;
         end if;
      elsif Lift then
         if Field_Work (M.Farm_Z, M.Land) /= Agr.Gather_Hay then
            Stop;
            return;
         end if;
         M.Carry := Hay;
         M.Carried := Agr.Hay_Count (S);
         S.Cut.Cleared := True;
         M.Farm_Z := 0;
      elsif M.Pass + 1 = Agr.Metres_Across then
         S.Bed.Sown := S.Bed.Sown + 1;
         S.Bed.Crop := (if M.Carry = Vegetable_Seed then Agr.Roots else Agr.Corn);
         S.Bed.When_Sown (S.Bed.Sown) := Farm_Day;
         M.Carried := M.Carried - 1;
         M.Pass := 0;
         if M.Carried = 0 then
            M.Carry := Nothing;
         end if;
      else
         M.Pass := M.Pass + 1;
      end if;
      if M.State = Casting_Seed and then S.Bed.Sown = S.Bays then
         M.Farm_Z := 0;
      end if;
      M.State := Idle;
      M.Wait := 0.0;
      M.Work := 0.0;
   end Step;

   --  Once in spring, let grass return to last year's harvested ground.
   --  Only a worked strip qualifies. Count what remains at the cut,
   --  so a grazed patch cannot grow a second crop in the same summer.
   procedure Rest_Field (S : in out Agr.Strip) is
      Radius : constant Float := Agr.Reach_M (S) + 0.25;
      P : Vec3;
      R : Integer;
   begin
      for X in B (S.Centre.X - Radius) .. B (S.Centre.X + Radius) loop
         for Y in B (S.Centre.Y - Radius) .. B (S.Centre.Y + Radius) loop
            P := (Center_M (X), Center_M (Y), S.Centre.Z);
            if Agr.Inside (S, P) and then On_Map (X, Y) and then not By_Canvas (P)
              and then not Cart_On_Block (X, Y) and then House_On_Block (X, Y) = 0
            then
               R := Soil (X, Y);
               if R >= 0 and then Mat (X, Y, R) = Dirt and then Mat (X, Y, R + 1) = Air then
                  Write_Src (X, Y, R, (Mat => Grass, State => 0));
                  if Castle.Hash.Hash_3 (Band_Seed, 6_017, X, Y) mod 9 = 0 then
                     Write_Src (X, Y, R + 1, (Mat => Tall_Grass, State => 0));
                  end if;
               end if;
            end if;
         end loop;
      end loop;
      S.Last_Harvest := 0;
   end Rest_Field;

   function Can_Lengthen (Z : Positive; N : Agr.Number) return Boolean is
      S : Agr.Strip renames Zones (Z).Fields.Strips (N);
   begin
      return Agr.Marked (S) and then S.Bays < Agr.Bay_Count'Last
        and then (for all K in 1 .. S.Bays => not S.Dressed (K))
        and then S.Bed.Turned = 0 and then S.Bed.Sown = 0 and then S.Cut.Summer = 0 and then S.Last_Harvest = 0
        and then (for all M of Band (1 .. N_Members) => M.Farm_Z /= Z or else M.Land /= N);
   end Can_Lengthen;

   procedure Survey is
      Second : constant Natural := Tick_N / Tick_Hz;
   begin
      for Z in 1 .. N_Zones loop
         if Seeds.Farm (Z) then
            declare
               H : Agr.Holding renames Zones (Z).Fields;
            begin
               for N in 1 .. Agr.Limit (H) loop
                  --  A subsequent fallow has its own cut. Do not clear
                  --  last year's record until all the grass is in.
                  if H.Strips (N).Cut.Cleared and then H.Strips (N).Cut.Summer < Agr.Summer_No (Farm_Day) then
                     H.Strips (N).Cut := (others => <>);
                  end if;
                  if Agr.Marked (H.Strips (N)) and then Claimed (H.Strips (N)) then
                     Withdraw (Z, N);
                     H.Strips (N) := (others => <>);
                     H.Retry := 0;
                  elsif H.Strips (N).Last_Harvest > 0 and then H.Strips (N).Cut.Summer = 0
                    and then Agr.Phase (H, N, Farm_Day) = Agr.Fallow
                    and then Farm_Day mod Castle.Climate.Days_Per_Year in 5 .. 2 * Castle.Climate.Days_Per_Season - 5
                    and then Agr.Summer_No (H.Strips (N).Last_Harvest) < Agr.Summer_No (Farm_Day)
                  then
                     Rest_Field (H.Strips (N));
                  end if;
               end loop;
               --  Spread work between farms. Start from a real seed cell,
               --  so a cut-off farm never lays out fields from the square.
               if Second mod 10 = Z mod 10 and then Second >= H.Retry
                 and then (for some N in 1 .. Agr.Limit (H) =>
                    not Agr.Marked (H.Strips (N)) or else (H.Longer and then Can_Lengthen (Z, N)))
               then
                  for C of Cells (1 .. N_Cells) loop
                     if C.Zone = Z and then Seeds.Kept (C) and then C.Count > C.Outgoing then
                        if (for all S of H.Strips => not Agr.Marked (S)) then
                           H := (Agr.Start (Farm_Day) with delta Groups => H.Groups, Longer => H.Longer);
                        end if;
                        --  Keep a place for every course before lengthening
                        --  idle ground. A failed extension leaves the pegs alone.
                        H.Retry := Second + 360;
                        for N in 1 .. Agr.Limit (H) loop
                           if not Agr.Marked (H.Strips (N)) then
                              H.Strips (N) := Find (Z, N, At_Hatch (C.Centre));
                              if Agr.Marked (H.Strips (N)) then
                                 H.Retry := 0;
                              end if;
                              exit;
                           end if;
                        end loop;
                        if H.Longer and then H.Retry > 0 then
                           for N in 1 .. Agr.Limit (H) loop
                              if Can_Lengthen (Z, N) then
                                 declare
                                    More : constant Agr.Strip := Find (Z, N, At_Hatch (C.Centre));
                                 begin
                                    if Agr.Marked (More) then
                                       H.Strips (N) := More;
                                       H.Retry := 0;
                                       exit;
                                    end if;
                                 end;
                              end if;
                           end loop;
                        end if;
                        exit;
                     end if;
                  end loop;
               end if;
            end;
         end if;
      end loop;
   end Survey;
end Tillage;
