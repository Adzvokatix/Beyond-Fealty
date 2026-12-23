separate (Colony_Check)
procedure Growing_Up is
   use type Castle.Equipment.Kit;
   use type Interfaces.Unsigned_8;
   Lots, Laid, Supplied : Natural;
   Ok : Boolean;
begin
   Set_Up (With_Families => True, With_Beds => True, With_Bushes => False, With_Skills => True);
   Set_Stack_Steps (True);
   for K in 1 .. Members loop
      Set_Job (K, Gatherer);
   end loop;
   Build_Paths_Now;
   Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
   Build_Paths_Now;
   Zone_Camp ((30.0, 30.0, Ground_M), Ok);
   Build_Camp_Now;
   Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
   Build_Homes_Now;
   Supply (Straw, Members * Bed_Straw, Supplied);
   Hours := 19.0 * 24.0 + 8.0;
   Run (180);
   declare
      Older : constant Positive := Arrivals + Spouses + 1;
      Sibling : constant Positive := Older + Spouses;
      H : constant Natural := Home_Of (Older);
      First : constant Bed_View := Sleeping_Place (Older);
      Second : constant Bed_View := Sleeping_Place (Sibling);
      Stature : constant Float := Genome_Of (Older).Height;
      Known_As : constant String := Name_Of (Older);
      Food : constant Float := Fed_Of (Older);
      Habit : constant Float := Aptitude_Of (Older, Forestry);
      Level : constant Float := Skill_Of (Older, Gathering);
      Straw_Before : constant Natural := Straw_In_Beds;
   begin
      Check (Ok and then Lots > 0 and then Supplied = Members * Bed_Straw and then H > 0
             and then Home_Of (Sibling) = H and then First.Made and then Second.Made
             and then Flat (First.Feet, Second.Feet) > 0.25,
             "two siblings have their own made beds between the parents");
      Hours := Hours + Long_Float (Childhood_Days - 1) * 24.0;
      Run (2);
      Set_Job (Older, Forester);
      Check (Role_Of (Older) = Young_Child and then Job_Of (Older) = Unassigned
             and then Genome_Of (Older).Age in 13.0 .. 13.999_999 and then Genome_Of (Older).Height >= Stature,
             "a taller child still has no trade on the last day of childhood");
      declare
         Before : constant Bytes := Save;
         Tomorrow : constant Long_Float := Hours + 24.0;
         procedure Morning is
         begin
            Hours := Tomorrow;
            Run (90);
         end Morning;
      begin
         declare
            Fake : Bytes (0 .. Before'Last + 2) := [others => 0];
         begin
            Fake (0) := 136;
            Fake (2 .. Fake'Last) := Before;
            Load (Fake, Ok);
            Check (not Ok, "an anniversary prefix cannot create a worker early");
            Load (Before, Ok);
         end;
         Morning;
         Check ((for all I in Older .. Older + Children - 1 =>
                   Role_Of (I) = Grown_Child and then Can_Work (I) and then Job_Of (I) = Gatherer
                   and then Owned_Kit (I) = Castle.Equipment.Empty and then Genome_Of (I).Age = 14.0),
                "all seven start work at fourteen without taking tools off the rack");
         Check (Name_Of (Older) = Known_As and then Household_Of (Older) = 1
                and then Home_Of (Older) = H and then Home_Of (Sibling) = H and then Straw_In_Beds = Straw_Before
                and then Sleeping_Place (Older) = First and then Sleeping_Place (Sibling) = Second
                and then House_At (H).Owner = 1 and then House_At (H).Bunkmate = Arrivals + 1,
                "adulthood preserves the whole household and both pallets");
         Check (abs (Fed_Of (Older) - 0.6 * Food) < 0.000_01
                and then Aptitude_Of (Older, Forestry) = Habit and then Skill_Of (Older, Gathering) >= Level,
                "the same food fills a smaller share of an adult belly and training survives");
         declare
            After : constant Bytes := Save;
         begin
            Load (After (2 .. After'Last), Ok);
            Check (not Ok, "a grown resident needs the household age format");
            Load (Before, Ok);
            Check (Ok and then Before = Save and then Before (0) /= 136 and then not Can_Work (Older),
                   "the eve of coming of age reloads with no new role");
            Morning;
            Check (After = Save and then After (0) = 136, "both mornings lead to the same adult households");
            Load (After, Ok);
            Check (Ok and then After = Save and then Can_Work (Older) and then Home_Of (Older) = H
                   and then Sleeping_Place (Older) = First and then Genome_Of (Older).Age = 14.0,
                   "adult work and middle beds survive a second reload");
         end;
      end;
      Set_Job (Older, Forester);
      Check (Job_Of (Older) = Forester and then Home_Of (Older) = H,
             "a grown resident can take a new trade without losing the family bed");
      Hours := Hours + Long_Float (Childhood_Days) * 24.0;
      Run (1);
      Check (Genome_Of (Older).Age = 15.0 and then Job_Of (Older) = Forester,
             "the next birthday keeps the player's trade");
      --  Restore a family asleep in an earlier workshop. The bench
      --  was on top of the spouse's bed, and a partition could cross
      --  the second child's sleeping place. The old beds and people
      --  are real. Fit the room directly in the saved workshop record.
      declare
         package EQ renames Castle.Equipment;
         package WR renames Castle.Workrooms;
         use type EQ.Room_Stage;
         Day : constant Long_Float := Hours;
         Morning : constant Bytes := Save;
         Family : constant array (1 .. 4) of Positive := [1, Older, Arrivals + 1, Sibling];
         Z : constant Positive := House_At (H).Zone;
      begin
         Set_Needs (True);
         Hours := Long_Float'Floor (Day / 24.0) * 24.0 + 22.0;
         Run (120);
         Set_Craft_Quarter (Z, True);
         declare
            Old : Bytes := Save;
            Shop : constant Natural := Carpenter_House;
            Found : Boolean := False;
         begin
            Set_Craft_Quarter (Z, False);
            declare
               Plain : constant Bytes := Save;
            begin
               --  Locate Shop by toggling the zone flag in the same
               --  save. Each house has seven workshop bytes from v108.
               for K in reverse Old'First .. Integer'Min (Old'Last, Plain'Last) - 2 - Zone_Count - House_Count * 7 loop
                  if Shop > 0 and then Natural (Old (K)) = Shop and then Plain (K) = 0
                    and then Old (K + 1 + Z) = 1 and then Plain (K + 1 + Z) = 0
                  then
                     declare
                        At_Bench : constant Natural := K + 2 + Zone_Count + 7 * (H - 1);
                     begin
                        Old (At_Bench) := 1;
                        Old (At_Bench + 1) := EQ.Shed_Stage'Pos (EQ.Covered);
                        Old (At_Bench + 2) := EQ.Room_Stage'Pos (EQ.Enclosed);
                        Found := True;
                        exit;
                     end;
                  end if;
               end loop;
            end;
            Load (Old, Ok);
            Check (Ok and then Found and then Has_Bench (H) and then Room_Of (H) = EQ.Enclosed,
                   "open an occupied family workshop from the old bed layout");
            if Ok and then Found then
               declare
                  P : constant WR.Plan := Room_Plan (H);
                  Fitted : constant Bytes := Save;
               begin
                  for I of Family loop
                     declare
                        B : constant Bed_View := Sleeping_Place (I);
                     begin
                        Check (Doing (I) = Sleeping and then At_Home (I) and then B.Made
                               and then Flat (Where (I), B.Feet) < 0.05
                               and then Dot (B.Feet - P.Origin, P.Y) > WR.Screen + WR.Half_Post + 0.36
                               and then Flat (Work_Spot (I), B.Toward) < 0.01,
                               "family member" & I'Image & " sleeps clear of the joiner's screen");
                     end;
                  end loop;
                  Load (Fitted, Ok);
                  Check (Ok and then Save = Fitted, "a second load leaves the fitted sleepers in place");
               end;
            end if;
         end;
         Hours := Day;
         Set_Needs (False);
         Load (Morning, Ok);
         Check (Ok and then Save = Morning, "return to the ordinary family home");
      end;
      Strike_Down (1);
      Check (Home_Of (Sibling) = H and then Home_Of (Older) = H and then Sleeping_Place (Older) = First
             and then Sleeping_Place (Sibling) = Second and then Home_Of (Arrivals + 1) = H,
             "changing the head of a household leaves the other beds undisturbed");
   end;

   --  The winter meadow has neither game nor a working pot. A short
   --  delivery feeds some parents before all their children have eaten.
   declare
      Added : Natural;
      Before : array (1 .. Retinue_Size) of Float;
      Parent, Spouse, Neighbour : Boolean := False;

      function Eases_To (I : Positive; Target : Float) return Boolean is
        (abs (Mood_Of (I) - (Before (I) + (Target - Before (I)) * (Tick_S / (Mood_Hours * 60.0)))) < 0.000_000_2);
   begin
      Set_Up (With_Needs => True, With_Families => True, With_Bushes => False);
      Hours := 50.0 * 24.0 + 7.0;
      Run (8 * 60);
      Supply (Ration_Bread, 40, Added);
      Run (121);
      for I in 1 .. Members loop
         Before (I) := Mood_Of (I);
      end loop;
      Hours := Hours + Tick_S / 60.0;
      Advance (Tick_S, Hours);
      for I in 1 .. Members loop
         if Can_Work (I) and then not Hungry (I) then
            if (for some J in 1 .. Members =>
                  Household_Of (J) = Household_Of (I) and then Role_Of (J) = Young_Child and then Hungry (J))
            then
               Check (Eases_To (I, Mood_Hungry), "a fed parent worries about a hungry child" & I'Image);
               Parent := Parent or else Role_Of (I) = Core_Serf;
               Spouse := Spouse or else Role_Of (I) = Working_Spouse;
            else
               Neighbour := True;
               Check (Eases_To (I, Mood_Raw), "a neighbour keeps the benefit of the meal");
            end if;
         end if;
      end loop;
      Check (Added = 40 and then Parent and then Spouse and then Neighbour
             and then (for some I in 1 .. Members => Role_Of (I) = Young_Child and then not Hungry (I))
             and then (for some I in 1 .. Members => Role_Of (I) = Young_Child and then Hungry (I)
                       and then Eases_To (I, Mood_Raw)),
             "children use the shared bread and both parents can feel a shortage");

      Set_Up (With_Needs => True, With_Families => True, With_Bushes => False);
      Hours := 50.0 * 24.0 + 7.0;
      Run (17 * 60);
      Check ((for some I in 1 .. Members => Role_Of (I) = Young_Child and then Cold (I)),
             "children still need warmth on a winter night");
      Run (43 * 60);
      Check (Eaten = 0 and then Living = Children and then Deaths = Retinue_Size - Children
             and then (for all I in 1 .. Members =>
                         (if Role_Of (I) = Young_Child then Hungry (I) and then Fed_Of (I) = 0.0 else Dead (I))),
             "after sixty winter hours without food all seven children survive and still need a meal");
   end;
   Set_Up (With_Bushes => False);
end Growing_Up;
