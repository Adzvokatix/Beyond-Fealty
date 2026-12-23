--  A recipe from its row of John's design document (Castle.Design, through the ties of Castle.Rows):
--  who makes it, of what, and what comes of it, in the build's own terms.
--
--  This includes the lake catch, for which the hut and the borrowed rod
--  are checked against the row before the colony can use its yield.
--
--  Each recipe maps to a maker and each input to a stored kind when
--  one exists. tools/design_tables.sh compares the compiled answers
--  from design_dump to the document via tools/mechanics_recipes.py.
--
--  FOR THE RECIPES THE BUILD WORKS AT A PLACE FROM WHAT THE STORES HOLD, which today are the two the
--  carpenter fits the storehouse out by (a shelf; a barrel, for meat or for water): what the
--  carpenter fetches, is handed and uses up is read by the colony from here and nowhere else
--  (Fittings).  Read from the row: the kind brought.  Held to the row when a program starts, and
--  stopping it with what is wrong when they part: that the recipe makes this fitting's thing, that
--  its maker is the trade the build fits out by, that the skill this trade is taken up by is the one
--  the work is timed by, that one kind is brought.  Of those two, the work (Fitter_Work) is what
--  the colony times a fitting's making by; the trade (Fitter) is stated here by hand and the
--  colony does not read it: its carpenter is written through its own code (Choose_Carpenter,
--  Think_Carpenter), so that check holds the row to this statement of the build, not to that code.
--
--  WHERE THE BUILD IS NOT THE ROW, the build's stays and is said here by hand, in Amount_As_Built and
--  Amount_Built and nowhere else (each a "Differ" line of docs/design/Mechanics_crosswalk.md, his to
--  rule; the document's amounts are placeholders by its own note).  Two things the row cannot give
--  are the build's with no row beside them: how long the work is (the document times no recipe:
--  Castle.Colony's Shelf_S and Barrel_S, named here), and where it is done (the rows say the
--  carpenter's workshop, but the carpenter still makes a shelf or barrel where it stands).
--
--  THE CAMPFIRE A LUMBER YARD'S PEOPLE BUILD (2026-12-10): what it is built of, read from its row
--  (make_campfire), amounts and all, and read by the colony from here and nowhere else (Campfire).
--  Held to the row when a program starts: whoever needs it makes it, it gives the campfire, and it
--  takes rock and wood alone, the two kinds the colony brings to it.  Its tinderbox is not read.
--
--  The lake recipe needs one rod, returned after fishing. The general recipe
--  table does not enforce tool requirements, optional inputs, grades or seasons.
--  The colony handles cook_pottage and salt_meat directly.
--
--  A fitting added to the build: its literal on the end of Castle.Colony.Fitting, its tie in
--  Castle.Rows, and a line in each table here (the compiler asks for each: the pragma under this
--  makes a table one short at its end an error, as in src/castle-rows.ads).
pragma Warning_As_Error ("too few elements*");
with Castle.Colony;
with Castle.Design;
with Castle.Equipment;
with Castle.Job_Ladder;
with Castle.Rows;

package Castle.Recipes is

   use Castle.Colony;
   use type Castle.Design.Job_Ref;
   use type Castle.Design.Thing_Ref;

   ------------------------------------------------------------------ every recipe: who makes it, of what

   --  By_Need: whoever needs it makes or fetches it (the row's job is "self").  By_Trade, By_Job: one
   --  at that trade, one given that job.  By_Nobody: its job is one the build has none of.
   type Maker_Kind is (By_Nobody, By_Need, By_Trade, By_Job);
   type Maker is record
      Kind  : Maker_Kind := By_Nobody;
      Trade : Trade_Kind := No_Trade;      --  (read only when By_Trade)
      Job   : Job_Kind   := Unassigned;    --  (read only when By_Job)
   end record;

   function Trade_Of (R : Castle.Design.Job_Id; T : Trade_Kind := Trade_Kind'First) return Trade_Kind is
     (if Castle.Rows.Of_Trade (T) = R then T
      elsif T = Trade_Kind'Last then No_Trade
      else Trade_Of (R, Trade_Kind'Succ (T)));

   function Job_Of (R : Castle.Design.Job_Id; J : Job_Kind := Job_Kind'First) return Job_Kind is
     (if Castle.Rows.Of_Job (J) = R then J
      elsif J = Job_Kind'Last then Unassigned
      else Job_Of (R, Job_Kind'Succ (J)));

   function Made_By (R : Castle.Design.Recipe_Id) return Maker is
     (if Castle.Design.Recipe_Rows (R).By_Self then (Kind => By_Need, others => <>)
      elsif Castle.Design.Recipe_Rows (R).Job not in Castle.Design.Job_Id then (others => <>)
      elsif Trade_Of (Castle.Design.Recipe_Rows (R).Job) /= No_Trade
      then (Kind => By_Trade, Trade => Trade_Of (Castle.Design.Recipe_Rows (R).Job), Job => Unassigned)
      elsif Job_Of (Castle.Design.Recipe_Rows (R).Job) /= Unassigned
      then (Kind => By_Job, Trade => No_Trade, Job => Job_Of (Castle.Design.Recipe_Rows (R).Job))
      else (others => <>));

   --  A slot ("N of any one of these") as a kind the stores hold: of the things it takes, the first
   --  that a kind of the colony's is tied to, in the order of the colony's own list.  Nothing: none
   --  of them is a kind the build has (or the slot is empty).
   function As_Kind (S : Castle.Design.Recipe_Slot; K : Item_Kind := Item_Kind'First) return Item_Kind is
     (if Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id and then S.Any (Castle.Rows.Of_Item (K)) then K
      elsif K = Item_Kind'Last then Nothing
      else As_Kind (S, Item_Kind'Succ (K)));

   --  How many of the row's slots are filled (a slot of none is empty).
   function Filled (S : Castle.Design.Recipe_Slots) return Natural is
     (if S'Length = 0 then 0
      else (if S (S'First).N > 0 then 1 else 0) + Filled (S (S'First + 1 .. S'Last)));

   ------------------------------------------------------------------ a lake cast

   --  The hunter keeps the borrowed rod. There is no input to consume
   --  and no output besides the fish. Stream fishing stays a hunter job.
   use type Castle.Design.Building_Ref;
   use type Castle.Design.Source_Ref;
   use type Castle.Design.Thing_Set;
   Lake_Row : Castle.Design.Recipe_Row renames Castle.Design.Recipe_Rows (Castle.Design.Rec_Fish_Lake);
   Lake_Catch : constant Positive :=
     (if Made_By (Castle.Design.Rec_Fish_Lake).Trade /= As_Fisher
        or else Lake_Row.At_Place /= Castle.Design.Bld_Fisher_Hut
        or else Lake_Row.Source /= Castle.Design.Src_Lake
        or else not Castle.Job_Ladder.Trades (As_Fisher).Stands.Fisher_Hut
      then raise Program_Error with "fish_lake requires a fisher at a lake hut"
      elsif Filled (Lake_Row.Inputs) /= 0 or else Filled (Lake_Row.Optional) /= 0
        or else Filled (Lake_Row.Needs) /= 1 or else Lake_Row.Needs (1).N /= 1
        or else Lake_Row.Needs (1).Any /= Castle.Design.Thing_Set'[Castle.Design.Thing_Fishing_Rod => True, others => False]
      then raise Program_Error with "fish_lake requires one borrowed rod and no supplies"
      elsif Filled (Lake_Row.Outputs) /= 1 or else Lake_Row.Outputs (1).N = 0
        or else Lake_Row.Outputs (1).Any /= Castle.Design.Thing_Set'[Castle.Design.Thing_Fish => True, others => False]
      then raise Program_Error with "fish_lake must yield only fish"
      else Lake_Row.Outputs (1).N);

   ------------------------------------------------------------------ by hand: the fittings the build makes

   --  Who fits the storehouse out, in the build.  A statement by hand of what the colony's code
   --  does (it names its carpenter itself); the colony does not read it.
   Fitter      : constant Trade_Kind := As_Carpenter;
   --  The work it is: read by the colony, which times a fitting's making by Work_Rate of this.
   Fitter_Work : constant Skilled_Work := Joinery;

   --  The stockyard's first carpenter works at an outdoor bench. Only
   --  the timber recipes can be filled with the opening settlement's goods.
   package EQ renames Castle.Equipment;
   subtype Joinery_Project is EQ.Project
     with Static_Predicate => Joinery_Project in EQ.Workbench .. EQ.Carve_Roll | EQ.Furniture;
   function Shop_Row (P : Joinery_Project) return Castle.Design.Recipe_Id is
     (case P is
         when EQ.Workbench => Castle.Design.Rec_Make_Workbench,
         when EQ.Carve_Ladle | EQ.Carve_Roll => Castle.Design.Rec_Carve_Wood_Tools,
         when EQ.Make_Bucket => Castle.Design.Rec_Make_Bucket,
         when EQ.Make_Table => Castle.Design.Rec_Make_Trestle_Table,
         when EQ.Make_Stool => Castle.Design.Rec_Make_Stool,
         when EQ.Make_Shelves => Castle.Design.Rec_Make_Shelves,
         when EQ.Make_Smoking_Rack => Castle.Design.Rec_Make_Smoking_Rack);
   function Timber (P : Joinery_Project) return Positive is
     (Castle.Design.Recipe_Rows (Shop_Row (P)).Inputs (1).N);
   --  Seconds of joinery at ordinary skill, before the worker's rate.
   Joinery_S : constant array (EQ.Workbench .. EQ.Project'Last) of Float :=
     [EQ.Workbench => 16.0, EQ.Carve_Ladle => 6.0, EQ.Make_Bucket => 10.0, EQ.Carve_Roll => 12.0,
      EQ.Frame_Shed => 12.0, EQ.Fit_Trestle => 9.0, EQ.Thatch_Shed => 9.0,
      EQ.Raise_Screen => 12.0, EQ.Frame_Passage => 12.0, EQ.Fit_Log_Rack => 9.0, EQ.Hang_Shutters => 9.0,
      EQ.Make_Table => 15.0, EQ.Make_Stool => 7.0, EQ.Make_Shelves => 11.0,
      EQ.Frame_Store => 12.0, EQ.Thatch_Store => 9.0, EQ.Make_Smoking_Rack => 15.0,
      EQ.Stock_Rack | EQ.Take_Blank | EQ.Stock_Store | EQ.Take_Log => 0.0];  --  Use the normal put and take clocks.

   --  Which recipe makes a fitting.  By hand, and not found by what a recipe gives: two rows of the
   --  document give shelves (make_shelves, the carpenter's; make_rough_shelves, anyone's in winter).
   Is_Made : constant array (Fitting) of Boolean :=
     [Ground       => False,
      Floor        => False,
      Shelf        => True,
      Meat_Barrel  => True,
      Water_Barrel => True,
      Cover        => False,
      Lean         => False,    --  (a ladder is made by a builder at its roof, with no row: Ladder_Wood, Ladder_S)
      Kept_Clear   => False,
      Staging      => False,
      Crib         => False];
   Made_By_Recipe : constant array (Fitting) of Castle.Design.Recipe_Id :=
     [Ground       => Castle.Design.Rec_Make_Barrel,     --  (not read: Is_Made)
      Floor        => Castle.Design.Rec_Make_Barrel,     --  (not read)
      Shelf        => Castle.Design.Rec_Make_Shelves,
      Meat_Barrel  => Castle.Design.Rec_Make_Barrel,
      Water_Barrel => Castle.Design.Rec_Make_Barrel,
      Cover        => Castle.Design.Rec_Make_Barrel,     --  (not read)
      Lean         => Castle.Design.Rec_Make_Barrel,     --  (not read)
      Kept_Clear   => Castle.Design.Rec_Make_Barrel,     --  (not read)
      Staging      => Castle.Design.Rec_Make_Barrel,     --  (not read)
      Crib         => Castle.Design.Rec_Make_Barrel];    --  (not read)

   --  How many of its input a fitting takes.  True: the build's (Amount_Built), not the row's.
   Amount_As_Built : constant array (Fitting) of Boolean :=
     [Ground       => True,
      Floor        => True,
      Shelf        => True,     --  the row: 2 of wood; the build: a log
      Meat_Barrel  => True,     --  the row: 4 of wood; the build: a log
      Water_Barrel => True,     --  the same
      Cover        => True,
      Lean         => True,
      Kept_Clear   => True,
      Staging      => True,
      Crib         => True];
   Amount_Built : constant array (Fitting) of Positive :=
     [Ground       => 1,
      Floor        => 1,
      Shelf        => 1,
      Meat_Barrel  => 1,
      Water_Barrel => 1,
      Cover        => 1,
      Lean         => 1,
      Kept_Clear   => 1,
      Staging      => 1,
      Crib         => 1];

   --  Colony seconds of the work.  The build's: the document times no recipe.  (A place that is no
   --  made fitting reads as a barrel's, as the colony's code had it: "if a shelf ... else".)
   Seconds_Built : constant array (Fitting) of Float :=
     [Ground       => Barrel_S,
      Floor        => Barrel_S,
      Shelf        => Shelf_S,
      Meat_Barrel  => Barrel_S,
      Water_Barrel => Barrel_S,
      Cover        => Barrel_S,
      Lean         => Barrel_S,
      Kept_Clear   => Barrel_S,
      Staging      => Barrel_S,
      Crib         => Barrel_S];

   ------------------------------------------------------------------ read from the rows

   type Fit_Line is record
      Made    : Boolean   := False;     --  the carpenter makes it
      Input   : Item_Kind := Nothing;   --  what is brought to its place: the row's
      Amount  : Positive  := 1;         --  how many of it: the row's, or the build's own
      Seconds : Float     := 0.0;       --  the work: the build's
   end record;

   function Fault (F : Fitting; What : String) return Fit_Line is
     (raise Program_Error
        with "Castle.Recipes: " & F'Image & ", made by " & Castle.Design.Id (Made_By_Recipe (F)) & ": " & What);

   function Row_Amount (F : Fitting) return Positive is
     (if Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Inputs (1).N > 0
      then Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Inputs (1).N
      else 1);

   function Line (F : Fitting) return Fit_Line is
     (if not Is_Made (F) then (Made => False, Input => Nothing, Amount => Amount_Built (F), Seconds => Seconds_Built (F))
      elsif Castle.Rows.Of_Fitting (F) not in Castle.Design.Thing_Id
        or else not Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Outputs (1).Any (Castle.Rows.Of_Fitting (F))
      then Fault (F, "the recipe does not give this fitting's thing")
      elsif Made_By (Made_By_Recipe (F)).Kind /= By_Trade or else Made_By (Made_By_Recipe (F)).Trade /= Fitter
      then Fault (F, "the row's maker is not the trade the build fits out by (" & Fitter'Image & ")")
      elsif Castle.Job_Ladder.Trades (Fitter).Skill /= Own_Skill (Fitter_Work)
      then Fault (F, "the skill its maker's row trains is not the one the work is timed by ("
                     & Own_Skill (Fitter_Work)'Image & ")")
      elsif Filled (Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Inputs) /= 1
      then Fault (F, "the row takes more than one kind, or none: the build brings one")
      elsif As_Kind (Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Inputs (1)) = Nothing
      then Fault (F, "the row takes a thing the stores hold no kind of")
      else (Made    => True,
            Input   => As_Kind (Castle.Design.Recipe_Rows (Made_By_Recipe (F)).Inputs (1)),
            Amount  => (if Amount_As_Built (F) then Amount_Built (F) else Row_Amount (F)),
            Seconds => Seconds_Built (F)));

   --  What the colony reads.
   Fittings : constant array (Fitting) of Fit_Line := [for F in Fitting => Line (F)];

   --  The first fitting that is made: what the colony takes for "a fitting" where none is next.
   First_Made : constant Fitting := Shelf;

   ------------------------------------------------------------------ the campfire a camp's people build

   --  (John, 2026-12-09: a stockpile designated a lumber yard, "where the serfs will build a little
   --  campfire there".)  What it is built of is its row's, amounts and all (make_campfire: 2 of rock,
   --  2 of wood): nothing of the build's stood here before it, so there is no amount of the build's
   --  to keep.  Held to the row when a program starts, and stopping it with what is wrong: that
   --  whoever needs it makes it (the row's "self"), that it gives the campfire, that every kind it
   --  takes is one the stores hold, and that each is rock or wood (the colony's Go_Yard_Fire_Build
   --  and Yard_Fire_Put bring and count those two and no other).  Not read from the row: what it "requires" (a tinderbox,
   --  which the build has none of: the square's fire is lit without one).  The square's own fire is
   --  not this: its hearth is the build's (Castle.Colony.Hearth_Stones, Hearth_Wood).
   Campfire_Recipe : constant Castle.Design.Recipe_Id := Castle.Design.Rec_Make_Campfire;

   function Campfire_Fault (What : String) return Natural is
     (raise Program_Error with "Castle.Recipes: the campfire, made by " & Castle.Design.Id (Campfire_Recipe) & ": " & What);

   --  How many of kind K the row takes: its slots that K fills, added up.
   function Campfire_Amount (K : Item_Kind; S : Positive := 1) return Natural is
     (if S > Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs'Last then 0
      else (if K /= Nothing and then Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs (S).N > 0
              and then As_Kind (Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs (S)) = K
            then Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs (S).N else 0)
           + Campfire_Amount (K, S + 1));

   function Campfire_Held (K : Item_Kind) return Natural is
     (if Made_By (Campfire_Recipe).Kind /= By_Need then Campfire_Fault ("the row's maker is not whoever needs it")
      elsif not Castle.Design.Recipe_Rows (Campfire_Recipe).Outputs (1).Any (Castle.Design.Thing_Campfire)
      then Campfire_Fault ("the recipe does not give the campfire")
      elsif (for some S of Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs => S.N > 0 and then As_Kind (S) = Nothing)
      then Campfire_Fault ("the row takes a thing the stores hold no kind of")
      elsif (for some S of Castle.Design.Recipe_Rows (Campfire_Recipe).Inputs =>
               S.N > 0 and then As_Kind (S) not in Stone | Wood)
      then Campfire_Fault ("the row takes a kind the colony does not bring to it (it brings rock and wood)")
      else Campfire_Amount (K));

   --  What the colony reads: of each kind, how many a campfire takes.
   Campfire : constant Per_Kind := [for K in Item_Kind => Campfire_Held (K)];

end Castle.Recipes;
