--  The ladder: one table of the jobs and trades that stand, read from their rows of John's design
--  document (Castle.Design, through the ties of Castle.Rows).
--
--  The build has two lists: the jobs the player gives (Castle.Colony.Job_Kind) and the trades taken
--  up by skill by one whose job leads to them (Castle.Colony.Trade_Kind).  Which list a job is on
--  is the build's own (the enumeration it is a literal of), not the document's "opening_job": the
--  cook is given in the build and come to by skill in the document.  What is read here from the
--  rows, and by the colony from here and nowhere else:
--
--    who may take a trade up    the jobs the build gives that its row rises from; where the row
--                               rises from another trade (the carpenter's from the wright), that
--                               trade's row is followed down to a job the build gives
--                               (CLAUDE'S READING: in the build no trade is taken up from a trade)
--    the skill                  the one its row trains: a job's own (Job_Skills), and the one the
--                               best at which a trade is taken up by (Trades (T).Skill)
--    the building it waits for  the one its row works at, where the build has that building
--
--  WHERE THE BUILD IS NOT THE ROW, the build's stays and is said here by hand, in Stands_As_Built
--  and nowhere else: each such cell is a "Differ" line of docs/design/Mechanics_crosswalk.md, his
--  to rule.  Not read from the rows at all, each of them a rule the build has none of: a row's
--  "requires" (a level before a trade is taken up: its numbers are placeholders by the document's
--  own note), that the cook is come to by skill, and what a row "reverts_to" (one at a trade never
--  stops having its job in the build, so there is nothing to go back to).
--
--  A job added to the build gets its tie in Castle.Rows (the compiler asks for it) and is then here
--  with no line written; a trade its tie and a line in each of Stands_As_Built and Stands_Built
--  (they name every trade, so the compiler asks for those too).  A row whose skill or parent the
--  build has nothing for, or whose building it has none of with no word here of the build's own, stops
--  every program at its start (Program_Error, with what is missing), and tools/design_tables.sh
--  sets this table as compiled beside what tools/mechanics_ladder.py reads from the document.
--
--  (The pragma: a table one short at its end is otherwise only a warning; src/castle-rows.ads.)
pragma Warning_As_Error ("too few elements*");
with Castle.Buildings;
with Castle.Colony;
with Castle.Design;
with Castle.Rows;

package Castle.Job_Ladder is

   use Castle.Colony;
   use type Castle.Design.Job_Ref;
   use type Castle.Design.Skill_Id;
   use type Castle.Design.Building_Ref;

   type Job_Mask is array (Job_Kind) of Boolean;

   --  A lake hut shares its building kind with ordinary homes. Require
   --  the designated workplace as well as the right frame.
   type Standing is record
      Housed     : Boolean := False;
      House      : Castle.Buildings.Building_Kind := Castle.Buildings.Hovel;
      Fisher_Hut : Boolean := False;
   end record;
   Nothing_Standing : constant Standing := (others => <>);

   function Matches (Need : Standing; Kind : Castle.Buildings.Building_Kind;
                     At_Fishery : Boolean := False) return Boolean is
     (not Need.Housed or else
        (Castle.Buildings."=" (Need.House, Kind) and then (not Need.Fisher_Hut or else At_Fishery)));

   type Trade_Line is record
      Rises_From : Job_Mask := [others => False];   --  one whose job is among these may be at it
      Base       : Job_Kind := Unassigned;          --  the job given to one named to it by hand: the first of them
      Skill      : Skill_Kind := Skill_Kind'First;  --  it is taken up by the best at this
      Stands     : Standing;                        --  and only while this stands
   end record;

   ------------------------------------------------------------------ by hand: the build, where it is not the row

   --  The building a trade waits for.  True: the build's (Stands_Built), not the row's.
   Stands_As_Built : constant array (Trade_Kind) of Boolean :=
     [No_Trade     => True,
      Builder      => False,   --  the row names no building (its zone, habitation, is not read: a builder builds
                               --  wherever a building is ordered)
      As_Stockman  => False,   --  the row: the stock-house, which is the build's storehouse
      As_Carpenter => True,    --  the row: the carpenter's workshop, which the build has none of
      As_Stockhand => True,    --  the row: the staging area and the stockpile; in the build the staging is the
                               --  storehouse's own ground, and there is no stockhand before it stands
      As_Fisher    => False];  --  the row names the lake hut
   Stands_Built : constant array (Trade_Kind) of Standing :=
     [No_Trade     => Nothing_Standing,
      Builder      => Nothing_Standing,                                        --  (not read: the row's)
      As_Stockman  => Nothing_Standing,                                        --  (not read: the row's)
      As_Carpenter | As_Stockhand => (Housed => True, House => Castle.Buildings.Storehouse, Fisher_Hut => False),
      As_Fisher    => Nothing_Standing];

   --  The skill of one with no job: there is none (Castle.Colony.Has_Skill); the value the function
   --  had before this table, kept.
   No_Job_Skill : constant Skill_Kind := Cooking;

   ------------------------------------------------------------------ read from the rows

   --  Row R is one of a job the build gives.
   function Given (R : Castle.Design.Job_Id) return Boolean is
     (for some J in Job_Kind => Castle.Rows.Of_Job (J) = R);

   --  Row R rises from row P: at once, or through rows that are not jobs the build gives.
   function Under (R, P : Castle.Design.Job_Id; Depth : Natural := 8) return Boolean is
     (Castle.Design.Job_Rows (R).Rises_From (P)
      or else (Depth > 0
               and then (for some Q in Castle.Design.Job_Id =>
                           Castle.Design.Job_Rows (R).Rises_From (Q) and then not Given (Q)
                           and then Under (Q, P, Depth - 1))));

   --  It names a given job itself (the carpenter's row does not: it names the wright).
   function Direct (R : Castle.Design.Job_Id) return Boolean is
     (for some J in Job_Kind =>
        Castle.Rows.Of_Job (J) in Castle.Design.Job_Id
        and then Castle.Design.Job_Rows (R).Rises_From (Castle.Rows.Of_Job (J)));

   function Mask (R : Castle.Design.Job_Id) return Job_Mask is
     [for J in Job_Kind =>
        Castle.Rows.Of_Job (J) in Castle.Design.Job_Id and then Under (R, Castle.Rows.Of_Job (J))];

   function First (M : Job_Mask; J : Job_Kind := Job_Kind'First) return Job_Kind is
     (if M (J) then J
      elsif J = Job_Kind'Last
      then raise Program_Error with "Castle.Job_Ladder: a trade's row rises from no job the build gives"
      else First (M, Job_Kind'Succ (J)));

   function Skill_Tied (S : Castle.Design.Skill_Id; K : Skill_Kind := Skill_Kind'First) return Skill_Kind is
     (if Castle.Rows.Of_Skill (K) = S then K
      elsif K = Skill_Kind'Last
      then raise Program_Error with "Castle.Job_Ladder: a row trains a skill the build has none of: " & S'Image
      else Skill_Tied (S, Skill_Kind'Succ (K)));

   function Building_Tied
     (B : Castle.Design.Building_Id;
      K : Castle.Buildings.Building_Kind := Castle.Buildings.Building_Kind'First) return Standing is
     (if B = Castle.Design.Bld_Fisher_Hut and then Castle.Rows.Built_Otherwise_Buildings (B)
      then (Housed => True, House => Castle.Buildings.Hovel, Fisher_Hut => True)
      elsif Castle.Rows.Of_Building (K) = B then (Housed => True, House => K, Fisher_Hut => False)
      elsif Castle.Buildings."=" (K, Castle.Buildings.Building_Kind'Last)
      then raise Program_Error
             with "Castle.Job_Ladder: a row works at a building the build has none of (" & B'Image
                  & "): say what the build does in Stands_As_Built"
      else Building_Tied (B, Castle.Buildings.Building_Kind'Succ (K)));

   function Row_Stands (R : Castle.Design.Job_Id) return Standing is
     (if Castle.Design.Job_Rows (R).At_Building = Castle.Design.No_Building then Nothing_Standing
      else Building_Tied (Castle.Design.Job_Rows (R).At_Building));

   function Line (T : Trade_Kind) return Trade_Line is
     (if Castle.Rows.Of_Trade (T) not in Castle.Design.Job_Id then (others => <>)
      else (Rises_From => Mask (Castle.Rows.Of_Trade (T)),
            Base       => First (Mask (Castle.Rows.Of_Trade (T))),
            Skill      => Skill_Tied (Castle.Design.Job_Rows (Castle.Rows.Of_Trade (T)).Trains),
            Stands     => (if Stands_As_Built (T) then Stands_Built (T) else Row_Stands (Castle.Rows.Of_Trade (T)))));

   ------------------------------------------------------------------ the table

   Trades : constant array (Trade_Kind) of Trade_Line := [for T in Trade_Kind => Line (T)];

   Job_Skills : constant array (Job_Kind) of Skill_Kind :=
     [for J in Job_Kind =>
        (if Castle.Rows.Of_Job (J) in Castle.Design.Job_Id
         then Skill_Tied (Castle.Design.Job_Rows (Castle.Rows.Of_Job (J)).Trains)
         else No_Job_Skill)];

end Castle.Job_Ladder;
