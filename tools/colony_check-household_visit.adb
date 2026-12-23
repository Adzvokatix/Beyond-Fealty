separate (Colony_Check)
procedure Household_Visit is
   use Castle.Actions;
   use type Interfaces.Unsigned_8;
   package V renames Castle.Views;
   Reader, Ruler : Natural := 0;
   Answer : Result;
   Ok : Boolean;

   function Ask (I : Positive; By : Actor := The_Player) return Order is
      List : constant Menu := Menu_For (By, (A_Person, I, Where (I)));
   begin
      for J in 1 .. List.N loop
         if List.Items (J).Todo.What = Ask_For_Counsel then
            return List.Items (J).Todo;
         end if;
      end loop;
      return (others => <>);
   end Ask;

   procedure Reload (Stage : Counsel_Stage) is
      Data : constant Bytes := Save;
   begin
      Load (Data, Ok);
      Check (Ok and then Data (0) = 134 and then Counsel.Stage = Stage and then Save = Data,
             "the visit resumes " & Stage'Image);
   end Reload;
begin
   Set_Up (With_Families => True, With_Beds => True, With_Bushes => False);
   Hours := 19.0 * 24.0 + 8.0;
   Run (2);
   for I in 1 .. Members loop
      if Role_Of (I) = Priest then
         Reader := I;
      elsif Role_Of (I) = Lord then
         Ruler := I;
      end if;
   end loop;
   Check (Reader > 0 and then Ruler > 0 and then not Can_Work (Reader) and then not Can_Work (Ruler)
          and then V.Job_Label (Reader) = "Priest" and then V.Job_Label (Ruler) = "Lord",
          "the priest and lord are recognisable outside the trade roster");
   declare
      Before : constant Bytes := Save;
      O : constant Order := Ask (Reader);
   begin
      Check (Before (0) /= 134 and then Counsel.Stage = No_Word and then O.What = Ask_For_Counsel
             and then Ask (1).What /= Ask_For_Counsel and then Ask (Ruler).What /= Ask_For_Counsel
             and then Ask (Reader, 1).What /= Ask_For_Counsel,
             "only the player can ask the priest for counsel");
      Perform (O, Answer);
      Check (Answer.Done and then Counsel.Stage = On_Rounds and then Counsel.Witness = 0,
             "asking starts a visit without revealing a household's need");
      Reload (On_Rounds);
      for T in 1 .. 180 loop
         Run (1);
         exit when Counsel.Stage = Returning_Word;
      end loop;
      Check (Counsel.Stage = Returning_Word and then Counsel.Witness = 0,
             "the household's word is private until the priest reaches the lord");
      Reload (Returning_Word);
      Check (Conversation (Reader).Active and then Conversation (Reader).Speaking
             and then not Conversation (Ruler).Active,
             "a greeting can resume without revealing the household in the report");
      for T in 1 .. 180 loop
         Run (1);
         exit when Counsel.Stage = Word_Ready;
      end loop;
      Check (Counsel.Stage = Word_Ready and then Counsel.Witness in 1 .. Members
             and then Can_Work (Counsel.Witness) and then Counsel.Need = Bare_Bed and then Counsel.Day = 19
             and then Flat (Where (Reader), Where (Ruler)) <= 1.85,
             "the priest comes back to the lord with a first-hand report of a missing bed");
      Reload (Word_Ready);
      Check (Conversation (Reader).Active and then Conversation (Reader).Speaking
             and then Conversation (Ruler).Active and then not Conversation (Ruler).Speaking
             and then Conversation (Ruler).Phase = Conversation (Reader).Phase
             and then Flat (Conversation (Ruler).Partner, Where (Reader)) < 0.01,
             "the priest and lord face one another for the same exchange");
      declare
         Text : constant String := V.Counsel_Text;
         Data : constant Bytes := Save;
         Bad : Bytes := Data;
      begin
         Perform (O, Answer);
         Check (Answer.Done and then Data = Save and then Text'Length <= 120
                and then Ada.Strings.Fixed.Index (Text, "straw") > 0
                and then Ada.Strings.Fixed.Index (Text, Name_Of (Counsel.Witness)) > 0,
                "repeating the question keeps the dated observation and its remedy");
         Run (4);
         Check (not Conversation (Reader).Active and then not Conversation (Ruler).Active
                and then Text = V.Counsel_Text, "the greeting ends while the report stays available");
         Hours := Hours + 24.0;
         Run (1);
         Perform (O, Answer);
         Check (Counsel.Stage = On_Rounds and then Counsel.Witness = 0, "a new day permits another visit");
         Bad (Bad'Last) := 25;
         Load (Bad, Ok);
         Check (not Ok, "a forged retry count is refused");
         Bad := Data;
         Bad (Bad'Last - 2) := Interfaces.Unsigned_8 (Ruler);
         Load (Bad, Ok);
         Check (not Ok, "the lord cannot stand in for a household witness in a save");
         Load (Before, Ok);
         Check (Ok and then Save = Before and then Counsel.Stage = No_Word, "an earlier save clears the report");
      end;
      Set_Up (With_Bushes => False);
      Perform (O, Answer);
      Check (not Answer.Done and then not May_Ask_Counsel (Reader) and then Counsel.Stage = No_Word,
             "a stale priest menu does nothing in an ordinary band");
   end;
   --  Select the older rules before issuing the opening kit. Reload with
   --  the modern defaults so the saved switches alone determine the rack.
   declare
      use type Castle.Equipment.Counts;
      type Legacy is (No_Task_Tools, No_Site_Tools, No_Sickles);
   begin
      for Mode in Legacy loop
         Reset;
         Meadow;
         Set_Beds (True);
         Set_Task_Tools (Mode /= No_Task_Tools);
         Set_Site_Tools (Mode /= No_Site_Tools);
         Set_Sickles (Mode /= No_Sickles);
         Place_Stake (Stake_P, 6, 42, With_Households => True);
         Index_All;
         Hours := 19.0 * 24.0 + 8.0;
         Run (2);
         for Visiting in Boolean loop
            if Visiting then
               Perform (Ask (Reader), Answer);
            end if;
            declare
               Data : constant Bytes := Save;
               Hooks : constant Castle.Equipment.Counts := Kit_On_Rack;
            begin
               Set_Task_Tools (True);
               Set_Site_Tools (True);
               Set_Sickles (True);
               Load (Data, Ok);
               Check (Ok and then Data (0) = 135 and then Data (2) = 2 ** Legacy'Pos (Mode)
                      and then (Data (3) = 134) = Visiting
                      and then Counsel.Stage = (if Visiting then On_Rounds else No_Word)
                      and then Tools_By_Duty = (Mode /= No_Task_Tools)
                      and then Site_Tools = (Mode = No_Sickles) and then not Sickles
                      and then Kit_On_Rack = Hooks and then Save = Data,
                      "household rack survives " & Mode'Image & (if Visiting then " with a visit" else " before a visit"));
               exit when not Ok;
            end;
         end loop;
      end loop;
      declare
         Bad : Bytes := Save;
      begin
         Bad (2) := 0;
         Load (Bad, Ok);
         Check (not Ok, "reject a redundant tool prefix");
         Bad (2) := 12;
         Load (Bad, Ok);
         Check (not Ok, "reject unknown tool settings even when the rack count matches");
      end;
      Set_Up (With_Bushes => False);
   end;
end Household_Visit;
