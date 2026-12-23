separate (Colony_Check)
procedure Orchard_Checks is
   use Castle.Actions;
   R : Result;
   Places, Added, Fruit, On_Bushes : Natural;
   Ok : Boolean;

   procedure Choose (Z : Positive; Purpose : Pile_Purpose; Label : String) is
      M : constant Menu := Menu_For (The_Player, (Kind => A_Stockpile, Index => Z, Point => (22.0, 16.0, Ground_M)));
   begin
      for K in 1 .. M.N loop
         if M.Items (K).Todo.What = Designate_Stockpile and then M.Items (K).Todo.As_What = Purpose then
            Perform (M.Items (K).Todo, R);
            Check (R.Done and then Zone_At (Z).Purpose = Purpose and then Str (M.Items (K).Label) = Label,
                   Label & " at pile" & Z'Image);
            return;
         end if;
      end loop;
      Check (False, "missing menu row " & Label);
   end Choose;

   procedure Hive_Stores is separate;
   procedure Hive_Year is separate;

   procedure First_Apple is
   begin
      for T in 1 .. 300 loop
         Run (1);
         exit when Carrying (1) = Apples and then Carried (1) > 0;
      end loop;
      Check (Carrying (1) = Apples and then Carried (1) in 1 .. Carry_Limit (Apples) - 1
             and then Orchard_At (2).Picking = 1 and then Orchard_At (2).Ripe + Carried (1) = Fruit,
             "with reserves met, one worker picks the orchard and each apple is counted once");
   end First_Apple;
begin
   Set_Trees (Find'Unrestricted_Access, Shape'Unrestricted_Access);
   Apple_Only := True;
   Set_Up (With_Trees => True, With_Vegetables => True, With_Demand => True);
   Set_Pile_Purpose (True);
   Set_Protect_Apples (False);
   for I in 1 .. Members loop
      Set_Job (I, Unassigned);
   end loop;
   Set_Reserve (Vegetables, 0);
   Supply (Wood, 2, Added);
   Set_Job (2, Forester);
   for T in 1 .. 120 loop
      Run (1);
      exit when Tree_Count = 1 and then Tree_Reserved_By (1) = 2;
   end loop;
   Check (Tree_Count = 1 and then Tree_Reserved_By (1) = 2, "the woodcutter has claimed the only apple tree");
   Choose (1, Orchard, "Make this an orchard");
   Supply (Stone, 1, Added);
   Check (Added = 0 and then Zone_At (1).Holds (Wood) = 2 and then Str (Castle.Views.Zone (1).Title) = "Orchard",
          "the orchard keeps existing timber and refuses new stone");
   declare
      S : constant Castle.Views.Sheet := Castle.Views.Zone (1);
   begin
      Check ((for some T in 1 .. S.N => Str (S.Rows (T).Name) = Thing_Shown (Wood))
             and then (for some T in 1 .. S.N => Str (S.Rows (T).Name) = Thing_Shown (Apples))
             and then (for all T in 1 .. S.N => Str (S.Rows (T).Name) /= Thing_Shown (Stone)),
             "the orchard lists accepted fruit and existing timber without unrelated empty stores");
   end;
   Run (150);
   Check (Orchard_At (1).Standing = 1 and then Tree_Reserved_By (1) = 0 and then Trees_Felled = 0,
          "the orchard stops a woodcutter already on the way even with wild apple protection off");
   Set_Job (2, Unassigned);
   Set_Job (1, Gatherer);
   Zone_Stockpile (37.0, 15.0, 40.0, 17.0, Places);
   Choose (2, Orchard, "Make this an orchard");
   Check (Places > 0 and then Orchard_At (1).Standing = 1 and then Orchard_At (2).Standing = 0,
          "overlapping orchards share no fruit tree");
   Choose (1, No_Purpose, "Restore mixed storage");
   Run (60);
   Check (Orchard_At (2).Standing = 1 and then Orchard_At (2).Ripe = 0 and then Stored (Apples) = 0,
          "the other orchard takes over the tree without speeding ripening");
   On_Bushes := Berries_Left;
   Hours := 30.0 * 24.0 + 7.0;
   Run (1);
   Fruit := Orchard_At (2).Ripe;
   Check (Fruit > Carry_Limit (Apples) and then not Asked_For (Apples), "a full crop without a fruit order");
   First_Apple;
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Ok);
      Check (Ok and then Save = Data and then Orchard_At (2).Ripe + Carried (1) = Fruit,
             "a reload preserves a partly picked tree and a partly filled basket");
   end;
   Run (600);
   Check (Fruit > 0 and then Stored (Apples) = Fruit and then Zone_At (2).Holds (Apples) = Fruit and then Apples_Left = 0
          and then Vegetables_Pulled = 0 and then Berries_Left = On_Bushes,
          "all fruit reaches its orchard past a nearer mixed pile and the wild plants stay untouched");
   Hours := 90.0 * 24.0 + 7.0;
   First_Apple;
   Choose (2, Farmstead, "Make this a farmstead");
   Run (400);
   Check (Zone_At (2).Holds (Apples) = Fruit and then Zone_At (1).Holds (Apples) > 0
          and then Stored (Apples) + Apples_Left = 2 * Fruit and then Carried (1) = 0,
          "changing the orchard during picking leaves stored fruit and sends the new basket to mixed storage");
   --  Room elsewhere must not send a hand out on an unrequested
   --  harvest when the local store is full.
   Set_Up (With_Trees => True, With_Demand => True);
   Set_Pile_Purpose (True);
   for I in 1 .. Members loop
      Set_Job (I, Unassigned);
   end loop;
   Set_Reserve (Vegetables, 0);
   Choose (1, Orchard, "Make this an orchard");
   Supply (Apples, Cell_Count * Cell_Limit (Apples), Added);
   Zone_Stockpile (37.0, 15.0, 40.0, 17.0, Places);
   Hours := 30.0 * 24.0 + 7.0;
   Set_Job (1, Gatherer);
   Run (200);
   Check (Added > 0 and then Places > 0 and then not Orchard_At (1).Has_Room
          and then Orchard_At (1).Ripe = Fruit and then Stored (Apples) = Added and then Carried (1) = 0,
          "a full orchard leaves the crop on the tree when no fruit order is outstanding");
   Set_Up (With_Trees => True, With_Demand => True);
   Set_Pile_Purpose (True);
   Set_Task_Tools (True);
   Set_Site_Tools (True);
   for I in 1 .. Members loop
      Set_Job (I, Unassigned);
   end loop;
   Choose (1, Orchard, "Make this an orchard");
   Supply (Apples, 10, Added);
   Set_Reserve (Apples, 10);
   Set_Wood_Reserve (0);
   Hours := 4.0 * 24.0 + 7.0;
   Set_Job (1, Forester);
   Run (60);
   Check (Added = 10 and then Stored (Apples) = 10 and then Orchard_At (1).Young = 0,
          "spring planting respects the player's last ten apples");
   Set_Reserve (Apples, 0);
   for T in 1 .. 240 loop
      Run (1);
      exit when Status (1) = "carrying apple seed to the orchard";
   end loop;
   Check (Carrying (1) = Apples and then Carried (1) = 1 and then Stored (Apples) = 9,
          "one real apple leaves the orchard store for planting");
   Set_Job (1, Unassigned);
   Run (120);
   Check (Orchard_At (1).Young = 0 and then Stored (Apples) = 10,
          "called away with seed, the woodcutter returns the unspent apple");
   Set_Job (1, Forester);
   for T in 1 .. 240 loop
      Run (1);
      exit when Status (1) = "planting apple pips";
   end loop;
   Check (Digging (1) and then Owned_Kit (1) (Castle.Equipment.Shovel)
          and then not Owned_Kit (1) (Castle.Equipment.Axe), "planting takes a shovel and leaves the axe at home");
   declare
      Data : constant Bytes := Save;
   begin
      declare
         Bad : Bytes := Data;
      begin
         Bad (Bad'Last) := 255;
         Load (Bad, Ok);
         Check (not Ok, "a planting claim on a missing orchard is refused");
      end;
      Load (Data, Ok);
      Check (Ok and then Save = Data and then Status (1) = "planting apple pips",
             "the partly dug hole, tool and fruit survive a reload");
   end;
   declare
      Goal : constant Vec3 := Work_Spot (1);
      Offset : constant Vec3 := (1.0, 0.0, 0.0);
      Laid : Natural;
   begin
      Lay_Path (Goal - Offset, Goal + Offset, Laid);
      Run (4);
      Check (Laid > 0 and then Orchard_At (1).Young = 0 and then Stored (Apples) + Carried (1) = 10,
             "a path across the open hole takes priority and leaves the apple unspent");
      Run (360);
      Check ((for all K in 1 .. Tree_Count =>
                (Goal.X - Tree_Base (K).X) ** 2 + (Goal.Y - Tree_Base (K).Y) ** 2 >= 4.0),
             "the woodcutter finds another place clear of the new path");
   end;
   Check (Orchard_At (1).Young = 3 and then Orchard_At (1).Set_Out = 3 and then Stored (Apples) = 7,
          "three spaced saplings in the first spring, one apple used for each");
   Set_Job (1, Unassigned);
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Ok);
      Check (Ok and then Save = Data and then Orchard_At (1).Young = 3, "three young trees reload at their original ages");
   end;
   Hours := 64.0 * 24.0 + 7.0;
   Run (65);
   Hours := 90.0 * 24.0 + 7.0;
   Run (1);
   Check (Orchard_At (1).Young = 3 and then Orchard_At (1).Ripe = Fruit,
          "after one winter only the original tree bears fruit");
   Hours := 124.0 * 24.0 + 7.0;
   Run (65);
   Hours := 150.0 * 24.0 + 7.0;
   Run (1);
   Check (Orchard_At (1).Standing = 4 and then Orchard_At (1).Young = 0 and then Orchard_At (1).Ripe > Fruit,
          "the new row joins the harvest after two winters");
   Hive_Year;
   Set_Task_Tools (False);
   Apple_Only := False;
   Set_Pile_Purpose (False);
   Hive_Stores;
end Orchard_Checks;
