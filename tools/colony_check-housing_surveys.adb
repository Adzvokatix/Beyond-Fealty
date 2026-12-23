separate (Colony_Check)
procedure Housing_Surveys is
   function Point (X, Y : Float) return Vec3 is ((X, Y, Ground_M));

   --  Compare the whole settlement with the player's click. Adding up the
   --  lots on the two proposed rows would count joined ground twice.
   procedure Try_Pull (What : String; A, Z : Vec3; Rows : Pull_Rows; Expected : Natural) is
      Before : constant Bytes := Save;
      Prior : constant Housing_Outlook := Housing_Now;
      Refusal : constant String := Pull_Refusal;
      Workshop : constant Natural := Carpenter_House;
      Version : constant Natural := Zones_Version;
      Plan : constant Housing_Survey := Survey_Housing (Pull_Line (A, Z), Rows);
      R : Castle.Actions.Result;
   begin
      Check (Save = Before and then Housing_Now = Prior and then Carpenter_House = Workshop
             and then Pull_Refusal = Refusal and then Zones_Version = Version, What & " leaves the colony unchanged");
      Castle.Actions.Perform ((What => Castle.Actions.Pull_Housing, By => The_Player,
                               Begun => A, Pulled_To => Z, Rows => Rows), R);
      declare
         Now : constant Housing_Outlook := Housing_Now;
      begin
         Check (Plan.Ready = R.Done and then R.Done = (Expected > 0) and then Pull_Rows_Zoned = Expected
                and then (if R.Done then Plan.Rows = Expected and then Plan.Prior = Prior.Plots
                             and then Plan.Outlook = Now and then R.Count <= Now.Plots
                             and then (if Prior.Plots = 0 then R.Count = Now.Plots)
                             and then (for all K in 1 .. Lot_Count => Plan.Homes (K).Walls = Lot_Drawn_At (K))
                          else Save = Before and then Now = Prior)
                and then Now.Waiting = Homes_Needed and then Now.Plots = Lot_Count
                and then Now.Missing = Integer'Max (0, Now.Waiting - Now.Under_Way - Lot_Count),
                What & " matches the order (forecast" & Plan.Outlook.Plots'Image
                & " plots, laid out" & Lot_Count'Image & ", still need" & Now.Missing'Image & ")");
      end;
   end Try_Pull;

   procedure Check_Sheet (Z : Natural) is
      use Castle.Views;
      V : constant Housing_Outlook := Housing_Now;
   begin
      if Z = 0 then
         Check (False, "missing housing inspector");
         return;
      end if;
      declare
         S : constant Sheet := Known_Only (Castle.Views.Zone (Z));
      begin
         Check (S.Lost = 0 and then Value_Of (S, "Town housing") = Img (V.Waiting) & " households waiting"
                and then Value_Of (S, "Town plans") =
                  Img (V.Under_Way) & (if V.Under_Way = 1 then " place" else " places") & " under way, "
                  & Img (V.Plots) & (if V.Plots = 1 then " plot left" else " plots left")
                and then Value_Of (S, "Need plots") = Img (V.Missing) & " households. Add a row by a path"
                and then Row_Named (S, "Housing limit") = 0,
                "the housing inspector shows the whole town's shortfall and what to do");
      end;
   end Check_Sheet;
begin
   Put_Line ("housing surveys");
   Set_Up (With_Stockpile => False, With_Bushes => False, With_Families => True);
   Check (Homeless = Retinue_Size and then Housing_Now.Waiting = Arrivals + 2
          and then Housing_Now.Missing = Arrivals + 2 and then Housing_Now.Under_Way = 0
          and then not Housing_Now.At_Limit, "27 people arrive needing 15 homes");
   Try_Pull ("a three metre frontage", Point (30.0, 20.0), Point (33.0, 20.5), Side_Begun, 1);
   Check (Lot_Count = 0 and then Room_Short, "the strip is legal but too short for a hovel");
   Try_Pull ("housing on both sides", Point (22.0, 18.5), Point (38.0, 18.6), Both_Sides, 2);
   Check (Lot_Count > 0, "the longer street now has room for homes");
   Try_Pull ("a turn through unused housing", Point (30.0, 17.5), Point (30.05, 30.2), Both_Sides, 2);
   Check (Pull_Gave_Way > 0, "the new path reclaimed part of the old frontage");
   declare
      Unstarted : constant Housing_Outlook := Housing_Now;
   begin
      Advance (Tick_S, Hours);
      Check (House_Count > 0 and then Housing_Now.Under_Way = House_Count
             and then Housing_Now.Plots + House_Count = Unstarted.Plots
             and then Housing_Now.Waiting = Unstarted.Waiting and then Housing_Now.Missing = Unstarted.Missing,
             "starting homes moves plots into work without counting them twice");
      Check_Sheet (Zone_On (29.0, 14.0));
      Build_Homes_Now;
      Check (Housing_Now.Under_Way = 0 and then Housing_Now.Waiting + House_Count = Unstarted.Waiting
             and then Housing_Now.Missing = Unstarted.Missing,
             "each finished home takes one household off the waiting list");
   end;

   Set_Up (With_Stockpile => False, With_Bushes => False, With_Labour => True);
   Set_House_Turn (True);
   Try_Pull ("a diagonal street", Point (8.0, 30.0), Point (30.2, 51.9), Both_Sides, 2);
   Try_Pull ("continuing both diagonal rows", Point (30.0, 52.0), Point (40.1, 61.9), Both_Sides, 2);
   Check (Housing_Joined = 1 and then Zone_Count = 2 and then (for some K in 1 .. Lot_Count => Lot_Turn (K) /= 0),
          "each extension joins the row on its side, with the houses turned to the street");
   Try_Pull ("an unfinished gesture", Point (40.0, 50.0), Point (40.1, 50.1), Side_Begun, 0);
   Set_House_Turn (False);

   --  The inside of the square's southern lane is already the camp.
   --  Accept only the outer frontage, then protect the new residents.
   Reset;
   Set_Labour (False);
   Set_Path_Level (True);
   Meadow;
   Place_Square (Point (32.1, 32.2), 0, 6, 42);
   Index_All;
   Try_Pull ("both rows along the square", Point (26.5, 26.75), Point (37.5, 26.75), Both_Sides, 1);
   Check (Camp_Is_Square and then Zone_On (32.0, 29.75) = Camp_Zone
          and then Zone_On (32.0, 23.75) > 0 and then Zone_On (32.0, 23.75) /= Camp_Zone
          and then Pull_Path_M = 0.0 and then Lot_Count > 0, "only the outer row takes homes");
   Build_Homes_Now;
   if House_Count > 0 then
      declare
         H : constant House_View := House_At (1);
         X : constant Float := (H.Corner (1).X + H.Corner (3).X) * 0.5;
         Before : constant Bytes := Save;
      begin
         for Attempt in 1 .. 2 loop
            Try_Pull ("crossing an occupied lot, attempt" & Attempt'Image,
                      Point (X, 26.75), Point (X, 13.0), Both_Sides, 0);
            Check (Pull_Refusal = "a hovel's lot is in the way of its path"
                   and then H.Owner > 0 and then Home_Of (H.Owner) = 1 and then Save = Before,
                   "the occupied hovel blocks the path without changing the settlement");
         end loop;
      end;
   else
      Check (False, "a completed home beside the square");
   end if;

   --  Joining a craft strip to a home can supply the carpenter's
   --  workshop immediately, changing the first design still to fit.
   Set_Up (With_Stockpile => False, With_Bushes => False, With_Labour => True);
   Try_Pull ("the first cottage", Point (16.0, 18.5), Point (26.0, 18.6), Side_Begun, 1);
   Build_Homes_Now;
   Try_Pull ("an empty craft strip", Point (36.0, 18.5), Point (46.0, 18.6), Side_Begun, 1);
   Set_Craft_Quarter (2, True);
   Check (House_Count = 1 and then Craft_Quarter (2) and then Carpenter_House = 0,
          "the separate craft quarter has no host");
   Try_Pull ("bridging the cottage and the workshop", Point (26.0, 18.5), Point (36.0, 18.6), Side_Begun, 1);
   Check (Zone_Count = 1 and then Carpenter_House = 1 and then Craft_Quarter (1),
          "the original cottage can now host the workshop");
end Housing_Surveys;
