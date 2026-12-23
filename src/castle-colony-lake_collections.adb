--  The last hook occupied is the first one emptied. A worker in
--  To_Source or Gathering already claims that rack. No second owner,
--  pending count or new saved member state is needed.
separate (Castle.Colony)
package body Lake_Collections is
   package FH renames Castle.Fisher_Huts;

   --  One possible parcel per death. A second interrupted delivery
   --  starts a new parcel only after picking up the first one.
   procedure Drop (M : Member) is
   begin
      pragma Assert (M.Carried in 1 .. Carry_Limit (Fish) and then Drops_N < Max_Members);
      Drops_N := Drops_N + 1;
      Dropped_Fish (Drops_N) := (M.Pos, M.Carried);
   end Drop;

   function Loose return Natural is
      N : Natural := 0;
   begin
      for K in 1 .. Drops_N loop
         N := N + Dropped_Fish (K).Count;
      end loop;
      return N;
   end Loose;

   function Block_At (C : Vec3) return Block_Pos is
     (Integer_16 (C.X * 4.0), Integer_16 (C.Y * 4.0), Integer_16 (C.Z * 4.0));

   function Source (H : Positive) return Block_Pos is
     (Block_At (Zones (Houses (H).Zone).Shore.Centre));

   function On_Ground (M : Member) return Natural is
   begin
      for K in 1 .. Drops_N loop
         if M.Spot = Dropped_Fish (K).Place and then M.Tgt = Block_At (M.Spot) then
            return K;
         end if;
      end loop;
      return 0;
   end On_Ground;

   function Collecting (M : Member) return Boolean is
     (M.State in To_Source | Gathering and then M.Fetch = Fish);

   function Collector (At_Block : Block_Pos; Except : Natural := 0) return Natural is
   begin
      for I in 1 .. N_Members loop
         if I /= Except and then Collecting (Band (I)) and then Band (I).Tgt = At_Block then
            return I;
         end if;
      end loop;
      return 0;
   end Collector;

   function Claimant (H : Positive) return Natural is
     (Collector (Source (H)));

   function Available (H : Positive) return Boolean is
     (Houses (H).Hooked > 0 and then Hut_Zone (Houses (H).Zone)
      and then (for all R of Poles => R.Lake /= Houses (H).Zone));

   function Find (M : Member) return Natural is
   begin
      for H in 1 .. N_Houses loop
         if Available (H) and then M.Tgt = Source (H) then
            return H;
         end if;
      end loop;
      return 0;
   end Find;

   function Load (H : Positive) return Natural is
     (Natural'Min (Carry_Limit (Fish), Houses (H).Hooked));

   function Posted (I, H : Positive) return Boolean is
     (Band (I).Job = Hunter and then Houses (H).Fisher = I and then Lake_Posts.Ready (H));

   function Stance (H : Positive; Grip : Boolean := False) return Vec3 is
      P : constant FH.Plan := Fisheries.Layout (H);
      K : constant Positive := Houses (H).Hooked;
      Middle : constant Vec3 := P.U * (FH.Hook_Pitch_M * 0.5 * Float (Load (H) - 1));
   begin
      return (if Grip then FH.Hook (P, K) else FH.At_Rail (P, K)) - Middle;
   end Stance;

   function Valid (I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      if not Collecting (M) then
         return True;
      elsif not Can_Work (I) or else AG.Held_By (Poles, I) /= 0
        or else M.Carried /= 0 or else M.Use_For /= For_Store or else M.Parcel.In_Hand
        or else M.Carried_Stew > 0 or else Collector (M.Tgt, Except => I) /= 0
      then
         return False;
      elsif On_Ground (M) > 0 then
         return M.Job = Porter and then (M.State = To_Source or else (M.Work in 0.0 .. Take_S
                  and then Flat_Dist (M.Pos, M.Spot) <= 0.55 and then abs (M.Pos.Z - M.Spot.Z) <= 0.5));
      end if;
      declare
         H : constant Natural := Find (M);
      begin
         return H > 0 and then (M.Job = Porter or else Posted (I, H))
           and then M.Spot = Stance (H, Grip => M.State = Gathering)
           and then (M.State = To_Source or else (M.Work in 0.0 .. Take_S
                     and then Flat_Dist (M.Pos, Stance (H)) <= 0.08 and then M.Pos.Z = Stance (H).Z));
      end;
   end Valid;

   function Free (M : Member; H : Positive) return Boolean is
     (not Failed (M, Source_Id (Source (H))) and then Claimant (H) = 0);

   function From_Hooks (I, H : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      if not Room_To_Set_Out (Fish) then
         return False;
      elsif not Anglers.Approach (M, Stance (H), Rise => 0.0) then
         Remember_Failure (M, Source_Id (Source (H)), Seconds => 30);
         return False;
      end if;
      Release (M, I);
      M.Use_For := For_Store;
      M.Fetch := Fish;
      M.Tgt := Source (H);
      M.State := To_Source;
      M.Work := 0.0;
      return True;
   end From_Hooks;

   --  Ice at this float opens the errand. A thaw does not cancel a
   --  walk already under way. Only porters collect from other huts,
   --  paused racks or the ground.
   function From_Post (I, H : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      return Available (H) and then Posted (I, H) and then Can_Work (I)
        and then M.Carried = 0 and then M.Carried_Stew = 0 and then not M.Parcel.In_Hand
        and then M.Use_For = For_Store and then M.Produce.Farm = 0 and then not M.Fends
        and then AG.Held_By (Poles, I) = 0
        and then not (Needs_On and then (Bedtime (M) or else M.Fed < Hungry_At))
        and then Fishing.Frozen (Zones (Houses (H).Zone).Shore.Stand.Target)
        and then Free (M, H) and then From_Hooks (I, H);
   end From_Post;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Best : Natural := 0;
   begin
      for K in 1 .. Drops_N loop
         declare
            P : Vec3 renames Dropped_Fish (K).Place;
            B : constant Block_Pos := Block_At (P);
         begin
            if Collector (B) = 0 and then not Failed (M, Source_Id (B)) and then Room_To_Set_Out (Fish) then
               if Route_To (M, P, Near => 0.55, Refuse => True, Budget => 12_000) then
                  Release (M, I);
                  M.Use_For := For_Store;
                  M.Fetch := Fish;
                  M.Tgt := B;
                  M.State := To_Source;
                  M.Work := 0.0;
                  M.Spot := P;
                  return True;
               end if;
               Remember_Failure (M, Source_Id (B), Seconds => 30);
            end if;
         end;
      end loop;
      --  Finish an older catch before opening a second one. Pausing
      --  fishing still permits the removal of food already earned.
      for H in 1 .. N_Houses loop
         if Available (H) and then (Best = 0 or else Houses (H).Catch_Tick < Houses (Best).Catch_Tick)
           and then Free (M, H)
         then
            Best := H;
         end if;
      end loop;
      return Best /= 0 and then From_Hooks (I, Best);
   end Offer;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Ok : Boolean;
      Place : constant Vec3 := M.Spot;
      procedure Retry is
      begin
         Remember_Failure (M, Source_Id (M.Tgt), Seconds => 30);
         M.State := Idle;
         M.Wait := 0.3;
      end Retry;
   begin
      if M.State = To_Source then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Retry;
         elsif On_Ground (M) /= 0 then
            if Walk (M, Place, 0.45) then
               if Flat_Dist (M.Pos, M.Spot) <= 0.55 and then abs (M.Pos.Z - M.Spot.Z) <= 0.5 then
                  M.State := Gathering;
                  M.Work := 0.0;
               else
                  Retry;
               end if;
            end if;
         elsif Walk_On (M, 0.0) then
            declare
               H : constant Natural := Find (M);
            begin
               if H = 0 or else Flat_Dist (M.Pos, M.Spot) > 0.08 or else M.Pos.Z /= M.Spot.Z then
                  Retry;
               else
                  M.Spot := Stance (H, Grip => True);
                  M.Work := 0.0;
                  M.State := Gathering;
               end if;
            end;
         end if;
         return;
      end if;
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.Work < Take_S then
         return;
      end if;
      declare
         K : constant Natural := On_Ground (M);
         H : constant Natural := (if K = 0 then Find (M) else 0);
      begin
         if K > 0 then
            M.Carried := Dropped_Fish (K).Count;
            for J in K .. Drops_N - 1 loop
               Dropped_Fish (J) := Dropped_Fish (J + 1);
            end loop;
            Drops_N := Drops_N - 1;
         elsif H > 0 and then M.Spot = Stance (H, Grip => True) then
            M.Carried := Load (H);
            Houses (H).Hooked := Houses (H).Hooked - M.Carried;
            if Houses (H).Hooked = 0 then
               Houses (H).Catch_Tick := 0;
            end if;
         else
            Retry;
            return;
         end if;
         M.Carry := Fish;
         Zones_Ver := Zones_Ver + 1;
         M.Work := 0.0;
         M.State := Idle;
         if not Go_Store (I) then
            M.Wait := 1.0;
         end if;
      end;
   end Step;

   function Lifting (M : Member) return Natural is
      K : constant Natural := On_Ground (M);
      H : constant Natural := (if K = 0 then Find (M) else 0);
   begin
      return (if K > 0 then Dropped_Fish (K).Count elsif H = 0 then 0 else Load (H));
   end Lifting;
end Lake_Collections;
