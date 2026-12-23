separate (Colony_Check)
procedure Farm_Forage is
   use Castle.Actions;
   package A renames Castle.Arable;
   use type A.Crop_Kind;
   R : Result;
   Added, Places, Planted, On_Bushes : Natural;
   Order_Size : constant := 8;
   Picked_Early : Boolean;
begin
   Set_Trees (Find'Unrestricted_Access, Shape'Unrestricted_Access);
   --  Same land, order and worker in both springs. One farm has
   --  enough seed for a strip, the other for just a single section.
   for Scarce in Boolean loop
      Set_Up (With_Bushes => True, With_Vegetables => True, With_Trees => True, With_Demand => True);
      for I in 1 .. Members loop
         Set_Job (I, Unassigned);
      end loop;
      Set_Reserve (Vegetables, 0);
      Set_Field_Work (True);
      Set_Pile_Purpose (True);
      Hours := 60.0 * 24.0 + 7.0;
      Run (1);
      Perform ((What => Designate_Stockpile, By => The_Player, Yard => 1, As_What => Farmstead), R);
      Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Places);
      Supply (Vegetable_Seed, (if Scarce then 1 else 4), Added);
      Set_Job (1, Gatherer);
      Run (900);
      Planted := Field_At (1, 1).Bed.Sown;
      Check (R.Done and then Places > 0 and then Field_At (1, 1).Bed.Crop = A.Roots
             and then Planted = (if Scarce then 1 else Field_At (1, 1).Bays)
             and then Vegetables_Pulled = 0 and then Stored (Vegetables) = 0,
             "on the second spring the grower plants only the sections that have seed");

      Hours := 75.0 * 24.0 + 7.0;
      Set_Reserve (Vegetables, Order_Size);
      On_Bushes := Berries_Left;
      Picked_Early := False;
      for T in 1 .. 1_200 loop
         Run (1);
         if Field_At (1, 1).Last_Harvest = 0 and then Vegetables_Pulled > 0 then
            Picked_Early := True;
         end if;
      end loop;
      Check (Field_At (1, 1).Last_Harvest = 75 and then Stored (Vegetable_Seed) = Added + Planted
             and then Stored (Vegetables) in Vegetables_Pulled + 4 * Planted .. Vegetables_Pulled + 6 * Planted,
             "every vegetable in storage came from a ripe section or a wild plant");
      Check (not Picked_Early and then Stored (Vegetables) >= Order_Size and then not Asked_For (Vegetables)
             and then On_Bushes > 0 and then Berries_Left = On_Bushes
             and then (if Scarce then Vegetables_Pulled > 0 else Vegetables_Pulled = 0),
             (if Scarce then "a short crop sends the hand to reachable wild roots until the order is met"
              else "a full crop covers the same order without touching the wild roots"));
      if not Scarce then
         --  Fruit still has its own order when the root store is full.
         Hours := 90.0 * 24.0 + 7.0;
         Set_Reserve (Apples, 10);
         Run (900);
         Check (Stored (Apples) >= 10 and then Vegetables_Pulled = 0 and then Stored (Berries) = 0,
                "the autumn apple order keeps picking separate from routine wild gathering");
      end if;
   end loop;
end Farm_Forage;
