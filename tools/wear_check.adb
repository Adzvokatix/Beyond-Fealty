--  The wear of the spare tools without a world: which spare goes out, what
--  takes its hook, which one is serviced, and what the rack refuses.
--  Run both builds. The release has no compiler checks to do the refusing.
--  ./bin/debug/wear_check && ./bin/wear_check  (each exits 1 on any failure)

with Ada.Command_Line;
with Ada.Text_IO;      use Ada.Text_IO;
with Castle.Equipment; use Castle.Equipment;
with Castle.Hash;      use Castle.Hash;
with Castle.Text;      use Castle.Text;
with Castle.Tool_Wear; use Castle.Tool_Wear;

procedure Wear_Check is
   use type U64;

   Hooks : constant := 4;
   type Row is array (1 .. Hooks) of Natural;

   Failed : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Failed := Failed + 1;
      end if;
   end Check;

   S    : Spares (Hooks);
   Hung : Counts := [others => 0];  --  counted outside, as the colony does

   procedure Put_Back (T : Tool; Uses : Natural) is
   begin
      Hang (S, T, Hung (T), Uses);
      Hung (T) := Hung (T) + 1;
   end Put_Back;

   function Loan (T : Tool) return Natural is
      Wear : Natural;
   begin
      Take (S, T, Hung (T), Wear);
      Hung (T) := Hung (T) - 1;
      return Wear;
   end Loan;

   function Reads (T : Tool; Wear : Row) return Boolean is
     (for all K in Row'Range => Uses (S, T, K) = Wear (K));

begin
   Put_Line ("the spare that goes out:");
   declare
      Freight : Spares (Hooks);
      Uses_Left : Natural;
   begin
      Restore (Freight, Bucket, 1, 1);
      Restore (Freight, Bucket, 2, Service_After (Bucket));
      Restore (Freight, Bucket, 3, Service_After (Bucket));
      Check (All_Due (Freight, Bucket, 3, Packed => 2)
             and then Service (Freight, Bucket, 3, Packed => 2)
             and then Uses (Freight, Bucket, 2) = Service_After (Bucket),
             "the carrier services the bucket on the ground, leaving both packed spares untouched");
      Restore (Freight, Bucket, 3, 12);
      Take (Freight, Bucket, 3, Uses_Left, Packed => 2);
      Check (Uses_Left = 12 and then Uses (Freight, Bucket, 1) = 1
             and then not Service (Freight, Bucket, 2, Packed => 2),
             "a less worn bucket on the cart cannot be borrowed or serviced from the square");
   end;
   Check (not Any_Worn (S) and then (for all T in Tool => not All_Due (S, T, 0)),
          "a new rack has no wear and nothing due");
   for Wear of Row'([5, 3, 3, 4]) loop
      Put_Back (Axe, Wear);
   end loop;
   Check (Reads (Axe, [5, 3, 3, 4]), "returned tools take the free hooks in turn");
   Check (Loan (Axe) = 3 and then Reads (Axe, [5, 4, 3, 0]),
          "of two equally worn the first goes out, and the last spare takes its hook");
   Check (Loan (Axe) = 3 and then Reads (Axe, [5, 4, 0, 0]), "a spare on the last hook leaves it empty");
   Put_Back (Axe, 0);
   Check (Loan (Axe) = 0 and then Reads (Axe, [5, 4, 0, 0]), "a new tool goes out before the used ones");
   Check (Loan (Axe) = 4 and then Loan (Axe) = 5 and then Hung (Axe) = 0 and then not Any_Worn (S),
          "the rest follow, and an empty rack keeps no wear");

   Put_Line ("service:");
   declare
      Full : constant Positive := Service_After (Bow);
   begin
      Put_Back (Bow, Full);
      Put_Back (Bow, Full - 1);
      Check (not All_Due (S, Bow, 2) and then Loan (Bow) = Full - 1 and then Reads (Bow, [Full, 0, 0, 0]),
             "a worn-out spare stays on its hook while a better one hangs");
      Put_Back (Bow, Full);
      Check (All_Due (S, Bow, 2), "a service is due once every spare is worn out");
      Put_Back (Bow, 10);
      Check (Service (S, Bow, 3) and then Reads (Bow, [0, Full, 10, 0]),
             "the first worn-out one is serviced, even if a better one came back meanwhile");
      Check (Loan (Bow) = 0 and then Reads (Bow, [10, Full, 0, 0]), "it goes out next");
      Put_Back (Shovel, 1);
      Check (not Service (S, Shovel, 1) and then Reads (Shovel, [1, 0, 0, 0]),
             "a service with nothing due changes nothing");
   end;

   Put_Line ("beside the loops the colony used before Castle.Tool_Wear:");
   declare
      type Turn is (Return_One, Lend_One, Service_One);
      Kinds : constant := Tool'Pos (Tool'Last) + 1;
      Steps : constant := 20_000;
      Old   : array (Tool) of Row := [others => [others => 0]];
      Same  : Boolean := True;
      Loans, Ties, Serviced, Waits : Natural := 0;

      function Best_Slot (T : Tool) return Positive is
         Best : Positive := 1;
      begin
         for K in 2 .. Hung (T) loop
            if Old (T) (K) < Old (T) (Best) then
               Best := K;
            end if;
         end loop;
         return Best;
      end Best_Slot;
   begin
      Clear (S);
      Hung := [others => 0];
      for Step in 1 .. Steps loop
         declare
            Roll : constant U64 := Mix (U64 (Step));
            T    : constant Tool := Tool'Val (Roll mod Kinds);
            --  Four levels of wear make ties and worn-out tools common.
            Wear : constant Natural := Service_After (T) * Natural ((Roll / 64) mod 4) / 3;
            Due  : Boolean;
         begin
            case Turn'Val ((Roll / 16) mod 3) is
               when Return_One =>
                  if Hung (T) < Hooks then
                     Old (T) (Hung (T) + 1) := Wear;
                     Put_Back (T, Wear);
                  end if;
               when Lend_One =>
                  if Hung (T) > 0 then
                     declare
                        Best  : constant Positive := Best_Slot (T);
                        Least : constant Natural := Old (T) (Best);
                     begin
                        if (for some K in Best + 1 .. Hung (T) => Old (T) (K) = Least) then
                           Ties := Ties + 1;
                        end if;
                        Old (T) (Best) := Old (T) (Hung (T));
                        Old (T) (Hung (T)) := 0;
                        Loans := Loans + 1;
                        Same := Loan (T) = Least;
                     end;
                  end if;
               when Service_One =>
                  declare
                     Found : Boolean := False;
                  begin
                     for K in 1 .. Hung (T) loop
                        if Old (T) (K) = Service_After (T) then
                           Old (T) (K) := 0;
                           Serviced := Serviced + 1;
                           Found := True;
                           exit;
                        end if;
                     end loop;
                     Same := Service (S, T, Hung (T)) = Found;
                  end;
            end case;
            Due := Hung (T) > 0 and then Old (T) (Best_Slot (T)) = Service_After (T);
            if Due then
               Waits := Waits + 1;
            end if;
            Same := Same and then Reads (T, Old (T)) and then All_Due (S, T, Hung (T)) = Due;
            if not Same then
               Put_Line ("        they differ at step" & Step'Image & ", with the " & Name (T));
               exit;
            end if;
         end;
      end loop;
      Check (Same and then Loans > 100 and then Ties > 100 and then Serviced > 100 and then Waits > 100,
             "the same tool and the same hooks every time: " & Img (Loans) & " loans, " & Img (Ties)
             & " of them ties, " & Img (Serviced) & " services, every spare worn out " & Img (Waits) & " times");
   end;

   Put_Line ("saved and loaded:");
   Clear (S);
   Hung := [others => 0];
   for T in Tool loop
      Put_Back (T, Service_After (T));
      Put_Back (T, 1);
      Put_Back (T, Service_After (T));
   end loop;
   declare
      Copy : Spares (Hooks);
   begin
      for T in Tool loop
         for K in 1 .. Hung (T) loop
            Restore (Copy, T, K, Uses (S, T, K));
         end loop;
      end loop;
      Check (Any_Worn (Copy) and then Copy = S, "the wear read in hook order loads as the same rack");
      Clear (Copy);
      Check (not Any_Worn (Copy), "a new game starts with no wear");
   end;

   Put_Line ("refused, with nothing changed:");
   declare
      type Mistake is
        (Read_Past, Load_Past, Take_Past, Service_Past, Ask_Past,
         Take_From_Empty, Hang_On_Full, Hang_Overworn, Load_Overworn);
      Before : constant Spares := S;

      function What (M : Mistake) return String is
        (case M is
            when Read_Past       => "reading a hook past the last",
            when Load_Past       => "loading a hook past the last",
            when Take_Past       => "a loan with more spares counted than hooks",
            when Service_Past    => "a service with more spares counted than hooks",
            when Ask_Past        => "asking what is due with more spares counted than hooks",
            when Take_From_Empty => "a loan from an empty rack",
            when Hang_On_Full    => "a return to a full rack",
            when Hang_Overworn   => "a return used past the service interval",
            when Load_Overworn   => "a saved spare used past the service interval");

      function Refused (M : Mistake; T : Tool) return Boolean is
         Past : constant := Hooks + 1;
         Over : constant Positive := Service_After (T) + 1;
         N    : Natural := 0;
      begin
         case M is
            when Read_Past       => N := Uses (S, T, Past);
            when Load_Past       => Restore (S, T, Past, 0);
            when Take_Past       => Take (S, T, Past, N);
            when Service_Past    => N := Boolean'Pos (Service (S, T, Past));
            when Ask_Past        => N := Boolean'Pos (All_Due (S, T, Past));
            when Take_From_Empty => Take (S, T, 0, N);
            when Hang_On_Full    => Hang (S, T, Hooks, 0);
            when Hang_Overworn   => Hang (S, T, 0, Over);
            when Load_Overworn   => Restore (S, T, 1, Over);
         end case;
         Put_Line ("        allowed for the " & Name (T) & ", giving" & N'Image);
         return False;
      exception
         when Constraint_Error =>
            return S = Before;
      end Refused;
   begin
      for M in Mistake loop
         Check ((for all T in Tool => Refused (M, T)), What (M));
      end loop;
   end;

   if Failed = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Img (Failed) & " checks FAILED");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Wear_Check;
