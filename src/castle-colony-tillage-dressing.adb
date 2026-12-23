separate (Castle.Colony.Tillage)
package body Dressing is
   --  One hand owns one strip and one heap until the last throw.
   --  The first undressed bay is stable for the whole trip. A heap
   --  belongs to its zone, even when the second yard becomes first.
   function Eligible (Z : Positive; N : Agr.Number) return Boolean is
      H : Agr.Holding renames Zones (Z).Fields;
      S : Agr.Strip renames H.Strips (N);
   begin
      return Agr.Marked (S) and then S.Cut.Cleared
        and then S.Cut.Summer = Agr.Summer_No (Farm_Day)
        and then Agr.Phase (H, N, Farm_Day) = Agr.Fallow
        and then S.Bed.Turned = 0 and then Agr.Next_Bay (S) > 0;
   end Eligible;

   function Available_Load (Z : Positive) return Boolean is
     (Zones (Z).Dung.Ripe > 0 or else Zones (Z).Dung.Dropped > 0);

   --  A save can straddle a change of season. Check the physical
   --  claim here and let the next work tick recheck the calendar.
   function Valid (M : Member; S : Agr.Strip) return Boolean is
     (M.State in To_Field | Turning_Soil and then M.Carried = 0 and then M.Pass = 0
      and then S.Bed.Turned = 0 and then S.Cut.Cleared and then Agr.Next_Bay (S) > 0
      and then Stable_In_Service (M.Muck_From)
      and then (M.Muck_Full or else Available_Load (M.Muck_From)));

   function Landing (S : Agr.Strip) return Vec3 is
      P : constant Vec3 := Agr.Point
        (S, (Float (Agr.Next_Bay (S)) - 0.5) * Agr.Bay_M - Agr.Length_M (S) * 0.5, 0.0);
   begin
      return On_Ground (P.X, P.Y);
   end Landing;

   function Working_Face (V : Compost_View) return Vec3 is
      P : constant Vec3 := V.Centre - V.Along * 1.08;
   begin
      return On_Ground (P.X, P.Y);
   end Working_Face;

   function Reaches (R : Castle.Nav.Route; From, Goal, Work : Vec3) return Boolean is
      Last : constant Vec3 := (if R.N > 1 then R.Pts (R.N).P else From);
   begin
      return R.Result = Castle.Nav.Found and then (R.N > 1 or else Flat_Dist (From, Goal) <= 0.3)
        and then Flat_Dist (Last, Work) <= 0.42 and then abs (Last.Z - Work.Z) < 0.38;
   end Reaches;

   function Reach (M : in out Member; P : Vec3) return Boolean is
     (P.Z > 0.0 and then Route_To (M, P, Refuse => True) and then Reaches (M.Route, M.Pos, M.Goal, P));

   --  Route_To can move a goal off a cart. Check the same end point
   --  before ranking a strip, while another farm is still an option.
   function Can_Deliver (From, P : Vec3) return Boolean is
      Goal : constant Vec3 := (if Any_Cart_Set then Off_Cart (P) else P);
   begin
      return P.Z > 0.0 and then Reaches
        (Castle.Nav.Plan (From, Goal, Within => Own_Region, Refuse => True), From, Goal, P);
   end Can_Deliver;

   --  Do not let failure to carry an optional load suspend a harvest.
   Heap_Fail : constant := 31_027;
   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Best : Float := Float'Last;
      Farm, Yard : Natural := 0;
      N : Agr.Number := 1;
      Pick : Vec3 := (0.0, 0.0, 0.0);
      Tried : Boolean := False;

      procedure Consider (Z, J : Positive; K : Agr.Number; V : Compost_View) is
         S : Agr.Strip renames Zones (J).Fields.Strips (K);
         Target : constant Vec3 := Landing (S);
         P : Vec3;
         Cost : Float;
      begin
         if abs (Target.Z - S.Centre.Z) > 1.5 or else Claimed (S) then
            return;
         end if;
         Tried := True;
         --  Give a loose clod a blade's reach. A cart or a wall can
         --  hide one side. Try the other bearings before the load's
         --  own tread, checking the way out before committing the hand.
         for Side in 0 .. (if V.Dropped then 8 else 0) loop
            if V.Dropped then
               P := V.Loose;
               if Side < 8 then
                  P := P + Agr.Along (Side) * 0.65;
               end if;
               P := On_Ground (P.X, P.Y);
            else
               P := Working_Face (V);
            end if;
            Cost := Flat_Dist (M.Pos, P) + Flat_Dist (P, Target);
            if Cost < Best and then (not V.Dropped or else abs (P.Z - V.Loose.Z) < 0.15)
              and then Can_Deliver (P, Target)
              and then Reach (M, P)
            then
               Farm := J;
               Yard := Z;
               N := K;
               Best := Cost;
               Pick := P;
               return;
            end if;
         end loop;
      end Consider;
   begin
      if M.Carried /= 0 or else Farm_Day mod Castle.Climate.Days_Per_Year not in
          2 * Castle.Climate.Days_Per_Season - 4 .. 2 * Castle.Climate.Days_Per_Season - 1
        or else not Can_Dig (M) or else Failed (M, Heap_Fail)
      then
         return False;
      end if;
      for Other in Boolean loop
         declare
            Z : constant Natural := Feed_Zone (Other);
         begin
            if Stable_In_Service (Z) and then Available_Load (Z)
              and then (for all H of Band (1 .. N_Members) => H.Muck_From /= Z)
            then
               declare
                  V : constant Compost_View := Compost_At (Z);
               begin
                  for J in 1 .. N_Zones loop
                     if Seeds.Farm (J) then
                        for K in 1 .. Agr.Limit (Zones (J).Fields) loop
                           if Eligible (J, K) and then
                             (for all H of Band (1 .. N_Members) => H.Farm_Z /= J or else H.Land /= K)
                           then
                              Consider (Z, J, K, V);
                           end if;
                        end loop;
                     end if;
                  end loop;
               end;
            end if;
         end;
      end loop;
      if Farm = 0 then
         if Tried then
            Remember_Failure (M, Heap_Fail);
         end if;
         return False;
      end if;
      if Task_Tools then
         M.Duty := (if Site_Tools then Level_Ground else Hands_Free);
         if Needs_Kit (M) then
            Seek_Kit (I, In_Person => True);
            return True;
         end if;
      end if;
      --  Considering another candidate may have replaced the route.
      if not Reach (M, Pick) then
         Remember_Failure (M, Heap_Fail);
         return False;
      end if;
      M.Farm_Z := Farm;
      M.Land := N;
      M.Muck_From := Yard;
      M.Pass := 0;
      M.Use_For := For_Store;
      M.Spot := Pick;
      M.State := To_Field;
      M.Work := 0.0;
      return True;
   end Offer;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      S : Agr.Strip renames Zones (M.Farm_Z).Fields.Strips (M.Land);
      D : Muck_Store renames Zones (M.Muck_From).Dung;
      Goal : constant Vec3 := M.Spot;
      Ok : Boolean;

      procedure Stop is
      begin
         Interrupt (M, I);
         Remember_Failure (M, Heap_Fail, Seconds => 120);
      end Stop;
   begin
      if not Field_Work_On or else M.Job /= Gatherer or else not Seeds.Farm (M.Farm_Z)
        or else not Valid (M, S) or else not Eligible (M.Farm_Z, M.Land)
        or else (Site_Tools and then not M.Gear (EQ.Shovel))
      then
         Stop;
         return;
      end if;
      if M.State = To_Field then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Stop;
         elsif Walk (M, Goal, 0.32) then
            if Flat_Dist (M.Pos, M.Spot) > 0.48 or else abs (M.Pos.Z - M.Spot.Z) > 0.38 then
               Stop;
               return;
            end if;
            M.State := Turning_Soil;
            M.Work := 0.0;
            --  Turn to the face of the heap or across the stubble.
            if M.Muck_Full then
               M.Spot := Landing (S) + Agr.Across (S.Way) * 0.65;
            else
               M.Spot := (if D.Dropped > 0 then D.Loose else Compost_At (M.Muck_From).Centre);
            end if;
         end if;
         return;
      end if;
      M.Work := M.Work + Tick_S * Work_Rate (M, Site_Work);
      if M.Work < Dress_S then
         return;
      end if;
      if Claimed (S) then
         Stop;
         return;
      end if;
      if M.Muck_Full then
         if Flat_Dist (M.Pos, Landing (S)) > 0.55 then
            Stop;
            return;
         end if;
         S.Dressed (Agr.Next_Bay (S)) := True;
         if Site_Tools then
            Used_Tool (M, EQ.Shovel);
         end if;
         M.Muck_Full := False;
         M.Muck_From := 0;
         M.Farm_Z := 0;
         M.State := Idle;
         M.Wait := 0.0;
      else
         --  Recheck both ends before taking anything. An interruption
         --  on the way out leaves the lifted load at the worker's feet.
         if (if D.Dropped > 0 then Flat_Dist (M.Pos, D.Loose) > 1.15 or else abs (M.Pos.Z - D.Loose.Z) > 0.38
             else Flat_Dist (M.Pos, Working_Face (Compost_At (M.Muck_From))) > 0.55)
           or else not Reach (M, Landing (S))
         then
            Stop;
            return;
         end if;
         if D.Dropped > 0 then
            D.Dropped := 0;
            D.Loose := (0.0, 0.0, 0.0);
         else
            D.Ripe := D.Ripe - 1;
         end if;
         M.Muck_Full := True;
         M.Spot := Landing (S);
         M.State := To_Field;
      end if;
      Zones_Ver := Zones_Ver + 1;
      M.Work := 0.0;
   end Step;
end Dressing;
