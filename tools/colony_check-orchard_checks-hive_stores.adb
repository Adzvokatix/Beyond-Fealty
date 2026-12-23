separate (Colony_Check.Orchard_Checks)
procedure Hive_Stores is
   package G renames Castle.Goods;
   package EQ renames Castle.Equipment;
   use type G.Keeping;
   use type EQ.Ingredient;
   use type Interfaces.Unsigned_8;
   N : Natural;
   Loaded : Boolean;

   procedure Replay (Message : String) is
      Data : constant Bytes := Save;
   begin
      Load (Data, Loaded);
      Check (Data (Data'First) = 130 and then Loaded and then Save = Data, Message);
   end Replay;
begin
   Set_Up (With_Bushes => False, With_Demand => True);
   Set_Pile_Purpose (True);
   Check ((for all K in Hive_Goods =>
             G.Accepts (Orchard, K) and then G.Accepts (No_Purpose, K)
             and then not G.Accepts (Lumber_Yard, K) and then not G.Accepts (Farmstead, K)
             and then G.Kept (K) = G.House and then G.Own_Look (K)
             and then Cell_Limit (K) = 4 * Carry_Limit (K)),
          "honey and wax belong in orchards, mixed piles and the storehouse");
   declare
      Old : constant Bytes := Save;
   begin
      Set_Reserve (Honey, 2);
      Want (Wax, 3);
      Replay ("orders alone keep both new kinds in the save");
      Check (Reserve_Of (Honey) = 2 and then Wanted_Of (Wax) = 3, "both orders survive a reload");
      Load (Old, Loaded);
      Check (Loaded and then Old (Old'First) /= 130 and then Save = Old
             and then Reserve_Of (Honey) = 0 and then Wanted_Of (Wax) = 0,
             "loading an older settlement clears both orders without growing the save");
   end;
   Choose (1, Orchard, "Make this an orchard");
   for K in Hive_Goods loop
      Supply (K, Cell_Limit (K) + 1, N);
      Check (N = Cell_Limit (K) + 1 and then Zone_At (1).Holds (K) = N
             and then (for some C in 1 .. Cell_Count =>
                         Cell_At (C).Kind = K and then Cell_At (C).Count = Cell_Limit (K)),
             Name (K) & " fills one orchard place and starts the next");
   end loop;
   Choose (1, No_Purpose, "Restore mixed storage");
   Supply (Hay, 2, N);
   Replay ("mixed stores keep both hive goods and hay after the orchard goes");
   Check (Stored (Honey) = 25 and then Stored (Wax) = 33 and then Stored (Hay) = 2,
          "each store has its own count");

   Set_Up (With_Bushes => False);
   Hours := 16.0 * 24.0 + 7.0;
   Zone_Camp ((30.0, 24.0, Ground_M), Loaded);
   Set_Winter_Store (0);
   Supply (Wood, 6, N);
   Supply (Honey, 3, N);
   Supply (Wax, 8, N);
   Set_Reserve (Honey, 2);
   Set_Job (1, Cook);
   Run (90);
   Check (Loaded and then Cooked = 0 and then Food_Days = 0.0 and then Stored (Honey) = 3 and then Stored (Wax) = 8,
          "honey and wax alone cannot supply meals");
   Supply (Grain, 20, N);
   for T in 1 .. 300 loop
      Run (1);
      exit when Carrying (1) = Honey or else Cooked > 0;
   end loop;
   Check (Carrying (1) = Honey and then Carried (1) = 1 and then Kitchen_And_Kit (1).Food = EQ.Honey
          and then Stored (Honey) = 2 and then Put_In_Pot (Honey) = 0 and then Put_In_Pot (Grain) = 20,
          "the cook takes one spare jar for a grain pot");
   Replay ("the jar is still in hand on reload");
   for T in 1 .. 120 loop
      Run (1);
      exit when Put_In_Pot (Honey) > 0 or else Cooked > 0;
   end loop;
   Replay ("the unfinished batch remembers its honey");
   Run (120);
   Check (Cooked = Natural (Float'Floor (Float (20 * Stew_Food (Grain)) * Pot_Yield_Of (1) + 0.5)) + Honey_Bonus
          and then Put_In_Pot (Honey) = 1 and then Stored (Honey) = 2 and then Stored (Wax) = 8
          and then Put_In_Pot (Wax) = 0 and then Eaten_Raw (Wax) = 0,
          "honey improves the cooked batch once and wax stays in storage");
   Set_Pile_Purpose (False);
end Hive_Stores;
