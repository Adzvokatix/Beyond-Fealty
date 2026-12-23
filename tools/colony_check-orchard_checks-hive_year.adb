with Castle.Poses;
separate (Colony_Check.Orchard_Checks)
procedure Hive_Year is
   package P renames Castle.Poses;
   use type P.Hive_Work;
   use type Interfaces.Unsigned_8;
   N : Natural;
   Loaded : Boolean;

   procedure Order (On : Boolean) is
      Menu_At : constant Menu := Menu_For (The_Player, (Kind => A_Stockpile, Index => 1, Point => (22.0, 16.0, Ground_M)));
   begin
      for Item of Menu_At.Items (1 .. Menu_At.N) loop
         if Item.Todo.What = Keep_Bees and then Item.Todo.Install = On then
            Perform (Item.Todo, R);
            Check (R.Done and then Apiary_At (1).Ordered = On, "order a bench from the orchard menu or lift it");
            return;
         end if;
      end loop;
      Check (False, "no apiary order on the orchard menu");
   end Order;

   procedure Replay (Label : String) is
      Blob : constant Bytes := Save;
   begin
      Load (Blob, Loaded);
      Check (Loaded and then Blob (Blob'First) = 130 and then Save = Blob, Label & " saves exactly");
   end Replay;

   procedure Until_Action (Act : P.Hive_Work) is
   begin
      for T in 1 .. 240 loop
         Run (1);
         exit when Hive_Action (1) = Act;
      end loop;
      Check (Hive_Action (1) = Act, Act'Image & " at the orchard with one keeper (" & Apiary_Needs (1) & ")");
   end Until_Action;
begin
   Set_Up (With_Trees => True, With_Demand => True, With_Skills => True, With_Bushes => False);
   Set_Pile_Purpose (True);
   Set_Task_Tools (True);
   Set_Site_Tools (True);
   for I in 1 .. Members loop
      Set_Job (I, Unassigned);
   end loop;
   Hours := 12.0 * 24.0 + 7.0;
   Choose (1, Orchard, "Make this an orchard");
   Order (True);
   Run (2);
   Replay ("a bench ordered before timber arrives");
   Zone_Stockpile (26.0, 15.0, 30.0, 17.0, N);
   Supply (Wood, 1, N);
   Supply (Straw, 4, N);
   Set_Wood_Reserve (0);
   Set_Skill (1, Gathering, 0.10);
   Set_Job (1, Gatherer);
   Set_Job (2, Forester);
   for T in 1 .. 300 loop
      Run (1);
      exit when Apiary_At (1).Raising > 0.0;
   end loop;
   Check (Apiary_At (1).Raising > 0.0 and then Owned_Kit (2) (Castle.Equipment.Builders_Roll)
          and then not Owned_Kit (2) (Castle.Equipment.Axe), "a woodworker builds the bench with a mallet");
   Replay ("a partly raised bench");
   Run (25);
   Check (Apiary_At (1).Built and then Stored (Wood) = 0 and then Stored (Straw) = 4
          and then Apiary_At (1).Skeps = 0, "one log spent and the novice leaves the straw alone");
   Set_Job (2, Unassigned);
   Set_Skill (1, Gathering, 0.65);
   Until_Action (P.Bind_Skep);
   Replay ("a skep partly bound");
   Set_Job (1, Unassigned);
   Run (60);
   Check (Stored (Straw) = 4 and then Apiary_At (1).Skeps = 0, "an interruption returns both unbound sheaves");
   Set_Job (1, Gatherer);
   Until_Action (P.Carry_Skep);
   Replay ("an empty skep on the walk to the branch");
   Check (Apiary_At (1).Missing = 1 and then Apiary_At (1).Swarm, "an empty place while its skep is carried");
   Until_Action (P.Catch_Swarm);
   Replay ("a swarm being caught");
   Set_Job (1, Unassigned);
   Run (4);
   Check (Apiary_At (1).Occupied = 0 and then Apiary_At (1).Skeps = 1 and then Stored (Honey) + Stored (Wax) = 0,
          "a keeper called away before installation leaves no honey");
   Set_Job (1, Gatherer);
   Until_Action (P.Check_Comb);
   Replay ("the keeper is settling the swarm");
   declare
      Before : constant Bytes := Save;
      Bad : Bytes := Before;
   begin
      --  The last two bytes of each keeper's record name the tree.
      --  Leave the unassigned hands' two-byte records after it alone.
      Bad (Bad'Last - 2 * (Members - 1)) := 255;
      Load (Bad, Loaded);
      Check (not Loaded, "a swarm from a missing tree is refused");
      Load (Before, Loaded);
      Check (Loaded and then Save = Before, "the undamaged swarm can still be settled");

      --  Block the second output between pickup and delivery. Neither
      --  the swarm nor its honey should be consumed by this attempt.
      Supply (Wax, Cell_Count * Cell_Limit (Wax), N);
      Run (45);
      Check (N > 0 and then Stored (Wax) = N and then Stored (Honey) = 0 and then Apiary_At (1).Occupied = 0,
             "a full orchard takes neither product and leaves the tree unclaimed");
      Replay ("a full orchard with an open bench");
      Load (Before, Loaded);
      Check (Loaded and then Save = Before, "the original delivery resumes with two open places");
   end;
   Run (90);
   Check (Apiary_At (1).Occupied = 1 and then Apiary_At (1).Skeps = 2 and then Stored (Straw) = 0
          and then Stored (Honey) = 1 and then Stored (Wax) = 1, "one tree has one swarm even with two skeps");
   Hours := 29.0 * 24.0 + 8.0;
   Until_Action (P.Cut_Comb);
   Replay ("a keeper cutting comb");
   Run (80);
   Check (Stored (Honey) = 3 and then Stored (Wax) = 2 and then Apiary_At (1).Cut = 1, "one summer cut per live skep");
   Hours := 51.0 * 24.0 + 10.0;
   Run (120);
   Check (Stored (Honey) = 3 and then Stored (Wax) = 2 and then not Apiary_At (1).Flying, "winter bees keep their stores");
   Hours := 72.0 * 24.0 + 7.0;
   Run (140);
   Check (Apiary_At (1).Occupied = 2 and then Apiary_At (1).Cut = 0
          and then Stored (Honey) = 4 and then Stored (Wax) = 3, "a second spring fills the empty skep");
   Replay ("both colonies on the bench");
   Order (False);
   Choose (1, No_Purpose, "Restore mixed storage");
   Check (Stored (Honey) = 4 and then Stored (Wax) = 3 and then not Apiary_At (1).Ordered,
          "mixed storage keeps the harvested honey and wax");
   Replay ("the tree is still recorded after the orchard has gone");
end Hive_Year;
