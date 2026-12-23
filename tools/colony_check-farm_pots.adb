separate (Colony_Check)
procedure Farm_Pots is
   use Castle.Actions;
   R : Result;
   Added : Natural;
   Ok : Boolean;
   Grain_N : constant := 90;

   --  Put two pots' worth of vegetables beside enough grain to send
   --  the cook back three times. A mixed pot needs a single basket.
   procedure Start (Day : Positive; Use_Farm : Boolean := True) is
   begin
      Set_Up (With_Bushes => False, With_Demand => True);
      for I in 1 .. Members loop
         Set_Job (I, Unassigned);
      end loop;
      Set_Pile_Purpose (True);
      Set_Field_Work (True);
      Set_Farm_Pots (Use_Farm);
      Set_Winter_Store (10);
      Hours := Long_Float (Day) * 24.0 + 7.0;
      Run (1);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => 1, As_What => Farmstead), R);
      Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Added);
      Zone_Camp ((30.0, 24.0, Ground_M), Ok);
      Build_Camp_Now;
      Supply (Seed_Grain, 8, Added);
      Supply (Grain, Grain_N, Added);
      Supply (Vegetables, 240, Added);
      Supply (Wood, 8, Added);
      Check (R.Done and Ok and Stored (Grain) = Grain_N and Stored (Vegetables) = 240,
             "a farm and a full basket of roots for the cook");
      Set_Job (2, Cook);
   end Start;

   procedure First_Load is
   begin
      for J in 1 .. 240 loop
         Run (1);
         exit when Carrying (2) in Vegetables | Grain;
      end loop;
   end First_Load;
begin
   Start (40);
   First_Load;
   Check (Winter_Held (Grain) = Grain_N and then Carrying (2) = Vegetables,
          "leave the grain ordered for winter untouched in autumn");
   Start (46, Use_Farm => False);
   First_Load;
   Check (Winter_Held (Grain) = 0 and then Carrying (2) = Vegetables,
          "replay the former winter pot with roots first");
   Start (46);
   First_Load;
   Check (Winter_Held (Grain) = 0 and then Carrying (2) = Grain and then Carried (2) = Carry_Limit (Grain),
          "one basket of the released grain starts the winter pot");
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Ok);
      Check (Ok and then Save = Data, "food grain on the way to the pot survives a restart");
   end;
   for J in 1 .. 600 loop
      Run (1);
      exit when Cooked > 0;
   end loop;
   Check (Cooked > 0 and then Put_In_Pot (Grain) = Carry_Limit (Grain) and then Put_In_Pot (Vegetables) > 0
          and then Stored (Grain) + Put_In_Pot (Grain) = Grain_N and then Stored (Seed_Grain) = 8,
          "finish with roots and leave both the next baskets and all sowing seed");
end Farm_Pots;
