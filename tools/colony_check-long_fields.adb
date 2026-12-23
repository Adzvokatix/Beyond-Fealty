separate (Colony_Check)
procedure Long_Fields is
   use Castle.Actions;
   package A renames Castle.Arable;
   use type A.Strip;
   use type Interfaces.Unsigned_8;
   Added : Natural;
   Loaded : Boolean;

   procedure Start is
   begin
      Set_Up (With_Bushes => False);
      Set_Pile_Purpose (True);
      Set_Farm_Strips (True);
      Set_Field_Work (False);
      Designate_Stockpile (1, Farmstead);
   end Start;

   function Length_Order (By : Actor := The_Player) return Order is
      M : constant Menu := Menu_For (By, (A_Stockpile, 1, (22.0, 16.0, Ground_M)));
   begin
      for C of M.Items (1 .. M.N) loop
         if C.Todo.What = Set_Strip_Length then
            return C.Todo;
         end if;
      end loop;
      return (others => <>);
   end Length_Order;

   procedure Request (Longer : Boolean) is
      O : constant Order := Length_Order;
      R : Result;
   begin
      Check (O.What = Set_Strip_Length and then O.Strip_Farm = 1 and then O.Allow_Long = Longer,
             "the player can change the length offered by this farm");
      if O.What = Set_Strip_Length then
         Perform (O, R);
         Check (R.Done and then R.Count = (if Longer then 36 else 16) and then Long_Strips (1) = Longer,
                "the order confirms the new limit in metres");
         Perform (O, R);
         Check (not R.Done and then Why_Not (O, R) /= "" and then Long_Strips (1) = Longer,
                "repeating the length order cannot undo the choice");
      end if;
   end Request;

   procedure Reload (What : String) is
      Data : constant Bytes := Save;
      Before : constant A.Strip := Field_At (1, 1);
      Longer : constant Boolean := Long_Strips (1);
   begin
      Load (Data, Loaded);
      Check (Loaded and then Data (0) = 133 and then Save = Data and then Long_Strips (1) = Longer
             and then Field_At (1, 1) = Before, What);
   end Reload;

   function Separate_Strips return Boolean is
     (for all I in 1 .. 3 => A.Marked (Field_At (1, I)) and then
        (for all J in 1 .. I - 1 => not A.Overlap (Field_At (1, I), Field_At (1, J))));
begin
   Start;
   Set_Long_Strips (0, True);
   Set_Long_Strips (2, True);
   Check (not Long_Strips (0) and then not Long_Strips (2) and then not Long_Strips (1)
          and then Length_Order (1).What /= Set_Strip_Length,
          "a farm starts short and only the player can ask for longer strips");
   declare
      Old : constant Order := Length_Order;
      R : Result;
   begin
      Designate_Stockpile (1, No_Purpose);
      Perform (Old, R);
      Check (not R.Done and then not Long_Strips (1) and then Length_Order.What /= Set_Strip_Length,
             "mixed storage refuses its old farm length order");
   end;

   Start;
   Request (True);
   Expand_Farm (1);
   declare
      --  The unseeded farm ends with the flag, group count and six empty markers.
      Data : constant Bytes := Save;
      Broken : Bytes := Data;
   begin
      Load (Data, Loaded);
      Check (Loaded and then Save = Data and then Data (0) = 133 and then Data (2) = 131 and then Data (4) = 123
             and then Long_Strips (1) and then Farm_Groups (1) = 2, "a six-strip order keeps the length before seed arrives");
      Broken (Broken'Last - 7) := 2;
      Load (Broken, Loaded);
      Check (not Loaded, "a damaged length flag is rejected");
   end;

   Start;
   Supply (Vegetable_Seed, 20, Added);
   Run (40);
   declare
      Old : constant Bytes := Save;
      Broken : Bytes := Old;
   begin
      Check (Added = 20 and then Separate_Strips and then Old (0) = 123 and then
             (for all K in 1 .. 3 => Field_At (1, K).Bays <= 4),
             "an ordinary survey still fits the original save");
      Request (True);
      Run (45);
      Check (Separate_Strips and then (for some K in 1 .. 3 => Field_At (1, K).Bays > 4)
             and then Stored (Vegetable_Seed) = 20, "an idle survey can lengthen into open ground without spending seed");
      --  The last unworked strip ends with its bay count and water flag.
      Broken (Broken'Last - 1) := 5;
      Load (Broken, Loaded);
      Check (not Loaded, "an old survey cannot carry an oversized strip");
      Load (Old, Loaded);
      Check (Loaded and then Save = Old and then not Long_Strips (1), "a short survey loads with the original limit");
   end;
   Set_Field_Work (True);
   Set_Job (1, Gatherer);
   Run (650);
   declare
      Bed : constant A.Strip := Field_At (1, 1);
   begin
      Request (True);
      Run (45);
      Check (Bed.Bed.Sown = Bed.Bays and then Field_At (1, 1) = Bed and then Stored (Vegetable_Seed) + Bed.Bays = 20,
             "a short planted strip keeps its soil, dates and seed when longer grants are allowed");
   end;

   Start;
   Request (True);
   Supply (Vegetable_Seed, 20, Added);
   Run (40);
   Check (Separate_Strips and then A.Length_M (Field_At (1, 1)) = 36.0 and then A.Area (Field_At (1, 1)) = 252,
          "the meadow fits a 36 by 7 metre strip with clear balks");
   Set_Field_Work (True);
   Set_Job (1, Gatherer);
   for T in 1 .. 1_500 loop
      Run (1);
      exit when Field_At (1, 1).Bed.Turned >= 251;
   end loop;
   Check (Field_At (1, 1).Bed.Turned = 251, "one stroke remains at the far end of the seventh row");
   Reload ("a hand returns to the last metre after a reload");
   declare
      P : constant Vec3 := A.Row_Centre (Field_At (1, 1), 251);
      X : constant Integer := B (P.X);
      Y : constant Integer := B (P.Y);
      Before : constant Material := Material_At (X, Y, Ground_Row - 1);
   begin
      Run (12);
      Check (Before = Grass and then Material_At (X, Y, Ground_Row - 1) = Dirt
             and then Field_At (1, 1).Bed.Turned = 252,
             "the 252nd stroke turns actual soil at the far end");
   end;
   for T in 1 .. 800 loop
      Run (1);
      exit when Field_At (1, 1).Bed.Sown = 9;
   end loop;
   Set_Field_Work (False);
   declare
      Bed : constant A.Strip := Field_At (1, 1);
      First : constant Vec3 := A.Point (Bed, 16.0, -2.0);
      Last : constant Vec3 := A.Point (Bed, 16.0, 2.0);
      Laid : Natural;
   begin
      Request (False);
      Run (30);
      Check (Bed.Bed.Sown = 9 and then Bed.Bed.When_Sown (9) > 0 and then Stored (Vegetable_Seed) = 11
             and then Field_At (1, 1) = Bed, "limiting new grants leaves all nine sown sections in place");
      Reload ("the long crop keeps every sowing date even with long surveys off");
      declare
         Sown : constant Bytes := Save;
         Start_Hour : constant Long_Float := Hours;
      begin
         Hours := Long_Float (A.Ripe_Day (Bed.Bed.Crop, Bed.Bed.When_Sown (9))) * 24.0 + 7.0;
         Set_Field_Work (True);
         for T in 1 .. 2_500 loop
            Run (1);
            exit when Field_At (1, 1).Bed.Reaped = 251;
         end loop;
         Check (Field_At (1, 1).Bed.Reaped = 251, "a root remains in the ninth section");
         Reload ("a long harvest resumes with one metre left");
         Run (100);
         Check (Field_At (1, 1).Last_Harvest > 0 and then Stored (Vegetables) in 36 .. 54
                and then Stored (Vegetable_Seed) = 29, "nine root sections restore eighteen seed portions");
         Set_Field_Work (False);
         Hours := Start_Hour;
         Load (Sown, Loaded);
         Check (Loaded and then Save = Sown, "the standing crop still reloads before the road order");
      end;
      Lay_Path (First, Last, Laid);
      Run (40);
      Check (Laid > 0 and then A.Crosses (Bed, First, Last, 0.0)
             and then A.Marked (Field_At (1, 1)) and then Field_At (1, 1).Bays <= 4
             and then not A.Crosses (Field_At (1, 1), First, Last, 0.0) and then Stored (Vegetable_Seed) = 11,
             "a street through the ninth section displaces the crop and its replacement obeys the shorter limit");
   end;
   Set_Field_Work (True);
   Set_Pile_Purpose (False);
end Long_Fields;
