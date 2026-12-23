--  Every row of Castle.Design and its links, one a line: the tables as compiled.
--
--  The same lines as  tools/mechanics_tables.py --dump  prints from John's document itself;
--  tools/design_tables.sh sets the two side by side.  It reads nothing.
--
--    design_dump            the document's rows
--    design_dump --ties     what stands in the build tied to its row (Castle.Rows), as
--                           tools/mechanics_ties.py --dump  reads it from the source
--    design_dump --ladder   the jobs and trades that stand, each cell the colony reads of its row
--                           (Castle.Job_Ladder); tools/mechanics_ladder.py reads the same from the document
--    design_dump --goods    every thing of the document: where the stockyard keeps it and its stand-in; then
--                           every kind the colony has (Castle.Goods); tools/mechanics_goods.py reads the same
--    design_dump --recipes  every recipe of the document: who makes it and of what, in the build's terms; then
--                           every fitting the carpenter makes (Castle.Recipes); tools/mechanics_recipes.py
--                           reads the same
--    design_dump --plans    every building the build has a plan of, to the block: its size, its doors, its blocks
--                           by material and a hash of every block in the order it is laid, as it is designed
--                           and with every timber of its make; tools/mechanics_plans.py sets them beside the kept
--                           lines (docs/production/reference_runs/building_plans.txt) and his document
--    design_dump --zones    every zone and box the build has: its row and its size as the build has it; and the
--                           zone each building's row is in; tools/mechanics_zones.py sets them beside the document
with Ada.Characters.Handling; use Ada.Characters.Handling;
with Ada.Command_Line;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;           use Ada.Text_IO;
with Castle.Blocks;
with Castle.Buildings;
with Castle.Colony;
with Castle.Design;         use Castle.Design;
with Castle.Goods;
with Castle.Hash;
with Castle.Job_Ladder;
with Castle.Maps;
with Castle.Recipes;
with Castle.Rows;
use Castle;

procedure Design_Dump is

   function Img (N : Integer) return String is
      S : constant String := N'Image;
   begin
      return (if N >= 0 then S (S'First + 1 .. S'Last) else S);
   end Img;

   function Opt (S : String) return String is (if S = "" then "-" else S);
   function Yes (Flag : Boolean; Word : String) return String is (if Flag then " " & Word else "");

   --  The ids of a set's members, in the document's order, a space between; "-" for none.
   generic
      type Item is (<>);
      type Set is array (Item) of Boolean;
      with function Id (X : Item) return String is <>;
   function Listed (S : Set) return String;
   function Listed (S : Set) return String is
      R : Unbounded_String;
   begin
      for X in Item loop
         if S (X) then
            Append (R, (if Length (R) > 0 then " " else "") & Id (X));
         end if;
      end loop;
      return Opt (To_String (R));
   end Listed;

   function List is new Listed (Class_Id, Class_Set);
   function List is new Listed (Zone_Id, Zone_Set);
   function List is new Listed (Building_Id, Building_Set);
   function List is new Listed (Job_Id, Job_Set);
   function List is new Listed (Thing_Id, Thing_Set);
   function List is new Listed (Building_Use, Use_Set);

   function Ref (X : Class_Ref) return String is (if X = No_Class then "-" else Id (X));
   function Ref (X : Zone_Ref) return String is (if X = No_Zone then "-" else Id (X));
   function Ref (X : Building_Ref) return String is (if X = No_Building then "-" else Id (X));
   function Ref (X : Job_Ref) return String is (if X = No_Job then "-" else Id (X));
   function Ref (X : Source_Ref) return String is (if X = No_Source then "-" else Id (X));
   function Ref (X : Research_Ref) return String is (if X = No_Research then "-" else Id (X));
   function Ref (X : Grade_Ref) return String is (if X = No_Grade then "-" else Id (X));

   --  "2xwood|coal 1xiron_ore"
   function Text (S : Recipe_Slots) return String is
      R : Unbounded_String;
   begin
      for One of S loop
         if One /= No_Slot then
            Append (R, (if Length (R) > 0 then " " else "") & Img (One.N) & "x");
            declare
               First : Boolean := True;
            begin
               for T in Thing_Id loop
                  if One.Any (T) then
                     Append (R, (if First then "" else "|") & Id (T));
                     First := False;
                  end if;
               end loop;
            end;
         end if;
      end loop;
      return Opt (To_String (R));
   end Text;

   function Spill_Text (H : Hundredths) return String is
      R : Unbounded_String;
   begin
      for K in Skill_Id loop
         if H (K) > 0 then
            Append (R, (if Length (R) > 0 then " " else "") & Id (K) & ":" & Img (H (K)));
         end if;
      end loop;
      return Opt (To_String (R));
   end Spill_Text;

   function Level_Text (L : Skill_Levels) return String is
      R : Unbounded_String;
   begin
      for K in Skill_Id loop
         if L (K) > 0 then
            Append (R, (if Length (R) > 0 then " " else "") & Id (K) & ":" & Img (Integer (L (K))));
         end if;
      end loop;
      return Opt (To_String (R));
   end Level_Text;

   function Tier_Text (B : Building_Id) return String is
      R : Unbounded_String;
   begin
      for T in Tier_No loop
         if Building_Rows (B).Tiers (T) then
            Append (R, (if Length (R) > 0 then " " else "") & Img (Integer (T)) & ":" & Tier_Name (B, T));
         end if;
      end loop;
      return Opt (To_String (R));
   end Tier_Text;

   function Kind_Word (K : Source_Kind) return String is
     (case K is when Of_Flora => "flora", when Of_Fauna => "fauna", when Of_Deposits => "deposits");

   --  The ties.  A line for every literal of a list: "tie TABLE LITERAL id" ("-" for none); "mark TABLE
   --  LITERAL" for each one marked in a table of Booleans; "also SET ids" for a set of rows.
   function Ref (X : Thing_Ref) return String is (if X = No_Thing then "-" else Id (X));
   function List is new Listed (Source_Id, Source_Set);
   function List is new Listed (Recipe_Id, Recipe_Set);

   generic
      Table : String;
      type Index is (<>);
      with function Row (X : Index) return String;
   procedure Put_Ties;
   procedure Put_Ties is
   begin
      for X in Index loop
         Put_Line ("tie " & Table & " " & Index'Image (X) & " " & Row (X));
      end loop;
   end Put_Ties;

   generic
      Table : String;
      type Index is (<>);
      with function Marked (X : Index) return Boolean;
   procedure Put_Marks;
   procedure Put_Marks is
   begin
      for X in Index loop
         if Marked (X) then
            Put_Line ("mark " & Table & " " & Index'Image (X));
         end if;
      end loop;
   end Put_Marks;

   function Job_Tie (X : Colony.Job_Kind) return String is (Ref (Rows.Of_Job (X)));
   function Trade_Tie (X : Colony.Trade_Kind) return String is (Ref (Rows.Of_Trade (X)));
   function Skill_Tie (X : Colony.Skill_Kind) return String is (Id (Rows.Of_Skill (X)));
   function Item_Tie (X : Colony.Item_Kind) return String is (Ref (Rows.Of_Item (X)));
   function Zone_Tie (X : Colony.Zone_Kind) return String is (Ref (Rows.Of_Zone (X)));
   function Box_Tie (X : Colony.Box_Kind) return String is (Ref (Rows.Of_Box (X)));
   function Purpose_Tie (X : Colony.Pile_Purpose) return String is (Ref (Rows.Of_Purpose (X)));
   function Fitting_Tie (X : Colony.Fitting) return String is (Ref (Rows.Of_Fitting (X)));
   function Tree_Tie (X : Colony.Tree_Kind) return String is (Ref (Rows.Of_Tree (X)));
   function Building_Tie (X : Buildings.Building_Kind) return String is (Ref (Rows.Of_Building (X)));
   function Deposit_Tie (X : Maps.Deposit_Kind) return String is (Ref (Rows.Of_Deposit (X)));
   function Deposit_Mark (X : Maps.Deposit_Kind) return Boolean is (Rows.Of_Deposit_World_Only (X));
   function Water_Tie (X : Maps.Water_Kind) return String is (Ref (Rows.Of_Water (X)));
   function Material_Thing (X : Blocks.Material) return String is (Ref (Rows.Material_Thing (X)));
   function Material_Source (X : Blocks.Material) return String is (Ref (Rows.Material_Source (X)));
   function Material_Zone (X : Blocks.Material) return String is (Ref (Rows.Material_Zone (X)));
   function Material_Mark (X : Blocks.Material) return Boolean is (Rows.Material_World_Only (X));

   procedure Put_Jobs is new Put_Ties ("Of_Job", Colony.Job_Kind, Job_Tie);
   procedure Put_Trades is new Put_Ties ("Of_Trade", Colony.Trade_Kind, Trade_Tie);
   procedure Put_Skills is new Put_Ties ("Of_Skill", Colony.Skill_Kind, Skill_Tie);
   procedure Put_Items is new Put_Ties ("Of_Item", Colony.Item_Kind, Item_Tie);
   procedure Put_Zones is new Put_Ties ("Of_Zone", Colony.Zone_Kind, Zone_Tie);
   procedure Put_Boxes is new Put_Ties ("Of_Box", Colony.Box_Kind, Box_Tie);
   procedure Put_Purposes is new Put_Ties ("Of_Purpose", Colony.Pile_Purpose, Purpose_Tie);
   procedure Put_Fittings is new Put_Ties ("Of_Fitting", Colony.Fitting, Fitting_Tie);
   procedure Put_Trees is new Put_Ties ("Of_Tree", Colony.Tree_Kind, Tree_Tie);
   procedure Put_Buildings is new Put_Ties ("Of_Building", Buildings.Building_Kind, Building_Tie);
   procedure Put_Deposits is new Put_Ties ("Of_Deposit", Maps.Deposit_Kind, Deposit_Tie);
   procedure Put_Deposit_Marks is new Put_Marks ("Of_Deposit_World_Only", Maps.Deposit_Kind, Deposit_Mark);
   procedure Put_Waters is new Put_Ties ("Of_Water", Maps.Water_Kind, Water_Tie);
   procedure Put_Material_Things is new Put_Ties ("Material_Thing", Blocks.Material, Material_Thing);
   procedure Put_Material_Sources is new Put_Ties ("Material_Source", Blocks.Material, Material_Source);
   procedure Put_Material_Zones is new Put_Ties ("Material_Zone", Blocks.Material, Material_Zone);
   procedure Put_Material_Marks is new Put_Marks ("Material_World_Only", Blocks.Material, Material_Mark);

   --  The ladder (Castle.Job_Ladder).  A line for every job the build gives and every trade taken up by
   --  skill, a cell after each bar: what the colony reads, and whether it is the row's ("row"; "row
   --  followed" where the row names a trade and that trade's row was followed down to a given job)
   --  or the build's own where the build is not the row ("built").
   function Jobs_Of (M : Job_Ladder.Job_Mask) return String is
      S : Unbounded_String;
   begin
      for J in Colony.Job_Kind loop
         if M (J) then
            Append (S, (if Length (S) = 0 then "" else " ") & J'Image);
         end if;
      end loop;
      return (if Length (S) = 0 then "-" else To_String (S));
   end Jobs_Of;
   function Standing_Of (S : Job_Ladder.Standing) return String is
     (if not S.Housed then "-"
      elsif S.Fisher_Hut then S.House'Image & "@FISHER_HUT"
      else S.House'Image);

   procedure Put_Ladder is
   begin
      for J in Colony.Job_Kind loop
         if Rows.Of_Job (J) in Job_Id then
            Put_Line ("job " & J'Image & " | row " & Id (Rows.Of_Job (J)) & " | skill " & Job_Ladder.Job_Skills (J)'Image & " row");
         end if;
      end loop;
      for T in Colony.Trade_Kind loop
         if Rows.Of_Trade (T) in Job_Id then
            declare
               L : Job_Ladder.Trade_Line renames Job_Ladder.Trades (T);
               R : constant Job_Id := Rows.Of_Trade (T);
            begin
               Put_Line
                 ("trade " & T'Image & " | row " & Id (R)
                  & " | from " & Jobs_Of (L.Rises_From) & (if Job_Ladder.Direct (R) then " row" else " row followed")
                  & " | named " & L.Base'Image
                  & " | skill " & L.Skill'Image & " row"
                  & " | stands " & Standing_Of (L.Stands) & (if Job_Ladder.Stands_As_Built (T) then " built" else " row"));
            end;
         end if;
      end loop;
   end Put_Ladder;

   --  The goods (Castle.Goods).  A line for every thing of the document: where the stockyard keeps it
   --  and what it is shown as with no model of its own.  Then a line for every kind the colony has:
   --  where it is kept, and whether that is its row's ("row"), the build's own where the build is not
   --  the row ("built"), or it has no row.
   procedure Put_Goods is
   begin
      for T in Thing_Id loop
         Put_Line ("thing " & Id (T) & " | place " & To_Lower (Goods.Place (T)'Image)
                   & " | stand-in " & To_Lower (Goods.Stand_In'Image (Goods.Shown_As (T))));
      end loop;
      for K in Colony.Item_Kind loop
         Put_Line ("kind " & K'Image & " | row " & Ref (Rows.Of_Item (K))
                   & " | kept " & To_Lower (Goods.Kept (K)'Image)
                   & (if Goods.Kept_As_Built (K) then " built" elsif Rows.Of_Item (K) in Thing_Id then " row" else ""));
      end loop;
   end Put_Goods;

   --  The recipes (Castle.Recipes).  A line for every recipe of the document: who makes it as the build
   --  has them, and each of its inputs as a kind the stores hold ("-": none of what the slot takes is
   --  one).  Then a line for every fitting the carpenter makes: its recipe, what is brought (the
   --  row's), how many (the row's, "row", or the build's own, "built") and the work's seconds (the
   --  build's: the document times no recipe).
   procedure Put_Recipes is
      use type Colony.Item_Kind;
      function Ins (R : Recipe_Id) return String is
         S : Unbounded_String;
      begin
         for Slot of Recipe_Rows (R).Inputs loop
            if Slot.N > 0 then
               Append (S, " " & (if Recipes.As_Kind (Slot) = Colony.Nothing then "-" else Recipes.As_Kind (Slot)'Image));
            end if;
         end loop;
         return (if Length (S) = 0 then " none" else To_String (S));
      end Ins;
   begin
      for R in Recipe_Id loop
         declare
            M : constant Recipes.Maker := Recipes.Made_By (R);
         begin
            Put_Line ("recipe " & Id (R) & " | by "
                      & (case M.Kind is
                            when Recipes.By_Nobody => "nobody",
                            when Recipes.By_Need   => "need",
                            when Recipes.By_Trade  => "trade " & M.Trade'Image,
                            when Recipes.By_Job    => "job " & M.Job'Image)
                      & " | in" & Ins (R)
                      & (if R = Rec_Fish_Lake then " | fish" & Recipes.Lake_Catch'Image else ""));
         end;
      end loop;
      for F in Colony.Fitting loop
         if Recipes.Fittings (F).Made then
            Put_Line ("fitting " & F'Image & " | recipe " & Id (Recipes.Made_By_Recipe (F))
                      & " | by " & Recipes.Fitter'Image
                      & " | in " & Recipes.Fittings (F).Input'Image & " row"
                      & " | amount " & Img (Recipes.Fittings (F).Amount)
                      & (if Recipes.Amount_As_Built (F) then " built" else " row")
                      & " | seconds " & Img (Integer (Recipes.Fittings (F).Seconds)) & " built");
         else
            Put_Line ("fitting " & F'Image & " | not made");
         end if;
      end loop;
   end Put_Recipes;

   --  The plans (Castle.Buildings).  A line for every plan the build has, as it is designed ("plain")
   --  and with every timber of its make ("timbered": the roof's trusses, a ridge beam, a window's sill
   --  from post to post): which kind and row it is, its size in metres, its doors and windows, how
   --  many blocks, how many of each material, the things those are laid from by the ties, and a hash
   --  of every block (where, what, in which stage, its state) in the order it is laid.  A hovel's is
   --  its seed's: two hundred are taken together, their seeds spread over every bit (Castle.Hash.Mix
   --  of 1 to 200: a hovel's depth is read from a seed's second byte, which the seeds 1 to 200
   --  themselves all have empty), and how many of them are of each depth is printed.
   procedure Put_Plans is
      use type Castle.Hash.U64;
      use type Blocks.Material;
      use type Buildings.Building_Kind;
      type Counts is array (Blocks.Material) of Natural;
      N    : Counts := [others => 0];
      All_N : Natural := 0;
      H    : Castle.Hash.U64 := 16#CBF2_9CE4_8422_2325#;
      procedure Mix (V : Integer) is
      begin
         H := (H xor Castle.Hash.U64'Mod (V)) * 16#0000_0100_0000_01B3#;
      end Mix;
      procedure Put (Bx, By, Bz : Integer; M : Blocks.Material; S : Buildings.Stage; State : Natural) is
      begin
         N (M) := N (M) + 1;
         All_N := All_N + 1;
         Mix (Bx);
         Mix (By);
         Mix (Bz);
         Mix (Blocks.Material'Pos (M));
         Mix (Buildings.Stage'Pos (S));
         Mix (State);
      end Put;
      procedure Lay is new Buildings.Blueprint (Put);
      --  quarter metres as metres: 48 is "12", 22 is "5.5", 21 is "5.25"
      function M4 (B : Integer) return String is
        (Img (B / 4) & (case B mod 4 is when 1 => ".25", when 2 => ".5", when 3 => ".75", when others => ""));
      function Hex return String is
         X  : Castle.Hash.U64 := H;
         D  : constant String := "0123456789abcdef";
         R  : String (1 .. 16);
      begin
         for K in reverse R'Range loop
            R (K) := D (Natural (X mod 16) + 1);
            X := X / 16;
         end loop;
         return R;
      end Hex;
      function Timbered (F : Buildings.House) return Buildings.House is
         G : Buildings.House := F;
      begin
         G.Truss := True;
         G.Sill := True;
         G.Jambs := False;
         G.Ridge := True;
         G.Full := True;
         return G;
      end Timbered;
      procedure Tail (K : Buildings.Building_Kind) is
         Things : Thing_Set := [others => False];
         Line   : Unbounded_String;
         Loose  : Unbounded_String;
      begin
         for M in Blocks.Material loop
            if N (M) > 0 and then M /= Blocks.Air then
               Append (Line, " " & M'Image & " " & Img (N (M)));
               if Rows.Material_Thing (M) in Thing_Id then
                  Things (Rows.Material_Thing (M)) := True;
               else
                  Append (Loose, " " & M'Image);
               end if;
            end if;
         end loop;
         Put_Line (" | row " & Ref (Rows.Of_Building (K)) & " | blocks " & Img (All_N - N (Blocks.Air)) & " |" & To_String (Line)
                   & " | things " & List (Things) & " | no thing" & (if Length (Loose) = 0 then " -" else To_String (Loose))
                   & " | hash " & Hex);
         N := [others => 0];
         All_N := 0;
         H := 16#CBF2_9CE4_8422_2325#;
      end Tail;
      procedure One (Name : String; F : Buildings.House) is
      begin
         for Make in 1 .. 2 loop
            Lay (if Make = 1 then F else Timbered (F));
            Put ("plan " & Name & (if Make = 1 then " plain" else " timbered") & " | kind " & F.Kind'Image
                 & " | size " & M4 (F.W) & " x " & M4 (F.D) & " m | walls " & M4 (F.Wall_H) & " m | openings " & Img (F.Open_N));
            Tail (F.Kind);
         end loop;
      end One;
      W_Lo, D_Lo : Integer := Integer'Last;
      W_Hi, D_Hi : Integer := 0;
      Deeper     : array (0 .. 8) of Natural := [others => 0];   --  how many are so much deeper than the least for their width
   begin
      for Make in 1 .. 2 loop
         for K in Castle.Hash.U64 range 1 .. 200 loop
            declare
               F : constant Buildings.House := Buildings.Design (Castle.Hash.Mix (K));
               More : constant Integer := F.D - Buildings.Min_Depth (F.W);
            begin
               if Make = 1 and then More in Deeper'Range then
                  Deeper (More) := Deeper (More) + 1;
               end if;
               W_Lo := Integer'Min (W_Lo, F.W);
               W_Hi := Integer'Max (W_Hi, F.W);
               D_Lo := Integer'Min (D_Lo, F.D);
               D_Hi := Integer'Max (D_Hi, F.D);
               Lay (if Make = 1 then F else Timbered (F));
            end;
         end loop;
         Put ("plan hovels_200" & (if Make = 1 then " plain" else " timbered") & " | kind HOVEL"
              & " | size " & M4 (W_Lo) & " to " & M4 (W_Hi) & " x " & M4 (D_Lo) & " to " & M4 (D_Hi) & " m | walls - | openings -"
              & " | deeper" & Deeper (0)'Image & Deeper (1)'Image & Deeper (2)'Image);
         Tail (Buildings.Hovel);
      end loop;
      One ("storehouse_10_by_5", Buildings.Storehouse_Design);
      One ("storehouse_12_by_8", Buildings.Storehouse_Design (Buildings.Store_W_New_B, Buildings.Store_D_New_B));
      One ("stable", Buildings.Stalls_Design);
      One ("shelter", Buildings.Shelter_Design);
      One ("raised_crib", Buildings.Granary_Design);
      for F in Colony.Fitting loop
         if Rows.Of_Fitting (F) in Thing_Id then
            Put_Line ("fitting " & F'Image & " | thing " & Ref (Rows.Of_Fitting (F)));
         end if;
      end loop;
   end Put_Plans;

   --  The zones (Castle.Colony's Zone_Kind and Box_Kind, the square).  A line for every zone kind and
   --  every box the build has: its row, and a box's size as the build puts it down (along its path and
   --  back from it).  The square: its side, and with its footpath round it.  Then every building kind:
   --  its row and the zone that row is in.
   procedure Put_Zone_Lines is
      --  metres as the build has them, to the quarter: 10.0 is "10", 12.5 is "12.5"
      function M (X : Float) return String is
         Q : constant Integer := Integer (X * 4.0);
      begin
         return Img (Q / 4) & (case Q mod 4 is when 1 => ".25", when 2 => ".5", when 3 => ".75", when others => "");
      end M;
   begin
      for Z in Colony.Zone_Kind loop
         Put_Line ("zone " & Z'Image & " | row " & Ref (Rows.Of_Zone (Z)));
      end loop;
      for P in Colony.Pile_Purpose loop
         Put_Line ("purpose " & P'Image & " | row " & Purpose_Tie (P));
      end loop;
      for B in Colony.Box_Kind loop
         Put_Line ("box " & B'Image & " | row " & Ref (Rows.Of_Box (B))
                   & " | along " & M (Colony.Box_Side_M (B)) & " m | back " & M (Colony.Box_Deep_M (B)) & " m");
      end loop;
      Put_Line ("square | row " & Ref (Rows.Of_Zone (Colony.Camp_Zone)) & " | side " & M (Colony.Square_Side_M)
                & " m | with its path " & M (Colony.Square_Side_M + 2.0 * Colony.Path_Width_M) & " m");
      for K in Buildings.Building_Kind loop
         Put_Line ("building " & K'Image & " | row " & Ref (Rows.Of_Building (K))
                   & " | zone " & (if Rows.Of_Building (K) in Building_Id
                                   then Id (Building_Rows (Rows.Of_Building (K)).Zone) else "-"));
      end loop;
   end Put_Zone_Lines;

begin
   if Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--zones" then
      Put_Zone_Lines;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--plans" then
      Put_Plans;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--recipes" then
      Put_Recipes;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--goods" then
      Put_Goods;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--ladder" then
      Put_Ladder;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--ties" then
      --  (the tables in the order src/castle-rows.ads has them)
      Put_Jobs;
      Put_Trades;
      Put_Skills;
      Put_Items;
      Put_Zones;
      Put_Boxes;
      Put_Purposes;
      Put_Fittings;
      Put_Trees;
      Put_Buildings;
      Put_Deposits;
      Put_Deposit_Marks;
      Put_Waters;
      Put_Material_Things;
      Put_Material_Sources;
      Put_Material_Zones;
      Put_Material_Marks;
      Put_Line ("also Built_Otherwise_Buildings " & List (Rows.Built_Otherwise_Buildings));
      Put_Line ("also Built_Otherwise_Things " & List (Rows.Built_Otherwise_Things));
      Put_Line ("also Built_Otherwise_Sources " & List (Rows.Built_Otherwise_Sources));
      Put_Line ("also World_Only_Sources " & List (Rows.World_Only_Sources));
      Put_Line ("also Built_Recipes " & List (Rows.Built_Recipes));
      return;
   elsif Ada.Command_Line.Argument_Count /= 0 then
      Put_Line ("design_dump [--ties | --ladder | --goods | --recipes | --plans | --zones]");
      Ada.Command_Line.Set_Exit_Status (2);
      return;
   end if;
   Put_Line ("version " & Document_Version);
   Put_Line ("counts class" & Integer'Image (Class_Id'Range_Length)
             & " skill" & Integer'Image (Skill_Id'Range_Length)
             & " tier" & Integer'Image (Tier_No'Range_Length)
             & " zone" & Integer'Image (Zone_Id'Range_Length)
             & " building" & Integer'Image (Building_Id'Range_Length)
             & " job" & Integer'Image (Job_Id'Range_Length)
             & " thing" & Integer'Image (Thing_Id'Range_Length)
             & " source" & Integer'Image (Source_Id'Range_Length)
             & " recipe" & Integer'Image (Recipe_Id'Range_Length));
   for X in Class_Id loop
      Put_Line ("class " & Id (X) & " | " & Name (X) & " | tier " & Img (Class_Rows (X).Tier)
                & " | housing " & Id (Class_Rows (X).Housing) & " |" & Yes (Class_Rows (X).Paid, "paid"));
   end loop;
   for X in Skill_Id loop
      Put_Line ("skill " & Id (X) & " | " & Name (X) & " | spill " & Spill_Text (Skill_Rows (X).Spill)
                & " |" & Yes (Skill_Rows (X).Capped, "capped"));
   end loop;
   for X in Rank_Id loop
      Put_Line ("rank " & Id (X) & " | " & Img (Integer (Rank_From (X))) & " to "
                & Img (if X = Rank_Id'Last then Integer (Skill_Level'Last) else Integer (Rank_From (Rank_Id'Succ (X))) - 1)
                & " | grade " & Ref (Rank_Grade (X)));
   end loop;
   for X in Tier_No loop
      Put_Line ("tier " & Img (Integer (X)) & " " & Id (X) & " | " & Name (X)
                & " | of " & List (Tier_Rows (X).Materials) & " | by " & List (Tier_Rows (X).Built_By)
                & " | for " & List (Tier_Rows (X).For_Class));
   end loop;
   for X in Zone_Id loop
      declare
         Z : Zone_Row renames Zone_Rows (X);
      begin
         Put_Line ("zone " & Id (X) & " | " & Name (X) & " | buildings " & List (Z.Buildings)
                   & " |" & Yes (Z.By_Player, "player") & " | role " & Id (Z.Role)
                   & " | node " & Opt (Node_Name (X)) & " | stores " & List (Z.Stores)
                   & " | work " & List (Z.Work) & " | grows " & List (Z.Grows)
                   & " | upgrades " & List (Z.Upgrade_Materials));
      end;
   end loop;
   for X in Building_Id loop
      declare
         B : Building_Row renames Building_Rows (X);
      begin
         Put_Line ("building " & Id (X) & " | " & Name (X) & " | zone " & Id (B.Zone)
                   & " | also " & List (B.Also_In) & " | uses " & List (B.Uses) & " | jobs " & List (B.Jobs)
                   & " | tiers " & Tier_Text (X) & " | occupants " & Ref (B.Occupants)
                   & " | capacity " & Img (B.Capacity) & " | furniture " & List (B.Furniture)
                   & " | wanted " & List (B.Wanted) & " | livestock " & List (B.Livestock)
                   & " | by " & Ref (B.Built_By) & " | of " & List (B.Materials)
                   & " | research " & Ref (B.Research) & " |"
                   & Yes (B.Players, "players") & Yes (B.Noxious, "noxious") & Yes (B.Proposed, "proposed"));
      end;
   end loop;
   for X in Job_Id loop
      declare
         J : Job_Row renames Job_Rows (X);
      begin
         Put_Line ("job " & Id (X) & " | " & Name (X) & " | " & Plain (X) & " | " & Opt (Legacy (X))
                   & " | class " & Id (J.Class) & " | branch " & Id (J.Branch)
                   & " | from " & List (J.Rises_From) & " | reverts " & Ref (J.Reverts_To)
                   & " | at " & Ref (J.At_Building) & " | also " & List (J.Also_At)
                   & " | zone " & Ref (J.At_Zone) & " | trains " & Id (J.Trains)
                   & " | requires " & Level_Text (J.Requires) & " | kit " & List (J.Kit)
                   & " | grade " & Ref (J.Max_Grade) & " | research " & Ref (J.Research) & " |"
                   & Yes (J.Opening, "opening") & Yes (J.Appointed, "appointed") & Yes (J.Wage, "wage")
                   & Yes (J.Arrives, "arrives"));
      end;
   end loop;
   for X in Thing_Id loop
      declare
         T : Thing_Row renames Thing_Rows (X);
      begin
         Put_Line ("thing " & Id (X) & " | " & Name (X) & " | " & Opt (Legacy (X)) & " | " & Id (T.Category)
                   & " | in " & Id (T.Stored_In) & " | research " & Ref (T.Research) & " |"
                   & Yes (T.Perishable, "perishable") & Yes (T.Graded, "graded") & Yes (T.Proposed, "proposed"));
      end;
   end loop;
   for X in Source_Id loop
      declare
         S : Source_Row renames Source_Rows (X);
      begin
         Put_Line ("source " & Id (X) & " | " & Name (X) & " | " & Kind_Word (S.Kind)
                   & " | yields " & List (S.Yields) & " | by " & List (S.Worked_By) & " | zone " & Ref (S.Zone));
      end;
   end loop;
   for X in Recipe_Id loop
      declare
         R : Recipe_Row renames Recipe_Rows (X);
      begin
         Put_Line ("recipe " & Id (X) & " | job " & Ref (R.Job) & " | at " & Ref (R.At_Place)
                   & " | source " & Ref (R.Source) & " | in " & Text (R.Inputs) & " | out " & Text (R.Outputs)
                   & " | needs " & Text (R.Needs) & " | optional " & Text (R.Optional)
                   & " | grade " & Ref (R.Grade) & " | season " & Opt (Season_Words (X))
                   & " | research " & Ref (R.Research) & " |"
                   & Yes (R.By_Self, "self") & Yes (R.Irrigated, "irrigated"));
      end;
   end loop;
end Design_Dump;
