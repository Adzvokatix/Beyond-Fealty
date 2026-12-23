separate (Castle.Colony)
package body Housing_Draw is
   type Flags is array (0 .. Max_Members) of Boolean;
   type Order is array (1 .. Max_Members) of Positive;
   type List is record
      Count : Natural := 0;
      Ids   : Order := [others => 1];
   end record;

   --  Make the ordinary and trade draws together, in band order. The
   --  first living relative can be a different person from the first
   --  qualifying worker. A second draw for an independent lumber-camp
   --  bunk must see the resident selected for the first one.
   function Waiting (Prefer : Job_Kind := Unassigned) return List is
      Housed, Posted, Seen, Seen_Local : Flags := [others => False];
      Ordinary, Local : List;

      procedure Enter (I : Positive; Families : in out Flags; Into : in out List) is
         Family : constant Natural := Household_Of (I);
      begin
         --  Family zero is the original band of independent residents.
         if Family /= 0 then
            if Family not in Families'Range or else Families (Family) then
               return;
            end if;
            Families (Family) := True;
         end if;
         if not Housed (I) then
            Into.Count := Into.Count + 1;
            Into.Ids (Into.Count) := I;
         end if;
      end Enter;
   begin
      --  Read the same places as Home_Of and Fisheries.Post_Of once.
      --  Empty places mark slot zero, which is never a candidate.
      for H in 1 .. N_Houses loop
         declare
            House : House_Rec renames Houses (H);
         begin
            Housed (House.Owner) := True;
            Housed (House.Bunkmate) := True;
            Posted (House.Fisher) := True;
            for Bed of House.Middle_Beds loop
               if Bed.Resident /= 0 and then Offspring (Bed.Resident) then
                  Housed (Bed.Resident) := True;
               end if;
            end loop;
         end;
      end loop;
      for I in 1 .. N_Members loop
         if not Band (I).Is_Dead then
            Enter (I, Seen, Ordinary);
            if Prefer /= Unassigned and then Band (I).Job = Prefer
              and then (Prefer /= Hunter or else (Can_Work (I) and then not Posted (I)))
            then
               Enter (I, Seen_Local, Local);
            end if;
         end if;
      end loop;
      return (if Local.Count > 0 then Local else Ordinary);
   end Waiting;

   function Homes_Needed return Natural is (Waiting.Count);

   procedure Draw_Owner (H : Positive) is
      House : House_Rec renames Houses (H);
      function Eligible (I : Positive) return Boolean is
        (not Band (I).Is_Dead and then Home_Of (I) = 0);

      function New_Resident return Natural is
         I : Natural;
      begin
         if H = Shop and then Carp_On then
            I := (if Carp_N > 0 then Carp_N else Best_Carpenter (Free_Only => False));
            if I > 0 and then Eligible (I) then
               return I;
            end if;
         end if;
         declare
            Draw : constant List :=
              Waiting (if House.F.Lumber_Camp or else H = Shop then Forester
                       elsif Faces_Lodge (H) then Hunter else Unassigned);
         begin
            if Draw.Count = 0 then
               return 0;
            end if;
            return Draw.Ids (Natural (Castle.Hash.Hash_2 (House.Seed, 6_101, Draw.Count) mod U64 (Draw.Count)) + 1);
         end;
      end New_Resident;
   begin
      if not House.Built or else House.F.Kind /= CB.Hovel or else House.Raze or else Hut_Zone (House.Zone) then
         return;
      end if;
      if Household_Start then
         --  A death leaves the surviving residents in the same beds.
         --  Only an empty dwelling can pass to another household.
         if Has_Residents (H) then
            return;
         end if;
         House.Owner := New_Resident;
         if House.Owner /= 0 then
            --  A grown worker can win the house for
            --  the family. Keep both wall beds available to parents.
            if Offspring (House.Owner) then
               for I in 1 .. N_Members loop
                  if Household_Of (I) = Household_Of (House.Owner) and then not Offspring (I) and then Eligible (I) then
                     House.Owner := I;
                     exit;
                  end if;
               end loop;
            end if;
            for I in 1 .. N_Members loop
               if I /= House.Owner and then not Band (I).Is_Dead
                 and then Household_Of (I) = Household_Of (House.Owner)
               then
                  if Offspring (I) then
                     for Bed of House.Middle_Beds loop
                        if Bed.Resident = 0 then
                           Bed.Resident := I;
                           exit;
                        end if;
                     end loop;
                  else
                     House.Bunkmate := I;
                  end if;
               end if;
            end loop;
         end if;
      else
         if House.Owner = 0 then
            House.Owner := New_Resident;
         end if;
         if House.F.Lumber_Camp and then House.Bunkmate = 0 then
            House.Bunkmate := New_Resident;
         end if;
      end if;
   end Draw_Owner;
end Housing_Draw;
