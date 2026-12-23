with Castle.Font;

separate (Colony_Check)
procedure Expand_Fields is
   use Castle.Actions;
   package A renames Castle.Arable;
   package Views renames Castle.Views;
   use type A.Strip;
   use type A.Plan;
   use type Interfaces.Unsigned_8;
   Added, Places : Natural;
   Loaded : Boolean;
   function Survey return A.Lands is ([for K in A.Number => Field_At (1, K)]);

   function Grow (By : Actor := The_Player) return Choice is
      M : constant Menu := Menu_For (By, (A_Stockpile, 1, (22.0, 16.0, Ground_M)));
   begin
      for K in 1 .. M.N loop
         if M.Items (K).Todo.What = More_Strips then
            return M.Items (K);
         end if;
      end loop;
      return (others => <>);
   end Grow;

   procedure Request (Limit : Positive) is
      C : constant Choice := Grow;
      R : Result;
   begin
      Check (C.Todo.What = More_Strips and then Str (C.Label) = "Survey up to " & Img (Limit) & " strips",
             "the farm menu offers a survey of up to" & Limit'Image & " strips");
      Perform (C.Todo, R);
      Check (R.Done and then R.Count = Limit and then Farm_Groups (1) * A.Strips_Per_Group = Limit,
             "the survey order confirms the new limit without promising open ground");
      Perform (C.Todo, R);
      Check (not R.Done and then Why_Not (C.Todo, R) /= "" and then Farm_Groups (1) * A.Strips_Per_Group = Limit,
             "repeating a stale survey cannot increase the advertised limit");
   end Request;

   procedure Start is
   begin
      Set_Up (With_Bushes => False);
      Set_Pile_Purpose (True);
      Set_Field_Work (False);
      Designate_Stockpile (1, Farmstead);
   end Start;

   procedure Ring (M : Material) is
   begin
      Fill (19.0, 13.0, 27.0, 14.0, Ground_Row, Ground_Row + 11, M);
      Fill (19.0, 18.0, 27.0, 19.0, Ground_Row, Ground_Row + 11, M);
      Fill (19.0, 14.0, 20.0, 18.0, Ground_Row, Ground_Row + 11, M);
      Fill (26.0, 14.0, 27.0, 18.0, Ground_Row, Ground_Row + 11, M);
   end Ring;
begin
   Start;
   Expand_Farm (0);
   Expand_Farm (2);
   Check (Farm_Groups (0) = 0 and then Farm_Groups (2) = 0 and then Farm_Groups (1) = 1,
          "only an active farm can ask for more land");
   Check (Grow (1).Todo.What /= More_Strips, "only the player can request a survey");
   Set_Farm_Strips (False);
   Check (Grow.Todo.What /= More_Strips, "disabled surveys leave no menu action");
   Set_Farm_Strips (True);
   Request (6);
   Check (Views.Value_Of (Views.Zone (1), "Fields") = "Waiting for seed", "the sheet explains a missing seed delivery");
   declare
      --  Without seed there are six absent strips at the end of this
      --  save. Their one-byte markers immediately follow the group count.
      Data : constant Bytes := Save;
      Broken : Bytes := Data;
   begin
      Load (Data, Loaded);
      Check (Loaded and then Data (0) = 131 and then Data (2) = 123 and then Save = Data
             and then Farm_Groups (1) = 2 and then Data (Data'Last - 6) = 2,
             "an expansion ordered before the first sack survives a save");
      for Groups in 0 .. 4 loop
         if Groups not in A.Group_Count then
            Broken (Data'Last - 6) := Interfaces.Unsigned_8 (Groups);
            Load (Broken, Loaded);
            Check (not Loaded, "reject invalid farm group count" & Groups'Image);
         end if;
      end loop;
   end;

   Start;
   Ring (Dirt);
   Supply (Vegetable_Seed, 20, Added);
   Expand_Farm (1);
   Run (35);
   Check (Farm_Groups (1) = 2 and then (for all S of Survey => not A.Marked (S))
          and then Stored (Vegetable_Seed) = 20, "no land is offered beyond a closed bank");
   Check (Views.Value_Of (Views.Zone (1), "Survey") = "0 of 6 strips"
          and then Views.Value_Of (Views.Zone (1), "Fields") = "Looking for open ground",
          "a boxed-in farm shows actual progress and the missing ground");
   Ring (Air);
   Run (440);
   Check ((for all K in A.Number => A.Marked (Field_At (1, K)) = (K <= 6)),
          "opening the way allows a waiting farm to fill exactly six strips");
   declare
      Stale : constant Order := Grow.Todo;
      R : Result;
   begin
      Designate_Stockpile (1, No_Purpose);
      Perform (Stale, R);
      Check (not R.Done and then Grow.Todo.What /= More_Strips and then Why_Not (Stale, R) /= "",
             "a mixed store declines its former farm menu order");
   end;
   Check (Farm_Groups (1) = 0 and then (for all S of Survey => not A.Marked (S))
          and then Stored (Vegetable_Seed) = 20 and then Save (0) /= 131,
          "mixed storage drops the extra land and retains the seed");
   Designate_Stockpile (1, Farmstead);
   Run (35);
   declare
      Old : constant Bytes := Save;
   begin
      Check (Farm_Groups (1) = 1 and then Old (0) = 123 and then
             (for all K in A.Number => A.Marked (Field_At (1, K)) = (K <= 3)),
             "a new designation starts with the old three-strip layout");
      Expand_Farm (1);
      Run (40);
      Load (Old, Loaded);
      Check (Loaded and then Save = Old and then Farm_Groups (1) = 1 and then
             (for all K in 4 .. 9 => not A.Marked (Field_At (1, K))),
             "loading a small farm clears every newer strip");
   end;
   Set_Field_Work (True);
   Set_Job (1, Gatherer);
   Run (650);
   declare
      Before : constant A.Lands := Survey;
   begin
      Set_Field_Work (False);
      Request (6);
      Request (9);
      Check (Grow.Todo.What /= More_Strips, "the full survey has no further expansion action");
      Run (75);
      Check (Farm_Groups (1) = 3 and then Before (1).Bed.Sown = Before (1).Bays
             and then (for all K in 1 .. 3 => Before (K) = Field_At (1, K))
             and then Stored (Vegetable_Seed) + Before (1).Bed.Sown = 20,
             "growing to nine strips keeps the planted land, seed dates and stores");
      declare
         Fields : constant A.Lands := Survey;
      begin
         Check ((for all I in A.Number => A.Marked (Fields (I)) and then
                   (for all J in 1 .. I - 1 => not A.Overlap (Fields (I), Fields (J)))),
                "all nine strips fit on the meadow with clear balks");
         Check ((for all K in 4 .. 9 => Field_Work (1, K) =
                     (case K mod 3 is
                         when 1 => A.Quick_Vegetables,
                         when 2 => A.Rest_Grass,
                         when others => A.Wait_For_Autumn)),
                "new groups join the first strip's rotation in the current season");
      end;
   end;
   Set_Field_Work (True);
   Set_Job (2, Gatherer);
   for T in 1 .. 500 loop
      Run (1);
      exit when Field_At (1, 4).Bed.Turned > 0 and then Field_At (1, 7).Bed.Turned > 0;
   end loop;
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Loaded);
      Check (Loaded and then Save = Data and then Data (0) = 131 and then Data (2) = 124
             and then Field_At (1, 4).Bed.Turned > 0 and then Field_At (1, 7).Bed.Turned > 0,
             "two growers resume separate new strips without losing their claims");
   end;
   Run (850);
   declare
      Sown : Natural := 0;
   begin
      for K in A.Number loop
         Sown := Sown + Field_At (1, K).Bed.Sown;
      end loop;
      Check (Sown = 12 and then Stored (Vegetable_Seed) + Sown = 20,
             "all three vegetable strips consume one seed portion per section");
   end;

   declare
      S : constant Views.Sheet := Views.Zone (1);
      First : constant Natural := Views.Row_Named (S, "Survey");
      Last : constant Natural := Views.Row_Named (S, "Strips 3, 6, 9");
      function Fits (Row : Views.Row) return Boolean is
        (Castle.Font.String_Width (Str (Row.Name)) + Castle.Font.String_Width (Str (Row.Value)) + 6 <= 180);
   begin
      Check (S.Lost = 0 and then Views.Value_Of (S, "Survey") = "9 of 9 strips"
             and then Views.Value_Of (S, "Field area") = "1008 sq m, rainfed"
             and then Views.Value_Of (S, "Strips 1, 4, 7") = A.Advice (A.Growing_Roots)
             and then Views.Value_Of (S, "Strips 2, 5, 8") = A.Advice (A.Rest_Grass)
             and then Views.Value_Of (S, "Strips 3, 6, 9") = A.Advice (A.Wait_For_Autumn),
             "nine strips show the actual area, water and three matching jobs");
      Check (First > 0 and then Last >= First and then (for all I in First .. Last => Fits (S.Rows (I))),
             "the grouped rows fit a 190-pixel farm tooltip with its padding");
   end;

   Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Places);
   Designate_Stockpile (2, Orchard);
   Order_Apiary (2);
   Expand_Farm (2);
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Loaded);
      Check (Places > 0 and then Loaded and then Data (0) = 131 and then Data (2) = 130 and then Save = Data
             and then Apiary_At (2).Ordered and then Farm_Groups (2) = 0 and then Farm_Groups (1) = 3,
             "a neighbouring apiary keeps its own order inside the expanded farm save");
   end;
   --  The first farm failed its survey behind a bank. Open the path
   --  for porters while that farm waits for its next survey.
   Start;
   Ring (Dirt);
   Supply (Vegetable_Seed, 10, Added);
   Run (12);
   Ring (Air);
   Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Places);
   Designate_Stockpile (2, Farmstead);
   Expand_Farm (2);
   Expand_Farm (2);
   Set_Job (1, Porter);
   Set_Job (2, Porter);
   Run (145);
   Check ((for all S of Survey => not A.Marked (S)) and then A.Marked (Field_At (2, 9))
          and then Zone_At (1).Holds (Vegetable_Seed) = 5 and then Zone_At (2).Holds (Vegetable_Seed) = 5,
          "both farms first get their normal survey seed");
   Set_Field_Work (True);
   for T in 1 .. 60 loop
      Run (1);
      exit when Carrying (1) = Vegetable_Seed or else Carrying (2) = Vegetable_Seed;
   end loop;
   declare
      Data : constant Bytes := Save;
   begin
      Load (Data, Loaded);
      Check (Loaded and then Save = Data and then Carried (1) + Carried (2) = 5
             and then Stored (Vegetable_Seed) = 5,
             "one porter carries only the spare seed and resumes a delivery after a reload");
   end;
   Run (50);
   Check (Zone_At (2).Holds (Vegetable_Seed) = 10, "an expanded farm can use a boxed neighbour's spare share");
   for T in 1 .. 90 loop
      Run (1);
      exit when Stored (Vegetable_Seed) /= 10 or else Zone_At (2).Holds (Vegetable_Seed) /= 10;
   end loop;
   Check (Stored (Vegetable_Seed) = 10 and then Zone_At (2).Holds (Vegetable_Seed) = 10,
          "the two porters leave the seed in place");
   for I in 3 .. 5 loop
      Set_Job (I, Gatherer);
   end loop;
   Run (1_000);
   declare
      Sown : Natural := 0;
   begin
      for K in A.Number loop
         Sown := Sown + Field_At (2, K).Bed.Sown;
      end loop;
      Check (Sown = 10 and then Stored (Vegetable_Seed) = 0 and then Stored (Vegetables) = 0,
             "all ten portions reach the ground before the harvest");
   end;
   Supply (Seed_Grain, 12, Added);
   Run (75);
   Check (Zone_At (1).Holds (Seed_Grain) = 6 and then Zone_At (2).Holds (Seed_Grain) = 6,
          "the spring and autumn grain windows are both closed in summer");
   Start;
   Supply (Vegetable_Seed, 12, Added);
   Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Places);
   Designate_Stockpile (2, Farmstead);
   Set_Job (1, Porter);
   Set_Field_Work (True);
   Run (100);
   Check (Zone_At (1).Holds (Vegetable_Seed) = 6 and then Zone_At (2).Holds (Vegetable_Seed) = 6,
          "two ordinary farms retain their equal shares");
   Expand_Farm (2);
   Expand_Farm (2);
   Run (150);
   Check (A.Marked (Field_At (2, 7)) and then Zone_At (1).Holds (Vegetable_Seed) = Field_At (1, 1).Bays
          and then Zone_At (2).Holds (Vegetable_Seed) = 12 - Field_At (1, 1).Bays,
          "a small farm keeps enough to sow every section of its own spring strip");
   Start;
   Supply (Vegetable_Seed, 12, Added);
   Zone_Stockpile (34.0, 15.0, 39.0, 17.0, Places);
   Designate_Stockpile (2, Farmstead);
   Set_Long_Strips (2, True);
   Set_Job (1, Porter);
   Run (100);
   Set_Long_Strips (2, False);
   Set_Field_Work (True);
   Run (150);
   Check (Farm_Groups (2) = 1 and then Field_At (2, 1).Bays = 9
          and then Zone_At (1).Holds (Vegetable_Seed) = 4 and then Zone_At (2).Holds (Vegetable_Seed) = 8,
          "a retained long strip still takes spare seed from the short farm");
   Set_Pile_Purpose (False);
end Expand_Fields;
