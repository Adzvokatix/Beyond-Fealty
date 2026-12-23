separate (Colony_Check)
--  A farmstead's granary on the meadow: who may have one, an order taken
--  back, ground and stores with no room to clear them into, a lot removed
--  from under one, and a reload at each.  Its crew, its harvest and its
--  saves on the real land are tools/granary.sh's.
procedure Granary_Checks is
   use Castle.Actions;
   Old_Purpose : constant Boolean := Pile_Purposes;
   R : Result;
   Swept, Lot, Places, Added, Few : Natural;

   procedure Order (Z : Positive; On : Boolean) is
   begin
      Perform ((What => Raise_Granary, By => The_Player, Grain_Farm => Z, Raise_It => On), R);
   end Order;

   function Offered (Z : Positive) return String is
      M : constant Menu := Menu_For (The_Player, (Kind => A_Stockpile, Index => Z, Point => (23.0, 20.0, Ground_M)));
   begin
      for K in 1 .. M.N loop
         if M.Items (K).Todo.What = Raise_Granary then
            return Str (M.Items (K).Label);
         end if;
      end loop;
      return "";
   end Offered;

   function Says (Z : Positive) return String is
      S : constant Castle.Views.Sheet := Castle.Views.Zone (Z);
   begin
      for K in 1 .. S.N loop
         if Str (S.Rows (K).Name) = "Granary" then
            return Str (S.Rows (K).Value);
         end if;
      end loop;
      return "";
   end Says;

   function Shut return Natural is
      N : Natural := 0;
   begin
      for C in 1 .. Cell_Count loop
         N := N + Boolean'Pos (Zone_Of_Cell (C) = Lot and then Cell_At (C).Closed);
      end loop;
      return N;
   end Shut;

   function Lying_On_Shut return Natural is
      N : Natural := 0;
   begin
      for C in 1 .. Cell_Count loop
         N := N + (if Zone_Of_Cell (C) = Lot and then Cell_At (C).Closed then Cell_At (C).Count else 0);
      end loop;
      return N;
   end Lying_On_Shut;

   function Lying_At (Z : Positive; K : Item_Kind) return Natural is
      N : Natural := 0;
   begin
      for C in 1 .. Cell_Count loop
         N := N + (if Zone_Of_Cell (C) = Z and then Cell_At (C).Kind = K then Cell_At (C).Count else 0);
      end loop;
      return N;
   end Lying_At;

   function All_Of (K : Item_Kind) return Natural is
      N : Natural := Stored (K);
   begin
      for I in 1 .. Members loop
         N := N + (if Carrying (I) = K then Carried (I) else 0);
      end loop;
      return N;
   end All_Of;

   procedure Reload (Label : String) is
      Data : constant Bytes := Save;
      Was  : constant Granary_View := Granary_At (Lot);
      Ok   : Boolean;
   begin
      Load (Data, Ok);
      Check (Ok and then Save = Data and then Granary_At (Lot) = Was, Label);
   end Reload;

   --  Saved between one step and the next and loaded, it goes on for a
   --  second as the game that was not saved.
   function Goes_On return Boolean is
      Data : constant Bytes := Save;
      Then_Hours : constant Long_Float := Hours;
      Ok   : Boolean;
   begin
      Run (1);
      declare
         Straight : constant Bytes := Save;
      begin
         Load (Data, Ok);
         Hours := Then_Hours;
         Run (1);
         return Ok and then Save = Straight;
      end;
   end Goes_On;

   procedure Until_Stage (Stage : Granary_Stage; Seconds : Positive) is
   begin
      for S in 1 .. Seconds loop
         exit when Granary_At (Lot).Stage = Stage;
         Run (1);
      end loop;
   end Until_Stage;

   procedure Found (Way : Natural) is
   begin
      Set_Up (With_Bushes => False);
      Set_Task_Tools (True);                   --  (as the game has it: a save of today's layout)
      Set_Pile_Purpose (True);
      Set_Build_Drawn (True);                  --  (the game's own: one at 45 degrees is built where it is drawn)
      Swept := Zone_On (22.0, 16.0);
      Place_Box (Stockpile_Box, (23.0, 24.0, Ground_M), Way, Places);
      Lot := Zone_Count;
      for I in 1 .. Members loop
         Set_Job (I, (if I <= 3 then Forester else Porter));
      end loop;
      Run (1);
   end Found;

   procedure Course (Way : Natural; Name : String) is
      Corn, Seed, Herbs, Closed_Before, Was_Lying, Lifted, Brought : Natural;
   begin
      Found (Way);
      Check (Places > 60 and then Offered (Lot) = "", Name & ": a mixed stockpile's menu has no granary");
      Order (Lot, True);
      Check (not R.Done and then Granary_Refusal = "it is no farmstead", Name & ": and the order is refused there");
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Swept, As_What => Farmstead), R);
      Order (Swept, True);
      Check (not R.Done and then Granary_Refusal = "only a farmstead put down whole has the room for one",
             Name & ": a farmstead swept out by hand is told it has no room");
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Swept, As_What => No_Purpose), R);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Lot, As_What => Farmstead), R);
      Set_Granary (False);
      Order (Lot, True);
      Check (not R.Done and then Granary_Refusal = "granaries are held off" and then Offered (Lot) = "",
             Name & ": none is offered or taken with the rule off");
      Set_Granary (True);

      --  An order given and taken back leaves the lot as it was.
      Closed_Before := Shut;
      Check (Offered (Lot) = "Raise a granary here", Name & ": the farmstead's menu offers one");
      Order (Lot, True);
      Check (R.Done and then House_Count = 1 and then House_At (1).Placed = 0 and then House_At (1).Blocks > 1_000
             and then Shut = Closed_Before + 25 and then Offered (Lot) = "Give up the granary",
             Name & ": ordered, its ground and yard are kept clear and not a block stands");
      Reload (Name & ": an order nobody has begun comes back from a save");
      Order (Lot, False);
      Check (R.Done and then House_Count = 0 and then Shut = Closed_Before and then Offered (Lot) = "Raise a granary here",
             Name & ": taken back, the lot has its places again");

      --  No room anywhere for what lies on its ground (a farmstead takes
      --  straw, and nobody needs any here).
      Supply (Straw, 100_000, Added);
      Order (Lot, True);
      Run (120);
      Check (R.Done and then Granary_At (Lot).Stage = Clearing and then Granary_At (Lot).Stuck
             and then House_At (1).Placed = 0 and then All_Of (Straw) = Added
             and then Says (Lot) = "ordered: no room elsewhere for what lies on its ground",
             Name & ": with every place full it waits, and says for what");
      Reload (Name & ": and waits on after a reload");
      --  Four places more, the last the stores have: they are kept for loads
      --  in hand, and nobody clears the ground into them.
      Set_Last_Places (Last_Places);
      Zone_Stockpile (30.0, 15.0, 32.0, 17.0, Few);
      Was_Lying := Lying_On_Shut;
      Run (120);
      Check (Few = 4 and then Granary_At (Lot).Stuck and then Lying_On_Shut = Was_Lying
             and then Says (Lot) = "ordered: no room elsewhere for what lies on its ground",
             Name & ": with only the places kept for loads in hand it waits, and says the same");
      Set_Last_Places (0);
      Check (not Granary_At (Lot).Stuck, Name & ": with none kept back there is room");
      Run (120);
      Check (Lying_On_Shut < Was_Lying, Name & ": and its ground is being cleared into them");

      --  Raised with everything it takes at hand, and filled by the porters.
      Found (Way);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Lot, As_What => Farmstead), R);
      Supply (Wood, 8, Added);
      Supply (Straw, 8, Added);
      Supply (Seed_Grain, 30, Added);
      Supply (Vegetable_Seed, 20, Added);
      Supply (Grain, 60, Added);
      Corn := All_Of (Grain);
      Seed := All_Of (Seed_Grain);
      Herbs := All_Of (Vegetable_Seed);
      Order (Lot, True);
      for T in 1 .. 900 * Tick_Hz loop
         exit when Granary_At (Lot).Stage = Raising;
         Hours := Hours + Long_Float (Tick_S) / 60.0;
         Advance (Tick_S, Hours);
      end loop;
      Check (Granary_At (Lot).Stage = Raising and then Goes_On,
             Name & ": saved in the very step its ground is marked out, it goes on alike");
      Order (Lot, False);
      Check (House_Count = 0 and then Goes_On,
             Name & ": and given up with nothing laid and saved before the next step");
      Order (Lot, True);
      for T in 1 .. 900 * Tick_Hz loop
         exit when House_At (1).Got (Wood) > 0;
         Hours := Hours + Long_Float (Tick_S) / 60.0;
         Advance (Tick_S, Hours);
      end loop;
      Brought := House_At (1).Got (Wood);
      Was_Lying := All_Of (Wood);
      Check (Brought > 0 and then House_At (1).Placed = 0, Name & ": its first log lies in its yard and no post stands");
      Order (Lot, False);
      Check (House_Count = 0 and then All_Of (Wood) = Was_Lying + Brought, Name & ": given up then, the log goes back");
      Order (Lot, True);
      Until_Stage (Raising, 900);
      Run (60);
      Check (Granary_At (Lot).Stage = Raising and then House_At (1).Placed in 1 .. House_At (1).Blocks - 1,
             Name & ": its crew is at the frame a minute after the ground is clear");
      Reload (Name & ": a part-built one comes back from a save");
      Until_Stage (In_Use, 3_600);
      Run (300);
      Check (Granary_At (Lot).Stage = In_Use and then Granary_At (Lot).Places = 6 and then Shut = Closed_Before + 14
             and then Granary_At (Lot).Holds (Seed_Grain) > 0 and then Granary_At (Lot).Holds (Vegetable_Seed) > 0
             and then Offered (Lot) = "Take the granary down",
             Name & ": it stands with its six places open, and the seed is in it");
      Check (All_Of (Seed_Grain) = Seed and then All_Of (Vegetable_Seed) = Herbs and then All_Of (Grain) = Corn,
             Name & ": and every measure of grain and seed is accounted for");
      Reload (Name & ": it comes back from a save with what it holds");
      Was_Lying := Granary_At (Lot).Holds (Seed_Grain);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Lot, As_What => No_Purpose), R);
      Run (120);
      Check (R.Done and then Granary_At (Lot).Stage = In_Use and then Granary_At (Lot).Holds (Seed_Grain) = Was_Lying,
             Name & ": its lot given another purpose, it stands and keeps its seed");
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Lot, As_What => Farmstead), R);

      --  Ordered down with nowhere to empty it into: it stands, and the
      --  order can be taken back.
      Supply (Straw, 100_000, Added);
      Order (Lot, False);
      Run (60);
      Check (R.Done and then Granary_At (Lot).Stage = Emptying and then Granary_At (Lot).Stuck
             and then House_At (1).Placed = House_At (1).Blocks and then Offered (Lot) = "Keep the granary"
             and then Says (Lot) = "to come down: no room elsewhere for what it holds",
             Name & ": with nowhere to put its seed it is not touched, and says so");
      Reload (Name & ": the order down comes back from a save");
      Order (Lot, True);
      Check (R.Done and then Granary_At (Lot).Stage = In_Use and then Granary_At (Lot).Holds (Seed_Grain) > 0,
             Name & ": taken back, it stands and holds what it held");

      --  Its lot removed: it is emptied, taken down and the lot goes.
      Found (Way);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Lot, As_What => Farmstead), R);
      Supply (Wood, 8, Added);
      Supply (Straw, 8, Added);
      Supply (Seed_Grain, 30, Added);
      Order (Lot, True);
      Until_Stage (In_Use, 4_500);
      Run (120);
      Seed := All_Of (Seed_Grain);

      --  A second farm gets its share of the seed, lifted out at the hatch
      --  and carried over to it, and then the granary is left in peace.
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Swept, As_What => Farmstead), R);
      Run (240);
      Lifted := 0;
      for S in 1 .. 60 loop
         Was_Lying := Granary_At (Lot).Holds (Seed_Grain);
         Run (1);
         Lifted := Lifted + Boolean'Pos (Granary_At (Lot).Holds (Seed_Grain) /= Was_Lying);
      end loop;
      Check (R.Done and then Lying_At (Swept, Seed_Grain) = Seed / 2 and then Was_Lying = Seed - Seed / 2 and then Lifted = 0,
             Name & ": a second farm is brought its share of the seed from the hatch, once");
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => Swept, As_What => No_Purpose), R);
      Remove_Stockpile (Lot);
      Check (Zone_At (Lot).Leaving and then Granary_At (Lot).Stage in Emptying | Coming_Down,
             Name & ": a lot ordered removed takes its granary down first");
      Run (30);
      Reload (Name & ": a lot on its way out comes back from a save");
      for S in 1 .. 4_500 loop
         exit when House_Count = 0 and then Zone_On (23.0, 24.0) = 0;
         Run (1);
      end loop;
      Check (House_Count = 0 and then Zone_On (23.0, 24.0) = 0 and then All_Of (Seed_Grain) = Seed,
             Name & ": the lot goes with no block and no seed left behind");
   end Course;
begin
   Put_Line ("a farmstead's granary:");
   Course (0, "beside a straight path");
   Course (1, "beside one at 45 degrees");
   Set_Task_Tools (False);
   Set_Build_Drawn (False);
   Set_Pile_Purpose (Old_Purpose);
end Granary_Checks;
