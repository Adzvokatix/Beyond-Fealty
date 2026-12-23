separate (Castle.Colony)
package body Lake_Posts is
   --  A posting belongs to a particular building. A hunter may
   --  work here and go back to a family elsewhere. Only a whole
   --  household of one can occupy the single pallet at the lake.
   function Ready (H : Positive) return Boolean is
      R : House_Rec renames Houses (H);
   begin
      return R.Smoking_Rack and then R.Built and then not R.Raze and then not R.Lake_Paused
        and then Castle.Job_Ladder.Matches (Castle.Job_Ladder.Trades (As_Fisher).Stands,
                                           R.F.Kind, At_Fishery => Hut_Zone (R.Zone));
   end Ready;

   function Alone (I : Positive) return Boolean is
     (Household_Of (I) = 0 or else
        (for all J in 1 .. N_Members =>
           J = I or else Band (J).Is_Dead or else Household_Of (J) /= Household_Of (I)));

   function Can_Move (I : Positive) return Boolean is
     (Home_Of (I) = 0 and then Alone (I));

   function Resting (I : Positive) return Boolean is
     (not Band (I).Is_Dead and then Band (I).State in To_Bed | Sleeping | Bedside);

   function Choose return Natural is
      Best : Natural := 0;
      Resident : Boolean := False;
      Skill : constant Skill_Kind := Trade_Skill (As_Fisher);
   begin
      for I in 1 .. N_Members loop
         if Can_Work (I) and then May_Hold (I, As_Fisher)
           and then Fisheries.Post_Of (I) = 0 and then not Resting (I)
           and then Band (I).State not in Arriving | Leading | To_Pitch | Unrolling
           and then AG.Held_By (Poles, I) = 0
         then
            declare
               Local : constant Boolean := Can_Move (I);
            begin
               if Best = 0 or else (Local and then not Resident)
                 or else (Local = Resident and then Band (I).Skill (Skill) > Band (Best).Skill (Skill))
               then
                  Best := I;
                  Resident := Local;
               end if;
            end;
         end if;
      end loop;
      return Best;
   end Choose;

   procedure Leave (I : Positive) is
   begin
      for H in 1 .. N_Houses loop
         declare
            R : House_Rec renames Houses (H);
         begin
            if R.Fisher = I or else (R.Owner = I and then Hut_Zone (R.Zone)) then
               if R.Fisher = I and then AG.Held_By (Poles, I) /= 0 then
                  Anglers.Reassign (I);
               elsif R.Fisher = I and then Lake_Collections.Claimant (H) = I then
                  --  Give up the hooks before the lift. After it the
                  --  worker keeps both load and delivery reservation.
                  Band (I).State := Idle;
                  Band (I).Work := 0.0;
                  Band (I).Wait := 0.0;
                  Band (I).Route.N := 0;
               end if;
               R.Fisher := 0;
               --  Getting up uses the original bed and stance. A ready
               --  pallet belongs to the hut after its resident leaves.
               if R.Owner = I and then not Resting (I) then
                  R.Owner := 0;
               end if;
               Zones_Ver := Zones_Ver + 1;
               return;
            end if;
         end;
      end loop;
   end Leave;

   procedure Woke (I : Positive) is
      H : constant Natural := Home_Of (I);
   begin
      --  Release a former resident as soon as the last bedside
      --  action ends. A save can occur before the next staff review.
      if H > 0 and then Hut_Zone (Houses (H).Zone) and then Houses (H).Fisher = 0 then
         Houses (H).Owner := 0;
         Zones_Ver := Zones_Ver + 1;
      end if;
   end Woke;

   procedure Fill is
   begin
      for H in 1 .. N_Houses loop
         declare
            R : House_Rec renames Houses (H);
         begin
            if R.Smoking_Rack and then R.Built and then not R.Raze and then R.Fisher = 0 then
               if R.Owner = 0 and then Ready (H) then
                  R.Fisher := Choose;
                  --  Eligibility is the same for every vacant post.
                  exit when R.Fisher = 0;
                  if Can_Move (R.Fisher) then
                     R.Owner := R.Fisher;
                  end if;
                  Zones_Ver := Zones_Ver + 1;
               end if;
            end if;
         end;
      end loop;
   end Fill;

   function In_Use return Boolean is
     (for some H in 1 .. N_Houses =>
        Houses (H).Lake_Paused or else Houses (H).Fisher /= 0
        or else (Hut_Zone (Houses (H).Zone) and then (Houses (H).Owner /= 0 or else Houses (H).Bed)));

   function Valid (H : Positive) return Boolean is
      R : House_Rec renames Houses (H);
      I : constant Natural := R.Fisher;
   begin
      if R.Second_Bed or else R.Bunkmate /= 0
        or else (for some B of R.Middle_Beds => B.Made or else B.Resident /= 0)
      then
         return False;
      elsif R.Owner /= 0 or else R.Bed or else I /= 0 or else R.Lake_Paused then
         if not R.Smoking_Rack or else (not R.Built and then not R.Raze) then
            return False;
         end if;
      end if;
      if R.Owner /= 0 and then
        (not Can_Work (R.Owner) or else not Alone (R.Owner) or else Home_Of (R.Owner) /= H
         or else (R.Owner /= I and then (I /= 0 or else not Resting (R.Owner))))
      then
         return False;
      end if;
      return I = 0 or else
        (Ready (H) and then Can_Work (I)
         and then May_Hold (I, As_Fisher) and then Fisheries.Post_Of (I) = H);
   end Valid;
end Lake_Posts;
