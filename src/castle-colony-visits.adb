separate (Castle.Colony)
package body Visits is
   --  Do not infer a household's circumstances from its place in a
   --  roster. Ask a living adult met on foot. A child is never sent
   --  to find a messenger or counted as the head of a household.
   function Valid return Boolean is
     (Household_Start and then Word.Stage /= No_Word
      and then (for some P of Band (1 .. N_Members) => P.Role = Priest
                and then (Word.Stage in Word_Ready | No_Contact or else not P.Is_Dead))
      and then (for some L of Band (1 .. N_Members) => L.Role = Lord
                and then (Word.Stage in Word_Ready | No_Contact or else not L.Is_Dead))
      and then (if Word.Stage in Returning_Word | Word_Ready
                then Word.Witness in 1 .. N_Members and then Role_Of (Word.Witness) in Worker_Role
                else Word.Witness = 0 and then Word.Need = At_Camp_Bed)
      and then (Word.Stage in On_Rounds | Returning_Word or else Visit_Tries = 0));

   function Walking (I : Positive) return Boolean is
     (Word.Stage in On_Rounds | Returning_Word and then Role_Of (I) = Priest
      and then Band (I).State = Strolling and then Band (I).Wait = 0.0);

   function Activity (I : Positive) return String is
   begin
      if Conversation (I).Active then
         return (if Role_Of (I) = Lord then "hearing the priest"
                 elsif Word.Stage = Returning_Word then "speaking with a resident" else "reporting to the lord");
      elsif Role_Of (I) = Priest then
         case Word.Stage is
            when On_Rounds      => return "visiting a household";
            when Returning_Word => return "bringing word to the lord";
            when Word_Ready     =>
               if Word.Day = Farm_Day then
                  return "ready to give counsel";
               end if;
            when others => null;
         end case;
      elsif Role_Of (I) = Lord and then Word.Stage = Returning_Word then
         return "waiting for the priest";
      end if;
      return "";
   end Activity;

   function Attend (I : Positive) return Boolean is
      P : Member renames Band (I);
      Deliver : constant Boolean := Word.Stage = Returning_Word;
      Radius : constant Float := (if Deliver then 64.0 else 24.0);
      Range_M : array (1 .. N_Members) of Float := [others => Radius];
      Beds : constant Site_Areas := Stacks_Of (P.Site);

      function Can_Speak (Q : Member) return Boolean is
        (not Q.Is_Dead and then Q.State not in Arriving | To_Bed | Sleeping | Bedside
         and then (if Deliver then Q.Role = Lord else Q.Role in Worker_Role));

      --  Near in plan view can mean opposite sides of a bank or hut.
      --  Require a short, open walk between the two speakers.
      function In_Reach (Q : Member) return Boolean is
         R : constant Castle.Nav.Route := Castle.Nav.Plan
           (P.Pos, Q.Pos, Budget => 160, Within => Own_Region, Refuse => True);
      begin
         return abs (P.Pos.Z - Q.Pos.Z) <= 0.5 and then R.Result = Castle.Nav.Found
           and then R.N > 0 and then Castle.Nav.Length (R) <= 2.5
           and then Flat_Dist (R.Pts (R.N).P, Q.Pos) <= 0.5;
      end In_Reach;
   begin
      if P.Role = Lord and then Deliver then
         P.Wait := 4.0;
         P.State := Idle;
         return True;
      elsif P.Role /= Priest then
         return False;
      end if;
      --  Count failed approaches, not the hours a priest takes to
      --  sleep, eat, drink or make up his own bed between visits.
      if Visit_Tries = Max_Visit_Tries then
         Word := (Stage => No_Contact, Day => Farm_Day, others => <>);
         Visit_Tries := 0;
         return False;
      end if;
      Visit_Tries := Visit_Tries + 1;
      for J in 1 .. N_Members loop
         if Can_Speak (Band (J)) then
            declare
               D : constant Float := Flat_Dist (P.Pos, Band (J).Pos);
            begin
               if D <= Voice_M and then In_Reach (Band (J)) then
                  if Deliver then
                     Word.Stage := Word_Ready;
                  else
                     Word := (Stage => Returning_Word, Witness => J, Day => Farm_Day,
                              Need => (if Hungry (J) then Empty_Stomach
                                       elsif Beds_On and then not Has_Bed (J) then Bare_Bed
                                       elsif Housed (J) then Under_Roof else At_Camp_Bed));
                  end if;
                  Visit_Tries := 0;
                  P.State := Idle;
                  P.Why := In_Conversation;
                  P.Wait := Talk_S;
                  --  Hold a casual walker for the greeting. Someone
                  --  on an errand can answer in passing.
                  if Band (J).Carried = 0 and then Band (J).State in Idle | Strolling then
                     if Band (J).State = Strolling then
                        Band (J).Route.N := 0;
                        Band (J).State := Idle;
                        Band (J).Wait := Talk_S;
                     else
                        Band (J).Wait := Float'Max (Talk_S, Band (J).Wait);
                     end if;
                  end if;
                  return True;
               elsif D < Radius then
                  Range_M (J) := D;
               end if;
            end;
         end if;
      end loop;
      --  Walk to the last spot actually seen. If the resident has
      --  moved on, look again on arrival. No one abandons a task.
      --  A closer person may be across a bank or behind a closed
      --  frontage. Try two more before spending time waiting.
      for Attempt in 1 .. 3 loop
         declare
            Best : Natural := 0;
         begin
            for J in Range_M'Range loop
               if Range_M (J) < Radius and then (Best = 0 or else Range_M (J) < Range_M (Best)) then
                  Best := J;
               end if;
            end loop;
            exit when Best = 0;
            if Route_To (P, Band (Best).Pos, 0.9, Refuse => True, Budget => 8_000,
                         Avoid => Beds (1), Also_Avoid => Beds (2))
              and then P.Route.N > 1 and then not At_Pitch_Post (P.Route.Pts (P.Route.N).P)
            then
               P.Wait := 0.0;
               P.State := Strolling;
               return True;
            end if;
            Range_M (Best) := Radius;
         end;
      end loop;
      P.State := Idle;
      P.Wait := 6.0;
      return True;
   end Attend;
end Visits;
