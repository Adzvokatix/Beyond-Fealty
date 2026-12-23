separate (Colony_Check)
procedure Winter_Hunt is
   package EQ renames Castle.Equipment;
   Ok : Boolean;
   Placed, Full : Natural := 0;

   function Waiting return Boolean is
     (Ada.Strings.Fixed.Index (Status (2), "saving deer") /= 0);

   procedure Expect_Hunt (Why : String) is
      Armed : Boolean := False;
   begin
      Full := 0;
      for T in 1 .. 480 loop
         Run (1);
         Armed := Armed or else Owned_Kit (2) (EQ.Bow);
         for K in 1 .. Carcass_Count loop
            if Carcass_Used (K) then
               Full := Deer_Lb (Carcass_At (K).Class);
            end if;
         end loop;
         exit when Deer_Unsalted + Deer_Salted > 0;
      end loop;
      Check (Armed and then Full > 0 and then Deer_Unsalted + Deer_Salted = 1, Why);
   end Expect_Hunt;
begin
   Set_Up (With_Curing => True, With_Needs => True, With_Demand => True);
   Hours := 16.0 * 24.0 + 7.0;
   Set_Cart_Salt (0);
   Set_Task_Tools (True);
   Set_Winter_Store (2);
   Set_Reserve (Meat, 20);
   Zone_Camp ((30.0, 24.0, Ground_M), Ok);
   Set_Job (1, Cook);
   Supply (Meat, 100, Placed);
   Set_Job (2, Hunter);
   Run (1);
   Check (Owned_Kit (2) (EQ.Bow) and then Ada.Strings.Fixed.Index (Status (2), "returning bow") /= 0,
          "a hunter with enough meat walks the bow back to its rack");
   Run (109);
   Check (Ok and then Placed = 100 and then Food_Days in 3.0 .. 4.0 and then Asked_For (Meat)
          and then Waiting and then not Owned_Kit (2) (EQ.Bow) and then not Claimed_Kit (2) (EQ.Bow)
          and then Deer_Unsalted = 0 and then Meat_Lost = 0,
          "the winter target is met without taking another unsalted deer or keeping the bow");
   declare
      Data : constant Bytes := Save;
      Saved_Hour : constant Long_Float := Hours;
   begin
      Load (Data, Ok);
      Check (Ok and then Data = Save and then Waiting, "a reload keeps the hunter waiting without salt");
      Set_Reserve (Meat, 100);
      Expect_Hunt ("a direct meat order takes priority over saving the herd");
      Hours := Saved_Hour;
      Load (Data, Ok);
      Set_Winter_Store (4);
      Expect_Hunt ("when food falls below the requested days the hunter reclaims a bow");
      Hours := Saved_Hour;
      Load (Data, Ok);
      Set_Winter_Store (4);
      Stoke (12.0);
      Expect_Hunt ("a lit kitchen can ask for an extra share of an unsalted kill");
      Check (Fresh_Meat.Stored + Fresh_Meat.Carried = Full / Fresh_Div + 10
             and then Meat_Lost + Fresh_Meat.Stored + Fresh_Meat.Carried = Full,
             "the mixed pot gets ten more pounds with each pound accounted for");
      Hours := Saved_Hour;
      Load (Data, Ok);
      Set_Winter_Store (4);
      Stoke (12.0);
      Set_Job (1, Unassigned);
      Set_Reserve (Meat, 140);
      Expect_Hunt ("an explicit meat order can still be filled without a cook");
      Check (Meat_Lost = Full - Full / Fresh_Div, "a fire alone cannot use a second share");
      Hours := Saved_Hour;
      Load (Data, Ok);
      Supply (Salt, 12, Placed);
      Expect_Hunt ("a salt delivery lets the hunter fill the extra days");
      Check (Deer_Salted = 1 and then Meat_Lost = 0, "the hunter salts this carcass");
   end;

   --  Six consignments of 20 + 20 + 11 leave less than the next
   --  smallest cut in each 60 lb barrel. Finish with one large delivery.
   declare
      Pile, Places : Natural;
      function Held (Amount : Natural) return Natural is
         N : Natural := 0;
      begin
         for K in 1 .. Cell_Count loop
            declare
               C : constant Cell_View := Cell_At (K);
            begin
               if C.Fit = Meat_Barrel and then C.Made and then C.Count = Amount then
                  N := N + 1;
               end if;
            end;
         end loop;
         return N;
      end Held;
      procedure Deliver (Lb, Count, Amount : Positive) is
      begin
         Supply (Meat, Lb, Placed);
         for T in 1 .. 600 loop
            Run (1);
            exit when Held (Amount) = Count;
         end loop;
      end Deliver;
   begin
      Set_Up (With_Stockpile => False, With_Bushes => False, With_Curing => True, With_Demand => True);
      Set_Box_Place (True);
      Set_Yard_Box (True);
      Set_Storehouse (True);
      Set_Store_Size (48, 32, 6);
      Run (1);
      Hours := 17.0 * 24.0 + 7.5;
      Run (2);
      Zone_Stockpile (22.0, 13.0, 32.0, 17.0, Pile);
      Place_Box (Stockyard_Box, (40.1, 42.3, Ground_M), 0, Places);
      Build_Homes_Now;
      Set_Job (3, Forester);
      Set_Job (5, Porter);
      Supply (Wood, 40, Placed);
      for T in 1 .. 6_000 loop
         Run (1);
         exit when Held (0) = 6;
      end loop;
      for J in 1 .. 6 loop
         Deliver (51, J, 51);
      end loop;
      Check (Held (51) = 6 and then Stored (Meat) = 306,
             "the stockman leaves nine pounds of space in each of six barrels");
      Deliver (54, 6, Barrel_Meat_Lb);
      Check (Placed = 54 and then Held (Barrel_Meat_Lb) = 6 and then Stored (Meat) = 360,
             "one 54 lb delivery fills the six gaps without carrying the same cut back to the yard");
   end;
end Winter_Hunt;
