separate (Colony_Check)
procedure Harvest_Uses is
   --  Spring_Orders has just planted grain. Give a builder everything
   --  except the last sheaf for one roof, then let the farm supply it.
   package A renames Castle.Arable;
   use type A.Crop_Kind;
   S : constant A.Strip := Field_At (1, 1);
   Places, Added : Natural;
   Ok : Boolean;
   Hauled, Thatched, Carried_Grain : Boolean := False;
   Ready : constant Natural := A.Ripe_Day (A.Corn, S.Bed.When_Sown (1));
begin
   Set_Job (1, Unassigned);
   Build_Paths_Now;
   Zone_Stockpile (31.0, 15.0, 36.0, 17.0, Places);
   Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Places);
   Build_Paths_Now;
   Zone_Housing (44.6, 22.0, 55.0, 34.0, Places);
   Run (3);
   Check (House_Count = 1 and then Places > 0 and then Field_At (1, 1).Bed.Crop = A.Corn,
          "one house beside the standing spring grain");
   if House_Count /= 1 then
      return;
   end if;
   declare
      Need : constant Per_Kind := House_At (1).Takes;
   begin
      Supply (Wood, Need (Wood), Added);
      Check (Added = Need (Wood), "timber for the house comes from a mixed store");
      Supply (Straw, Need (Straw) - 1, Added);
      Set_Job (3, Forester);
      for T in 1 .. 12_000 loop
         Run (1);
         exit when House_At (1).Waits = For_Straw and then Stored (Straw) = 0;
      end loop;
      Check (House_At (1).Phase = Roofing and then House_At (1).Got (Straw) + 1 = Need (Straw)
             and then Stored (Straw) = 0 and then Stored (Grain) = 0 and then Hours < Long_Float (Ready) * 24.0,
             "the thatcher waits for the last sheaf before the grain ripens");
      Set_Job (3, Unassigned);
      Hours := Long_Float (Ready) * 24.0 + 7.0;
      Set_Job (1, Gatherer);
      for T in 1 .. 1_200 loop
         Run (1);
         exit when Field_At (1, 1).Last_Harvest = Ready and then Stored (Seed_Grain) = 12
           and then Stored (Straw) >= 3 * S.Bays and then Carried (1) = 0;
      end loop;
      Set_Job (1, Unassigned);
      declare
         Corn : constant Natural := Stored (Grain);
         Sheaves : constant Natural := Stored (Straw);
      begin
         Check (Corn in 18 * S.Bays .. 30 * S.Bays and then Sheaves > 0 and then Stored (Seed_Grain) = 12
                and then Zone_At (1).Holds (Grain) = Corn and then Zone_At (1).Holds (Straw) = Sheaves,
                "the grower deposits grain and straw at the farm before either is used");
         Zone_Camp ((30.0, 24.0, Ground_M), Ok);
         Build_Camp_Now;
         Supply (Wood, 8, Added);
         Set_Job (2, Cook);
         Set_Job (3, Forester);
         for T in 1 .. 1_800 loop
            Run (1);
            Carried_Grain := Carried_Grain or else Carrying (2) = Grain;
            Hauled := Hauled or else Carrying (3) = Straw;
            Thatched := Thatched or else Ada.Strings.Fixed.Index (Status (3), "thatching ") > 0;
            exit when Cooked > 0 and then Put_In_Pot (Grain) = Corn and then House_At (1).Phase = Standing;
         end loop;
         Check (Ok and then Carried_Grain and then Cooked > 0 and then Put_In_Pot (Grain) = Corn
                and then Stored (Grain) = 0 and then Stored (Seed_Grain) = 12,
                "the cook fetches the harvested grain and leaves next year's seed alone");
         Check (Hauled and then Thatched and then House_At (1).Phase = Standing
                and then House_At (1).Got (Straw) = Need (Straw) and then Stored (Straw) + 1 = Sheaves,
                "one farm sheaf travels to the roof and finishes it");
      end;
   end;
end Harvest_Uses;
