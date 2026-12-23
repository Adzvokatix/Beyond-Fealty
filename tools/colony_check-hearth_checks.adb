--  A real stockpile and four occupied houses on the winter meadow.
--  Only the buildings are raised by script. One surplus log makes
--  competing claims and any lost or repeated withdrawal visible.
separate (Colony_Check)
procedure Hearth_Checks is
   package EQ renames Castle.Equipment;
   use type EQ.Action;
   Ok : Boolean;
   Lots, Laid, Added : Natural;
   Order : constant := 4;
   Keep : constant := Order + Seat_Logs + 24 / Integer (Log_Hours);
   H, I : Natural := 0;

   function Cool return Boolean is
     (for all K in 1 .. House_Count => Hearth_Hand (K) = 0 and then Hearth_Hours (K) = 0.0);

   procedure Step is
   begin
      Hours := Hours + Tick_S / 60.0;
      Advance (Tick_S, Hours);
   end Step;

   --  A single tick of sleep isolates the mood effect from the
   --  household's other work. This resident is fed and has no table.
   function Rested (Bonus : Float) return Boolean is
      Before : constant Float := Mood_Of (I);
      Expected : constant Float := Before + (Mood_Raw - Before + Bonus) * (Tick_S / (Mood_Hours * 60.0));
   begin
      Step;
      return Doing (I) = Sleeping and then Has_Bed (I) and then At_Home (I)
        and then abs (Mood_Of (I) - Expected) < 0.000_000_2;
   end Rested;

begin
   Set_Up (With_Bushes => False, With_Labour => True, With_Families => True);
   Set_Task_Tools (True);
   Set_Stack_Steps (True);
   Set_Home_Fires (True);
   for K in 1 .. Members loop
      Set_Job (K, Gatherer);
   end loop;
   Build_Paths_Now;
   Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
   Build_Paths_Now;
   Zone_Camp ((30.0, 30.0, Ground_M), Ok);
   Build_Camp_Now;
   Stoke (Log_Hours);
   Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
   Build_Homes_Now;
   Set_Wood_Reserve (Order);
   Supply (Wood, Keep, Added);
   Hours := 52.0 * 24.0 + 17.75;
   Run (45);
   Check (Ok and then Household_Start and then Lots > 1 and then House_Count > 1 and then Added = Keep
          and then Stored (Wood) = Keep and then Cool, "the camp's seats, daily firewood and player's reserve stay protected");

   Supply (Wood, 1, Added);
   for J in 1 .. 20 * Tick_Hz loop
      Step;
      for K in 1 .. House_Count loop
         if Hearth_Hand (K) > 0 and then At_Loading_Pile (Hearth_Hand (K)).Place > 0 then
            H := K;
            I := Hearth_Hand (K);
            exit;
         end if;
      end loop;
      exit when I > 0;
   end loop;
   Check (Added = 1 and then I > 0 and then Home_Of (I) = H and then Household_Of (I) > 0
          and then At_Loading_Pile (I).Kind = Wood and then not At_Loading_Pile (I).Stowing
          and then At_Loading_Pile (I).Amount = 1 and then Stored (Wood) = Keep + 1 and then Carried (I) = 0,
          "a resident lifts the one surplus log at the stack before it leaves stores");
   if I = 0 then
      return;
   end if;
   declare
      Taking : constant Bytes := Save;
      Pile : constant Pile_Transfer := At_Loading_Pile (I);
      Start : constant Long_Float := Hours;
   begin
      Set_Job (I, Porter);
      Check (Cool and then Stored (Wood) = Keep + 1, "cancelling the lift leaves the log on its stack");
      Run (25);
      Check (Stored (Wood) = Keep and then not Cool, "another withdrawal can claim the released log");
      Hours := Start;
      Load (Taking, Ok);
      Check (Ok and then Taking = Save and then Hearth_Hand (H) = I and then At_Loading_Pile (I) = Pile,
             "a reload restores the outgoing log and exact pickup");
   end;
   for J in 1 .. 60 loop
      Step;
      exit when Carried (I) > 0;
   end loop;
   Check (Hearth_Hand (H) = I and then Carried (I) = 1 and then Carrying (I) = Wood and then Stored (Wood) = Keep
          and then Hearth_Hours (H) = 0.0 and then Hearth_Tend (H) = 0.0,
          "the log travels with its carrier, giving no warmth on the way");

   for J in 1 .. 100 loop
      Run (1);
      exit when Hearth_Tend (H) >= 0.30;
   end loop;
   declare
      Phase : constant Float := Hearth_Tend (H);
      At_Stroke : constant Long_Float := Hours;
      Mid : constant Bytes := Save;
   begin
      Check (Phase in 0.30 .. 0.60 and then Kitchen_And_Kit (I).Kind = EQ.Bank_Hearth
             and then Hearth_Hours (H) = 0.0 and then Carried (I) = 1,
             "the family member works at the cover with the log still in hand");
      Run (4);
      Check (Hearth_Hand (H) = 0 and then Hearth_Hours (H) in Log_Hours - 0.1 .. Log_Hours
             and then Carried (I) = 0 and then Stored (Wood) = Keep and then Have (Wood) = Keep
             and then (for all K in 1 .. House_Count => K = H or else (Hearth_Hand (K) = 0 and then Hearth_Hours (K) = 0.0)),
             "one log gives eight hours of warmth to exactly one household");
      declare
         Done : constant Bytes := Save;
      begin
         --  The uninterrupted result is the reference. In a second
         --  branch change the job before the split leaves the hand.
         Hours := At_Stroke;
         Load (Mid, Ok);
         Check (Ok and then Mid = Save and then Hearth_Hand (H) = I and then Hearth_Tend (H) = Phase,
                "reloading a half-banked hearth restores the exact stroke and its owner");
         if not Ok then
            return;
         end if;
         Set_Home_Fires (False);
         Set_Job (I, Porter);
         Check (Cool and then Carrying (I) = Wood and then Carried (I) = 1 and then Stored (Wood) = Keep,
                "a job change releases the hearth and keeps its log");
         Run (75);
         Set_Home_Fires (True);
         Check (Cool and then Stored (Wood) = Keep + 1 and then Carried (I) = 0,
                "the interrupted worker returns the log to the stack");

         --  The 132 trailer ends with a little-endian house number
         --  per member. Change only the tending worker's destination.
         declare
            Bad : Bytes := Mid;
            Slot : constant Natural := Bad'Last + 1 - 2 * (Members - I + 1);
            Other : constant Positive := (if H = 1 then 2 else 1);
            Valid : constant Boolean := Natural (Bad (Bad'First)) = 132
              and then Natural (Bad (Slot)) + 256 * Natural (Bad (Slot + 1)) = H and then Has_Residents (Other);
         begin
            Bad (Slot) := Interfaces.Unsigned_8 (Other);
            Bad (Slot + 1) := 0;
            Load (Bad, Ok);
            Check (Valid and then not Ok, "a worker banking one hearth cannot be redirected to another occupied hovel");
         end;
         Hours := At_Stroke;
         Load (Mid, Ok);
         if Ok then
            Run (4);
         end if;
         Check (Ok and then Save = Done, "the same withdrawal and warmth after replaying the stroke");
         Load (Done, Ok);
         Check (Ok and then Save = Done and then Hearth_Hours (H) > 7.9, "a warm hearth survives reload");
      end;
   end;
   declare
      Night : constant Long_Float := Hours;
   begin
      Set_Beds (True);
      Set_Needs (True);
      Supply (Straw, Members * Bed_Straw, Added);
      for J in 1 .. 240 loop
         Run (1);
         exit when Doing (I) = Sleeping;
      end loop;
      Check (Hearth_Hours (H) > 0.0 and then Rested (Mood_Embers), "a fed sleeper on straw gains the ember bonus");
      Hours := Night + 7.75;
   end;
   Run (1);
   Check (Hearth_Hours (H) in 0.10 .. 0.25, "the last embers still warm this house before dawn");
   Hours := Hours + 0.25;
   Run (1);
   Check (Cool and then Stored (Wood) = Keep, "the embers expire without another withdrawal");
   Check (Rested (0.0), "the sleeper keeps shelter after warmth runs out, with no ember bonus");
   Set_Beds (False);
   Set_Needs (False);
   Set_Task_Tools (False);
end Hearth_Checks;
