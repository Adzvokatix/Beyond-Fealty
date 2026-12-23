separate (Castle.Colony)
package body Salvage is
   function By_Ladder (H : Positive) return Boolean is
     (Ladders_On and then Houses (H).Ladder /= 0 and then Roof_Next (Houses (H)));

   --  A change of slope changes the receiving station too. The hands
   --  face the ladder until it comes down, then the opening at the jamb.
   function Station (H : Positive) return Vec3 is
      F : CB.House renames Houses (H).F;
      P : constant Vec3 := H_Point (F, Float (Mid_Hi (F)) + 1.5, -1.5);
   begin
      if By_Ladder (H) then
         return Ladder_Foot (H) + Vec3'(0.0, 0.0, 1.20);
      end if;
      return (if Built_Drawn (F) then To_Drawn (F, P) else P) + Vec3'(0.0, 0.0, 1.0);
   end Station;

   --  Match Raze_Bout, including the different levels of yard
   --  coverings and the real face of a diagonal bay.
   function Mark (H : Positive) return Vec3 is
      Hs : House_Rec renames Houses (H);
   begin
      Blueprint_Of (H);
      if Hs.Placed not in 1 .. BP_N then
         --  No standing block on a newly cancelled foundation.
         --  Keep the lead's mark distinct from the receiver's.
         return Station (H) - Vec3'(0.0, 0.0, 1.0);
      end if;
      declare
         Bk : BP_Block renames BP (Hs.Placed);
         Z : Integer := Integer (Bk.Z);
         Top : Integer;
         Skip : Boolean;
      begin
         if Bk.S in CB.Fence | CB.Cover | CB.Smooth then
            Yard_Row (Hs, Bk, Z, Top, Skip);
            if Skip or else Z <= 0 then
               Z := Integer (Bk.Z);
            end if;
         end if;
         declare
            P : constant Vec3 := ((Float (Bk.X) + 0.5) * 0.25, (Float (Bk.Y) + 0.5) * 0.25, (Float (Z) + 0.5) * 0.25);
         begin
            --  The floor and yard are already in ground coordinates.
            return (if Bk.S in CB.Floor | CB.Beaten | CB.Fence | CB.Cover | CB.Smooth then P
                    else Frame_Point (Hs.F, P));
         end;
      end;
   end Mark;

   function Receiving (M : Member; H : Positive) return Boolean is
     (not M.Is_Dead and then M.Site = H and then M.Site_Patch = 0 and then M.State = Raising
      and then M.Carried = 0 and then M.Gear (EQ.Builders_Roll) and then M.Spot = Station (H)
      and then (not By_Ladder (H) or else (Flat_Dist (M.Pos, M.Spot) in 0.90 .. 1.45
                and then abs (M.Pos.Z - Ladder_Foot (H).Z) <= 0.50)));

   function Partner (I : Positive) return Natural is
      H : constant Natural := Band (I).Site;
   begin
      if Work_Crews and then H in 1 .. N_Houses and then Houses (H).Raze then
         for J in I + 1 .. N_Members loop
            if Receiving (Band (J), H) then
               return J;
            end if;
         end loop;
      end if;
      return 0;
   end Partner;

   function Work_Done (I : Positive) return Float is
      M : Member renames Band (I);
      Rate : constant Float := Work_Rate (M, House_Raising);
      J : constant Natural := Partner (I);
   begin
      --  A second pair of hands saves lowering and sorting time,
      --  without advancing the cursor twice. A lone worker can finish.
      return (if J = 0 then Rate else Rate + 0.5 * Work_Rate (Band (J), House_Raising));
   end Work_Done;

   function Stroke (I : Positive) return Worksite.Stroke is
      M : Member renames Band (I);
      H : constant Positive := M.Site;
      Hs : House_Rec renames Houses (H);
      Receiver : constant Boolean := Helping (I);
      Lead : constant Natural := (if Receiver then Builder_Of (H) else I);
      Job : Worksite.Stroke;
   begin
      if Hs.Placed <= Hs.Floor_N or else Lead = 0
        or else (not Receiver and then M.Spot = Station (H))
        or else (Receiver and then (not Receiving (M, H) or else Band (Lead).State /= Raising
                    or else Band (Lead).Carried > 0 or else not Band (Lead).Gear (EQ.Builders_Roll)
                    or else Changing_Rungs (Lead) or else Band (Lead).Lift_Tick /= 0))
      then
         return Worksite.At_Rest;
      end if;
      Blueprint_Of (H);
      if Hs.Placed > BP_N or else BP (Hs.Placed).S in CB.Beaten | CB.Floor then
         return Worksite.At_Rest;
      end if;
      Job.Target := (if Receiver then Station (H) else Mark (H));
      Job.Progress := Float'Min (1.0, Float'Max (0.0, (Band (Lead).Work + Blend * Tick_S * Work_Done (Lead)) / Lay_S));
      declare
         Close : constant Boolean := not Receiver and then M.Rung_Site = 0
           and then Flat_Dist (Job.Target, M.Pos) in 0.56 .. 0.92
           and then Job.Target.Z - M.Pos.Z in 0.60 .. 1.25;
      begin
         Job.Braced := Boolean'Pos (Close);
         case BP (Hs.Placed).M is
            when Thatch =>
               Job.Kind := Worksite.Lift_Thatch;
               if Band (Lead).Rung_Site = H and then Partner (Lead) /= 0 then
                  --  Loosen first. The second worker opens their hands
                  --  later in the same bout to catch the falling bunch.
                  Job.Progress := (if Receiver then Float'Max (0.0, (Job.Progress - 0.35) / 0.65)
                                   else Float'Min (1.0, Job.Progress / 0.60));
               end if;
            when Daub => Job.Kind := Worksite.Lift_Panel;
            when Plank | Shingle | Log =>
               if Receiver then
                  return Worksite.At_Rest;
               end if;
               Job.Kind := (if Close then Worksite.Draw_Pin else Worksite.Haul_Timber);
            when others => return Worksite.At_Rest;
         end case;
      end;
      return Job;
   end Stroke;
end Salvage;
