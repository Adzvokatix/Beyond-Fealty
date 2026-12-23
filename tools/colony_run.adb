--  The colony on the real world with no window: the generated world is
--  streamed in round the homestake as the game streams it, and the colony
--  steps on its fixed clock as fast as the machine goes.  Nothing is drawn
--  and nothing waits on real time, so the same command line gives the same
--  run to the last unit, on any machine and with any number of workers: the
--  last line is a hash of the colony's save blob to prove it.  For phase
--  gates, measurements and the reference run.
--
--    colony_run [--seed N] [--day D] [--time HOUR] --days N
--               [--log-hours H] [--workers N] [--load FILE] [--save FILE]
--               and the colony's own options (Castle.Scenario): --stake X Y,
--               --path, --stockpile, --camp, --gatherers N ..., --supply ...
--
--  --expect HASH makes the run a test: it exits 1 unless the final state
--  hash starts with HASH.
--  --days N runs N game days (fractions allowed) from --day D (20) at
--  --time HOUR (15), or from where --load FILE left off.  --save FILE
--  writes a save the game opens (--load FILE there).
--  --farm-totals counts food and seed movements between two thaws.
--  --hearth-stats follows the family hand and the fire. --save-hearth PREFIX
--  writes the first carry, open cover, lit hearth and occupied warm bed.
--  --early-stats counts timber walks and whole camp trips. --save-early
--  PREFIX captures the first hitch, load, tow, delivery and return.
--  --dressing-stats follows each spadeful from bed to heap to field.
--  --save-dressing PREFIX saves the first sweep, loaded walk, tip and
--  recovery, then the field pickup, walk, throw and finished section.
--  --pallet-stats traces every tick of laying a bed. --save-pallet PREFIX
--  captures the first early, middle and late poses at second boundaries.
--  --pallet-ticks steps by twentieths for finer captures, a separate run
--  like --leaf-stats. Use --days 0 --pallet-stats to inspect a saved pose.
--  --hive-stats follows the keeper between bench and tree. With
--  --save-apiary PREFIX write the first of each pose to PREFIX-POSE.castle.
--  --granary-stats follows a farmstead's granary from its order: each stage
--  as it begins and who is at it, what it holds as that changes, and whether
--  anybody was ever within its walls. --granary-track: and each move of its crew.
--  --until-yard-wall, --until-stable-wall and --until-pile-wall stop at
--  a terrain rebuild with the requested retaining wall underway.
--  --until-pile-ground and --until-pile-clearing do the same at
--  stockpiles placed before the first tick.
--
--  Not the game's: live water does not move here (ponds and rivers rest as
--  generated), and stacks are rebuilt after edits every Rebuild_S colony
--  seconds, all at once, where the game rebuilds them as workers come free.
--  So a run here and the same start in the game agree in kind, not to the
--  unit.
--
--  Measuring what the ground costs to keep (2026-11-14):
--  --ground-stacks N brings in the ground within N stacks of the stake
--  (8 m each; 400 is the whole map) in place of the colony's own reach, in
--  batches.  The colony is told its own ground all the same (the stacks
--  within its reach and five more of the stake's: Set_Ground_Stacks) and
--  reads nothing beyond it, so a run with the whole map in ends in the very
--  state of a run on the colony's own ground (tools/stress.sh holds it to
--  that: it stands in for the game, which holds the whole map).  Before
--  2026-11-14 it was another run: the colony read whatever was loaded, and
--  with the whole map in its routes looked the whole map over (the band's
--  41 days took 85 s for 5.5).  --mem says, once the ground is in, what
--  is kept of every stack that is in, counted by part, and what the process
--  holds.  --no-mesh has the workers make no meshes (the runner throws them
--  away anyway: the run is the same and the ground comes in sooner).
--  --full-summaries keeps each stack's ground summary whole, as it was
--  before it was kept small: the run must be the same (tools/stress.sh).
--  --whole-bricks writes every fine brick whole, likewise.
--
--  A run loaded from a save carries on exactly as the run that wrote it
--  would have, but only from a save taken on a rebuild: its length a whole
--  number of Rebuild_S colony seconds (1/48 of a game day).  The rebuilds
--  are counted from the start of each run, and a loaded run has all its
--  edited ground rebuilt at the start; taken between two rebuilds, the
--  loaded run knows of that ground up to Rebuild_S seconds sooner than the
--  other would have, and the two part some time later (--save says so).
with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Environment_Variables;
with Ada.Real_Time;         use Ada.Real_Time;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;           use Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Ada.Exceptions;
with GNAT.OS_Lib;
with GNAT.Traceback.Symbolic;
with Interfaces;            use Interfaces;
with System.Multiprocessors;
with Castle.Actions;
with Castle.Blocks;         use Castle.Blocks;
with Castle.Buildings;
with Castle.Chunks;
with Castle.Climate;
with Castle.Colony;
with Castle.Poses;
with Castle.Arable;
with Castle.Piles;
with Castle.Construction;
with Castle.Equipment;
with Castle.Workrooms;
with Castle.Dims;           use Castle.Dims;
with Castle.Doors;
with Castle.Edits;
with Castle.Fields;
with Castle.Flora;
with Castle.Hash;
with Castle.Herds;
with Castle.Hunting_Grounds;
with Castle.Maps;
with Ada.Numerics.Elementary_Functions;
with Castle.Math;           use Castle.Math;
with Castle.Canvas;
with Castle.Caravan;
with Castle.Angling;
with Castle.Rack_Delivery;
with Castle.Nav;
with Castle.Saves;
with Castle.Scenario;
with Castle.Streaming;
with Castle.Text;           use Castle.Text;
with Castle.Views;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Colony_Run is
   use type Castle.Streaming.Result_Access;
   use type Castle.Saves.Blob_Access;

   Rebuild_S : constant := 30;      --  colony seconds between rebuilds of edited stacks
   --  the game's colony ground: as far as the colony's reach, which is its
   --  work radius until the band looks further afield
   Ground_Stacks : Natural := 0;    --  --ground-stacks N (measuring): this much ground in, whatever the colony reaches
   --  the colony's own ground, which it is told of (Castle.Colony.Set_Ground_Stacks) and reads nothing beyond
   function Own_R return Integer is (Integer (Castle.Colony.Ground_Reach_M / 8.0) + 5);
   Own_Was : Integer := 0;          --  the most it has been
   function Ground_R return Integer is (if Ground_Stacks > 0 then Integer'Max (Ground_Stacks, Own_R) else Own_R);
   Ground_Was : Integer := 0;       --  what it was when the ground was last brought in

   W         : Castle.Maps.World;
   Seed      : Castle.Hash.U64 := 1;
   --  Recorded layouts pin the old quarry and its exact hunting times.
   Scn       : Castle.Scenario.Setup := (World_Deer => False, others => <>);
   Day_Set : Boolean := False;
   Start_Day : Float := 20.0;
   Start_Hour : Float := 15.0;
   Days      : Float := 1.0;
   Log_Hours : Float := 0.0;
   Who       : Boolean := False;   --  --who: with each of those lines, what each of the band is doing
   Raze_K    : Natural := 0;       --  --raze K HOURS: house K marked for razing that many game hours into the run
   Raze_At_S : Natural := 0;       --  (if nobody owns it then: said either way)
   --  --later HOURS ORDER ...: an order of the player's given that many game hours into the run, through
   --  the action table as a click gives it (a second pull of housing days in, a path drawn on from the
   --  square, a stockpile removed): what a colony founded with everything at once never meets.
   --    housing-pull X0 Y0 X1 Y1 ROWS     path X0 Y0 X1 Y1     stockpile-box X Y WAY
   --    fisher-hut X Y WAY     no-fisher-hut X Y
   --    pause-hut X Y          reopen-hut X Y
   --    remove-stockpile ZONE             job MEMBER JOB          stockyard-box X Y WAY     stable-box X Y WAY
   --    fishing X Y                       no-fishing X Y (permit or withdraw fishing on a bank)
   --    remove-path X Y                   lumber-yard X Y (the stockpile whose ground that is, designated)
   --    farmstead X Y (receive seed and farm produce)
   --    orchard X Y (pick and keep nearby fruit)
   --    expand-farm X Y (request the next three strips)
   --    long-strips X Y, short-strips X Y (allow 36 m or 16 m on future surveys)
   --    counsel (ask the priest for a household visit, or repeat today's report)
   --    apiary X Y, no-apiary X Y (order or remove the orchard bench)
   --    granary X Y, no-granary X Y (at a farmstead: ordered, or ordered down)
   --    no-lumber-yard X Y, no-farmstead X Y, no-orchard X Y (return to mixed storage)
   --    craft-quarter X Y or no-craft-quarter X Y (on a housing area)
   --    spare-furniture or no-spare-furniture (keep one of each at the storehouse)
   --    wood-reserve N, meat-reserve N, winter-store DAYS (change the order, including after loading)
   --  and orders no player gives, to lay one thing before another in a test (2026-12-11, a stockpile's
   --  walls: tools/pile_walls.sh), and one that leaves the band no stone to be had from then on:
   --    pile-walls-now (every stockpile's walls laid on the spot, the stone from nowhere: Build_Pile_Walls_Now)
   --    pile-ground-now (every stockpile's ground still to make level made so on the spot, by nobody:
   --    Make_Pile_Ground_Now; its walls are asked only beside ground that is made)
   --    paths-now (every stretch of path planned laid on the spot: Build_Paths_Now)
   --    strike-down MEMBER (for the checks, die where the member stands)
   --    supply-wood N (try to fill N logs of space in the existing stores)
   --    stone-from METRES (stone taken no nearer the stake than that from then on: Set_Stone_From)
   type Later_Kind is
     (Later_Pull, Later_Path, Later_Box, Later_Yard, Later_Remove, Later_Job, Later_Stable, Later_Unpath, Later_Road,
      Later_Hut, Later_Post, Later_Fishing, Later_Lumber, Later_Farm, Later_Lodge, Later_Expand, Later_Length, Later_Orchard, Later_Apiary, Later_Granary, Later_Craft, Later_Furniture,
      Later_Reserve, Later_Meat_Reserve, Later_Winter_Store, Later_Counsel, Later_Walls_Now, Later_Paths_Now,
      Later_Stone_From, Later_Ground_Now, Later_Supply_Wood, Later_Strike);
   type Later_Values is array (1 .. 5) of Float;
   type Later_Order is record
      At_S : Natural := 0;
      Kind : Later_Kind := Later_Pull;
      V    : Later_Values := [others => 0.0];
      Job  : Castle.Colony.Job_Kind := Castle.Colony.Unassigned;
   end record;
   Later   : array (1 .. 16) of Later_Order;
   Later_N : Natural := 0;
   Removed_Seen : Natural := 0;     --  (stockpiles gone so far: said as each goes)
   Floating  : Boolean := False;   --  --floating: at the end, plants standing over air near the stake (grass in the air)
   Workers   : Positive := Positive'Max (1, Positive (System.Multiprocessors.Number_Of_CPUs) - 1);
   Load_Path, Save_Path, Expect : Unbounded_String;
   Climb_Path, Cart_Path, Gable_Path, Corner_Path : Unbounded_String;
   Shaft_Path, Crock_Path, Camp_Meal_Path, Stack_Path, Site_Drop_Path, Foot_Drop_Path : Unbounded_String;
   Stack_Kind : Castle.Colony.Item_Kind := Castle.Colony.Nothing;
   Crock_Stats, Cargo_Stats : Boolean := False;
   Want_Swing : Boolean := False;
   After_Gable : Natural := 0;
   After_Climb : Natural := 0;
   Hours     : Long_Float := 0.0;
   Climate   : Castle.Climate.State;
   Clock_S   : Natural := 0;            --  the run's second being stepped

   type Stack_State is (None, Asked, In_Place);
   States  : array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Stack_State := [others => [others => None]];
   Waiting : Natural := 0;          --  stacks asked for and not yet back
   Dirty   : array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Boolean := [others => [others => False]];
   Any_Dirty : Boolean := False;
   --  (the stacks the colony has written to since the land was last put back: Land_Back)
   Touched : array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Boolean := [others => [others => False]];
   Rebuilt : Natural := 0;
   Wider   : Natural := 0;          --  times the colony's ground was widened

   function Material_At (Bx, By, Bz : Integer) return Material is
     (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat);

   function Colony_Tree (I, J : Integer) return Castle.Colony.Tree_Info is
      T : constant Castle.Flora.Tree := Castle.Flora.Tree_At (W, I, J);
   begin
      if not T.Valid then
         return (others => <>);
      end if;
      return (Valid => True,
              Kind => (case T.Kind is
                          when Castle.Flora.Broadleaf | Castle.Flora.Aspen => Castle.Colony.Broadleaf,
                          when Castle.Flora.Spruce | Castle.Flora.Pine     => Castle.Colony.Conifer,
                          when Castle.Flora.Apple                          => Castle.Colony.Apple),
              Bx => T.Bx, By => T.By, Bz => T.Bz, Trunk_W => T.Trunk_W, Trunk_H => T.Trunk_H);
   end Colony_Tree;

   procedure Colony_Tree_Shape
     (I, J  : Integer;
      Visit : not null access procedure (Bx, By, Bz : Integer; M : Material)) is
   begin
      Castle.Flora.Tree_Blocks (Castle.Flora.Tree_At (W, I, J), Visit);
   end Colony_Tree_Shape;

   --  The colony's edits: into the edit store, as the game's are.
   procedure Colony_Write (Bx, By, Bz : Integer; B : Block) is
   begin
      if Bx not in 0 .. Size_B - 1 or else By not in 0 .. Size_B - 1 or else Bz not in 0 .. Height_B - 1 then
         return;
      end if;
      Castle.Edits.Set (Bx, By, Bz, B);
      Castle.World_Blocks.Note_Edit (Bx, By);
      Castle.World_Blocks.Reground (Bx, By, Bz, Bz);
      for CX in Integer'Max (0, Bx - 1) / Chunk_B .. Integer'Min (Size_B - 1, Bx + 1) / Chunk_B loop
         for CY in Integer'Max (0, By - 1) / Chunk_B .. Integer'Min (Size_B - 1, By + 1) / Chunk_B loop
            Dirty (CX, CY) := True;
            Touched (CX, CY) := True;
            Any_Dirty := True;
         end loop;
      end loop;
   end Colony_Write;

   procedure Ask (CX, CY : Integer) is
   begin
      Castle.Streaming.Wanted (CX, CY) := True;
      Castle.Streaming.Request (CX, CY, 0.0, Castle.Water.View_Of (CX, CY), Castle.Water.Version (CX, CY));
      Waiting := Waiting + 1;
   end Ask;

   --  Wait for every stack asked for: each goes in as the game keeps it.
   procedure Take_All is
      Res : Castle.Streaming.Result_Access;
   begin
      while Waiting > 0 loop
         Castle.Streaming.Poll (Res);
         if Res = null then
            delay 0.000_2;
         else
            Waiting := Waiting - 1;
            if Res.Gen /= Castle.Edits.Generation (Res.CX, Res.CY) then   --  (never: nothing edits while we wait)
               Ask (Res.CX, Res.CY);
            end if;
            Castle.World_Blocks.Keep (Res.CX, Res.CY, Res.Packed, Res.Gen, Res.Summary);
            States (Res.CX, Res.CY) := In_Place;
            Castle.Streaming.Free (Res);
         end if;
      end loop;
   end Take_All;

   --  The ground within Ground_R stacks of (Xm, Ym), in.
   procedure Load_Ground (Xm, Ym : Float) is
      SX : constant Integer := Integer (Float'Floor (Xm / 8.0));
      SY : constant Integer := Integer (Float'Floor (Ym / 8.0));
   begin
      Ground_Was := Ground_R;
      for Dy in -Ground_R .. Ground_R loop
         for Dx in -Ground_R .. Ground_R loop
            if Dx * Dx + Dy * Dy <= Ground_R * Ground_R
              and then SX + Dx in 0 .. Chunks_XY - 1 and then SY + Dy in 0 .. Chunks_XY - 1
              and then States (SX + Dx, SY + Dy) = None
            then
               States (SX + Dx, SY + Dy) := Asked;
               Ask (SX + Dx, SY + Dy);
               --  (in batches still.  A great deal of ground asked for all at once never
               --  came in: the streaming's queue held 32,768 jobs and dropped the rest, its
               --  ring of results 8,192, both silently, and this waited for ever.  Mended
               --  2026-11-14, Castle.Streaming: every stack at once comes in in 8 s)
               if Ground_Stacks > 0 and then Waiting >= 512 then
                  Take_All;
               end if;
            end if;
         end loop;
      end loop;
      Take_All;
      Own_Was := Integer'Max (Own_Was, Own_R);
      Castle.Colony.Set_Ground_Stacks (Own_Was);
   end Load_Ground;

   --  --mem: what is kept of the stacks that are in, by part, and what the
   --  process holds (Linux: /proc/self/status).
   procedure Put_Mem is
      Z : constant Castle.World_Blocks.Kept_Sizes := Castle.World_Blocks.Sizes;
      N : constant Long_Integer := Long_Integer'Max (1, Long_Integer (Z.Stacks));
      All_Bytes : constant Long_Integer := Z.Summaries + Z.Arrays + Z.Grids + Z.Fine + Z.Notes + Z.Records;
      Fine_N : Long_Integer := 0;
      Cols : Long_Integer := 0;
      function KB (B : Long_Integer) return String is (Img (Float (B) / 1024.0, 1) & " KB");
      function MB (B : Long_Integer) return String is (Img (Float (B) / 1_048_576.0, 0) & " MB");
      function Share (A, Of_All : Long_Integer) return String is
        (Img (100.0 * Float (A) / Float (Long_Integer'Max (1, Of_All)), 1) & " %");
   begin
      for K in Z.Fine_By'Range loop
         Fine_N := Fine_N + Z.Fine_By (K);
      end loop;
      for K in Z.Columns'Range loop
         Cols := Cols + Z.Columns (K);
      end loop;
      Put_Line ("mem:" & Z.Stacks'Image & " stacks in; kept of them " & MB (All_Bytes) & ", " & KB (All_Bytes / N)
                & " a stack, in" & Z.Allocations'Image & " allocations");
      Put_Line ("mem: a stack: the water summary " & KB (Z.Summaries / N) & " (" & Share (Z.Summaries, All_Bytes)
                & "); fine bricks " & KB (Z.Fine / N) & " (" & Share (Z.Fine, All_Bytes) & "), "
                & Img (Float (Fine_N) / Float (N), 0) & " of them; brick and ref grids " & KB (Z.Grids / N) & " ("
                & Share (Z.Grids, All_Bytes) & "), " & Img (Float (Z.Chunks_Fine) / Float (N), 1)
                & " chunks not uniform; the array of chunks " & KB (Z.Arrays / N) & "; edit notes " & KB (Z.Notes / N)
                & "; its record" & Long_Integer'Image (Z.Records / N) & " bytes");
      Put ("mem: fine bricks by what they hold:");
      for K in Z.Fine_By'Range loop
         Put (" " & (case K is
                        when Castle.Chunks.Holds_Built   => "something built",
                        when Castle.Chunks.Holds_Tree    => "trees",
                        when Castle.Chunks.Holds_Plant   => "plants",
                        when Castle.Chunks.Holds_Water   => "water",
                        when Castle.Chunks.Holds_Boulder => "boulders",
                        when Castle.Chunks.Holds_Surface => "open surface",
                        when Castle.Chunks.Holds_Buried  => "ground with no air in it")
              & " " & Share (Z.Fine_By (K), Fine_N) & " ("
              & KB (Z.Fine_Bytes_By (K) / N) & " a stack)"
              & (if K in Castle.Chunks.Holds_Buried then "" else ","));
      end loop;
      New_Line;
      Put_Line ("mem: a stack's blocks (array, grids, fine bricks): least " & KB (Long_Integer (Z.Least)) & ", a tenth under "
                & KB (Long_Integer (Z.Tenth)) & ", half under " & KB (Long_Integer (Z.Median)) & ", nine tenths under "
                & KB (Long_Integer (Z.Ninetieth)) & ", most " & KB (Long_Integer (Z.Most)) & " (stack"
                & Z.Heaviest_CX'Image & Z.Heaviest_CY'Image & ")");
      if Cols > 0 then
         Put_Line ("mem: block columns by their stretches of open space: one " & Share (Z.Columns (1), Cols) & ", two "
                   & Share (Z.Columns (2), Cols) & ", three " & Share (Z.Columns (3), Cols) & ", four "
                   & Share (Z.Columns (4), Cols) & ", none " & Share (Z.Columns (0), Cols) & "; with water "
                   & Share (Z.Columns_Wet, Cols) & "; one stretch, open to the sky and dry "
                   & Share (Z.Columns_Plain, Cols));
      end if;
      declare
         F : Ada.Text_IO.File_Type;
      begin
         Open (F, In_File, "/proc/self/status");
         while not End_Of_File (F) loop
            declare
               L : constant String := Get_Line (F);
            begin
               if L'Length > 6 and then L (L'First .. L'First + 5) = "VmRSS:" then
                  Put_Line ("mem: the process holds now (resident): " & L (L'First + 6 .. L'Last));
               elsif L'Length > 6 and then L (L'First .. L'First + 5) = "VmHWM:" then
                  Put_Line ("mem: and at most so far: " & L (L'First + 6 .. L'Last));
               end if;
            end;
         end loop;
         Close (F);
      exception
         when others => null;            --  (no such file: not Linux)
      end;
   end Put_Mem;

   --  --box-stats: every zone put down whole, as it lies now.
   Walls_From, Walls_Until : Integer := -1;      --  (the colony seconds of the run between which its walls were being built)
   Together_S : Natural := 0;                    --  (colony seconds two carts stood together where they are loaded or unloaded)
   Walls_Most : Natural := 0;                    --  (blocks of stone they wanted when first counted)
   --  Where a side's stair stands, and the bank a stair would stand against, in words.
   function Stair_Word (P : Castle.Colony.Stair_Place) return String is
     (case P is
         when Castle.Colony.No_Stair  => "none",
         when Castle.Colony.At_Low    => "its low end",
         when Castle.Colony.At_Middle => "its middle",
         when Castle.Colony.At_High   => "its high end");
   function Bank_Word (B : Castle.Colony.Stair_Bank) return String is
     (if not B.Read then " ?"
      elsif B.Level then " level"
      else " " & Img (B.Least_B) & (if B.Most_B /= B.Least_B then "-" & Img (B.Most_B) else "")
           & (if B.Up then "u" elsif B.Banked then "d" else "x") & (if B.Takes then "*" else ""));
   procedure Put_Boxes (Said : String) is
      use Castle.Colony;
      Ways : constant array (Way_Index) of String (1 .. 2) := ["E ", "NE", "N ", "NW", "W ", "SW", "S ", "SE"];
      Any  : Boolean := False;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            V : constant Zone_View := Zone_At (Z);
            C : constant Box_Count := Box_Counts (Z);
            Closed : Natural := 0;
         begin
            for K in 1 .. Cell_Count loop
               if Zone_Of_Cell (K) = Z and then Cell_At (K).Closed then
                  Closed := Closed + 1;
               end if;
            end loop;
            if V.Placed then
               Any := True;
               Put_Line ("box " & Said & ": zone" & Z'Image & ", its front from " & Img (V.From.X, 2) & ", "
                         & Img (V.From.Y, 2) & " " & Ways (V.Way) & V.Along_B'Image & " blocks;" & C.Box'Image
                         & " block columns in its box:" & C.Its_Own'Image & " its ground," & C.Path'Image
                         & " a path's," & C.Other'Image & " another zone's," & C.Bare'Image & " nobody's ("
                         & Img (C.Front_Bare) & " of those within a metre of its front);" & V.Cells'Image & " places"
                         & (if Closed > 0 then " (" & Img (Closed) & " closed)" else "")
                         & (if V.Rim > 0 then "; a strip kept round it for its walls" & (if V.Stepped then " (" & Img (V.Rim) & " rings, its walls stepped)" else "") else ""));
            end if;
         end;
      end loop;
      if Storehouse > 0 then
         declare
            L : constant Store_Lie := Storehouse_Lie;
            Zy : constant Natural := Stockyard;
         begin
            Put_Line ("storehouse " & Said & ": walls" & L.W'Image & " by" & L.D'Image & " blocks ("
                      & Img (House_At (Storehouse).Blocks) & " blocks in its blueprint, "
                      & Img (House_At (Storehouse).Takes (Wood)) & " logs, " & Img (House_At (Storehouse).Takes (Straw))
                      & " sheaves, " & Img (House_At (Storehouse).Takes (Stone)) & " stones); before its front wall "
                      & Img (Float (L.Front_Least) * 0.25, 2) & " m of ground to its path's edge ("
                      & Img (Float (L.Front_Most) * 0.25, 2) & " m at the most along it); behind its back wall "
                      & Img (Float (L.Behind) * 0.25, 2) & " m of yard; beside its ends "
                      & Img (Float (L.Left) * 0.25, 2) & " m and " & Img (Float (L.Right) * 0.25, 2) & " m"
                      & (if Zy > 0 and then Zone_At (Zy).Placed
                         then (if L.Own_Front then "; it fronts its stockyard's own path"
                               else "; IT DOES NOT FRONT ITS STOCKYARD'S OWN PATH")
                         else "")
                      & ";" & L.Own_Out'Image & " block columns its own blocks stand in are not its stockyard's ground ("
                      & Img (L.Own_On_Path) & " of them a path's)");
         end;
      end if;
      if Cart.Here then
         Put_Line ("cart " & Said & ": " & (if Cart.Towed then "in tow, at " else "stands at ") & Img (Cart.At_P.X, 2) & ", "
                   & Img (Cart.At_P.Y, 2) & (if Cart_In_Stockpile then ", on a stockpile's ground" else "")
                   & (if Storehouse > 0 and then Cart_At_Storehouse then ", before the storehouse"
                      elsif Storehouse > 0 and then House_At (Storehouse).Phase = Standing
                        and then not Cart_Place_By_Storehouse
                      then "; no place by its storehouse's front takes it (the staging's rim is walled there, or"
                           & " something stands on it)"
                      else ""));
      end if;
      if not Any then
         Put_Line ("box " & Said & ": no zone was put down whole");
      else
         Put_Line ("box " & Said & ":" & Natural'Image (Box_Trees_Left)
                   & " trees or stumps still to take out of stockpiles");
      end if;
      if Camp_Is_Square then
         Put_Line ("square " & Said & ": its floor " & (if Camp_State.Floor_Z >= 0.0
                                                         then "to be level at " & Img (Camp_State.Floor_Z, 2) & " m"
                                                         else "left as it lies")
                   & "," & Camp_State.To_Dig'Image & " blocks to dig," & Camp_State.To_Fill'Image & " to fill,"
                   & Camp_State.Ground_Left'Image & " square metres of it still to make ready; its hearth "
                   & (if Camp_State.Built then "stands" else "not built (" & Img (Camp_State.Stones) & " stones, "
                                                             & Img (Camp_State.Frame) & " pieces of wood brought)")
                   & ";" & Natural'Image (Paths_To_Lay) & " m of path still to lay");
         declare
            W : constant Walls_View := Square_Walls_State;
         begin
            Put_Line ("square " & Said & ": its walls" & (if Square_Walls then "" else " (off)") & ":" & W.Stone_Left'Image
                      & " blocks of stone still to lay," & W.Dig_Left'Image & " of earth to dig off;" & W.Columns'Image
                      & " block columns of wall, ledge or stair, the highest bank" & W.Highest_B'Image & " blocks,"
                      & W.Lifts'Image & " lifts," & W.Stairs'Image & " stairs (" & Img (W.Too_High)
                      & " sides too high for one);" & W.Unready'Image & " edge columns with no path laid by them;"
                      & Natural'Image (Places_Lost) & " sleeping places by the fire given up");
            if W.Stairs > 0 or else W.Stairs_Lost > 0 then
               Put_Line ("square " & Said & ": its stairs" & (if Square_Stair_Corner then " (in a corner of the zone)" else "")
                         & ", along, against, left and right of its way: " & Stair_Word (W.Stair_At (1)) & ", "
                         & Stair_Word (W.Stair_At (2)) & ", " & Stair_Word (W.Stair_At (3)) & ", "
                         & Stair_Word (W.Stair_At (4)) & ";" & W.Stairs_Lost'Image
                         & " sides that would have one at their middle take none at either end," & W.Stairs_Shared'Image
                         & " sides' stairs are another side's in the corner they meet at;" & W.Stairs_By_Level'Image
                         & " stand in a corner where the path of the side met there comes in level");
            end if;
            if W.Outside then
               Put_Line ("square " & Said & ": its walls stand outside its floor: rings kept along, against, left and"
                         & " right of its way" & W.Strip (1)'Image & W.Strip (2)'Image & W.Strip (3)'Image
                         & W.Strip (4)'Image & " (its path as laid asks" & W.Need (1)'Image & W.Need (2)'Image
                         & W.Need (3)'Image & W.Need (4)'Image & ");" & W.Short'Image
                         & " columns of wall steeper for want of a ring," & W.Unwalled'Image
                         & " edge columns of floor left an earth bank," & W.Inside'Image
                         & " columns of floor of stone that are no stair's," & W.Capped'Image
                         & " columns of strip capped with stone at the path's level," & W.Strip_Zoned'Image
                         & " columns of strip that are a zone's ground");
            end if;
            if Walls_From >= 0 then
               Put_Line ("square " & Said & ": its walls were first wanted after "
                         & Img (Float (Walls_From) / 60.0, 1) & " game hours (" & Img (Walls_Most) & " blocks of stone), "
                         & (if Walls_Until >= 0
                            then "and nothing of them was left after " & Img (Float (Walls_Until) / 60.0, 1) & " game hours"
                            else "and are not finished"));
            end if;
         end;
      end if;
      for H in 1 .. House_Count loop
         declare
            V : constant House_View := House_At (H);
         begin
            if V.Lumber_Camp then
               Put_Line ("lumber camp hovel " & Said & ": " & V.Phase'Image
                         & ", residents" & V.Owner'Image & V.Bunkmate'Image
                         & ", beds" & Boolean'Pos (V.Has_Bed)'Image & Boolean'Pos (V.Has_Second_Bed)'Image);
               if Castle.Buildings."/=" (V.Bay, Castle.Buildings.No_Bay) then
                  Put_Line ("camp bay " & Said & ": " & V.Bay'Image
                            & ", courses" & Yard_Pieces (H).N_Rails'Image & ", turn " & Img (V.Turn, 2)
                            & ", logs" & V.Takes (Wood)'Image & ", sheaves" & V.Takes (Straw)'Image
                            & (if V.Fitted then ", fitted terrace" else ""));
                  if Storehouse = 0 and then Door_Put > 0 then
                     Put_Line ("direct site deliveries " & Said & ":" & Door_Put'Image & " loads before a storehouse");
                  end if;
               end if;
            end if;
         end;
      end loop;
   end Put_Boxes;

   --  --square-path: at the end of the run (and of every square of a scan), how the path round the
   --  square steps: each of its four stretches gone along a quarter metre at a time (a slice: its
   --  block columns across the path's width there); the middle column's top of each against the
   --  floor's level, and the steps between one slice and the next: how many of 0, 1, 2, 3 and of 4
   --  blocks or more; of those of two or more, how many lie where a slice at the floor's level meets
   --  one that is not (the end of a levelled stretch), how many within the first or the last metre
   --  and a quarter of a stretch (where two sides' paths meet), and the rest; and the slices whose
   --  own columns lie two blocks or more apart (a bank through the path's width).
   Square_Path : Boolean := False;
   Paths_Backward : Boolean := False;   --  (--paths-backward: wherever the runner lays paths on the spot, the last
                                        --  stretch first and each stretch's last metre first)
   --  --walls-stage N, with --square X Y WAY --camp-now --walls-now --walls-between: the square's making
   --  stopped to be looked at: 1 when half its paths are laid, 2 when its walls are built on those.
   Walls_Stage    : Natural := 0;
   Walls_Between  : Boolean := False;   --  (--walls-between: a scan's squares have their walls built when half their
                                        --  path's metres are laid, then the rest of the path, then the rest of the
                                        --  walls: what is built is not to go by which came first)
   type Step_Count is array (0 .. 4) of Natural;
   type Path_Count is record
      Slices, Level   : Natural := 0;
      Along           : Step_Count := [others => 0];
      At_Level_End    : Step_Count := [others => 0];
      At_Corner       : Step_Count := [others => 0];
      Elsewhere       : Step_Count := [others => 0];
      Across          : Step_Count := [others => 0];
      Most            : Natural := 0;
      Squares, With_2 : Natural := 0;      --  (squares read, and those with a step of two blocks or more along a stretch)
      Sides, Sides_2  : Natural := 0;      --  (and sides)
      --  (steps of stone: quarter metres with a tread of stone, their columns of stone, and those of
      --  them not all stone or not all at one row)
      Stone_Slices, Stone_Columns, Stone_Part : Natural := 0;
      Barred : Castle.Colony.Step_Bars := [others => 0];     --  (of a scan: jumps at a level end left, by why)
   end record;
   --  (the ground by the square as it stands, in one number: every block column within eleven metres
   --  of its middle, its top against the floor's level and what that is of.  Two arms of a scan that
   --  made a square in different orders agree on it or do not.)
   --  (Part: 0 all of it; 1 its floor alone, the block columns within five and a half metres of its
   --  middle along and across its way, where its stairs are cut; 2 what lies beyond its path, more
   --  than seven and a quarter metres out.  The steps of stone change neither of the last two.)
   --  **Of a square of fifteen metres: fourteen metres, seven and a half, nine and a quarter.**  Until
   --  2026-12-10 the reach was eleven metres whatever the square, and the tips of a square of fifteen
   --  metres at 45 degrees, 12.5 m from its middle, were in no hash: two arms could differ there and
   --  agree.  (On the scan's grid of 28 m the next square's ground begins 15.5 m off.)
   function Square_Ground_Hash (Part : Natural := 0; Aslant : Boolean := False) return Unsigned_64 is
      use Castle.Colony;
      Big : constant Boolean := Square_Side >= 15.0;
      R   : constant Integer := (if Big then 56 else 44);
      Floor_M  : constant Float := (if Big then 7.5 else 5.5);
      Beyond_M : constant Float := (if Big then 9.25 else 7.25);
      X0 : constant Integer := Integer (Float'Floor (Stake.X * 4.0 + 0.04));
      Y0 : constant Integer := Integer (Float'Floor (Stake.Y * 4.0 + 0.04));
      Level : constant Integer := Integer (Camp_State.Floor_Z * 4.0) - 1;
      Ex : constant Float := (if Aslant then 0.707_106_78 else 1.0);
      Ey : constant Float := (if Aslant then 0.707_106_78 else 0.0);
      H  : Unsigned_64 := 14_695_981_039_346_656_037;
      procedure Mix (V : Integer) is
      begin
         H := (H xor Unsigned_64'Mod (V + 1_000)) * 1_099_511_628_211;
      end Mix;
   begin
      for I in -R .. R - 1 loop
         for J in -R .. R - 1 loop
            declare
               Dx : constant Float := (Float (X0 + I) + 0.5) * 0.25 - Stake.X;
               Dy : constant Float := (Float (Y0 + J) + 0.5) * 0.25 - Stake.Y;
               Out_M : constant Float := Float'Max (abs (Dx * Ex + Dy * Ey), abs (Dy * Ex - Dx * Ey));
            begin
               if Part = 0 or else (Part = 1 and then Out_M < Floor_M) or else (Part = 2 and then Out_M > Beyond_M) then
                  for Z in reverse Integer'Max (1, Level - 30) .. Level + 40 loop
                     declare
                        M : constant Material := Castle.World_Blocks.Block_At (X0 + I, Y0 + J, Z).Mat;
                     begin
                        if Class_Of (M) in Solid and then M not in Trunk | Crown then
                           Mix (Z - Level);
                           Mix (Material'Pos (M));
                           exit;
                        end if;
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      return H;
   end Square_Ground_Hash;
   procedure Read_Square_Path (C : in out Path_Count; Lines : Boolean; Said : String := "") is
      use Castle.Colony;
      Max_Slices : constant := 160;
      None : constant := Integer'First;
      type Row is array (0 .. Max_Slices - 1) of Integer;
      Mid, Lo, Hi, Cols : array (1 .. 4) of Row := [others => [others => None]];
      Count : array (1 .. 4) of Natural := [others => 0];
      procedure Note
        (Side : Positive; Slice, Slices : Natural; Columns : Positive; Lowest, Middle, Highest : Integer; Stone : Natural) is
      begin
         if Stone > 0 then
            C.Stone_Slices := C.Stone_Slices + 1;
            C.Stone_Columns := C.Stone_Columns + Stone;
            if Stone < Columns or else Lowest /= Highest then
               C.Stone_Part := C.Stone_Part + 1;
            end if;
         end if;
         if Slice < Max_Slices then
            Cols (Side) (Slice) := Columns;
            Mid (Side) (Slice) := Middle;
            Lo (Side) (Slice) := Lowest;
            Hi (Side) (Slice) := Highest;
            Count (Side) := Natural'Max (Count (Side), Natural'Min (Max_Slices, Slices));
         end if;
      end Note;
      function Code (D : Integer) return Character is
        (if D = 0 then '.' elsif D in 1 .. 9 then Character'Val (Character'Pos ('0') + D) elsif D > 9 then '+'
         elsif D in -9 .. -1 then Character'Val (Character'Pos ('a') - D - 1) else '-');
      Any_2 : Boolean := False;
   begin
      For_Square_Path_Slices (Note'Access);
      if (for all Sd in 1 .. 4 => Count (Sd) = 0) then
         return;
      end if;
      C.Squares := C.Squares + 1;
      for Sd in 1 .. 4 loop
         declare
            Line  : String (1 .. Natural'Max (1, Count (Sd))) := [others => ' '];
            Marks : String (1 .. Natural'Max (1, Count (Sd))) := [others => ' '];
            Side_2 : Boolean := False;
         begin
            if Count (Sd) > 0 then
               C.Sides := C.Sides + 1;
            end if;
            for K in 0 .. Count (Sd) - 1 loop
               if Mid (Sd) (K) /= None then
                  C.Slices := C.Slices + 1;
                  Line (K + 1) := Code (Mid (Sd) (K));
                  if Lo (Sd) (K) = 0 and then Hi (Sd) (K) = 0 then
                     C.Level := C.Level + 1;
                  end if;
                  C.Across (Integer'Min (4, Hi (Sd) (K) - Lo (Sd) (K))) := C.Across (Integer'Min (4, Hi (Sd) (K) - Lo (Sd) (K))) + 1;
                  if Hi (Sd) (K) - Lo (Sd) (K) >= 2 then
                     Marks (K + 1) := '|';
                  end if;
                  if K + 1 < Count (Sd) and then Mid (Sd) (K + 1) /= None then
                     declare
                        D  : constant Natural := abs (Mid (Sd) (K + 1) - Mid (Sd) (K));
                        Dn : constant Natural := Integer'Min (4, D);
                        Level_A : constant Boolean := Lo (Sd) (K) = 0 and then Hi (Sd) (K) = 0;
                        Level_B : constant Boolean := Lo (Sd) (K + 1) = 0 and then Hi (Sd) (K + 1) = 0;
                     begin
                        C.Along (Dn) := C.Along (Dn) + 1;
                        C.Most := Natural'Max (C.Most, D);
                        if D >= 2 then
                           Side_2 := True;
                           Marks (K + 1) := '^';
                           if Level_A /= Level_B then
                              C.At_Level_End (Dn) := C.At_Level_End (Dn) + 1;
                           elsif K < 5 or else K + 1 >= Count (Sd) - 5 then
                              C.At_Corner (Dn) := C.At_Corner (Dn) + 1;
                           else
                              C.Elsewhere (Dn) := C.Elsewhere (Dn) + 1;
                           end if;
                        end if;
                     end;
                  end if;
               end if;
            end loop;
            if Side_2 then
               C.Sides_2 := C.Sides_2 + 1;
               Any_2 := True;
            end if;
            if Lines and then Count (Sd) > 0 then
               Put_Line ("square path" & Said & ", side" & Sd'Image & ": " & Line);
               if Side_2 or else (for some Ch of Marks => Ch = '|') then
                  Put_Line ("square path" & Said & ", side" & Sd'Image & ": " & Marks
                            & "  (^: two blocks or more to the next quarter metre; |: across this one)");
                  for K in 0 .. Count (Sd) - 2 loop
                     if Marks (K + 1) = '^' then
                        Put_Line ("square path" & Said & ", side" & Sd'Image & ": quarter metre" & K'Image & " lies"
                                  & Lo (Sd) (K)'Image & " to" & Hi (Sd) (K)'Image & " (" & Img (Cols (Sd) (K)) & " columns), the next"
                                  & Lo (Sd) (K + 1)'Image & " to" & Hi (Sd) (K + 1)'Image & " (" & Img (Cols (Sd) (K + 1))
                                  & " columns)");
                     end if;
                  end loop;
               end if;
            end if;
         end;
      end loop;
      if Any_2 then
         C.With_2 := C.With_2 + 1;
      end if;
   end Read_Square_Path;
   function Path_Words (C : Path_Count) return String is
      function Of_Steps (S : Step_Count) return String is
        (S (2)'Image & " of two blocks," & S (3)'Image & " of three," & S (4)'Image & " of four or more");
   begin
      return C.Squares'Image & " squares," & C.Sides'Image & " sides," & C.Slices'Image & " quarter metres of path read ("
        & Img (C.Level) & " of them all at the floor's level); from one quarter metre to the next, no step" & C.Along (0)'Image
        & ", a block" & C.Along (1)'Image & ", two blocks" & C.Along (2)'Image & ", three" & C.Along (3)'Image
        & ", four or more" & C.Along (4)'Image & " (the most" & C.Most'Image & "); steps of two blocks or more are on"
        & C.Sides_2'Image & " sides of" & C.With_2'Image & " squares: where a quarter metre at the floor's level meets one"
        & " that is not:" & Of_Steps (C.At_Level_End) & "; within a metre and a quarter of a stretch's end, where two"
        & " sides' paths meet:" & Of_Steps (C.At_Corner) & "; elsewhere along a side:" & Of_Steps (C.Elsewhere)
        & "; quarter metres whose own columns lie two blocks or more apart across the path:"
        & Natural'Image (C.Across (2) + C.Across (3) + C.Across (4))
        & "; quarter metres with a tread of stone:" & C.Stone_Slices'Image & " (" & Img (C.Stone_Columns)
        & " block columns of stone; " & Img (C.Stone_Part) & " of them not all stone or not all at one row)"
        & "; steps of two blocks or more at a levelled stretch's end left as they are: where two sides' paths cross"
        & C.Barred (Castle.Colony.At_Crossing)'Image & ", before a stair" & C.Barred (Castle.Colony.Before_Stair)'Image
        & ", their columns too far apart for one row" & C.Barred (Castle.Colony.Uneven)'Image
        & ", a column with no laid path to read" & C.Barred (Castle.Colony.Unread)'Image;
   end Path_Words;

   --  --wall-map: at the end of the run, the square's walls as planned and as they stand, a character
   --  a block column, north at the top: the row each column's top is to be brought to and the row it
   --  is at, against its floor's level (. level, 1 to 9 and + over it, a to i and - under it; a blank:
   --  not its floor; outside the floor, as it lies), and how many rows of each are to be stone.
   Wall_Map : Boolean := False;
   Walls_Now : Boolean := False;    --  (--walls-now: its camp, its paths and its walls built on the spot before the run)
   Camp_Now  : Boolean := False;    --  (--camp-now: its camp and its paths so, its walls left to the band)
   procedure Put_Wall_Map is
      use Castle.Colony;
      R : constant := 40;
      X0 : constant Integer := Integer (Float'Floor (Stake.X * 4.0 + 0.04));
      Y0 : constant Integer := Integer (Float'Floor (Stake.Y * 4.0 + 0.04));
      type Grid is array (-R .. R - 1, -R .. R - 1) of Integer;
      None : constant := Integer'First;
      Top, Stone : Grid := [others => [others => None]];
      Level : Integer := -1;
      procedure Note (Bx, By, T, S, L : Integer) is
      begin
         Level := L;
         if Bx - X0 in Grid'Range (1) and then By - Y0 in Grid'Range (2) then
            Top (Bx - X0, By - Y0) := T;
            Stone (Bx - X0, By - Y0) := S;
         end if;
      end Note;
      function Code (D : Integer) return Character is
        (if D = 0 then '.' elsif D in 1 .. 9 then Character'Val (Character'Pos ('0') + D) elsif D > 9 then '+'
         elsif D in -9 .. -1 then Character'Val (Character'Pos ('a') - D - 1) else '-');
      function Ground (Bx, By : Integer) return Integer is
      begin
         for Z in reverse Integer'Max (1, Level - 30) .. Level + 30 loop
            if Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Z).Mat) in Castle.Blocks.Solid
              and then Castle.World_Blocks.Block_At (Bx, By, Z).Mat not in Castle.Blocks.Trunk | Castle.Blocks.Crown
            then
               return Z;
            end if;
         end loop;
         return None;
      end Ground;
   begin
      if not Has_Stake or else not Camp_Is_Square then
         Put_Line ("wall map: this colony was not founded on a square");
         return;
      end if;
      For_Wall_Plan (Note'Access);
      if Level < 0 then
         Put_Line ("wall map: no walls are planned (its hearth does not stand, or they are off)");
         return;
      end if;
      Put_Line ("wall map: the floor's level is row" & Level'Image & "; planned | as it stands | rows of stone planned");
      for J in reverse Grid'Range (2) loop
         declare
            A, B, C : String (1 .. 2 * R) := [others => ' '];
         begin
            for I in Grid'Range (1) loop
               declare
                  G : constant Integer := Ground (X0 + I, Y0 + J);
               begin
                  if Top (I, J) /= None then
                     A (I + R + 1) := Code (Top (I, J) - Level);
                     C (I + R + 1) := (if Stone (I, J) > Top (I, J) then '.' else Code (Top (I, J) - Stone (I, J) + 1));
                  end if;
                  if G /= None then
                     B (I + R + 1) :=
                       (if Castle.World_Blocks.Block_At (X0 + I, Y0 + J, G).Mat in Castle.Blocks.Fieldstone and then G = Level
                        then '=' else Code (G - Level));
                  end if;
               end;
            end loop;
            Put_Line (A & " | " & B & " | " & C);
         end;
      end loop;
   end Put_Wall_Map;

   --  --yard-pits: at the end of the run (and of each stockyard built on the spot in the census,
   --  --yard-built), every half metre of the stockyard's ground and two metres round it: the spots
   --  that can be got to from the fire, and those of them that cannot be got back from (a pit: a cut a
   --  serf drops into and cannot climb out of); and the way from the fire to the middle of the
   --  storehouse's floor and back, in metres (under 0: none).
   Yard_Pits_On : Boolean := False;
   procedure Yard_Pits (Spots, Pits : out Natural; In_M, Out_M : out Float; Where : Boolean := False) is
      use Castle.Colony;
      X_Lo, Y_Lo : Integer := Integer'Last;
      X_Hi, Y_Hi : Integer := Integer'First;
      procedure Bounds (Bx, By, Top, Stone, Floor : Integer; Way, Stair : Boolean) is
         pragma Unreferenced (Top, Stone, Floor, Way, Stair);
      begin
         X_Lo := Integer'Min (X_Lo, Bx);  X_Hi := Integer'Max (X_Hi, Bx);
         Y_Lo := Integer'Min (Y_Lo, By);  Y_Hi := Integer'Max (Y_Hi, By);
      end Bounds;
      Px, Py : Float;
   begin
      Spots := 0;
      Pits := 0;
      In_M := -1.0;
      Out_M := -1.0;
      if Storehouse = 0 or else not Has_Stake then
         return;
      end if;
      For_Yard_Plan (Bounds'Access);
      Px := Float (X_Lo) * 0.25 - 2.0 + 0.125;
      while Px <= Float (X_Hi + 1) * 0.25 + 2.0 loop
         Py := Float (Y_Lo) * 0.25 - 2.0 + 0.125;
         while Py <= Float (Y_Hi + 1) * 0.25 + 2.0 loop
            declare
               Pz : constant Float := Castle.Nav.Surface_Z (Px, Py);
            begin
               if Pz >= 0.0 and then Castle.Nav."=" (Castle.Nav.Plan (Stake, (Px, Py, Pz)).Result, Castle.Nav.Found) then
                  Spots := Spots + 1;
                  if not Castle.Nav."=" (Castle.Nav.Plan ((Px, Py, Pz), Stake).Result, Castle.Nav.Found) then
                     Pits := Pits + 1;
                     if Where and then Pits <= 8 then
                        Put_Line ("yard pits: a pit at " & Img (Px, 2) & ", " & Img (Py, 2) & ", " & Img (Pz, 2));
                     end if;
                  end if;
               end if;
            end;
            Py := Py + 0.5;
         end loop;
         Px := Px + 0.5;
      end loop;
      declare
         V : constant House_View := House_At (Storehouse);
         C : constant Lot_Corners := (if V.Yard_Turned then V.Drawn else V.Corner);
         Mx : constant Float := (C (1).X + C (2).X + C (3).X + C (4).X) / 4.0;
         My : constant Float := (C (1).Y + C (2).Y + C (3).Y + C (4).Y) / 4.0;
         Mz : constant Float := C (1).Z;          --  (its floor: the highest floor there is its roof)
      begin
         if Mz >= 0.0 then
            declare
               To   : constant Castle.Nav.Route := Castle.Nav.Plan (Stake, (Mx, My, Mz));
               Back : constant Castle.Nav.Route := Castle.Nav.Plan ((Mx, My, Mz), Stake);
            begin
               if Castle.Nav."=" (To.Result, Castle.Nav.Found) then
                  In_M := Castle.Nav.Length (To);
               end if;
               if Castle.Nav."=" (Back.Result, Castle.Nav.Found) then
                  Out_M := Castle.Nav.Length (Back);
               end if;
            end;
         end if;
      end;
   end Yard_Pits;

   --  --yard-map: at the end of the run, the stockyard's ground as planned and as it stands, a character
   --  a block column, north at the top, as the wall map's: the row each column's top is to be brought
   --  to against the floor's (. level, 1 to 9 and + over it, a to i and - under it; a blank: not its
   --  ground); the same as it stands (with the land round it, three columns out; # the storehouse's
   --  own blocks or anything else of wood, daub or thatch standing there); and how many rows of each
   --  are to be stone (. none; S: a step of its stair).
   Yard_Map : Boolean := False;
   Yard_Now : Boolean := False;     --  (--yard-now: at the end of the run the storehouse that is begun is raised on the
                                    --  spot, its ground made, before anything is printed of it)
   Yard_Built : Boolean := False;   --  (--yard-built: with --yard-census --yard-walls, every square is made on the spot,
                                    --  its path laid and its banks walled, before the stockyard is held against it (as
                                    --  a band three days in has it); and each stockyard with a stair, or its way in at
                                    --  an end of its front, is built on the spot and scanned for pits: Yard_Pits)
   procedure Put_Yard_Map is
      use Castle.Colony;
      None : constant := Integer'First;
      X_Lo, Y_Lo : Integer := Integer'Last;
      X_Hi, Y_Hi : Integer := Integer'First;
      Floor_Row : Integer := -1;
      procedure Bounds (Bx, By, Top, Stone, Floor : Integer; Way, Stair : Boolean) is
         pragma Unreferenced (Top, Stone, Way, Stair);
      begin
         X_Lo := Integer'Min (X_Lo, Bx);  X_Hi := Integer'Max (X_Hi, Bx);
         Y_Lo := Integer'Min (Y_Lo, By);  Y_Hi := Integer'Max (Y_Hi, By);
         Floor_Row := Floor;
      end Bounds;
      function Code (D : Integer) return Character is
        (if D = 0 then '.' elsif D in 1 .. 9 then Character'Val (Character'Pos ('0') + D) elsif D > 9 then '+'
         elsif D in -9 .. -1 then Character'Val (Character'Pos ('a') - D - 1) else '-');
   begin
      if Storehouse = 0 then
         Put_Line ("yard map: no storehouse is begun");
         return;
      end if;
      For_Yard_Plan (Bounds'Access);
      if Floor_Row < 0 then
         return;
      end if;
      X_Lo := X_Lo - 3;  X_Hi := X_Hi + 3;  Y_Lo := Y_Lo - 3;  Y_Hi := Y_Hi + 3;
      declare
         type Grid is array (X_Lo .. X_Hi, Y_Lo .. Y_Hi) of Integer;
         type Flags is array (X_Lo .. X_Hi, Y_Lo .. Y_Hi) of Boolean;
         Top, Stone : Grid := [others => [others => None]];
         Step : Flags := [others => [others => False]];
         procedure Note (Bx, By, T, S, Floor : Integer; Way, Stair : Boolean) is
            pragma Unreferenced (Floor, Way);
         begin
            Top (Bx, By) := T;
            Stone (Bx, By) := S;
            Step (Bx, By) := Stair;
         end Note;
         function Ground (Bx, By : Integer) return Integer is
         begin
            for Z in reverse Integer'Max (1, Floor_Row - 30) .. Floor_Row + 30 loop
               if Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Z).Mat) in Castle.Blocks.Solid
                 and then Castle.World_Blocks.Block_At (Bx, By, Z).Mat not in Castle.Blocks.Trunk | Castle.Blocks.Crown
               then
                  return Z;
               end if;
            end loop;
            return None;
         end Ground;
      begin
         For_Yard_Plan (Note'Access);
         Put_Line ("yard map: the floor's top is row" & Floor_Row'Image & "; block columns" & X_Lo'Image & " to" & X_Hi'Image
                   & " east, north at the top from" & Y_Hi'Image & " down to" & Y_Lo'Image
                   & "; planned | as it stands | rows of stone planned");
         for By in reverse Y_Lo .. Y_Hi loop
            declare
               N : constant Natural := X_Hi - X_Lo + 1;
               A, B, C : String (1 .. N) := [others => ' '];
            begin
               for Bx in X_Lo .. X_Hi loop
                  declare
                     K : constant Positive := Bx - X_Lo + 1;
                     G : constant Integer := Ground (Bx, By);
                  begin
                     if Top (Bx, By) /= None then
                        A (K) := Code (Top (Bx, By) - Floor_Row);
                        C (K) := (if Step (Bx, By) then 'S' elsif Stone (Bx, By) > Top (Bx, By) then '.'
                                  else Code (Top (Bx, By) - Stone (Bx, By) + 1));
                     end if;
                     if G /= None then
                        B (K) :=
                          (if Castle.World_Blocks.Block_At (Bx, By, G).Mat
                             in Castle.Blocks.Log | Castle.Blocks.Plank | Castle.Blocks.Daub | Castle.Blocks.Thatch
                               | Castle.Blocks.Shingle
                           then '#'
                           elsif Castle.World_Blocks.Block_At (Bx, By, G).Mat in Castle.Blocks.Fieldstone and then G = Floor_Row
                           then '=' else Code (G - Floor_Row));
                     end if;
                  end;
               end loop;
               Put_Line (A & " | " & B & " | " & C);
            end;
         end loop;
      end;
   end Put_Yard_Map;

   --  --square-census R STEP: before the colony is founded, the square it could be founded on (John,
   --  2026-11-20: "Let's merge the homestake and the campfire ... a 10x10 area") tried with its middle
   --  every STEP metres within R of the stake's place, squarely and aslant: how many are taken, how
   --  many refused and why, and of those refused for their ground alone how far off its middle's it lies.
   Census_R    : Float := 0.0;
   Census_Step : Float := 4.0;
   procedure Square_Census is
      use Castle.Colony;
      N    : constant Integer := Integer (Float'Floor (Census_R / Census_Step));
      type Tally is record
         Tried, Taken, No_Ground, Standing, Water, Uneven, Cut_Off : Natural := 0;
         Off_1, Off_15, Off_2, Off_3, Off_More : Natural := 0;     --  (the uneven ones: off its middle's by up to ...)
      end record;
      T : array (0 .. 1) of Tally;
   begin
      for Way in 0 .. 1 loop
         for I in -N .. N loop
            for J in -N .. N loop
               declare
                  X : constant Float := Scn.Stake_X + Float (I) * Census_Step;
                  Y : constant Float := Scn.Stake_Y + Float (J) * Census_Step;
                  Z : constant Float := Castle.Nav.Surface_Z (X, Y);
               begin
                  if Float (I * I + J * J) * Census_Step ** 2 <= Census_R ** 2 then
                     T (Way).Tried := T (Way).Tried + 1;
                     if Z < 0.0 then
                        T (Way).No_Ground := T (Way).No_Ground + 1;
                     else
                        declare
                           P : constant Square_Plan := Plan_Square ((X, Y, Z), Way);
                           R : constant String := Square_Refusal;
                        begin
                           if P.Ok then
                              T (Way).Taken := T (Way).Taken + 1;
                           elsif (R'Length >= 15 and then R (R'First .. R'First + 14) = "something stand")
                             or else (R'Length >= 16 and then R (R'First .. R'First + 15) = "a boulder stands")
                           then
                              T (Way).Standing := T (Way).Standing + 1;
                           elsif R'Length >= 14 and then R (R'First .. R'First + 13) = "there is water" then
                              T (Way).Water := T (Way).Water + 1;
                           elsif R'Length >= 9 and then R (R'First .. R'First + 8) = "its floor" then
                              T (Way).Cut_Off := T (Way).Cut_Off + 1;
                           elsif R'Length >= 10 and then R (R'First .. R'First + 9) = "the ground" then
                              T (Way).Uneven := T (Way).Uneven + 1;
                              if Square_Off_M <= 1.0 then T (Way).Off_1 := T (Way).Off_1 + 1;
                              elsif Square_Off_M <= 1.5 then T (Way).Off_15 := T (Way).Off_15 + 1;
                              elsif Square_Off_M <= 2.0 then T (Way).Off_2 := T (Way).Off_2 + 1;
                              elsif Square_Off_M <= 3.0 then T (Way).Off_3 := T (Way).Off_3 + 1;
                              else T (Way).Off_More := T (Way).Off_More + 1;
                              end if;
                           else
                              T (Way).No_Ground := T (Way).No_Ground + 1;
                           end if;
                        end;
                     end if;
                  end if;
               end;
            end loop;
         end loop;
         Put_Line ("square census, " & (if Way = 0 then "squarely" else "aslant") & ", within " & Img (Census_R, 0)
                   & " m of " & Img (Scn.Stake_X, 0) & ", " & Img (Scn.Stake_Y, 0) & " every " & Img (Census_Step, 1)
                   & " m:" & T (Way).Tried'Image & " tried," & T (Way).Taken'Image & " taken;"
                   & T (Way).Standing'Image & " refused for something standing," & T (Way).Water'Image & " for water,"
                   & T (Way).Uneven'Image & " for the ground alone (off its middle's by up to 1.5 m"
                   & Natural'Image (T (Way).Off_1 + T (Way).Off_15) & ", 2 m" & T (Way).Off_2'Image & ", 3 m"
                   & T (Way).Off_3'Image & ", more" & T (Way).Off_More'Image & ")," & T (Way).Cut_Off'Image
                   & " for a floor that would lie cut off," & T (Way).No_Ground'Image & " for no ground");
      end loop;
   end Square_Census;

   --  --square-scan R STEP: a colony founded on a square at every place of
   --  that grid that takes one (squarely and aslant by turns), its floor and
   --  its path made on the spot, and the ground round it looked over: every
   --  spot within Pit_Reach of its middle (9 m; 11 or 13 of the square of
   --  fifteen metres) that can be got to from the fire, and
   --  whether the fire can be got to from it (one that cannot is a pit); and
   --  whether the fire can be got to from the land Land_Off away on each side
   --  (14 m; 16).
   --  Each is then given up for the next (the ground it made stays: STEP is
   --  to be 20 m or more for squares of eleven metres and 28 m or more for
   --  squares of fifteen, so that no two touch and no look over one sees
   --  into the next: squarely and aslant by turns, an aslant square of
   --  fifteen metres reaches 12.5 m along the grid and a squarely one 9.25.
   --  At 20 m squares of fifteen overlap, and what the scan then counts,
   --  pits, treads of stone not whole, wall left, is the overlap's.)
   Scan_R    : Float := 0.0;
   Scan_Step : Float := 16.0;
   Scan_List : Boolean := False;       --  (--square-scan-list: a line for every square, not only the faulty)
   Scan_Odd  : Boolean := False;       --  (--square-scan-odd: the grid's ways the other way about, the stake's own
                                       --  place at 45 degrees; with a reach under the step: that one square alone)
   --  --square-pits: at the end of a run, the same look round the square this colony was founded on
   --  (a save's, or one that the band has made): the spots within Pit_Reach of its middle that can be got to
   --  from its fire and cannot be got back from, the trees still to fell on it, the trees standing on it.
   Square_Pits : Boolean := False;
   --  How far round a square's middle its ground is looked over for pits, by its size: the square of eleven
   --  metres to its path's corners, 9 m, as these looks always reached; the square of fifteen to its own,
   --  11 m squarely and 13 m at 45 degrees, where its tips lie.  (Until 2026-12-10 it was 9 m whatever the
   --  square: short of the bigger one's corners, where its places are.)  With it: how far off the land
   --  beyond is tried from, how near its middle a tree is counted as standing on its floor, and how many
   --  metres of its path are half of it (the scan's walls built between two halves of its paths).
   function Pit_Reach return Float is
     (if Castle.Colony.Square_Side < 15.0 then 9.0
      elsif Castle.Colony.Zone_At (Castle.Colony.Camp_Zone).Way mod 2 = 1 then 13.0 else 11.0);
   function Land_Off return Float is (if Castle.Colony.Square_Side < 15.0 then 14.0 else 16.0);
   function Floor_Reach return Float is (if Castle.Colony.Square_Side < 15.0 then 5.0 else 7.0);
   function Half_Paths return Natural is (if Castle.Colony.Square_Side < 15.0 then 26 else 34);
   --  A square's walls built on the spot, whole: bout after bout until one leaves nothing more laid or dug
   --  (eight at the most), as the band builds them, its plan made again each time.  One bout built them
   --  whole at every square of eleven metres the scans made; of 273 of fifteen, one (980 860 at 45 degrees,
   --  whose northern tip stands over a drop of 2.75 m) takes two: a flight of steps is planned from the
   --  treads that are laid, and the first bout's treads are what the second's are planned from.  Counted
   --  with one bout, twelve blocks of that square's stone read as left for good (2026-12-09, and said to
   --  John so; the band, twelve days there, leaves none).  Bouts_Most: the most any square took.
   Bouts_Most : Natural := 0;
   Bouts_More : Natural := 0;          --  (squares that took more than one)
   procedure Walls_Whole is
      use Castle.Colony;
      Left : Natural := Natural'Last;
      N    : Natural := 0;
   begin
      for Bout in 1 .. 8 loop
         Build_Walls_Now;
         N := Bout;
         exit when Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left = 0
           or else Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left >= Left;
         Left := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
      end loop;
      Bouts_Most := Natural'Max (Bouts_Most, N);
      if N > 1 then
         Bouts_More := Bouts_More + 1;
      end if;
   end Walls_Whole;
   --  A spot of a square's pit look (Put_Square_Pits, the scan): whether it can be got to from the fire and
   --  got back from.  **A spot under water that cannot be got back from is counted apart** (Wet_Drop), where
   --  one who draws water there has a way back from where they stop: whoever draws water stops Draw_Reach_M
   --  short of the place they draw at (Step_Fetch: within half a metre of it, which is in the cell before
   --  it), and nothing else is gone to under water.  It is said beside the pits, never left out; a spot
   --  under water with no way back from that stand either is a pit as any other.
   --  (Found 2026-12-10, the first time this look reached past a square's path, the scan at fifteen metres:
   --  by a square at 944 900 the river's bed, a metre beyond the path's corner, has a cell of water half a
   --  metre deep under a boulder's drop of a metre, deeper water than is waded on its other sides.  Four
   --  spots, there before the square is made: the look of before finds them half an hour after the founding.)
   type Spot_Kind is (Not_Got_To, Got_Back, Pit, Wet_Drop);
   Draw_Reach_M : constant := 0.5;
   function Spot_Look (Fire : Castle.Math.Vec3; Px, Py : Float; Pz : out Float) return Spot_Kind is
      use Ada.Numerics.Elementary_Functions;
      use type Castle.Nav.Outcome;
      function Off (P : Castle.Math.Vec3) return Float is (Sqrt ((P.X - Px) ** 2 + (P.Y - Py) ** 2));
      --  (the walking map's floor at the spot has water over it)
      function Under_Water return Boolean is
         Nf : Natural;
         Fl : Castle.Nav.Floor_List;
      begin
         Castle.Nav.Floors_At (Integer (Float'Floor (Px * 2.0)), Integer (Float'Floor (Py * 2.0)), Nf, Fl);
         return (for some K in 1 .. Nf => Fl (K).Water > 0 and then abs (Float (Fl (K).Z) * 0.25 - Pz) <= 0.3);
      end Under_Water;
      --  (where one who walks way R to draw water at the spot stops: the first place along it within reach)
      function Draw_Stand (R : Castle.Nav.Route) return Castle.Math.Vec3 is
      begin
         for K in 1 .. R.N loop
            if Off (R.Pts (K).P) <= Draw_Reach_M then
               if K = 1 then
                  return R.Pts (1).P;
               end if;
               declare
                  A  : constant Castle.Math.Vec3 := R.Pts (K - 1).P;
                  B  : constant Castle.Math.Vec3 := R.Pts (K).P;
                  Lo : Float := 0.0;
                  Hi : Float := 1.0;
                  Md : Float;
                  P  : Castle.Math.Vec3;
               begin
                  for Step in 1 .. 12 loop
                     Md := (Lo + Hi) / 2.0;
                     if Off ((A.X + (B.X - A.X) * Md, A.Y + (B.Y - A.Y) * Md, 0.0)) <= Draw_Reach_M then
                        Hi := Md;
                     else
                        Lo := Md;
                     end if;
                  end loop;
                  P := (A.X + (B.X - A.X) * Hi, A.Y + (B.Y - A.Y) * Hi, 0.0);
                  P.Z := Castle.Nav.Surface_Z (P.X, P.Y);
                  return (if P.Z >= 0.0 then P else A);
               end;
            end if;
         end loop;
         return (Px, Py, Pz);
      end Draw_Stand;
   begin
      Pz := Castle.Nav.Surface_Z (Px, Py);
      if Pz < 0.0 then
         return Not_Got_To;
      end if;
      declare
         Spot : constant Castle.Math.Vec3 := (Px, Py, Pz);
         Rt   : constant Castle.Nav.Route := Castle.Nav.Plan (Fire, Spot);
      begin
         if Rt.Result /= Castle.Nav.Found then
            return Not_Got_To;
         elsif Castle.Nav.Plan (Spot, Fire).Result = Castle.Nav.Found then
            return Got_Back;
         elsif Under_Water and then Castle.Nav.Plan (Draw_Stand (Rt), Fire).Result = Castle.Nav.Found then
            return Wet_Drop;
         else
            return Pit;
         end if;
      end;
   end Spot_Look;
   --  The places the band is sent to stand at to prise stone off a boulder (Castle.Colony.Stone_Stand, the
   --  game's own answer), of every boulder's block within Reach of Fire along X and Y: how many can be got
   --  to from the fire, and how many of those cannot be got back from.  Whoever prises stone walks to
   --  within a quarter metre of that place (Step_Fetch), into its cell: one with no way back is a pit
   --  somebody is sent into.  (Asked 2026-12-10 of the boulder over the river's cell at 944 900: the place
   --  to stand may be any floor that is walked or waded and is not rock.)
   procedure Stone_Stand_Look (Fire : Castle.Math.Vec3; Reach : Float; Stands, Shut : out Natural; Say : Boolean) is
      use type Castle.Nav.Outcome;
      Most : constant := 512;
      Seen : array (1 .. Most) of Castle.Math.Vec3;
      N    : Natural := 0;
      Nf   : Natural;
      Fl   : Castle.Nav.Floor_List;
      W    : Castle.Math.Vec3;
   begin
      Stands := 0;
      Shut := 0;
      for Nx in Integer (Float'Floor ((Fire.X - Reach) * 2.0)) .. Integer (Float'Floor ((Fire.X + Reach) * 2.0)) loop
         for Ny in Integer (Float'Floor ((Fire.Y - Reach) * 2.0)) .. Integer (Float'Floor ((Fire.Y + Reach) * 2.0)) loop
            Castle.Nav.Floors_At (Nx, Ny, Nf, Fl);
            for K in 1 .. Nf loop
               for A in 0 .. 1 loop
                  for B2 in 0 .. 1 loop
                     if Castle.Colony.Stone_Stand (Nx * 2 + A, Ny * 2 + B2, Fl (K).Z - 1, W)
                       and then N < Most
                       and then (for all S in 1 .. N => Seen (S).X /= W.X or else Seen (S).Y /= W.Y or else Seen (S).Z /= W.Z)
                     then
                        N := N + 1;
                        Seen (N) := W;
                        if Castle.Nav.Plan (Fire, W).Result = Castle.Nav.Found then
                           Stands := Stands + 1;
                           if Castle.Nav.Plan (W, Fire).Result /= Castle.Nav.Found then
                              Shut := Shut + 1;
                              if Say and then Shut <= 8 then
                                 Put_Line ("square pits: a place to stand at for stone " & Img (W.X - Fire.X, 2) & " m east and "
                                           & Img (W.Y - Fire.Y, 2) & " m north of its middle, " & Img (W.Z - Fire.Z, 2)
                                           & " m over its fire's ground, cannot be got back from");
                              end if;
                           end if;
                        end if;
                     end if;
                  end loop;
               end loop;
            end loop;
         end loop;
      end loop;
   end Stone_Stand_Look;
   --  The way between the middle of side D's path (1 .. 4: along, against, left and right of the
   --  square's way) and the fire, there and back, in metres: a bank is gone round, a stair gone up or
   --  down.  Where the walking map has no floor at the very middle of the path (a cell of it cut by
   --  the foot of a wall aslant has none), from the nearest spot of the path that has one, tried a
   --  quarter metre at a time along the side, 3 m either way (Along: how far).  Under 0: no way to
   --  the fire from there (-1), none back (-2), no floor on the path within that (-3).
   function Side_Way_M (D : Positive; Along : out Float) return Float is
      use Castle.Colony;
      Mid  : constant Castle.Math.Vec3 := Square_Path_Middle (D);
      Next : constant Castle.Math.Vec3 := Square_Path_Middle ((if D <= 2 then 3 else 1));
      --  (along side D: the direction from the square's middle to the middle of a side beside it)
      Len  : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((Next.X - Stake.X) ** 2 + (Next.Y - Stake.Y) ** 2);
      Ax   : constant Float := (if Len > 0.0 then (Next.X - Stake.X) / Len else 0.0);
      Ay   : constant Float := (if Len > 0.0 then (Next.Y - Stake.Y) / Len else 0.0);
      function Length (R : Castle.Nav.Route) return Float is
         M : Float := 0.0;
      begin
         for K in 2 .. R.N loop
            M := M + Ada.Numerics.Elementary_Functions.Sqrt
              ((R.Pts (K).P.X - R.Pts (K - 1).P.X) ** 2 + (R.Pts (K).P.Y - R.Pts (K - 1).P.Y) ** 2);
         end loop;
         return M;
      end Length;
   begin
      Along := 0.0;
      for T in 0 .. 24 loop
         declare
            Off : constant Float := Float ((T + 1) / 2) * 0.25 * (if T mod 2 = 0 then 1.0 else -1.0);
            X   : constant Float := Mid.X + Off * Ax;
            Y   : constant Float := Mid.Y + Off * Ay;
            Z   : constant Float := Castle.Nav.Surface_Z (X, Y);
         begin
            if Z >= 0.0 then
               declare
                  To_Fire : constant Castle.Nav.Route := Castle.Nav.Plan ((X, Y, Z), Stake);
                  Back    : constant Castle.Nav.Route := Castle.Nav.Plan (Stake, (X, Y, Z));
               begin
                  Along := Off;
                  if not Castle.Nav."=" (To_Fire.Result, Castle.Nav.Found) then
                     return -1.0;
                  elsif not Castle.Nav."=" (Back.Result, Castle.Nav.Found) then
                     return -2.0;
                  end if;
                  return Length (To_Fire) + Length (Back);
               end;
            end if;
         end;
      end loop;
      return -3.0;
   end Side_Way_M;
   function Way_Word (D : Positive) return String is
      Along : Float;
      M     : constant Float := Side_Way_M (D, Along);
   begin
      return (if M >= 0.0 then Img (M, 1) elsif M > -1.5 then "none to the fire" elsif M > -2.5 then "none back"
              else "none (no floor on its path within 3 m of its middle)")
        & (if Along /= 0.0 and then M > -2.5 then " (" & Img (Along, 2) & " m along)" else "");
   end Way_Word;
   procedure Put_Square_Pits is
      use Castle.Colony;
      Spots, Pits, Wet, Standing : Natural := 0;
      Stands, Shut : Natural := 0;
      Px, Py : Float;
   begin
      if not Has_Stake or else not Camp_Is_Square then
         Put_Line ("square pits: this colony was not founded on a square");
         return;
      end if;
      Px := Stake.X - Pit_Reach;
      while Px <= Stake.X + Pit_Reach loop
         Py := Stake.Y - Pit_Reach;
         while Py <= Stake.Y + Pit_Reach loop
            declare
               Pz : Float;
               Kd : constant Spot_Kind := Spot_Look (Stake, Px, Py, Pz);
            begin
               if Kd /= Not_Got_To then
                  Spots := Spots + 1;
               end if;
               if Kd = Pit then
                  Pits := Pits + 1;
               elsif Kd = Wet_Drop then
                  Wet := Wet + 1;
               end if;
               if (Kd = Pit and then Pits <= 8) or else (Kd = Wet_Drop and then Wet <= 8) then
                  --  (where: the first eight of each, off its middle and its fire's level)
                  Put_Line ("square pits: " & (if Kd = Pit then "a pit " else "under water off a drop ")
                            & Img (Px - Stake.X, 2) & " m east and " & Img (Py - Stake.Y, 2)
                            & " m north of its middle, " & Img (Pz - Stake.Z, 2) & " m over its fire's ground");
               end if;
            end;
            Py := Py + 0.25;
         end loop;
         Px := Px + 0.25;
      end loop;
      for K in 1 .. Tree_Count loop
         if not Tree_Down (K) and then abs (Tree_Base (K).X - Stake.X) < Floor_Reach and then abs (Tree_Base (K).Y - Stake.Y) < Floor_Reach then
            Standing := Standing + 1;
         end if;
      end loop;
      Stone_Stand_Look (Stake, Pit_Reach, Stands, Shut, Say => True);
      Put_Line ("square pits: of" & Spots'Image & " spots within" & Integer'Image (Integer (Pit_Reach)) & " m of its middle that can be got to from its fire,"
                & Pits'Image & " cannot be got back from;" & Standing'Image & " trees standing within" & Integer'Image (Integer (Floor_Reach)) & " m of its middle"
                & " east and north," & Square_Trees_Left'Image & " still to fell for it"
                & (if Wet = 0 then ""
                   else ";" & Wet'Image & " more under water off a drop, waded into and not out of: by the half metre one who"
                        & " draws water stops short at, there is a way back from where they would stop")
                & "; of" & Stands'Image & " places to stand at for stone," & Shut'Image & " cannot be got back from");
      Put_Line ("square ways: from the middle of the path along, against, left and right of its way to the fire and"
                & " back, m: " & Way_Word (1) & ", " & Way_Word (2) & ", " & Way_Word (3) & ", " & Way_Word (4));
   end Put_Square_Pits;
   --  --yard-census (with --square-scan R STEP): at every place of the scan's grid that takes a
   --  square, a stockyard put down whole against each of its four sides in turn, along that side's
   --  own path, as the player would hold it (Plan_Box, then Place_Box): how many are taken, why
   --  the others are refused, and whether what the plan said the click then did (it must).  With
   --  --yard-census-corners M: zoned between two corners instead, M metres a side (the scripts'
   --  way, of any size from 15 to 25: for comparing a size with another).
   Yard_Census   : Boolean := False;
   Yard_Census_M : Natural := 0;
   Yard_Walls_Census : Boolean := False;     --  --yard-walls: with --yard-census, where each taken stockyard's stone stands
   procedure Rebuild_Dirty;
   procedure Land_Back;
   procedure Yard_Scan is
      use Castle.Colony;
      N : constant Integer := Integer (Float'Floor (Scan_R / Scan_Step));
      Squares, Tried, Taken, Disagree, Not_Own, Unfounded : Natural := 0;
      --  (what the plan costs, which the tool's ghost asks every frame: the stockyard's, with its storehouse
      --  tried on the planned ground, and a stockpile's held along the same path, for comparing)
      Yard_S, Pile_S : array (0 .. 1) of Duration := [others => 0.0];
      Yard_Most, Pile_Most : array (0 .. 1) of Duration := [others => 0.0];
      Plans : array (0 .. 1) of Natural := [others => 0];
      Piles_Taken : Natural := 0;
      By_Way : array (0 .. 1, Boolean) of Natural := [others => [others => 0]];
      type Why is (No_Store, No_Ground, Over_Something, No_Path_Ground, Other);
      --  (where each taken stockyard's own stone stands, its storehouse begun: Stockyard_Walls)
      Begun, Walled, Front_Walled, No_Wall : Natural := 0;
      Rim_Sum, Stone_Sum, Back_Sum, Up_Sum, Blocks_Sum, Inner_Sum : Natural := 0;
      Way_Sum, Clear_Sum, Fenced_Sum, Goods_Sum, With_Goods : Natural := 0;
      --  (its only stair, the flight to its storehouse's door: stockyards with one, its columns, the
      --  rim's stone that is a step of it, the stockyards whose path lies a block or less off the floor
      --  and so have none, the most blocks between path and floor)
      With_Stair, Stair_Sum, Way_Stair_Sum, Rise_Small, Rise_Most : Natural := 0;
      type By_Height is array (0 .. 4) of Natural;        --  (the tallest wall: none, to 2 blocks, to 4, to 8, over)
      Tallest : By_Height := [others => 0];
      Sides_Walled : array (1 .. 4) of Natural := [others => 0];
      Most_Stone, Most_High : Natural := 0;
      --  (how the land lies along the front of each: at its two ends, the front corners of the zone,
      --  and at the middle of its storehouse's front, where its way in is: Stockyard_Front.  Of those
      --  with a stair, what its two ends are: level with the floor, a bank a stair can stand against,
      --  or higher)
      type End_Class is (Level, Takes, Over, Unread);
      Ends_Staired, Ends_All : array (End_Class, End_Class) of Natural := [others => [others => 0]];
      Far_Steps : array (0 .. 9) of Natural := [others => 0];    --  (the bank at the end away from a level end; 9: over 8)
      Both_Steps : array (0 .. 9) of Natural := [others => 0];   --  (both ends banked: the lower bank)
      Both_Same_Way, Both_Other_Way, Spread_2, Ends_Read : Natural := 0;
      --  (where each one's way in is: the middle of its storehouse's front, the low end of its front,
      --  the high end; those of them with a stair; the stairs by their steps, 9: over eight)
      Way_At, Way_Staired : array (0 .. 2) of Natural := [others => 0];
      All_Blocks_Sum : Natural := 0;       --  (blocks of stone in all their ground, on the rim or not)
      --  (built on the spot, --yard-built: how many, the spots scanned, those that are pits, the stockyards
      --  with one, those with no way from the fire into the storehouse or back, and those ways)
      Built_N, Built_Spots, Built_Pits, Built_With_Pits, Built_No_Way, Built_Not_Standing, Built_Cart : Natural := 0;
      Built_Way_M, Built_Way_Most : Float := 0.0;
      --  (built on the spot, every one begun: the strip each keeps for its walls, Castle.Colony.Set_Yard_Rim, by its
      --  rings; the block columns of wall planned in them, made, steeper than a ring a lift, waiting; laid stone
      --  on them or by them, how much of it stands more than a lift over a column beside it, how much of that is a
      --  step of a stair; sides of their own edges that show earth)
      All_Built, Strip_Walls, Strip_Done, Strip_Short, Strip_Waits : Natural := 0;
      All_Stone, All_Sheer, All_Stair, All_Bare, Bad_Said, Bad_N : Natural := 0;
      Trees_Sum, With_Trees : Natural := 0;     --  (trees standing where their strips' walls are to stand, as they are begun)
      Strip_By_Rings : array (0 .. 4) of Natural := [others => 0];
      Stair_By_Steps : array (0 .. 9) of Natural := [others => 0];
      Mid_Banked_No_Stair, Stair_By_Level_End : Natural := 0;
      Deep_Least : Natural := Natural'Last;
      Deep_Most  : Natural := 0;
      function Class_Of (Bk : Front_Bank) return End_Class is
        (if not Bk.Read then Unread elsif abs Bk.Mid <= 1 then Level elsif abs Bk.Mid <= 8 then Takes else Over);
      procedure Count_Walls (Said : String) is
         W : Yard_Walls;
         Any : Boolean := False;
         High, Cols : Natural := 0;
      begin
         if Yard_Built then
            Build_Paths_Now (Backward => Paths_Backward);                      --  (the stockyard's own stretch of path laid before its storehouse is begun)
            Rebuild_Dirty;
         end if;
         --  (the second morning come, and the storehouse asked for: begun on the stockyard at once)
         Advance (1.0, 20.0 * 24.0 + 7.0);
         Advance (1.0, 22.0 * 24.0 + 8.0);
         if Storehouse = 0 then
            return;
         end if;
         if Yard_Built then
            --  (the strip a stockyard keeps is kept from its path until its storehouse is begun: the path gone over
            --  again now, as the band goes over it)
            Build_Paths_Now (Backward => Paths_Backward);
            Rebuild_Dirty;
         end if;
         Begun := Begun + 1;
         if Yard_Built and then Stockyard > 0 then
            declare
               Tn : constant Natural := Pile_Rim_Count (Stockyard).Trees;
            begin
               Trees_Sum := Trees_Sum + Tn;
               if Tn > 0 then
                  With_Trees := With_Trees + 1;
                  Put_Line ("yard trees: " & Said & ":" & Tn'Image & " trees stand where its strip's wall is to stand");
               end if;
            end;
         end if;
         W := Stockyard_Walls;
         Inner_Sum := Inner_Sum + W.Inner;
         Way_Sum := Way_Sum + W.Way;
         Clear_Sum := Clear_Sum + W.Clear;
         Fenced_Sum := Fenced_Sum + W.Fenced;
         Goods_Sum := Goods_Sum + W.Goods;
         if W.Goods > 0 then
            With_Goods := With_Goods + 1;
         end if;
         declare
            Fr : constant Yard_Front := Stockyard_Front;
            Lo : constant End_Class := Class_Of (Fr (Low_End));
            Hi : constant End_Class := Class_Of (Fr (High_End));
            function Word (Bk : Front_Bank) return String is
              (if not Bk.Read then "not read"
               else Img (Bk.Mid) & " (" & Img (Bk.Least) & " to " & Img (Bk.Most) & ", its own rim " & Img (Bk.Rim_Least)
                    & " to " & Img (Bk.Rim_Most) & ", " & Img (Bk.Deep) & " deep)");
         begin
            Ends_All (Lo, Hi) := Ends_All (Lo, Hi) + 1;
            Way_At (W.Way_End) := Way_At (W.Way_End) + 1;
            --  (every one begun, for comparing two rules side by side: the floor's own row, the path
            --  against it at the two ends and the middle, its way, its stone)
            Put_Line ("yard floor: " & Said & ": row" & W.Floor_Row'Image
                      & "; path over it: low end " & (if Fr (Low_End).Read then Img (Fr (Low_End).Mid) else "none")
                      & ", middle " & (if Fr (Front_Middle).Read then Img (Fr (Front_Middle).Mid) else "none")
                      & ", high end " & (if Fr (High_End).Read then Img (Fr (High_End).Mid) else "none")
                      & "; way" & W.Way_End'Image & "; steps" & Natural'Image (if W.Stair > 0 then abs W.Rise else 0)
                      & "; stone" & W.All_Blocks'Image);
            All_Blocks_Sum := All_Blocks_Sum + W.All_Blocks;
            if W.Stair > 0 then
               Way_Staired (W.Way_End) := Way_Staired (W.Way_End) + 1;
               Stair_By_Steps (Integer'Min (9, abs W.Rise)) := Stair_By_Steps (Integer'Min (9, abs W.Rise)) + 1;
               --  (a stair at one end while the path comes in level at the other)
               if (W.Way_End = 1 and then Hi = Level) or else (W.Way_End = 2 and then Lo = Level) then
                  Stair_By_Level_End := Stair_By_Level_End + 1;
               end if;
            elsif Fr (Front_Middle).Read and then abs Fr (Front_Middle).Mid > 1 then
               Mid_Banked_No_Stair := Mid_Banked_No_Stair + 1;
            end if;
            if W.Stair > 0 or else W.Way_End > 0 or else (Fr (Front_Middle).Read and then abs Fr (Front_Middle).Mid > 1) then
               --  (a stockyard whose path lies more than a block off its floor at the middle of its front:
               --  the ones that had a stair there)
               Ends_Staired (Lo, Hi) := Ends_Staired (Lo, Hi) + 1;
               for Spot in Front_Spot loop
                  if Fr (Spot).Read and then Spot /= Front_Middle then
                     Ends_Read := Ends_Read + 1;
                     if Fr (Spot).Most - Fr (Spot).Least >= 2 then
                        Spread_2 := Spread_2 + 1;
                     end if;
                     Deep_Least := Natural'Min (Deep_Least, Fr (Spot).Deep);
                     Deep_Most := Natural'Max (Deep_Most, Fr (Spot).Deep);
                  end if;
               end loop;
               if Lo = Level and then Hi /= Level and then Hi /= Unread then
                  Far_Steps (Integer'Min (9, abs Fr (High_End).Mid)) := Far_Steps (Integer'Min (9, abs Fr (High_End).Mid)) + 1;
               elsif Hi = Level and then Lo /= Level and then Lo /= Unread then
                  Far_Steps (Integer'Min (9, abs Fr (Low_End).Mid)) := Far_Steps (Integer'Min (9, abs Fr (Low_End).Mid)) + 1;
               elsif Lo in Takes | Over and then Hi in Takes | Over then
                  declare
                     Least : constant Natural := Integer'Min (abs Fr (Low_End).Mid, abs Fr (High_End).Mid);
                  begin
                     Both_Steps (Integer'Min (9, Least)) := Both_Steps (Integer'Min (9, Least)) + 1;
                     if (Fr (Low_End).Mid > 0) = (Fr (High_End).Mid > 0) then
                        Both_Same_Way := Both_Same_Way + 1;
                     else
                        Both_Other_Way := Both_Other_Way + 1;
                     end if;
                  end;
               end if;
               Put_Line ("yard front: " & Said & ": the path, in blocks over the floor: at its front's low end "
                         & Word (Fr (Low_End)) & ", at the middle of the storehouse's front " & Word (Fr (Front_Middle))
                         & ", at its high end " & Word (Fr (High_End)) & "; its way in "
                         & (case W.Way_End is when 0 => "at the middle of the storehouse's front",
                                               when 1 => "at its front's low end", when others => "at its front's high end")
                         & "," & W.Way_Deep'Image & " block columns from the front wall's line to the path, "
                         & (if W.Stair > 0 then "a stair of" & Natural'Image (abs W.Rise) & " steps"
                                                & (if W.Rise < 0 then " down from the path" else " up from the path")
                            else "no stair") & " (floor less path" & W.Rise'Image & ")");
            end if;
         end;
         if Yard_Map and then (W.Stair > 0 or else W.Way_End > 0) then
            Put_Line ("yard map of the one " & Said & ":");
            Put_Yard_Map;                         --  (as planned on the land as it lies, before anything of it is made)
         end if;
         if Yard_Built and then (W.Stair > 0 or else W.Way_End > 0) then
            Build_Homes_Now (As_Laid => True);
            Rebuild_Dirty;
            Tell_Walking_Map;                     --  (the storehouse as drawn, its yard's walls shut: what a step tells the map)
            declare
               Spots, Pits : Natural;
               In_M, Out_M : Float;
            begin
               Yard_Pits (Spots, Pits, In_M, Out_M, Where => Yard_Map);
               if Yard_Map and then Pits > 0 then
                  Put_Line ("yard map of the one " & Said & ", built:");
                  Put_Yard_Map;
               end if;
               Built_N := Built_N + 1;
               if Cart_Place_By_Storehouse then
                  Built_Cart := Built_Cart + 1;
               else
                  Put_Line ("yard built: " & Said & ": no place by its storehouse's front takes the lord's cart");
               end if;
               Built_Spots := Built_Spots + Spots;
               Built_Pits := Built_Pits + Pits;
               if House_At (Storehouse).Phase /= Standing then
                  Built_Not_Standing := Built_Not_Standing + 1;
               end if;
               if Pits > 0 then
                  Built_With_Pits := Built_With_Pits + 1;
               end if;
               if In_M < 0.0 or else Out_M < 0.0 then
                  Built_No_Way := Built_No_Way + 1;
               else
                  Built_Way_M := Built_Way_M + In_M + Out_M;
                  Built_Way_Most := Float'Max (Built_Way_Most, In_M + Out_M);
               end if;
               Put_Line ("yard built: " & Said & ": of" & Spots'Image & " spots" & Pits'Image & " are pits; from the fire into"
                         & " the storehouse " & (if In_M < 0.0 then "NO WAY" else Img (In_M, 1) & " m") & ", back "
                         & (if Out_M < 0.0 then "NO WAY" else Img (Out_M, 1) & " m"));
            end;
         end if;
         --  (every one built on the spot, and its walls read from the ground)
         if Yard_Built then
            if not (W.Stair > 0 or else W.Way_End > 0) then
               Build_Homes_Now (As_Laid => True);
               Rebuild_Dirty;
               Tell_Walking_Map;                     --  (the storehouse as drawn, its yard's walls shut: what a step tells the map)
            end if;
            declare
               Z : constant Natural := Stockyard;
               C : constant Rim_Count := (if Z > 0 then Pile_Rim_Count (Z) else (others => <>));
               S : constant Zone_Sheer_View := (if Z > 0 then Zone_Sheer_Count (Z) else (others => <>));
               E : constant Zone_Edge_Row := Zone_Edge_Count (Stockpile_Zone, True);
               Rings : constant Natural := (if Z > 0 then Zone_At (Z).Rim else 0);
            begin
               All_Built := All_Built + 1;
               Strip_By_Rings (Integer'Min (4, Rings)) := Strip_By_Rings (Integer'Min (4, Rings)) + 1;
               Strip_Walls := Strip_Walls + C.Walls;
               Strip_Done := Strip_Done + C.Walls_Done;
               Strip_Short := Strip_Short + C.Short;
               Strip_Waits := Strip_Waits + C.Waits;
               All_Stone := All_Stone + S.Stone;
               All_Sheer := All_Sheer + S.Sheer;
               All_Stair := All_Stair + S.Stair;
               All_Bare := All_Bare + E.Bare;
               if C.Walls_Done < C.Walls or else C.Short > 0 or else S.Sheer > S.Stair or else E.Bare > 0 then
                  Bad_N := Bad_N + 1;
                  if Bad_Said < 60 then
                     Bad_Said := Bad_Said + 1;
                     Put_Line ("yard strip: " & Said & ":" & Rings'Image & " rings;" & C.Walls'Image & " block columns of wall,"
                               & C.Walls_Done'Image & " made"
                               & (if C.Walls_Done < C.Walls
                                  then " (the first other" & C.Undone_X'Image & C.Undone_Y'Image & ": top" & C.Undone_Top'Image
                                       & ", plan" & C.Undone_Plan'Image & " stone from" & C.Undone_Stone'Image & ")"
                                  else "")
                               & "," & C.Short'Image & " steeper than a ring a lift;" & S.Sheer'Image & " of" & S.Stone'Image
                               & " stone sheer (" & Img (S.Stair) & " a stair's; the highest" & S.Most'Image & " at"
                               & S.Most_X'Image & S.Most_Y'Image & ");" & E.Bare'Image & " sides of its edge bare"
                               & (if E.Bare > 0
                                  then " (the highest" & E.Bare_Most'Image & " at" & Integer'Image (Integer (E.First_X * 4.0))
                                       & Integer'Image (Integer (E.First_Y * 4.0)) & ", step" & E.First_Step'Image & ", its top "
                                       & E.First_Top'Image & ")"
                                  else ""));
                  end if;
               end if;
            end;
         end if;
         Stair_Sum := Stair_Sum + W.Stair;
         Way_Stair_Sum := Way_Stair_Sum + W.Way_Stair;
         Rise_Most := Natural'Max (Rise_Most, abs W.Rise);
         if W.Stair > 0 then
            With_Stair := With_Stair + 1;
         elsif abs W.Rise <= 1 then
            Rise_Small := Rise_Small + 1;
         end if;
         for K in 1 .. 4 loop
            Rim_Sum := Rim_Sum + W.Side (K).Rim;
            Stone_Sum := Stone_Sum + W.Side (K).Stone;
            Back_Sum := Back_Sum + W.Side (K).Back;
            Up_Sum := Up_Sum + W.Side (K).Up;
            Blocks_Sum := Blocks_Sum + W.Side (K).Blocks;
            Cols := Cols + W.Side (K).Stone;
            High := Natural'Max (High, W.Side (K).Highest);
            if W.Side (K).Stone > 0 then
               Any := True;
               Sides_Walled (K) := Sides_Walled (K) + 1;
            end if;
         end loop;
         if Any then
            Walled := Walled + 1;
            if W.Side (1).Stone > 0 then
               Front_Walled := Front_Walled + 1;
            end if;
         else
            No_Wall := No_Wall + 1;
         end if;
         Tallest ((if High = 0 then 0 elsif High <= 2 then 1 elsif High <= 4 then 2 elsif High <= 8 then 3 else 4)) :=
           Tallest ((if High = 0 then 0 elsif High <= 2 then 1 elsif High <= 4 then 2 elsif High <= 8 then 3 else 4)) + 1;
         Most_Stone := Natural'Max (Most_Stone, Cols);
         Most_High := Natural'Max (Most_High, High);
      end Count_Walls;
      Refused : array (Why) of Natural := [others => 0];
      function Has (S, Part : String) return Boolean is (Ada.Strings.Fixed.Index (S, Part) > 0);
      procedure Note (T : String) is
      begin
         if Has (T, "will not take the storehouse") then
            Refused (No_Store) := Refused (No_Store) + 1;
         elsif Has (T, "cannot all be taken") or else Has (T, "too small") or else Has (T, "no clear ground") then
            Refused (No_Ground) := Refused (No_Ground) + 1;
         elsif Has (T, "overlaps") or else Has (T, "in the way") then
            Refused (Over_Something) := Refused (Over_Something) + 1;
         elsif Has (T, "no ground there for its path") or else Has (T, "within a metre of a path") then
            Refused (No_Path_Ground) := Refused (No_Path_Ground) + 1;
         else
            Refused (Other) := Refused (Other) + 1;
            if Refused (Other) <= 3 then
               Put_Line ("yard census: refused otherwise: '" & T & "'");
            end if;
         end if;
      end Note;
   begin
      for I in -N .. N loop
         for J in -N .. N loop
            declare
               X   : constant Float := Scn.Stake_X + Float (I) * Scan_Step;
               Y   : constant Float := Scn.Stake_Y + Float (J) * Scan_Step;
               Z   : constant Float := Castle.Nav.Surface_Z (X, Y);
               Way : constant Way_Index := (I + J) mod 2;
            begin
               Take_Cart_Away;
               Reset;
               if Z >= 0.0 and then Plan_Square ((X, Y, Z), Way).Ok then
                  Squares := Squares + 1;
                  for D in 1 .. 4 loop
                     Take_Cart_Away;
                     Reset;
                     if Yard_Built then
                        Land_Back;                --  (what was built for the last one is gone from this one's ground)
                     end if;
                     Place_Square ((X, Y, Z), Way, 6, Seed);
                     if not Has_Stake and then D = 1 then
                        Unfounded := Unfounded + 1;
                        Put_Line ("yard census: at " & Img (X, 2) & ", " & Img (Y, 2)
                                  & (if Way = 0 then " squarely" else " aslant")
                                  & ": the square's plan said yes and it was not founded ('" & Square_Refusal & "')");
                     end if;
                     if Has_Stake and then Yard_Built then
                        --  (as a band three days in has it: the square made, its path laid and its banks
                        --  walled, before the stockyard is put down beside it)
                        Build_Camp_Now;
                        Build_Paths_Now (Backward => Paths_Backward);
                        Walls_Whole;
                        Rebuild_Dirty;
                     end if;
                     if Has_Stake then
                        declare
                           Mid : constant Vec3 := Square_Path_Middle (D);     --  the middle of that side's path
                           R2  : constant Float := 0.707_106_78;
                           --  the way out from the square across that side, and the way a box lies along it
                           --  with the square behind its path (a box lies on the left of its way)
                           Ox : constant Float :=
                             (if Way = 0 then (case D is when 1 => 1.0, when 2 => -1.0, when others => 0.0)
                              else (case D is when 1 | 4 => R2, when others => -R2));
                           Oy : constant Float :=
                             (if Way = 0 then (case D is when 3 => 1.0, when 4 => -1.0, when others => 0.0)
                              else (case D is when 1 | 3 => R2, when others => -R2));
                           Box_Way : constant Way_Index :=
                             (if Way = 0 then (case D is when 1 => 6, when 2 => 2, when 3 => 0, when others => 4)
                              else (case D is when 1 => 7, when 2 => 3, when 3 => 1, when others => 5));
                           Cells : Natural := 0;
                        begin
                           Tried := Tried + 1;
                           if Yard_Census_M > 0 then
                              --  (two corners: M metres along the side's path, centred, and M out from
                              --  the first whole metre beyond its edge; aslant along and across its way)
                              declare
                                 M  : constant Float := Float (Yard_Census_M);
                                 Ex : constant Float := (if Way = 0 then 1.0 else R2);
                                 Ey : constant Float := (if Way = 0 then 0.0 else R2);
                                 A_Mid : constant Float := Mid.X * Ex + Mid.Y * Ey;
                                 B_Mid : constant Float := Mid.Y * Ex - Mid.X * Ey;
                                 A_Out : constant Float := Ox * Ex + Oy * Ey;          --  (one of the two is 1 or -1)
                                 B_Out : constant Float := Oy * Ex - Ox * Ey;
                                 A0, A1, B0, B1 : Float;
                              begin
                                 if abs A_Out > 0.5 then
                                    A0 := (if A_Out > 0.0 then Float'Ceiling (A_Mid + 0.5) else Float'Floor (A_Mid - 0.5));
                                    A1 := A0 + A_Out * M;
                                    B0 := Float'Rounding (B_Mid - M / 2.0);
                                    B1 := B0 + M;
                                    A0 := A0 + A_Out * 0.01;  A1 := A1 - A_Out * 0.01;  B0 := B0 + 0.01;  B1 := B1 - 0.01;
                                 else
                                    B0 := (if B_Out > 0.0 then Float'Ceiling (B_Mid + 0.5) else Float'Floor (B_Mid - 0.5));
                                    B1 := B0 + B_Out * M;
                                    A0 := Float'Rounding (A_Mid - M / 2.0);
                                    A1 := A0 + M;
                                    B0 := B0 + B_Out * 0.01;  B1 := B1 - B_Out * 0.01;  A0 := A0 + 0.01;  A1 := A1 - 0.01;
                                 end if;
                                 Zone_Stockyard (A0 * Ex - B0 * Ey, A0 * Ey + B0 * Ex, A1 * Ex - B1 * Ey, A1 * Ey + B1 * Ex,
                                                 Cells);
                                 if Cells = Yard_Census_M * Yard_Census_M then
                                    Taken := Taken + 1;
                                    By_Way (Way, True) := By_Way (Way, True) + 1;
                                 else
                                    By_Way (Way, False) := By_Way (Way, False) + 1;
                                    Note (Stockyard_Refusal);
                                 end if;
                              end;
                           else
                              declare
                                 Held : constant Vec3 := (Mid.X + Ox * 10.5, Mid.Y + Oy * 10.5, Mid.Z);
                                 Held_Pile : constant Vec3 := (Mid.X + Ox * 5.5, Mid.Y + Oy * 5.5, Mid.Z);
                                 T_0  : constant Time := Clock;
                                 Pile : constant Box_Plan := Plan_Box (Stockpile_Box, Held_Pile, Box_Way);
                                 T_1  : constant Time := Clock;
                                 Plan : constant Box_Plan := Plan_Box (Stockyard_Box, Held, Box_Way);
                                 T_2  : constant Time := Clock;
                                 Why_Not : constant String := Box_Refusal;
                              begin
                                 Plans (Way) := Plans (Way) + 1;
                                 Pile_S (Way) := Pile_S (Way) + To_Duration (T_1 - T_0);
                                 Yard_S (Way) := Yard_S (Way) + To_Duration (T_2 - T_1);
                                 Pile_Most (Way) := Duration'Max (Pile_Most (Way), To_Duration (T_1 - T_0));
                                 Yard_Most (Way) := Duration'Max (Yard_Most (Way), To_Duration (T_2 - T_1));
                                 if Pile.Lot.Ok then
                                    Piles_Taken := Piles_Taken + 1;
                                 end if;
                                 Place_Box (Stockyard_Box, Held, Box_Way, Cells);
                                 if (Cells > 0) /= Plan.Lot.Ok then
                                    Disagree := Disagree + 1;
                                    Put_Line ("yard census: at " & Img (X, 2) & ", " & Img (Y, 2)
                                              & (if Way = 0 then " squarely" else " aslant") & ", side" & D'Image
                                              & ": THE PLAN SAID " & (if Plan.Lot.Ok then "YES" else "NO ('" & Why_Not & "')")
                                              & " AND THE CLICK " & (if Cells > 0 then "TOOK IT" else "DID NOT ('" & Box_Refusal & "')"));
                                 end if;
                                 if Cells > 0 then
                                    Taken := Taken + 1;
                                    By_Way (Way, True) := By_Way (Way, True) + 1;
                                    --  (and its storehouse, were it begun now, fronts that side's path)
                                    if not Plan.Where.Ok or else Plan.Where.Snap /= Along_Path then
                                       Not_Own := Not_Own + 1;
                                    end if;
                                    if Yard_Walls_Census then
                                       Count_Walls ("at " & Img (X, 2) & ", " & Img (Y, 2)
                                                    & (if Way = 0 then " squarely" else " aslant") & ", side" & D'Image
                                                    & " (held at " & Img (Held.X, 2) & ", " & Img (Held.Y, 2) & ", way"
                                                    & Box_Way'Image & ")");
                                    end if;
                                 else
                                    By_Way (Way, False) := By_Way (Way, False) + 1;
                                    Note (Why_Not);
                                 end if;
                              end;
                           end if;
                        end;
                     end if;
                     if Yard_Built then           --  (and nothing of this one is left for the next place's reading)
                        Take_Cart_Away;
                        Reset;
                        Land_Back;
                     end if;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      Take_Cart_Away;
      Reset;
      Put_Line ("yard census, " & (if Yard_Census_M > 0 then "between two corners," & Yard_Census_M'Image & " m a side"
                                   else "put down whole")
                & ", against each side of" & Squares'Image & " squares (" & Img (Unfounded)
                & " of them planned and not founded):" & Tried'Image & " tried," & Taken'Image
                & " taken (squarely" & By_Way (0, True)'Image & " of" & Natural'Image (By_Way (0, True) + By_Way (0, False))
                & ", aslant" & By_Way (1, True)'Image & " of" & Natural'Image (By_Way (1, True) + By_Way (1, False))
                & "); refused: no storehouse could stand" & Refused (No_Store)'Image
                & ", its ground cannot all be taken" & Refused (No_Ground)'Image
                & ", over a zone or a path" & Refused (Over_Something)'Image
                & ", no ground for its path or off its path" & Refused (No_Path_Ground)'Image
                & ", otherwise" & Refused (Other)'Image
                & (if Yard_Census_M > 0 then ""
                   else "; parts of their own paths with nothing to lay a path on" & Box_Paths_Unlaid'Image
                        & "; the plan and the click disagreed" & Disagree'Image & " times;" & Not_Own'Image
                        & " taken that were not held along the square's path; a stockpile's box held there is"
                        & " taken at" & Piles_Taken'Image));
      if Yard_Walls_Census then
         Put_Line ("yard census, where a stockyard's own stone stands:" & Begun'Image & " stockyards with their storehouse"
                   & " begun;" & Walled'Image & " have stone on their rim (" & No_Wall'Image & " none), on the front of"
                   & Front_Walled'Image & "; by side (front, back, left, right)" & Sides_Walled (1)'Image
                   & Sides_Walled (2)'Image & Sides_Walled (3)'Image & Sides_Walled (4)'Image
                   & "; rim columns counted" & Rim_Sum'Image & ", of stone" & Stone_Sum'Image & " (holding higher ground back"
                   & Back_Sum'Image & ", holding the yard up" & Up_Sum'Image & "), blocks of stone in them" & Blocks_Sum'Image
                   & "; the tallest wall of a stockyard: none" & Tallest (0)'Image & ", to two blocks" & Tallest (1)'Image
                   & ", to four" & Tallest (2)'Image & ", to eight" & Tallest (3)'Image & ", over" & Tallest (4)'Image
                   & "; the most rim columns of stone at one" & Most_Stone'Image & ", the tallest of all" & Most_High'Image
                   & " blocks; stone not on a rim (stairs, steps) in" & Inner_Sum'Image & " columns");
         Put_Line ("yard census, what the rim's stone stands on, by the stockyard's design: treads of its stair and its way in"
                   & Way_Sum'Image & " columns; the ground before its back wall's line (its staging, beside its ends: no"
                   & " places)" & Clear_Sum'Image & "; the line its fence stands on" & Fenced_Sum'Image
                   & "; a place's ground where goods lie with no fence on it" & Goods_Sum'Image & " (at" & With_Goods'Image
                   & " stockyards)");
         Put_Line ("yard census, a stockyard's stair (the flight of the way to its storehouse's door, where its path"
                   & " lies more than a block off the floor):" & With_Stair'Image & " stockyards have one," & Stair_Sum'Image
                   & " block columns of steps in all (" & Img (Way_Stair_Sum) & " of them the rim's stone);" & Rise_Small'Image
                   & " have none, their path within a block of the floor; the most between path and floor" & Rise_Most'Image
                   & " blocks");
         declare
            function Pairs (M : access function (Lo, Hi : End_Class) return Natural) return String is
              ("level at both" & M (Level, Level)'Image
               & ", level at one and a bank a stair can stand against at the other"
               & Natural'Image (M (Level, Takes) + M (Takes, Level))
               & " (the level end the low one" & M (Level, Takes)'Image & ", the high one" & M (Takes, Level)'Image & ")"
               & ", level at one and over eight blocks at the other" & Natural'Image (M (Level, Over) + M (Over, Level))
               & ", a bank at both" & M (Takes, Takes)'Image
               & ", a bank at one and over eight at the other" & Natural'Image (M (Takes, Over) + M (Over, Takes))
               & ", over eight at both" & M (Over, Over)'Image
               & ", an end not read"
               & Natural'Image (M (Unread, Level) + M (Unread, Takes) + M (Unread, Over) + M (Unread, Unread)
                                + M (Level, Unread) + M (Takes, Unread) + M (Over, Unread)));
            function Of_Staired (Lo, Hi : End_Class) return Natural is (Ends_Staired (Lo, Hi));
            function Of_All (Lo, Hi : End_Class) return Natural is (Ends_All (Lo, Hi));
            function Steps (A : access function (K : Natural) return Natural) return String is
              (A (2)'Image & "," & A (3)'Image & "," & A (4)'Image & "," & A (5)'Image & "," & A (6)'Image & ","
               & A (7)'Image & "," & A (8)'Image & "; over" & A (9)'Image & "; under two" & Natural'Image (A (0) + A (1)));
            function Far (K : Natural) return Natural is (Far_Steps (K));
            function Both (K : Natural) return Natural is (Both_Steps (K));
         begin
            Put_Line ("yard census, where a stockyard's way in is"
                      & (if not Yard_Stair_Corner then " (--yard-stair-middle)"
                         elsif not Yard_Floor_Low then " (--yard-floor-by-land)" else "")
                      & ": at the middle of its storehouse's front" & Way_At (0)'Image & " (" & Img (Way_Staired (0))
                      & " with a stair), at the low end of its front" & Way_At (1)'Image & " (" & Img (Way_Staired (1))
                      & " with a stair), at the high end" & Way_At (2)'Image & " (" & Img (Way_Staired (2))
                      & " with a stair); stairs of 2, 3, 4, 5, 6, 7, 8 steps:" & Stair_By_Steps (2)'Image & ","
                      & Stair_By_Steps (3)'Image & "," & Stair_By_Steps (4)'Image & "," & Stair_By_Steps (5)'Image & ","
                      & Stair_By_Steps (6)'Image & "," & Stair_By_Steps (7)'Image & "," & Stair_By_Steps (8)'Image
                      & ", over" & Stair_By_Steps (9)'Image & ";" & Stair_By_Level_End'Image
                      & " stairs at one end with the path level at the other;" & Mid_Banked_No_Stair'Image
                      & " with the path more than a block off the floor at the middle of the front and no stair anywhere;"
                      & All_Blocks_Sum'Image & " blocks of stone in all their ground, walls and stairs");
            if Yard_Built then
               Put_Line ("yard census, their walls, built on the spot (every stockyard begun):" & All_Built'Image
                         & " built; keeping a strip of no, one, two, three, four rings:" & Strip_By_Rings (0)'Image & ","
                         & Strip_By_Rings (1)'Image & "," & Strip_By_Rings (2)'Image & "," & Strip_By_Rings (3)'Image & ","
                         & Strip_By_Rings (4)'Image & ";" & Strip_Walls'Image & " block columns of wall planned in their"
                         & " strips," & Strip_Done'Image & " made," & Strip_Short'Image & " steeper than a ring a lift,"
                         & Strip_Waits'Image & " waiting for a path; of" & All_Stone'Image
                         & " block columns topped with laid stone on them or by them" & All_Sheer'Image
                         & " stand more than a lift over one beside them," & All_Stair'Image
                         & " of those a step of a stair;" & All_Bare'Image & " sides of their own edges bare earth;"
                         & Bad_N'Image & " stockyards with any of that amiss (a wall column not made, one steeper, stone"
                         & " sheer that is no stair's, a bare side);" & Trees_Sum'Image & " trees stood where their strips'"
                         & " walls were to stand, at" & With_Trees'Image & " stockyards");
               Put_Line ("yard census, built on the spot (the square, its path and its walls made before the stockyard is"
                         & " put down; then the stockyard's ground and its storehouse):"
                         & Built_N'Image & " stockyards with a stair or their way in at an end of their front;"
                         & Built_Not_Standing'Image & " whose storehouse does not stand; of" & Built_Spots'Image
                         & " spots on their ground and within 2 m of it that can be got to from the fire," & Built_Pits'Image
                         & " cannot be got back from (at" & Built_With_Pits'Image & " stockyards);" & Built_No_Way'Image
                         & " with no way from the fire to the middle of the storehouse's floor or back; those ways, there"
                         & " and back, " & Img (Built_Way_M, 1) & " m in all, the longest " & Img (Built_Way_Most, 1) & " m;"
                         & Built_Cart'Image & " with a place before the storehouse that takes the lord's cart");
            end if;
            Put_Line ("yard census, the two ends of the front of a stockyard whose path lies more than a block off its floor"
                      & " at the middle of its front (the front corners of the zone; the path's ground at the middle of"
                      & " two metres there, against the floor): " & Pairs (Of_Staired'Access));
            Put_Line ("yard census, the same of every stockyard begun: " & Pairs (Of_All'Access));
            Put_Line ("yard census, a stair at the end away from the level one: blocks between path and floor there, 2 to 8:"
                      & Steps (Far'Access) & "; with a bank at both ends, the lower of the two:" & Steps (Both'Access)
                      & " (both over or both under the floor" & Both_Same_Way'Image & ", one over and one under"
                      & Both_Other_Way'Image & "); of" & Ends_Read'Image & " ends read," & Spread_2'Image
                      & " have two blocks or more between the path's lowest and highest over their two metres; the"
                      & " stockyard's own ground before its front wall's line at an end "
                      & (if Deep_Most = 0 then "not read" else Img (Deep_Least) & " to " & Img (Deep_Most) & " block columns deep"));
         end;
      end if;
      if Yard_Census_M = 0 then
         for W in 0 .. 1 loop
            if Plans (W) > 0 then
               Put_Line ("yard census, what a plan takes, " & (if W = 0 then "squarely" else "aslant") & ":"
                         & Plans (W)'Image & " plans; the stockyard's "
                         & Img (Float (Yard_S (W)) * 1000.0 / Float (Plans (W)), 2) & " ms on the mean, "
                         & Img (Float (Yard_Most (W)) * 1000.0, 2) & " at the most; a stockpile's there "
                         & Img (Float (Pile_S (W)) * 1000.0 / Float (Plans (W)), 2) & " ms on the mean, "
                         & Img (Float (Pile_Most (W)) * 1000.0, 2) & " at the most");
            end if;
         end loop;
      end if;
   end Yard_Scan;
   procedure Square_Scan is
      use Castle.Colony;
      N : constant Integer := Integer (Float'Floor (Scan_R / Scan_Step));
      --  (where a stair can stand: of the sides that take one at their middle, what their two ends
      --  take; the corners where the path comes in level; and what three readings of "the opposite
      --  corner" would put where)
      Mid_Stairs, Mid_Squares : Natural := 0;
      End_One, End_One_Level, End_One_Low, End_One_High, End_Both, End_Both_Tie, End_None, End_None_High : Natural := 0;
      Level_Squares : array (0 .. 4) of Natural := [others => 0];     --  squares by how many corners are level
      Level_Corners, Diag_Takes, Diag_Level, Diag_Other : Natural := 0;
      Diag_Stairs, Diag_Squares, Diag_Mid_None : Natural := 0;        --  one stair diagonally across from a level corner
      Each_Stairs, Each_Squares : Natural := 0;                       --  one at every corner that takes one
      High_Mid, High_Mid_End : Natural := 0;                          --  sides too high at their middle; with an end that takes one
      Lost_All, Shared_All, By_Level_All : Natural := 0;
      Stair_Most_B : array (Stair_Place) of Natural := [others => 0]; --  the highest bank a stair stands against, by place
      Stair_Count  : array (Stair_Place) of Natural := [others => 0]; --  the stairs, by place
      Stair_Steps : Natural := 0;                                     --  blocks of bank the stairs go up or down, in all
      Sites, Taken, With_Pits, No_Way_In, Pits_All, Wet_All, With_Wet : Natural := 0;
      Stands_All, Shut_All, With_Shut : Natural := 0;
      Hollow_All, With_Hollow : Natural := 0;       --  (block columns left out of floors for hollows in standing rock)
      Feet_All, Dug_Most, Filled_Most, Trees_All, Trees_Most, With_Trees, Piles_Off : Natural := 0;
      --  (their walls and stairs: how many have any, a wall set back, a stair; what they take)
      Walled, Set_Back, Thrice, Staired, Stairs_All, Too_High, Stone_All, Stone_Most, Earth_Most : Natural := 0;
      Path_All : Path_Count;               --  (how the squares' paths step: Read_Square_Path)
      Unready_All, Left_After, Bank_Most : Natural := 0;
      --  (the strips kept for walls that stand outside the floor: squares and sides with any; sides whose
      --  path as laid asks more rings than were kept, with a strip and with none; sides kept more than
      --  is asked; the columns that stand steeper or are left earth for it; stone in a floor with no stair)
      Out_Squares, Strip_Squares, Strip_Sides, Rings_All, Short_Sides, Bare_Sides, Spare_Sides : Natural := 0;
      Short_Cols, Bare_Cols, Inside_All, Capped_All, Capped_Most : Natural := 0;
      --  (and the squares whose floor was founded at another level than their plan said: the strips
      --  are judged against the plan's)
      Level_Off : Natural := 0;
      Planned_Row : Integer := -1;
      --  (and those planned that the founding then refused, and those founded with the fire's place more
      --  than 2 m off the level its floor is to have: not on the ground, a square's ground falling 1.5 m
      --  at the most)
      Plan_Only, Fire_Off : Natural := 0;
      Ways : array (0 .. 4) of Natural := [others => 0];
      --  (the way between the middle of each side's path and the fire, there and back: a bank is gone
      --  round, a stair is gone down)
      Side_Ways, Side_None, Side_Moved : Natural := 0;
      Side_M, Side_Most_M : Float := 0.0;
      --  (where a stair lands: the stairs whose path does not lie at one row across their width, as their
      --  paths are laid and again once their walls are whole; and by how many blocks, before)
      Land_Before, Land_After, Land_Stairs_After : Natural := 0;
      Land_By : array (1 .. 3) of Natural := [others => 0];
   begin
      for I in -N .. N loop
         for J in -N .. N loop
            declare
               X   : constant Float := Scn.Stake_X + Float (I) * Scan_Step;
               Y   : constant Float := Scn.Stake_Y + Float (J) * Scan_Step;
               Z   : constant Float := Castle.Nav.Surface_Z (X, Y);
               Way : constant Way_Index := (I + J + (if Scan_Odd then 1 else 0)) mod 2;
            begin
               Sites := Sites + 1;
               Take_Cart_Away;                         --  (the last one given up, and its cart's bed not left
               Reset;                                  --  standing where the next one's path is to be laid)
               if Z >= 0.0 and then Plan_Square ((X, Y, Z), Way).Ok then
                  Planned_Row := Plan_Square ((X, Y, Z), Way).Level_Row;
                  Place_Square ((X, Y, Z), Way, 6, Seed);
                  if not Has_Stake then
                     Plan_Only := Plan_Only + 1;
                     Put_Line ("square scan: at " & Img (X, 2) & ", " & Img (Y, 2) & (if Way = 0 then " squarely" else " aslant")
                               & ": its plan said yes and it was not founded ('" & Square_Refusal & "')");
                  elsif Camp_State.Floor_Z >= 0.0 and then abs (Stake.Z - Camp_State.Floor_Z) > 2.0 then
                     Fire_Off := Fire_Off + 1;
                     Put_Line ("square scan: at " & Img (X, 2) & ", " & Img (Y, 2) & (if Way = 0 then " squarely" else " aslant")
                               & ": its fire's place is at " & Img (Stake.Z, 2) & " m, its floor to be at "
                               & Img (Camp_State.Floor_Z, 2) & " m");
                  end if;
                  if Has_Stake and then Planned_Row >= 0
                    and then abs (Float (Planned_Row + 1) * 0.25 - Camp_State.Floor_Z) > 0.01
                  then
                     Level_Off := Level_Off + 1;
                     Put_Line ("square scan: at " & Img (X, 2) & ", " & Img (Y, 2) & (if Way = 0 then " squarely" else " aslant")
                               & ": planned at " & Img (Float (Planned_Row + 1) * 0.25, 2) & " m, founded at "
                               & Img (Camp_State.Floor_Z, 2) & " m");
                  end if;
                  if Has_Stake then
                     declare
                        To_Dig  : constant Natural := Camp_State.To_Dig;
                        To_Fill : constant Natural := Camp_State.To_Fill;
                        Floor_Z : constant Float := Camp_State.Floor_Z;
                        Blocks  : constant Natural := Zone_At (Camp_Zone).Blocks;
                        Hollow_Here : constant Natural := Square_Hollow_Columns;     --  (of its founding, just made)
                        Whole   : constant Natural :=      --  (its floor's block columns: fifteen metres, eleven, or ten)
                          (if not Square_Wide then (if Way = 0 then 1_600 else 1_624)
                           elsif Square_Fifteen then (if Way = 0 then 3_600 else 3_612)
                           else (if Way = 0 then 1_936 else 1_984));
                        Spots, Pits, Wet, Ways_In : Natural := 0;
                        Stands, Shut : Natural := 0;
                        Px, Py : Float;
                        Trees_0 : constant Natural := Trees_Felled;
                        Felled, Off_Piles : Natural := 0;
                        W0, W1 : Walls_View;
                        Side_Way : array (1 .. 4) of Float := [others => -1.0];
                     begin
                        Build_Camp_Now;
                        if Walls_Between then
                           Build_Paths_Now (Backward => Paths_Backward, Most => Half_Paths);
                           Walls_Whole;
                        end if;
                        Build_Paths_Now (Backward => Paths_Backward);
                        W0 := Square_Walls_State;            --  (what its walls take, before any of them is laid)
                        declare
                           St : constant Stair_Sites := Square_Stair_Sites;
                           --  (the corners, 1 .. 4 round the square, and the two side ends that meet at each)
                           type End_Ref is record
                              Sd : Positive;
                              Sp : Stair_Spot;
                           end record;
                           Ends : constant array (1 .. 4, 1 .. 2) of End_Ref :=
                             [1 => [(1, At_High), (3, At_High)], 2 => [(1, At_Low), (4, At_High)],
                              3 => [(2, At_Low), (4, At_Low)], 4 => [(2, At_High), (3, At_Low)]];
                           function Corner_Level (C : Positive) return Boolean is
                             (St (Ends (C, 1).Sd, Ends (C, 1).Sp).Level or else St (Ends (C, 2).Sd, Ends (C, 2).Sp).Level);
                           function Corner_Takes (C : Positive) return Boolean is
                             (St (Ends (C, 1).Sd, Ends (C, 1).Sp).Takes or else St (Ends (C, 2).Sd, Ends (C, 2).Sp).Takes);
                           Mids, Levels, Diags, Eachs : Natural := 0;
                        begin
                           for Sd in 1 .. 4 loop
                              if St (Sd, At_Middle).Banked and then not St (Sd, At_Middle).Takes then
                                 High_Mid := High_Mid + 1;
                                 if St (Sd, At_Low).Takes or else St (Sd, At_High).Takes then
                                    High_Mid_End := High_Mid_End + 1;
                                 end if;
                              end if;
                              if St (Sd, At_Middle).Takes then
                                 Mids := Mids + 1;
                                 declare
                                    Lo : constant Stair_Bank := St (Sd, At_Low);
                                    Hi : constant Stair_Bank := St (Sd, At_High);
                                 begin
                                    if Lo.Takes and then Hi.Takes then
                                       End_Both := End_Both + 1;
                                       if Lo.Most_B = Hi.Most_B then
                                          End_Both_Tie := End_Both_Tie + 1;
                                       end if;
                                    elsif Lo.Takes or else Hi.Takes then
                                       End_One := End_One + 1;
                                       declare
                                          Other : constant Stair_Bank := (if Lo.Takes then Hi else Lo);
                                       begin
                                          if Other.Level then
                                             End_One_Level := End_One_Level + 1;
                                          elsif Other.Banked then
                                             End_One_High := End_One_High + 1;
                                          else
                                             End_One_Low := End_One_Low + 1;
                                          end if;
                                       end;
                                    else
                                       End_None := End_None + 1;
                                       if Lo.Banked or else Hi.Banked then
                                          End_None_High := End_None_High + 1;
                                       end if;
                                    end if;
                                 end;
                              end if;
                           end loop;
                           for C in 1 .. 4 loop
                              if Corner_Level (C) then
                                 Levels := Levels + 1;
                                 declare
                                    D : constant Positive := (C + 1) mod 4 + 1;
                                 begin
                                    if Corner_Level (D) then
                                       Diag_Level := Diag_Level + 1;
                                    elsif Corner_Takes (D) then
                                       Diag_Takes := Diag_Takes + 1;
                                       Diags := Diags + 1;
                                    else
                                       Diag_Other := Diag_Other + 1;
                                    end if;
                                 end;
                              elsif Corner_Takes (C) then
                                 Eachs := Eachs + 1;
                              end if;
                           end loop;
                           Mid_Stairs := Mid_Stairs + Mids;
                           Level_Corners := Level_Corners + Levels;
                           Level_Squares (Levels) := Level_Squares (Levels) + 1;
                           Diag_Stairs := Diag_Stairs + Diags;
                           Each_Stairs := Each_Stairs + Eachs;
                           if Mids > 0 then
                              Mid_Squares := Mid_Squares + 1;
                              if Diags = 0 then
                                 Diag_Mid_None := Diag_Mid_None + 1;
                              end if;
                           end if;
                           if Diags > 0 then
                              Diag_Squares := Diag_Squares + 1;
                           end if;
                           if Eachs > 0 then
                              Each_Squares := Each_Squares + 1;
                           end if;
                           Lost_All := Lost_All + W0.Stairs_Lost;
                           Shared_All := Shared_All + W0.Stairs_Shared;
                           By_Level_All := By_Level_All + W0.Stairs_By_Level;
                           for Sd in 1 .. 4 loop
                              if W0.Stair_At (Sd) /= No_Stair then
                                 Stair_Count (W0.Stair_At (Sd)) := Stair_Count (W0.Stair_At (Sd)) + 1;
                                 Stair_Most_B (W0.Stair_At (Sd)) :=
                                   Natural'Max (Stair_Most_B (W0.Stair_At (Sd)), St (Sd, W0.Stair_At (Sd)).Most_B);
                                 Stair_Steps := Stair_Steps + St (Sd, W0.Stair_At (Sd)).Most_B;
                                 if St (Sd, W0.Stair_At (Sd)).Most_B > St (Sd, W0.Stair_At (Sd)).Least_B then
                                    Land_Before := Land_Before + 1;
                                    Land_By (Integer'Min (3, St (Sd, W0.Stair_At (Sd)).Most_B - St (Sd, W0.Stair_At (Sd)).Least_B)) :=
                                      Land_By (Integer'Min (3, St (Sd, W0.Stair_At (Sd)).Most_B - St (Sd, W0.Stair_At (Sd)).Least_B)) + 1;
                                    if Scan_List then
                                       Put_Line ("square scan, a stair's landing: at " & Img (Stake.X, 2) & ", " & Img (Stake.Y, 2)
                                                 & (if Way = 0 then " squarely" else " aslant") & " side" & Sd'Image
                                                 & ": its path" & St (Sd, W0.Stair_At (Sd)).Least_B'Image & " to"
                                                 & St (Sd, W0.Stair_At (Sd)).Most_B'Image & " blocks off the floor across its width");
                                    end if;
                                 end if;
                              end if;
                           end loop;
                           if Scan_List and then (Mids > 0 or else W0.Stairs > 0) then
                              Put_Line ("square scan, stairs: at " & Img (Stake.X, 2) & ", " & Img (Stake.Y, 2)
                                        & (if Way = 0 then " squarely" else " aslant") & ": stairs at "
                                        & Stair_Word (W0.Stair_At (1)) & ", " & Stair_Word (W0.Stair_At (2)) & ", "
                                        & Stair_Word (W0.Stair_At (3)) & ", " & Stair_Word (W0.Stair_At (4))
                                        & "; the bank at each side's low end, middle and high end:"
                                        & Bank_Word (St (1, At_Low)) & Bank_Word (St (1, At_Middle)) & Bank_Word (St (1, At_High))
                                        & " |" & Bank_Word (St (2, At_Low)) & Bank_Word (St (2, At_Middle))
                                        & Bank_Word (St (2, At_High)) & " |" & Bank_Word (St (3, At_Low))
                                        & Bank_Word (St (3, At_Middle)) & Bank_Word (St (3, At_High)) & " |"
                                        & Bank_Word (St (4, At_Low)) & Bank_Word (St (4, At_Middle))
                                        & Bank_Word (St (4, At_High)) & ";" & Levels'Image & " corners level");
                           end if;
                        end;
                        Walls_Whole;
                        W1 := Square_Walls_State;
                        declare
                           St1 : constant Stair_Sites := Square_Stair_Sites;
                        begin
                           for Sd in 1 .. 4 loop
                              if W1.Stair_At (Sd) /= No_Stair then
                                 Land_Stairs_After := Land_Stairs_After + 1;
                                 if St1 (Sd, W1.Stair_At (Sd)).Most_B > St1 (Sd, W1.Stair_At (Sd)).Least_B then
                                    Land_After := Land_After + 1;
                                    if Scan_List then
                                       Put_Line ("square scan, a stair's landing, its walls whole: at " & Img (Stake.X, 2) & ", "
                                                 & Img (Stake.Y, 2) & (if Way = 0 then " squarely" else " aslant") & " side" & Sd'Image
                                                 & ": its path" & St1 (Sd, W1.Stair_At (Sd)).Least_B'Image & " to"
                                                 & St1 (Sd, W1.Stair_At (Sd)).Most_B'Image & " blocks off the floor across its width");
                                    end if;
                                 end if;
                              end if;
                           end loop;
                        end;
                        Felled := Trees_Felled - Trees_0;
                        Rebuild_Dirty;
                        Advance (1.0, Hours);
                        Rebuild_Dirty;
                        Px := Stake.X - Pit_Reach;
                        while Px <= Stake.X + Pit_Reach loop
                           Py := Stake.Y - Pit_Reach;
                           while Py <= Stake.Y + Pit_Reach loop
                              declare
                                 Pz : Float;
                                 Kd : constant Spot_Kind := Spot_Look (Stake, Px, Py, Pz);
                              begin
                                 if Kd /= Not_Got_To then
                                    Spots := Spots + 1;
                                 end if;
                                 if Kd = Pit then
                                    Pits := Pits + 1;
                                 elsif Kd = Wet_Drop then            --  (said apart: Spot_Look)
                                    Wet := Wet + 1;
                                 end if;
                              end;
                              Py := Py + 0.5;
                           end loop;
                           Px := Px + 0.5;
                        end loop;
                        for D in 1 .. 4 loop
                           declare
                              Ox : constant Float := Stake.X + (case D is when 1 => Land_Off, when 2 => -Land_Off, when others => 0.0);
                              Oy : constant Float := Stake.Y + (case D is when 3 => Land_Off, when 4 => -Land_Off, when others => 0.0);
                              Oz : constant Float := Castle.Nav.Surface_Z (Ox, Oy);
                           begin
                              if Oz >= 0.0
                                and then Castle.Nav."=" (Castle.Nav.Plan ((Ox, Oy, Oz), Stake).Result, Castle.Nav.Found)
                                and then Castle.Nav."=" (Castle.Nav.Plan (Stake, (Ox, Oy, Oz)).Result, Castle.Nav.Found)
                              then
                                 Ways_In := Ways_In + 1;
                              end if;
                           end;
                        end loop;
                        for D in 1 .. 4 loop
                           declare
                              --  (from the middle of that side's path, wherever its strip has put it; where
                              --  the walking map has no floor at its very middle, from the nearest spot of
                              --  the path that has one)
                              Along : Float;
                              M     : constant Float := Side_Way_M (D, Along);
                           begin
                              Side_Way (D) := M;
                              if M >= 0.0 then
                                 Side_Ways := Side_Ways + 1;
                                 Side_M := Side_M + M;
                                 Side_Most_M := Float'Max (Side_Most_M, M);
                                 if Along /= 0.0 then
                                    Side_Moved := Side_Moved + 1;
                                 end if;
                              else
                                 Side_None := Side_None + 1;
                              end if;
                           end;
                        end loop;
                        --  (the logs of the trees felled for it: lying on the ground as it is now)
                        for K in 1 .. Pile_Count loop
                           declare
                              Pv : constant Pile_View := Pile_At (K);
                              Fl : Castle.Nav.Floor_List;
                              Fn : Natural;
                              Off : Float := Float'Last;     --  (off the nearest floor of the cell it lies in, or of one beside it)
                              Own : Float := Float'Last;
                           begin
                              for Dx in -1 .. 1 loop
                                 for Dy in -1 .. 1 loop
                                    Castle.Nav.Floors_At (Integer (Float'Floor (Pv.Centre.X * 2.0)) + Dx,
                                                          Integer (Float'Floor (Pv.Centre.Y * 2.0)) + Dy, Fn, Fl);
                                    for F in 1 .. Fn loop
                                       Off := Float'Min (Off, abs (Pv.Centre.Z - Float (Fl (F).Z) * 0.25));
                                       if Dx = 0 and then Dy = 0 then
                                          Own := Float'Min (Own, abs (Pv.Centre.Z - Float (Fl (F).Z) * 0.25));
                                       end if;
                                    end loop;
                                 end loop;
                              end loop;
                              --  (or on the ground of its own block column: at the foot of a wall or a bank
                              --  the cell's floor is the wall's top, and a pile lies where its blocks are)
                              declare
                                 Bx : constant Integer := Integer (Float'Floor (Pv.Centre.X * 4.0));
                                 By : constant Integer := Integer (Float'Floor (Pv.Centre.Y * 4.0));
                                 Bz : constant Integer := Integer (Float'Floor ((Pv.Centre.Z + 0.05) * 4.0));
                              begin
                                 if Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Bz - 1).Mat) in Castle.Blocks.Solid
                                   and then Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat)
                                              not in Castle.Blocks.Solid
                                 then
                                    Own := 0.0;
                                 end if;
                              end;
                              if Pv.Count > 0 and then (if Own < Float'Last then Own > 0.3 else Off > 0.5) then
                                 Off_Piles := Off_Piles + 1;
                                 if Scan_List then
                                    Put_Line ("square scan: a pile of" & Pv.Count'Image & " logs " & Img (Pv.Centre.X - Stake.X, 2)
                                              & " east and " & Img (Pv.Centre.Y - Stake.Y, 2) & " north of its middle lies at "
                                              & Img (Pv.Centre.Z, 2) & " m, "
                                              & (if Own < Float'Last then Img (Own, 2) & " m off the floor there"
                                                 else Img (Off, 2) & " m off the floors beside it (none where it lies)"));
                                 end if;
                              end if;
                           end;
                        end loop;
                        Read_Square_Path (Path_All, Lines => Square_Path,
                                          Said => " at " & Img (X, 2) & ", " & Img (Y, 2)
                                                  & (if Way = 0 then " squarely" else " aslant"));
                        if Square_Path then
                           Put_Line ("square ground at " & Img (X, 2) & ", " & Img (Y, 2)
                                     & (if Way = 0 then " squarely" else " aslant") & ":" & Square_Ground_Hash'Image);
                           Put_Line ("square floor at " & Img (X, 2) & ", " & Img (Y, 2)
                                     & (if Way = 0 then " squarely" else " aslant") & ":"
                                     & Square_Ground_Hash (1, Way /= 0)'Image
                                     & " beyond its path:" & Square_Ground_Hash (2, Way /= 0)'Image & " stairs at:"
                                     & " " & Square_Walls_State.Stair_At (1)'Image & " " & Square_Walls_State.Stair_At (2)'Image
                                     & " " & Square_Walls_State.Stair_At (3)'Image & " " & Square_Walls_State.Stair_At (4)'Image);
                        end if;
                        declare
                           Bars : constant Step_Bars := Square_Walls_State.Steps_Barred;
                        begin
                           for Bk in Step_Bar loop
                              Path_All.Barred (Bk) := Path_All.Barred (Bk) + Bars (Bk);
                           end loop;
                        end;
                        Taken := Taken + 1;
                        Trees_All := Trees_All + Felled;
                        Trees_Most := Natural'Max (Trees_Most, Felled);
                        Piles_Off := Piles_Off + Off_Piles;
                        if Felled > 0 then
                           With_Trees := With_Trees + 1;
                        end if;
                        Stone_Stand_Look (Stake, Pit_Reach, Stands, Shut, Say => False);
                        Stands_All := Stands_All + Stands;
                        Shut_All := Shut_All + Shut;
                        if Shut > 0 then
                           With_Shut := With_Shut + 1;
                           Put_Line ("square scan: at " & Img (X, 2) & ", " & Img (Y, 2) & (if Way = 0 then " squarely" else " aslant")
                                     & ":" & Shut'Image & " of" & Stands'Image
                                     & " places to stand at for stone cannot be got back from");
                        end if;
                        Hollow_All := Hollow_All + Hollow_Here;
                        if Hollow_Here > 0 then
                           With_Hollow := With_Hollow + 1;
                        end if;
                        Pits_All := Pits_All + Pits;
                        Wet_All := Wet_All + Wet;
                        if Wet > 0 then
                           With_Wet := With_Wet + 1;
                        end if;
                        Feet_All := Feet_All + (Whole - Blocks);
                        Dug_Most := Natural'Max (Dug_Most, To_Dig);
                        Filled_Most := Natural'Max (Filled_Most, To_Fill);
                        if Pits > 0 then
                           With_Pits := With_Pits + 1;
                        end if;
                        if Ways_In = 0 then
                           No_Way_In := No_Way_In + 1;
                        end if;
                        Ways (Ways_In) := Ways (Ways_In) + 1;
                        if W0.Columns > 0 then
                           Walled := Walled + 1;
                        end if;
                        if W0.Lifts >= 2 then
                           Set_Back := Set_Back + 1;
                        end if;
                        if W0.Lifts >= 3 then
                           Thrice := Thrice + 1;
                        end if;
                        if W0.Stairs > 0 then
                           Staired := Staired + 1;
                        end if;
                        Stairs_All := Stairs_All + W0.Stairs;
                        Too_High := Too_High + W0.Too_High;
                        Stone_All := Stone_All + W0.Stone_Left;
                        Stone_Most := Natural'Max (Stone_Most, W0.Stone_Left);
                        Earth_Most := Natural'Max (Earth_Most, W0.Dig_Left);
                        Bank_Most := Natural'Max (Bank_Most, W0.Highest_B);
                        Unready_All := Unready_All + W0.Unready;
                        Left_After := Left_After + W1.Stone_Left + W1.Dig_Left;
                        if W0.Outside then
                           Out_Squares := Out_Squares + 1;
                           if (for some Sd in 1 .. 4 => W0.Strip (Sd) > 0) then
                              Strip_Squares := Strip_Squares + 1;
                           end if;
                           for Sd in 1 .. 4 loop
                              Rings_All := Rings_All + W0.Strip (Sd);
                              if W0.Strip (Sd) > 0 then
                                 Strip_Sides := Strip_Sides + 1;
                                 if W0.Need (Sd) > W0.Strip (Sd) then
                                    Short_Sides := Short_Sides + 1;
                                 elsif W0.Need (Sd) < W0.Strip (Sd) then
                                    Spare_Sides := Spare_Sides + 1;
                                 end if;
                              elsif W0.Need (Sd) > 0 then
                                 Bare_Sides := Bare_Sides + 1;
                              end if;
                           end loop;
                           Short_Cols := Short_Cols + W0.Short;
                           Bare_Cols := Bare_Cols + W0.Unwalled;
                           Inside_All := Inside_All + W1.Inside;
                           Capped_All := Capped_All + W0.Capped;
                           Capped_Most := Natural'Max (Capped_Most, W0.Capped);
                        end if;
                        if Pits > 0 or else Ways_In = 0 or else Off_Piles > 0 or else W1.Stone_Left + W1.Dig_Left > 0
                          or else Scan_List
                        then
                           Put_Line ("square scan: at " & Img (Stake.X, 2) & ", " & Img (Stake.Y, 2)
                                     & (if Way = 0 then " squarely" else " aslant") & ": floor at " & Img (Floor_Z, 2)
                                     & " m," & To_Dig'Image & " to dig," & To_Fill'Image & " to fill,"
                                     & Natural'Image (Whole - Blocks) & " block columns left out of it," & Felled'Image
                                     & " trees felled for it (" & Img (Off_Piles) & " of their piles of logs not lying"
                                     & " on the ground); of" & Spots'Image
                                     & " spots" & Pits'Image & " pits; the fire got to and from" & Ways_In'Image
                                     & " of the four sides" & (if Camp_State.Built then "" else "; ITS CAMP NOT BUILT")
                                     & "; walls:" & W0.Columns'Image & " columns, the highest bank" & W0.Highest_B'Image
                                     & " blocks," & W0.Lifts'Image & " lifts," & W0.Stairs'Image & " stairs,"
                                     & W0.Too_High'Image & " sides too high for one," & W0.Stone_Left'Image
                                     & " blocks of stone," & W0.Dig_Left'Image & " of earth to dig off,"
                                     & W0.Unready'Image & " edge columns with no path laid by them;"
                                     & Natural'Image (W1.Stone_Left + W1.Dig_Left) & " blocks left after building;"
                                     & " side ways " & Img (Side_Way (1), 1) & " " & Img (Side_Way (2), 1) & " "
                                     & Img (Side_Way (3), 1) & " " & Img (Side_Way (4), 1)
                                     & (if W0.Outside
                                        then "; rings kept" & W0.Strip (1)'Image & W0.Strip (2)'Image & W0.Strip (3)'Image
                                             & W0.Strip (4)'Image & " asked" & W0.Need (1)'Image & W0.Need (2)'Image
                                             & W0.Need (3)'Image & W0.Need (4)'Image & "," & W0.Short'Image & " steeper,"
                                             & W0.Unwalled'Image & " left earth," & W1.Inside'Image & " of floor stone,"
                                             & W0.Capped'Image & " of strip capped"
                                        else ""));
                        end if;
                     end;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      Reset;
      Put_Line ("square scan, within " & Img (Scan_R, 0) & " m of " & Img (Scn.Stake_X, 0) & ", " & Img (Scn.Stake_Y, 0)
                & " every " & Img (Scan_Step, 0) & " m:" & Sites'Image & " places," & Taken'Image
                & " founded and made;" & With_Pits'Image & " with a pit by them (" & Img (Pits_All) & " spots in all),"
                & No_Way_In'Image & " whose fire cannot be got to and from any side;" & Feet_All'Image
                & " block columns left out of their floors (trees' feet);" & Trees_All'Image & " trees felled for"
                & With_Trees'Image & " of them (" & Img (Trees_Most) & " at the most, " & Img (Piles_Off)
                & " piles of logs not lying on the ground); the most to dig" & Dug_Most'Image
                & " blocks, to fill" & Filled_Most'Image);
      if Wet_All > 0 then
         Put_Line ("square scan, under water:" & Wet_All'Image & " spots by" & With_Wet'Image
                   & " of them lie under water off a drop, waded into and not out of: by the half metre one who draws"
                   & " water stops short at, there is a way back from where they would stop (said, no pit)");
      end if;
      Put_Line ("square scan, hollows:" & Hollow_All'Image & " of the block columns left out of their floors are hollows shut in"
                & " by standing rock, at" & With_Hollow'Image & " of them (left as they lie: dug to the floor's level they are pits)");
      Put_Line ("square scan, bouts:" & Bouts_More'Image & " of them took more than one bout of wall building on the spot ("
                & Img (Bouts_Most) & " at the most): a flight of steps is planned from the treads laid");
      Put_Line ("square scan, stone:" & Stands_All'Image & " places the band is sent to stand at for stone within reach of"
                & " their paths' corners;" & Shut_All'Image & " of them cannot be got back from (by" & With_Shut'Image
                & " squares)");
      Put_Line ("square scan, walls" & (if Square_Walls then "" else " (off)") & ":" & Walled'Image & " of them walled,"
                & Set_Back'Image & " with a wall set back (" & Img (Thrice) & " twice)," & Staired'Image
                & " with a stair (" & Img (Stairs_All) & " stairs in all)," & Too_High'Image
                & " sides too high for one; the highest bank" & Bank_Most'Image & " blocks;" & Stone_All'Image
                & " blocks of stone in all, the most for one" & Stone_Most'Image & ", the most earth to dig off"
                & Earth_Most'Image & ";" & Unready_All'Image & " edge columns with no path laid by them;"
                & Left_After'Image & " blocks left after building; the fire got to and from 0, 1, 2, 3, 4 sides:"
                & Ways (0)'Image & "," & Ways (1)'Image & "," & Ways (2)'Image & "," & Ways (3)'Image & ","
                & Ways (4)'Image & "; from the middle of a side's path to the fire and back:" & Side_Ways'Image
                & " ways, " & Img (Side_M, 1) & " m in all, the longest " & Img (Side_Most_M, 1) & " m;"
                & Side_None'Image & " with no way;" & Side_Moved'Image
                & " of the ways from beside the middle (no floor of the walking map at the path's very middle)");
      Put_Line ("square scan, how their paths step:" & Path_Words (Path_All));
      Put_Line ("square scan, a stair's place" & (if Square_Stair_Corner then " (in a corner of the zone)" else "") & ":"
                & Staired'Image & " squares with a stair," & Stairs_All'Image & " stairs: at a side's low end, middle, high end"
                & Stair_Count (At_Low)'Image & "," & Stair_Count (At_Middle)'Image & "," & Stair_Count (At_High)'Image
                & " (the highest bank one stands against" & Stair_Most_B (At_Low)'Image & "," & Stair_Most_B (At_Middle)'Image
                & "," & Stair_Most_B (At_High)'Image & " blocks;" & Stair_Steps'Image & " blocks of bank gone up or down by"
                & " them in all);" & Lost_All'Image & " sides that would have one at their middle take none at either end,"
                & Shared_All'Image & " sides' stairs are another side's in the corner they meet at;" & By_Level_All'Image
                & " stairs stand in a corner where the path of the side met there comes in level");
      Put_Line ("square scan, where a stair lands: of" & Stairs_All'Image & " stairs" & Land_Before'Image
                & " stand against a path that does not lie at one row across their width as it is laid (a block off"
                & Land_By (1)'Image & ", two" & Land_By (2)'Image & ", three or more" & Land_By (3)'Image & "); of"
                & Land_Stairs_After'Image & " with their walls whole" & Land_After'Image);
      Put_Line ("square scan, where a stair can stand:" & Mid_Stairs'Image & " sides at" & Mid_Squares'Image
                & " squares take one at their middle; of those sides" & End_One'Image
                & " take one at one end only (the other end level" & End_One_Level'Image & ", a bank under a stair's"
                & End_One_Low'Image & ", over a stair's or mixed" & End_One_High'Image & ")," & End_Both'Image
                & " at both ends (" & Img (End_Both_Tie) & " of them as high at both)," & End_None'Image
                & " at neither (" & Img (End_None_High) & " for an end too high);" & High_Mid'Image
                & " sides are too high at their middle, " & Img (High_Mid_End) & " of them with an end that takes one");
      Put_Line ("square scan, level corners: squares with 0, 1, 2, 3, 4 corners where the path comes in level:"
                & Level_Squares (0)'Image & "," & Level_Squares (1)'Image & "," & Level_Squares (2)'Image & ","
                & Level_Squares (3)'Image & "," & Level_Squares (4)'Image & ";" & Level_Corners'Image
                & " such corners: the corner diagonally across takes a stair at" & Diag_Takes'Image
                & ", is level too at" & Diag_Level'Image & ", is neither at" & Diag_Other'Image
                & "; one stair at each corner diagonally across from a level one:" & Diag_Stairs'Image & " stairs at"
                & Diag_Squares'Image & " squares, and" & Diag_Mid_None'Image & " of the" & Mid_Squares'Image
                & " squares with a stair at a side's middle have none; one at every corner that takes one and is not"
                & " level:" & Each_Stairs'Image & " stairs at" & Each_Squares'Image & " squares");
      Put_Line ("square scan, walls outside the floor:" & Out_Squares'Image & " of them founded so;" & Strip_Squares'Image
                & " with a strip kept," & Strip_Sides'Image & " sides," & Rings_All'Image & " rings in all; of those sides"
                & Short_Sides'Image & " are asked more rings by their path as laid than were kept and" & Spare_Sides'Image
                & " fewer;" & Bare_Sides'Image & " sides with none kept are asked for a wall;" & Short_Cols'Image
                & " columns of wall steeper for want of a ring," & Bare_Cols'Image
                & " edge columns of floor left an earth bank;" & Inside_All'Image
                & " columns of floor of stone that are no stair's;" & Capped_All'Image
                & " columns of strip capped with stone at the path's level (" & Img (Capped_Most)
                & " at the most);" & Level_Off'Image & " founded at another level than they were planned at;"
                & Plan_Only'Image & " planned and not founded;" & Fire_Off'Image
                & " with the fire's place more than 2 m off the floor's level");
   end Square_Scan;

   --  --herd-scan R STEP: a colony founded (a plain stake, a band of six with no jobs) at every
   --  place of that grid that has land to stand on, and its herds looked at where they were put
   --  and a game hour on.  A herd's node or a deer that stands more than Aloft_M over the land
   --  as the generator made it is up a tree or on a boulder: the land's height is the
   --  generator's own (Castle.Maps.Height), so that nothing the walking map says is taken for
   --  it; what the floor it stands on is made of is read from the blocks.  One still up there
   --  after the hour could not walk off it.  (John, 2026-11-22, with a picture of deer up a
   --  spruce: "get stuck in the tree if they spawn in inside a tree?")
   Herd_R    : Float := 0.0;
   Herd_Step : Float := 20.0;
   procedure Herd_Scan is
      use Castle.Colony;
      N : constant Integer := Integer (Float'Floor (Herd_R / Herd_Step));
      Aloft_M : constant := 1.5;
      Sites, No_Land, Founded, Herds_Put, Herds_Aloft, Deer_Put, Deer_Aloft, Deer_Left_Aloft : Natural := 0;
      Herds_Held, Deer_Held, Deer_Left_Held : Natural := 0;     --  (that cannot walk off where they are: Castle.Herds.Can_Walk_Off)
      On_Trunk, On_Rock, On_Other : Natural := 0;
      function Land (P : Vec3) return Float is
        (W.Height (Castle.Fields.Idx (Integer (Float'Floor (P.X)), Integer (Float'Floor (P.Y)))));
      --  What the floor at P stands on: of the four block columns of its cell, a trunk's first,
      --  then a boulder's, then whatever else is solid there.
      function Under (P : Vec3) return Material is
         Bx0 : constant Integer := 2 * Integer (Float'Floor (P.X / Castle.Nav.Cell_M));
         By0 : constant Integer := 2 * Integer (Float'Floor (P.Y / Castle.Nav.Cell_M));
         Bz  : constant Integer := Integer (Float'Floor (P.Z * 4.0 + 0.5)) - 1;
         Found : Material := Air;
      begin
         for K in 0 .. 3 loop
            declare
               M : constant Material := Castle.World_Blocks.Block_At (Bx0 + K mod 2, By0 + K / 2, Bz).Mat;
            begin
               if M in Trunk then
                  return M;
               elsif M = Boulder or else (Found = Air and then Class_Of (M) = Solid) then
                  Found := M;
               end if;
            end;
         end loop;
         return Found;
      end Under;
      --  (a deer: that far over the land and on a trunk or a boulder.  On a mountainside the land's
      --  height, kept by the metre, is itself a metre or two off under a deer standing on bare rock.)
      function Up_There (P : Vec3) return Boolean is
        (P.Z - Land (P) > Aloft_M and then (Under (P) in Trunk or else Under (P) = Boulder));
   begin
      Castle.Herds.Set_Walk_Off (not Scn.Herds_Anywhere);   --  (the scenario is not applied here: its one option that bears)
      for I in -N .. N loop
         for J in -N .. N loop
            declare
               X : constant Float := Scn.Stake_X + Float (I) * Herd_Step;
               Y : constant Float := Scn.Stake_Y + Float (J) * Herd_Step;
               Z : Float;
            begin
               Sites := Sites + 1;
               Reset;
               Set_Arrival (False);                        --  (the band at the stake at once, as the count was made)
               Load_Ground (X, Y);
               Z := Castle.Nav.Surface_Z (X, Y);
               if Z < 0.0 or else Z - Land ((X, Y, Z)) > Aloft_M then
                  No_Land := No_Land + 1;                  --  (water, a wall of rock, a tree's top: no stake)
               else
                  Place_Stake ((X, Y, Z), 6, Seed);
               end if;
               if Has_Stake then
                  Founded := Founded + 1;
                  Advance (1.0, Hours);                    --  (its herds are put down at its first step)
                  for H in 1 .. Castle.Herds.Herd_Count loop
                     declare
                        Nd : constant Vec3 := Castle.Herds.Node (H);
                        Up : constant Float := Nd.Z - Land (Nd);
                     begin
                        Herds_Put := Herds_Put + 1;
                        if not Castle.Herds.Can_Walk_Off (Nd) then
                           Herds_Held := Herds_Held + 1;
                        end if;
                        if Up > Aloft_M then
                           Herds_Aloft := Herds_Aloft + 1;
                           if Under (Nd) in Trunk then
                              On_Trunk := On_Trunk + 1;
                           elsif Under (Nd) = Boulder then
                              On_Rock := On_Rock + 1;
                           else
                              On_Other := On_Other + 1;
                           end if;
                           Put_Line ("herd scan: stake " & Img (X, 1) & " " & Img (Y, 1) & ": herd" & H'Image
                                     & " put at " & Img (Nd.X, 2) & " " & Img (Nd.Y, 2) & " " & Img (Nd.Z, 2) & ", "
                                     & Img (Up, 2) & " m over the land, on " & Material'Image (Under (Nd)));
                        end if;
                     end;
                  end loop;
                  for K in 1 .. Castle.Herds.Deer_Slots loop
                     if Castle.Herds.Alive (K) then
                        Deer_Put := Deer_Put + 1;
                        if Up_There (Castle.Herds.Where (K)) then
                           Deer_Aloft := Deer_Aloft + 1;
                        end if;
                        if not Castle.Herds.Can_Walk_Off (Castle.Herds.Where (K)) then
                           Deer_Held := Deer_Held + 1;
                        end if;
                     end if;
                  end loop;
                  for S in 1 .. 60 loop
                     Advance (1.0, Hours + Long_Float (S) / 60.0);
                  end loop;
                  for K in 1 .. Castle.Herds.Deer_Slots loop
                     if Castle.Herds.Alive (K) and then Up_There (Castle.Herds.Where (K)) then
                        Deer_Left_Aloft := Deer_Left_Aloft + 1;
                     end if;
                     if Castle.Herds.Alive (K) and then not Castle.Herds.Can_Walk_Off (Castle.Herds.Where (K)) then
                        Deer_Left_Held := Deer_Left_Held + 1;
                        declare
                           P : constant Vec3 := Castle.Herds.Where (K);
                           N : Natural;
                           F : Castle.Nav.Floor_List;
                           Line : Unbounded_String;
                        begin
                           Castle.Nav.Floors_At (Integer (Float'Floor (P.X / Castle.Nav.Cell_M)),
                                                 Integer (Float'Floor (P.Y / Castle.Nav.Cell_M)), N, F);
                           for Q in 1 .. N loop
                              Append (Line, " [" & Img (Float (F (Q).Z) * 0.25, 2) & " m, water" & F (Q).Water'Image
                                            & (if F (Q).Speed > 0.0 then "" else ", not walked") & "]");
                           end loop;
                           Put_Line ("herd scan: stake " & Img (X, 1) & " " & Img (Y, 1) & ": a deer at " & Img (P.X, 2) & " "
                                     & Img (P.Y, 2) & " " & Img (P.Z, 2) & " cannot walk off, an hour on: "
                                     & Img (P.Z - Land (P), 2) & " m over the land, on " & Material'Image (Under (P))
                                     & "; its cell's floors:" & To_String (Line));
                        end;
                     end if;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      Put_Line ("herd scan:" & Sites'Image & " places," & No_Land'Image & " with no land to stake," & Founded'Image
                & " founded;" & Herds_Put'Image & " herds put down," & Herds_Aloft'Image & " more than "
                & Img (Float (Aloft_M), 1) & " m over the land (" & Img (On_Trunk) & " on a trunk, " & Img (On_Rock)
                & " on a boulder, " & Img (On_Other) & " on something else);" & Deer_Put'Image & " deer,"
                & Deer_Aloft'Image & " of them put down that far up a trunk or a boulder, and" & Deer_Left_Aloft'Image
                & " up one a game hour on");
      Put_Line ("herd scan: where a deer cannot walk " & Img (Float (Castle.Herds.Leave_M), 0) & " m off (up a step, down a metre, into no"
                & " water):" & Herds_Held'Image & " herds put down," & Deer_Held'Image & " deer put down, and" & Deer_Left_Held'Image
                & " deer a game hour on");
   end Herd_Scan;

   --  --arrival-scan R STEP: a square founded as the player founds one (thirteen, every rule at its
   --  default, the arrival on) at every place of that grid whose plan takes one, and the band followed
   --  in, a second at a time, until the last of it is at its place or ten minutes have gone: the way in,
   --  where each cart's place was found and where it stands, when all were in, and who was not.  A line
   --  a place, then the counts.  (2026-11-25: the arrival, counted over real places before the gate.)
   Arrival_R    : Float := 0.0;
   Arrival_Step : Float := 20.0;
   procedure Arrival_Scan is
      use Castle.Colony;
      N : constant Integer := Integer (Float'Floor (Arrival_R / Arrival_Step));
      Sites, Founded, No_Way, Cart_All, All_In, Not_In_People : Natural := 0;
      Kinds : array (1 .. Max_Carts, Stand_Kind) of Natural := [others => [others => 0]];
      Far_Most : array (1 .. Max_Carts) of Float := [others => 0.0];
      Secs_All, Secs_Most : Natural := 0;
      Horse_In_Shafts, Horse_Led_Still : Natural := 0;
      function Flat (P, Q : Vec3) return Float is
        (Ada.Numerics.Elementary_Functions.Sqrt ((P.X - Q.X) ** 2 + (P.Y - Q.Y) ** 2));
      Name : constant array (Stand_Kind) of String (1 .. 7) :=
        [No_Cart => "none   ", By_Stake => "stake  ", Near_Way_End => "near   ", On_The_Way => "way    ",
         Where_It_Started => "started"];
   begin
      for I in -N .. N loop
         for J in -N .. N loop
            declare
               X   : constant Float := Scn.Stake_X + Float (I) * Arrival_Step;
               Y   : constant Float := Scn.Stake_Y + Float (J) * Arrival_Step;
               Way : constant Way_Index := (I + J) mod 2;
               Z   : Float;
               Secs : Natural := 0;
               Hrs  : Long_Float := Hours;
            begin
               Sites := Sites + 1;
               Take_Cart_Away;                             --  (the last one's carts' beds not left standing)
               Reset;
               Load_Ground (X, Y);
               Z := Castle.Nav.Surface_Z (X, Y);
               if Z >= 0.0 and then Plan_Square ((X, Y, Z), Way).Ok then
                  Place_Square ((X, Y, Z), Way, 13, Seed);
               end if;
               if Has_Stake then
                  Founded := Founded + 1;
                  loop
                     Hrs := Hrs + 1.0 / 60.0;
                     Advance (1.0, Hrs);
                     Secs := Secs + 1;
                     exit when Arrival_Of.In_At >= 0.0 or else Secs >= 600;
                  end loop;
                  declare
                     A : constant Arrival_View := Arrival_Of;
                     Out_N : Natural := 0;
                     Line : Unbounded_String;
                  begin
                     if A.Bearing < 0 then
                        No_Way := No_Way + 1;
                     end if;
                     if A.Bearing >= 0 and then A.Cart_M >= A.Long - 0.01 then
                        Cart_All := Cart_All + 1;
                     end if;
                     for M in 1 .. Members loop
                        if Status (M) = "walking in to the camp" or else Leading_Horse (M) > 0 then
                           Out_N := Out_N + 1;
                        end if;
                     end loop;
                     if A.In_At >= 0.0 then
                        All_In := All_In + 1;
                        Secs_All := Secs_All + Secs;
                        Secs_Most := Natural'Max (Secs_Most, Secs);
                     end if;
                     Not_In_People := Not_In_People + Out_N;
                     for K in 1 .. Cart_Count loop
                        Kinds (K, A.Stood (K)) := Kinds (K, A.Stood (K)) + 1;
                        if Cart_Of (K).Here then
                           Far_Most (K) := Float'Max (Far_Most (K), Flat (Cart_Of (K).At_P, Stake));
                        end if;
                        Append (Line, "; " & (if K = 1 then "lord's " else "kit ") & Name (A.Stood (K))
                                & (if Cart_Of (K).Here
                                   then Img (Flat (Cart_Of (K).At_P, Stake), 1) & " m"
                                        & (if Cart_Of (K).Towed then " in tow" else "")
                                   else " none"));
                     end loop;
                     for H in 1 .. Horse_Count loop
                        if Horse (H).Cart > 0 then
                           Horse_In_Shafts := Horse_In_Shafts + 1;
                        elsif Horse (H).Led_By > 0 then
                           Horse_Led_Still := Horse_Led_Still + 1;
                        end if;
                     end loop;
                     Put_Line ("arrival scan: " & Img (X, 1) & " " & Img (Y, 1) & (if Way = 0 then " squarely" else " aslant")
                               & ": " & (if A.Bearing < 0 then "no way in"
                                         else "way in" & Img (A.Long, 1) & " m from bearing" & A.Bearing'Image
                                              & (if A.Cart_M >= A.Long - 0.01 then ", a cart's all of it"
                                                 else ", a cart's" & Img (A.Cart_M, 1) & " m of it"))
                               & To_String (Line)
                               & (if A.In_At >= 0.0 then "; all in after" & Secs'Image & " s"
                                  else ";" & Out_N'Image & " not in after ten minutes"));
                  end;
               end if;
            end;
         end loop;
      end loop;
      Put_Line ("arrival scan:" & Sites'Image & " places," & Founded'Image & " squares founded;" & No_Way'Image
                & " with no way in (the band at the stake);" & Cart_All'Image & " with a cart's way all the way;"
                & All_In'Image & " all in within ten minutes (on average"
                & Natural'Image (if All_In > 0 then Secs_All / All_In else 0) & " s, at the most" & Secs_Most'Image
                & " s);" & Not_In_People'Image & " people not in; horses still in the shafts" & Horse_In_Shafts'Image
                & ", still led" & Horse_Led_Still'Image);
      for K in 1 .. 2 loop  --  Arrival_Scan founds the original thirteen
         declare
            Line : Unbounded_String;
         begin
            for S in Stand_Kind loop
               Append (Line, " " & Name (S) & Kinds (K, S)'Image);
            end loop;
            Put_Line ("arrival scan: the " & (if K = 1 then "lord's cart" else "kit cart") & "'s place:" & To_String (Line)
                      & "; the furthest from the fire " & Img (Far_Most (K), 1) & " m");
         end;
      end loop;
   end Arrival_Scan;

   procedure Rebuild_Dirty is
   begin
      if not Any_Dirty then
         return;
      end if;
      for CX in Dirty'Range (1) loop
         for CY in Dirty'Range (2) loop
            if Dirty (CX, CY) then
               Dirty (CX, CY) := False;
               if States (CX, CY) = In_Place then
                  Ask (CX, CY);
                  Rebuilt := Rebuilt + 1;
               end if;
            end if;
         end loop;
      end loop;
      Any_Dirty := False;
      Take_All;
   end Rebuild_Dirty;

   --  Every edit undone: the land as the generator makes it, wherever the colony has written since
   --  this was last called.  For a scan that builds on the spot at one place after another whose
   --  ground overlaps (a stockyard against each side of every square of a 20 m grid: what was built
   --  for the last one stood in the next one's ground).  The colony is to be Reset before it.
   procedure Land_Back is
   begin
      Castle.Edits.Clear;
      for CX in Touched'Range (1) loop
         for CY in Touched'Range (2) loop
            if Touched (CX, CY) then
               Touched (CX, CY) := False;
               Dirty (CX, CY) := False;
               if States (CX, CY) = In_Place then
                  Ask (CX, CY);
               end if;
            end if;
         end loop;
      end loop;
      Any_Dirty := False;
      Take_All;
   end Land_Back;

   --  (house K's bed: whether there is a way to it from the stake, and how many points of it, a
   --  tenth of a metre apart, are in a wall of K as it is drawn)
   function Bed_Way (K : Positive; V : Castle.Colony.House_View; Feet : Vec3) return String is
      R  : constant Castle.Nav.Route := Castle.Nav.Plan (Castle.Colony.Stake, Feet);
      In_W : Natural := 0;
      use type Castle.Colony.Drawn_Place;
   begin
      for I in 1 .. R.N - 1 loop
         declare
            A : constant Vec3 := R.Pts (I).P;
            B : constant Vec3 := R.Pts (I + 1).P;
            N : constant Positive := Integer'Max (1, Integer (Ada.Numerics.Elementary_Functions.Sqrt ((B.X - A.X) ** 2 + (B.Y - A.Y) ** 2) * 10.0));
         begin
            for J in 0 .. N - 1 loop
               declare
                  Q : constant Vec3 := A + (B - A) * (Float (J) / Float (N));
               begin
                  if V.Walked_Drawn and then Castle.Colony.House_Place (K, Q.X, Q.Y) = Castle.Colony.In_Its_Wall then
                     In_W := In_W + 1;
                  end if;
               end;
            end loop;
         end;
      end loop;
      return Castle.Nav.Outcome'Image (R.Result) & (if V.Walked_Drawn then "," & In_W'Image & " points of it in a wall"
                                                    else "");
   end Bed_Way;

   --  (where member I's way runs from and to, and how long it is)
   function Way_Ends (I : Positive) return String is
      R   : constant Castle.Colony.Route_View := Castle.Colony.Route_Of (I);
      Len : Float := 0.0;
   begin
      if Castle.Colony."=" (R, null) or else R.N < 2 then
         return "";
      end if;
      for K in 1 .. R.N - 1 loop
         Len := Len + Ada.Numerics.Elementary_Functions.Sqrt
           ((R.Pts (K + 1).P.X - R.Pts (K).P.X) ** 2 + (R.Pts (K + 1).P.Y - R.Pts (K).P.Y) ** 2);
      end loop;
      return " (its way from " & Img (R.Pts (1).P.X, 1) & " " & Img (R.Pts (1).P.Y, 1) & " to "
        & Img (R.Pts (R.N).P.X, 1) & " " & Img (R.Pts (R.N).P.Y, 1) & ", " & Img (Len, 1) & " m)";
   end Way_Ends;

   function State_Hash return String is
      Data : constant Castle.Colony.Bytes := Castle.Colony.Save;
      H    : Unsigned_64 := 16#CBF2_9CE4_8422_2325#;
      Hex  : constant String := "0123456789abcdef";
      Out_S : String (1 .. 16);
   begin
      for B of Data loop
         H := (H xor Unsigned_64 (B)) * 16#0000_0100_0000_01B3#;
      end loop;
      for K in reverse Out_S'Range loop
         Out_S (K) := Hex (Natural (H and 15) + 1);
         H := Shift_Right (H, 4);
      end loop;
      return Out_S & " (" & Img (Integer (Data'Length)) & " bytes)";
   end State_Hash;

   procedure Save_To (Path : String) is
      Err  : Unbounded_String;
      Data : constant Castle.Colony.Bytes := Castle.Colony.Save;
      Blob : Castle.Saves.Blob_Access := new Castle.Saves.Blob'(Castle.Saves.Blob (Data));
      procedure Free is new Ada.Unchecked_Deallocation (Castle.Saves.Blob, Castle.Saves.Blob_Access);
      S    : constant Vec3 := Castle.Colony.Stake;
   begin
      Castle.Saves.Save
        (Path, (Seed => Seed, Clock => Hours, Climate => Climate,
                Cam_X => S.X, Cam_Y => S.Y, Cam_Yaw => 2.5, Cam_Pitch => 0.8, Cam_Dist => 30.0, Colony => Blob), Err);
      Free (Blob);
      Put_Line (if Err = Null_Unbounded_String then "saved " & Path & " (" & Img (Castle.Edits.Count) & " edits)"
                else "save failed: " & To_String (Err));
   end Save_To;

   --  The lines "steps" and "sheer" of a zone that keeps a strip for its walls (--ring-stats of a stockpile;
   --  --edge-stats of the stable: Castle.Colony.Set_Wall_Steps, Set_Stable_Rim).
   procedure Put_Steps (Said : String; Z : Positive; Stepped : Boolean; C : Castle.Colony.Rim_Count) is
   begin
      if Stepped then
         Put_Line ("steps " & Said & ": zone" & Z'Image & ", its walls stepped in a strip of" & C.Rings'Image
                   & " rings:" & C.Walls'Image & " block columns of wall (the most lifts" & C.Lifts'Image
                   & ")," & C.Walls_Done'Image & " of them with nothing more to dig or lay"
                   & (if C.Walls_Done < C.Walls
                      then " (the first of the others block column" & C.Undone_X'Image & C.Undone_Y'Image
                           & ", its ground's top at row" & C.Undone_Top'Image & ", its plan's at" & C.Undone_Plan'Image
                           & " with stone from" & C.Undone_Stone'Image & ")"
                      else "")
                   & "," & C.Short'Image & " steeper than a ring a lift;" & C.Waits'Image
                   & " waiting for their path to be laid;" & C.Beyond'Image
                   & " beyond the wall or where none is wanted:" & C.Beyond_Laid'Image
                   & " laid as a path's ground (" & Img (C.Beyond_Off)
                   & " of them at another row than the ground straight out beyond them"
                   & (if C.Beyond_Off > 0
                      then ", the most" & C.Beyond_Off_Most'Image & " blocks, block column"
                           & C.Off_X'Image & C.Off_Y'Image & " laid at row" & C.Off_Own'Image
                           & " with the ground beyond at row" & C.Off_Plan'Image
                      else "")
                   & ")," & C.Beyond_Land'Image & " left as the land lies ("
                   & Img (C.Beyond_Held) & " of them rock, a boulder, or with a tree or a bush on them"
                   & (if C.Beyond_Land > C.Beyond_Held
                      then "; the first of the others block column" & C.Bare_X'Image & C.Bare_Y'Image
                      else "")
                   & ");" & C.Trees'Image & " trees standing where its wall is to stand");
      end if;
      Put_Line ("sheer " & Said & ": zone" & Z'Image & ":" & C.Sheer'Image
                & " block columns of stone at its edge stand more than a lift (a metre) over one squarely beside them"
                & (if C.Sheer > 0
                   then " (the most" & C.Sheer_Most'Image & " blocks, block column" & C.Sheer_X'Image & C.Sheer_Y'Image & ")"
                   else ""));
   end Put_Steps;

   --  --deer-track FILE: where every deer is after each colony second, for
   --  looking at how the herds move (a line a deer: the second, the deer,
   --  its herd, x y z, whether it is in panic, the rows of water it stands
   --  in, and its herd's node).
   Track_Path : Unbounded_String;
   Nav_Stats  : Boolean := False;        --  --nav-stats: what the walking map and the routes cost, at the end
   Site_Map : Boolean := False;          --  --site-map: building supplies and access
   Farm_Stats : Boolean := False;
   Pile_Map : Boolean := False;          --  --pile-map: occupied places, with coordinates for --at and --cam
                                         --  with --tree-stats: standing apple trees as well
   Store_Stats : Boolean := False;       --  --store-stats: who stood for want of room in the stockpiles, at the end
   Stair_Stats : Boolean := False;       --  --stair-stats: where each stair lands, at the end (Castle.Colony.Stair_Landings)
   --  --tree-stats: what the foresters did, a colony second at a time, and
   --  what stood to fell (John, 2026-11-19: "foresters not finding trees in
   --  range"): at each log line the trees standing by how far from the stake;
   --  at the end each forester's hours by what its status said.
   Tree_Stats  : Boolean := False;
   --  --haul-stats: how far loads are carried (the logistics network's measure: metres walked with
   --  something in the arms for each load put down), sampled a colony second at a time.
   Haul_Stats  : Boolean := False;
   --  --feet-stats: how far each of the band's feet are off the floor nearest them of the cell they
   --  are in (the walking map's), a colony second at a time: ground dug or filled under someone
   --  standing on it leaves them in it or over it until they are settled on it.  The worst, when and
   --  whose; the serf-seconds more than a step (half a metre) off, and more than a block; and the
   --  first fourteen of those more than a step off, each with what it was doing.  (Between two cells
   --  a step apart the feet are up to a step off one of them, and stepping down a bank up to a
   --  metre: that much is ordinary, and it is walking.  Someone standing so is the fault.)
   Feet_Stats  : Boolean := False;
   --  --builder-stats: who stands in the ground (a solid block in its own block column at the row of
   --  its feet or the row over it), by what its status says; and how far the builders walk between
   --  two pieces of a site's ground ("going to make the ground ready for ..."), a hovel's and the
   --  storehouse's apart, with how many pieces.  --builder-list N: the first N in the ground, each said.
   --  --seam-stats [M]: at the end, over the block columns within M metres of the stake (60): where trodden
   --  ground (footpath on top: a path laid, a door's way, a floor) lies two blocks or more off the
   --  trodden ground beside it (a jump: half a metre, the most a serf climbs), a block off it (a step),
   --  and the columns of earth or turf left standing a block or more over trodden ground on both sides
   --  of them, or over trodden ground on one side and a hovel's lot on the other (a ridge between a path
   --  and what is built).  --seam-list N: the first N jumps and ridges, each said (12).
   Seam_Stats : Boolean := False;
   Seam_M     : Float := 60.0;
   Seam_List  : Natural := 12;
   Seam_Every_S : Natural := 0;       --  --seam-hours H: counted every H game hours too
   --  --ground-map X0 Y0 X1 Y1: at the end, the block columns of that box (metres) drawn twice, north at
   --  the top: the row of each one's top over the lowest in the box (0 .. 9, a .. z), and whose each is
   --  (P: a path laid, its top footpath; S: stone laid; #: a house's own blocks; l: a hovel's lot; p: a
   --  path planned and not laid; 1 .. 9: that zone's ground; a dot: nobody's).  For looking at how a
   --  path, a zone and what is built meet.  Up to four boxes.
   type Map_Box is array (1 .. 4) of Float;
   Map_Boxes : array (1 .. 4) of Map_Box;
   Map_N     : Natural := 0;
   --  --place-stats: at the end, of the places of the stockpiles (not the stockyard's) that hold something:
   --  how many have a block column of their square metre over the place's own level (what lies there is
   --  drawn at that level: the column stands through it) or under it (it lies over air), and by how many
   --  blocks at the most; and how many of them lie beside the cart's wheels or under its shafts.
   Place_Stats : Boolean := False;
   --  --flat-scan: at the end, of every stockpile (not the stockyard): the ground it lies on, and what one
   --  level under all of it would take, for three levels: the lowest of its ground beside a path (the low
   --  corner of its front), the middle (the median) of its ground beside a path, and the middle of all its
   --  ground.  For each: the deepest cut, the highest fill, the blocks moved, and how much of its front
   --  (its block columns that have a path's column beside them) would lie within two blocks of that
   --  path's column: a step a serf walks both ways.  And (2026-12-11) its places, the overflow's left out:
   --  at how many rows of blocks their middles lie (one made one level, many stepped: tools/pile_flat.sh).
   Flat_Scan : Boolean := False;
   --  What the runner's measures take for the ground's own blocks: the land, whatever it is made
   --  of, a path's surface and stone laid dry.  (Until 2026-11-23 each measure had its own list,
   --  none with ore or a boulder in it: where bog iron lies in the turf, three block columns in
   --  ten at the reference stake, the ground read a block low, and 27 of 29 places there read
   --  as having a block column under their level.)
   function Is_Land (M : Material) return Boolean is
     (M in Bedrock | Granite | Limestone | Sandstone | Dirt | Grass | Sand | Gravel | Clay
         | Coal | Iron_Ore | Bog_Iron | Silver_Ore | Gold_Ore | Rock_Salt | Placer_Gravel | Boulder | Deep
         | Footpath | Fieldstone);
   --  --yard-stats: of every stockpile that is a lumber yard, or has a campfire of one: the standing trees
   --  counted next to it, its campfire (its place, what has been brought for its building, whether it
   --  stands and how it burns, the logs it has taken), the places kept clear for it and what lies on
   --  them, and the logs on its places.  At the start, after an order given later, and at the end; and a
   --  line the moment a campfire stands.  (Castle.Colony.Designate_Stockpile, Yard_Fire.)
   Yard_Stats : Boolean := False;
   Yard_Hours : Boolean := False;   --  --yard-hours: and with every line of the log, with where each forester is
   Fires_Seen : Natural := 0;       --  (campfires built so far: said as each stands)
   Grounds_Seen : Natural := 0;     --  (stockpiles whose ground the band has made level so far: said as each is)
   --  --wall-stats: with every line of the log, after an order given later and at the end, each stockpile
   --  made one level whose banks are to be walled in stone (Castle.Colony.Set_Pile_Walls): the row its floor
   --  is at, its walls' blocks and those laid; and at the end how many of them the band laid, how often one
   --  turned to them and went (to lay, or for stone) and how often one found nothing of them it could do.
   Wall_Stats : Boolean := False;
   --  (and, each colony second, the members whose doing reads "looking for work", and those on an errand of a
   --  stockpile's walls: member-minutes, said at the end)
   Looking_S, Errand_S : Natural := 0;
   procedure Put_Walls (Said : String) is
      use Castle.Colony;
      Any : Boolean := False;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            V : constant Pile_Wall_View := Pile_Walls_Of (Z);
         begin
            if V.Floor >= 0 then
               Any := True;
               Put_Line ("walls " & Said & ": stockpile" & Z'Image & ", its floor at " & Img (Float (V.Floor + 1) * 0.25, 2)
                         & " m:" & V.Blocks'Image & " blocks of stone," & V.Laid'Image & " laid,"
                         & Natural'Image (V.Blocks - V.Laid) & " still to lay");
            end if;
         end;
      end loop;
      if not Any then
         Put_Line ("walls " & Said & ": no stockpile with banks to wall"
                   & (if Pile_Walls then "" else " (--no-pile-walls)"));
      end if;
   end Put_Walls;
   procedure Put_Yards (Said : String) is
      use Castle.Colony;
      Any : Boolean := False;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            V : constant Zone_View := Zone_At (Z);
            F : constant Yard_Fire_View := Yard_Fire (Z);
            Clear, Shut, Laden : Natural := 0;
         begin
            if V.Kind = Stockpile_Zone and then (V.Purpose = Lumber_Yard or else F.Set) then
               Any := True;
               if F.Set then
                  for K in 1 .. Cell_Count loop
                     if Zone_Of_Cell (K) = Z
                       and then (Cell_At (K).Centre.X - F.Spot.X) ** 2 + (Cell_At (K).Centre.Y - F.Spot.Y) ** 2
                                <= Float'(Yard_Fire_Clear_M) ** 2
                     then
                        Clear := Clear + 1;
                        if Cell_At (K).Closed then
                           Shut := Shut + 1;
                        end if;
                        if Cell_At (K).Count > 0 then
                           Laden := Laden + 1;
                        end if;
                     end if;
                  end loop;
               end if;
               Put_Line ("yard " & Said & ": zone" & Z'Image
                         & (if V.Purpose = Lumber_Yard then ", a lumber yard" else ", a lumber yard no more")
                         & (if V.Leaving then " (to go)" else "") & ";" & Natural'Image (Trees_Beside (Z))
                         & " trees standing within" & Integer'Image (Integer (Float'(Yard_Wood_M))) & " m of it;"
                         & V.Cells'Image & " places," & V.In_Use'Image & " in use," & V.Holds (Wood)'Image & " logs on them; "
                         & (if not F.Set then "no campfire"
                            else "its campfire at " & Img (F.Spot.X, 2) & " " & Img (F.Spot.Y, 2) & ": "
                                 & (if not F.Built
                                    then "to be built," & F.Stones'Image & " of" & F.Stones_Of'Image & " rock,"
                                         & F.Logs'Image & " of" & F.Logs_Of'Image & " wood brought"
                                    elsif F.Burning then "burning, " & Img (F.Fuel_H, 1) & " h of wood on it"
                                    elsif F.Dying then "dying down, " & Img (F.Ember_H, 1) & " h of embers left"
                                    else "out")
                                 & ";" & F.Burnt'Image & " logs burnt;" & Clear'Image & " places kept clear for it ("
                                 & Shut'Image & " of them closed),"
                                 & Laden'Image & " with something on them"));
               if F.Delivered > 0 then
                  Put_Line ("camp meals " & Said & ": zone" & Z'Image & "," & F.Delivered'Image
                            & " stew points delivered," & F.Stew'Image & " left at the fire");
               end if;
               if Yard_Hours and then F.Set then
                  for I in 1 .. Members loop
                     if not Dead (I) and then Job_Of (I) = Forester then
                        Put_Line ("yard " & Said & ":   " & Name_Of (I) & ", a forester, "
                                  & Img (Ada.Numerics.Elementary_Functions.Sqrt
                                           ((Where (I).X - F.Spot.X) ** 2 + (Where (I).Y - F.Spot.Y) ** 2), 1)
                                  & " m from it: " & Status (I));
                     end if;
                  end loop;
               end if;
            end if;
         end;
      end loop;
      if not Any then
         Put_Line ("yard " & Said & ": no stockpile is a lumber yard");
      end if;
   end Put_Yards;
   --  --wood-map X0 Y0 X1 Y1 STEP: at the start, for a stockpile's ten metres held with its middle at each
   --  point of a grid, how many standing trees the colony counts within Castle.Colony.Yard_Wood_M of it
   --  (Trees_Round: what a designation as a lumber yard goes by; a row a line, north first, "+" where a
   --  forest stands next to it, Yard_Wood_Trees or more).  It reads; nothing of the run moves by it.
   Wood_Map  : Boolean := False;
   Wood_Box  : array (1 .. 5) of Float := [others => 0.0];
   procedure Put_Wood_Map is
      use Castle.Colony;
      Step : constant Float := Float'Max (1.0, Wood_Box (5));
      Y    : Float := Wood_Box (4);
      Open_N, Wood_N : Natural := 0;
   begin
      Put_Line ("wood map: trees standing within" & Integer'Image (Integer (Float'(Yard_Wood_M)))
                & " m of ten metres of ground held at each point, x from " & Img (Wood_Box (1), 0) & " to "
                & Img (Wood_Box (3), 0) & " every " & Img (Step, 0) & " m (a forest:"
                & Integer'Image (Yard_Wood_Trees) & " or more)");
      while Y >= Wood_Box (2) - 0.01 loop
         declare
            X    : Float := Wood_Box (1);
            Line : Ada.Strings.Unbounded.Unbounded_String;
         begin
            while X <= Wood_Box (3) + 0.01 loop
               declare
                  N : constant Natural := Trees_Round (X - 5.0, Y - 5.0, X + 5.0, Y + 5.0);
               begin
                  Ada.Strings.Unbounded.Append (Line, Natural'Image (N) & (if N >= Yard_Wood_Trees then "+" else " "));
                  if N >= Yard_Wood_Trees then
                     Wood_N := Wood_N + 1;
                  else
                     Open_N := Open_N + 1;
                  end if;
               end;
               X := X + Step;
            end loop;
            Put_Line ("wood map: y " & Img (Y, 0) & ":" & Ada.Strings.Unbounded.To_String (Line));
         end;
         Y := Y - Step;
      end loop;
      Put_Line ("wood map:" & Wood_N'Image & " points next to a forest," & Open_N'Image & " not");
   end Put_Wood_Map;
   --  --ring-stats: of every stockpile put down whole (not the stockyard), the block columns that lie
   --  within a path's width of its box, all round it: how many are laid as path, how many are a path's
   --  still to lay, how many are another zone's ground and how many nobody's.  (A stockpile's pathway
   --  goes round its perimeter: Castle.Colony.Set_Pile_Ring.  With the path along its front alone, three
   --  sides of four are nobody's.)  Of a stockpile that keeps a strip round it for its walls
   --  (Castle.Colony.Set_Pile_Rim) the columns counted are that strip and a path's width beyond it, a wall's
   --  top of stone in the strip is counted by itself, and a second line says what the strip's columns are.
   Ring_Stats : Boolean := False;
   type Site_Stop is (Never, At_Yard, At_Stable, At_Pile, At_Ground, At_Trees);
   Stop_At : Site_Stop := Never;

   function Preparation_Left return Natural is
      use Castle.Colony;
      N : Natural := 0;
   begin
      if Stop_At = At_Trees then
         return Box_Trees_Left;
      elsif Stop_At = At_Ground then
         for Z in 1 .. Zone_Count loop
            N := N + Pile_Ground_Of (Z);
         end loop;
      end if;
      return N;
   end Preparation_Left;

   function Partial_Site (Second : Positive; Initial : Natural) return Boolean is
      use Castle.Colony;
      function Under_Way (Site, Unit : String; Done, Total : Natural) return Boolean is
      begin
         if Done = 0 or else Done >= Total then
            return False;
         end if;
         Put_Line (Site & " checkpoint:" & Second'Image & " s," & Done'Image & " of" & Total'Image
                   & " " & Unit & " complete");
         return True;
      end Under_Way;
   begin
      if Stop_At = At_Yard and then Stockyard > 0 then
         declare
            C : constant Rim_Count := Pile_Rim_Count (Stockyard);
         begin
            return Under_Way ("yard", "wall columns", C.Walls_Done, C.Walls);
         end;
      elsif Stop_At = At_Pile then
         for Z in 1 .. Zone_Count loop
            declare
               V : constant Pile_Wall_View := Pile_Walls_Of (Z);
            begin
               if V.Floor >= 0 and then Under_Way ("pile", "blocks", V.Laid, V.Blocks) then
                  return True;
               end if;
            end;
         end loop;
      elsif Stop_At = At_Stable and then Stable > 0 and then Zone_At (Stable).Built then
         declare
            V : constant Pen_View := Pen_At;
         begin
            return Under_Way ("stable", "blocks", V.Wall_Laid, V.Wall_Blocks);
         end;
      elsif Stop_At in At_Ground | At_Trees then
         declare
            Left : constant Natural := Preparation_Left;
         begin
            if Left < Initial then
               if Stop_At = At_Trees then
                  return Under_Way ("clearing", "trees", Initial - Left, Initial);
               elsif Left * 10 >= Initial and then (Initial - Left) * 10 >= Initial then
                  return Under_Way ("ground", "columns", Initial - Left, Initial);
               end if;
            end if;
         end;
      end if;
      return False;
   end Partial_Site;

   procedure Put_Rings (Said : String) is
      use Castle.Colony;
      use Ada.Numerics.Elementary_Functions;
      Way_X : constant array (Way_Index) of Float := [1.0, 1.0, 0.0, -1.0, -1.0, -1.0, 0.0, 1.0];
      Way_Y : constant array (Way_Index) of Float := [0.0, 1.0, 1.0, 1.0, 0.0, -1.0, -1.0, -1.0];
      Half  : constant Float := Path_Width_M / 2.0;
      Any   : Boolean := False;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            V : constant Zone_View := Zone_At (Z);
         begin
            if V.Placed and then V.Kind = Stockpile_Zone and then not V.Yard then
               declare
                  Len  : constant Float := Sqrt (Way_X (V.Way) ** 2 + Way_Y (V.Way) ** 2);
                  Ux   : constant Float := Way_X (V.Way) / Len;
                  Uy   : constant Float := Way_Y (V.Way) / Len;
                  L    : constant Float := Float (V.Along_B) * 0.25 * Len;
                  Side : constant Float := Box_Deep_M (Stockpile_Box);
                  Reach : constant Float := L + Side + 4.0;
                  --  (the strip it keeps for its walls: its box lies that much further from its path's middle line)
                  Gap  : constant Float := Float (V.Rim) * (if V.Way mod 2 = 0 then 0.25 else 0.25 * Sqrt (2.0));
                  All_N, Laid, To_Lay, Zoned, Bare, Walled : Natural := 0;
                  Bare_Said : Ada.Strings.Unbounded.Unbounded_String;      --  (the first few of the nobody's: where, by its frame)
               begin
                  Any := True;
                  for Bx in Integer (Float'Floor ((V.From.X - Reach) * 4.0)) .. Integer (Float'Floor ((V.From.X + Reach) * 4.0)) loop
                     for By in Integer (Float'Floor ((V.From.Y - Reach) * 4.0)) .. Integer (Float'Floor ((V.From.Y + Reach) * 4.0)) loop
                        declare
                           X  : constant Float := (Float (Bx) + 0.5) * 0.25;
                           Y  : constant Float := (Float (By) + 0.5) * 0.25;
                           U  : constant Float := (X - V.From.X) * Ux + (Y - V.From.Y) * Uy;
                           W  : constant Float := (Y - V.From.Y) * Ux - (X - V.From.X) * Uy;      --  (out to its left)
                           Du : constant Float := Float'Max (0.0, Float'Max (-U, U - L));
                           Dv : constant Float := Float'Max (0.0, Float'Max (Half + Gap - W, W - (Half + Gap + Side)));
                           D  : constant Float := Sqrt (Du * Du + Dv * Dv);
                        begin
                           if D > 0.0 and then D <= Path_Width_M + Gap and then Zone_On (X, Y) /= Z then
                              All_N := All_N + 1;
                              declare
                                 --  (the column's own top: the highest land within twelve metres of its front's height)
                                 Mid : constant Integer := Integer (V.From.Z * 4.0);
                                 Top : Integer := -1;
                              begin
                                 for Zb in reverse Integer'Max (1, Mid - 48) .. Mid + 48 loop
                                    if Is_Land (Castle.World_Blocks.Block_At (Bx, By, Zb).Mat) then
                                       Top := Zb;
                                       exit;
                                    end if;
                                 end loop;
                                 if Top >= 0 and then Castle.World_Blocks.Block_At (Bx, By, Top).Mat = Footpath then
                                    Laid := Laid + 1;
                                 elsif Top >= 0 and then Gap > 0.0 and then D <= Gap + 0.01
                                   and then Castle.World_Blocks.Block_At (Bx, By, Top).Mat = Fieldstone
                                 then
                                    Walled := Walled + 1;         --  (a wall's top of stone, in the strip kept for it)
                                 elsif Zone_On (X, Y) /= 0 then
                                    Zoned := Zoned + 1;
                                 elsif On_Path (X, Y) then
                                    To_Lay := To_Lay + 1;
                                 else
                                    Bare := Bare + 1;
                                    if Bare <= 8 then
                                       Ada.Strings.Unbounded.Append
                                         (Bare_Said, " (" & Img (U, 2) & " along," & Img (W - Half - Gap, 2) & " in)");
                                    end if;
                                 end if;
                              end;
                           end if;
                        end;
                     end loop;
                  end loop;
                  Put_Line ("ring " & Said & ": zone" & Z'Image & ":" & All_N'Image & " block columns within a path's width of its box:"
                            & Laid'Image & " laid as path," & To_Lay'Image & " a path's still to lay," & Zoned'Image
                            & " another zone's," & Bare'Image & " nobody's"
                            & (if V.Rim > 0 then "; and" & Walled'Image & " a wall's top of stone in the strip it keeps for them"
                               else "")
                            & (if Bare > 0 then "; the nobody's, by its own frame:" & Ada.Strings.Unbounded.To_String (Bare_Said)
                               else ""));
                  declare
                     C : constant Rim_Count := Pile_Rim_Count (Z);
                  begin
                     Put_Line ("rim " & Said & ": zone" & Z'Image & (if V.Rim > 0 then ", a strip kept for its walls:" else ", none kept:")
                               & C.Columns'Image & " block columns beside its ground"
                               & (if V.Rim > 0 then " off every path's strip;" else ";") & C.Banked'Image
                               & " with the land over its floor, a wall's:" & C.Stone'Image & " stone to the top,"
                               & C.Path_Over'Image & " a path's footpath over the stone," & C.Rock'Image
                               & " stone and rock with no earth in them," & C.Earth'Image
                               & " earth showing; of the rest" & C.Trodden'Image & " trodden as path," & C.Left'Image
                               & " as the land lies; inside its box" & C.Islands'Image
                               & " block columns that the zoning left out," & C.Islands_Over'Image
                               & " of them standing over its floor");
                     Put_Steps (Said, Z, V.Stepped, C);
                  end;
               end;
            elsif V.Placed and then V.Kind = Stockpile_Zone and then V.Yard and then V.Rim > 0 then
               --  (the stockyard's strip, which its storehouse's builders make: Castle.Colony.Set_Yard_Rim)
               Any := True;
               Put_Steps (Said & " (the stockyard)", Z, V.Stepped, Pile_Rim_Count (Z));
            end if;
         end;
      end loop;
      if not Any then
         Put_Line ("ring " & Said & ": no stockpile was put down whole");
      end if;
   end Put_Rings;
   --  --column BX BY: at the end, what stands in that block column (block coordinates, as a ground map
   --  counts them) from six rows over its ground's top to six under it, and whose it is.
   --  --block-at BX BY BZ: sample one world block, including above the ground survey.
   Block_N : Natural := 0;
   Block_Samples : array (1 .. 32, 1 .. 3) of Integer;
   Column_N : Natural := 0;
   Column_At : array (1 .. 16, 1 .. 2) of Integer := [others => [others => 0]];
   --  --carcass-stats: every whole deer that comes to lie on a stockpile's ground, said (the first twelve),
   --  how long each lay there, and at the end how often one was laid down unbutchered, by why.
   Carcass_Stats : Boolean := False;
   Carcass_Lay_S : Natural := 0;                    --  carcass-seconds lying on a stockpile's ground
   Carcass_Lay_N : Natural := 0;                    --  times one came to lie there
   Carcass_Longest : Natural := 0;
   Carcass_Run : array (1 .. Castle.Colony.Max_Carcasses) of Natural := [others => 0];
   Last_Cuts : Castle.Colony.Fresh_View;
   Last_Holder : array (Carcass_Run'Range) of Integer := [others => -1];
   Builder_Stats : Boolean := False;
   Builder_List  : Natural := 12;
   --  --watch MEMBER S0 S1: that member each colony second from S0 to S1: where its feet are, the top
   --  of the ground in its own block column, the walking map's floors of the cell it is in, what its
   --  status says and where its hands go.  (For finding why someone stands in the ground or over it.)
   Watch_Who : Natural := 0;
   Watch_S0, Watch_S1 : Natural := 0;
   --  --wright-stats follows house one by default. Use --wright-site N
   --  for a particular site on a street where other crews are busy.
   --  Read the same stroke as the game and compare against the actual
   --  payments and blocks placed at the end of each colony tick.
   Wright_Stats : Boolean := False;
   Wright_Site : Positive := 1;
   Until_Wall_Joint, At_Wall_Joint : Boolean := False;
   Hearth_Stats : Boolean := False;
   Hearth_Path  : Unbounded_String;
   type Hearth_Moment is (Haul, Tend, Lit, Rest);
   Seen_Fire : array (Hearth_Moment) of Boolean := [others => False];
   Last_Tender : array (1 .. Castle.Colony.Max_Houses) of Natural := [others => 0];
   Was_Warm  : array (Last_Tender'Range) of Boolean := [others => False];
   Warm_Rest : Natural := 0;

   procedure Show_Hearths (S : Natural) is
      use Castle.Colony;
      procedure Capture (When_At : Hearth_Moment) is
      begin
         if not Seen_Fire (When_At) and then Length (Hearth_Path) > 0 then
            Seen_Fire (When_At) := True;
            Save_To (To_String (Hearth_Path) & "-" & When_At'Image & ".castle");
         end if;
      end Capture;
   begin
      for H in 1 .. House_Count loop
         declare
            Hand : constant Natural := Hearth_Hand (H);
            Phase : constant Float := Hearth_Tend (H);
            Left : constant Float := Hearth_Hours (H);
         begin
            if Hand /= Last_Tender (H) or else Phase > 0.0 or else (Left > 0.0) /= Was_Warm (H) then
               declare
                  Mark : constant Vec3 := Hearth_Place (H);
               begin
                  Put_Line ("hearth:" & S'Image & " s house" & H'Image & " hand" & Hand'Image
                            & (if Hand = 0 then "" else " " & Name_Of (Hand) & " " & Status (Hand))
                            & " phase " & Img (Phase, 2) & " left " & Img (Left, 2)
                            & " mark " & Img (Mark.X, 2) & " " & Img (Mark.Y, 2) & " " & Img (Mark.Z, 2)
                            & " wood" & Stored (Wood)'Image);
               end;
            end if;
            if Hand > 0 and then Carrying (Hand) = Wood then
               Capture (Haul);
               if Phase >= 0.28 then
                  Capture (Tend);
               end if;
            elsif Left > 0.0 and then Last_Tender (H) > 0 then
               Capture (Lit);
            end if;
            Last_Tender (H) := Hand;
            Was_Warm (H) := Left > 0.0;
         end;
      end loop;
      for J in 1 .. Members loop
         if Asleep (J) and then At_Home (J) and then Has_Bed (J) and then Was_Warm (Home_Of (J)) then
            Warm_Rest := Warm_Rest + 1;
            Capture (Rest);
         end if;
      end loop;
   end Show_Hearths;

   procedure Show (Tag : String; S : Castle.Views.Sheet);        --  (a sheet as the player reads it, a line a row)

   Early_Stats : Boolean := False;
   Early_Path : Unbounded_String;
   package Camp_Hauls is
      procedure Observe;
      procedure Report;
   end Camp_Hauls;
   package body Camp_Hauls is separate;

   Dressing_Stats : Boolean := False;
   Dressing_Path : Unbounded_String;
   package Dressings is
      procedure Observe;
   end Dressings;
   package body Dressings is
      use Castle.Colony;
      type Moment is (Sweep, Outbound, Tip, Recover, Scoop, Carry, Spread, Applied);
      Seen : array (Moment) of Boolean := [others => False];
      type Ledger is record
         Fresh, Ripe, Dropped, In_Hand, Dressed, Incoming, Spilled : Natural := 0;
      end record;
      Prev : Ledger;
      Last : Integer := -1;

      procedure Observe is
         Total : Ledger;
         function Stamp return String is (" tick" & Ticks'Image & " second" & Clock_S'Image);
         procedure Capture (Stage : Moment) is
         begin
            if Length (Dressing_Path) > 0 and then not Seen (Stage) then
               Seen (Stage) := True;
               Put_Line ("dressing frame: " & Stage'Image & Stamp);
               Save_To (To_String (Dressing_Path) & "-" & Stage'Image & ".castle");
            end if;
         end Capture;
      begin
         if Blend >= 1.0 or else Last = Clock_S then
            return;
         end if;
         Last := Clock_S;
         for Z in 1 .. Zone_Count loop
            declare
               D : constant Compost_View := Compost_At (Z);
            begin
               Total.Fresh := Total.Fresh + D.Fresh;
               Total.Ripe := Total.Ripe + D.Ripe;
               Total.Dropped := Total.Dropped + Boolean'Pos (D.Dropped);
               for L of D.Sweepings loop
                  Total.Spilled := Total.Spilled + Boolean'Pos (L.Day > 0);
               end loop;
            end;
            for N in 1 .. Farm_Groups (Z) * Castle.Arable.Strips_Per_Group loop
               declare
                  S : constant Castle.Arable.Strip := Field_At (Z, N);
               begin
                  for K in 1 .. S.Bays loop
                     if S.Dressed (K) then
                        Total.Dressed := Total.Dressed + 1;
                     end if;
                  end loop;
               end;
            end loop;
         end loop;
         for I in 1 .. Members loop
            declare
               V : constant Dressing_View := Dressing_At (I);
               W : constant Cleanout_View := Cleanout_At (I);
               P : constant Vec3 := Where (I);
            begin
               if Mucking_Phase (I) >= 0.0 then
                  Capture (Sweep);
               elsif W.Yard > 0 then
                  Total.Incoming := Total.Incoming + Boolean'Pos (W.Loaded);
                  Put_Line ("cleanout work:" & Stamp & " worker" & I'Image & " yard" & W.Yard'Image
                            & " bay" & W.Bay'Image & " full " & W.Loaded'Image & " phase " & Img (W.Phase, 4)
                            & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3));
                  if W.Phase >= 0.0 then
                     Capture (if W.Loaded then Tip else Recover);
                  elsif W.Loaded then
                     Capture (Outbound);
                  end if;
               end if;
               if V.Yard > 0 then
                  Total.In_Hand := Total.In_Hand + Boolean'Pos (V.Loaded);
                  Put_Line ("dressing work:" & Stamp & " worker" & I'Image & " yard" & V.Yard'Image
                            & " farm" & V.Farm'Image & " strip" & V.Strip'Image & " section" & V.Section'Image
                            & " full " & V.Loaded'Image & " phase " & Img (V.Phase, 4)
                            & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3));
                  if V.Phase >= 0.0 then
                     Capture (if V.Loaded then Spread else Scoop);
                  elsif V.Loaded then
                     Capture (Carry);
                  end if;
               end if;
            end;
         end loop;
         if Clock_S = 0 or else Prev /= Total then
            Put_Line ("dressing stock:" & Stamp & " fresh" & Total.Fresh'Image & " ready" & Total.Ripe'Image
                      & " loose" & Total.Dropped'Image & " carried" & Total.In_Hand'Image
                      & " applied" & Total.Dressed'Image & " incoming" & Total.Incoming'Image
                      & " spilled" & Total.Spilled'Image);
            if Clock_S > 0 and then Total.Dressed > Prev.Dressed then
               Capture (Applied);
            end if;
            Prev := Total;
         end if;
      end Observe;
   end Dressings;

   Pallet_Stats, Pallet_Ticks : Boolean := False;
   Pallet_Path : Unbounded_String;
   package Pallets is
      procedure Observe;
   end Pallets;
   package body Pallets is
      use Castle.Colony;
      type Maker is (Own_Camp, Own_House, Help_Camp, Help_House);
      type Moment is (Early, Mid, Late);
      Seen : array (Maker, Moment) of Boolean := [others => [others => False]];
      Previous : Natural := 0;

      function XYZ (P : Vec3) return String is
        (Img (P.X, 4) & " " & Img (P.Y, 4) & " " & Img (P.Z, 4));

      procedure Observe is
         Total : constant Natural := Straw_In_Beds;
         function Stamp return String is (" tick" & Ticks'Image & " second" & Clock_S'Image);
      begin
         if Clock_S = 0 then
            Previous := Total;
         elsif Previous /= Total then
            Put_Line ("pallet straw:" & Stamp & " before" & Previous'Image & " total" & Total'Image);
         end if;
         for I in 1 .. Members loop
            declare
               V : constant Pallet_View := Pallet_Work (I);
               Kind : constant Maker :=
                 (if V.Resident = I then (if V.House = 0 then Own_Camp else Own_House)
                  elsif V.House = 0 then Help_Camp else Help_House);
               function Pair return String is (" worker" & I'Image & " resident" & V.Resident'Image);

               procedure Capture (Stage : Moment) is
               begin
                  if not Seen (Kind, Stage) then
                     Seen (Kind, Stage) := True;
                     Put_Line ("pallet frame: " & Kind'Image & " " & Stage'Image & Stamp & Pair);
                     Save_To (To_String (Pallet_Path) & "-" & Kind'Image & "-" & Stage'Image & ".castle");
                  end if;
               end Capture;
            begin
               if V.Resident > 0 then
                  Put_Line ("pallet work:" & Stamp & Pair & " house" & V.House'Image & " sheaves" & V.Sheaves'Image
                            & " before" & Previous'Image & " total" & Total'Image & " progress " & Img (V.Progress, 4)
                            & " at " & XYZ (Where (I)) & " feet " & XYZ (V.Place.Feet)
                            & " toward " & XYZ (V.Place.Toward) & " tuck " & Img (V.Place.Tuck_M, 4) & " " & Kind'Image);
                  --  With another tick queued in Advance, even a paused
                  --  load would step ahead. Only save once that queue
                  --  is empty. Skip the first, still moving, footstep.
                  if Length (Pallet_Path) > 0 and then Blend < 1.0 then
                     if V.Progress in 0.08 .. 0.30 then
                        Capture (Early);
                     elsif V.Progress in 0.42 .. 0.60 then
                        Capture (Mid);
                     elsif V.Progress in 0.72 .. 0.95 then
                        Capture (Late);
                     end if;
                  end if;
               end if;
            end;
         end loop;
         Previous := Total;
      end Observe;
   end Pallets;

   --  **A farmstead's granary going up and coming down** (--granary-stats): a line as each stage of it begins
   --  and whenever who works on it changes, with its sheet and its farmstead's line on it, one whenever what it
   --  holds changes, with who was at it and how far off its walls, and one when it is gone.  At the end, of the serf-seconds its crew worked, how many were
   --  within its walls as drawn (none: nobody goes in), on its ladder, and how far off its walls the rest stood,
   --  and the serf-seconds anybody at all was within them once its ground was marked out.
   package Granaries is
      On : Boolean := False;
      Track : Boolean := False;       --  (--granary-track: and what each of its crew is at, as that changes)
      procedure Watch (Second : Natural);
      procedure Report;
   end Granaries;
   package body Granaries is
      use Castle.Colony;
      use type Castle.Buildings.Building_Kind;
      Last  : array (1 .. Max_Houses) of Unbounded_String;
      Held  : array (1 .. Max_Zones) of Unbounded_String;       --  (by its lot: a house's number moves)
      Stood : array (1 .. Max_Zones) of Boolean := [others => False];
      Was_At : array (1 .. Max_Members) of Unbounded_String;
      Work_S, In_S, Up_S, Far_S, Any_S : Natural := 0;
      Far_Sum : Float := 0.0;
      Far_Most : Float := 0.0;

      --  How far P lies outside a building's walls as drawn (metres; below nought: within them).
      function Off_Walls (V : House_View; P : Vec3) return Float is
         A : Vec3 renames V.Drawn (1);
         function Along (Q : Vec3) return Float is
            D : constant Vec3 := Q - A;
            L : constant Float := Ada.Numerics.Elementary_Functions.Sqrt (D.X * D.X + D.Y * D.Y);
            S : constant Float := ((P.X - A.X) * D.X + (P.Y - A.Y) * D.Y) / L;
         begin
            return Float'Max (-S, S - L);
         end Along;
         U : constant Float := Along (V.Drawn (2));
         W : constant Float := Along (V.Drawn (4));
      begin
         return (if U > 0.0 and then W > 0.0 then Ada.Numerics.Elementary_Functions.Sqrt (U * U + W * W) else Float'Max (U, W));
      end Off_Walls;

      --  What lies in its own places, and how many of those are open.
      function Holds (Z : Positive) return String is
         N : array (Item_Kind) of Natural := [others => 0];
         Open, All_N : Natural := 0;
         Text : Unbounded_String;
      begin
         for C in 1 .. Cell_Count loop
            if Zone_Of_Cell (C) = Z and then Cell_At (C).Fit = Crib then
               All_N := All_N + 1;
               Open := Open + Boolean'Pos (not Cell_At (C).Closed);
               N (Cell_At (C).Kind) := N (Cell_At (C).Kind) + Cell_At (C).Count;
            end if;
         end loop;
         for K in Item_Kind loop
            if N (K) > 0 then
               Append (Text, N (K)'Image & " " & Name (K) & ",");
            end if;
         end loop;
         return (if Length (Text) = 0 then " nothing," else To_String (Text)) & Open'Image & " of" & All_N'Image & " places open";
      end Holds;

      procedure Watch (Second : Natural) is
         Here : array (1 .. Max_Zones) of Boolean := [others => False];
      begin
         for H in 1 .. House_Count loop
            declare
               V : constant House_View := House_At (H);
               Who : Unbounded_String;
            begin
               if V.Kind = Castle.Buildings.Granary then
                  Here (V.Zone) := True;
                  Stood (V.Zone) := True;
                  declare
                     Now : constant Unbounded_String := To_Unbounded_String (Holds (V.Zone));
                     By  : Unbounded_String;
                  begin
                     if Now /= Held (V.Zone) then
                        Held (V.Zone) := Now;
                        for I in 1 .. Members loop
                           if not Dead (I) and then Off_Walls (V, Shown_At (I)) < 1.5 then
                              Append (By, ", " & Name_Of (I) & " " & Status (I) & " " & Img (Off_Walls (V, Shown_At (I)), 2) & " m off");
                           end if;
                        end loop;
                        Put_Line ("granary:" & Second'Image & " s farmstead" & V.Zone'Image & " holds" & To_String (Now) & To_String (By));
                     end if;
                  end;
                  if V.Phase /= Ground then
                     for I in 1 .. Members loop
                        if not Dead (I) and then Off_Walls (V, Shown_At (I)) < 0.0 then
                           Any_S := Any_S + 1;
                           if Any_S <= 10 then
                              Put_Line ("granary:" & Second'Image & " s " & Name_Of (I) & " within the walls of it, " & Status (I));
                           end if;
                        end if;
                     end loop;
                  end if;
                  for I in 1 .. Members loop
                     if Site_Of (I) = H and then not Dead (I) then
                        Append (Who, " " & Name_Of (I));
                        if Track and then Was_At (I) /= Status (I) then
                           Was_At (I) := To_Unbounded_String (Status (I));
                           Put_Line ("granary track:" & Second'Image & " s " & Name_Of (I) & " " & Status (I) & ","
                                     & V.Placed'Image & " laid, at " & Img (Shown_At (I).X, 2) & " " & Img (Shown_At (I).Y, 2)
                                     & " " & Img (Shown_At (I).Z, 2) & ", " & Img (Off_Walls (V, Shown_At (I)), 2) & " m off");
                        end if;
                        if Doing (I) = Picking and then Status (I)'Length > 6 and then Status (I) (1 .. 6) /= "making" then
                           Work_S := Work_S + 1;
                           if Aloft (I) or else Ladder_Site (I) = H then
                              Up_S := Up_S + 1;
                           else
                              declare
                                 D : constant Float := Off_Walls (V, Shown_At (I));
                              begin
                                 if D < 0.0 then
                                    In_S := In_S + 1;
                                    if In_S <= 10 then
                                       Put_Line ("granary:" & Second'Image & " s " & Name_Of (I) & " WITHIN its walls, "
                                                 & Status (I));
                                    end if;
                                 else
                                    Far_S := Far_S + 1;
                                    Far_Sum := Far_Sum + D;
                                    Far_Most := Float'Max (Far_Most, D);
                                 end if;
                              end;
                           end if;
                        end if;
                     end if;
                  end loop;
                  declare
                     Now : constant Unbounded_String :=
                       To_Unbounded_String (V.Phase'Image & (if V.Marked then " (to come down)" else "") & To_String (Who));
                  begin
                     if Now /= Last (H) then
                        Last (H) := Now;
                        Put_Line ("granary:" & Second'Image & " s house" & H'Image & " " & To_String (Now) & ";"
                                  & V.Placed'Image & " of" & V.Blocks'Image & " blocks, logs" & V.Got (Wood)'Image & " of"
                                  & V.Takes (Wood)'Image & ", sheaves" & V.Got (Straw)'Image & " of" & V.Takes (Straw)'Image
                                  & (if V.Phase = Standing then "" else ", waits " & V.Waits'Image));
                        declare
                           Of_It : constant Castle.Views.Sheet := Castle.Views.House (H);
                           Of_Lot : constant Castle.Views.Sheet := Castle.Views.Zone (V.Zone);
                        begin
                           Put_Line ("granary sheet | " & Str (Of_It.Title) & " | " & Str (Of_It.Note));
                           Show ("granary sheet", Of_It);
                           for K in 1 .. Of_Lot.N loop
                              if Str (Of_Lot.Rows (K).Name) = "Granary" then
                                 Put_Line ("farmstead sheet | Granary | " & Str (Of_Lot.Rows (K).Value));
                              end if;
                           end loop;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;
         for Z in Stood'Range loop
            if Stood (Z) and then not Here (Z) then
               Stood (Z) := False;
               Last := [others => Null_Unbounded_String];
               Put_Line ("granary:" & Second'Image & " s farmstead" & Z'Image & "'s is gone, not a block of it left standing:"
                         & House_Count'Image & " houses," & Zone_Count'Image & " zones");
            end if;
         end loop;
      end Watch;

      procedure Report is
      begin
         for H in 1 .. House_Count loop
            declare
               V : constant House_View := House_At (H);
            begin
               if V.Kind = Castle.Buildings.Granary then
                  Put_Line ("granary: at farmstead" & V.Zone'Image & " " & V.Phase'Image
                            & (if V.Marked then ", to come down" else "") & "," & V.Placed'Image & " of" & V.Blocks'Image
                            & " blocks, its corners as drawn " & Img (V.Drawn (1).X, 2) & " " & Img (V.Drawn (1).Y, 2) & ", "
                            & Img (V.Drawn (3).X, 2) & " " & Img (V.Drawn (3).Y, 2)
                            & (if V.Phase = Standing then "" else ", waits " & V.Waits'Image) & "; it holds" & Holds (V.Zone));
               end if;
            end;
         end loop;
         if On then
            Put_Line ("granary crews:" & Work_S'Image & " serf-seconds at work," & Up_S'Image & " up its ladder," & In_S'Image
                      & " within its walls," & Far_S'Image & " beside it (" & Img (Far_Sum / Float (Natural'Max (1, Far_S)), 2)
                      & " m off, the most " & Img (Far_Most, 2) & ");" & Any_S'Image & " serf-seconds of anybody's within its walls");
         end if;
      end Report;
   end Granaries;

   Hive_Stats : Boolean := False;
   Hive_Path : Unbounded_String;
   Last_Hive : array (1 .. Castle.Colony.Max_Members) of Castle.Poses.Hive_Work := [others => Castle.Poses.No_Hive_Work];
   Seen_Hive : array (Castle.Poses.Hive_Work) of Boolean := [others => False];
   Hands_Stats : Boolean := False;
   Tool_Stats : Boolean := False;
   Timber_Stats : Boolean := False;
   Axe_Stats : Boolean := False;
   Wear_Set : Boolean := False;
   Wear : Castle.Colony.Wear_Rate := 1;
   procedure Show (Tag : String; S : Castle.Views.Sheet) is
   begin
      if S.Lost > 0 then
         raise Program_Error with Tag & " sheet overflow";
      end if;
      for I in 1 .. S.N loop
         Put_Line (Tag & " | " & Str (S.Rows (I).Name) & " | " & Str (S.Rows (I).Value));
      end loop;
   end Show;

   --  Follow the same crock from the square to the fire. During the
   --  walk to the pot both the cart and the horse must stand still.
   procedure Show_Crocks (Second : Natural) is
      use Castle.Colony;
      function At_Point (P : Vec3) return String is
        (Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3));
   begin
      for K in 1 .. Cart_Count loop
         declare
            R : constant Cart_Report := Report_On_Cart (K);
            C : constant Cart_View := Cart_Of (K);
         begin
            if R.Handler > 0 and then (R.Action in Fetch_Crock .. Serve_Camp or else R.Stew > 0) then
               Put_Line ("crock:" & Second'Image & " s cart" & K'Image & " " & R.Action'Image
                         & " aboard" & R.Stew'Image & " held" & R.In_Hand'Image
                         & " by " & Name_Of (R.Handler) & " at " & At_Point (Castle.Colony.Where (R.Handler))
                         & " bed " & At_Point (C.At_P) & " " & Img (C.Turn, 4)
                         & (if C.Horse > 0 then " horse " & At_Point (Horse (C.Horse).At_P)
                             & " " & Img (Horse (C.Horse).Turn, 4)
                             & " lead " & Horse (C.Horse).In_Hand'Image else ""));
               if Camp_Meal_Path /= Null_Unbounded_String and then R.Action = Meal_Break then
                  Show ("meal", Castle.Views.Cart (K));
                  Put_Line ("meal saved:" & Second'Image & " s " & Status (R.Handler));
                  Save_To (To_String (Camp_Meal_Path));
                  Camp_Meal_Path := Null_Unbounded_String;
               end if;
               if Crock_Path /= Null_Unbounded_String and then R.Action = Bring_Crock and then R.In_Hand > 0 then
                  Show ("crock", Castle.Views.Cart (K));
                  Put_Line ("crock saved:" & Second'Image & " s " & Status (R.Handler));
                  Save_To (To_String (Crock_Path));
                  Crock_Path := Null_Unbounded_String;
               end if;
            end if;
         end;
      end loop;
   end Show_Crocks;

   --  A single sample connects the request, stock thresholds and
   --  actual loads. Inspecting sheets must never change a replay.
   Site_Beds, Site_Near, Site_Touch, Site_Split : Natural := 0;

   --  Observe the same front stacks as the game. Count each bed
   --  once a second, and the builder only when close enough to work.
   function On_Stack (D : Vec3; Bed : Castle.Colony.Stack_Bed) return Boolean is
      use Ada.Numerics.Elementary_Functions;
      Along : constant Vec3 := (Cos (Bed.Turn), Sin (Bed.Turn), 0.0);
   begin
      return abs D.Z < 0.25 and then abs Dot (D, Along) < Bed.Length * 0.5 + 0.16
        and then abs Dot (D, (-Along.Y, Along.X, 0.0)) < Bed.Width * 0.5 + 0.16;
   end On_Stack;

   --  Price the work already laid from the house's own blueprint.
   --  Comparing deliveries with the stack alone cannot catch a block
   --  wrongly charged for dressing the roof, or dropped at completion.
   type Materials is record
      Started : Boolean := False;
      Phase : Castle.Colony.House_Phase := Castle.Colony.Ground;
      Gable, Logs, Sheaves, Wood_Left, Straw_Left : Natural := 0;
   end record;
   Previous_Stock : array (1 .. Castle.Colony.Max_Houses) of Materials;

   procedure Check_Materials (H : Positive; Site : Castle.Colony.Site_View) is
      use Castle.Colony;
      package CB renames Castle.Buildings;
      use type CB.Building_Kind;
      House : constant House_View := House_At (H);
      Before : Materials renames Previous_Stock (H);
      Now : constant Materials :=
        (True, House.Phase, Site.Frame.Blocks, House.Got (Wood), House.Got (Straw),
         Site.Lying (Wood), Site.Lying (Straw));
      Count, Frame, Boards, Wall, Roof : Natural := 0;
      procedure Piece (Bx, By, Bz : Integer; M : Material; S : CB.Stage; State : Natural) is
         pragma Unreferenced (Bx, By, Bz, State);
      begin
         if M = Air then
            return;
         end if;
         Count := Count + 1;
         if Count <= Site.Placed and then S not in CB.Dress | CB.Smooth then
            case M is
               when Castle.Blocks.Log => Frame := Frame + 1;
               when Plank => Boards := Boards + 1;
               when Daub => Wall := Wall + 1;
               when Thatch => Roof := Roof + 1;
               when others => null;
            end case;
         end if;
      end Piece;
      procedure Read_Plan is new CB.Blueprint (Piece);
   begin
      if House.Kind = CB.Storehouse or else House.Marked or else (not Before.Started and then Site.Built) then
         Before := (others => <>);
         return;
      elsif Now = Before then
         return;
      end if;
      Before := Now;
      Read_Plan (House_Design (H));
      declare
         W : constant Integer := Now.Logs * Planks_Per_Log - Frame - Boards - Now.Wood_Left;
         T : constant Integer := Now.Sheaves * Thatch_Per_Sheaf - Wall - Roof - Now.Straw_Left;
         Sheet : constant Castle.Views.Sheet := Castle.Views.House (H);
         Front : constant String := Castle.Views.Value_Of (Sheet, "By the door");
         Back : constant String := Castle.Views.Value_Of (Sheet, "Back wall");
      begin
         Put_Line ("site use:" & Ticks'Image & " house" & H'Image & " " & House.Phase'Image
                   & " logs" & Now.Logs'Image & " frame" & Frame'Image & " boards" & Boards'Image
                   & " left" & Now.Wood_Left'Image & " offcuts" & W'Image
                   & " sheaves" & Now.Sheaves'Image & " daub" & Wall'Image & " thatch" & Roof'Image
                   & " left" & Now.Straw_Left'Image & " offcuts" & T'Image
                   & " gable" & Now.Gable'Image
                   & (if Front /= "" then " door " & Front elsif Back /= "" then " back " & Back else ""));
      end;
   end Check_Materials;

   procedure Watch_Stacks (Second : Natural) is
      use Castle.Colony;
      use type Castle.Piles.Goods;
   begin
      for H in 1 .. House_Count loop
         declare
            Site : constant Site_View := Site_Progress (H);
         begin
            Check_Materials (H, Site);
            if not Site.Built and then Site.Builder /= 0 then
               for Kind in Castle.Piles.Goods loop
                  declare
                     St : constant Site_Stack := Site_Stack_At (H, Kind);
                  begin
                     if St.Ready and then St.Blocks > 0 then
                        Site_Beds := Site_Beds + 1;
                        if Kind = Castle.Piles.Logs and then St.Blocks mod Planks_Per_Log /= 0 then
                           Site_Split := Site_Split + 1;
                        end if;
                        declare
                           D : constant Vec3 := Shown_At (Site.Builder) - St.Bed.Centre;
                        begin
                           if Dot (D, D) <= Build_Reach_M ** 2 then
                              Site_Near := Site_Near + 1;
                              if On_Stack (D, St.Bed) then
                                 Site_Touch := Site_Touch + 1;
                                 if Site_Touch <= 10 then
                                    Put_Line ("near stock:" & Second'Image & " s site" & H'Image & " " & Kind'Image
                                              & " " & Name_Of (Site.Builder) & " " & Status (Site.Builder));
                                 end if;
                              end if;
                           end if;
                        end;
                     end if;
                  end;
               end loop;
            end if;
         end;
      end loop;
   end Watch_Stacks;

   procedure Show_Timber (Second : Natural; Sheets : Boolean := False) is
      use Castle.Colony;
      G : constant Good_View := Demand_For (Wood);
      V : constant Timber_Request := Workshop_Request;
      F : constant Forest_View := Timber_Source;
      Bill, Total : Natural := 0;
   begin
      for R of Current_Demands loop
         if not R.Food and then R.What = Wood and then R.Kind = Once then
            Total := Total + R.Amount;
            if R.Who = The_Workshop then
               Bill := Bill + R.Amount;
            end if;
         end if;
      end loop;
      if Total /= G.Once then
         raise Program_Error with "wood requests disagree with the producer target";
      end if;
      Put_Line ("request:" & Second'Image & " s " & V.Order'Image & " " & V.Hold'Image
                & " due" & V.Due'Image & " short" & V.Short'Image & " free" & V.Free'Image
                & " camp" & V.Fire'Image & " build" & V.Building'Image & " reserve" & G.Surplus'Image
                & " workshop" & Bill'Image & " have" & G.Have'Image & " low" & G.Low'Image & " high" & G.High'Image
                & " asked " & G.Asked'Image & " lying" & Logs_Lying'Image & " felled" & Trees_Felled'Image
                & " yard" & F.Zone'Image & " cutting" & F.Cutting'Image & " inbound" & F.Incoming'Image
                & " stock" & F.Stock'Image & " claimed" & F.Outgoing'Image);
      for K in 1 .. Pile_Count loop
         declare
            P : constant Pile_View := Pile_At (K);
         begin
            if P.Count > 0 then
               Put_Line ("logs:" & Second'Image & " pile" & K'Image & " owner" & P.Owner'Image
                         & " at " & Img (P.Centre.X, 3) & " " & Img (P.Centre.Y, 3)
                         & " count" & P.Count'Image & " road " & On_Path (P.Centre.X, P.Centre.Y)'Image
                         & " to lay" & Paths_To_Lay'Image & " ground "
                         & Castle.World_Blocks.Block_At
                           (Integer (Float'Floor (P.Centre.X * 4.0)), Integer (Float'Floor (P.Centre.Y * 4.0)),
                            Integer (P.Centre.Z * 4.0) - 1).Mat'Image);
            end if;
         end;
      end loop;
      if Sheets then
         Show ("stores", Castle.Views.Demand);
         if V.House > 0 then
            Show ("shop", Castle.Views.House (V.House));
         end if;
         if F.Zone > 0 then
            Show ("forest", Castle.Views.Zone (F.Zone));
         end if;
      end if;
   end Show_Timber;

   procedure Show_Tools is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      package WR renames Castle.Workrooms;
      use type EQ.Room_Stage;
      Stock : constant EQ.Counts := Kit_On_Rack;
      procedure Room_Ways (H : Positive; Bed : Vec3) is
         R : constant WR.Plan := Room_Plan (H);
         Top : constant Vec3 := WR.Place (R, 0.0, 0.70);
         Rack : constant Vec3 := WR.Stance (R, EQ.Fit_Log_Rack);
         function Way (A, B : Vec3) return String is (Castle.Nav.Plan (A, B).Result'Image);
         function Blocked (P : Vec3) return Boolean is
            Fl : Castle.Nav.Floor_List;
            N : Natural;
         begin
            Castle.Nav.Floors_At (Integer (Float'Floor (P.X * 2.0)), Integer (Float'Floor (P.Y * 2.0)), N, Fl);
            return (for all K in 1 .. N => Fl (K).Speed = 0.0 or else Fl (K).Z /= Integer (P.Z * 4.0));
         end Blocked;
         Solid : Natural := 0;
      begin
         for J in WR.Fitting loop
            if Blocked (WR.Target (R, J)) then
               Solid := Solid + 1;
            end if;
         end loop;
         Put_Line ("room routes: house" & H'Image & " solid" & Solid'Image & " bench " & Way (Stake, Top)
                   & " rack " & Way (Top, Rack) & " bed " & Way (Rack, Bed) & " street " & Way (Bed, Stake));
         if Store_Of (H).Stage in WR.Framed .. WR.Covered then
            declare
               Bay : constant WR.Store_Plan := Store_Plan (H);
            begin
               Put_Line ("store routes: house" & H'Image & " solid " & Blocked (WR.Stock (Bay))'Image
                         & " store " & Way (Stake, WR.Approach (Bay))
                         & " bench " & Way (WR.Approach (Bay), Top));
            end;
         end if;
      end Room_Ways;
   begin
      Put_Line ("tools: serviced" & Tool_Services'Image & ", delivered" & Tool_Deliveries'Image);
      for H in 1 .. House_Count loop
         if Has_Table (H) then
            declare
               V : constant House_View := House_At (H);
               P : constant Vec3 := Table_Place (H);
               Fl : Castle.Nav.Floor_List;
               N : Natural;
               function Way (A, B : Vec3) return String is (Castle.Nav.Plan (A, B).Result'Image);
            begin
               Castle.Nav.Floors_At (Integer (Float'Floor (P.X * 2.0)), Integer (Float'Floor (P.Y * 2.0)), N, Fl);
               Put_Line ("table: house" & H'Image & " owner" & V.Owner'Image & " turned " & V.Walk'Image
                         & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                         & " solid " & Boolean'Image
                           (for all K in 1 .. N => Fl (K).Speed = 0.0 or else Fl (K).Z /= Integer (P.Z * 4.0))
                         & " table " & Way (Stake, Table_Stance (H))
                         & " bed " & Way (Table_Stance (H), V.Bed) & " street " & Way (V.Bed, Stake)
                         & (if V.Bunkmate > 0 then " bunk " & Way (Table_Stance (H), V.Second_Bed) else ""));
            end;
         end if;
         if Has_Stool (H) then
            Put_Line ("stool: house" & H'Image & " turned " & House_At (H).Walk'Image & " diner" & Diner (H)'Image);
         end if;
         for Second in Boolean loop
            if Has_Shelf (H, Second) then
               declare
                  V : constant House_View := House_At (H);
                  I : constant Natural := (if Second then V.Bunkmate else V.Owner);
                  P : constant Vec3 := Shelf_Place (H, Second);
                  Bed : constant Vec3 := (if Second then V.Second_Bed else V.Bed);
               begin
                  Put_Line ("shelf: house" & H'Image & " second " & Second'Image & " owner" & I'Image
                            & " turned " & V.Walk'Image & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                            & " bed " & Img (Bed.X, 2) & " " & Img (Bed.Y, 2)
                            & " street " & Castle.Nav.Plan (Bed, Stake).Result'Image);
                  if I > 0 then
                     for T in EQ.Tool loop
                        if Shelved_Kit (I) (T) then
                           Put_Line ("stored: house" & H'Image & " " & Name_Of (I) & " " & T'Image
                                     & " uses" & Tool_Uses (I) (T)'Image & " " & Doing (I)'Image);
                        end if;
                     end loop;
                  end if;
               end;
            end if;
         end loop;
         if H = Carpenter_House or else Has_Bench (H) then
            declare
               V : constant House_View := House_At (H);
               B : constant Vec3 := Bench_Place (H);
            begin
               Put_Line ("croft: house" & H'Image & " zone" & V.Zone'Image & " " & V.Phase'Image
                         & " resident" & V.Owner'Image & " bench " & Has_Bench (H)'Image
                         & " active " & Boolean'Image (H = Carpenter_House)
                         & " at " & Img (B.X, 2) & " " & Img (B.Y, 2) & " " & Img (B.Z, 2));
               Put_Line ("shed: house" & H'Image & " " & Shed_Of (H)'Image
                         & " at " & Img (Shed_Place (H).X, 2) & " " & Img (Shed_Place (H).Y, 2)
                         & " door " & Img (V.Drawn_Door.X, 2) & " " & Img (V.Drawn_Door.Y, 2));
               if Table_Wood (H) > 0 then
                  Put_Line ("table stock: house" & H'Image & " logs" & Table_Wood (H)'Image);
               end if;
               Put_Line ("room: house" & H'Image & " " & Room_Of (H)'Image & " rack" & Rack_Logs (H)'Image
                         & " rear " & Img (Room_Plan (H).Rear, 2)
                         & " inward " & Img (Room_Plan (H).X.X, 2) & " " & Img (Room_Plan (H).X.Y, 2)
                         & " across " & Img (Room_Plan (H).Y.X, 2) & " " & Img (Room_Plan (H).Y.Y, 2));
               declare
                  P : constant WR.Store_Plan := Store_Plan (H);
               begin
                  Put_Line ("timber site: house" & H'Image & " " & P.Wall'Image
                            & (if P.Wall in WR.Left_Wall .. WR.Rear_Wall then
                               " " & Store_Of (H).Stage'Image & " logs" & Store_Of (H).Logs'Image & " reach "
                               & Img (WR.Approach (P).X, 2) & " " & Img (WR.Approach (P).Y, 2) & " " & Img (WR.Approach (P).Z, 2)
                               & " height " & Img (P.Height, 2) else ""));
               end;
               if Room_Of (H) = EQ.Enclosed and then V.Owner > 0 then
                  Room_Ways (H, V.Bed);
               end if;
            end;
         end if;
      end loop;
      Put_Line ("workshop: bench " & Bench_Built'Image & ", staged" & Bench_Wood'Image
                & ", order " & Bench_Order'Image);
      for T in EQ.Tool loop
         if Tools_Made (T) > 0 or else Tools_Short (T) > 0 then
            Put_Line ("workshop: " & T'Image & " made" & Tools_Made (T)'Image & ", short" & Tools_Short (T)'Image);
         end if;
      end loop;
      for T in EQ.Tool loop
         declare
            Total : Natural := Stock (T);
            Claims : Natural := 0;
         begin
            Put ("kit: " & T'Image & " service after" & EQ.Service_After (T)'Image & ", rack");
            for K in 1 .. Stock (T) loop
               Put (Hook_Uses (T, K)'Image);
            end loop;
            for J in 1 .. Members loop
               if Owned_Kit (J) (T) then
                  Put (", " & Name_Of (J) & Tool_Uses (J) (T)'Image);
                  Total := Total + 1;
               end if;
               if Tool_In_Transit (J) (T) then
                  Put (", carried by " & Name_Of (J));
                  Total := Total + 1;
               elsif Claimed_Kit (J) (T) then
                  Claims := Claims + 1;
               end if;
            end loop;
            New_Line;
            if Total /= Kit_Supply (T) or else Claims > Stock (T) then
               raise Program_Error with "tool count mismatch for " & T'Image;
            end if;
         end;
      end loop;
   end Show_Tools;
   --  A short set-down can fit between whole-second samples. Keep
   --  both the tick of contact and the seconds we can reload.
   procedure Show_Rack (I : Positive; Time : Natural; At_Tick : Boolean) is
      use Castle.Colony;
      T : constant Rack_Transfer := At_Log_Rack (I);
   begin
      if T.House > 0 then
         Put_Line ("rack log:" & Time'Image & (if At_Tick then " ticks " else " s ") & Name_Of (I)
                   & " house" & T.House'Image & (if T.Outside then " outside" else " inside") & " slot" & T.Slot'Image
                   & (if T.Stowing then " put " else " take ") & Img (T.Progress, 3));
      end if;
   end Show_Rack;

   procedure Show_Hands (Second : Natural) is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      use type EQ.Action;
      use type EQ.Project;
      use type EQ.Room_Stage;
      use type Castle.Construction.Operation;
      Left : EQ.Counts := Kit_On_Rack;
   begin
      if Tool_Stats then
         for I in 1 .. Members loop
            Show_Rack (I, Second, At_Tick => False);
            if Home_Meal (I) /= Away then
               declare
                  H : constant Positive := Home_Of (I);
                  P : constant Vec3 := Where (I);
               begin
                  Put_Line ("dining:" & Second'Image & " s " & Home_Meal (I)'Image
                            & " house" & H'Image & " " & Name_Of (I) & " " & Bowl_Of (I)'Image
                            & " " & Doing (I)'Image & " fed " & Img (Fed_Of (I), 3)
                            & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                            & " claim " & Boolean'Image (Diner (H) = I));
               end;
            end if;
         end loop;
      end if;
      if Tool_Stats and then Storehouse > 0 then
         declare
            Trip : constant Timber_View := Workshop_Delivery;
            T : constant Table_View := Table_Delivery;
         begin
            if Trip.Hand > 0 then
               declare
                  P : constant Vec3 := Where (Trip.Hand);
                  Gap : constant Vec3 := (if Carpenter > 0 then P - Where (Carpenter) else (0.0, 0.0, 0.0));
               begin
                  Put_Line ("timber:" & Second'Image & " s " & Trip.Phase'Image & " " & Trip.Order'Image
                            & " house" & Trip.House'Image & " hand" & Trip.Hand'Image & " " & Name_Of (Trip.Hand)
                            & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                            & " logs" & Carried (Trip.Hand)'Image
                            & (if Carpenter > 0 and then Trip.Phase = Staging_Log
                               then " clear " & Boolean'Image (Dot (Gap, Gap) >= 0.50 ** 2) else ""));
               end;
            end if;
            for K in EQ.Furniture loop
               if Furniture_Store (K) > 0 or else (T.Kind = K and then T.To_Store > 0) then
                  Put_Line ("joinery:" & Second'Image & " s " & K'Image
                            & (if T.Kind = K and then T.To_Store > 0 then " INCOMING" & T.To_Store'Image
                               elsif T.Kind = K and then T.From_Store > 0 then " RESERVED" & T.From_Store'Image
                               else " STORED" & Furniture_Store (K)'Image)
                            & " hand" & Natural'Image (if T.Kind = K then T.Hand else 0));
               end if;
            end loop;
         end;
      end if;
      if Tool_Stats and then Table_Delivery.Phase /= No_Bundle then
         declare
            T : constant Table_View := Table_Delivery;
            P : constant Vec3 := (if T.Hand > 0 then Where (T.Hand) else T.Place);
         begin
            if T.Home > 0 and then T.Phase in Packed | Collecting | Lifting_Table then
               declare
                  Key : constant String :=
                    (case T.Kind is
                        when EQ.Make_Smoking_Rack => "Smoking rack",
                        when EQ.Make_Table => "Trestle table",
                        when EQ.Make_Stool => "Stool",
                        when EQ.Make_Shelves => (if T.Second then "Second tool shelf" else "Tool shelf"));
               begin
                  Put_Line ("recipient:" & Second'Image & " s house" & T.Home'Image & " " & Key & " "
                            & Castle.Views.Value_Of (Castle.Views.House (T.Home), Key));
               end;
            elsif Storehouse > 0 and then T.Home = 0 and then T.Source = 0 and then T.From_Store = 0 and then T.To_Store = 0 then
               declare
                  Key : constant String := Capital (EQ.Name (T.Kind));
               begin
                  Put_Line ("recipient:" & Second'Image & " s storehouse" & Storehouse'Image & " " & Key & " "
                            & Castle.Views.Value_Of (Castle.Views.House (Storehouse), Key));
               end;
            end if;
            Put_Line ((case T.Kind is
                        when EQ.Make_Stool => "seating:", when EQ.Make_Table => "furniture:",
                        when EQ.Make_Smoking_Rack => "smoking rack:", when EQ.Make_Shelves => "shelving:")
                      & Second'Image & " s " & T.Phase'Image & " from" & T.Source'Image
                      & " hand" & T.Hand'Image & " home" & T.Home'Image
                      & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2));
         end;
      end if;
      if Tool_Stats and then Bench_Site > 0 and then Store_Of (Bench_Site).Wall in
        Castle.Workrooms.Left_Wall .. Castle.Workrooms.Rear_Wall
      then
         declare
            S : constant Castle.Workrooms.Timber_Store := Store_Of (Bench_Site);
         begin
            Put_Line ("outshut:" & Second'Image & " s house" & Bench_Site'Image & " " & S.Wall'Image & " "
                      & S.Stage'Image & " logs" & S.Logs'Image & " for " & Bench_Order'Image
                      & " boards" & Table_Wood (Bench_Site)'Image & " rack" & Rack_Logs (Bench_Site)'Image);
         end;
      end if;
      if Tool_Stats and then (Bench_Order /= EQ.No_Project or else Bench_Wood > 0) then
         declare
            K : constant Natural := Carpenter;
            B : constant Vec3 := Bench_At;
            Stroke : constant Castle.Construction.Stroke :=
              (if K > 0 then Building_Work (K) else Castle.Construction.At_Rest);
         begin
            Put_Line ("bench:" & Second'Image & " s " & Bench_Order'Image & " staged" & Bench_Wood'Image
                      & " at " & Img (B.X, 2) & " " & Img (B.Y, 2) & " " & Img (B.Z, 2)
                      & (if At_Shed then " shed " & Shed_Of (Bench_Site)'Image else "")
                      & (if Stroke.Kind = Castle.Construction.No_Work then ""
                         else " " & Name_Of (K) & " " & Stroke.Kind'Image & " " & Img (Stroke.Progress, 3))
                      & (if Bench_Site > 0 and then Room_Of (Bench_Site) /= EQ.Open_Shop
                         then " room " & Room_Of (Bench_Site)'Image & " rack" & Rack_Logs (Bench_Site)'Image else "")
                      & (if (At_Shed or else Bench_Order in EQ.Enclosure | EQ.Stock_Rack | EQ.Store_Work) and then K > 0
                         then " feet " & Img (Shown_At (K).X, 2)
                         & " " & Img (Shown_At (K).Y, 2) & " " & Img (Shown_At (K).Z, 2) else ""));
            if At_Shed and then Stroke.Kind /= Castle.Construction.No_Work then
               declare
                  Inward : constant Vec3 := Bench_Across (Bench_Site);
                  Along : constant Vec3 := Cross (Inward, (0.0, 0.0, 1.0));
               begin
                  for I in 1 .. Members loop
                     if not Dead (I) then
                        declare
                           D : constant Vec3 := Where (I) - B;
                        begin
                           if abs D.Z < 0.75 and then abs Dot (D, Along) < 0.70 and then abs Dot (D, Inward) < 0.225 then
                              Put_Line ("shed occupied:" & Second'Image & " s " & Name_Of (I) & " " & Status (I));
                           end if;
                        end;
                     end if;
                  end loop;
               end;
            end if;
         end;
      end if;
      for J in 1 .. Members loop
         declare
            W : constant EQ.Hand_Work := Kitchen_And_Kit (J);
            P : constant Vec3 := Shown_At (J);
            Load : constant Rail_View := At_Rail (J);
         begin
            if Load.Kind in Cart_Provision then
               Put_Line ("parcel:" & Second'Image & " s " & Name_Of (J) & " " & Load.Kind'Image & Load.Count'Image
                         & " " & Img (Load.Progress, 4) & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                         & " cart" & Load.Cart'Image & " aboard" & Cart_Of (Load.Cart).Stores (Load.Kind)'Image
                         & " carried" & Carried (J)'Image);
            end if;
            for T in EQ.Tool loop
               if Claimed_Kit (J) (T) then
                  if Left (T) = 0 then
                     raise Program_Error with "more claims than tools on the rack for " & T'Image;
                  end if;
                  Left (T) := Left (T) - 1;
               end if;
            end loop;
            if W.Kind /= EQ.Free then
               Put_Line ("hands:" & Second'Image & " s " & Name_Of (J) & " " & W.Kind'Image
                         & " " & Img (W.Progress, 4) & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                         & " to " & Img (W.Target.X, 2) & " " & Img (W.Target.Y, 2) & " " & Img (W.Target.Z, 2)
                         & " " & (if W.Kind = EQ.Fit_Shelf then "TOOL_SHELF"
                                    elsif W.Kind in EQ.Stone_Handling then "STONE" & W.Amount'Image
                                    elsif W.Kind in EQ.Crock_Work then "STEW" & W.Amount'Image
                                    elsif W.Kind in EQ.Strike_Stone | EQ.Dip_Bucket | EQ.Reap_Straw then W.Which'Image & W.Amount'Image
                                    elsif W.Amount = 0 then W.Which'Image else W.Food'Image & W.Amount'Image));
            elsif Shovelling (J) then
               declare
                  Spot : constant Vec3 := Work_Spot (J);
               begin
                  Put_Line ("hands:" & Second'Image & " s " & Name_Of (J) & " DIG " & Img (Dig_Phase (J), 4)
                            & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                            & " to " & Img (Spot.X, 2) & " " & Img (Spot.Y, 2) & " " & Img (Spot.Z, 2)
                            & " SHOVEL");
               end;
            end if;
         end;
      end loop;
   end Show_Hands;
   package CW renames Castle.Construction;
   type Stroke_Counts is array (CW.Operation) of Natural;
   Strikes, At_Timber : Stroke_Counts := [others => 0];
   Last_Placed : Natural := 0;
   Last_Stock, Last_Got : Castle.Colony.Per_Kind := [others => 0];
   Strokes : array (1 .. Castle.Colony.Max_Members) of CW.Stroke := [others => CW.At_Rest];
   Last_Frame : Natural := 0;
   Unmatched, Early, On_Frame, On_Bay : Natural := 0;

   --  Look at the board the player sees after payment, independently
   --  of the approach calculation. The posts at either end do not count.
   function On_Return (Target : Vec3) return Boolean is
      use Castle.Colony;
      Pieces : constant Yard_Pieces_View := Yard_Pieces (Wright_Site);
   begin
      for J in 1 .. Pieces.N_Rails loop
         declare
            R : Yard_Rail renames Pieces.Rails (J);
            Unit : constant Vec3 := Normalize (R.B - R.A);
            Along : constant Float := Dot (Target - R.A, Unit);
            Offset : constant Vec3 := Target - (R.A + Unit * Along);
         begin
            if Along > 0.05 and then Dot (R.B - Target, Unit) > 0.05
              and then Dot (Offset, Offset) < 0.002 ** 2
            then
               return True;
            end if;
         end;
      end loop;
      return False;
   end On_Return;
   Most_Wood, Most_Straw, Overdrawn : Natural := 0;
   First_Stroke_Tick : Natural := 0;
   procedure Check_Stroke is
      use Castle.Colony;
      use type CW.Operation;
   begin
      if House_Count < Wright_Site then
         return;
      end if;
      declare
         H : constant Site_View := Site_Progress (Wright_Site);
         Stock : Per_Kind renames H.Lying;
         N : constant Integer := H.Placed - Last_Placed;
         --  A delivery may land on the very tick another hand fits a
         --  timber. Count the blocks used, even if the stack grew.
         Got : constant Per_Kind :=
           (if Stock /= Last_Stock or else N /= 0 or else Ticks = First_Stroke_Tick then House_At (Wright_Site).Got
            else Last_Got);
         Wood_Used : constant Integer := Last_Stock (Wood) + (Got (Wood) - Last_Got (Wood)) * Planks_Per_Log - Stock (Wood);
         Straw_Used : constant Integer :=
           Last_Stock (Straw) + (Got (Straw) - Last_Got (Straw)) * Thatch_Per_Sheaf - Stock (Straw);
         Pending : Boolean := False;
         Impacts, First_Joint : Natural := 0;

         --  A helper may drive the next peg while the first builder
         --  is still swinging. Match each impact to its own approach,
         --  then check the shared change in the site once per tick.
         procedure Observe (K : Positive) is
            Last_Work : CW.Stroke renames Strokes (K);
            Now : constant CW.Stroke := Building_Work (K);

            --  Two loose joints can share a preview until the first
            --  builder advances the wall. With one paid block apiece,
            --  Lay_Bout leaves each actual centre in that hand's Spot.
            function Next_Joint return Boolean is
              (First_Joint > 0 and then Impacts = 2 and then N = 2
               and then Wood_Used = N and then Straw_Used = 0
               and then Now.Kind = CW.Fit_Joint and then Now.Braced = 0
               and then Site_Of (K) = Wright_Site
               and then Last_Work.Target = Work_Spot (First_Joint)
               and then Now.Target = Work_Spot (K));
         begin
            if Now.Kind = CW.Raise_Gable and then Now.Progress < 1.0 then
               if H.Frame.Blocks not in Lay_Blocks + 1 .. Planks_Per_Log or else H.Frame.Blocks + H.Spare_Wood /= Stock (Wood)
                 or else not Owned_Kit (K) (Castle.Equipment.Builders_Roll)
               then
                  raise Program_Error with "unfunded gable lift";
               end if;
               if CW.Hauling (Now) and then not CW.Hauling (Last_Work) then
                  Put_Line ("on rope: " & Name_Of (K) & " placed" & H.Placed'Image
                            & " blocks" & H.Frame.Blocks'Image & " spare" & H.Spare_Wood'Image
                            & " at" & Natural'Image ((Ticks - First_Stroke_Tick + Tick_Hz - 1) / Tick_Hz) & " s");
               end if;
            end if;
            if Now.Progress < 1.0 and then
              ((Now.Kind in CW.Set_Post | CW.Fit_Joint and then H.Spare_Wood >= Stock (Wood))
               or else (Now.Kind = CW.Lay_Thatch and then H.Spare_Straw >= Stock (Straw)))
            then
               Overdrawn := Overdrawn + 1;
            end if;
            if Last_Work.Kind /= CW.No_Work and then Last_Work.Progress < 1.0 then
               Pending := True;
               if Now.Progress = 1.0 then
                  Impacts := Impacts + 1;
                  Strikes (Now.Kind) := Strikes (Now.Kind) + 1;
                  if Impacts = 1 and then Now.Kind = CW.Fit_Joint and then Now.Braced = 0
                    and then Site_Of (K) = Wright_Site and then Now.Target = Work_Spot (K)
                  then
                     First_Joint := K;
                  end if;
                  if Now.Kind = CW.Raise_Gable then
                     Put_Line ("seated: " & Name_Of (K) & " placed" & H.Placed'Image & " paid" & N'Image);
                  end if;
                  if Now.Braced > 0 then
                     On_Frame := On_Frame + 1;
                     At_Timber (Now.Kind) := At_Timber (Now.Kind) + 1;
                     if Frame_Steps and then House_At (Wright_Site).Lumber_Camp then
                        if Now.Kind = CW.Fit_Joint and then On_Return (Now.Target) then
                           On_Bay := On_Bay + 1;
                        end if;
                        declare
                           Feet : constant Vec3 := Where (K);
                           Mid : constant Vec3 := (Feet + Now.Target) * 0.5;
                           D : constant Vec3 := Now.Target - Feet;
                        begin
                           if D.X ** 2 + D.Y ** 2 not in 0.625 ** 2 - 0.0001 .. 0.90 ** 2 + 0.0001
                             or else D.Z not in 0.625 .. 1.125
                             or else House_Place (Wright_Site, Feet.X, Feet.Y) = In_Its_Wall
                             or else House_Place (Wright_Site, Mid.X, Mid.Y) = In_Its_Wall
                           then
                              raise Program_Error with "unreachable timber" & H.Placed'Image & " for " & Name_Of (K);
                           end if;
                        end;
                     end if;
                  end if;
                  if (Now.Kind = CW.Raise_Gable and then (Last_Frame = 0 or else Wood_Used /= N))
                    or else Now.Kind /= Last_Work.Kind
                    or else (Now.Target /= Last_Work.Target and then not Next_Joint)
                    or else Now.Braced /= Last_Work.Braced
                    or else (Now.Kind in CW.Set_Post | CW.Fit_Joint and then Wood_Used <= 0)
                    or else (Now.Kind = CW.Lay_Thatch and then Straw_Used <= 0)
                    or else (Now.Kind = CW.Dress_Thatch and then not H.Built and then (Wood_Used /= 0 or else Straw_Used /= 0))
                  then
                     Unmatched := Unmatched + 1;
                  elsif Now.Target /= Last_Work.Target then
                     Put_Line ("joint pair:" & Ticks'Image & " " & Name_Of (First_Joint) & " and " & Name_Of (K)
                               & " placed" & N'Image & " paid" & Wood_Used'Image);
                  end if;
               end if;
            end if;
            Last_Work := (if Now.Kind in CW.Ladder_Work or else Site_Of (K) /= Wright_Site then CW.At_Rest else Now);
         end Observe;
      begin
         Most_Wood := Natural'Max (Most_Wood, H.Spare_Wood);
         Most_Straw := Natural'Max (Most_Straw, H.Spare_Straw);
         if H.Spare_Wood > Stock (Wood) or else H.Spare_Straw > Stock (Straw)
           or else (H.Built and then H.Spare_Wood + H.Spare_Straw > 0)
         then
            Overdrawn := Overdrawn + 1;
         end if;
         for K in 1 .. Members loop
            --  Include the final impact even when it releases the site.
            if Site_Of (K) = Wright_Site or else Strokes (K).Kind /= CW.No_Work then
               Observe (K);
            end if;
         end loop;
         if Impacts > 0 then
            if (if Last_Frame > 0 then Impacts /= 1 or else N /= Last_Frame
                else N not in Impacts .. Impacts * Lay_Blocks)
            then
               Unmatched := Unmatched + 1;
            end if;
         elsif Pending and then (N > 0 or else Wood_Used > 0 or else Straw_Used > 0) then
            Early := Early + 1;
         end if;
         Last_Frame := H.Frame.Blocks;
         Last_Placed := H.Placed;
         Last_Stock := Stock;
         Last_Got := Got;
      end;
   end Check_Stroke;

   Choice_Stats : Boolean := False;
   Choice_Serial : array (1 .. Castle.Colony.Max_Members) of Natural := [others => 0];

   procedure Show_Choices (Second : Natural) is
      use Castle.Colony;
      function Details (B : Work_Bid) return String is
        (Img (Work_Score (B), 3) & " urgency " & Img (B.Urgency, 2) & " fit " & Img (B.Fit, 3)
         & " walk " & Img (B.Seconds, 2) & " habit " & Img (B.Habit, 2));
   begin
      for J in 1 .. Members loop
         declare
            V : constant Camp_Choice := Last_Choice (J);
         begin
            if V.Serial /= Choice_Serial (J) then
               Put_Line ("choice:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                         & (if V.Routed then " build" elsif V.Chose_House then " blocked" else " haul")
                         & " house" & V.House'Image & " " & Details (V.Build)
                         & " pile" & V.Pile'Image & " " & Details (V.Haul));
               Choice_Serial (J) := V.Serial;
            end if;
         end;
      end loop;
   end Show_Choices;

   Duty_Stats : Boolean := False;
   type Gear_View is record
      Want, Own, Claim : Castle.Equipment.Kit := Castle.Equipment.Empty;
      Ladder_Load : Boolean := False;
      Act : Castle.Colony.Act := Castle.Colony.Standing;
   end record;
   Last_Gear : array (1 .. Castle.Colony.Max_Members) of Gear_View;
   Last_Sown : array (1 .. Castle.Colony.Max_Zones, Castle.Arable.Number) of Natural := [others => [others => 0]];

   Last_Puller : array (1 .. Castle.Colony.Max_Carts) of Natural := [others => 0];

   procedure Show_Duties (Second : Natural) is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      use type EQ.Kit;
      use type EQ.Action;
      use type CW.Operation;
      use type EQ.Tool;
      function Contents (K : EQ.Kit) return String is
         S : Unbounded_String;
      begin
         for T in EQ.Tool loop
            if K (T) then
               if Length (S) > 0 then
                  Append (S, "+");
               end if;
               Append (S, T'Image);
            end if;
         end loop;
         return (if Length (S) = 0 then "EMPTY" else To_String (S));
      end Contents;
   begin
      for J in 1 .. Members loop
         declare
            Now : constant Gear_View :=
              (Requested_Kit (J), Owned_Kit (J) and not Shelved_Kit (J), Claimed_Kit (J),
               Carrying (J) = Ladder and then Carried (J) > 0, Doing (J));
            Swing : constant CW.Stroke := Building_Work (J);
            Joinery : constant Boolean := Swing.Kind /= CW.No_Work;

            --  Historic replays issue a whole trade's equipment. Require
            --  the working tool there too, but allow the rest of that kit.
            function Wrong_Tool (T : EQ.Tool) return Boolean is
              (not Now.Own (T) or else
                 (if Tools_By_Duty then (for some K in EQ.Tool => K /= T and then Now.Own (K))
                  else Now.Own /= Kit_For (Job_Of (J))));
         begin
            if Carrying_Scaffold (J) then
               declare
                  P : constant Vec3 := Where (J);
                  D : constant Vec3 := Scaffold_Bearing (J);
               begin
                  Put_Line ("folded bay:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                            & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                            & " facing " & Img (D.X, 2) & " " & Img (D.Y, 2)
                            & " held " & Img (Scaffold_Held (J), 2) & " stride " & Img (Scaffold_Stride (J), 2)
                            & " " & Status (J));
               end;
            elsif Scaffold_Of (J).Rungs > 0 then
               declare
                  Bay : constant CW.Scaffold := Scaffold_Of (J);
               begin
                  Put_Line ("scaffold:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                            & " at " & Img (Bay.Base.X, 2) & " " & Img (Bay.Base.Y, 2) & " " & Img (Bay.Base.Z, 2)
                            & " facing " & Img (Bay.Forward.X, 2) & " " & Img (Bay.Forward.Y, 2)
                            & " rungs" & Bay.Rungs'Image & " up " & Img (Scaffold_Phase (J), 2)
                            & " open " & Img (Scaffold_Opening (J), 2) & " " & Status (J)
                            & (if Scaffold_Wing (J) = 0 then "" else " wing" & Scaffold_Wing (J)'Image
                               & " offset " & Img (Scaffold_Offset (J), 3))
                            & " " & Swing.Kind'Image & " " & Img (Swing.Progress, 2));
               end;
            end if;
            if Swing.Kind in CW.Floor_Work and then Site_Of (J) in 1 .. House_Count then
               declare
                  P : constant Vec3 := Where (J);
                  T : constant Vec3 := Swing.Target;
               begin
                  Put_Line ("board:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                            & " site" & Site_Of (J)'Image & " " & Swing.Kind'Image & " " & Img (Swing.Progress, 4)
                            & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                            & " to " & Img (T.X, 3) & " " & Img (T.Y, 3) & " " & Img (T.Z, 3)
                            & " axis" & Swing.Braced'Image);
               end;
            elsif Swing.Kind in CW.Dismantling and then Site_Of (J) in 1 .. House_Count
              and then House_At (Site_Of (J)).Marked
            then
               declare
                  P : constant Vec3 := Where (J);
                  T : constant Vec3 := Swing.Target;
               begin
                  Put_Line ("strip:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                            & " site" & Site_Of (J)'Image & " " & Swing.Kind'Image & " " & Img (Swing.Progress, 4)
                            & (if Helping (J) then " helper" else " lead")
                            & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                            & " to " & Img (T.X, 3) & " " & Img (T.Y, 3) & " " & Img (T.Z, 3)
                            & " rung" & Ladder_Site (J)'Image);
               end;
            elsif Swing.Kind in CW.Dismantling then
               declare
                  P : constant Vec3 := Where (J);
                  T : constant Vec3 := Swing.Target;
               begin
                  Put_Line ("withdraw:" & Second'Image & " s" & J'Image & " " & Name_Of (J) & " " & Swing.Kind'Image
                            & " " & Img (Swing.Progress, 4) & " at " & Img (P.X, 3) & " " & Img (P.Y, 3)
                            & " " & Img (P.Z, 3) & " to " & Img (T.X, 3) & " " & Img (T.Y, 3) & " " & Img (T.Z, 3)
                            & " brace" & Swing.Braced'Image & " step " & On_Work_Step (J)'Image);
                  --  The same joint may be reached by hand or taken
                  --  with a line from firmer footing farther away.
                  if Swing.Kind in CW.Draw_Pin | CW.Haul_Timber then
                     declare
                        Fence : constant Yard_Pieces_View := Pen_Rails;
                     begin
                        for R of Fence.Rails (1 .. Fence.N_Rails) loop
                           declare
                              D : constant Vec3 := R.B - R.A;
                              Along : constant Float := Dot (T - R.A, D) / Float'Max (0.001, Dot (D, D));
                              Gap : constant Vec3 := R.A + D * Along - T;
                           begin
                              if Along in 0.05 .. 0.95 and then Dot (Gap, Gap) <= 0.125 ** 2 then
                                 Put_Line ("rail contact:" & Second'Image & " s" & J'Image
                                           & " from " & Img (R.A.X, 3) & " " & Img (R.A.Y, 3) & " " & Img (R.A.Z, 3)
                                           & " to " & Img (R.B.X, 3) & " " & Img (R.B.Y, 3) & " " & Img (R.B.Z, 3));
                              end if;
                           end;
                        end loop;
                     end;
                  end if;
               end;
            elsif Swing.Kind in CW.Lay_Thatch | CW.Dress_Thatch and then On_Work_Step (J) and then Fork_Clear (J, Swing) then
               declare
                  P : constant Vec3 := Where (J);
                  T : constant Vec3 := Swing.Target;
               begin
                  Put_Line ("clear lift:" & Second'Image & " s" & J'Image & " " & Swing.Kind'Image
                            & " " & Img (Swing.Progress, 3) & " from " & Img (P.X, 3) & " " & Img (P.Y, 3)
                            & " " & Img (P.Z, 3) & " to " & Img (T.X, 3) & " " & Img (T.Y, 3) & " " & Img (T.Z, 3));
               end;
            end if;
            if Second = 0 or else Now /= Last_Gear (J) then
               Put_Line ("duty:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                         & " want " & Contents (Now.Want) & " holding " & Contents (Now.Own)
                         & " claim " & Contents (Now.Claim) & " " & Now.Act'Image & " " & Status (J));
               --  The whole set-down can fall between two one-second
               --  samples. Follow the load to the rack or to the eave.
               if Now.Ladder_Load /= Last_Gear (J).Ladder_Load then
                  Put_Line ("ladder load:" & Second'Image & " s " & Name_Of (J)
                            & " carried " & Now.Ladder_Load'Image & " stored" & Stored (Ladder)'Image);
               end if;
               Last_Gear (J) := Now;
            end if;
            if (Now.Act = Chopping and then Wrong_Tool (EQ.Axe))
              or else (Now.Act in Aiming | Sneaking and then Wrong_Tool (EQ.Bow))
              or else (Now.Act = Stirring and then Wrong_Tool (EQ.Ladle))
              or else (Site_Tools and then Shovelling (J) and then Wrong_Tool (EQ.Shovel))
              or else (Kitchen_And_Kit (J).Kind = EQ.Reap_Straw and then Wrong_Tool (EQ.Sickle))
              or else (Ladder_Logs and then Making_Ladder (J) and then not Joinery)
              or else (Joinery and then Wrong_Tool (EQ.Builders_Roll))
            then
               raise Program_Error with "wrong tool at work for " & Name_Of (J) & " " & Status (J);
            end if;
         end;
      end loop;
      --  Approaching the shafts and pulling both look like walking
      --  in the duty log. Follow the cart itself through the handoff.
      for K in 1 .. Cart_Count loop
         declare
            C : constant Cart_View := Cart_Of (K);
            Puller : constant Natural := (if C.Horse = 0 and then not C.Swung then C.By else 0);
         begin
            if Puller > 0 then
               for J in 1 .. Horse_Count loop
                  declare
                     H : constant Horse_View := Horse (J);
                     function Gap (P : Vec3) return String is
                       (Img (Ada.Numerics.Elementary_Functions.Sqrt
                             ((P.X - H.At_P.X) ** 2 + (P.Y - H.At_P.Y) ** 2), 2));
                  begin
                     if H.Here and then H.Cart = 0 and then H.Led_By = 0 then
                        Put_Line ("horse gap:" & Second'Image & " s horse" & J'Image & " cart" & K'Image
                                  & " wheels " & Gap (C.At_P) & " worker " & Gap (Where (Puller)));
                     end if;
                  end;
               end loop;
            end if;
            if Puller /= Last_Puller (K) then
               Put_Line ("handcart:" & Second'Image & " s cart" & K'Image & " by" & Puller'Image
                         & " at " & Img (C.At_P.X, 2) & " " & Img (C.At_P.Y, 2) & " salt" & C.Salt'Image
                         & " bread" & C.Stores (Ration_Bread)'Image & " grain" & C.Stores (Seed_Grain)'Image
                         & " seeds" & C.Stores (Vegetable_Seed)'Image);
               Last_Puller (K) := Puller;
            end if;
         end;
      end loop;
      --  Time a save by the completed section. A walking hand may
      --  take several seconds to reach the next cast on a hillside.
      if Pile_Map and then Field_Work_On then
         for Z in 1 .. Zone_Count loop
            for N in Castle.Arable.Number loop
               declare
                  S : constant Castle.Arable.Strip := Field_At (Z, N);
               begin
                  if Last_Sown (Z, N) /= S.Bed.Sown then
                     Last_Sown (Z, N) := S.Bed.Sown;
                     if S.Bed.Sown > 0 then
                        Put_Line ("sowing:" & Second'Image & " s farm" & Z'Image & " strip" & N'Image
                                  & " sown" & S.Bed.Sown'Image & " of" & S.Bays'Image & " " & S.Bed.Crop'Image);
                     end if;
                  end if;
               end;
            end loop;
         end loop;
      end if;
   end Show_Duties;

   procedure Show_Cuts (Second : Natural) is
      use Castle.Colony;
      use type Castle.Construction.Cut_Kind;
   begin
      for I in 1 .. Members loop
         declare
            Hit : constant Castle.Construction.Axe_Stroke := Felling_Work (I);
            P : constant Vec3 := Shown_At (I);
         begin
            if Hit.Kind /= Castle.Construction.No_Cut then
               Put_Line ("axe:" & Second'Image & " s" & I'Image & " " & Name_Of (I)
                         & " " & Hit.Kind'Image & " " & Img (Hit.Progress, 4)
                         & " feet " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                         & " mark " & Img (Hit.Mark.X, 3) & " " & Img (Hit.Mark.Y, 3) & " " & Img (Hit.Mark.Z, 3)
                         & " uses" & Tool_Uses (I) (Castle.Equipment.Axe)'Image
                         & " trees" & Trees_Felled'Image & " lying" & Logs_Lying'Image);
            end if;
         end;
      end loop;
   end Show_Cuts;

   --  A rack exchange or a cook's lift can fall between whole seconds.
   --  Keep the regular hands trace for replay points, and mark the first
   --  tick of each exchange and each stage of a kitchen trip separately.
   Last_Action : array (1 .. Castle.Colony.Max_Members) of Castle.Equipment.Action :=
     [others => Castle.Equipment.Free];
   Last_Owned : array (1 .. Castle.Colony.Max_Members) of Castle.Equipment.Kit :=
     [others => Castle.Equipment.Empty];
   --  Follow the same address one tick beyond the set-down so the
   --  test can compare the change in the house with what left the hands.
   type Held_Over is record
      House : Natural := 0;
      Kind : Castle.Colony.Item_Kind := Castle.Colony.Nothing;
   end record;
   Last_Drop : array (1 .. Castle.Colony.Max_Members) of Held_Over;

   procedure Check_Footing (I, H : Positive) is
      use Castle.Colony;
      P : constant Vec3 := Where (I);
   begin
      for Kind in Castle.Piles.Goods loop
         declare
            St : constant Site_Stack := Site_Stack_At (H, Kind);
         begin
            if St.Blocks > 0 and then St.Ready and then On_Stack (P - St.Bed.Centre, St.Bed) then
               Put_Line ("on stock:" & Ticks'Image & " site" & H'Image & " " & Kind'Image
                         & " " & Name_Of (I) & " carrying " & Carrying (I)'Image);
            end if;
         end;
      end loop;
   end Check_Footing;

   --  Project the handler's feet into the parked cart's frame on
   --  every tick. A one-second sample can miss an entire wheel crossing.
   procedure Show_Cargo is
      use Castle.Colony;
      use Ada.Numerics.Elementary_Functions;
   begin
      for K in 1 .. Cart_Count loop
         declare
            R : constant Cart_Report := Report_On_Cart (K);
         begin
            if R.Handler > 0 and then R.Action in Load_Cart | Unload_Cart then
               declare
                  C : constant Cart_View := Cart_Of (K);
                  P : constant Vec3 := Where (R.Handler);
                  D : constant Vec3 := P - C.At_P;
                  Axis : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
                  Units, Slots : Natural := 0;
                  Moving : constant Rail_View := At_Rail (R.Handler);
                  Pile : constant Pile_Transfer := At_Loading_Pile (R.Handler);
                  Hands : constant Castle.Equipment.Hand_Work := Kitchen_And_Kit (R.Handler);
               begin
                  for Kind in Item_Kind loop
                     if R.Goods (Kind) > 0 then
                        declare
                           Limit : constant Positive := Natural'Max (1, Carry_Limit (Kind));
                        begin
                           Units := Units + R.Goods (Kind);
                           Slots := Slots + (R.Goods (Kind) + Limit - 1) / Limit;
                        end;
                     end if;
                  end loop;
                  if R.Site in 1 .. House_Count then
                     Check_Footing (R.Handler, R.Site);
                  end if;
                  Put_Line ("cargo:" & Ticks'Image & " cart" & K'Image & " " & R.Action'Image & " " & Name_Of (R.Handler)
                            & " local " & Img (Dot (D, Axis), 3) & " " & Img (Dot (D, (-Axis.Y, Axis.X, 0.0)), 3)
                            & " loads" & C.Loads'Image & " held " & Carrying (R.Handler)'Image & Carried (R.Handler)'Image
                            & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                            & " turn " & Img (C.Turn, 4) & " units" & Units'Image & " slots" & Slots'Image
                            & " rail " & Moving.Kind'Image & Moving.Count'Image & " " & Img (Moving.Progress, 4)
                            & " hands " & Hands.Kind'Image & Hands.Amount'Image
                            & " stack" & Pile.Place'Image & Pile.Slot'Image & " " & Img (Pile.Progress, 4)
                            & (if Pile.Kind = Nothing then "" else " " & Pile.Kind'Image & Pile.Amount'Image & " of" & Pile.Total'Image)
                            & (if Pile.Site = 0 then "" else " site" & Pile.Site'Image));
               end;
            end if;
         end;
      end loop;
      for I in 1 .. Members loop
         declare
            D : constant Hand_Delivery := Door_Load (I);
            Last : Held_Over renames Last_Drop (I);
         begin
            if Last.House > 0 and then not D.Lowering then
               if Last.House <= House_Count then
                  Put_Line ("after drop:" & Ticks'Image & " " & Name_Of (I) & " site" & Last.House'Image
                            & " " & Last.Kind'Image & " got" & House_At (Last.House).Got (Last.Kind)'Image
                            & " held " & Carrying (I)'Image & Carried (I)'Image);
               end if;
               Last := (others => <>);
            end if;
            if D.Direct then
               Check_Footing (I, D.Site);
            end if;
            if D.Site > 0 and then D.Lowering then
               declare
                  P : constant Vec3 := Where (I);
                  K : constant Item_Kind := Carrying (I);
                  S : constant Pile_Transfer := At_Loading_Pile (I);
                  Job : constant Castle.Equipment.Hand_Work := Kitchen_And_Kit (I);
               begin
                  Last := (D.Site, K);
                  Put_Line ("on foot:" & Ticks'Image & " " & Name_Of (I) & " site" & D.Site'Image
                            & " direct " & D.Direct'Image & " " & K'Image & Carried (I)'Image
                            & " wanted" & D.Wanted'Image & " got" & House_At (D.Site).Got (K)'Image
                            & " hands " & Job.Kind'Image & " stack" & S.Site'Image & S.Slot'Image
                            & " " & Img (S.Progress, 4) & " at " & Img (P.X, 3) & " " & Img (P.Y, 3)
                            & " " & Img (P.Z, 3));
               end;
            end if;
         end;
      end loop;
   end Show_Cargo;

   Mat_Ticks, Post_Ticks, Cloth_Ticks, Guy_Ticks : Natural := 0;
   Comparisons : Natural := 0;
   Nearest_Post : Float := Float'Last;
   Last_Horse : array (1 .. Castle.Colony.Max_Horses) of Castle.Colony.Horse_View;
   Tied_Count, In_Canvas : Natural := 0;
   Horse_Step : Float := 0.0;
   Last_Parcel : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Rail_View;
   Last_Aboard : array (1 .. Castle.Colony.Max_Members) of Natural := [others => 0];

   Caravan_Stats, Packed : Boolean := False;
   Last_Pack : array (Castle.Caravan.Camp_Load, Castle.Colony.Pitch_Number) of Castle.Colony.Camp_Pack_Phase :=
     [others => [others => Castle.Colony.On_Rack]];
   All_Unloaded : Boolean := False;
   procedure Observe_Packs is
      use Castle.Colony, Castle.Caravan;
      Done : Boolean := True;
   begin
      if All_Unloaded or else not Pitch_By_Hand or else not Camp_State.Built then
         return;
      end if;
      for Kind in Camp_Load loop
         for K in Pitch_Number loop
            declare
               P : constant Camp_Pack_View := Camp_Pack (Kind, K);
            begin
               Done := Done and then P.Phase = In_Camp;
               if P.Phase /= Last_Pack (Kind, K) then
                  Last_Pack (Kind, K) := P.Phase;
                  Put_Line ("pack: tick" & Ticks'Image & " " & Kind'Image & " row" & K'Image & " " & P.Phase'Image
                            & " hand" & P.Hand'Image & " count" & P.Items'Image & " left" & Baggage_Left (Kind)'Image
                            & " at " & Img (P.Place.X, 2) & " " & Img (P.Place.Y, 2) & " " & Img (P.Place.Z, 2));
               end if;
            end;
         end loop;
      end loop;
      if Done then
         Put_Line ("packs: tick" & Ticks'Image & " all delivered");
         All_Unloaded := True;
      end if;
   end Observe_Packs;

   Hunting_Stats : Boolean := False;
   Last_Hunt : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Hunt_View;
   Last_Shots : Natural := 0;
   Last_Out : array (1 .. Castle.Colony.Max_Zones) of Castle.Text.Line;

   --  A lodge's sheet as the player reads it, whenever its hunter changes.
   --  Joining housing strips can move a lodge or leave fewer zones.
   procedure Show_Lodges is
      use Castle.Colony;
   begin
      for Z in Last_Out'Range loop
         if Last_Out (Z).N > 0 or else (Z <= Zone_Count and then Zone_At (Z).Purpose = Hunting_Lodge) then
            declare
               S : constant Castle.Views.Sheet := (if Z <= Zone_Count then Castle.Views.Zone (Z) else (others => <>));
               Row : constant String := Castle.Views.Value_Of (S, "Hunter");
            begin
               if Row /= Str (Last_Out (Z)) then
                  Put_Line ("lodge: tick" & Ticks'Image & " zone" & Z'Image & " " & (if Row = "" then "nobody" else Row));
                  Show ("lodge" & Z'Image, S);
                  Last_Out (Z) := To_Line (Row);
               end if;
            end;
         end if;
      end loop;
   end Show_Lodges;

   procedure Observe_Hunt is
      use Castle.Colony;
      Changed : Boolean := False;
   begin
      for I in 1 .. Members loop
         declare
            V : constant Hunt_View := Hunt_Of (I);
            P : constant Vec3 := Where (I);
         begin
            if V /= Last_Hunt (I) then
               Put_Line ("hunt: tick" & Ticks'Image & " hand" & I'Image & " " & V.Phase'Image
                         & " lodge" & V.Lodge'Image & " clearing" & V.Clearing'Image
                         & " target" & V.Target'Image & " prize" & V.Prize'Image
                         & " receiver" & V.Receiver'Image
                         & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3) & " " & Name_Of (I));
               Last_Hunt (I) := V;
               Changed := True;
            end if;
         end;
      end loop;
      if Changed then
         Show_Lodges;
      end if;
      if Last_Shots /= Shots then
         Last_Shots := Shots;
         Put_Line ("bow: tick" & Ticks'Image & " shots" & Shots'Image & " kills" & Kills'Image);
      end if;
   end Observe_Hunt;

   Fishing_Stats : Boolean := False;
   Lake_Walk : Boolean := False;
   procedure Check_Lake_Walk is separate;
   Last_Poles : Castle.Angling.Rods;
   Last_Hooks, Last_Porter : array (1 .. Castle.Colony.Max_Houses) of Natural := [others => 0];
   Last_Stored, Last_Cooked : Natural := 0;
   --  Report changes at each float, before the first worker reacts.
   --  A replay can thus distinguish a late delivery from a new bite.
   Lake_Ice : array (1 .. Castle.Colony.Max_Zones) of Boolean := [others => False];
   Bank_Ice : array (Castle.Colony.Fishing.Ground_Id, Castle.Angling.Slot) of Boolean :=
     [others => [others => False]];
   Last_Ice : Float := -1.0;
   procedure Observe_Ice is
      use Castle.Colony;
      procedure Inspect (Label : String; P : Vec3; Was : in out Boolean) is
         Frozen : constant Boolean := Fishing.Frozen (P);
      begin
         if Frozen /= Was then
            Was := Frozen;
            Put_Line ("float: tick" & Ticks'Image & " " & Label
                      & (if Frozen then " frozen" else " open")
                      & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " ice " & Img (Climate.Ice, 4));
         end if;
      end Inspect;
   begin
      if Last_Ice = Climate.Ice then
         return;
      end if;
      Last_Ice := Climate.Ice;
      for Z in 1 .. Zone_Count loop
         if Zone_At (Z).Kind = Fisher_Zone then
            Inspect ("lake" & Z'Image, Fisheries.Site_At (Z).Stand.Target, Lake_Ice (Z));
         end if;
      end loop;
      for Id in Fishing.Ground_Id loop
         for J in 1 .. Fishing.Marked (Id).Count loop
            Inspect ("bank" & Id'Image & " place" & J'Image,
                     Fishing.Marked (Id).Rods (J).Target, Bank_Ice (Id, J));
         end loop;
      end loop;
   end Observe_Ice;

   procedure Observe_Fishing is
      use Castle.Colony;
      use type Castle.Angling.Loan;
      Changed : Boolean := False;
   begin
      for K in Castle.Angling.Slot loop
         declare
            V : constant Fishing.Rod_View := Fishing.Rod (K);
            R : Castle.Angling.Loan renames V.State;
            I : constant Natural := R.Hand;
            P : constant Vec3 := (if I > 0 then Where (I) else R.Loose);
         begin
            if R /= Last_Poles (K) then
               Put_Line ("rod: tick" & Ticks'Image & " slot" & K'Image & " " & R.Doing'Image
                         & " hand" & I'Image & " bank" & R.Bank'Image & " place" & R.Place'Image
                         & (if R.Lake /= 0 then " lake" & R.Lake'Image
                            & " hooks" & Fisheries.On_Hooks (Fisheries.Hut_At (R.Lake))'Image else "")
                         & " fish" & Natural'Image (if I > 0 and then Carrying (I) = Fish then Carried (I) else 0)
                         & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3)
                         & (if I > 0 then " " & Name_Of (I) & " " & Status (I) else ""));
               Last_Poles (K) := R;
               Changed := True;
            end if;
         end;
      end loop;
      for H in 1 .. House_Count loop
         declare
            N : constant Natural := Fisheries.On_Hooks (H);
            I : constant Natural := Fisheries.Collector (H);
         begin
            if N /= Last_Hooks (H) or else I /= Last_Porter (H) then
               Put_Line ("lake rail: tick" & Ticks'Image & " house" & H'Image & " hooks" & N'Image
                         & " porter" & I'Image & " previous" & Last_Porter (H)'Image
                         & " held" & Natural'Image (if Last_Porter (H) in 1 .. Members
                                                       and then Carrying (Last_Porter (H)) = Fish
                                                    then Carried (Last_Porter (H)) else 0));
               if N < Last_Hooks (H) and then Last_Porter (H) in 1 .. Members then
                  declare
                     W : constant Castle.Equipment.Hand_Work := Kitchen_And_Kit (Last_Porter (H));
                  begin
                     Put_Line ("lake lift: " & W.Kind'Image & " " & W.Food'Image & " count" & W.Amount'Image
                               & " raised " & Img (W.Progress, 3));
                  end;
               end if;
               Last_Hooks (H) := N;
               Last_Porter (H) := I;
               Changed := True;
            end if;
         end;
      end loop;
      if Changed or else Ticks mod 20 = 0 then
         if Last_Stored /= Stored (Fish) or else Last_Cooked /= Put_In_Pot (Fish) then
            Last_Stored := Stored (Fish);
            Last_Cooked := Put_In_Pot (Fish);
            Put_Line ("catch: tick" & Ticks'Image & " stored" & Last_Stored'Image & " in pot" & Last_Cooked'Image);
         end if;
      end if;
   end Observe_Fishing;

   Last_Rack : Castle.Colony.Rack_View;
   procedure Observe_Rack is
      use Castle.Colony, Castle.Caravan;
      package RD renames Castle.Rack_Delivery;
      package EQ renames Castle.Equipment;
      use type RD.Stage;
      V : constant Rack_View := Rack_Work;
      R : RD.Shipment renames V.Shipment;
      Count : Natural := 0;
      function Point (P : Vec3) return String is
        (Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3));
   begin
      if R.Phase = RD.Established or else
        (R.Phase = Last_Rack.Shipment.Phase and then V.Action = Last_Rack.Action
         and then R.Next = Last_Rack.Shipment.Next and then R.Hand = Last_Rack.Shipment.Hand)
      then
         return;
      end if;
      for Aboard of V.On_Bed loop
         if Aboard then
            Count := Count + 1;
         end if;
      end loop;
      Put_Line ("rack: tick" & Ticks'Image & " " & R.Phase'Image & " " & R.Next'Image
                & " " & V.Action'Image & " hand" & R.Hand'Image & " bed" & Count'Image
                & " busy " & Opening_Packs (2)'Image & " standing " & RD.Standing (R)'Image
                & " buckets" & Rack_Stock (EQ.Bucket)'Image & " packed" & RD.Packed (R, EQ.Bucket)'Image
                & " target " & Point (R.Target.Base) & " place " & Point (V.Place)
                & " turn " & Img (V.Turn, 2) & (if R.Hand = 0 then "" else " worker " & Point (Where (R.Hand))));
      Last_Rack := V;
   end Observe_Rack;

   procedure Observe_Caravan is
      use Castle.Colony, Castle.Caravan;
   begin
      if not Placed or else Ticks = 0 then
         return;
      end if;
      if not Packed and then Full_Caravan then
         declare
            Loads : constant Manifest := Starting_Loads;
            Sizes : constant Train := Choose (Loads);
         begin
            Put_Line ("train: minimum" & Fewest (Loads)'Image & " carts" & Cart_Count'Image
                      & " horses" & Horse_Count'Image & " members" & Members'Image);
            for F in Freight loop
               Put_Line ("freight: " & F'Image & " " & Sizes (F)'Image & " grams" & Loads (F).Grams'Image
                         & " litres" & Loads (F).Litres'Image & " cm" & Loads (F).Longest_Cm'Image
                         & " fits " & Fits (Loads (F), Sizes (F))'Image);
            end loop;
         end;
      elsif Packed and then (Ticks mod 20 /= 0 or else Ticks > 20 * 240) then
         return;
      end if;
      Packed := True;
      for K in 1 .. Horse_Count loop
         declare
            H : constant Horse_View := Horse (K);
            I : constant Natural := H.Rider;
         begin
            if H.Tied_To > 0 then
               Put_Line ("tether: tick" & Ticks'Image & " horse" & K'Image & " cart" & H.Tied_To'Image
                         & " post " & Img (H.Knot.X, 3) & " " & Img (H.Knot.Y, 3) & " " & Img (H.Knot.Z, 3)
                         & " facing " & Img (H.Turn, 4));
            end if;
            Put_Line ("mount: tick" & Ticks'Image & " horse" & K'Image & " cart" & H.Cart'Image
                      & " rider" & I'Image & " at " & Img (H.At_P.X, 3) & " " & Img (H.At_P.Y, 3)
                      & " " & Img (H.At_P.Z, 3)
                      & (if I = 0 then "" else " " & Role_Of (I)'Image & " down " & Img (Dismount (I), 3)
                         & " gap " & Img (Ada.Numerics.Elementary_Functions.Sqrt (Dot (Where (I) - H.At_P, Where (I) - H.At_P)), 3)));
         end;
      end loop;
      for K in 1 .. Cart_Count loop
         declare
            C : constant Cart_View := Cart_Of (K);
         begin
            Put_Line ("train cart: tick" & Ticks'Image & " cart" & K'Image & " present " & C.Here'Image
                      & " towed " & C.Towed'Image & " by" & C.By'Image & " at " & Img (C.At_P.X, 3)
                      & " " & Img (C.At_P.Y, 3) & " " & Img (C.At_P.Z, 3) & " long " & Long_Bed (K)'Image);
         end;
      end loop;
   end Observe_Caravan;

   Water_Stats : Boolean := False;
   Drawing_Cup : array (1 .. Castle.Colony.Max_Members) of Boolean := [others => False];
   procedure Observe_Drinks is
      use Castle.Colony;
   begin
      for I in 1 .. Members loop
         if Drink_Phase (I) >= 0.0 and then not Drawing_Cup (I) then
            Put_Line ("sip: tick" & Ticks'Image & " member" & I'Image & " " & Name_Of (I)
                      & " household" & Household_Of (I)'Image & " cups" & Drinks_Of (I)'Image
                      & " at " & Img (Where (I).X, 3) & " " & Img (Where (I).Y, 3)
                      & " cask " & Img (Work_Spot (I).X, 3) & " " & Img (Work_Spot (I).Y, 3)
                      & " phase " & Img (Drink_Phase (I), 3));
         end if;
         Drawing_Cup (I) := Drink_Phase (I) >= 0.0;
      end loop;
   end Observe_Drinks;

   Tent_Stats : Boolean := False;
   Last_Berth : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Bed_View;
   Last_Transfer : array (Castle.Colony.Pitch_Number) of Castle.Colony.Tent_Transfer :=
     [others => Castle.Colony.Keep_Pitch];
   Last_Hand : array (Castle.Colony.Pitch_Number) of Natural := [others => 0];
   Last_Fold, Last_Rolls : array (Castle.Colony.Pitch_Number) of Natural := [others => 0];
   procedure Count_Tent_Steps is
      use Castle.Colony;
      Tents : constant Tent_List := Camp_Tents;
   begin
      Tied_Count := 0;
      for K in 1 .. Horse_Count loop
         declare
            use Ada.Numerics.Elementary_Functions;
            H : constant Horse_View := Horse (K);
            Previous : Horse_View renames Last_Horse (K);
            D : constant Vec3 := H.At_P - Previous.At_P;
         begin
            if Previous.Here and then H.Here and then H.Cart = 0 and then H.Rider = 0
              and then H.Led_By = 0 and then Previous.Led_By = 0 and then Previous.Cart = 0 and then Previous.Rider = 0
            then
               Horse_Step := Float'Max (Horse_Step, Sqrt (D.X * D.X + D.Y * D.Y));
            end if;
            Previous := H;
            if H.Tied_To > 0 then
               Tied_Count := Tied_Count + 1;
               for T of Tents loop
                  if T.Pitched then
                     declare
                        Along : constant Vec3 := (Cos (H.Turn), Sin (H.Turn), 0.0);
                     begin
                        for J in -4 .. 4 loop
                           declare
                              P : constant Vec3 := H.At_P - T.Centre + Along * (0.275 * Float (J));
                           begin
                              if abs Dot (P, T.Outward) < Tent_Depth * 0.5 + 0.35
                                and then abs Dot (P, T.Across) < Float (T.Places) * Tent_Spacing * 0.5 + 0.35
                              then
                                 In_Canvas := In_Canvas + 1;
                                 exit;
                              end if;
                           end;
                        end loop;
                     end;
                  end if;
               end loop;
            end if;
         end;
      end loop;
      for K in Tents'Range loop
         declare
            T : Tent_View renames Tents (K);
            Stage : constant Natural :=
              (if T.Folded = 0.0 then 0 elsif T.Folded < 0.5 then 1 elsif T.Folded < 1.0 then 2 else 3);
            Rolls : Natural := 0;
         begin
            if T.Transfer /= Last_Transfer (K) then
               Put_Line ("transfer: tick" & Ticks'Image & " row" & K'Image & " " & T.Transfer'Image
                         & " asleep " & T.In_Use'Image & " beds" & T.Bedded'Image
                         & " at " & Img (T.Centre.X, 3) & " " & Img (T.Centre.Y, 3));
               if T.Transfer = Carry_Pitch then
                  All_Unloaded := False;
               end if;
               Last_Transfer (K) := T.Transfer;
            end if;
            for P in 1 .. T.Places loop
               if T.Rolled (P) then
                  Rolls := Rolls + 1;
               end if;
            end loop;
            if T.Hand /= Last_Hand (K) or else Stage /= Last_Fold (K) or else Rolls /= Last_Rolls (K) then
               Put_Line ("fold: tick" & Ticks'Image & " row" & K'Image & " hand" & T.Hand'Image
                         & " stage" & Stage'Image & " occupied" & T.Occupied'Image & " beds" & T.Bedded'Image
                         & " rolls" & Rolls'Image & " at " & Img (T.Centre.X, 3) & " " & Img (T.Centre.Y, 3));
               Last_Rolls (K) := Rolls;
               Last_Hand (K) := T.Hand;
               Last_Fold (K) := Stage;
            end if;
         end;
      end loop;
      for I in 1 .. Members loop
         declare
            B : constant Bed_View := Sleeping_Place (I);
         begin
            if B.By_Fire /= Last_Berth (I).By_Fire or else B.Made /= Last_Berth (I).Made
              or else (B.By_Fire and then B.Feet /= Last_Berth (I).Feet)
            then
               Put_Line ("berth: tick" & Ticks'Image & " member" & I'Image & " " & Name_Of (I)
                         & " camp " & B.By_Fire'Image & " made " & B.Made'Image & " feet "
                         & Img (B.Feet.X, 2) & " " & Img (B.Feet.Y, 2));
               Last_Berth (I) := B;
            end if;
         end;
         if Doing (I) = Walking then
            for T of Tents loop
               if T.Folded < 1.0 and then T.Bedded > 0 then
                  declare
                     D : constant Vec3 := Where (I) - T.Centre;
                     X : constant Float := abs Dot (D, T.Outward);
                     Y : constant Float := abs Dot (D, T.Across);
                     Half : constant Float := Float (T.Places) * Tent_Spacing / 2.0;
                     Dx : constant Float := X - Castle.Canvas.Post_X;
                     Dy : constant Float := Y - Castle.Canvas.Post_Y (T.Places);
                  begin
                     Comparisons := Comparisons + 1;
                     Nearest_Post := Float'Min (Nearest_Post, Dx * Dx + Dy * Dy);
                     if X < 0.95 and then Y < Half then
                        Mat_Ticks := Mat_Ticks + 1;
                     end if;
                     if T.Outside then
                        if (X < 1.07 and then abs (Y - Half) < 0.06)
                          or else (Y < Half and then abs (Dot (D, T.Outward) - 1.035) < 0.06)
                        then
                           Cloth_Ticks := Cloth_Ticks + 1;
                        end if;
                        if X in 1.07 .. 1.07 + Castle.Canvas.Guy_X
                          and then abs (Y - Half - (X - 1.07) * Castle.Canvas.Guy_Y / Castle.Canvas.Guy_X) < 0.10
                        then
                           Guy_Ticks := Guy_Ticks + 1;
                        end if;
                     end if;
                     if Dx * Dx + Dy * Dy < Castle.Canvas.Clearance ** 2 then
                        Post_Ticks := Post_Ticks + 1;
                        if Post_Ticks <= 5 then
                           Put_Line ("tent post: tick" & Ticks'Image & " " & Name_Of (I) & " at " & Img (Where (I).X, 2)
                                     & " " & Img (Where (I).Y, 2) & " " & Status (I));
                        end if;
                     end if;
                  end;
               end if;
            end loop;
         end if;
      end loop;
   end Count_Tent_Steps;

   package Farm_Totals is
      procedure Observe;
      procedure Report (Stage : String);
   end Farm_Totals;
   package body Farm_Totals is separate;

   procedure Observe_Work is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      use type EQ.Action;
      use type EQ.Kit;
   begin
      if Early_Stats then
         Camp_Hauls.Observe;
      end if;
      if Dressing_Stats then
         Dressings.Observe;
      end if;
      if Pallet_Stats then
         Pallets.Observe;
      end if;
      if Farm_Stats then
         Farm_Totals.Observe;
      end if;
      if Hunting_Stats then
         Observe_Hunt;
      end if;
      if Fishing_Stats then
         Observe_Fishing;
      end if;
      if Caravan_Stats then
         Observe_Caravan;
         Observe_Rack;
         Observe_Packs;
      end if;
      if Water_Stats then
         Observe_Drinks;
      end if;
      if Tent_Stats then
         Count_Tent_Steps;
      end if;
      if Cargo_Stats then
         Show_Cargo;
      end if;
      if Wright_Stats then
         Check_Stroke;
         --  A job change can reverse a pickup and finish setting the
         --  ladder back against the wall within the same second.
         for J in 1 .. Members loop
            if Handling_At (J) > 0 then
               if Aloft (J) or else Carrying (J) /= Nothing or else not Ladder_At (Handling_At (J)).Standing
                 or else CW."/=" (Building_Work (J).Kind, CW.No_Work)
               then
                  raise Program_Error with "conflicting ladder use for " & Name_Of (J);
               end if;
               Put_Line ("lift: tick" & Ticks'Image & " " & Name_Of (J) & " phase " & Img (Ladder_Lift (J), 4)
                         & " " & Status (J));
            end if;
         end loop;
      end if;
      if Hands_Stats then
         for J in 1 .. Members loop
            declare
               W : constant EQ.Hand_Work := Kitchen_And_Kit (J);
               Held : constant EQ.Kit := Owned_Kit (J);
               Load : constant Rail_View := At_Rail (J);
               Old : Rail_View renames Last_Parcel (J);
            begin
               --  Interpolation can reach the end of the stroke one
               --  tick before the real transfer. Trace the ownership.
               if Old.Kind in Cart_Provision and then Load.Kind /= Old.Kind then
                  Put_Line ("unloaded: tick" & Ticks'Image & " member" & J'Image & " " & Old.Kind'Image & Old.Count'Image
                            & " before" & Last_Aboard (J)'Image & " after" & Cart_Of (Old.Cart).Stores (Old.Kind)'Image
                            & " hands " & Carrying (J)'Image & Carried (J)'Image);
               end if;
               if Load.Kind in Cart_Provision then
                  Last_Aboard (J) := Cart_Of (Load.Cart).Stores (Load.Kind);
               end if;
               Old := Load;
               if Timber_Stats and then Tool_Stats then
                  Show_Rack (J, Ticks, At_Tick => True);
               end if;
               --  A reach can be interrupted. Count loans only on transfer.
               if Held /= Last_Owned (J) then
                  for T in EQ.Tool loop
                     if Held (T) /= Last_Owned (J) (T) then
                        Put_Line ("holding: tick" & Ticks'Image & " " & Name_Of (J)
                                  & (if Held (T) then " TOOK " else " RETURNED ") & T'Image);
                     end if;
                  end loop;
                  Last_Owned (J) := Held;
               end if;
               if W.Kind /= Last_Action (J) then
                  case W.Kind is
                     when EQ.Take_Tool | EQ.Return_Tool | EQ.Service_Tool | EQ.Give_Tool | EQ.Receive_Tool =>
                        Put_Line ("exchange: tick" & Ticks'Image & " " & Name_Of (J) & " " & W.Kind'Image
                                  & " " & W.Which'Image);
                     when EQ.Lift_Food .. EQ.Stir_Pot =>
                        Put_Line ("kitchen: tick" & Ticks'Image & " " & Name_Of (J) & " " & W.Kind'Image
                                  & " " & (if W.Kind = EQ.Stir_Pot then W.Which'Image else W.Food'Image & W.Amount'Image));
                     when others => null;
                  end case;
                  Last_Action (J) := W.Kind;
               end if;
            end;
         end loop;
      end if;
   end Observe_Work;

   --  A lift can start and finish between rebuilds of the walking map.
   procedure Show_Lifts (Second : Natural) is
      use Castle.Colony;
      --  Sample both rails in every rung position, including the tips.
      function Through_Straw (Feet, Mark : Vec3) return Boolean is
         Fw : constant Vec3 := Normalize ((Mark.X - Feet.X, Mark.Y - Feet.Y, 0.0));
         Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      begin
         for K in 1 .. Cell_Count loop
            declare
               S : constant Cell_View := Cell_At (K);
               D : constant Vec3 := S.Centre - Mark;
            begin
               if S.Kind = Straw and then S.Count > 0 and then
                 (abs Dot (Fw, D) < 0.51 or else abs (Dot (Fw, D) - 2.0 * CW.Half_Width_M) < 0.51)
               then
                  for R in 0 .. CW.Rung_Count - 1 loop
                     if abs (Dot (Rt, D) + CW.Rung_Offset (R)) < CW.Half_Ladder_M + 0.51 then
                        return True;
                     end if;
                  end loop;
               end if;
            end;
         end loop;
         return False;
      end Through_Straw;
   begin
      for J in 1 .. Members loop
         if Ladder_Claim (J) > 0 then
            declare
               C : constant Cell_View := Cell_At (Ladder_Claim (J));
            begin
               if C.Kind /= Wood or else C.Count < Ladder_Wood or else Carried (J) > 0 then
                  raise Program_Error with "missing ladder log for " & Name_Of (J);
               end if;
               Put_Line ("ladder log:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                         & " stack" & Ladder_Claim (J)'Image & " wood" & C.Count'Image & " " & Status (J));
            end;
         end if;
         if Handling_At (J) > 0 then
            Put_Line ("rails:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                      & " site" & Handling_At (J)'Image & " phase " & Img (Ladder_Lift (J), 4)
                      & " placed" & Site_Progress (Handling_At (J)).Placed'Image & " " & Status (J));
         elsif Carrying (J) = Wood then
            declare
               W : constant CW.Stroke := Building_Work (J);
            begin
               if W.Kind in CW.Ladder_Work then
                  Put_Line ("assembly:" & Second'Image & " s" & J'Image & " " & Name_Of (J)
                            & " rungs" & CW.Rungs_In (W)'Image & " phase " & Img (W.Progress, 4)
                            & " wood" & Carried (J)'Image & " made" & Ladders_Made'Image & " stock" & Stored (Wood)'Image
                            & " mark " & Img (W.Target.X, 2) & " " & Img (W.Target.Y, 2)
                            & " straw " & Through_Straw (Where (J), W.Target)'Image);
               end if;
            end;
         end if;
      end loop;
   end Show_Lifts;

   procedure Show_Stroke (Second : Natural) is
      use Castle.Colony;
      use type CW.Operation;
   begin
      if House_Count < Wright_Site then
         return;
      end if;
      for J in 1 .. Members loop
         declare
            W : constant CW.Stroke := Building_Work (J);
            P : constant Vec3 := Shown_At (J);
         begin
            if Changing_Rungs (J) then
               Put_Line ("rungs:" & Second'Image & " s " & Name_Of (J) & " site" & Ladder_Site (J)'Image
                         & " phase " & Img (Climb_Phase (J), 4) & " placed" & Site_Progress (Ladder_Site (J)).Placed'Image);
            end if;
            if W.Kind /= CW.No_Work and then (Site_Of (J) = Wright_Site or else W.Kind in CW.Ladder_Work) then
               Put_Line ("wright:" & Second'Image & " s " & Name_Of (J) & " " & W.Kind'Image
                         & " " & Img (W.Progress, 4) & " at " & Img (P.X, 2) & " " & Img (P.Y, 2) & " " & Img (P.Z, 2)
                         & " to " & Img (W.Target.X, 2) & " " & Img (W.Target.Y, 2) & " " & Img (W.Target.Z, 2)
                         & " placed" & Last_Placed'Image
                         & (if W.Braced > 0 then " on frame" & W.Braced'Image else "")
                         & (if Aloft (J) then " aloft" else ""));
               --  On the hillside a lift can begin just before the only
               --  rebuild it spans. Timber is held from the first tick.
               --  Leave time to interrupt the builder before it seats.
               if Gable_Path /= Null_Unbounded_String and then Second > 0 and then Second mod Rebuild_S = 0
                 and then W.Kind = CW.Raise_Gable and then W.Progress in 0.0 .. 0.68
                 and then Site_Of (J) = Wright_Site
               then
                  Put_Line ("gable save:" & Second'Image & J'Image & " " & Name_Of (J));
                  Save_To (To_String (Gable_Path));
                  Gable_Path := Null_Unbounded_String;
                  After_Gable := Second + 60;
               end if;
               --  The building check needs a real wall joint with more
               --  courses still to fit. A trip to the rack moves the clock.
               if Until_Wall_Joint and then W.Kind = CW.Fit_Joint and then W.Progress in 0.05 .. 0.95
                 and then House_At (Wright_Site).Lumber_Camp and then House_At (Wright_Site).Phase = Walling
                 and then House_At (Wright_Site).Builder = J and then Yard_Pieces (Wright_Site).N_Rails in 1 .. 17
               then
                  Put_Line ("wall joint:" & Second'Image & J'Image & " " & Name_Of (J));
                  At_Wall_Joint := True;
               end if;
            end if;
         end;
      end loop;
   end Show_Stroke;
   Builder_Track : Unbounded_String;   --  --builder-track FILE: a line for each piece of ground begun (the second, who,
   Builder_Track_F : Ada.Text_IO.File_Type;   --  its house, 1 for the storehouse, where it stands, where its hands go)
   In_Ground_S   : Natural := 0;       --  serf-seconds in the ground
   In_Ground_Level, In_Ground_Lay : Natural := 0;   --  of them, levelling a site's ground; at any other work on a house
   In_Ground_Runs : Natural := 0;      --  times someone came to be in the ground (was not, the second before)
   In_Ground_Longest : Natural := 0;   --  the longest run of seconds
   type Site_Walk is record
      M      : Long_Float := 0.0;      --  metres walked going to make ground ready
      Pieces : Natural := 0;           --  pieces of ground worked ("levelling the ground for ...": begun)
      Work_S : Natural := 0;           --  seconds levelling
      Walk_S : Natural := 0;           --  seconds going to a piece
      Next_N : Natural := 0;           --  pieces begun within a minute of the one before, at the same house
      Next_M : Long_Float := 0.0;      --  and how far each was from where the one before was worked from, summed
      Far_N  : Natural := 0;           --  of those, more than three metres off
   end record;
   Walks : array (Boolean) of Site_Walk;        --  (True: the storehouse's)
   type Builder_Was is record
      P        : Vec3 := (0.0, 0.0, 0.0);
      Seen     : Boolean := False;
      Going    : Boolean := False;
      Levelling : Boolean := False;
      In_Run   : Natural := 0;
      Last_P   : Vec3 := (0.0, 0.0, 0.0);     --  where it last stood levelling,
      Last_S   : Natural := 0;                --  when (0: never),
      Last_H   : Natural := 0;                --  and at which house
   end record;
   In_Ground_Deepest : Natural := 0;   --  the most rows of blocks over anyone's feet, in its own column
   Help_S, Help_Most_Seen : Natural := 0;   --  serf-seconds helping at another's house; the most builders at one house at once
   Store_Stood_S : Natural := 0;            --  the colony second the storehouse was first seen standing (0: not)
   Builders_Were : array (1 .. Castle.Colony.Max_Members) of Builder_Was;
   Feet_Worst  : Float := 0.0;
   Feet_Worst_S : Natural := 0;
   Feet_Worst_I : Natural := 0;
   Feet_Worst_At : Vec3 := (0.0, 0.0, 0.0);
   Feet_Over_Step, Feet_Over_Block, Feet_Seen : Natural := 0;
   Feet_Air : Natural := 0;                        --  (standing still more than half a metre over its own column's ground)
   Feet_Deep : Natural := 0;                       --  (more than a metre over it, moving or not)
   Feet_Air_List : Natural := 10;                  --  (--feet-air-list N: so many of them listed)
   Feet_Prev : array (1 .. 64) of Vec3 := [others => (0.0, 0.0, -1.0)];
   --  --turn-stats: the ground under the hovels drawn turned (John, 2026-11-19: "can't we just
   --  \"detatch\" the entire building and rotate it?"), at the end: for each, the block columns it is
   --  drawn on off its walls' own place, those not at its pad's level, those with something growing
   --  over them; and, a colony second at a time, who stood there (its builder, its owner, anyone else).
   --  And of a storehouse drawn turned on a stockyard laid out along its path (John, 2026-11-20: "go
   --  on with the second way for the stockyard"): the block columns of all its ground, those not at
   --  their level, those grown over; and, from when the feet go by it as it is drawn, the serf-seconds
   --  spent within it as drawn, where its own blocks stand, and in a wall as drawn (there should be none).
   Turn_Stats  : Boolean := False;
   --  --stable-stats: the stable beside a path at 45 degrees (John, 2026-11-27: "we need to get the stable
   --  zone to the 45 degree placement as well"; Castle.Colony.Set_Stable_Turn), at the end: from when it
   --  stands and the feet go by its building as it is drawn, the serf-seconds and the horse-seconds spent
   --  in a wall of it as drawn (there should be none; the first few are said as they happen); and how it
   --  lies on the grid (Castle.Colony.Stable_Stats): its ground's block columns off their level, its
   --  fence's pieces side to side, what stands where its building's blocks do.
   Stable_Stats_On : Boolean := False;
   --  --drawn-stats (the spec, Set_Build_Drawn): member-seconds in which the game draws somebody through a
   --  building's turn, as it does of a builder near a building at 45 degrees that is built by its blocks as
   --  they stand (a house's builder within three metres of its box's ring while House_View.People_Turned;
   --  one at, or on the way to, a block of the stable's building within three metres of it, before it is
   --  walked where it is drawn); and serf-seconds in a wall of the stable's building as drawn while it is built.
   Drawn_Stats : Boolean := False;
   Edge_Stats  : Boolean := False;    --  --edge-stats: what stands at every zone's edge where the land beside is higher or lower
   Verge_Stats : Boolean := False;    --  --verge-stats: the ground between the paths and the zones beside them (Set_Path_Verge)
   Width_Stats : Boolean := False;    --  --width-stats: how much path lies across each stretch (Set_Paths_Beside, the road)
   Join_Stats  : Boolean := False;    --  --join-stats: how two paths meet, read from the ground (the rule set's rule 6)
   Sheer_Stats : Boolean := False;    --  --sheer-stats: laid stone standing sheer for more than a lift, at every zone (its first count)
   Thru_House_S, Thru_Stable_S, Stable_Build_Wall_S : Natural := 0;
   Stable_Walked_S, Stable_Wall_S, Stable_Horse_S, Stable_Said_N : Natural := 0;
   --  --walk-stats: how far the band walked, a second at a time, on a path's own ground, within
   --  Walk_Beside_M of one and not on it, and elsewhere (John, 2026-12-05: "instead of taking the path, they
   --  take a direct route")
   Walk_Stats    : Boolean := False;
   Walk_Beside_M : constant := 4.0;
   Walk_Was      : array (1 .. Castle.Colony.Max_Members) of Vec3 := [others => (0.0, 0.0, 0.0)];
   Walk_Seen     : array (1 .. Castle.Colony.Max_Members) of Boolean := [others => False];
   Walk_On_M, Walk_Beside, Walk_Else : Long_Float := 0.0;
   --  (member-seconds at a bout of the stable: levelling its ground, and with a shovel shown; laying its
   --  blocks, with a shovel as it was (Digging) and as it is shown (Shovelling))
   Stable_Level_S, Stable_Level_Shovel_S, Stable_Lay_S, Stable_Lay_Dig_S, Stable_Lay_Shovel_S : Natural := 0;
   --  --box-stats: each zone that was put down whole with its path (John, 2026-11-20: "let's lock the
   --  size of the stockpile ... a square box ... including the path in front"), at the start and at
   --  the end: where its front begins, which way it is turned, the block columns in its box and whose
   --  they are, and how many places it has.
   Box_Stats   : Boolean := False;
   --  --level-stats: each hovel's, the storehouse's and the stable's ground against its path (John,
   --  2026-11-27: "so it doesn't get built under the path"), at the end: the row of its floor's top; its
   --  path's row at its door as the land lay and as it was to be laid when the house was begun, and as it
   --  is laid now (the lowest, the middle one and the highest of its block columns there); along its
   --  whole front; and the earth its site takes as it was made and with its floor at its path's row.
   Level_Stats : Boolean := False;
   type Turn_Rec is record
      Builder_S, Owner_S, Other_S : Natural := 0;       --  on the ground it is drawn on, off its walls' place
      Stood_S                     : Natural := 0;       --  the seconds of those it stood (was built) for
      Other_Stood_S               : Natural := 0;       --  anyone else there while it stood
      --  (a storehouse walked where it is drawn, in serf-seconds from when it is)
      Walked_S                    : Natural := 0;       --  the seconds it has been walked so
      In_Wall_S, Within_S, On_Blocks_S : Natural := 0;  --  in a wall as drawn; within it; where its blocks stand
      Build_Wall_S                : Natural := 0;       --  in a wall as drawn before its walls and roof were up (one built
                                                        --  where it is drawn, Set_Build_Drawn, is walked so from its ground on)
   end record;
   Turn_Was : array (1 .. Castle.Colony.Max_Houses) of Turn_Rec;
   Haul_M      : Long_Float := 0.0;
   Haul_Loads  : Natural := 0;
   type Haul_Rec is record
      P    : Vec3 := (0.0, 0.0, 0.0);
      Had  : Boolean := False;
      Seen : Boolean := False;
   end record;
   Haul_Was : array (1 .. Castle.Colony.Max_Members) of Haul_Rec;
   type Said_Rec is record
      Text : Unbounded_String;
      S    : Natural := 0;
   end record;
   Said   : array (1 .. 96) of Said_Rec;
   N_Said : Natural := 0;
   --  --work-stats: what the gatherers, the porters and the hunters were doing, a colony second at
   --  a time, by what each one's status said (John, 2026-11-19: "Let workers go 250m for
   --  resources"): at the end, each job's serf-hours by status.
   Work_Stats : Boolean := False;
   Work_Said  : array (1 .. 256) of Said_Rec;
   N_Work     : Natural := 0;
   procedure Note_Work (T : String) is
   begin
      for K in 1 .. N_Work loop
         if To_String (Work_Said (K).Text) = T then
            Work_Said (K).S := Work_Said (K).S + 1;
            return;
         end if;
      end loop;
      if N_Work < Work_Said'Last then
         N_Work := N_Work + 1;
         Work_Said (N_Work) := (To_Unbounded_String (T), 1);
      end if;
   end Note_Work;
   procedure Note_Said (T : String) is
   begin
      for K in 1 .. N_Said loop
         if To_String (Said (K).Text) = T then
            Said (K).S := Said (K).S + 1;
            return;
         end if;
      end loop;
      if N_Said < Said'Last then
         N_Said := N_Said + 1;
         Said (N_Said) := (To_Unbounded_String (T), 1);
      end if;
   end Note_Said;
   procedure Put_Trees (Ways : Boolean := False) is
      use type Castle.Colony.Tree_Kind;
      Near, Near_Apple, Near_Held, Ring_1, Ring_2, Far : Natural := 0;
      St : constant Vec3 := Castle.Colony.Stake;
   begin
      for K in 1 .. Castle.Colony.Tree_Count loop
         if not Castle.Colony.Tree_Down (K) then
            declare
               B : constant Vec3 := Castle.Colony.Tree_Base (K);
               D : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((B.X - St.X) ** 2 + (B.Y - St.Y) ** 2);
            begin
               if D <= Castle.Colony.Work_Radius_M then
                  if Castle.Colony.Tree_At (K).Kind = Castle.Colony.Apple then
                     Near_Apple := Near_Apple + 1;
                  else
                     Near := Near + 1;
                     if Castle.Colony.Tree_Reserved_By (K) > 0 then
                        Near_Held := Near_Held + 1;
                     end if;
                  end if;
               elsif Castle.Colony.Tree_At (K).Kind = Castle.Colony.Apple then
                  null;
               elsif D <= 80.0 then
                  Ring_1 := Ring_1 + 1;
               elsif D <= 100.0 then
                  Ring_2 := Ring_2 + 1;
               else
                  Far := Far + 1;
               end if;
            end;
         end if;
      end loop;
      Put_Line ("  trees standing: within" & Integer'Image (Integer (Castle.Colony.Work_Radius_M)) & " m of the stake"
                & Near'Image & " to fell (" & Img (Near_Held) & " somebody's)," & Near_Apple'Image
                & " apple trees; to fell 60 to 80 m off" & Ring_1'Image & ", 80 to 100 m" & Ring_2'Image
                & ", further" & Far'Image & "; felled so far" & Castle.Colony.Trees_Felled'Image);
      if Ways then                 --  (at the end: which of them can be got to from the stake)
         declare
            use type Castle.Nav.Outcome;
            Reach : constant Float := Castle.Colony.Fell_Reach_M;
            In_N, Way_N : Natural := 0;
         begin
            for K in 1 .. Castle.Colony.Tree_Count loop
               if not Castle.Colony.Tree_Down (K) and then Castle.Colony.Tree_At (K).Kind /= Castle.Colony.Apple then
                  declare
                     B : constant Vec3 := Castle.Colony.Tree_Base (K);
                     D : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((B.X - St.X) ** 2 + (B.Y - St.Y) ** 2);
                  begin
                     if D <= Reach then
                        In_N := In_N + 1;
                        if Castle.Nav.Plan (St, B, Refuse => True).Result = Castle.Nav.Found then
                           Way_N := Way_N + 1;
                        end if;
                     end if;
                  end;
               end if;
            end loop;
            Put_Line ("  trees to fell within " & Img (Reach, 0) & " m of the stake (how far the foresters look):"
                      & In_N'Image & ", of which" & Way_N'Image & " can be got to from the stake;"
                      & Castle.Colony.Trees_Left_Untried'Image & " left untried by the foresters now");
            Put_Line ("  the gatherers look " & Img (Castle.Colony.Food_Reach_M, 0) & " m from the stake, the porters "
                      & Img (Castle.Colony.Haul_Reach_M, 0) & " m");
         end;
      end if;
      if Near in 1 .. 12 then      --  (few left near: where each stands)
         for K in 1 .. Castle.Colony.Tree_Count loop
            if not Castle.Colony.Tree_Down (K) and then Castle.Colony.Tree_At (K).Kind /= Castle.Colony.Apple then
               declare
                  B : constant Vec3 := Castle.Colony.Tree_Base (K);
                  D : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((B.X - St.X) ** 2 + (B.Y - St.Y) ** 2);
               begin
                  if D <= Castle.Colony.Work_Radius_M then
                     Put_Line ("    to fell near: at " & Img (B.X, 1) & " " & Img (B.Y, 1) & " " & Img (B.Z, 1) & ", "
                               & Img (D, 1) & " m from the stake"
                               & (if Castle.Colony.Tree_Reserved_By (K) > 0
                                  then ", " & Castle.Colony.Name_Of (Castle.Colony.Tree_Reserved_By (K)) & "'s" else ""));
                  end if;
               end;
            end if;
         end loop;
      end if;
   end Put_Trees;
   Note_Told   : Natural := 0;           --  (the storehouse note last printed)
   Keeper_Told, Carp_Told : Natural := 0;   --  (the stockman and the carpenter last printed)
   Bed_Pen_Told : Float := 0.0;             --  (a cart's bed or its horse over a stable's pen: how long, as last said)
   Made_Told   : Natural := 0;           --  (the storehouse's shelves and barrels made, last printed)
   Front_Told  : Boolean := False;       --  (the lord's cart at the storehouse's front, printed)
   Try_Return : Boolean := False;        --  --try-return repeats the walk in reverse
   Try_Plan   : Boolean := False;        --  --try-plan X0 Y0 Z0 X1 Y1 Z1 WADE: at the end, a herd's way asked of the ground
   Try_From, Try_To : Vec3 := (0.0, 0.0, 0.0);
   Try_Cart : Boolean := False;         --  --try-cart X0 Y0 Z0 X1 Y1 Z1: lead a cart both ways at the end
   Cart_A, Cart_B : Vec3 := (0.0, 0.0, 0.0);
   Try_Wade   : Natural := 0;
   Try_Budget : Positive := Castle.Herds.Herd_Budget;   --  --try-budget N: floors that plan may look at
   Try_Within : Castle.Nav.Region := Castle.Nav.Everywhere;   --  --try-within X Y R: the ground it keeps to
   Try_Refuse : Boolean := False;        --  --try-refuse: not made for at all if the pieces say out of reach
   Nav_Log    : Unbounded_String;        --  --nav-log FILE: every plan that ran out of budget, as it happens
   Nav_Log_F  : Ada.Text_IO.File_Type;
   Clock_Now  : Long_Float := 0.0;       --  (the game clock, for that log's lines)
   No_Memos   : Boolean := False;        --  --no-memos (with --no-mending: the two that must change no run)
   Mem        : Boolean := False;        --  --mem: what is kept of the ground, counted, once it is in
   Step_Sum   : Long_Float := 0.0;       --  seconds in Castle.Colony.Advance, in all
   Step_Max   : Float := 0.0;            --  the longest colony second (twenty steps)
   Step_Slow  : Natural := 0;            --  colony seconds that took 10 ms or more
   Track_File : Ada.Text_IO.File_Type;
   Track_Open : Boolean := False;

   --  --nav-log: a line for each plan that ran out of budget, when it did.
   procedure Log_Spent (P : Castle.Nav.Spent_Plan) is
      D : constant Natural := Natural (Long_Float'Floor (Clock_Now / 24.0));
   begin
      Put_Line (Nav_Log_F,
                "day" & D'Image & " " & Img (Float (Clock_Now - Long_Float (D) * 24.0), 2) & " h: from "
                & Img (P.From.X, 1) & " " & Img (P.From.Y, 1) & " " & Img (P.From.Z, 1) & " to "
                & Img (P.To.X, 1) & " " & Img (P.To.Y, 1) & " " & Img (P.To.Z, 1) & "; budget" & P.Budget'Image
                & ", wade" & P.Wade'Image & ", the pieces said " & P.Answer'Image & ", " & P.Result'Image
                & ", ended " & Img (P.Reached_M, 1) & " m short, " & Img (P.Seconds * 1000.0, 1) & " ms");
      --  who of the band is nearest where it began (a herd's way begins at its node: who is frightening it)
      declare
         Best : Natural := 0;
         Dm   : Float := Float'Last;
      begin
         for I in 1 .. Castle.Colony.Members loop
            if not Castle.Colony.Dead (I) then
               declare
                  W : constant Vec3 := Castle.Colony.Where (I);
                  D : constant Float :=
                    Ada.Numerics.Elementary_Functions.Sqrt ((W.X - P.From.X) ** 2 + (W.Y - P.From.Y) ** 2);
               begin
                  if D < Dm then
                     Dm := D;
                     Best := I;
                  end if;
               end;
            end if;
         end loop;
         if Best > 0 then
            Put_Line (Nav_Log_F, "    nearest of the band: " & Castle.Colony.Name_Of (Best) & " (" & Best'Image & " ), "
                      & Img (Dm, 1) & " m off at " & Img (Castle.Colony.Where (Best).X, 1) & " "
                      & Img (Castle.Colony.Where (Best).Y, 1) & ", " & Castle.Colony.Job_Of (Best)'Image & ": "
                      & Castle.Colony.Status (Best));
         end if;
      end;
   end Log_Spent;

   procedure Track_Deer (Second : Natural) is
      use Castle.Herds;
   begin
      if not Track_Open then
         Create (Track_File, Out_File, To_String (Track_Path));
         Track_Open := True;
      end if;
      for K in 1 .. Deer_Slots loop
         if Alive (K) then
            declare
               P : constant Vec3 := Where (K);
               N : Natural;
               F : Castle.Nav.Floor_List;
               Wet : Natural := 0;
               Best : Integer := Integer'Last;
               Zr : constant Integer := Integer (Float'Floor (P.Z * 4.0 + 0.5));
               Nd : constant Vec3 := Node (Herd_Of (K));
            begin
               Castle.Nav.Floors_At (Integer (Float'Floor (P.X / Castle.Nav.Cell_M)),
                                     Integer (Float'Floor (P.Y / Castle.Nav.Cell_M)), N, F);
               for J in 1 .. N loop
                  if abs (F (J).Z - Zr) < abs (Best - Zr) then
                     Best := F (J).Z;
                     Wet := F (J).Water;
                  end if;
               end loop;
               Put_Line (Track_File, Second'Image & K'Image & Herd_Of (K)'Image & " " & Img (P.X, 2) & " " & Img (P.Y, 2)
                         & " " & Img (P.Z, 2) & (if In_Panic (K) then " 1" else " 0") & Wet'Image
                         & " " & Img (Nd.X, 2) & " " & Img (Nd.Y, 2));
            end;
         end if;
      end loop;
   end Track_Deer;

   --  --seam-stats: the count (at the end, and with --seam-hours H every H game hours).
   procedure Put_Seams (Said : String) is
      St  : constant Vec3 := Castle.Colony.Stake;
      Bx0 : constant Integer := Integer (Float'Floor ((St.X - Seam_M) * 4.0));
      Bx1 : constant Integer := Integer (Float'Floor ((St.X + Seam_M) * 4.0));
      By0 : constant Integer := Integer (Float'Floor ((St.Y - Seam_M) * 4.0));
      By1 : constant Integer := Integer (Float'Floor ((St.Y + Seam_M) * 4.0));
      Mid_Z : constant Integer := Integer (St.Z * 4.0);
      type Top_Rec is record
         Z : Integer := Integer'First;
         M : Material := Air;
      end record;
      type Top_Grid is array (Integer range <>, Integer range <>) of Top_Rec;
      type Top_Grid_Access is access Top_Grid;
      procedure Free is new Ada.Unchecked_Deallocation (Top_Grid, Top_Grid_Access);
      --  (indexed from 0: this compiler reads a two-dimensional array with negative bounds wrongly)
      T : Top_Grid_Access := new Top_Grid (0 .. Bx1 - Bx0, 0 .. By1 - By0);
      function Ground (M : Material) return Boolean is (Is_Land (M));
      function At_T (X, Y : Integer) return Top_Rec is
        (if X in Bx0 .. Bx1 and then Y in By0 .. By1 then T (X - Bx0, Y - By0) else (others => <>));
      function Trod (X, Y : Integer) return Boolean is (At_T (X, Y).M = Footpath);
      function Earth (X, Y : Integer) return Boolean is (At_T (X, Y).M in Dirt | Grass);
      function Lot (X, Y : Integer) return Boolean is
        (Castle.Colony.Hovel_At ((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25) > 0);
      Jumps, Steps, Pairs, Ridges, Listed : Natural := 0;
      Highest : Natural := 0;
      function Where (X, Y : Integer) return String is
        (Img ((Float (X) + 0.5) * 0.25, 2) & ", " & Img ((Float (Y) + 0.5) * 0.25, 2));
   begin
      for X in Bx0 .. Bx1 loop
         for Y in By0 .. By1 loop
            for Z in reverse Mid_Z - 80 .. Mid_Z + 80 loop
               declare
                  M : constant Material := Castle.World_Blocks.Block_At (X, Y, Z).Mat;
               begin
                  if Ground (M) then
                     T (X - Bx0, Y - By0) := (Z, M);
                     exit;
                  end if;
               end;
            end loop;
         end loop;
      end loop;
      for X in Bx0 .. Bx1 loop
         for Y in By0 .. By1 loop
            if Trod (X, Y) then
               for Way in 1 .. 2 loop
                  declare
                     Nx : constant Integer := X + (if Way = 1 then 1 else 0);
                     Ny : constant Integer := Y + (if Way = 1 then 0 else 1);
                     D  : Natural;
                  begin
                     if Trod (Nx, Ny) then
                        Pairs := Pairs + 1;
                        D := abs (At_T (X, Y).Z - At_T (Nx, Ny).Z);
                        if D = 1 then
                           Steps := Steps + 1;
                        elsif D >= 2 then
                           Jumps := Jumps + 1;
                           Highest := Natural'Max (Highest, D);
                           if Listed < Seam_List then
                              Listed := Listed + 1;
                              Put_Line ("seam " & Said & ": a jump of" & D'Image & " blocks between trodden ground at " & Where (X, Y)
                                        & " (" & Img (Float (At_T (X, Y).Z + 1) * 0.25, 2) & " m) and at "
                                        & Where (Nx, Ny) & " (" & Img (Float (At_T (Nx, Ny).Z + 1) * 0.25, 2) & " m)");
                           end if;
                        end if;
                     end if;
                  end;
               end loop;
            elsif Earth (X, Y) then
               declare
                  Z : constant Integer := At_T (X, Y).Z;
                  function Low_Trod (Dx, Dy : Integer) return Boolean is
                    (Trod (X + Dx, Y + Dy) and then At_T (X + Dx, Y + Dy).Z < Z);
                  function Low_Lot (Dx, Dy : Integer) return Boolean is
                    (At_T (X + Dx, Y + Dy).Z < Z and then At_T (X + Dx, Y + Dy).Z > Integer'First
                     and then Lot (X + Dx, Y + Dy));
                  Is_Ridge : constant Boolean :=
                    (Low_Trod (-1, 0) and then (Low_Trod (1, 0) or else Low_Lot (1, 0)))
                    or else (Low_Trod (1, 0) and then Low_Lot (-1, 0))
                    or else (Low_Trod (0, -1) and then (Low_Trod (0, 1) or else Low_Lot (0, 1)))
                    or else (Low_Trod (0, 1) and then Low_Lot (0, -1));
               begin
                  if Is_Ridge then
                     Ridges := Ridges + 1;
                     if Listed < Seam_List then
                        Listed := Listed + 1;
                        Put_Line ("seam " & Said & ": a column of earth left standing at " & Where (X, Y) & " (" & Img (Float (Z + 1) * 0.25, 2)
                                  & " m), trodden ground lower on one side of it and trodden ground or a hovel's lot"
                                  & " lower on the other");
                     end if;
                  end if;
               end;
            end if;
         end loop;
      end loop;
      Put_Line ("seams " & Said & ", within " & Img (Seam_M, 0) & " m of the stake: of" & Pairs'Image
                & " pairs of block columns of trodden ground side by side," & Jumps'Image
                & " lie two blocks or more apart (the most" & Highest'Image & ") and" & Steps'Image
                & " one block;" & Ridges'Image
                & " columns of earth are left standing between trodden ground and trodden ground or a hovel's lot;"
                & Castle.Colony.Path_Columns_Stepped'Image & " blocks cut off or put under paths to step them,"
                & Castle.Colony.Door_Columns_Remade'Image & " columns of doors' ways made again");
      Free (T);
   end Put_Seams;

   --  --leaf-stats (a measure): the stable's leaf as the game hangs and swings it (Castle.Doors), tried every
   --  colony step (a twentieth of a second) on the colony's own places.  **The run is then stepped a
   --  twentieth at a time, and is another run than the one without the option** (a second asked for whole
   --  is nineteen, twenty or twenty-one steps, as the remainder falls; the game's own frames part it yet
   --  another way): its figures are of a game played, not of the kept log's.  Counted: the steps it hung; those it was open or moving; those its line
   --  lay within 0.30 m of a horse's length (1.55 m about the colony's place for it, along its heading),
   --  of that and its head (0.6 m on), or within 0.25 m of one of the band; the same with the horses left
   --  out of who opens it (the hovels' rule: what the horses' part is for); each time a horse comes through.
   --  A horse as the game draws it trails the colony's place: that one is counted by the game (--leaf-stats).
   Leaf_Stats : Boolean := False;
   package Leaf is
      procedure Tick;
      procedure Report;
   end Leaf;
   package body Leaf is
      use Castle.Colony;
      use Ada.Numerics.Elementary_Functions;
      type Tally is record
         Open      : Float := -1.0;
         Moving    : Natural := 0;       --  steps open or moving
         In_Horse  : Natural := 0;
         In_Head   : Natural := 0;
         In_Band   : Natural := 0;
         Horse_M   : Float := Float'Last;   --  the nearest a horse and its head came to it, open or moving
      end record;
      Rule, Band_Only : Tally;
      Hung_T, Unhung_T, Across_T, Horse_Alone_T : Natural := 0;
      Passes_In, Passes_Out, Passes_Alone, Listed : Natural := 0;
      Least_Open  : Float := 1.0;           --  how far open it was at the least, a horse across its doorway's line
      Was_Across  : array (1 .. Max_Horses) of Boolean := [others => False];
      Was_Hung    : Boolean := False;
      Built_H     : Long_Float := -1.0;
      Opened_N    : Natural := 0;

      procedure Tick is
         D : constant Doorway_View := Stable_Doorway;
         People, Horses : Castle.Doors.Point_List (1 .. Max_Members);
         Np, Nh : Natural := 0;
         type Seg is record
            A, B, Head : Vec3;
            On : Boolean := False;
         end record;
         Bodies : array (1 .. Max_Horses) of Seg;
         Mid   : constant Vec3 := Castle.Doors.Middle (D);
         Shut  : constant Castle.Doors.Leaf_Line := Castle.Doors.Stable_Leaf (D, 0.0);
         procedure Count (T : in out Tally; Want : Boolean) is
            L : Castle.Doors.Leaf_Line;
         begin
            if T.Open < 0.0 then
               T.Open := (if Want then 1.0 else 0.0);
            else
               Castle.Doors.Swing (T.Open, Want, Tick_S);
            end if;
            L := Castle.Doors.Stable_Leaf (D, T.Open);
            if T.Open > 0.0 then
               T.Moving := T.Moving + 1;
            end if;
            if (for some B of Bodies => B.On and then Castle.Doors.Clear_Of (L, B.A, B.B) < 0.30) then
               T.In_Horse := T.In_Horse + 1;
            end if;
            if (for some B of Bodies => B.On and then Castle.Doors.Clear_Of (L, B.A, B.Head) < 0.30) then
               T.In_Head := T.In_Head + 1;
            end if;
            if (for some J in 1 .. Np => abs (People (J).Z - Mid.Z) < Castle.Doors.Reach_Z_M
                                         and then Castle.Doors.Clear_Of (L, People (J)) < 0.25)
            then
               T.In_Band := T.In_Band + 1;
            end if;
            if T.Open > 0.0 then
               for B of Bodies loop
                  if B.On then
                     T.Horse_M := Float'Min (T.Horse_M, Castle.Doors.Clear_Of (L, B.A, B.Head));
                  end if;
               end loop;
            end if;
         end Count;
      begin
         if Built_H < 0.0 and then Stable > 0 and then Zone_At (Stable).Built then
            Built_H := Hours;
         end if;
         if not D.Hung then
            if Was_Hung then
               Unhung_T := Unhung_T + 1;
            end if;
            return;
         end if;
         if not Was_Hung then
            Was_Hung := True;
            Put_Line ("leaf: the entrance's foot " & Img (D.Foot.X, 3) & " " & Img (D.Foot.Y, 3) & " " & Img (D.Foot.Z, 2)
                      & ", along " & Img (D.Along.X, 0) & " " & Img (D.Along.Y, 0) & ", inward " & Img (D.Inward.X, 0)
                      & " " & Img (D.Inward.Y, 0) & ", " & Img (D.Width, 2) & " m by " & Img (D.Height, 2)
                      & " m; hung at " & Img (Float (Hours), 2) & " h (its zone "
                      & (if Built_H < 0.0 then "not yet built" else "built at " & Img (Float (Built_H), 2) & " h")
                      & "); inward of it " & Stable_Part_At (Mid.X + D.Inward.X * 0.5, Mid.Y + D.Inward.Y * 0.5)'Image
                      & ", outward " & Stable_Part_At (Mid.X - D.Inward.X * 0.5, Mid.Y - D.Inward.Y * 0.5)'Image
                      & "; 1 m past its foot, away from its other jamb, "
                      & Stable_Part_At (D.Foot.X - D.Along.X - D.Inward.X * 0.5, D.Foot.Y - D.Along.Y - D.Inward.Y * 0.5)'Image
                      & "; 1 m past its other jamb "
                      & Stable_Part_At (D.Foot.X + D.Along.X * (D.Width + 1.0) - D.Inward.X * 0.5,
                                        D.Foot.Y + D.Along.Y * (D.Width + 1.0) - D.Inward.Y * 0.5)'Image);
         end if;
         Hung_T := Hung_T + 1;
         for I in 1 .. Members loop
            if not Dead (I) then
               Np := Np + 1;
               People (Np) := Where (I);
            end if;
         end loop;
         for K in 1 .. Horse_Count loop
            declare
               H : constant Horse_View := Horse (K);
               F : constant Vec3 := (Cos (H.Turn), Sin (H.Turn), 0.0);
               Across : Boolean := False;
            begin
               if H.Here and then abs (H.At_P.Z - Mid.Z) < Castle.Doors.Reach_Z_M then
                  Bodies (K) := (A => H.At_P - F * 0.775, B => H.At_P + F * 0.775, Head => H.At_P + F * 1.375, On => True);
                  if Castle.Doors.Horse_Opens (H.In_Hand, Stable_Part_At (H.At_P.X, H.At_P.Y)) then
                     Nh := Nh + 1;
                     Horses (Nh) := H.At_P;
                  end if;
                  Across := Castle.Doors.Clear_Of (Shut, Bodies (K).A, Bodies (K).B) = 0.0;
                  if Across and then not Was_Across (K) then
                     if H.Led_By = 0 then
                        Passes_Alone := Passes_Alone + 1;
                     elsif F.X * D.Inward.X + F.Y * D.Inward.Y > 0.0 then
                        Passes_In := Passes_In + 1;
                     else
                        Passes_Out := Passes_Out + 1;
                     end if;
                     if Listed < 12 then
                        Listed := Listed + 1;
                        Put_Line ("leaf: horse" & K'Image & " in the entrance at " & Img (Float (Hours), 2) & " h (second"
                                  & Clock_S'Image & " of the run), "
                                  & (if H.Led_By > 0 then "led by " & Name_Of (H.Led_By) else "alone") & ", going "
                                  & (if F.X * D.Inward.X + F.Y * D.Inward.Y > 0.0 then "in" else "out"));
                     end if;
                  end if;
               end if;
               Was_Across (K) := Across;
            end;
         end loop;
         declare
            By_Band  : constant Boolean := Castle.Doors.Wanted (D, People (1 .. Np), Horses (1 .. 0));
            By_Horse : constant Boolean := Castle.Doors.Wanted (D, People (1 .. 0), Horses (1 .. Nh));
         begin
            --  (the first times it is opened once the stable stands, and for whom: for finding the moment again)
            if (By_Band or else By_Horse) and then Rule.Open = 0.0 and then Opened_N < 8 and then Built_H >= 0.0 then
               Opened_N := Opened_N + 1;
               declare
                  Who : Natural := 0;
               begin
                  for I in 1 .. Members loop
                     if not Dead (I) and then Castle.Doors.Wanted (D, [Where (I)], Horses (1 .. 0)) then
                        Who := I;
                     end if;
                  end loop;
                  Put_Line ("leaf: opened at " & Img (Float (Hours), 2) & " h (second" & Clock_S'Image & " of the run) for "
                            & (if Who > 0 then Name_Of (Who) & ", " & Status (Who) else "a horse"));
               end;
            end if;
            Count (Rule, By_Band or else By_Horse);
            Count (Band_Only, By_Band);
            if By_Horse and then not By_Band then
               Horse_Alone_T := Horse_Alone_T + 1;
            end if;
         end;
         if (for some A of Was_Across => A) then
            Across_T := Across_T + 1;
            Least_Open := Float'Min (Least_Open, Rule.Open);
         end if;
      end Tick;

      function M (F : Float) return String is (if F > 1.0e6 then "-" else Img (F, 2) & " m");

      procedure Report is
      begin
         if not Was_Hung then
            Put_Line ("leaf: no leaf was ever hung (no stable with stalls whose entrance's jambs and lintel are laid)");
            return;
         end if;
         Put_Line ("leaf: (this run was stepped a twentieth of a second at a time: it is not the run without --leaf-stats)");
         Put_Line ("leaf: steps it hung:" & Hung_T'Image & " (a twentieth of a colony second each; then not hung again in"
                   & Unhung_T'Image & "); a horse came through its doorway led in" & Passes_In'Image & " times, led out"
                   & Passes_Out'Image & ", alone" & Passes_Alone'Image & "; steps with a horse's length across the doorway's"
                   & " line:" & Across_T'Image & ", the leaf then open at the least " & Img (Least_Open, 2) & " of its swing");
         Put_Line ("leaf: as built (the band within " & Img (Float (Castle.Doors.Near_M), 1) & " m, or a horse led or in the"
                   & " yard or the building within " & Img (Float (Castle.Doors.Horse_Near_M), 1) & " m): open or moving"
                   & Rule.Moving'Image & " steps (" & Horse_Alone_T'Image & " of them wanted by a horse alone); in a horse"
                   & Rule.In_Horse'Image & ", in a horse or its head" & Rule.In_Head'Image & ", in one of the band"
                   & Rule.In_Band'Image & "; the nearest a horse or its head came to it, open or moving, " & M (Rule.Horse_M));
         Put_Line ("leaf: with the band alone opening it (the hovels' rule): open or moving" & Band_Only.Moving'Image
                   & " steps; in a horse" & Band_Only.In_Horse'Image & ", in a horse or its head" & Band_Only.In_Head'Image
                   & ", in one of the band" & Band_Only.In_Band'Image);
      end Report;
   end Leaf;
   --  What stands on the paths (a measure of 2026-11-27, John's "we need to clear the obstacles that
   --  intersect with the paths"; it reads and changes nothing):
   --  --strip-census: at the end (and with --strip-hours H every H game hours), every block column of every
   --  path's strip (its middle within half Path_Width_M of a stretch; counted once, for the first stretch
   --  that has it), by what stands on it.  --strip-list N: the first N that are neither laid nor a zone's.
   --  --obstacle-scan X Y R: at the end, the boulders (by their block columns that touch) and the trees
   --  standing within R metres of X Y.
   Strip_Census  : Boolean := False;
   Strip_Every_S : Natural := 0;
   Strip_List    : Natural := 0;
   Obst_R        : Float := 0.0;
   Obst_X, Obst_Y : Float := 0.0;
   type Strip_Kind is
     (Laid, Laid_Bush, Laid_Bough, Laid_Wet, To_Lay, To_Lay_Bush, To_Lay_Wet, Boulder_High, Boulder_Low, Boulder_Flush,
      Tree_Trunk, Tree_Stump, Under_Bough, Rock_Top, Off_Line, Stone_Laid, Built_On, No_Ground, Zoned);
   function Strip_Said (K : Strip_Kind) return String is
     (case K is
         when Laid          => "laid (footpath on top)",
         when Laid_Bush     => "laid, a bush standing on it",
         when Laid_Bough    => "laid, leaves or a bough within 2 m over it",
         when Laid_Wet      => "laid, under water",
         when To_Lay        => "earth still to lay",
         when To_Lay_Bush   => "earth still to lay, a bush on it",
         when To_Lay_Wet    => "earth still to lay, under water",
         when Boulder_High  => "boulder, 3 blocks or more over the ground beside it",
         when Boulder_Low   => "boulder, 1 or 2 blocks over the ground beside it",
         when Boulder_Flush => "boulder, level with the ground beside it or under it",
         when Tree_Trunk    => "a standing tree's trunk",
         when Tree_Stump    => "a stump",
         when Under_Bough   => "under a bough within 2 m (the ground under it not read)",
         when Rock_Top      => "rock or ore on top",
         when Off_Line      => "ground further off the line than a metre of path is looked for",
         when Stone_Laid    => "stone laid (a step, a wall)",
         when Built_On      => "something built",
         when No_Ground     => "no ground found",
         when Zoned         => "a zone's ground (never laid)");

   function Mat_At (X, Y, Z : Integer) return Material is (Castle.World_Blocks.Block_At (X, Y, Z).Mat);
   function Land_Top (X, Y, Near : Integer) return Integer is
   begin
      for Z in reverse Near - 40 .. Near + 40 loop
         if Is_Land (Mat_At (X, Y, Z)) then
            return Z;
         end if;
      end loop;
      return Integer'First;
   end Land_Top;
   --  how far a boulder's top at (X, Y, Top) stands over the nearest land that is no boulder
   function Boulder_Rise (X, Y, Top : Integer) return Integer is
   begin
      for R in 1 .. 16 loop
         declare
            Best : Integer := Integer'First;
         begin
            for Dx in -R .. R loop
               for Dy in -R .. R loop
                  if abs Dx = R or else abs Dy = R then
                     declare
                        T : constant Integer := Land_Top (X + Dx, Y + Dy, Top);
                     begin
                        if T /= Integer'First and then Mat_At (X + Dx, Y + Dy, T) /= Boulder
                          and then Mat_At (X + Dx, Y + Dy, T + 1) not in Trunk
                        then
                           Best := Integer'Max (Best, T);
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
            if Best /= Integer'First then
               return Top - Best;
            end if;
         end;
      end loop;
      return 0;
   end Boulder_Rise;

   procedure Put_Strips (Said : String) is
      use Castle.Colony;
      Half : constant Float := Path_Width_M / 2.0;
      N    : array (Strip_Kind) of Natural := [others => 0];
      All_N, Stretch_N : Natural := 0;
      Listed : Natural := 0;
      Rock_Over, Rock_All : Natural := 0;   --  blocks of boulder in the strips' columns: over each one's lowest, and all
      --  (the skeptic's measure: how far each boulder column's lowest block of boulder lies under the top row of
      --  the nearest land that is no boulder (Base), and under the row of ground the line itself is planned on)
      Over_Base, At_Or_Under_Base : Natural := 0;
      Depth_Base : array (-3 .. 8) of Natural := [others => 0];    --  Base - lowest boulder row, clamped
      Depth_Line : array (-3 .. 8) of Natural := [others => 0];    --  (line's ground row) - lowest boulder row
      Rise_Line  : array (-3 .. 12) of Natural := [others => 0];   --  boulder's top row - (line's ground row)
      function Fl (M : Float) return Integer is (Integer (Float'Floor (M * 4.0)));
      function Dist (Px, Py : Float; A, C : Vec3; T : out Float) return Float is
         Dx : constant Float := C.X - A.X;
         Dy : constant Float := C.Y - A.Y;
         L2 : constant Float := Dx * Dx + Dy * Dy;
      begin
         T := (if L2 > 0.0 then Float'Max (0.0, Float'Min (1.0, ((Px - A.X) * Dx + (Py - A.Y) * Dy) / L2)) else 0.0);
         return Ada.Numerics.Elementary_Functions.Sqrt ((Px - (A.X + Dx * T)) ** 2 + (Py - (A.Y + Dy * T)) ** 2);
      end Dist;
      function Kind_Of (X, Y, Zl : Integer) return Strip_Kind is
         Xm : constant Float := (Float (X) + 0.5) * 0.25;
         Ym : constant Float := (Float (Y) + 0.5) * 0.25;
         Gr : Integer := -1;
      begin
         if Zone_On (Xm, Ym) /= 0 then
            return Zoned;
         end if;
         --  (as Castle.Colony.Ground_Row reads it)
         for Z in reverse Integer'Max (1, Zl - 16) .. Zl + 8 loop
            if Class_Of (Mat_At (X, Y, Z)) = Solid and then Class_Of (Mat_At (X, Y, Z + 1)) /= Solid then
               Gr := Z;
               exit;
            end if;
         end loop;
         if Gr < 0 then
            if (for some Z in Zl - 2 .. Zl + 8 => Mat_At (X, Y, Z) in Trunk) then
               return Tree_Trunk;
            elsif Land_Top (X, Y, Zl) /= Integer'First then
               return Off_Line;
            end if;
            return No_Ground;
         end if;
         declare
            M  : constant Material := Mat_At (X, Y, Gr);
            Up : constant Material := Mat_At (X, Y, Gr + 1);
         begin
            if House_On (Xm, Ym) > 0 or else M in Plank | Shingle | Thatch | Daub then
               return Built_On;
            elsif M = Footpath then
               return (if Up = Water then Laid_Wet
                       elsif (for some Z in Gr + 1 .. Gr + Castle.Nav.Head_B + 1 => Mat_At (X, Y, Z) in Berry_Bush | Bare_Bush)
                       then Laid_Bush
                       elsif (for some Z in Gr + 1 .. Gr + Castle.Nav.Head_B + 1 =>
                                Mat_At (X, Y, Z) in Crown or else Mat_At (X, Y, Z) in Trunk)
                       then Laid_Bough
                       else Laid);
            elsif M in Grass | Dirt | Sand | Gravel | Clay | Placer_Gravel | Bog_Iron then
               return (if Up = Water then To_Lay_Wet elsif Up in Berry_Bush | Bare_Bush then To_Lay_Bush else To_Lay);
            elsif M = Boulder then
               declare
                  Rise : constant Integer := Boulder_Rise (X, Y, Gr);
                  Zb   : Integer := Gr;
               begin
                  while Zb > Gr - 40 and then Mat_At (X, Y, Zb - 1) = Boulder loop
                     Zb := Zb - 1;
                  end loop;
                  Rock_Over := Rock_Over + (Gr - Zb);
                  Rock_All := Rock_All + (Gr - Zb + 1);
                  declare
                     Base : constant Integer := Gr - Rise;
                     Ln   : constant Integer := Zl - 1;
                  begin
                     Over_Base := Over_Base + Integer'Max (0, Gr - Integer'Max (Base, Zb - 1));
                     At_Or_Under_Base := At_Or_Under_Base + Integer'Max (0, Integer'Min (Gr, Base) - Zb + 1);
                     Depth_Base (Integer'Max (-3, Integer'Min (8, Base - Zb))) :=
                       Depth_Base (Integer'Max (-3, Integer'Min (8, Base - Zb))) + 1;
                     Depth_Line (Integer'Max (-3, Integer'Min (8, Ln - Zb))) :=
                       Depth_Line (Integer'Max (-3, Integer'Min (8, Ln - Zb))) + 1;
                     Rise_Line (Integer'Max (-3, Integer'Min (12, Gr - Ln))) :=
                       Rise_Line (Integer'Max (-3, Integer'Min (12, Gr - Ln))) + 1;
                  end;
                  return (if Rise >= 3 then Boulder_High elsif Rise >= 1 then Boulder_Low else Boulder_Flush);
               end;
            elsif M in Trunk then
               declare
                  Z : Integer := Gr;
               begin
                  while Z > Gr - 60 and then Mat_At (X, Y, Z) in Trunk loop
                     Z := Z - 1;
                  end loop;
                  if Class_Of (Mat_At (X, Y, Z)) = Solid then
                     return (if Gr - Z <= 4 then Tree_Stump else Tree_Trunk);
                  end if;
                  return Under_Bough;
               end;
            elsif M = Fieldstone then
               return Stone_Laid;
            else
               return Rock_Top;
            end if;
         end;
      end Kind_Of;
   begin
      for K in 1 .. Castle.Colony.Path_Count loop
         declare
            A : constant Vec3 := Path_End (K, False);
            C : constant Vec3 := Path_End (K, True);
            Here : array (Strip_Kind) of Natural := [others => 0];
            Any  : Boolean := False;
         begin
            Stretch_N := Stretch_N + 1;
            for X in Fl (Float'Min (A.X, C.X) - Half) .. Fl (Float'Max (A.X, C.X) + Half) loop
               for Y in Fl (Float'Min (A.Y, C.Y) - Half) .. Fl (Float'Max (A.Y, C.Y) + Half) loop
                  declare
                     Xm : constant Float := (Float (X) + 0.5) * 0.25;
                     Ym : constant Float := (Float (Y) + 0.5) * 0.25;
                     T, T2 : Float;
                     Mine : Boolean;
                  begin
                     if Dist (Xm, Ym, A, C, T) <= Half then
                        Mine := True;
                        for J in 1 .. K - 1 loop
                           if Dist (Xm, Ym, Path_End (J, False), Path_End (J, True), T2) <= Half then
                              Mine := False;
                              exit;
                           end if;
                        end loop;
                        if Mine then
                           declare
                              Kd : constant Strip_Kind := Kind_Of (X, Y, Fl (A.Z + (C.Z - A.Z) * T));
                           begin
                              N (Kd) := N (Kd) + 1;
                              Here (Kd) := Here (Kd) + 1;
                              All_N := All_N + 1;
                              if Kd not in Laid | Zoned | Stone_Laid then
                                 Any := True;
                                 if Listed < Strip_List and then Kd not in To_Lay then
                                    Listed := Listed + 1;
                                    Put_Line ("  strip column " & Img (Xm, 3) & " " & Img (Ym, 3) & " (stretch" & K'Image
                                              & "): " & Strip_Said (Kd));
                                 end if;
                              end if;
                           end;
                        end if;
                     end if;
                  end;
               end loop;
            end loop;
            if Strip_List > 0 and then Any then
               declare
                  L : Unbounded_String;
               begin
                  for Kd in Strip_Kind loop
                     if Here (Kd) > 0 and then Kd /= Zoned then
                        Append (L, Here (Kd)'Image & " " & Strip_Kind'Image (Kd) & ";");
                     end if;
                  end loop;
                  Put_Line ("  stretch" & K'Image & " from " & Img (A.X, 2) & " " & Img (A.Y, 2) & " to " & Img (C.X, 2)
                            & " " & Img (C.Y, 2) & ":" & To_String (L));
               end;
            end if;
         end;
      end loop;
      Put_Line ("strips " & Said & ":" & All_N'Image & " block columns on the strips of" & Stretch_N'Image
                & " stretches (" & Natural'Image (All_N - N (Zoned)) & " not a zone's;"
                & Natural'Image (Paths_To_Lay) & " metres counted as still to lay;" & Natural'Image (Path_Rocks_Left)
                & " stretches with stone to prise off them," & Natural'Image (Path_Trees_Left) & " with a tree to take out)");
      for Kd in Strip_Kind loop
         if N (Kd) > 0 then
            Put_Line ("  strips " & Said & ":" & N (Kd)'Image & " " & Strip_Said (Kd));
         end if;
      end loop;
      if Rock_All > 0 then
         Put_Line ("  depth " & Said & ":" & Over_Base'Image & " blocks of boulder over the top row of the land beside,"
                   & At_Or_Under_Base'Image & " at or under it");
         for D in Depth_Base'Range loop
            if Depth_Base (D) > 0 or else Depth_Line (D) > 0 then
               Put_Line ("  depth " & Said & ": lowest block of boulder" & D'Image & " rows under the land beside's top row:"
                         & Depth_Base (D)'Image & " columns; under the line's ground row:" & Depth_Line (D)'Image & " columns");
            end if;
         end loop;
         for D in Rise_Line'Range loop
            if Rise_Line (D) > 0 then
               Put_Line ("  depth " & Said & ": boulder's top" & D'Image & " rows over the line's ground row:"
                         & Rise_Line (D)'Image & " columns");
            end if;
         end loop;
         Put_Line ("  strips " & Said & ":" & Rock_All'Image & " blocks of boulder in those columns," & Rock_Over'Image
                   & " of them over the lowest block of boulder of their column");
      end if;
   end Put_Strips;

   procedure Put_Obstacles is
      use Castle.Colony;
      Bx0 : constant Integer := Integer (Float'Floor ((Obst_X - Obst_R) * 4.0));
      By0 : constant Integer := Integer (Float'Floor ((Obst_Y - Obst_R) * 4.0));
      W   : constant Integer := Integer (Obst_R * 8.0);
      Zm  : constant Integer := Integer (Castle.Nav.Surface_Z (Obst_X, Obst_Y) * 4.0);
      type Grid is array (0 .. W, 0 .. W) of Integer;
      type Grid_Access is access Grid;
      Top  : constant Grid_Access := new Grid'(others => (others => Integer'First));   --  a boulder's top row there
      Seen : constant Grid_Access := new Grid'(others => (others => 0));
      Qx, Qy : array (1 .. 4096) of Integer;
   begin
      for I in 0 .. W loop
         for J in 0 .. W loop
            declare
               T : constant Integer := Land_Top (Bx0 + I, By0 + J, Zm);
            begin
               if T /= Integer'First and then Mat_At (Bx0 + I, By0 + J, T) = Boulder then
                  Top (I, J) := T;
               end if;
            end;
         end loop;
      end loop;
      for I in 0 .. W loop
         for J in 0 .. W loop
            if Top (I, J) /= Integer'First and then Seen (I, J) = 0 then
               declare
                  Qn, At_Q : Natural := 1;
                  X0, X1 : Integer := I;
                  Y0, Y1 : Integer := J;
                  Hi : Integer := Integer'First;
                  Hx, Hy : Integer := 0;
                  procedure Look (A, B : Integer) is
                  begin
                     if A in 0 .. W and then B in 0 .. W and then Top (A, B) /= Integer'First and then Seen (A, B) = 0
                       and then Qn < Qx'Last
                     then
                        Seen (A, B) := 1;
                        Qn := Qn + 1;
                        Qx (Qn) := A;
                        Qy (Qn) := B;
                     end if;
                  end Look;
               begin
                  Seen (I, J) := 1;
                  Qx (1) := I;
                  Qy (1) := J;
                  At_Q := 0;
                  while At_Q < Qn loop
                     At_Q := At_Q + 1;
                     X0 := Integer'Min (X0, Qx (At_Q));
                     X1 := Integer'Max (X1, Qx (At_Q));
                     Y0 := Integer'Min (Y0, Qy (At_Q));
                     Y1 := Integer'Max (Y1, Qy (At_Q));
                     if Top (Qx (At_Q), Qy (At_Q)) > Hi then
                        Hi := Top (Qx (At_Q), Qy (At_Q));
                        Hx := Qx (At_Q);
                        Hy := Qy (At_Q);
                     end if;
                     Look (Qx (At_Q) - 1, Qy (At_Q));
                     Look (Qx (At_Q) + 1, Qy (At_Q));
                     Look (Qx (At_Q), Qy (At_Q) - 1);
                     Look (Qx (At_Q), Qy (At_Q) + 1);
                  end loop;
                  declare
                     Blocks : Natural := 0;       --  boulder blocks in those columns, all told
                  begin
                     for Q in 1 .. Qn loop
                        for Z in Top (Qx (Q), Qy (Q)) - 30 .. Top (Qx (Q), Qy (Q)) loop
                           if Mat_At (Bx0 + Qx (Q), By0 + Qy (Q), Z) = Boulder then
                              Blocks := Blocks + 1;
                           end if;
                        end loop;
                     end loop;
                     Put_Line ("boulder: block columns" & Qn'Image & ", from " & Img (Float (Bx0 + X0) * 0.25, 2) & " "
                               & Img (Float (By0 + Y0) * 0.25, 2) & " to " & Img (Float (Bx0 + X1 + 1) * 0.25, 2) & " "
                               & Img (Float (By0 + Y1 + 1) * 0.25, 2) & "; highest at " & Img ((Float (Bx0 + Hx) + 0.5) * 0.25, 3)
                               & " " & Img ((Float (By0 + Hy) + 0.5) * 0.25, 3) & ","
                               & Integer'Image (Boulder_Rise (Bx0 + Hx, By0 + Hy, Hi)) & " blocks over the ground beside it;"
                               & Blocks'Image & " blocks of boulder in them");
                  end;
               end;
            end if;
         end loop;
      end loop;
      for K in 1 .. Tree_Count loop
         declare
            P : constant Vec3 := Tree_Base (K);
            T : constant Tree_Info := Tree_At (K);
         begin
            if abs (P.X - Obst_X) <= Obst_R and then abs (P.Y - Obst_Y) <= Obst_R then
               Put_Line ("tree" & K'Image & ": " & T.Kind'Image & " at " & Img (P.X, 3) & " " & Img (P.Y, 3) & ", trunk"
                         & T.Trunk_W'Image & " blocks square," & T.Trunk_H'Image & " high"
                         & (if Tree_Down (K) then ", felled" else "")
                         & (if Mat_At (T.Bx, T.By, T.Bz + 1) in Trunk then "" else ", no trunk standing"));
            end if;
         end;
      end loop;
   end Put_Obstacles;

   --  An order given later in the run (--later), as the player gives it: through Castle.Actions.Perform.
   --  --path-stats: what was ordered against what was laid.  Every stretch of path, at the start,
   --  after a path ordered later and at the end: the block columns within its width by what each is
   --  to the path (Castle.Colony.Path_Class, the test the laying goes by), and its metres: with
   --  nothing laid (no column of it footpath or a zone's), with nothing that is or can be (none to
   --  lay either: the band will never lay it), short (some column of it never will be), to do (as
   --  the colony counts).  A letter a metre: = whole and laid, t whole with some to do, P and p the
   --  same but short, x nothing that is or can be.  A column at a joint of two stretches is counted
   --  in both.  It reads; nothing of the run moves by it.  (2026-11-27: his "pulling paths path
   --  terrain too steap that it wont draw on".)  After a path ordered later (--later H path ...) the
   --  stretches from that order's first on are counted apart too, there and at the end ("ORDERED
   --  LATER"): tools/path_sites.sh fails by that line.
   Path_Stats : Boolean := False;
   Later_Path_First : Natural := 0;       --  the first stretch a path ordered later was kept as (0: none ordered)
   procedure Put_Path_Stats (Tag : String; First : Positive := 1) is
      use Castle.Colony;
      type Counts is array (Path_Class) of Natural;
      All_C : Counts := [others => 0];
      All_W, All_M, All_Unlaid, All_Bare, All_Short, All_Todo : Natural := 0;
      function Classes (C : Counts) return String is
        (C (Col_Laid)'Image & " footpath," & C (Col_To_Lay)'Image & " to lay," & C (Col_Under_Water)'Image
         & " to lay under water," & C (Col_Zoned)'Image & " a zone's," & C (Col_Bare_Rock)'Image & " bare rock,"
         & C (Col_Standing)'Image & " a boulder or a trunk," & C (Col_Built)'Image & " built,"
         & C (Col_No_Ground)'Image & " no ground in the window," & C (Col_Deep_Water)'Image & " deep water");
   begin
      for K in First .. Castle.Colony.Path_Count loop
         declare
            C : Counts := [others => 0];
            W, Unlaid, Bare, Short, Todo : Natural := 0;
            A, Bq : Vec3;
            Wide, Lay, Done : array (1 .. 64) of Natural := [others => 0];
            Metres : Natural;
            L : Unbounded_String;
            procedure Each (X, Y, Zr, Metre : Integer; Class : Path_Class) is
               pragma Unreferenced (X, Y, Zr);
               M : constant Integer := Integer'Max (1, Integer'Min (64, Metre));
            begin
               C (Class) := C (Class) + 1;
               W := W + 1;
               Wide (M) := Wide (M) + 1;
               if Class in Col_To_Lay | Col_Under_Water then
                  Lay (M) := Lay (M) + 1;
               elsif Class in Col_Laid | Col_Zoned then
                  Done (M) := Done (M) + 1;
               end if;
            end Each;
         begin
            Path_Ends (K, A, Bq);
            Metres := Natural (Float'Ceiling (Ada.Numerics.Elementary_Functions.Sqrt ((A.X - Bq.X) ** 2 + (A.Y - Bq.Y) ** 2)));
            For_Path_Columns (K, Each'Access);
            for M in 1 .. Integer'Min (64, Metres) loop
               if Wide (M) > 0 then
                  if Path_Todo (K, M) then
                     Todo := Todo + 1;
                  end if;
                  if Done (M) = 0 then
                     Unlaid := Unlaid + 1;
                  end if;
                  if Lay (M) + Done (M) = 0 then
                     Bare := Bare + 1;
                     Append (L, 'x');
                  elsif Lay (M) + Done (M) < Wide (M) then
                     Short := Short + 1;
                     Append (L, (if Path_Todo (K, M) then 'p' else 'P'));
                  else
                     Append (L, (if Path_Todo (K, M) then 't' else '='));
                  end if;
               end if;
            end loop;
            Put_Line ("path-stats " & Tag & ": stretch" & K'Image & " (" & Img (A.X, 2) & " " & Img (A.Y, 2) & " "
                      & Img (A.Z, 2) & ") .. (" & Img (Bq.X, 2) & " " & Img (Bq.Y, 2) & " " & Img (Bq.Z, 2) & ")"
                      & Metres'Image & " m:" & W'Image & " columns in its width:" & Classes (C) & "; metres:"
                      & Unlaid'Image & " with nothing laid," & Bare'Image & " with nothing that is or can be,"
                      & Short'Image & " short," & Todo'Image & " to do  " & To_String (L));
            for Cl in Path_Class loop
               All_C (Cl) := All_C (Cl) + C (Cl);
            end loop;
            All_W := All_W + W;
            All_M := All_M + Metres;
            All_Unlaid := All_Unlaid + Unlaid;
            All_Bare := All_Bare + Bare;
            All_Short := All_Short + Short;
            All_Todo := All_Todo + Todo;
         end;
      end loop;
      Put_Line ("path-stats " & Tag & (if First = 1 then ": ALL" else ": ORDERED LATER")
                & Integer'Image (Castle.Colony.Path_Count - First + 1) & " stretches," & All_M'Image & " m:"
                & All_W'Image & " columns in their width:" & Classes (All_C) & "; metres:" & All_Unlaid'Image
                & " with nothing laid," & All_Bare'Image & " with nothing that is or can be," & All_Short'Image
                & " short," & All_Todo'Image & " to do");
   end Put_Path_Stats;

   procedure Give_Later (L : Later_Order) is
      use Castle.Actions;
      use Castle.Colony;
      function At_Ground (X, Y : Float) return Vec3 is ((X, Y, Castle.Nav.Surface_Z (X, Y)));
      R : Result;
      Flat_0 : Natural := 0;        --  (the stockpiles made one level before the order)
      Hour_Said : constant String := "later, after " & Img (Float (L.At_S) / 60.0, 1) & " h: ";
   begin
      case L.Kind is
         when Later_Pull =>
            declare
               Begun : constant Vec3 := At_Ground (L.V (1), L.V (2));
               To_P  : constant Vec3 := At_Ground (L.V (3), L.V (4));
               Rows  : constant Pull_Rows := Pull_Rows'Val (Natural (L.V (5)) mod 3);
               O     : constant Order := (What => Pull_Housing, By => The_Player, Begun => Begun, Pulled_To => To_P, Rows => Rows);
            begin
               Perform (O, R);
               Put_Line (Hour_Said
                         & (if not R.Done then "housing pull refused: " & Why_Not (O, R)
                            else "housing pulled: " & Img (Pull_Path_M, 2) & " m of path new,"
                                 & Natural'Image (Pull_Rows_Zoned) & " rows zoned, room for" & R.Count'Image
                                 & " hovels" & (if Housing_Joined > 0 then ", joined to housing that was there" else "")
                                 & (if Pull_Gave_Way > 0
                                    then ";" & Natural'Image (Pull_Gave_Way) & " block columns of housing gave way under it"
                                    else "")));
            end;
         when Later_Road =>
            declare
               O : constant Order := (What => Lay_Road, By => The_Player, From => At_Ground (L.V (1), L.V (2)),
                                      To => At_Ground (L.V (3), L.V (4)));
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if R.Count = 0 then "road refused: " & Why_Not (O, R)
                                      else "road planned:" & R.Count'Image & " blocks of footpath to lay, two paths side by side"));
               if R.Count > 0 and then R.Stopped /= Not_Stopped then
                  Put_Line (Hour_Said & "the road stops at " & Img (R.Reached.X, 2) & " " & Img (R.Reached.Y, 2)
                            & ", short of " & Img (L.V (3), 2) & " " & Img (L.V (4), 2) & ": "
                            & Path_Stop_Words (R.Stopped, None_Laid => False));
               end if;
            end;
         when Later_Path =>
            declare
               O : constant Order := (What => Lay_Path, By => The_Player, From => At_Ground (L.V (1), L.V (2)),
                                      To => At_Ground (L.V (3), L.V (4)));
               Paths_Were : constant Natural := Castle.Colony.Path_Count;
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if R.Count = 0 then "path refused: " & Why_Not (O, R)
                                      else "path planned:" & R.Count'Image & " blocks of footpath to lay"));
               if R.Count > 0 and then R.Stopped /= Not_Stopped then      --  (stopped short of the end asked: Path_Cut)
                  Put_Line (Hour_Said & "the path stops at " & Img (R.Reached.X, 2) & " " & Img (R.Reached.Y, 2)
                            & ", short of " & Img (L.V (3), 2) & " " & Img (L.V (4), 2) & ": "
                            & Path_Stop_Words (R.Stopped, None_Laid => False));
               end if;
               if Path_Stats then
                  if Later_Path_First = 0 and then R.Count > 0 then
                     Later_Path_First := Paths_Were + 1;
                  end if;
                  if Later_Path_First > 0 then
                     Put_Path_Stats ("after a later path", Later_Path_First);
                  end if;
               end if;
            end;
         when Later_Box =>
            declare
               O : constant Order := (What => Place_Stockpile, By => The_Player, Pile_At => At_Ground (L.V (1), L.V (2)),
                                      Pile_Way => Natural (L.V (3)) mod 8);
               --  (as the tool shows it before the click: its pathway round it, Set_Pile_Ring)
               Plan : constant Box_Plan := Plan_Box (Stockpile_Box, O.Pile_At, O.Pile_Way);
            begin
               Flat_0 := Castle.Colony.Piles_Flattened;
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "stockpile refused: " & Why_Not (O, R)
                                      else "stockpile put down:" & R.Count'Image & " places"
                                           & (if Plan.Ring_N > 0 or else Plan.Ring_Left > 0
                                              then "; its pathway round it:" & Plan.Ring_N'Image & " stretches, "
                                                   & Img (Plan.Ring_M, 2) & " m," & Plan.Ring_Left'Image & " parts left out"
                                              else "")));
               if Castle.Colony.Piles_Flattened > Flat_0 then
                  Put_Line (Hour_Said & "stockpile " & Castle.Colony.Last_Flat_Said);
               end if;
            end;
         when Later_Yard =>
            --  (the stockyard put down whole, as the player's tool puts it: --later H stockyard-box X Y WAY)
            declare
               Mid : constant Vec3 := At_Ground (L.V (1), L.V (2));
               N   : Natural;
            begin
               Place_Box (Stockyard_Box, Mid, Natural (L.V (3)) mod 8, N);
               Put_Line (Hour_Said & (if N = 0 then "stockyard refused: " & Box_Refusal
                                      else "stockyard put down:" & N'Image & " places"));
            end;
         when Later_Stable =>
            --  (the stable put down whole, as the player's tool puts it: --later H stable-box X Y WAY)
            declare
               O : constant Order := (What => Place_Stable, By => The_Player, Pile_At => At_Ground (L.V (1), L.V (2)),
                                      Pile_Way => Natural (L.V (3)) mod 8);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "stable refused: " & Why_Not (O, R)
                                      else "stable put down:" & R.Count'Image & " block columns of ground"));
            end;
         when Later_Unpath =>
            declare
               Before : constant Natural := Castle.Colony.Path_Count;
               O : constant Order := (What => Remove_Path, By => The_Player, Path_At => At_Ground (L.V (1), L.V (2)));
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "path not removed: " & Why_Not (O, R)
                                      else "path removed:" & R.Count'Image & " m," & Natural'Image (Before - Castle.Colony.Path_Count)
                                           & " of" & Before'Image & " stretches"));
            end;
         when Later_Remove =>
            declare
               O : constant Order := (What => Remove_Stockpile, By => The_Player, Pile => Natural (L.V (1)), Remove => True);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "stockpile not removed: " & Why_Not (O, R)
                                      elsif Natural (L.V (1)) <= Zone_Count and then Zone_At (Natural (L.V (1))).Kind = Stable_Zone
                                      then "stable" & Natural'Image (Natural (L.V (1))) & " is to go: the stable in use is now zone"
                                           & Castle.Colony.Stable'Image
                                      elsif Natural (L.V (1)) <= Zone_Count and then Zone_At (Natural (L.V (1))).Yard
                                      then "stockyard" & Natural'Image (Natural (L.V (1))) & " is to go: the stockyard in use is now zone"
                                           & Castle.Colony.Stockyard'Image
                                      else "stockpile" & Natural'Image (Natural (L.V (1))) & " is to go: its places closed,"
                                           & Zone_At (Natural (L.V (1))).Holds (Wood)'Image & " logs and"
                                           & Zone_At (Natural (L.V (1))).Holds (Straw)'Image & " sheaves among what lies on it"));
            end;
         when Later_Counsel =>
            for I in 1 .. Members loop
               if May_Ask_Counsel (I) then
                  Perform ((What => Ask_For_Counsel, By => The_Player, Whom => I, Job => Unassigned), R);
                  Put_Line (Hour_Said & Castle.Views.Counsel_Text);
                  return;
               end if;
            end loop;
            Put_Line (Hour_Said & "the priest is unavailable");
         when Later_Winter_Store =>
            Perform ((What => Set_Winter_Store, By => The_Player, Days => Natural (L.V (1))), R);
            Put_Line (Hour_Said & (if R.Done then "winter store" & Winter_Store'Image & " days" else "winter store refused"));
         when Later_Meat_Reserve =>
            Perform ((What => Set_Reserve, By => The_Player, Kind => Meat, Amount => Natural (L.V (1))), R);
            Put_Line (Hour_Said & (if R.Done then "meat reserve" & Reserve_Of (Meat)'Image else "meat reserve refused"));
         when Later_Reserve =>
            Perform ((What => Set_Reserve, By => The_Player, Kind => Wood, Amount => Natural (L.V (1))), R);
            Put_Line (Hour_Said & (if R.Done then "wood reserve" & Wood_Reserve'Image else "wood reserve refused"));
         when Later_Furniture =>
            Perform ((What => Stock_Furniture, By => The_Player, On => L.V (1) > 0.0), R);
            Put_Line (Hour_Said & (if not R.Done then "furniture reserve refused"
                                  elsif Furniture_Reserve then "keeping spare furniture"
                                  else "household orders only"));
         when Later_Craft =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order := (What => Designate_Craft, By => The_Player, District => Z, Crafts => L.V (3) = 0.0);
            begin
               Perform (O, R);
               Put_Line (Hour_Said
                         & (if not R.Done then "craft quarter refused: " & Why_Not (O, R)
                            elsif O.Crafts then "craft quarter designated: housing" & Z'Image
                            else "housing restored:" & Z'Image));
            end;
         when Later_Expand =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order :=
                 (What => More_Strips, By => The_Player, Farm => Z,
                  Survey_Limit => (Farm_Groups (Z) + 1) * Castle.Arable.Strips_Per_Group);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "farm expansion refused. " & Why_Not (O, R)
                                      else "farmstead" & Z'Image & " survey requested for up to" & R.Count'Image & " strips"));
            end;
         when Later_Length =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order := (What => Set_Strip_Length, By => The_Player, Strip_Farm => Z, Allow_Long => L.V (3) > 0.0);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "strip length refused. " & Why_Not (O, R)
                                      else "farmstead" & Z'Image & " new strips up to" & R.Count'Image & " m"));
            end;
         when Later_Apiary =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order := (What => Keep_Bees, By => The_Player, Grove => Z, Install => L.V (3) < 0.5);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "apiary refused. " & Why_Not (O, R)
                                      elsif O.Install then "apiary ordered at orchard" & Z'Image
                                      else "apiary lifted at orchard" & Z'Image));
            end;
         when Later_Granary =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order := (What => Raise_Granary, By => The_Player, Grain_Farm => Z, Raise_It => L.V (3) < 0.5);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "granary refused. " & Why_Not (O, R)
                                      elsif O.Raise_It then "granary ordered at farmstead" & Z'Image
                                      else "granary ordered down at farmstead" & Z'Image));
            end;
         when Later_Farm | Later_Orchard | Later_Lodge =>
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               Name : constant String := (case L.Kind is
                                            when Later_Lodge => "hunting lodge",
                                            when Later_Orchard => "orchard",
                                            when others => "farmstead");
               O : constant Order := (What => Designate_Stockpile, By => The_Player, Yard => Z,
                                      As_What => (if L.V (3) > 0.5 then No_Purpose
                                                  elsif L.Kind = Later_Lodge then Hunting_Lodge
                                                  elsif L.Kind = Later_Orchard then Orchard else Farmstead));
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then Name & " refused. " & Why_Not (O, R)
                                      elsif O.As_What = No_Purpose then "mixed storage at stockpile" & Z'Image
                                      else Name & " designated at stockpile" & Z'Image));
               if R.Done and then O.As_What = Hunting_Lodge then
                  declare
                     H : constant Castle.Hunting_Grounds.Report := Hunt_At (Z);
                  begin
                     Put_Line ("hunting ground:" & Z'Image & " " & H.Status'Image & " in reach" & H.In_Reach'Image
                               & " fawns" & H.Fawns'Image & " clearing" & H.Clearing'Image);
                  end;
               end if;
            end;
         when Later_Post =>
            declare
               X : constant Float := L.V (1);
               Y : constant Float := L.V (2);
               O : constant Order := (What => Staff_Lake_Hut, By => The_Player, Lake_At => (X, Y, 0.0),
                                      Lake_Lot => Zone_On (X, Y), Pause_Lake => L.V (3) > 0.5);
            begin
               Perform (O, R);
               Put_Line (Hour_Said
                         & (if not R.Done then "post refused: " & Why_Not (O, R)
                            elsif O.Pause_Lake then "hut paused at zone" & O.Lake_Lot'Image
                            else "hut reopened at zone" & O.Lake_Lot'Image));
            end;
         when Later_Hut =>
            declare
               X : constant Float := L.V (1);
               Y : constant Float := L.V (2);
               Undo : constant Boolean := L.V (4) > 0.5;
               Id : constant Natural := (if Undo then Zone_On (X, Y) else 0);
               O : constant Order := (What => Order_Fisher_Hut, By => The_Player, Hut_At => (X, Y, 0.0),
                                      Hut_Way => Way_Index (Integer (L.V (3)) mod 8), Cancel_Hut => Id);
            begin
               if Undo and then Id = 0 then
                  R := (Why => No_Such_Target, others => <>);
               else
                  Perform (O, R);
               end if;
               Put_Line (Hour_Said
                         & (if not R.Done then "hut refused: " & Why_Not (O, R)
                            elsif Undo then "hut withdrawn at zone" & R.Marked'Image
                            else "hut reserved at zone" & R.Marked'Image & " facing" & O.Hut_Way'Image
                              & " blocks" & Zone_At (R.Marked).Blocks'Image));
            end;
         when Later_Fishing =>
            declare
               X : constant Float := L.V (1);
               Y : constant Float := L.V (2);
               Undo : constant Boolean := L.V (3) > 0.5;
               Id : constant Natural := (if Undo then Fishing.At_Bank (X, Y) else 0);
               O : constant Order := (What => Mark_Fishing, By => The_Player, Bank_At => (X, Y, 0.0),
                                      Cancel_Bank => Id);
            begin
               if Undo and then Id = 0 then
                  R := (Why => No_Such_Target, others => <>);
               else
                  Perform (O, R);
               end if;
               Put_Line (Hour_Said
                         & (if not R.Done then "fishing refused: " & Why_Not (O, R)
                            elsif Undo then "fishing withdrawn at bank" & R.Marked'Image
                            else "fishing bank" & R.Marked'Image & " marked for" & R.Count'Image));
            end;
         when Later_Lumber =>
            --  (a stockpile designated a lumber yard, as its menu does it, or made one like any other again:
            --  --later H lumber-yard X Y, --later H no-lumber-yard X Y)
            declare
               Z : constant Natural := Zone_On (L.V (1), L.V (2));
               O : constant Order := (What => Designate_Stockpile, By => The_Player, Yard => Z,
                                      As_What => (if L.V (3) > 0.5 then No_Purpose else Lumber_Yard));
            begin
               Perform (O, R);
               Put_Line (Hour_Said
                         & (if not R.Done then "lumber yard refused: " & Why_Not (O, R)
                            elsif O.As_What = No_Purpose then "stockpile" & Z'Image & " is a lumber yard no more"
                            else "lumber yard designated: stockpile" & Z'Image & "," & Natural'Image (Trees_Beside (Z))
                                 & " trees standing within" & Integer'Image (Integer (Float'(Yard_Wood_M))) & " m of it"));
            end;
         when Later_Walls_Now =>
            declare
               Before : constant Natural := Castle.Colony.Pile_Walls_Left;
            begin
               Build_Pile_Walls_Now;
               Put_Line (Hour_Said & "every stockpile's walls laid on the spot (" & Img (Before)
                         & " blocks of them still to lay before)");
            end;
         when Later_Paths_Now =>
            Build_Paths_Now;
            Put_Line (Hour_Said & "every stretch of path planned laid on the spot");
         when Later_Ground_Now =>
            declare
               Before : constant Natural := Castle.Colony.Pile_Ground_Left;
            begin
               Castle.Colony.Make_Pile_Ground_Now;
               Put_Line (Hour_Said & "every stockpile's ground made level on the spot, by nobody (" & Img (Before)
                         & " block columns of it still to make before)");
            end;
         when Later_Strike =>
            Castle.Colony.Strike_Down (Positive (L.V (1)));
            Put_Line (Hour_Said & "struck down member" & Positive'Image (Positive (L.V (1))));
         when Later_Supply_Wood =>
            declare
               Placed : Natural;
            begin
               Castle.Colony.Supply (Castle.Colony.Wood, Natural (L.V (1)), Placed);
               Put_Line (Hour_Said & "logs put into stores" & Placed'Image);
            end;
         when Later_Stone_From =>
            Castle.Colony.Set_Stone_From (L.V (1));
            Put_Line (Hour_Said & "stone taken no nearer the stake than " & Img (L.V (1), 0) & " m from now on");
         when Later_Job =>
            declare
               O : constant Order := (What => Give_Job, By => The_Player, Whom => Natural (L.V (1)), Job => L.Job);
            begin
               Perform (O, R);
               Put_Line (Hour_Said & (if not R.Done then "job refused: " & Why_Not (O, R)
                                      else Name_Of (Natural (L.V (1))) & " is now " & Job_Name (L.Job)));
            end;
      end case;
      if Box_Stats then
         Put_Boxes ("after that order");
      end if;
      if Ring_Stats then
         Put_Rings ("after that order");
      end if;
      if Yard_Stats then
         Put_Yards ("after that order");
      end if;
      if Wall_Stats then
         Put_Walls ("after that order");
      end if;
   end Give_Later;

   I  : Positive := 1;
   T0 : constant Time := Clock;
begin
   --  The gate runs several maps at once. Keep an explicit --workers
   --  from a scenario (in particular the stress comparisons) authoritative.
   if Ada.Environment_Variables.Exists ("CASTLE_RUN_WORKERS") then
      Workers := Positive'Value (Ada.Environment_Variables.Value ("CASTLE_RUN_WORKERS"));
   end if;
   while I <= Argument_Count loop
      declare
         A : constant String := Argument (I);
      begin
         if Castle.Scenario.Parse (Scn, I) then
            null;
         elsif A = "--seed" then
            Seed := Castle.Hash.U64'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--day" then
            Day_Set := True;
            Start_Day := Float'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--time" then
            Start_Hour := Float'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--days" then
            Days := Float'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--log-hours" then
            Log_Hours := Float'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--who" then
            Who := True; I := I + 1;
         elsif A = "--floating" then
            Floating := True; I := I + 1;
         elsif A = "--workers" then
            Workers := Positive'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--raze" then
            Raze_K := Natural'Value (Argument (I + 1));
            Raze_At_S := Natural (Float'Value (Argument (I + 2)) * 60.0); I := I + 3;
         elsif A = "--later" then
            Later_N := Later_N + 1;
            --  Orders precede movement. A zero delay belongs before
            --  the first second, including on a freshly loaded game.
            Later (Later_N).At_S := Natural'Max (1, Natural (Float'Value (Argument (I + 1)) * 60.0));
            declare
               What : constant String := Argument (I + 2);
               N    : Natural := 0;
            begin
               if What = "housing-pull" then
                  Later (Later_N).Kind := Later_Pull; N := 5;
               elsif What = "path" then
                  Later (Later_N).Kind := Later_Path; N := 4;
               elsif What = "road" then
                  Later (Later_N).Kind := Later_Road; N := 4;
               elsif What = "strike-down" then
                  Later (Later_N).Kind := Later_Strike; N := 1;
               elsif What = "supply-wood" then
                  Later (Later_N).Kind := Later_Supply_Wood; N := 1;
               elsif What = "counsel" then
                  Later (Later_N).Kind := Later_Counsel; N := 0;
               elsif What = "winter-store" then
                  Later (Later_N).Kind := Later_Winter_Store; N := 1;
               elsif What = "meat-reserve" then
                  Later (Later_N).Kind := Later_Meat_Reserve; N := 1;
               elsif What = "wood-reserve" then
                  Later (Later_N).Kind := Later_Reserve; N := 1;
               elsif What = "spare-furniture" or else What = "no-spare-furniture" then
                  Later (Later_N).Kind := Later_Furniture; N := 0;
                  Later (Later_N).V (1) := (if What = "spare-furniture" then 1.0 else 0.0);
               elsif What = "craft-quarter" or else What = "no-craft-quarter" then
                  Later (Later_N).Kind := Later_Craft; N := 2;
                  Later (Later_N).V (3) := (if What = "no-craft-quarter" then 1.0 else 0.0);
               elsif What = "expand-farm" then
                  Later (Later_N).Kind := Later_Expand; N := 2;
               elsif What = "long-strips" or else What = "short-strips" then
                  Later (Later_N).Kind := Later_Length; N := 2;
                  Later (Later_N).V (3) := (if What = "long-strips" then 1.0 else 0.0);
               elsif What = "apiary" or else What = "no-apiary" then
                  Later (Later_N).Kind := Later_Apiary; N := 2;
                  Later (Later_N).V (3) := (if What = "no-apiary" then 1.0 else 0.0);
               elsif What = "granary" or else What = "no-granary" then
                  Later (Later_N).Kind := Later_Granary; N := 2;
                  Later (Later_N).V (3) := (if What = "no-granary" then 1.0 else 0.0);
               elsif What = "orchard" or else What = "no-orchard" then
                  Later (Later_N).Kind := Later_Orchard; N := 2;
                  Later (Later_N).V (3) := (if What = "no-orchard" then 1.0 else 0.0);
               elsif What = "hunting-lodge" or else What = "no-hunting-lodge" then
                  Later (Later_N).Kind := Later_Lodge; N := 2;
                  Later (Later_N).V (3) := (if What = "no-hunting-lodge" then 1.0 else 0.0);
               elsif What = "farmstead" or else What = "no-farmstead" then
                  Later (Later_N).Kind := Later_Farm; N := 2;
                  Later (Later_N).V (3) := (if What = "no-farmstead" then 1.0 else 0.0);
               elsif What = "pause-hut" or else What = "reopen-hut" then
                  Later (Later_N).Kind := Later_Post; N := 2;
                  Later (Later_N).V (3) := (if What = "pause-hut" then 1.0 else 0.0);
               elsif What = "fisher-hut" or else What = "no-fisher-hut" then
                  Later (Later_N).Kind := Later_Hut;
                  N := (if What = "fisher-hut" then 3 else 2);
                  Later (Later_N).V (4) := (if N = 2 then 1.0 else 0.0);
               elsif What = "fishing" or else What = "no-fishing" then
                  Later (Later_N).Kind := Later_Fishing; N := 2;
                  Later (Later_N).V (3) := (if What = "no-fishing" then 1.0 else 0.0);
               elsif What = "lumber-yard" or else What = "no-lumber-yard" then
                  Later (Later_N).Kind := Later_Lumber; N := 2;
                  Later (Later_N).V (3) := (if What = "no-lumber-yard" then 1.0 else 0.0);
               elsif What = "stockpile-box" then
                  Later (Later_N).Kind := Later_Box; N := 3;
               elsif What = "stockyard-box" then
                  Later (Later_N).Kind := Later_Yard; N := 3;
               elsif What = "stable-box" then
                  Later (Later_N).Kind := Later_Stable; N := 3;
               elsif What = "remove-stockpile" then
                  Later (Later_N).Kind := Later_Remove; N := 1;
               elsif What = "remove-path" then
                  Later (Later_N).Kind := Later_Unpath; N := 2;
               elsif What = "pile-walls-now" then
                  Later (Later_N).Kind := Later_Walls_Now; N := 0;
               elsif What = "paths-now" then
                  Later (Later_N).Kind := Later_Paths_Now; N := 0;
               elsif What = "pile-ground-now" then
                  Later (Later_N).Kind := Later_Ground_Now; N := 0;
               elsif What = "stone-from" then
                  Later (Later_N).Kind := Later_Stone_From; N := 1;
               elsif What = "job" then
                  Later (Later_N).Kind := Later_Job; N := 1;
                  Later (Later_N).Job := Castle.Colony.Job_Kind'Value (Argument (I + 4));
               else
                  Put_Line ("--later: no order " & What);
                  GNAT.OS_Lib.OS_Exit (2);
               end if;
               for K in 1 .. N loop
                  Later (Later_N).V (K) := Float'Value (Argument (I + 2 + K));
               end loop;
               I := I + 3 + N + (if What = "job" then 1 else 0);
            end;
         elsif A = "--load" then
            Load_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--expect" then
            Expect := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-gable" then
            Gable_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
            Wright_Stats := True;
         elsif A = "--save-climb" then
            Climb_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--cargo-stats" then
            Cargo_Stats := True; I := I + 1;
         elsif A = "--crock-stats" then
            Crock_Stats := True; I := I + 1;
         elsif A = "--stack-kind" then
            Stack_Kind := Castle.Colony.Item_Kind'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--save-corner-move" then
            Corner_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-foot-drop" then
            Foot_Drop_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-site-drop" then
            Site_Drop_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-stack-lift" then
            Stack_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-camp-meal" then
            Camp_Meal_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-crock" then
            Crock_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-hand-turn" or else A = "--save-hand-pull" then
            Want_Swing := A = "--save-hand-turn";
            Shaft_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save-local-cart" then
            Cart_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--save" then
            Save_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--deer-track" then
            Track_Path := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--walk-stats" then
            Walk_Stats := True; I := I + 1;
         elsif A = "--nav-stats" then
            Nav_Stats := True; I := I + 1;
         elsif A = "--path-stats" then
            Path_Stats := True; I := I + 1;
         elsif A = "--stair-stats" then
            Stair_Stats := True; I := I + 1;
         elsif A = "--site-map" then
            Site_Map := True; I := I + 1;
         elsif A = "--farm-totals" then
            Farm_Stats := True; I := I + 1;
         elsif A = "--pile-map" then
            Pile_Map := True; I := I + 1;
         elsif A = "--store-stats" then
            Store_Stats := True; I := I + 1;
         elsif A = "--tree-stats" then
            Tree_Stats := True; I := I + 1;
         elsif A = "--haul-stats" then
            Haul_Stats := True; I := I + 1;
         elsif A = "--feet-stats" then
            Feet_Stats := True; I := I + 1;
         elsif A = "--seam-stats" then
            Seam_Stats := True; I := I + 1;
            if I <= Argument_Count and then Argument (I)'Length > 0 and then Argument (I) (1) in '0' .. '9' then
               Seam_M := Float'Value (Argument (I)); I := I + 1;
            end if;
         elsif A = "--strip-census" then
            Strip_Census := True; I := I + 1;
         elsif A = "--strip-hours" then
            Strip_Census := True;
            Strip_Every_S := Natural (Float'Value (Argument (I + 1)) * 60.0); I := I + 2;
         elsif A = "--strip-list" then
            Strip_Census := True;
            Strip_List := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--obstacle-scan" then
            Obst_X := Float'Value (Argument (I + 1));
            Obst_Y := Float'Value (Argument (I + 2));
            Obst_R := Float'Value (Argument (I + 3)); I := I + 4;
         elsif A = "--seam-list" then
            Seam_Stats := True;
            Seam_List := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--seam-hours" then
            Seam_Stats := True;
            Seam_Every_S := Natural (Float'Value (Argument (I + 1)) * 60.0); I := I + 2;
         elsif A = "--ground-map" then
            Map_N := Map_N + 1;
            for K in 1 .. 4 loop
               Map_Boxes (Map_N) (K) := Float'Value (Argument (I + K));
            end loop;
            I := I + 5;
         elsif A = "--place-stats" then
            Place_Stats := True; I := I + 1;
         elsif A = "--flat-scan" then
            Flat_Scan := True; I := I + 1;
         elsif A = "--block-at" then
            if Block_N = Block_Samples'Last (1) then
               raise Constraint_Error with "too many --block-at samples";
            end if;
            Block_N := Block_N + 1;
            for D in 1 .. 3 loop
               Block_Samples (Block_N, D) := Integer'Value (Argument (I + D));
            end loop;
            I := I + 4;
         elsif A = "--column" then
            if Column_N < 16 then
               Column_N := Column_N + 1;
               Column_At (Column_N, 1) := Integer'Value (Argument (I + 1));
               Column_At (Column_N, 2) := Integer'Value (Argument (I + 2));
            end if;
            I := I + 3;
         elsif A = "--carcass-stats" then
            Carcass_Stats := True; I := I + 1;
         elsif A = "--builder-stats" then
            Builder_Stats := True; I := I + 1;
         elsif A = "--watch" then
            Watch_Who := Natural'Value (Argument (I + 1));
            Watch_S0 := Natural'Value (Argument (I + 2));
            Watch_S1 := Natural'Value (Argument (I + 3));
            I := I + 4;
         elsif A = "--hands-stats" then
            Hands_Stats := True; I := I + 1;
         elsif A = "--tool-stats" then
            Tool_Stats := True; I := I + 1;
         elsif A = "--timber-stats" then
            Timber_Stats := True; I := I + 1;
         elsif A = "--axe-stats" then
            Axe_Stats := True; I := I + 1;
         elsif A = "--tool-wear-rate" then
            Wear := Castle.Colony.Wear_Rate'Value (Argument (I + 1));
            Wear_Set := True; I := I + 2;
         elsif A = "--no-camp-choices" then
            Castle.Colony.Set_Camp_Choices (False); I := I + 1;
         elsif A = "--work-choices" then
            Choice_Stats := True; I := I + 1;
         elsif A = "--duty-stats" then
            Duty_Stats := True; I := I + 1;
         elsif A = "--no-stack-steps" then
            Castle.Colony.Set_Stack_Steps (False); I := I + 1;
         elsif A = "--no-site-drops" then
            Castle.Colony.Set_Site_Drops (False); I := I + 1;
         elsif A = "--no-hand-drops" then
            Castle.Colony.Set_Hand_Drops (False); I := I + 1;
         elsif A = "--no-site-detours" then
            Castle.Colony.Set_Site_Detours (False); I := I + 1;
         elsif A = "--no-cargo-steps" then
            Castle.Colony.Set_Cargo_Steps (False); I := I + 1;
         elsif A = "--no-crock-steps" then
            Castle.Colony.Set_Crock_Steps (False); I := I + 1;
         elsif A = "--no-wait-for-crock" then
            Castle.Colony.Set_Wait_For_Crock (False); I := I + 1;
         elsif A = "--no-clear-turns" then
            Castle.Colony.Set_Clear_Turns (False); I := I + 1;
         elsif A = "--no-forest-frontage" then
            Castle.Colony.Set_Forest_Frontage (False); I := I + 1;
         elsif A = "--no-gable-lifts" then
            Castle.Colony.Set_Gable_Lifts (False); I := I + 1;
         elsif A = "--no-frame-steps" then
            Castle.Colony.Set_Frame_Steps (False); I := I + 1;
         elsif A = "--no-ladder-returns" then
            Castle.Colony.Set_Ladder_Returns (False); I := I + 1;
         elsif A = "--no-idle-returns" then
            Castle.Colony.Set_Idle_Returns (False); I := I + 1;
         elsif A = "--no-ladder-logs" then
            Castle.Colony.Set_Ladder_Logs (False); I := I + 1;
         elsif A = "--no-ladder-handling" then
            Castle.Colony.Set_Ladder_Handling (False); I := I + 1;
         elsif A = "--no-scaffold-decks" then
            Castle.Colony.Set_Scaffold_Decks (False); I := I + 1;
         elsif A = "--no-scaffold-trips" then
            Castle.Colony.Set_Scaffold_Trips (False); I := I + 1;
         elsif A = "--no-climbing" then
            Castle.Colony.Set_Climbing (False); I := I + 1;
         elsif A = "--no-rack-delivery" then
            Castle.Colony.Set_Rack_Delivery (False); I := I + 1;
         elsif A = "--no-rack-orders" then
            Castle.Colony.Set_Rack_Orders (False); I := I + 1;
         elsif A = "--no-sickles" then
            Castle.Colony.Set_Sickles (False); I := I + 1;
         elsif A = "--no-site-tools" then
            Castle.Colony.Set_Site_Tools (False); I := I + 1;
         elsif A = "--no-task-tools" then
            Castle.Colony.Set_Task_Tools (False); I := I + 1;
         elsif A = "--no-tool-wear" then
            Wear := 0; Wear_Set := True; I := I + 1;
         elsif A = "--no-tool-making" then
            Castle.Colony.Set_Tool_Making (False);
            I := I + 1;
         elsif A = "--until-yard-wall" then
            Ring_Stats := True;
            Stop_At := At_Yard;
            I := I + 1;
         elsif A = "--until-pile-ground" or else A = "--until-pile-clearing" then
            Flat_Scan := True;
            Stop_At := (if A = "--until-pile-ground" then At_Ground else At_Trees);
            Box_Stats := Box_Stats or else Stop_At = At_Trees;
            I := I + 1;
         elsif A = "--until-pile-wall" then
            Wall_Stats := True;
            Stop_At := At_Pile;
            I := I + 1;
         elsif A = "--until-stable-wall" then
            Stop_At := At_Stable;
            I := I + 1;
         elsif A = "--hearth-stats" then
            Hearth_Stats := True;
            I := I + 1;
         elsif A = "--save-hearth" then
            Hearth_Stats := True;
            Hearth_Path := To_Unbounded_String (Argument (I + 1));
            I := I + 2;
         elsif A = "--early-stats" then
            Early_Stats := True;
            I := I + 1;
         elsif A = "--save-early" then
            Early_Stats := True;
            Early_Path := To_Unbounded_String (Argument (I + 1));
            I := I + 2;
         elsif A = "--dressing-stats" then
            Dressing_Stats := True;
            I := I + 1;
         elsif A = "--save-dressing" then
            Dressing_Stats := True;
            Dressing_Path := To_Unbounded_String (Argument (I + 1));
            I := I + 2;
         elsif A = "--pallet-stats" or else A = "--pallet-ticks" then
            Pallet_Stats := True;
            Pallet_Ticks := Pallet_Ticks or else A = "--pallet-ticks";
            I := I + 1;
         elsif A = "--save-pallet" then
            Pallet_Stats := True;
            Pallet_Path := To_Unbounded_String (Argument (I + 1));
            I := I + 2;
         elsif A = "--hive-stats" then
            Hive_Stats := True;
            I := I + 1;
         elsif A = "--granary-stats" or else A = "--granary-track" then
            Granaries.On := True;
            Granaries.Track := Granaries.Track or else A = "--granary-track";
            I := I + 1;
         elsif A = "--save-apiary" then
            Hive_Stats := True;
            Hive_Path := To_Unbounded_String (Argument (I + 1));
            I := I + 2;
         elsif A = "--until-wall-joint" then
            Wright_Stats := True;
            Until_Wall_Joint := True;
            I := I + 1;
         elsif A = "--wright-site" then
            Wright_Stats := True;
            Wright_Site := Positive'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--wright-stats" then
            Wright_Stats := True; I := I + 1;
         elsif A = "--builder-list" then
            Builder_Stats := True;
            Builder_List := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--builder-track" then
            Builder_Stats := True;
            Builder_Track := To_Unbounded_String (Argument (I + 1)); I := I + 2;
            Create (Builder_Track_F, Out_File, To_String (Builder_Track));
         elsif A = "--feet-air-list" then
            Feet_Stats := True;
            Feet_Air_List := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--leaf-stats" then
            Leaf_Stats := True; I := I + 1;
         elsif A = "--hunting-stats" then
            Hunting_Stats := True; I := I + 1;
         elsif A = "--fishing-stats" then
            Fishing_Stats := True; I := I + 1;
         elsif A = "--lake-walk" then
            Lake_Walk := True; I := I + 1;
         elsif A = "--caravan-stats" then
            Caravan_Stats := True; I := I + 1;
         elsif A = "--water-stats" then
            Water_Stats := True; I := I + 1;
         elsif A = "--tent-stats" then
            Tent_Stats := True; I := I + 1;
         elsif A = "--turn-stats" then
            Turn_Stats := True; I := I + 1;
         elsif A = "--stable-stats" then
            Stable_Stats_On := True; I := I + 1;
         elsif A = "--drawn-stats" then
            Drawn_Stats := True; I := I + 1;
         elsif A = "--verge-stats" then
            Verge_Stats := True; I := I + 1;
         elsif A = "--width-stats" then
            Width_Stats := True; I := I + 1;
         elsif A = "--join-stats" then
            Join_Stats := True; I := I + 1;
         elsif A = "--sheer-stats" then
            Sheer_Stats := True; I := I + 1;
         elsif A = "--edge-stats" then
            Edge_Stats := True; I := I + 1;
         elsif A = "--ring-stats" then
            Ring_Stats := True; I := I + 1;
         elsif A = "--wall-stats" then
            Wall_Stats := True; I := I + 1;
         elsif A = "--yard-stats" then
            Yard_Stats := True; I := I + 1;
         elsif A = "--yard-hours" then
            Yard_Stats := True; Yard_Hours := True; I := I + 1;
         elsif A = "--wood-map" then
            Wood_Map := True;
            for K in 1 .. 5 loop
               Wood_Box (K) := Float'Value (Argument (I + K));
            end loop;
            I := I + 6;
         elsif A = "--box-stats" then
            Box_Stats := True; I := I + 1;
         elsif A = "--level-stats" then
            Level_Stats := True; I := I + 1;
         elsif A = "--square-census" then
            Census_R := Float'Value (Argument (I + 1));
            Census_Step := Float'Value (Argument (I + 2));
            I := I + 3;
         elsif A = "--square-scan" then
            Scan_R := Float'Value (Argument (I + 1));
            Scan_Step := Float'Value (Argument (I + 2));
            I := I + 3;
         elsif A = "--arrival-scan" then
            Arrival_R := Float'Value (Argument (I + 1));
            Arrival_Step := Float'Value (Argument (I + 2));
            I := I + 3;
         elsif A = "--herd-scan" then
            Herd_R := Float'Value (Argument (I + 1));
            Herd_Step := Float'Value (Argument (I + 2));
            I := I + 3;
         elsif A = "--square-scan-list" then
            Scan_List := True; I := I + 1;
         elsif A = "--square-scan-odd" then
            Scan_Odd := True; I := I + 1;
         elsif A = "--square-pits" then
            Square_Pits := True; I := I + 1;
         elsif A = "--square-path" then
            Square_Path := True; I := I + 1;
         elsif A = "--walls-stage" then
            Walls_Stage := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--walls-between" then
            Walls_Between := True; I := I + 1;
         elsif A = "--paths-backward" then
            Paths_Backward := True; I := I + 1;
         elsif A = "--wall-map" then
            Wall_Map := True; I := I + 1;
         elsif A = "--yard-map" then
            Yard_Map := True; I := I + 1;
         elsif A = "--yard-now" then
            Yard_Now := True; I := I + 1;
         elsif A = "--yard-pits" then
            Yard_Pits_On := True; I := I + 1;
         elsif A = "--yard-built" then
            Yard_Built := True; I := I + 1;
         elsif A = "--yard-walls" then
            Yard_Walls_Census := True; I := I + 1;
         elsif A = "--yard-census" then
            Yard_Census := True; I := I + 1;
         elsif A = "--yard-census-corners" then
            Yard_Census := True; Yard_Census_M := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--walls-now" then
            Walls_Now := True; I := I + 1;
         elsif A = "--camp-now" then
            Camp_Now := True; I := I + 1;
         elsif A = "--work-stats" then
            Work_Stats := True; I := I + 1;
         elsif A = "--ground-stacks" then
            Ground_Stacks := Natural'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--mem" then
            Mem := True; I := I + 1;
         elsif A = "--full-summaries" then      --  each stack's ground summary kept whole, as it always was
            Castle.World_Blocks.Small_Summaries := False; I := I + 1;
         elsif A = "--whole-bricks" then        --  each fine brick written whole, as it always was
            Castle.Chunks.Small_Bricks := False; I := I + 1;
         elsif A = "--no-mesh" then
            Castle.Streaming.Build_Meshes := False; I := I + 1;
         elsif A = "--nav-log" then
            Nav_Log := To_Unbounded_String (Argument (I + 1)); I := I + 2;
         elsif A = "--try-cart" then
            Try_Cart := True;
            Cart_A := (Float'Value (Argument (I + 1)), Float'Value (Argument (I + 2)), Float'Value (Argument (I + 3)));
            Cart_B := (Float'Value (Argument (I + 4)), Float'Value (Argument (I + 5)), Float'Value (Argument (I + 6)));
            I := I + 7;
         elsif A = "--try-plan" then
            Try_Plan := True;
            Try_From := (Float'Value (Argument (I + 1)), Float'Value (Argument (I + 2)), Float'Value (Argument (I + 3)));
            Try_To := (Float'Value (Argument (I + 4)), Float'Value (Argument (I + 5)), Float'Value (Argument (I + 6)));
            Try_Wade := Natural'Value (Argument (I + 7));
            I := I + 8;
         elsif A = "--try-return" then
            Try_Return := True; I := I + 1;
         elsif A = "--try-budget" then
            Try_Budget := Positive'Value (Argument (I + 1)); I := I + 2;
         elsif A = "--try-within" then
            Try_Within := Castle.Nav.Within_M (Float'Value (Argument (I + 1)), Float'Value (Argument (I + 2)),
                                               Float'Value (Argument (I + 3)));
            I := I + 4;
         elsif A = "--try-refuse" then
            Try_Refuse := True; I := I + 1;
         elsif A = "--prove-dry" then           --  every dry way called out of reach searched for whole (slow)
            Castle.Nav.Prove_Dry := True; I := I + 1;
         elsif A = "--no-mending" then          --  every changed stack of the walking map read whole
            Castle.Nav.Mending := False; I := I + 1;
         elsif A = "--no-memos" then            --  every search for a source reads the ground again (and nothing of housing is kept)
            No_Memos := True; I := I + 1;
         else
            Put_Line ("colony_run: unknown option " & A);
            Set_Exit_Status (2);
            return;
         end if;
      end;
   end loop;

   if Load_Path /= Null_Unbounded_String then
      declare
         Err : Unbounded_String;
      begin
         Castle.Saves.Peek (To_String (Load_Path), Seed, Err);
         if Err /= Null_Unbounded_String then
            Put_Line ("load failed: " & To_String (Err));
            Set_Exit_Status (1);
            return;
         end if;
      end;
   end if;

   Castle.Worldgen.Create (Seed, W, Report => False);
   if Scn.World_Deer or else Load_Path /= Null_Unbounded_String then
      Castle.Herds.Open_World (W, Scn.World_Deer and not Scn.Deer_Scatter and not Scn.Herds_Anywhere);
   end if;
   Castle.Water.Set_Ground (Castle.World_Blocks.Ground'Access);
   Castle.Nav.Set_Source (Castle.World_Blocks.Ground'Access, Material_At'Unrestricted_Access,
                          Castle.World_Blocks.Ground_Version'Access,
                          Castle.World_Blocks.Changes_Since'Access);
   Castle.Colony.Set_World (Castle.World_Blocks.Block_At'Access, Colony_Write'Unrestricted_Access,
                            Castle.World_Blocks.Ground_Version'Access, Weather_Seed => Seed, Land => W);
   Castle.Colony.Set_Source_Memos (not No_Memos);
   Castle.Colony.Set_House_Memos (not No_Memos);
   Castle.Nav.Set_Spent_Memos (not No_Memos);
   Castle.Colony.Set_Trees (Colony_Tree'Unrestricted_Access, Colony_Tree_Shape'Unrestricted_Access);
   Castle.Streaming.Start (W, Workers);
   if Scn.Households and then not Day_Set then
      Start_Day := Castle.Colony.Retinue_Day;
   end if;
   Hours := Long_Float (Start_Day) * 24.0 + Long_Float (Start_Hour);

   if Load_Path /= Null_Unbounded_String then
      declare
         Err : Unbounded_String;
         S   : Castle.Saves.Snapshot;
         Ok  : Boolean := False;
      begin
         Castle.Saves.Load (To_String (Load_Path), S, Err);
         if Err = Null_Unbounded_String and then S.Colony /= null then
            Castle.Colony.Load (Castle.Colony.Bytes (S.Colony.all), Ok);
         end if;
         if not Ok or else not Castle.Colony.Has_Stake then
            Put_Line ("load failed: " & (if Err /= Null_Unbounded_String then To_String (Err)
                                         else "no colony in that save"));
            Castle.Streaming.Stop;
            Set_Exit_Status (1);
            return;
         end if;
         Hours := S.Clock;
         Climate := S.Climate;
         if Climate.T not in Hours - 30.0 * 24.0 .. Hours then
            Castle.Climate.Start (Climate, W.Seed, Hours);
         end if;
         Castle.World_Blocks.Note_All_Edited;
         Load_Ground (Castle.Colony.Stake.X, Castle.Colony.Stake.Y);
         Put_Line ("loaded " & To_String (Load_Path) & " (" & Img (Castle.Edits.Count) & " edits)");
         if Box_Stats then
            Put_Boxes ("as loaded");
         end if;
         if Wood_Map then
            Put_Wood_Map;
         end if;
         if Yard_Stats then
            Put_Yards ("as loaded");
         end if;
      end;
   elsif Scn.Stake then
      Castle.Climate.Start (Climate, W.Seed, Hours);
      Load_Ground (Scn.Stake_X, Scn.Stake_Y);
      if Census_R > 0.0 then
         Square_Census;
      end if;
      if Scan_R > 0.0 and then Yard_Census then
         Yard_Scan;
      elsif Scan_R > 0.0 then
         Square_Scan;
         Castle.Streaming.Stop;
         return;
      elsif Herd_R > 0.0 then
         Herd_Scan;
         Castle.Streaming.Stop;
         return;
      elsif Arrival_R > 0.0 then
         Arrival_Scan;
         Castle.Streaming.Stop;
         return;
      end if;
      Castle.Scenario.Apply (Scn, Seed);
      Rebuild_Dirty;
      if Path_Stats then
         Put_Path_Stats ("at the start");
      end if;
      if (Walls_Now or else Camp_Now) and then Castle.Colony.Camp_Is_Square then
         Castle.Colony.Build_Camp_Now;                --  (its camp, its paths and its walls from nowhere)
         if Walls_Between and then Walls_Now then
            Castle.Colony.Build_Paths_Now (Backward => Paths_Backward, Most => Half_Paths);
            if Walls_Stage /= 1 then
               Walls_Whole;
            end if;
         end if;
         if Walls_Stage = 0 then                      --  (--walls-stage 1, 2: left as it stood then, to be looked at)
            Castle.Colony.Build_Paths_Now (Backward => Paths_Backward);
            if Walls_Now then
               Walls_Whole;
            end if;
         end if;
         Rebuild_Dirty;
      end if;
      if Box_Stats then
         Put_Boxes ("at the start");
      end if;
      if Ring_Stats then
         Put_Rings ("at the start");
      end if;
      if Wood_Map then
         Put_Wood_Map;
      end if;
      if Yard_Stats then
         Put_Yards ("at the start");
      end if;
   else
      Put_Line ("colony_run: give it --stake X Y or --load FILE");
      Castle.Streaming.Stop;
      Set_Exit_Status (2);
      return;
   end if;
   --  Retain the exact 15-minute weather phase on a restart, even
   --  if the save was made in the middle of a weather step.
   Castle.Colony.Fishing.Set_Ice (Climate.Ice);
   Put_Line ("world" & Seed'Image & ", ground in, " & Img (Float (To_Duration (Clock - T0)), 1) & " s");
   if Mem then
      Put_Mem;
   end if;
   if Wear_Set then
      Castle.Colony.Set_Tool_Wear (Wear);
   end if;
   Castle.Scenario.Put_Report;
   if Farm_Stats then
      Farm_Totals.Observe;
      Farm_Totals.Report ("start");
   end if;

   declare
      Seconds : constant Natural := Natural (Days * 1_440.0);    --  a colony second is a game minute
      Initial_Work : constant Natural := Preparation_Left;
      Told    : array (1 .. Castle.Colony.Max_Members) of Boolean := [others => False];
      Logged  : Long_Float := -1.0;
      T1      : constant Time := Clock;
   begin
      if Hunting_Stats then
         Last_Shots := Castle.Colony.Shots;
         Observe_Hunt;
      end if;
      for I in 1 .. Castle.Colony.Members loop
         Told (I) := Castle.Colony.Dead (I);
      end loop;
      if Nav_Log /= Null_Unbounded_String then
         Create (Nav_Log_F, Out_File, To_String (Nav_Log));
         Castle.Nav.On_Spent (Log_Spent'Unrestricted_Access);
      end if;
      if Hands_Stats then
         for J in 1 .. Castle.Colony.Members loop
            Last_Owned (J) := Castle.Colony.Owned_Kit (J);
         end loop;
         Show_Hands (0);
      end if;
      if Timber_Stats then
         Show_Timber (0, Seconds = 0);
      end if;
      if Duty_Stats then
         Show_Duties (0);
      end if;
      if Axe_Stats then
         Show_Cuts (0);
      end if;
      if Wright_Stats then
         First_Stroke_Tick := Castle.Colony.Ticks;
         Check_Stroke;
         Show_Lifts (0);
         Show_Stroke (0);
      end if;
      if Early_Stats then
         Camp_Hauls.Observe;
      end if;
      if Dressing_Stats then
         Dressings.Observe;
      end if;
      if Pallet_Stats then
         Pallets.Observe;
      end if;
      for S in 1 .. Seconds loop
         Clock_S := S;
         Hours := Hours + 1.0 / 60.0;
         Clock_Now := Hours;
         Castle.Climate.Advance (Climate, W.Seed, Hours);
         Castle.Colony.Fishing.Set_Ice (Climate.Ice);
         for L of Later (1 .. Later_N) loop
            if S = L.At_S then
               Give_Later (L);
               Last_Ice := -1.0;   --  a new place can already be frozen
            end if;
         end loop;
         if Fishing_Stats then
            Observe_Ice;
         end if;
         if Castle.Colony.Yard_Fires_Built > Fires_Seen then
            Fires_Seen := Castle.Colony.Yard_Fires_Built;
            Put_Line ("after " & Img (Float (S) / 60.0, 1) & " h: a lumber yard's campfire stands, and burns ("
                      & Fires_Seen'Image & " built in this run)");
         end if;
         if Castle.Colony.Pile_Ground_Measures.Made > Grounds_Seen then
            Grounds_Seen := Castle.Colony.Pile_Ground_Measures.Made;
            Put_Line ("after " & Img (Float (S) / 60.0, 1) & " h: a stockpile's ground is made level by the band ("
                      & Castle.Colony.Pile_Ground_Measures.Columns'Image & " block columns and"
                      & Castle.Colony.Pile_Ground_Measures.Blocks'Image & " blocks in"
                      & Castle.Colony.Pile_Ground_Measures.Bouts'Image & " bouts so far in this run)");
         end if;
         if Castle.Colony.Stockpiles_Removed > Removed_Seen then
            Removed_Seen := Castle.Colony.Stockpiles_Removed;
            Put_Line ("after " & Img (Float (S) / 60.0, 1) & " h: a stockpile ordered removed is gone, the last thing carried off it ("
                      & Castle.Colony.Cell_Count'Image & " places in all now)");
         end if;
         if Raze_K > 0 and then S = Raze_At_S then
            if Raze_K <= Castle.Colony.House_Count then
               Castle.Colony.Mark_Hovel (Raze_K, True);
               Put_Line ("raze: house" & Raze_K'Image & " of" & Castle.Colony.House_Count'Image
                         & (if Castle.Colony.House_At (Raze_K).Marked then " marked for razing"
                            else " not marked: it is lived in, or a storehouse"));
            else
               Put_Line ("raze: there is no house" & Raze_K'Image);
            end if;
         end if;
         if Ground_R > Ground_Was or else Own_R > Own_Was then   --  the colony reaches further: that ground in first, as the game waits for it
            Load_Ground (Castle.Colony.Stake.X, Castle.Colony.Stake.Y);
            Wider := Wider + 1;
         end if;
         declare
            A0 : constant Time := Clock;
            Dt : Float;
         begin
            if Leaf_Stats or else Pallet_Ticks then   --  by twentieths, a separate run (see Leaf)
               for T in 1 .. Castle.Colony.Tick_Hz loop
                  Castle.Colony.Advance (Castle.Colony.Tick_S, Hours);
                  if Leaf_Stats then
                     Leaf.Tick;
                  end if;
                  Observe_Work;
               end loop;
            elsif Wright_Stats or else Hands_Stats or else Cargo_Stats or else Tent_Stats or else Water_Stats
              or else Hunting_Stats or else Fishing_Stats or else Caravan_Stats or else Farm_Stats or else Pallet_Stats or else Dressing_Stats or else Early_Stats
            then
               Castle.Colony.Advance (1.0, Hours, Observe_Work'Access);
            else
               Castle.Colony.Advance (1.0, Hours);
            end if;
            Dt := Float (To_Duration (Clock - A0));
            Step_Sum := Step_Sum + Long_Float (Dt);
            Step_Max := Float'Max (Step_Max, Dt);
            if Dt >= 0.010 then
               Step_Slow := Step_Slow + 1;
            end if;
         end;
         if S mod Rebuild_S = 0 then
            Rebuild_Dirty;
         end if;
         --  (a measure: two carts each in its horse's shafts with its leader's hands at the loads, a stockhand's
         --  cart being loaded or unloaded (Castle.Colony.Going_For), within Stand_Step_M - 1 of each other)
         if Castle.Colony.Cart_Count >= 2 then
            declare
               C1 : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (1);
               C2 : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (2);
               function Standing (C : Castle.Colony.Cart_View) return Boolean is
                 (C.Towed and then C.By > 0 and then Castle.Colony.Horse_In_Hand (C.By) = 0);
            begin
               if Standing (C1) and then Standing (C2)
                 and then Ada.Numerics.Elementary_Functions.Sqrt ((C1.At_P.X - C2.At_P.X) ** 2 + (C1.At_P.Y - C2.At_P.Y) ** 2)
                          < Castle.Colony.Stand_Step_M - 1.0
               then
                  Together_S := Together_S + 1;
               end if;
            end;
         end if;
         if Seam_Stats and then Seam_Every_S > 0 and then S mod Seam_Every_S = 0 and then Castle.Colony.Has_Stake then
            Put_Seams ("after" & Natural'Image (S / 60) & " h");      --  (nothing of the run moves by it)
         end if;
         if Strip_Census and then Strip_Every_S > 0 and then S mod Strip_Every_S = 0 and then Castle.Colony.Has_Stake then
            Put_Strips ("after" & Natural'Image (S / 60) & " h");
         end if;
         --  (a measure: when the square's walls were first counted as wanted, and when nothing was left)
         if Castle.Colony.Camp_Is_Square and then Castle.Colony.Walls_Left > 0 then
            if Walls_From < 0 then
               Walls_From := S;
               Walls_Most := Castle.Colony.Walls_Left;
            end if;
            Walls_Until := -1;
         elsif Walls_From >= 0 and then Walls_Until < 0 then
            Walls_Until := S;
         end if;
         --  (--walk-stats: the metres each walked this second, by where it then is: on a path's own ground,
         --  beside one, elsewhere)
         if Walk_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) then
                  declare
                     W : constant Vec3 := Castle.Colony.Where (I);
                     D : constant Float :=
                       Ada.Numerics.Elementary_Functions.Sqrt ((W.X - Walk_Was (I).X) ** 2 + (W.Y - Walk_Was (I).Y) ** 2);
                  begin
                     if Walk_Seen (I) and then D >= 0.5 and then D < 5.0 then
                        if Castle.Colony.On_Path (W.X, W.Y) then
                           Walk_On_M := Walk_On_M + Long_Float (D);
                        elsif Castle.Colony.Near_Path (W.X, W.Y, Walk_Beside_M) then
                           Walk_Beside := Walk_Beside + Long_Float (D);
                        else
                           Walk_Else := Walk_Else + Long_Float (D);
                        end if;
                     end if;
                     Walk_Was (I) := W;
                     Walk_Seen (I) := True;
                  end;
               end if;
            end loop;
         end if;
         if Feet_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) then
                  declare
                     W  : constant Vec3 := Castle.Colony.Where (I);
                     Fl : Castle.Nav.Floor_List;
                     Fn : Natural;
                     Off : Float := Float'Last;
                  begin
                     Castle.Nav.Floors_At (Integer (Float'Floor (W.X * 2.0)), Integer (Float'Floor (W.Y * 2.0)), Fn, Fl);
                     for K in 1 .. Fn loop
                        Off := Float'Min (Off, abs (W.Z - Float (Fl (K).Z) * 0.25));
                     end loop;
                     if Fn = 0 then
                        Off := 0.0;
                     end if;
                     Feet_Seen := Feet_Seen + 1;
                     if Off > 0.5 + 0.01 then
                        Feet_Over_Step := Feet_Over_Step + 1;
                        if Feet_Over_Step <= 14 then
                           Put_Line ("feet: after" & S'Image & " s " & Castle.Colony.Name_Of (I) & " ("
                                     & Castle.Colony.Doing (I)'Image & ") at " & Img (W.X, 2) & ", " & Img (W.Y, 2)
                                     & ", its feet at " & Img (W.Z, 2) & " m, the floor there "
                                     & Img (W.Z + (if Fn > 0 and then W.Z > Float (Fl (1).Z) * 0.25 then -Off else Off), 2)
                                     & " m");
                        end if;
                     end if;
                     if Off > 0.25 + 0.01 then
                        Feet_Over_Block := Feet_Over_Block + 1;
                     end if;
                     if Off > Feet_Worst then
                        Feet_Worst := Off;
                        Feet_Worst_S := S;
                        Feet_Worst_I := I;
                        Feet_Worst_At := W;
                     end if;
                     --  (and against the blocks of its own column, which the walking map's cells of four
                     --  columns do not show: one standing still more than half a metre over the ground
                     --  under its own feet stands in the air; in a house or on a ladder it is let be)
                     declare
                        Bx : constant Integer := Integer (Float'Floor (W.X * 4.0));
                        By : constant Integer := Integer (Float'Floor (W.Y * 4.0));
                        Bz : constant Integer := Integer (Float'Floor ((W.Z + 0.05) * 4.0));
                        Under : Integer := -1;
                        Still : constant Boolean := I in Feet_Prev'Range and then Feet_Prev (I) = W;
                     begin
                        for Z in reverse Integer'Max (1, Bz - 16) .. Bz + 1 loop
                           if Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Z).Mat) in Castle.Blocks.Solid then
                              Under := Z;
                              exit;
                           end if;
                        end loop;
                        --  (more than a metre over it, moving or not: further than the drawn figure, which
                        --  finds its own ground, looks up for a way back onto what the colony stands it on)
                        if Under >= 0 and then W.Z - Float (Under + 1) * 0.25 > 1.0 + 0.01
                          and then Castle.Colony.House_On (W.X, W.Y) = 0
                        then
                           Feet_Deep := Feet_Deep + 1;
                           if Feet_Deep <= Feet_Air_List then
                              Put_Line ("deep in the air: after" & S'Image & " s " & Castle.Colony.Name_Of (I) & " ("
                                        & Castle.Colony.Status (I) & ") " & (if Still then "stands still" else "is moving")
                                        & " at " & Img (W.X, 2) & ", " & Img (W.Y, 2) & ", its feet at " & Img (W.Z, 2)
                                        & " m, the ground under them at " & Img (Float (Under + 1) * 0.25, 2) & " m");
                           end if;
                        end if;
                        if Still and then Under >= 0 and then W.Z - Float (Under + 1) * 0.25 > 0.5 + 0.01
                          and then Castle.Colony.House_On (W.X, W.Y) = 0
                        then
                           Feet_Air := Feet_Air + 1;
                           if Feet_Air <= Feet_Air_List then
                              Put_Line ("feet in the air: after" & S'Image & " s " & Castle.Colony.Name_Of (I) & " ("
                                        & Castle.Colony.Status (I) & ") stands still at " & Img (W.X, 2) & ", "
                                        & Img (W.Y, 2) & ", its feet at " & Img (W.Z, 2) & " m, the ground under them at "
                                        & Img (Float (Under + 1) * 0.25, 2) & " m");
                           end if;
                        end if;
                        if I in Feet_Prev'Range then
                           Feet_Prev (I) := W;
                        end if;
                     end;
                  end;
               end if;
            end loop;
         end if;
         if Carcass_Stats then
            declare
               use type Castle.Colony.Fresh_View;
               V : constant Castle.Colony.Fresh_View := Castle.Colony.Fresh_Meat;
            begin
               if V /= Last_Cuts then
                  Put_Line ("cuts:" & S'Image & " s stored" & V.Stored'Image & " carried" & V.Carried'Image
                            & " aboard" & V.Aboard'Image & " oldest tick" & V.Oldest_Tick'Image);
                  Put_Line ("rail:" & S'Image & " s fresh" & Natural'Image (V.Stored + V.Carried + V.Aboard)
                            & " lb of" & Castle.Colony.Hanging_Room'Image);
                  Last_Cuts := V;
               end if;
            end;
            for K in 1 .. Natural'Min (Carcass_Run'Last, Castle.Colony.Carcass_Count) loop
               declare
                  use Castle.Colony;
                  V : constant Carcass_View := Carcass_At (K);
                  Z : constant Natural := (if Carcass_Used (K) and then V.Lying then Zone_On (V.Centre.X, V.Centre.Y) else 0);
               begin
                  if not Carcass_Used (K) then
                     if Last_Holder (K) >= 0 then
                        Put_Line ("game:" & S'Image & " s deer" & K'Image & " butchered");
                        Last_Holder (K) := -1;
                     end if;
                  elsif Last_Holder (K) /= V.Holder then
                     Put_Line ("game:" & S'Image & " s deer" & K'Image & " " & V.Class'Image & " held by" & V.Holder'Image
                               & " at " & Img (V.Centre.X, 3) & " " & Img (V.Centre.Y, 3) & " " & Img (V.Centre.Z, 2));
                     Last_Holder (K) := V.Holder;
                  end if;
                  if Z > 0 and then Zone_At (Z).Kind = Stockpile_Zone then
                     if Carcass_Run (K) = 0 then
                        Carcass_Lay_N := Carcass_Lay_N + 1;
                        if Carcass_Lay_N <= 12 then
                           Put_Line ("carcass: after" & S'Image & " s (day" & Natural'Image (Natural (Long_Float'Floor (Hours / 24.0)))
                                     & ", " & Img (Float (Hours - 24.0 * Long_Float'Floor (Hours / 24.0)), 1)
                                     & " h) a whole deer lies on a stockpile's ground at " & Img (V.Centre.X, 1) & ", "
                                     & Img (V.Centre.Y, 1));
                        end if;
                     end if;
                     Carcass_Run (K) := Carcass_Run (K) + 1;
                     Carcass_Lay_S := Carcass_Lay_S + 1;
                     Carcass_Longest := Natural'Max (Carcass_Longest, Carcass_Run (K));
                  else
                     Carcass_Run (K) := 0;
                  end if;
               end;
            end loop;
         end if;
         if Hands_Stats then
            Show_Hands (S);
         end if;
         if Site_Map then
            Watch_Stacks (S);
         end if;
         if Timber_Stats then
            Show_Timber (S, S = Seconds);
         end if;
         if Choice_Stats then
            Show_Choices (S);
         end if;
         if Duty_Stats then
            Show_Duties (S);
         end if;
         if Axe_Stats then
            Show_Cuts (S);
         end if;
         --  Align with the edited ground rebuild. The first stockman
         --  can arrive at any hour and the corners may take days to clear.
         if Corner_Path /= Null_Unbounded_String and then S mod Rebuild_S = 0
           and then Castle.Colony.Corner_Moves > 0 and then Castle.Colony.Corner_Places > 0
         then
            declare
               use Castle.Colony;
               Occupied : Natural := 0;
            begin
               for C in 1 .. Cell_Count loop
                  if Zone_Of_Cell (C) = Camp_Zone and then Cell_At (C).Closed and then Cell_At (C).Count > 0 then
                     Occupied := Occupied + 1;
                  end if;
               end loop;
               if Occupied > 0 then
                  Put_Line ("corner move:" & S'Image & " s," & Corner_Moves'Image & " trips,"
                            & Occupied'Image & " occupied places");
                  Save_To (To_String (Corner_Path));
                  Corner_Path := Null_Unbounded_String;
               end if;
            end;
         end if;
         --  Capture the actual trip in progress, even between reports.
         if Cart_Path /= Null_Unbounded_String and then Castle.Colony.Local_Firsts > 0 then
            Put_Line ("camp cart:" & S'Image & " s, already delivered" & Castle.Colony.Delivered'Image);
            Save_To (To_String (Cart_Path));
            Cart_Path := Null_Unbounded_String;
         end if;
         if Crock_Stats or else Crock_Path /= Null_Unbounded_String or else Camp_Meal_Path /= Null_Unbounded_String then
            Show_Crocks (S);
         end if;
         if Stack_Path /= Null_Unbounded_String or else Site_Drop_Path /= Null_Unbounded_String
           or else Foot_Drop_Path /= Null_Unbounded_String
         then
            for I in 1 .. Castle.Colony.Members loop
               declare
                  use type Castle.Colony.Item_Kind;
                  W : constant Castle.Colony.Pile_Transfer := Castle.Colony.At_Loading_Pile (I);
               begin
                  if W.Progress in 0.2 .. 0.8 and then (Stack_Kind = Castle.Colony.Nothing or else W.Kind = Stack_Kind) then
                     if W.Place > 0 and then not W.Stowing and then Stack_Path /= Null_Unbounded_String then
                        Put_Line ("stack saved:" & S'Image & " s slot" & W.Slot'Image & " place" & W.Place'Image);
                        Save_To (To_String (Stack_Path));
                        Stack_Path := Null_Unbounded_String;
                     elsif W.Site > 0 and then W.Stowing and then Castle.Colony.Door_Load (I).Direct then
                        if Foot_Drop_Path /= Null_Unbounded_String then
                           Put_Line ("porter saved:" & S'Image & " s slot" & W.Slot'Image & " site" & W.Site'Image);
                           Save_To (To_String (Foot_Drop_Path));
                           Foot_Drop_Path := Null_Unbounded_String;
                        end if;
                     elsif W.Site > 0 and then W.Stowing and then Site_Drop_Path /= Null_Unbounded_String then
                        Put_Line ("delivery saved:" & S'Image & " s slot" & W.Slot'Image & " site" & W.Site'Image);
                        Save_To (To_String (Site_Drop_Path));
                        Site_Drop_Path := Null_Unbounded_String;
                     end if;
                  end if;
               end;
            end loop;
         end if;
         if Shaft_Path /= Null_Unbounded_String then
            for K in 1 .. Castle.Colony.Cart_Count loop
               declare
                  C : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (K);
               begin
                  if C.Towed and then C.By > 0 and then C.Horse = 0 and then C.Swung = Want_Swing then
                     Put_Line ("shafts:" & S'Image & " s cart" & K'Image & " leader" & C.By'Image
                               & " " & Castle.Colony.Name_Of (C.By) & " swing " & C.Swung'Image
                               & " at " & Img (C.At_P.X, 2) & " " & Img (C.At_P.Y, 2) & " " & Img (C.At_P.Z, 2)
                               & " turn " & Img (C.Turn, 3) & " feet " & Img (Castle.Colony.Where (C.By).X, 2)
                               & " " & Img (Castle.Colony.Where (C.By).Y, 2));
                     Show ("cart", Castle.Views.Cart (K));
                     Save_To (To_String (Shaft_Path));
                     Shaft_Path := Null_Unbounded_String;
                     exit;
                  end if;
               end;
            end loop;
         end if;
         if Climb_Path /= Null_Unbounded_String then
            for J in 1 .. Castle.Colony.Members loop
               if Castle.Colony.Climbing_To_Work (J) and then Castle.Colony.Climb_Phase (J) in 0.55 .. 0.95
                 and then Castle.Colony.Ladder_Site (J) > 0
                 and then Castle.Colony.Site_Of (J) = Castle.Colony.Ladder_Site (J)
                 and then Castle.Colony.Site_Progress (Castle.Colony.Ladder_Site (J)).Builder = J
               then
                  Put_Line ("climb:" & S'Image & " s" & J'Image & " " & Castle.Colony.Name_Of (J)
                            & " site" & Castle.Colony.Ladder_Site (J)'Image);
                  Save_To (To_String (Climb_Path));
                  Climb_Path := Null_Unbounded_String;
                  After_Climb := S + 2;
                  exit;
               end if;
            end loop;
         elsif S = After_Climb then
            Put_Line ("after climb: " & State_Hash);
         end if;
         if S = After_Gable then
            Put_Line ("after gable: " & State_Hash);
         end if;
         --  A complete retaining wall can go up between two daily
         --  reports. Stop only at a rebuild so loading keeps step.
         if Stop_At /= Never and then S mod Rebuild_S = 0 and then Partial_Site (S, Initial_Work) then
            Days := Float (S) / 1_440.0;
            exit;
         end if;
         if Hearth_Stats then
            Show_Hearths (S);
         end if;
         if Granaries.On then
            Granaries.Watch (S);
         end if;
         if Hive_Stats then
            for J in 1 .. Castle.Colony.Members loop
               declare
                  use type Castle.Poses.Hive_Work;
                  Act : constant Castle.Poses.Hive_Work := Castle.Colony.Hive_Action (J);
                  P : constant Vec3 := Castle.Colony.Where (J);
                  Mark : constant Vec3 := Castle.Colony.Work_Spot (J);
               begin
                  if Act /= Last_Hive (J) then
                     Last_Hive (J) := Act;
                     Put_Line ("keeper:" & S'Image & " s" & J'Image & " " & Castle.Colony.Name_Of (J) & " " & Act'Image
                               & " at " & Img (P.X, 2) & " " & Img (P.Y, 2)
                               & " mark " & Img (Mark.X, 2) & " " & Img (Mark.Y, 2) & " " & Img (Mark.Z, 2));
                  end if;
                  if Length (Hive_Path) > 0 and then not Seen_Hive (Act) and then Act /= Castle.Poses.No_Hive_Work
                    and then (Act = Castle.Poses.Carry_Skep or else Castle.Colony.Hive_Phase (J) >= 0.28)
                  then
                     Seen_Hive (Act) := True;
                     Save_To (To_String (Hive_Path) & "-" & Act'Image & ".castle");
                  end if;
               end;
            end loop;
         end if;
         if Wright_Stats then
            Show_Lifts (S);
         end if;
         if Wright_Stats and then (S mod Rebuild_S = 0 or else S = Seconds) then
            Show_Stroke (S);
            if At_Wall_Joint then
               Days := Float (S) / 1_440.0;
               exit;
            end if;
         end if;
         if Watch_Who in 1 .. Castle.Colony.Members and then S in Watch_S0 .. Watch_S1
           and then not Castle.Colony.Dead (Watch_Who)
         then
            declare
               W  : constant Vec3 := Castle.Colony.Where (Watch_Who);
               Bx : constant Integer := Integer (Float'Floor (W.X * 4.0));
               By : constant Integer := Integer (Float'Floor (W.Y * 4.0));
               Bz : constant Integer := Integer (Float'Floor ((W.Z + 0.05) * 4.0));
               T  : Integer := Bz + 12;
               Fl : Castle.Nav.Floor_List;
               Fn : Natural;
               L  : Unbounded_String;
            begin
               while T > Bz - 12
                 and then not (Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, T).Mat) in Castle.Blocks.Solid)
               loop
                  T := T - 1;
               end loop;
               Castle.Nav.Floors_At (Integer (Float'Floor (W.X * 2.0)), Integer (Float'Floor (W.Y * 2.0)), Fn, Fl);
               for K in 1 .. Fn loop
                  Append (L, " " & Img (Float (Fl (K).Z) * 0.25, 2));
               end loop;
               Put_Line ("watch:" & S'Image & " s " & Castle.Colony.Name_Of (Watch_Who) & " at " & Img (W.X, 2) & " " & Img (W.Y, 2)
                         & ", feet " & Img (W.Z, 2) & " m, the ground's top in its column " & Img (Float (T + 1) * 0.25, 2)
                         & " m, the walking map's floors there" & (if Fn = 0 then " none" else To_String (L))
                         & "; " & Castle.Colony.Status (Watch_Who) & "; hands to "
                         & Img (Castle.Colony.Work_Spot (Watch_Who).X, 2) & " " & Img (Castle.Colony.Work_Spot (Watch_Who).Y, 2));
            end;
         end if;
         if Builder_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) and then Castle.Colony.Helping (I) then
                  Help_S := Help_S + 1;
               end if;
            end loop;
            for H in 1 .. Castle.Colony.House_Count loop
               Help_Most_Seen := Natural'Max (Help_Most_Seen, Castle.Colony.Builders_At (H));
            end loop;
            declare
               use type Castle.Colony.House_Phase;
            begin
               if Store_Stood_S = 0 and then Castle.Colony.Storehouse > 0
                 and then Castle.Colony.House_At (Castle.Colony.Storehouse).Phase = Castle.Colony.Standing
               then
                  Store_Stood_S := S;
               end if;
            end;
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) then
                  declare
                     W  : constant Vec3 := Castle.Colony.Where (I);
                     St : constant String := Castle.Colony.Status (I);
                     function Says (Part : String) return Boolean is (Ada.Strings.Fixed.Index (St, Part) > 0);
                     Bx : constant Integer := Integer (Float'Floor (W.X * 4.0));
                     By : constant Integer := Integer (Float'Floor (W.Y * 4.0));
                     Bz : constant Integer := Integer (Float'Floor ((W.Z + 0.05) * 4.0));
                     function Solid_At (Z : Integer) return Boolean is
                       (Castle.Blocks.Class_Of (Castle.World_Blocks.Block_At (Bx, By, Z).Mat) in Castle.Blocks.Solid);
                     Was   : Builder_Was renames Builders_Were (I);
                     --  (standing still: one walking up a step has its feet under the next column's top for a moment)
                     In_It : constant Boolean := Was.Seen and then Was.P = W and then (Solid_At (Bz) or else Solid_At (Bz + 1));
                     Going : constant Boolean :=
                       Says ("going to make the ground ready for") or else Says ("going to lay foundation stone for");
                     Level : constant Boolean :=
                       Says ("levelling the ground for") or else Says ("laying foundation stone for");
                     Store : constant Boolean :=
                       Castle.Colony.Site_Of (I) > 0 and then Castle.Colony.Site_Of (I) = Castle.Colony.Storehouse;
                     Deep  : Natural := 0;
                  begin
                     if In_It then
                        for Z in (if Solid_At (Bz) then Bz else Bz + 1) .. Bz + 8 loop
                           exit when not Solid_At (Z);
                           Deep := Deep + 1;
                        end loop;
                        In_Ground_Deepest := Natural'Max (In_Ground_Deepest, Deep);
                        In_Ground_S := In_Ground_S + 1;
                        if Level or else Going then
                           In_Ground_Level := In_Ground_Level + 1;
                        elsif Castle.Colony.Site_Of (I) > 0 then
                           In_Ground_Lay := In_Ground_Lay + 1;
                        end if;
                        if Was.In_Run = 0 then
                           In_Ground_Runs := In_Ground_Runs + 1;
                           if In_Ground_Runs <= Builder_List then
                              Put_Line ("in the ground: after" & S'Image & " s " & Castle.Colony.Name_Of (I) & " (" & St
                                        & ") at " & Img (W.X, 2) & ", " & Img (W.Y, 2) & ", its feet at " & Img (W.Z, 2)
                                        & " m:" & Deep'Image & " blocks stand in its own block column from "
                                        & Img (Float (if Solid_At (Bz) then Bz else Bz + 1) * 0.25, 2) & " m up");
                           end if;
                        end if;
                        Was.In_Run := Was.In_Run + 1;
                        In_Ground_Longest := Natural'Max (In_Ground_Longest, Was.In_Run);
                     else
                        Was.In_Run := 0;
                     end if;
                     if Going then
                        Walks (Store).Walk_S := Walks (Store).Walk_S + 1;
                        if Was.Seen then
                           Walks (Store).M := Walks (Store).M
                             + Long_Float (Ada.Numerics.Elementary_Functions.Sqrt ((W.X - Was.P.X) ** 2 + (W.Y - Was.P.Y) ** 2));
                        end if;
                     end if;
                     if Level then
                        Walks (Store).Work_S := Walks (Store).Work_S + 1;
                        if not Was.Levelling then
                           Walks (Store).Pieces := Walks (Store).Pieces + 1;
                           if Length (Builder_Track) > 0 then
                              Put_Line (Builder_Track_F, S'Image & I'Image & Castle.Colony.Site_Of (I)'Image
                                        & (if Store then " 1 " else " 0 ") & Img (W.X, 2) & " " & Img (W.Y, 2) & " " & Img (W.Z, 2)
                                        & " " & Img (Castle.Colony.Work_Spot (I).X, 2) & " " & Img (Castle.Colony.Work_Spot (I).Y, 2));
                           end if;
                           if Was.Last_S > 0 and then S - Was.Last_S <= 60 and then Was.Last_H = Castle.Colony.Site_Of (I) then
                              declare
                                 D : constant Float :=
                                   Ada.Numerics.Elementary_Functions.Sqrt ((W.X - Was.Last_P.X) ** 2 + (W.Y - Was.Last_P.Y) ** 2);
                              begin
                                 Walks (Store).Next_N := Walks (Store).Next_N + 1;
                                 Walks (Store).Next_M := Walks (Store).Next_M + Long_Float (D);
                                 if D > 3.0 then
                                    Walks (Store).Far_N := Walks (Store).Far_N + 1;
                                 end if;
                              end;
                           end if;
                        end if;
                        Was.Last_P := W;
                        Was.Last_S := S;
                        Was.Last_H := Castle.Colony.Site_Of (I);
                     end if;
                     Was.P := W;
                     Was.Seen := True;
                     Was.Going := Going;
                     Was.Levelling := Level;
                  end;
               end if;
            end loop;
         end if;
         if Haul_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) then
                  declare
                     W   : constant Vec3 := Castle.Colony.Where (I);
                     Has : constant Boolean := Castle.Colony.Carried (I) > 0;
                     H   : Haul_Rec renames Haul_Was (I);
                  begin
                     if H.Seen and then H.Had then
                        Haul_M := Haul_M + Long_Float (Ada.Numerics.Elementary_Functions.Sqrt
                                                         ((W.X - H.P.X) ** 2 + (W.Y - H.P.Y) ** 2));
                        if not Has then
                           Haul_Loads := Haul_Loads + 1;
                        end if;
                     end if;
                     H := (P => W, Had => Has, Seen => True);
                  end;
               end if;
            end loop;
         end if;
         if Stable_Stats_On and then Castle.Colony.Stable > 0 then
            for I in 1 .. Castle.Colony.Members loop
               declare
                  use Castle.Colony;
                  Clean : constant Float := Mucking_Phase (I);
                  Bed : constant Float := Bedding_Phase (I);
                  P : constant Vec3 := Work_Spot (I);
               begin
                  if Clean >= 0.0 or else Bed >= 0.0 then
                     Put_Line ("stall work at" & S'Image & " s, member" & I'Image
                               & (if Clean >= 0.0 then " mucking " else " bedding ")
                               & Img (Float'Max (Clean, Bed), 2) & " at " & Img (P.X, 2) & " " & Img (P.Y, 2));
                  end if;
               end;
            end loop;
         end if;
         --  (who has a shovel in its hands at the stable's bouts: drawing only, as the game asks it)
         if Stable_Stats_On and then Castle.Colony.Stable > 0
           and then not Castle.Colony.Zone_At (Castle.Colony.Stable).Built
         then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) and then Castle.Colony.Status (I) = "building the stable" then
                  if Castle.Colony.Laying_Stable (I) then
                     Stable_Lay_S := Stable_Lay_S + 1;
                     Stable_Lay_Dig_S := Stable_Lay_Dig_S + (if Castle.Colony.Digging (I) then 1 else 0);
                     Stable_Lay_Shovel_S := Stable_Lay_Shovel_S + (if Castle.Colony.Shovelling (I) then 1 else 0);
                  else
                     Stable_Level_S := Stable_Level_S + 1;
                     Stable_Level_Shovel_S := Stable_Level_Shovel_S + (if Castle.Colony.Shovelling (I) then 1 else 0);
                  end if;
               end if;
            end loop;
         end if;
         if Drawn_Stats then
            declare
               Sh : constant Castle.Colony.Shelter_View := Castle.Colony.Stable_Shelter;
            begin
               for I in 1 .. Castle.Colony.Members loop
                  if not Castle.Colony.Dead (I) then
                     declare
                        K    : constant Natural := Castle.Colony.Site_Of (I);
                        Spot : Vec3;
                     begin
                        if K in 1 .. Castle.Colony.House_Count then
                           declare
                              V : constant Castle.Colony.House_View := Castle.Colony.House_At (K);
                              C : constant Vec3 := (V.Corner (1) + V.Corner (3)) * 0.5;
                              R : constant Float :=
                                0.5 * Ada.Numerics.Elementary_Functions.Sqrt ((V.Corner (3).X - V.Corner (1).X) ** 2 + (V.Corner (3).Y - V.Corner (1).Y) ** 2);
                              D : constant Float :=
                                Ada.Numerics.Elementary_Functions.Sqrt ((Castle.Colony.Where (I).X - C.X) ** 2 + (Castle.Colony.Where (I).Y - C.Y) ** 2);
                           begin
                              if V.People_Turned and then D <= R + 3.0 then
                                 Thru_House_S := Thru_House_S + 1;
                              end if;
                           end;
                        end if;
                        if Sh.Turned and then Sh.Begun and then not Sh.Walked
                          and then Castle.Colony.Stable_Work_At (I, Spot)
                          and then Ada.Numerics.Elementary_Functions.Sqrt ((Castle.Colony.Where (I).X - Spot.X) ** 2 + (Castle.Colony.Where (I).Y - Spot.Y) ** 2) <= 3.0
                        then
                           Thru_Stable_S := Thru_Stable_S + 1;
                        end if;
                        if Sh.Walked and then Castle.Colony.Stable > 0
                          and then not Castle.Colony.Zone_At (Castle.Colony.Stable).Built
                          and then Castle.Colony.Stable_Wall_At (Castle.Colony.Where (I).X, Castle.Colony.Where (I).Y)
                        then
                           Stable_Build_Wall_S := Stable_Build_Wall_S + 1;
                        end if;
                     end;
                  end if;
               end loop;
            end;
         end if;
         if Stable_Stats_On and then Castle.Colony.Stable > 0
           and then Castle.Colony.Zone_At (Castle.Colony.Stable).Built
         then
            Stable_Walked_S := Stable_Walked_S + 1;
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I)
                 and then Castle.Colony.Stable_Wall_At (Castle.Colony.Where (I).X, Castle.Colony.Where (I).Y)
               then
                  Stable_Wall_S := Stable_Wall_S + 1;
                  if Stable_Said_N < 8 then
                     Stable_Said_N := Stable_Said_N + 1;
                     Put_Line ("  in a wall of the stable as drawn: " & Castle.Colony.Name_Of (I) & " at "
                               & Img (Castle.Colony.Where (I).X, 2) & " " & Img (Castle.Colony.Where (I).Y, 2) & ", "
                               & Castle.Colony.Status (I));
                  end if;
               end if;
            end loop;
            for K in 1 .. Castle.Colony.Horse_Count loop
               if Castle.Colony.Horse (K).Here
                 and then Castle.Colony.Stable_Wall_At (Castle.Colony.Horse (K).At_P.X, Castle.Colony.Horse (K).At_P.Y)
               then
                  Stable_Horse_S := Stable_Horse_S + 1;
                  if Stable_Said_N < 8 then
                     Stable_Said_N := Stable_Said_N + 1;
                     Put_Line ("  in a wall of the stable as drawn: horse" & K'Image & " at "
                               & Img (Castle.Colony.Horse (K).At_P.X, 2) & " " & Img (Castle.Colony.Horse (K).At_P.Y, 2));
                  end if;
               end if;
            end loop;
         end if;
         if Turn_Stats then
            for K in 1 .. Castle.Colony.House_Count loop
               declare
                  V : constant Castle.Colony.House_View := Castle.Colony.House_At (K);
                  use type Castle.Colony.House_Phase;
               begin
                  --  (a house walked where it is drawn: a storehouse drawn turned, a hovel placed turned)
                  if V.Walked_Drawn then
                     Turn_Was (K).Walked_S := Turn_Was (K).Walked_S + 1;
                     for I in 1 .. Castle.Colony.Members loop
                        if not Castle.Colony.Dead (I) then
                           case Castle.Colony.House_Place (K, Castle.Colony.Where (I).X, Castle.Colony.Where (I).Y) is
                              when Castle.Colony.In_Its_Wall =>
                                 if V.Phase not in Castle.Colony.Yard | Castle.Colony.Standing then
                                    --  (while its walls go up: counted apart, and said)
                                    Turn_Was (K).Build_Wall_S := Turn_Was (K).Build_Wall_S + 1;
                                    if V.Fitted and then Turn_Was (K).Build_Wall_S <= 5 then
                                       Put_Line ("  at planned wall of house" & K'Image & " during " & V.Phase'Image
                                                 & ": " & Castle.Colony.Name_Of (I) & ", " & Castle.Colony.Status (I));
                                    end if;
                                 else
                                    Turn_Was (K).In_Wall_S := Turn_Was (K).In_Wall_S + 1;
                                 end if;
                                 if V.Phase in Castle.Colony.Yard | Castle.Colony.Standing
                                   and then Turn_Was (K).In_Wall_S <= 3      --  (who, and doing what: the first three)
                                 then
                                    Put_Line ("  in a wall of house" & K'Image & " as it is drawn, day"
                                              & Integer'Image (Integer (Long_Float'Floor (Hours / 24.0))) & " at "
                                              & Img (Float (Hours - 24.0 * Long_Float'Floor (Hours / 24.0)), 2)
                                              & " h: " & Castle.Colony.Name_Of (I) & " ("
                                              & Img (Castle.Colony.Where (I).X, 2) & " "
                                              & Img (Castle.Colony.Where (I).Y, 2) & "), "
                                              & Castle.Colony.Status (I) & Way_Ends (I));
                                 end if;
                              when Castle.Colony.Within_It   => Turn_Was (K).Within_S := Turn_Was (K).Within_S + 1;
                              when Castle.Colony.Where_Its_Blocks_Stand =>
                                 Turn_Was (K).On_Blocks_S := Turn_Was (K).On_Blocks_S + 1;
                              when Castle.Colony.Off_It      => null;
                           end case;
                        end if;
                     end loop;
                  end if;
                  if V.Yard_Turned then
                     null;
                  elsif V.Turn /= 0.0 then
                     if V.Phase = Castle.Colony.Standing then
                        Turn_Was (K).Stood_S := Turn_Was (K).Stood_S + 1;
                     end if;
                     for I in 1 .. Castle.Colony.Members loop
                        if not Castle.Colony.Dead (I) then
                           declare
                              W : constant Vec3 := Castle.Colony.Where (I);
                           begin
                              if Castle.Colony.House_Drawn_On (K, W.X, W.Y)
                                and then not Castle.Colony.House_Walls_On (K, W.X, W.Y)
                              then
                                 if I = V.Builder then
                                    Turn_Was (K).Builder_S := Turn_Was (K).Builder_S + 1;
                                 elsif I = V.Owner then
                                    Turn_Was (K).Owner_S := Turn_Was (K).Owner_S + 1;
                                 else
                                    Turn_Was (K).Other_S := Turn_Was (K).Other_S + 1;
                                    if V.Phase = Castle.Colony.Standing then
                                       Turn_Was (K).Other_Stood_S := Turn_Was (K).Other_Stood_S + 1;
                                    end if;
                                 end if;
                              end if;
                           end;
                        end if;
                     end loop;
                  end if;
               end;
            end loop;
         end if;
         if Tree_Stats then
            declare
               use type Castle.Colony.Job_Kind;
            begin
               for I in 1 .. Castle.Colony.Members loop
                  if not Castle.Colony.Dead (I) and then Castle.Colony.Job_Of (I) = Castle.Colony.Forester then
                     Note_Said (Castle.Colony.Status (I));
                  end if;
               end loop;
            end;
         end if;
         if Work_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I)
                 and then Castle.Colony.Job_Of (I) in Castle.Colony.Gatherer | Castle.Colony.Porter | Castle.Colony.Hunter
               then
                  Note_Work (Castle.Colony.Job_Of (I)'Image & ": " & Castle.Colony.Status (I));
               end if;
            end loop;
         end if;
         if Wall_Stats then
            for I in 1 .. Castle.Colony.Members loop
               if not Castle.Colony.Dead (I) then
                  declare
                     St : constant String := Castle.Colony.Status (I);
                  begin
                     if Ada.Strings.Fixed.Index (St, "looking for work") > 0 then
                        Looking_S := Looking_S + 1;
                     end if;
                     if Ada.Strings.Fixed.Index (St, "a stockpile's walls") > 0 then
                        Errand_S := Errand_S + 1;
                     end if;
                  end;
               end if;
            end loop;
         end if;
         for I in 1 .. Castle.Colony.Members loop
            if Castle.Colony.Dead (I) and then not Told (I) then
               Told (I) := True;
               Put_Line (Castle.Colony.Name_Of (I) & " has died of hunger");
            end if;
         end loop;
         --  the storehouse used: who keeps it and who makes for it, what is made, the cart at its front
         declare
            When_S : constant String :=
              "day" & Integer'Image (Integer (Long_Float'Floor (Hours / 24.0))) & " at "
              & Img (Float (Hours - 24.0 * Long_Float'Floor (Hours / 24.0)), 1) & " h: ";
            Made_N, Fit_N : Natural := 0;
         begin
            if Castle.Colony.Stockman /= Keeper_Told then
               Keeper_Told := Castle.Colony.Stockman;
               if Keeper_Told > 0 then
                  Put_Line ("stockman, " & When_S & Castle.Colony.Name_Of (Keeper_Told));
               end if;
            end if;
            if Castle.Colony.Carpenter /= Carp_Told then
               Carp_Told := Castle.Colony.Carpenter;
               if Carp_Told > 0 then
                  Put_Line ("carpenter, " & When_S & Castle.Colony.Name_Of (Carp_Told));
               end if;
            end if;
            for K in 1 .. Castle.Colony.Cell_Count loop
               declare
                  use type Castle.Colony.Fitting;
                  C : constant Castle.Colony.Cell_View := Castle.Colony.Cell_At (K);
               begin
                  if C.Fit in Castle.Colony.Shelf | Castle.Colony.Meat_Barrel | Castle.Colony.Water_Barrel
                    and then not C.Closed
                  then
                     Fit_N := Fit_N + 1;
                     if C.Made then
                        Made_N := Made_N + 1;
                     end if;
                  end if;
               end;
            end loop;
            if Made_N /= Made_Told then
               Made_Told := Made_N;
               if Made_N = Fit_N and then Fit_N > 0 then
                  Put_Line ("carpenter, " & When_S & "all" & Integer'Image (Fit_N) & " shelves and barrels made");
               end if;
            end if;
            if not Front_Told and then Castle.Colony.Cart_At_Storehouse then
               Front_Told := True;
               Put_Line ("stockman, " & When_S & "the lord's cart at the storehouse's front");
            end if;
         end;
         if Castle.Colony.Storehouse_Note_Key /= Note_Told then
            Note_Told := Castle.Colony.Storehouse_Note_Key;
            if Castle.Colony.Storehouse_Note /= "" then     --  (the advisor's word, simulated)
               Put_Line ("advisor, day" & Integer'Image (Integer (Long_Float'Floor (Hours / 24.0))) & " at "
                         & Img (Float (Hours - 24.0 * Long_Float'Floor (Hours / 24.0)), 1) & " h: "
                         & Castle.Colony.Storehouse_Note);
            end if;
         end if;
         if Track_Path /= Null_Unbounded_String then
            Track_Deer (S);
         end if;
         if Log_Hours > 0.0 and then Long_Float'Floor (Hours / Long_Float (Log_Hours)) /= Logged then
            Logged := Long_Float'Floor (Hours / Long_Float (Log_Hours));
            Put_Line (Castle.Scenario.Food_Line (Hours));
            Castle.Scenario.Put_Stables ("  ");
            if Tree_Stats then
               Put_Trees;
            end if;
            if Yard_Hours then
               Put_Yards ("at " & Img (Float (S) / 60.0, 1) & " h");
            end if;
            if Wall_Stats then
               Put_Walls ("at " & Img (Float (S) / 60.0, 1) & " h");
            end if;
            if Who then
               Castle.Scenario.Put_Who;
               if Castle.Colony.Bed_In_Pen > Bed_Pen_Told then    --  (said when it rises: where and when a cart lay over a pen)
                  Bed_Pen_Told := Castle.Colony.Bed_In_Pen;
                  Put_Line ("  a cart's bed or its horse over a stable's pen or building:"
                            & Natural'Image (Natural (Bed_Pen_Told * 20.0)) & " twentieths of a second so far");
               end if;
               --  and each herd: where, and who of the band is nearest its node
               for H in 1 .. Castle.Herds.Herd_Count loop
                  if Castle.Herds.In_Herd (H) > 0 then
                     declare
                        Nd   : constant Vec3 := Castle.Herds.Node (H);
                        Best : Natural := 0;
                        Dm   : Float := Float'Last;
                     begin
                        for I in 1 .. Castle.Colony.Members loop
                           if not Castle.Colony.Dead (I) then
                              declare
                                 W : constant Vec3 := Castle.Colony.Where (I);
                                 D : constant Float :=
                                   Ada.Numerics.Elementary_Functions.Sqrt ((W.X - Nd.X) ** 2 + (W.Y - Nd.Y) ** 2);
                              begin
                                 if D < Dm then
                                    Dm := D;
                                    Best := I;
                                 end if;
                              end;
                           end if;
                        end loop;
                        Put_Line ("    herd" & H'Image & ":" & Castle.Herds.In_Herd (H)'Image & " deer, its node at "
                                  & Img (Nd.X, 1) & " " & Img (Nd.Y, 1)
                                  & (if Castle.Herds.Panicked (H) then ", in flight" else "")
                                  & (if Best > 0
                                     then "; nearest of the band " & Castle.Colony.Name_Of (Best) & ", "
                                          & Img (Dm, 1) & " m off at " & Img (Castle.Colony.Where (Best).X, 1) & " "
                                          & Img (Castle.Colony.Where (Best).Y, 1) & ", "
                                          & Castle.Colony.Job_Of (Best)'Image & ": " & Castle.Colony.Status (Best)
                                     else ""));
                     end;
                  end if;
               end loop;
            end if;
         end if;
      end loop;
      Rebuild_Dirty;
      Castle.Scenario.Put_Report;
      if Hunting_Stats then
         for H in 1 .. Castle.Herds.Herd_Count loop
            Put_Line ("family:" & H'Image & " clearing" & Castle.Herds.Home_Of (H)'Image
                      & " living" & Castle.Herds.In_Herd (H)'Image);
         end loop;
      end if;
      if Fishing_Stats then
         declare
            use Castle.Colony;
            Aboard : Natural := 0;
         begin
            for K in 1 .. Cart_Count loop
               Aboard := Aboard + Report_On_Cart (K).Goods (Fish);
            end loop;
            for J in 1 .. Fishing.Fallen loop
               declare
                  C : constant Fishing.Fallen_Catch := Fishing.On_Ground (J);
               begin
                  Put_Line ("fish dropped: count" & C.Count'Image & " at " & Img (C.Place.X, 3)
                            & " " & Img (C.Place.Y, 3) & " " & Img (C.Place.Z, 3));
               end;
            end loop;
            Put_Line ("fish supply: stored" & Stored (Fish)'Image & " carried"
                      & Natural'Image (Have (Fish) - Stored (Fish)) & " carts" & Aboard'Image
                      & " pot" & Put_In_Pot (Fish)'Image);
            for Z in 1 .. Zone_Count loop
               if Zone_At (Z).Kind = Stockpile_Zone then
                  declare
                     package A renames Castle.Actions;
                     use type A.Action;
                     M : constant A.Menu := A.Menu_For (The_Player, (A.A_Stockpile, Z, Zone_At (Z).Lo));
                     Choices : Natural := 0;
                  begin
                     for I in 1 .. M.N loop
                        if M.Items (I).Todo.What = A.Set_Reserve and then M.Items (I).Todo.Kind = Fish then
                           Choices := Choices + 1;
                        end if;
                     end loop;
                     Put_Line ("fish reserve: choices" & Choices'Image & " on hand" & Fishing.On_Hand'Image);
                  end;
                  exit;
               end if;
            end loop;
            for Z in 1 .. Zone_Count loop
               if Zone_At (Z).Kind = Fisher_Zone then
                  declare
                     package A renames Castle.Actions;
                     H : constant Natural := Fisheries.Hut_At (Z);
                     M : constant A.Menu := A.Menu_For
                       (The_Player, (A.The_Ground, Z, Fisheries.Site_At (Z).Centre));
                  begin
                     Put_Line ("hut menu:" & Z'Image & " orders" & M.N'Image
                               & (if M.N > 0 then " " & M.Items (1).Todo.What'Image else ""));
                     if H = 0 then
                        Put_Line ("lake lot:" & Z'Image & " reserved");
                     else
                        declare
                           V : constant House_View := House_At (H);
                        begin
                           Put_Line ("lake lot:" & Z'Image & " house" & H'Image & " " & V.Phase'Image
                                     & " blocks" & V.Placed'Image & "/" & V.Blocks'Image
                                     & " logs" & V.Got (Wood)'Image & "/" & V.Takes (Wood)'Image
                                     & " sheaves" & V.Got (Straw)'Image & "/" & V.Takes (Straw)'Image
                                     & " owner" & V.Owner'Image & " marked " & V.Marked'Image
                                     & " fitted " & V.Fitted'Image & " waits " & V.Waits'Image);
                           if Fisheries.Has_Rack (H) then
                              Put_Line ("lake rack: house" & H'Image & " installed");
                              Put_Line ("lake hooks: house" & H'Image & " fish" & Fisheries.On_Hooks (H)'Image);
                              declare
                                 I : constant Natural := Fisheries.Worker (H);
                              begin
                                 Put_Line ("lake post: house" & H'Image & " paused " & Fisheries.Paused (H)'Image
                                           & " worker" & I'Image
                                           & (if I = 0 then "" else " " & Name_Of (I) & " " & Trade_Of (I)'Image
                                              & " home" & Home_Of (I)'Image)
                                           & " owner" & V.Owner'Image & " pallet " & V.Has_Bed'Image);
                              end;
                           end if;
                        end;
                     end if;
                  end;
               end if;
            end loop;
         end;
      end if;
      if Farm_Stats then
         Farm_Totals.Report ("end");
      end if;
      if Lake_Walk then
         Check_Lake_Walk;
      end if;
      Put_Line ("ran " & Img (Days, 2) & " game days in " & Img (Float (To_Duration (Clock - T1)), 1) & " s;"
                & Rebuilt'Image & " stack rebuilds," & Castle.Edits.Count'Image & " edits"
                & (if Wider > 0 then "; the ground widened" & Wider'Image & " times" else ""));
      if Try_Cart then
         declare
            procedure Probe (A, B : Vec3; Direction : String) is
               Facing : constant Vec3 := (B.X - A.X, B.Y - A.Y, 0.0);
               R : Castle.Nav.Route;
               Ok : Boolean;
            begin
               Castle.Colony.Cart_Way (A, Facing, B, Facing, R, Ok);
               Put_Line ("try-cart " & Direction & ": " &
                         (if Ok then "FOUND, a way of " & Img (Castle.Nav.Length (R), 1) & " m" else "NO WAY"));
            end Probe;
         begin
            Probe (Cart_A, Cart_B, "out");
            Probe (Cart_B, Cart_A, "back");
         end;
      end if;
      if Try_Plan then
         declare
            procedure Probe (Source, Target : Vec3; Label : String) is
               Before : constant Castle.Nav.Answer_Counts := Castle.Nav.Spent_By;
               R  : constant Castle.Nav.Route :=
                 Castle.Nav.Plan (Source, Target, Budget => Try_Budget, Wade => Try_Wade,
                                  Within => Try_Within, Refuse => Try_Refuse);
               After : constant Castle.Nav.Answer_Counts := Castle.Nav.Spent_By;
            begin
               Put (Label & ": " & R.Result'Image & "," & Castle.Nav.Last_Stats.Looked_At'Image & " floors, "
                    & Img (Castle.Nav.Last_Stats.Seconds * 1000.0, 1) & " ms, a way of "
                    & Img (Castle.Nav.Length (R), 1) & " m"
                    & (if Castle.Nav.Last_Stats.Out_Of_Reach then "; the pieces of ground said out of reach" else ""));
               for A in After'Range loop
                  if After (A) > Before (A) then
                     Put ("; it ran out of budget, the pieces having said " & A'Image);
                  end if;
               end loop;
               New_Line;
            end Probe;
         begin
            Probe (Try_From, Try_To, "try-plan");
            if Try_Return then
               Probe (Try_To, Try_From, "try-return");
            end if;
         end;
      end if;
      if Yard_Now and then Castle.Colony.Storehouse > 0 then
         Castle.Colony.Build_Homes_Now (As_Laid => True);   --  (the storehouse begun, its ground and all of it from nowhere)
         Rebuild_Dirty;
      end if;
      if Ring_Stats then
         Put_Rings ("at the end");
      end if;
      if Yard_Stats then
         Put_Yards ("at the end");
      end if;
      if Wall_Stats then
         Put_Walls ("at the end");
         declare
            Ms : constant Castle.Colony.Pile_Wall_Measure := Castle.Colony.Pile_Wall_Measures;
         begin
            Put_Line ("walls at the end: the band laid" & Ms.Laid'Image & " blocks of a stockpile's walls; one turned to"
                      & " them and went" & Ms.Went'Image & " times, and found nothing of them it could do"
                      & Ms.None'Image & " times; member-minutes looking for work" & Looking_S'Image
                      & ", on an errand of a stockpile's walls" & Errand_S'Image);
         end;
      end if;
      if Box_Stats then
         Put_Boxes ("at the end");
         --  (the stable: whether one can walk out of every place in its box a serf could stand at)
         if Castle.Colony.Stable > 0 then
            declare
               Places, No_Way : Natural;
               First : Castle.Math.Vec3;
            begin
               Castle.Colony.Stable_Ways (Places, No_Way, First);
               Put_Line ("the stable's box at the end:" & Places'Image & " block columns a serf could stand on," & No_Way'Image
                         & " of them with no way to the stake"
                         & (if No_Way > 0 then " (the first at " & Img (First.X, 2) & " " & Img (First.Y, 2) & " " & Img (First.Z, 2) & ")"
                            else ""));
            end;
         end if;
      end if;
      if Square_Pits then
         Put_Square_Pits;
      end if;
      if Wall_Map then
         Put_Wall_Map;
      end if;
      if Square_Path then
         declare
            C : Path_Count;
         begin
            Read_Square_Path (C, Lines => True);
            C.Barred := Castle.Colony.Square_Walls_State.Steps_Barred;
            Put_Line ("square path:" & Path_Words (C));
         end;
      end if;
      if Yard_Map then
         Put_Yard_Map;
      end if;
      if Yard_Pits_On then
         declare
            Spots, Pits : Natural;
            In_M, Out_M : Float;
         begin
            Yard_Pits (Spots, Pits, In_M, Out_M, Where => True);
            Put_Line ("yard pits: of" & Spots'Image & " spots on the stockyard's ground and within 2 m of it that can be got"
                      & " to from the fire," & Pits'Image & " cannot be got back from; from the fire to the middle of the"
                      & " storehouse's floor " & (if In_M < 0.0 then "no way" else Img (In_M, 1) & " m") & ", back "
                      & (if Out_M < 0.0 then "no way" else Img (Out_M, 1) & " m"));
         end;
      end if;
      if Feet_Stats then
         Put_Line ("feet: of" & Feet_Seen'Image & " serf-seconds," & Feet_Over_Block'Image
                   & " more than a block off the ground under them and" & Feet_Over_Step'Image
                   & " more than a step; the worst " & Img (Feet_Worst, 2) & " m"
                   & (if Feet_Worst_I > 0
                      then ", " & Castle.Colony.Name_Of (Feet_Worst_I) & " at " & Img (Feet_Worst_At.X, 1) & ", "
                           & Img (Feet_Worst_At.Y, 1) & " after" & Feet_Worst_S'Image & " colony seconds"
                      else "")
                   & ";" & Feet_Air'Image & " standing still more than half a metre over the ground of their own block column,"
                   & Feet_Deep'Image & " (moving or not) more than a metre over it");
         Put_Line ("stood down:" & Castle.Colony.Feet_Stood_Down'Image
                   & " times one who had stopped over a hole in its cell was stood on the block column beside it that bears it"
                   & (if Castle.Colony.Feet_Down_Rule then "" else " (the rule is off: --no-feet-down)"));
      end if;
      if Length (Builder_Track) > 0 then
         Close (Builder_Track_F);
      end if;
      if Seam_Stats and then Castle.Colony.Has_Stake then
         Put_Seams ("at the end");
      end if;
      if Path_Stats then
         Put_Path_Stats ("at the end");
         if Later_Path_First > 0 then
            Put_Path_Stats ("at the end", Later_Path_First);
         end if;
      end if;
      if Strip_Census and then Castle.Colony.Has_Stake then
         Put_Strips ("at the end");
      end if;
      if Obst_R > 0.0 then
         Put_Obstacles;
      end if;
      for K in 1 .. Map_N loop
         declare
            Bx0 : constant Integer := Integer (Float'Floor (Float'Min (Map_Boxes (K) (1), Map_Boxes (K) (3)) * 4.0));
            Bx1 : constant Integer := Integer (Float'Floor (Float'Max (Map_Boxes (K) (1), Map_Boxes (K) (3)) * 4.0));
            By0 : constant Integer := Integer (Float'Floor (Float'Min (Map_Boxes (K) (2), Map_Boxes (K) (4)) * 4.0));
            By1 : constant Integer := Integer (Float'Floor (Float'Max (Map_Boxes (K) (2), Map_Boxes (K) (4)) * 4.0));
            Mid_Z : constant Integer :=
              Integer (Castle.Nav.Surface_Z (Float (Bx0 + Bx1) / 8.0, Float (By0 + By1) / 8.0) * 4.0);
            function Ground (M : Material) return Boolean is (Is_Land (M));
            function Top (X, Y : Integer) return Integer is
            begin
               for Z in reverse Mid_Z - 48 .. Mid_Z + 48 loop
                  if Ground (Castle.World_Blocks.Block_At (X, Y, Z).Mat) then
                     return Z;
                  end if;
               end loop;
               return Mid_Z - 49;
            end Top;
            Lowest : Integer := Integer'Last;
            Digit  : constant String := "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
         begin
            for Y in By0 .. By1 loop
               for X in Bx0 .. Bx1 loop
                  Lowest := Integer'Min (Lowest, Top (X, Y));
               end loop;
            end loop;
            Put_Line ("ground map" & K'Image & ": block columns" & Bx0'Image & " .." & Bx1'Image & " west to east,"
                      & By1'Image & " down to" & By0'Image & " north to south; the row of each one's top over row"
                      & Lowest'Image & " (" & Img (Float (Lowest + 1) * 0.25, 2) & " m)");
            for Y in reverse By0 .. By1 loop
               declare
                  L : String (1 .. Bx1 - Bx0 + 1);
               begin
                  for X in Bx0 .. Bx1 loop
                     L (X - Bx0 + 1) := Digit (Integer'Min (Digit'Last, Top (X, Y) - Lowest + 1));
                  end loop;
                  Put_Line ("  " & L);
               end;
            end loop;
            Put_Line ("ground map" & K'Image & ": whose each is");
            for Y in reverse By0 .. By1 loop
               declare
                  L : String (1 .. Bx1 - Bx0 + 1);
               begin
                  for X in Bx0 .. Bx1 loop
                     declare
                        Xm : constant Float := (Float (X) + 0.5) * 0.25;
                        Ym : constant Float := (Float (Y) + 0.5) * 0.25;
                        M  : constant Material := Castle.World_Blocks.Block_At (X, Y, Top (X, Y)).Mat;
                        Zn : constant Natural := Castle.Colony.Zone_On (Xm, Ym);
                     begin
                        L (X - Bx0 + 1) :=
                          (if M = Footpath then 'P'
                           elsif M = Fieldstone then 'S'
                           elsif Castle.Colony.House_On (Xm, Ym) > 0 then '#'
                           elsif Castle.Colony.Hovel_At (Xm, Ym) > 0 then 'l'
                           elsif Castle.Colony.On_Path (Xm, Ym) then 'p'
                           elsif Zn in 1 .. 9 then Character'Val (Character'Pos ('0') + Zn)
                           elsif Zn > 9 then 'z'
                           else '.');
                     end;
                  end loop;
                  Put_Line ("  " & L);
               end;
            end loop;
         end;
      end loop;
      for K in 1 .. Block_N loop
         declare
            X : constant Integer := Block_Samples (K, 1);
            Y : constant Integer := Block_Samples (K, 2);
            Z : constant Integer := Block_Samples (K, 3);
         begin
            Put_Line ("block" & X'Image & Y'Image & Z'Image & ": " & Castle.World_Blocks.Block_At (X, Y, Z).Mat'Image);
         end;
      end loop;
      for K in 1 .. Column_N loop
         declare
            X  : constant Integer := Column_At (K, 1);
            Y  : constant Integer := Column_At (K, 2);
            Xm : constant Float := (Float (X) + 0.5) * 0.25;
            Ym : constant Float := (Float (Y) + 0.5) * 0.25;
            Sz : constant Float := Castle.Nav.Surface_Z (Xm, Ym);
            Zm : constant Integer := (if Sz >= 0.0 then Integer (Sz * 4.0) else 80);
            Top : Integer := Zm + 40;
            L   : Unbounded_String;
         begin
            while Top > Zm - 40 and then not Is_Land (Castle.World_Blocks.Block_At (X, Y, Top).Mat) loop
               Top := Top - 1;
            end loop;
            for Z in reverse Top - 6 .. Top + 6 loop
               Append (L, " " & Castle.World_Blocks.Block_At (X, Y, Z).Mat'Image);
            end loop;
            Put_Line ("column" & X'Image & Y'Image & ": its ground's top at row" & Top'Image & " (" & Img (Float (Top + 1) * 0.25, 2)
                      & " m); zone" & Natural'Image (Castle.Colony.Zone_On (Xm, Ym))
                      & (if Castle.Colony.On_Path (Xm, Ym) then ", a path's" else "")
                      & "; from six rows over it down:" & To_String (L));
            if Castle.Colony.Strip_Says (X, Y) /= "" then
               Put_Line ("column" & X'Image & Y'Image & ": " & Castle.Colony.Strip_Says (X, Y)
                         & (if Sz >= 0.0 then "; the walking map's floor there at " & Img (Sz, 2) & " m" else "; no floor there"));
            end if;
            declare
               Zn : Natural;
               Lv : Float;
               Kd : Castle.Colony.Flat_Column;
            begin
               Castle.Colony.Flat_Column_At (X, Y, Zn, Lv, Kd);
               if Zn > 0 then
                  Put_Line ("column" & X'Image & Y'Image & ": of stockpile zone" & Zn'Image & ", whose things lie at "
                            & Img (Lv, 2) & " m: " & Kd'Image);
               end if;
            end;
         end;
      end loop;
      if Flat_Scan then
         for Zn in 1 .. Castle.Colony.Zone_Count loop
            declare
               use type Castle.Colony.Zone_Kind;
               V : constant Castle.Colony.Zone_View := Castle.Colony.Zone_At (Zn);
               Max_Cols : constant := 40_000;
               type Row_List is array (1 .. Max_Cols) of Integer;
               type Row_List_Access is access Row_List;
               Tops : constant Row_List_Access := new Row_List;       --  every column of its ground
               F_Top, F_Path : constant Row_List_Access := new Row_List;   --  its columns beside a path's, and that path's
               N, Nf : Natural := 0;
               Zm : constant Integer := Integer (Float'Floor ((V.Lo.Z + V.Hi.Z) * 2.0));
               Rock : Natural := 0;      --  its block columns whose top is no earth (rock, a boulder, ore)
               function Ground (M : Material) return Boolean is (Is_Land (M));
               function Earth (M : Material) return Boolean is (M in Dirt | Grass | Sand | Gravel | Clay | Footpath);
               function Top (X, Y : Integer) return Integer is
               begin
                  for Z in reverse Zm - 64 .. Zm + 64 loop
                     if Ground (Castle.World_Blocks.Block_At (X, Y, Z).Mat) then
                        return Z;
                     end if;
                  end loop;
                  return Zm - 65;
               end Top;
               function Mid (K : Integer) return Float is ((Float (K) + 0.5) * 0.25);
               procedure Sort (L : in out Row_List; Count : Natural) is
               begin
                  for I in 2 .. Count loop
                     declare
                        Vv : constant Integer := L (I);
                        J  : Natural := I - 1;
                     begin
                        while J >= 1 and then L (J) > Vv loop
                           L (J + 1) := L (J);
                           J := J - 1;
                        end loop;
                        L (J + 1) := Vv;
                     end;
                  end loop;
               end Sort;
               procedure Say (What : String; Level : Integer) is
                  Cut, Fill, Moved, Both, In_Only : Natural := 0;
               begin
                  for K in 1 .. N loop
                     Cut := Natural'Max (Cut, Integer'Max (0, Tops (K) - Level));
                     Fill := Natural'Max (Fill, Integer'Max (0, Level - Tops (K)));
                     Moved := Moved + abs (Tops (K) - Level);
                  end loop;
                  for K in 1 .. Nf loop
                     if abs (F_Path (K) - Level) <= 2 then
                        Both := Both + 1;
                     elsif F_Path (K) - Level in 3 .. 4 then
                        In_Only := In_Only + 1;         --  (a drop a serf takes, and cannot climb)
                     end if;
                  end loop;
                  Put_Line ("flat scan: zone" & Zn'Image & ", " & What & " (" & Img (Float (Level + 1) * 0.25, 2) & " m): the deepest cut"
                            & Cut'Image & " blocks, the highest fill" & Fill'Image & ","
                            & Moved'Image & " blocks moved; of its front's" & Nf'Image & " block columns" & Both'Image
                            & " within two blocks of their path's," & In_Only'Image & " three or four under it");
               end Say;
            begin
               if V.Kind = Castle.Colony.Stockpile_Zone and then not V.Yard and then V.Blocks > 0 then
                  for X in Integer (Float'Floor (V.Lo.X * 4.0)) - 1 .. Integer (Float'Floor (V.Hi.X * 4.0)) + 1 loop
                     for Y in Integer (Float'Floor (V.Lo.Y * 4.0)) - 1 .. Integer (Float'Floor (V.Hi.Y * 4.0)) + 1 loop
                        if Castle.Colony.Zone_On (Mid (X), Mid (Y)) = Zn and then N < Max_Cols then
                           if not Earth (Castle.World_Blocks.Block_At (X, Y, Top (X, Y)).Mat) then
                              Rock := Rock + 1;
                           end if;
                           N := N + 1;
                           Tops (N) := Top (X, Y);
                           for D in 1 .. 4 loop
                              declare
                                 Nx : constant Integer := X + (case D is when 1 => 1, when 2 => -1, when others => 0);
                                 Ny : constant Integer := Y + (case D is when 3 => 1, when 4 => -1, when others => 0);
                              begin
                                 if Castle.Colony.On_Path (Mid (Nx), Mid (Ny)) and then Nf < Max_Cols then
                                    Nf := Nf + 1;
                                    F_Top (Nf) := Tops (N);
                                    F_Path (Nf) := Top (Nx, Ny);
                                 end if;
                              end;
                           end loop;
                        end if;
                     end loop;
                  end loop;
                  declare
                     All_Sorted : constant Row_List_Access := new Row_List'(Tops.all);
                     F_Sorted   : constant Row_List_Access := new Row_List'(F_Top.all);
                     P_Sorted   : constant Row_List_Access := new Row_List'(F_Path.all);
                  begin
                     Sort (All_Sorted.all, N);
                     Sort (F_Sorted.all, Nf);
                     Sort (P_Sorted.all, Nf);
                     Put_Line ("flat scan: zone" & Zn'Image & ":" & N'Image & " block columns of ground, from "
                               & Img (Float (All_Sorted (1) + 1) * 0.25, 2) & " to " & Img (Float (All_Sorted (N) + 1) * 0.25, 2)
                               & " m (" & Img (All_Sorted (N) - All_Sorted (1)) & " blocks)"
                               & (if Rock > 0 then "," & Rock'Image & " of them rock, a boulder or ore on top;" else ";")
                               & (if Nf = 0 then " no column of it beside a path's"
                                  else Nf'Image & " beside a path's, that path from " & Img (Float (P_Sorted (1) + 1) * 0.25, 2)
                                       & " to " & Img (Float (P_Sorted (Nf) + 1) * 0.25, 2) & " m"));
                     if Nf > 0 then
                        Say ("at the lowest of its ground beside a path", F_Sorted (1));
                        Say ("at the middle of its ground beside a path", F_Sorted ((Nf + 1) / 2));
                        Say ("at the middle of its path's columns there", P_Sorted ((Nf + 1) / 2));
                     end if;
                     Say ("at the middle of all its ground", All_Sorted ((N + 1) / 2));
                  end;
                  --  (and by the rule's own reading of each column, as the world lies now)
                  if Castle.Colony.Pile_Flat then
                     declare
                        use Castle.Colony;
                        Count : array (Flat_Column) of Natural := [others => 0];
                        Said  : Natural := 0;
                        Zq : Natural;
                        Lv : Float := 0.0;
                        Lq : Float;
                        Kd : Flat_Column;
                     begin
                        for X in Integer (Float'Floor (V.Lo.X * 4.0)) - 1 .. Integer (Float'Floor (V.Hi.X * 4.0)) + 1 loop
                           for Y in Integer (Float'Floor (V.Lo.Y * 4.0)) - 1 .. Integer (Float'Floor (V.Hi.Y * 4.0)) + 1 loop
                              Flat_Column_At (X, Y, Zq, Lq, Kd);
                              if Zq = Zn then
                                 Lv := Lq;
                                 Count (Kd) := Count (Kd) + 1;
                                 if Kd /= At_Level and then Said < 6 then
                                    Said := Said + 1;
                                    Put_Line ("flat scan: zone" & Zn'Image & ": column" & X'Image & Y'Image & " " & Kd'Image);
                                 end if;
                              end if;
                           end loop;
                        end loop;
                        Put_Line ("flat scan: zone" & Zn'Image & ", by the rule's own reading (its things at " & Img (Lv, 2) & " m):"
                                  & Count (At_Level)'Image & " block columns at its level," & Count (To_Move)'Image
                                  & " to move still," & Count (Trunk_On)'Image & " waiting for a tree to be felled,"
                                  & Count (Cart_On)'Image & " for the cart to go; left for good:" & Count (Not_Earth)'Image
                                  & " with something laid or built on top," & Count (Water_In)'Image & " with water in them,"
                                  & Count (Water_By)'Image & " beside water," & Count (Thing_Over)'Image
                                  & " with something standing over them," & Count (Too_Far)'Image & " too far off,"
                                  & Count (No_Ground)'Image & " with no ground found");
                     end;
                  end if;
                  --  (and its places, the overflow's left out: at how many rows of blocks their middles lie.  Made one
                  --  level, at one; stepped, each place by itself, at as many as its ground takes: tools/pile_flat.sh)
                  declare
                     use Castle.Colony;
                     Rows : array (1 .. 64) of Integer := [others => 0];
                     N_Rows, N_Places : Natural := 0;
                     Lo_Z, Hi_Z : Float := 0.0;
                  begin
                     for K in 1 .. Cell_Count loop
                        if Zone_Of_Cell (K) = Zn and then not Cell_At (K).Overflow then
                           declare
                              Cz : constant Float := Cell_At (K).Centre.Z;
                              Zr : constant Integer := Integer (Float'Floor ((Cz + 0.01) * 4.0));
                           begin
                              Lo_Z := (if N_Places = 0 then Cz else Float'Min (Lo_Z, Cz));
                              Hi_Z := (if N_Places = 0 then Cz else Float'Max (Hi_Z, Cz));
                              N_Places := N_Places + 1;
                              if N_Rows < Rows'Last and then not (for some J in 1 .. N_Rows => Rows (J) = Zr) then
                                 N_Rows := N_Rows + 1;
                                 Rows (N_Rows) := Zr;
                              end if;
                           end;
                        end if;
                     end loop;
                     Put_Line ("flat scan: zone" & Zn'Image & ", its places:" & N_Places'Image & " at" & N_Rows'Image
                               & " rows, from " & Img (Lo_Z, 2) & " to " & Img (Hi_Z, 2) & " m");
                  end;
                  --  (and what the band still has to make level of it: Castle.Colony.Set_Pile_Labour)
                  Put_Line ("flat scan: zone" & Zn'Image & ", the band's:" & Castle.Colony.Pile_Ground_Of (Zn)'Image
                            & " block columns of its ground still to make level; "
                            & (if V.Built then "made" else "not yet made")
                            & (if Castle.Colony.Pile_Ground_Of (Zn) > 0
                               then "; the first of them:" & Castle.Colony.Pile_Ground_Said (Zn) else ""));
               end if;
            end;
         end loop;
         declare
            G : constant Castle.Colony.Pile_Ground_Measure := Castle.Colony.Pile_Ground_Measures;
         begin
            Put_Line ("flat scan: the band made" & G.Columns'Image & " block columns of stockpiles' ground level ("
                      & G.Blocks'Image & " blocks) in" & G.Bouts'Image & " bouts," & G.Made'Image
                      & " stockpiles' ground made in all; one turned to it and went" & G.Went'Image
                      & " times, found nothing of it it could do" & G.None'Image & " times; moved by nobody:"
                      & G.At_Once'Image & " blocks (since the run began or was loaded)");
         end;
      end if;
      if Place_Stats then
         declare
            use Castle.Colony;
            use Ada.Numerics.Elementary_Functions;
            Used, Over, Under, By_Cart, Most : Natural := 0;
            C  : constant Cart_View := Cart;
         begin
            for K in 1 .. Cell_Count loop
               declare
                  V : constant Cell_View := Cell_At (K);
                  Z : constant Natural := Zone_Of_Cell (K);
                  T : constant Float := (if Z in 1 .. Zone_Count then Zone_At (Z).Turn else 0.0);
                  Zr : constant Integer := Integer (Float'Floor ((V.Centre.Z + 0.01) * 4.0)) - 1;
                  Hi, Lo : Boolean := False;
               begin
                  if V.Count > 0 and then Z in 1 .. Zone_Count and then not Zone_At (Z).Yard then
                     Used := Used + 1;
                     for Bx in Integer (Float'Floor ((V.Centre.X - 0.75) * 4.0)) .. Integer (Float'Floor ((V.Centre.X + 0.75) * 4.0)) loop
                        for By in Integer (Float'Floor ((V.Centre.Y - 0.75) * 4.0)) .. Integer (Float'Floor ((V.Centre.Y + 0.75) * 4.0)) loop
                           declare
                              Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - V.Centre.X;
                              Dy : constant Float := (Float (By) + 0.5) * 0.25 - V.Centre.Y;
                              Top : Integer := Zr - 8;
                           begin
                              if abs (Dx * Cos (T) + Dy * Sin (T)) < 0.5 and then abs (Dy * Cos (T) - Dx * Sin (T)) < 0.5 then
                                 for Zz in reverse Zr - 8 .. Zr + 8 loop
                                    if Is_Land (Castle.World_Blocks.Block_At (Bx, By, Zz).Mat) then
                                       Top := Zz;
                                       exit;
                                    end if;
                                 end loop;
                                 Hi := Hi or else Top > Zr;
                                 Lo := Lo or else Top < Zr;
                                 Most := Natural'Max (Most, abs (Top - Zr));
                              end if;
                           end;
                        end loop;
                     end loop;
                     Over := Over + (if Hi then 1 else 0);
                     Under := Under + (if Lo and then not Hi then 1 else 0);
                     if C.Here and then not C.Towed then
                        declare
                           Dx : constant Float := V.Centre.X - C.At_P.X;
                           Dy : constant Float := V.Centre.Y - C.At_P.Y;
                           A  : constant Float := Dx * Cos (C.Turn) + Dy * Sin (C.Turn);
                           Sd : constant Float := Dy * Cos (C.Turn) - Dx * Sin (C.Turn);
                        begin
                           if (abs Sd <= 0.6 and then A >= -1.1 and then A <= Cart_Shaft_M + 0.3)
                             or else (abs Sd <= 1.25 and then abs A <= 1.25)
                           then
                              By_Cart := By_Cart + 1;
                           end if;
                        end;
                     end if;
                  end if;
               end;
            end loop;
            Put_Line ("places: of" & Used'Image & " places of the stockpiles that hold something," & Over'Image
                      & " have a block column of their square metre over the place's level and" & Under'Image
                      & " others one under it (the most" & Most'Image & " blocks);" & By_Cart'Image
                      & " lie under the cart's bed, beside its wheels or under its shafts");
         end;
      end if;
      --  (and whether each place can be walked to: a way asked of the walking map from the stake to
      --  beside every open place of the stockpiles, and back)
      if Place_Stats and then Castle.Colony.Has_Stake then
         declare
            use Castle.Colony;
            use type Castle.Nav.Outcome;
            Open, No_Way, No_Way_Back, Shut, At_Cart : Natural := 0;
            Said : Natural := 0;
            Cv : constant Cart_View := Castle.Colony.Cart;
            --  (where the cart stands nobody walks: under its bed, beside its wheels, under its shafts)
            function By_Cart (P : Castle.Math.Vec3) return Boolean is
               use Ada.Numerics.Elementary_Functions;
               Dx : constant Float := P.X - Cv.At_P.X;
               Dy : constant Float := P.Y - Cv.At_P.Y;
               A  : constant Float := Dx * Cos (Cv.Turn) + Dy * Sin (Cv.Turn);
               Sd : constant Float := Dy * Cos (Cv.Turn) - Dx * Sin (Cv.Turn);
            begin
               return Cv.Here and then not Cv.Towed
                 and then ((abs Sd <= 0.6 and then A >= -1.1 and then A <= Cart_Shaft_M + 0.3)
                           or else (abs Sd <= 1.25 and then abs A <= 1.25));
            end By_Cart;
         begin
            for K in 1 .. Cell_Count loop
               declare
                  V : constant Cell_View := Cell_At (K);
                  Z : constant Natural := Zone_Of_Cell (K);
               begin
                  if Z in 1 .. Zone_Count and then not Zone_At (Z).Yard and then not V.Overflow then
                     if V.Closed then
                        Shut := Shut + 1;
                     else
                        Open := Open + 1;
                        if Castle.Nav.Plan (Stake, V.Centre).Result /= Castle.Nav.Found then
                           No_Way := No_Way + 1;
                           if By_Cart (V.Centre) then
                              At_Cart := At_Cart + 1;
                           elsif Said < 12 then
                              Said := Said + 1;
                              Put_Line ("places: no way from the stake to the place at " & Img (V.Centre.X, 2) & ", "
                                        & Img (V.Centre.Y, 2) & ", " & Img (V.Centre.Z, 2) & " (zone" & Z'Image
                                        & (if V.Count > 0 then ", something lies there)" else ")"));
                           end if;
                        elsif Castle.Nav.Plan (V.Centre, Stake).Result /= Castle.Nav.Found then
                           No_Way_Back := No_Way_Back + 1;
                        end if;
                     end if;
                  end if;
               end;
            end loop;
            Put_Line ("places: of" & Open'Image & " open places of the stockpiles," & No_Way'Image
                      & " have no way to them from the stake (" & Img (At_Cart) & " of them where the cart stands) and"
                      & No_Way_Back'Image & " others none back to it;" & Shut'Image & " places are closed");
         end;
      end if;
      if Carcass_Stats then
         declare
            use Castle.Colony;
         begin
            for K in 1 .. Cell_Count loop
               declare
                  C : constant Cell_View := Cell_At (K);
               begin
                  if C.Fresh_Lb > 0 then
                     Put_Line ("fresh: zone" & Zone_Of_Cell (K)'Image & " place" & K'Image
                               & " fresh" & C.Fresh_Lb'Image & " of" & C.Count'Image & " lb");
                  end if;
               end;
            end loop;
            Put_Line ("carcasses:" & Kills'Image & " deer killed;" & Carcass_Lay_N'Image
                      & " times a whole deer lay on a stockpile's ground," & Carcass_Lay_S'Image
                      & " colony seconds in all, the longest" & Carcass_Longest'Image
                      & " s; laid down unbutchered (of those on a stockpile's ground): its carrier given another job"
                      & Carcasses_Dropped (No_Hunter_Now)'Image & " (" & Img (Carcasses_Dropped (No_Hunter_Now, True))
                      & "), no room to butcher it and hungry or night" & Carcasses_Dropped (No_Room_For_It)'Image & " ("
                      & Img (Carcasses_Dropped (No_Room_For_It, True)) & "), no way there"
                      & Carcasses_Dropped (No_Way_Home)'Image & " (" & Img (Carcasses_Dropped (No_Way_Home, True))
                      & "), its carrier died" & Carcasses_Dropped (Its_Carrier_Died)'Image & " ("
                      & Img (Carcasses_Dropped (Its_Carrier_Died, True)) & ")");
         end;
      end if;
      if Builder_Stats then
         Put_Line ("in the ground:" & In_Ground_S'Image & " serf-seconds standing still with a block in one's own block column at"
                   & " one's feet or the row over them (" & In_Ground_Level'Image & " of them making a site's ground ready,"
                   & In_Ground_Lay'Image & " a builder's at anything else), in" & In_Ground_Runs'Image
                   & " times; the longest" & In_Ground_Longest'Image & " s, the deepest" & In_Ground_Deepest'Image & " blocks;"
                   & Castle.Colony.Stood_On_Fill'Image & " times someone was stood on earth just filled in round it");
         Put_Line ("helping:" & Help_S'Image & " serf-seconds spent as a builder of a house another builds too; the most builders"
                   & " at one house at once" & Help_Most_Seen'Image & "; the storehouse "
                   & (if Store_Stood_S > 0 then "stood after " & Img (Float (Store_Stood_S) / 1440.0, 2) & " days" else "does not stand"));
         for Store in Boolean loop
            Put_Line ("ground work, " & (if Store then "the storehouse's" else "the hovels'") & ":"
                      & Walks (Store).Pieces'Image & " pieces worked in" & Walks (Store).Work_S'Image & " s; "
                      & Img (Float (Walks (Store).M), 0) & " m walked to them in" & Walks (Store).Walk_S'Image & " s, "
                      & Img (Float (Walks (Store).M) / Float (Natural'Max (1, Walks (Store).Pieces)), 2) & " m a piece;"
                      & Walks (Store).Next_N'Image & " begun within a minute of the piece before, "
                      & Img (Float (Walks (Store).Next_M) / Float (Natural'Max (1, Walks (Store).Next_N)), 2)
                      & " m from where that one was worked from on the average," & Walks (Store).Far_N'Image
                      & " of them more than 3 m");
         end loop;
      end if;
      if Haul_Stats then
         Put_Line ("hauling:" & Haul_Loads'Image & " loads put down, carried " & Img (Float (Haul_M / 1000.0), 1)
                   & " km in all, " & Img (Float (Haul_M) / Float (Natural'Max (1, Haul_Loads)), 1) & " m a load");
      end if;
      if Leaf_Stats then
         Leaf.Report;
      end if;
      if Level_Stats then
         declare
            use Castle.Colony;
            function Rows (P : Path_Rows) return String is
              (if P.N = 0 then "none read"
               else Img (P.Lo) & "/" & Img (P.Mid) & "/" & Img (P.Hi) & " (" & Img (P.Laid) & " of " & Img (P.N) & " laid)");
            function Row (R : Integer) return String is (if R < 0 then "-" else Img (R));
            function Earth (T : Earth_Tally) return String is
              (Img (T.Cut_C) & " cut " & Img (T.Fill_C) & " filled of " & Img (T.Columns) & " columns, "
               & Img (T.Cut) & " / " & Img (T.Fill) & " blocks, deepest fill " & Img (T.Deep));
            function Under (U : Under_Count) return String is
              (Img (U (1)) & " " & Img (U (2)) & " " & Img (U (3)) & " " & Img (U (4)) & " " & Img (U (5)) & " "
               & Img (U (6)) & " " & Img (U (7)) & " " & Img (U (8)) & " " & Img (U (9)));
            --  (a floor against a row of its path as laid)
            function Against (Floor : Integer; P : Path_Rows; Row : Integer; Where : String) return String is
              (if P.Laid = 0 then "its path " & Where & " is not laid"
               elsif Floor < Row then "UNDER its path " & Where & " by " & Img (Row - Floor)
               elsif Floor > Row then "over its path " & Where & " by " & Img (Floor - Row)
               else "level with its path " & Where);
            --  (what the rule of a zone's level makes of it: the script's word for a miss is "would raise")
            function Rule (L : Level_View) return String is
              ("; the rule: "
               & (case L.Why is
                     when Unread      => "not read",
                     when No_Path     => "no path read",
                     when Level_With  => "at its path's row",
                     when Over_Path   => "over its path's row, cut into the rise as before",
                     when Raised | Raised_Near =>
                       (if L.Floor = L.To then "RAISED from " & Row (L.Was) & " to " & Row (L.To)
                        else "would raise it from " & Row (L.Was) & " to " & Row (L.To) & " (it is off, or was when this was begun)")
                       & (if L.Why = Raised_Near then ", one block under its path's row (that row itself is more than holes filled)"
                          else ""),
                     when Too_Deep    => "left, a slope: at its path's row a column is filled " & Img (L.At_Path.Deep) & " deep",
                     when Earth_Short => "left, a slope: at its path's row the fill takes "
                                         & Img (L.At_Path.Fill - L.At_Path.Cut) & " blocks more than is dug off",
                     when Path_Climbs => "left: its path climbs along its front"));
         begin
            Put_Line ("zones' ground against their paths (rows of blocks, a quarter metre each; of a path's block columns"
                      & " the lowest / the middle one / the highest):");
            for K in 1 .. House_Count when Granary_Of (House_At (K).Zone) /= K loop
               declare
                  V  : constant House_View := House_At (K);
                  L  : constant Level_View := House_Level (K);
                  St : constant Boolean := Castle.Buildings."=" (V.Kind, Castle.Buildings.Storehouse);
                  D  : constant Path_Rows := House_Path_Door (K);
                  Dr : constant Path_Rows := House_Path_Drawn (K);
                  E1 : constant Path_Rows := House_Path_Door (K, 1);
                  E2 : constant Path_Rows := House_Path_Door (K, 2);
                  --  (a hovel drawn turned whose way was trodden as drawn: judged where that comes to its path)
                  J  : constant Path_Rows := (if not St and then Dr.N > 0 then Dr else D);
                  Top : constant Integer :=
                    Integer'Max ((if D.Laid > 0 then D.Mid else -1),
                                 Integer'Max ((if E1.Laid > 0 then E1.Mid else -1), (if E2.Laid > 0 then E2.Mid else -1)));
               begin
                  Put_Line ("  level: " & (if St then "storehouse" else "hovel") & K'Image & " (" & V.Phase'Image
                            & ", its door at " & Img (V.Door.X, 1) & " " & Img (V.Door.Y, 1)
                            & (if V.Turn /= 0.0 then ", turned" else "") & "): floor " & Row (L.Floor)
                            & (if not L.Known then " (original ground survey unavailable after load)"
                               elsif St
                               then (if L.By_Path then ", given by its path" else ", chosen by the land")
                                    & "; its path at the middle and the two ends of its front: as the land lay "
                                    & Row (L.Land (0)) & " " & Row (L.Land (1)) & " " & Row (L.Land (2)) & ", to be laid "
                                    & Row (L.To_Be (0)) & " " & Row (L.To_Be (1)) & " " & Row (L.To_Be (2))
                               else "; its path at its door: as the land lay " & Row (L.Land (0)) & ", to be laid "
                                    & Row (L.To_Be (0))
                                    & (if L.To_Be (1) >= 0 then ", where its way as drawn comes to it " & Row (L.To_Be (1))
                                       else "")
                                    & (if L.Lot_Floor >= 0 and then L.Lot_Floor /= L.Floor
                                       then " (its lot was LAID OUT FOR ANOTHER FLOOR, " & Row (L.Lot_Floor) & ")"
                                       else ""))
                            & (if St then "; as laid at the middle " & Rows (D) & ", at the ends " & Rows (E1) & " and " & Rows (E2)
                               else "; as laid " & Rows (D)
                                    & (if Dr.N > 0 then ", where its way as drawn comes to it " & Rows (Dr) else ""))
                            & "; along its front as laid " & Rows (House_Path_Front (K)) & "; "
                            & (if St then (if Top < 0 then "its path is not laid"
                                           elsif L.Floor < Top then "UNDER its path where that is highest by " & Img (Top - L.Floor)
                                           elsif L.Floor > Top then "over its path where that is highest by " & Img (L.Floor - Top)
                                           else "level with its path where that is highest")
                               else Against (L.Floor, J, J.Mid, "at its door"))
                            & (if L.Known
                               then "; as made: " & Earth (L.At_Floor)
                                    & (if L.Row >= 0
                                       then "; at its path's row " & Row (L.Row) & ": " & Earth (L.At_Path)
                                            & ", columns one row under it, two, ... nine or more: " & Under (L.Under)
                                       else "")
                                    & Rule (L)
                               else "")
                            & ";" & V.Got (Stone)'Image & " stones in its ground");
               end;
            end loop;
            if Stable > 0 and then Stable_Floor >= 0 then
               declare
                  L : constant Level_View := Stable_Level;
                  P : constant Path_Rows := Stable_Path_Front;
               begin
                  Put_Line ("  level: stable: floor " & Row (Stable_Floor)
                            & (if L.Known
                               then "; its path along its front, to be laid " & Row (L.To_Be (1)) & "/" & Row (L.To_Be (0))
                                    & "/" & Row (L.To_Be (2))
                               else " (placed before this run: not read)")
                            & "; as laid " & Rows (P) & "; " & Against (Stable_Floor, P, P.Mid, "at the middle one of its rows")
                            & ", " & Against (Stable_Floor, P, P.Hi, "where that is highest")
                            & (if L.Known
                               then "; as made: " & Earth (L.At_Floor)
                                    & (if L.Row >= 0
                                       then "; at its path's highest row " & Row (L.Row) & ": " & Earth (L.At_Path)
                                            & ", columns one row under it, two, ... nine or more: " & Under (L.Under)
                                       else "")
                                    & Rule (L)
                               else ""));
               end;
            end if;
         end;
      end if;
      if Walk_Stats then
         Put_Line ("walked:" & Integer'Image (Integer (Walk_On_M + Walk_Beside + Walk_Else)) & " m in all;"
                   & Integer'Image (Integer (Walk_On_M)) & " m on a path's own ground,"
                   & Integer'Image (Integer (Walk_Beside)) & " m within 4 m of one and not on it,"
                   & Integer'Image (Integer (Walk_Else)) & " m elsewhere");
      end if;
      if Castle.Colony.Bed_Freed > 0 then
         Put_Line ("shut in by a cart set down, and stood on ground with a way home:" & Castle.Colony.Bed_Freed'Image);
      end if;
      if Verge_Stats then
         declare
            V : constant Castle.Colony.Path_Verge_View := Castle.Colony.Path_Verge_Count;
         begin
            Put_Line ("between the paths and the zones beside them (within a metre):" & V.Columns'Image
                      & " block columns that are nobody's;" & V.Laid'Image & " at their path's row and trodden,"
                      & V.Stepped'Image & " trodden off that row," & V.Left'Image & " earth still to lay,"
                      & V.Bank'Image & " left as a bank," & V.Standing'Image
                      & " left for what stands there; laid by the rule" & V.Made'Image
                      & (if Castle.Colony.Path_Verge then "" else " (the rule is off, --no-path-verge)"));
         end;
      end if;
      if Sheer_Stats then
         --  (laid stone standing sheer for more than a lift, at every zone, whatever builds its walls: the rule
         --  set's first count, read from the ground; 2026-12-13)
         for Zn in 1 .. Castle.Colony.Zone_Count loop
            declare
               Vw : constant Castle.Colony.Zone_View := Castle.Colony.Zone_At (Zn);
               S  : constant Castle.Colony.Zone_Sheer_View := Castle.Colony.Zone_Sheer_Count (Zn);
            begin
               if Vw.Blocks > 0 then
                  Put_Line ("stone sheer at the end: zone" & Zn'Image & ", " & Vw.Kind'Image
                            & (if Vw.Yard then " (the stockyard)" else "") & ":" & S.Stone'Image
                            & " block columns topped with laid stone on it or by it;" & S.Sheer'Image
                            & " of them stand more than a lift (a metre) over one squarely beside them"
                            & (if S.Sheer > 0
                               then " (a face of two lifts" & S.Lifts (2)'Image & ", of three" & S.Lifts (3)'Image
                                 & ", of four or more" & S.Lifts (4)'Image & "; the highest" & S.Most'Image
                                 & " blocks, block column" & S.Most_X'Image & S.Most_Y'Image & ")"
                               else "")
                            & (if S.Site_Back + S.Site_Up > 0
                               then "; of a house's site" & Natural'Image (S.Site_Back + S.Site_Up) & ":" & S.Site_Back'Image
                                 & " over its own ground (the land held back)," & S.Site_Up'Image
                                 & " over ground not its own (the site held up)"
                               else "")
                            & (if S.Sheer > 0
                               then ";" & S.Stair'Image & " of the sheer a step of a stair, its landing by the path or a"
                                 & " column of the flight's block level with a step (the flight's own flank over the floor"
                                 & " beside it)"
                               else ""));
                  if S.Site_Back + S.Site_Up > 0 then
                     declare
                        use Castle.Colony;
                        function Said (C : Sheer_Beyond_Count) return String is
                          (C (Beyond_Nobody)'Image & " nobody's ground," & C (Beyond_Own_Zone)'Image & " its own zone's that is no site,"
                           & C (Beyond_Other_Zone)'Image & " another zone's," & C (Beyond_Path)'Image & " a path's strip,"
                           & C (Beyond_Strip)'Image & " a strip kept for a wall," & C (Beyond_Earlier_Site)'Image
                           & " an earlier house's site," & C (Beyond_Later_Site)'Image & " a later house's");
                     begin
                        Put_Line ("  sheer beyond: zone" & Zn'Image & ": what lies straight out from them, a side a line: the land"
                                  & " held back:" & Said (S.Back_Beyond));
                        Put_Line ("  sheer beyond: zone" & Zn'Image & ": the site held up:" & Said (S.Up_Beyond));
                     end;
                  end if;
               end if;
            end;
         end loop;
         --  (and every hovel's ground against its plan as that reads now: a site keeps nothing, so what is
         --  built must read as built; 2026-12-14.  The storehouse's, whose yard is laid over its ground, apart)
         declare
            use type Castle.Colony.House_Phase;
            use type Castle.Buildings.Building_Kind;
            Ready, To_Make, Off, Off_Houses, Store_Off : Natural := 0;
            Which : Ada.Strings.Unbounded.Unbounded_String;
         begin
            for H in 1 .. Castle.Colony.House_Count
              when Castle.Colony.Granary_Of (Castle.Colony.House_At (H).Zone) /= H
            loop
               if Castle.Colony.House_At (H).Phase = Castle.Colony.Ground
                 and then Castle.Colony.House_At (H).Kind /= Castle.Buildings.Storehouse
               then
                  To_Make := To_Make + 1;
               elsif Castle.Colony.House_At (H).Phase /= Castle.Colony.Ground then
                  declare
                     N : constant Natural := Castle.Colony.Site_Off_Plan (H);
                  begin
                     if Castle.Colony.House_At (H).Kind = Castle.Buildings.Storehouse then
                        Store_Off := Store_Off + N;
                     else
                        Ready := Ready + 1;
                        if N > 0 then
                           Off := Off + N;
                           Off_Houses := Off_Houses + 1;
                           Ada.Strings.Unbounded.Append (Which, " house" & H'Image & ":" & N'Image & ";");
                        end if;
                     end if;
                  end;
               end if;
            end loop;
            Put_Line ("landing walls: lifted" & Castle.Colony.Landing_Blocks_Lifted'Image
                      & " blocks, laid" & Castle.Colony.Landing_Blocks_Laid'Image & " across the lane");
            Put_Line ("sites at the end:" & Ready'Image & " hovels with their ground ready," & To_Make'Image
                      & " with it still to make;" & Off'Image
                      & " block columns of their sites, or of the land their walls take, are not as their plan has"
                      & " them now (at" & Off_Houses'Image & " hovels:" & Ada.Strings.Unbounded.To_String (Which)
                      & "); the storehouse's" & Store_Off'Image
                      & (if Castle.Colony.Site_Steps then "" else " (their walls not stepped, --no-site-steps)"));
         end;
      end if;
      if Join_Stats then
         --  (how two paths meet, 2026-12-13: every pair of trodden block columns squarely beside each other, by
         --  what the two are to the paths; the rule set's rule 6)
         declare
            V : constant Castle.Colony.Path_Join_View := Castle.Colony.Path_Join_Count;
            procedure Say (What : String; R : Castle.Colony.Path_Join_Row) is
            begin
               Put_Line ("  joins: " & What & ":" & R.Pairs'Image & " pairs;" & R.Level'Image & " at one row,"
                         & R.Step'Image & " a block apart," & R.Jump'Image & " two blocks or more"
                         & (if R.Most >= 2 then " (the most" & R.Most'Image & ", at block column" & R.Most_X'Image
                              & R.Most_Y'Image & ")" else ""));
            end Say;
         begin
            Put_Line ("how the paths meet (pairs of trodden block columns beside each other along a path's way or straight across it, no zone's):");
            Say ("two paths side by side, across the join", V (Castle.Colony.Join_Beside));
            Say ("two side by side, one of them the square's own path or topped with stone", V (Castle.Colony.Join_Beside_Held));
            Say ("where two cross or one turns", V (Castle.Colony.Join_Crossing));
            Say ("one path's end against another's side", V (Castle.Colony.Join_Meeting));
            Say ("within one path, across it", V (Castle.Colony.Join_Across));
            Say ("within one path, along it", V (Castle.Colony.Join_Along));
         end;
      end if;
      if Width_Stats then
         --  (paths lie side by side, 2026-12-09: every stretch looked at each half metre of its length; "one"
         --  under 1.5 m across, "two" from 1.5 to 2.5 m, "more" over that: a crossing, or three)
         declare
            One_M, Two_M, More_M : Float := 0.0;
            N_Two : Natural := 0;
         begin
            for K in 1 .. Castle.Colony.Path_Count loop
               declare
                  A  : constant Castle.Math.Vec3 := Castle.Colony.Path_End (K, False);
                  Bb : constant Castle.Math.Vec3 := Castle.Colony.Path_End (K, True);
                  L  : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((Bb.X - A.X) ** 2 + (Bb.Y - A.Y) ** 2);
                  D  : Float := 0.25;
                  Lo : Float := Float'Last;
                  Hi : Float := 0.0;
                  Two_Here : Float := 0.0;
               begin
                  while D < L loop
                     declare
                        W : constant Float := Castle.Colony.Path_Across (K, D);
                     begin
                        Lo := Float'Min (Lo, W);
                        Hi := Float'Max (Hi, W);
                        if W < 1.5 then
                           One_M := One_M + 0.5;
                        elsif W <= 2.5 then
                           Two_M := Two_M + 0.5;
                           Two_Here := Two_Here + 0.5;
                        else
                           More_M := More_M + 0.5;
                        end if;
                     end;
                     D := D + 0.5;
                  end loop;
                  if Two_Here > 0.0 then
                     N_Two := N_Two + 1;
                     Put_Line ("  width: the path from " & Img (A.X, 2) & " " & Img (A.Y, 2) & " to " & Img (Bb.X, 2) & " "
                               & Img (Bb.Y, 2) & ": " & Img (Lo, 2) & " to " & Img (Hi, 2) & " m of path across it, "
                               & Img (Two_Here, 1) & " m of its " & Img (L, 1) & " m beside another");
                  end if;
               end;
            end loop;
            Put_Line ("path widths:" & Castle.Colony.Path_Count'Image & " stretches; " & Img (One_M, 1)
                      & " m of them one path across, " & Img (Two_M, 1) & " m two side by side (" & N_Two'Image
                      & " stretches), " & Img (More_M, 1) & " m more (a crossing)"
                      & (if Castle.Colony.Paths_Beside then "" else " (--no-paths-beside)"));
         end;
      end if;
      if Edge_Stats then
         declare
            use Castle.Colony;
            V : constant Zone_Edge_View := Zone_Edge_Count;
         begin
            for K in Zone_Kind loop
               for Yard in Boolean loop
                  if V (K, Yard).Zones > 0 then
                     declare
                        E : Zone_Edge_Row renames V (K, Yard);
                     begin
                        Put_Line ("at the edge of "
                                  & (case K is
                                        when Stockpile_Zone => (if Yard then "the stockyard" else "a stockpile"),
                                        when Camp_Zone => "the camp",
                                        when Habitation_Zone => "housing",
                                        when Fisher_Zone => "the fisher's hut",
                                        when Stable_Zone => "the stable")
                                  & " (" & E.Zones'Image & " ):" & E.Sides'Image & " sides of its block columns face ground not its own;"
                                  & E.Over'Image & " with the land beside more than a block over," & E.Under'Image
                                  & " more than a block under; of those" & E.Stone'Image & " laid stone,"
                                  & E.Rock'Image & " rock or boards," & E.Bare'Image & " bare earth"
                                  & (if E.Bare > 0
                                     then " (" & E.Bare_By_Path'Image & " of them by a path; the highest"
                                          & E.Bare_Most'Image & " blocks, at" & Integer'Image (Integer (E.First_X * 100.0))
                                          & Integer'Image (Integer (E.First_Y * 100.0)) & " cm, step" & E.First_Step'Image
                                          & ", its top " & E.First_Top'Image & " under " & E.First_On'Image & ";"
                                          & E.Bare_Top_Only'Image & " of them earth at the top alone," & E.Bare_Grown'Image
                                          & " with a bush, a trunk or a boulder on the top)"
                                     else ""));
                     end;
                  end if;
               end loop;
            end loop;
            --  (and of the stable, the land squarely beside its ground: what of it is a wall's, and what tops it)
            if Stable > 0 then
               declare
                  C : constant Rim_Count := Pile_Rim_Count (Stable);
                  P : constant Pen_View := Pen_At;
               begin
                  Put_Line ("beside the stable:" & C.Columns'Image & " block columns squarely beside its ground;"
                            & C.Banked'Image & " with the land over its level, a wall's:" & C.Stone'Image
                            & " stone to the top," & C.Path_Over'Image & " a path's footpath over the stone,"
                            & C.Rock'Image & " stone and rock with no earth in them," & C.Earth'Image
                            & " earth showing; its walls" & P.Wall_Blocks'Image & " blocks," & P.Wall_Laid'Image
                            & " laid; a tree rooted beside it read "
                            & (if Stable_Roots then "at its foot" else "two blocks low (--no-stable-roots)"));
                  --  (and, its walls stepped in a strip of their own, Set_Stable_Rim: the strip's lines)
                  if Zone_At (Stable).Rim > 0 then
                     Put_Steps ("at the end", Stable, Zone_At (Stable).Stepped, C);
                  end if;
               end;
            end if;
         end;
      end if;
      if Drawn_Stats then
         Put_Line ("drawn through a building's turn (a building at 45 degrees" & (if Castle.Colony.Build_Drawn then
                   ", built where it is drawn" else ", built by its blocks as they stand, --no-build-drawn")
                   & "): a house's builder" & Thru_House_S'Image & " member-seconds, one at the stable's building"
                   & Thru_Stable_S'Image & "; in a wall of the stable's building as drawn while it was built"
                   & Stable_Build_Wall_S'Image & " serf-seconds");
      end if;
      if Stable_Stats_On then
         declare
            C : constant Castle.Colony.Verge_Count := Castle.Colony.Stable_Verge_Count;
         begin
            Put_Line ("between the stable and a path beside it (within a metre of its sides and back):" & C.Columns'Image
                      & " block columns that are nobody's," & C.Laid'Image & " of them at the path's row and trodden or paved,"
                      & C.Bank'Image & " left as a bank");
         end;
         Put_Line ("the stable's bouts: levelling its ground" & Stable_Level_S'Image & " member-seconds, a shovel shown in"
                   & Stable_Level_Shovel_S'Image & "; laying its blocks" & Stable_Lay_S'Image
                   & " member-seconds, a shovel shown in" & Stable_Lay_Shovel_S'Image & " (as it was, --no-earth-shovels:"
                   & Stable_Lay_Dig_S'Image & ")");
         declare
            V : constant Castle.Colony.Stable_Stats_View := Castle.Colony.Stable_Stats;
         begin
            if V.Aslant then
               Put_Line ("the stable beside a path at 45 degrees: "
                         & (if V.Walked then "it stands, walked where its building is drawn for" & Stable_Walked_S'Image
                                             & " s: in a wall of it as drawn, serf-seconds" & Stable_Wall_S'Image
                                             & ", horse-seconds" & Stable_Horse_S'Image
                            else "it does not stand yet")
                         & "; its ground" & V.Columns'Image & " block columns," & V.Off_Level'Image
                         & " off its level; its " & (if V.Banked > 0 then "fence and bank" else "fence")
                         & V.Fence'Image & " block columns in" & V.Fence_Pieces'Image
                         & " piece(s) side to side; where its building's blocks stand, and a block round,"
                         & V.Stand'Image & " block columns," & V.Stand_Off'Image
                         & " of them not the zone's, in the yard or on the fence;" & V.Clash'Image
                         & " fence, trough or bed columns where a wall of it stands; its trough" & V.Trough'Image
                         & " block columns, within " & Img (V.Trough_Off, 2) & " m of the middle of its place as drawn;"
                         & V.Map_Fence'Image
                         & " fence columns in a cell the walking map takes from where it stands; its corners drawn within "
                         & Img (V.Drawn_Off, 3) & " m of the plan's");
            else
               Put_Line ("the stable beside a path at 45 degrees: none");
            end if;
         end;
      end if;
      if Tent_Stats then
         Put_Line ("tent steps: comparisons" & Comparisons'Image & " over beds" & Mat_Ticks'Image
                   & " by a post" & Post_Ticks'Image & " nearest "
                   & (if Comparisons = 0 then "none" else Img (Ada.Numerics.Elementary_Functions.Sqrt (Nearest_Post), 4))
                   & " curtain" & Cloth_Ticks'Image & " guy" & Guy_Ticks'Image);
         Put_Line ("camp horses:" & Tied_Count'Image & " tied, canvas contacts" & In_Canvas'Image
                   & " longest free step " & Img (Horse_Step, 4));
      end if;
      if Turn_Stats then
         if Castle.Colony.Household_Start then
            declare
               Tents : constant Castle.Colony.Tent_List := Castle.Colony.Camp_Tents;
            begin
               for K in Tents'Range loop
                  declare
                     T : Castle.Colony.Tent_View renames Tents (K);
                  begin
                     if T.Bedded > 0 then
                        Put_Line ("pitch:" & K'Image & " places" & T.Places'Image & " beds" & T.Bedded'Image
                                  & " occupied" & T.Occupied'Image & " at " & Img (T.Centre.X, 3) & " " & Img (T.Centre.Y, 3)
                                  & " outward " & Img (T.Outward.X, 4) & " " & Img (T.Outward.Y, 4));
                     end if;
                  end;
               end loop;
            end;
            for I in 1 .. Castle.Colony.Members loop
               declare
                  B : constant Castle.Colony.Bed_View := Castle.Colony.Camp_Bed (I);
               begin
                  if B.Made then
                     Put_Line ("pallet: member" & I'Image & " household" & Castle.Colony.Household_Of (I)'Image
                               & " feet " & Img (B.Feet.X, 3) & " " & Img (B.Feet.Y, 3)
                               & " toward " & Img (B.Toward.X, 3) & " " & Img (B.Toward.Y, 3)
                               & " sheaves" & Castle.Colony.Camp_Bed_Straw (I)'Image & " by fire " & B.By_Fire'Image);
                  end if;
               end;
               if Castle.Colony.Housed (I) then
                  declare
                     H : constant Positive := Castle.Colony.Home_Of (I);
                     B : constant Castle.Colony.Bed_View := Castle.Colony.Sleeping_Place (I);
                  begin
                     Put_Line ("bed: house" & H'Image & " member" & I'Image
                               & " at " & Img (B.Feet.X, 2) & " " & Img (B.Feet.Y, 2) & " " & Img (B.Feet.Z, 2)
                               & " made " & B.Made'Image & " route " & Bed_Way (H, Castle.Colony.House_At (H), B.Feet));
                  end;
               end if;
            end loop;
         end if;
         Put_Line ("houses drawn turned (fitted terraces include the whole drawn footprint):");
         for K in 1 .. Castle.Colony.House_Count loop
            declare
               V : constant Castle.Colony.House_View := Castle.Colony.House_At (K);
            begin
               --  (a storehouse's pieces: what of its yard is drawn as its design has it)
               if Castle.Buildings."=" (V.Kind, Castle.Buildings.Storehouse) then
                  declare
                     P : constant Castle.Colony.Yard_Pieces_View := Castle.Colony.Yard_Pieces (K);
                     Planks, Rows, Of_Rows : Natural := 0;
                  begin
                     for R in 1 .. P.N_Rails loop
                        if P.Rails (R).Plank then
                           Planks := Planks + 1;
                        end if;
                     end loop;
                     for C in 1 .. P.N_Roofs loop
                        Rows := Rows + P.Roofs (C).Smoothed;
                        Of_Rows := Of_Rows + P.Roofs (C).Rows;
                     end loop;
                     Put_Line ("  the storehouse's pieces: " & Img (P.N_Rails - Planks) & " rails and " & Img (Planks)
                               & " planks over its gateways drawn as laid; " & Img (P.N_Roofs) & " coverings' roofs, "
                               & Img (Rows) & " of their" & Of_Rows'Image & " rows smoothed");
                  end;
               end if;
               if V.Yard_Turned then
                  declare
                     G : constant Castle.Colony.Drawn_Ground := Castle.Colony.Yard_Ground (K);
                     T : Turn_Rec renames Turn_Was (K);
                  begin
                     Put_Line ("  the storehouse, drawn turned on a stockyard along its path (" & V.Phase'Image & ","
                               & V.Blocks'Image & " blocks in its blueprint):"
                               & G.Columns'Image & " columns of ground," & G.Off'Image
                               & " not at their level (the most" & G.Most_Off'Image & " rows off)," & G.Grown'Image
                               & " with something growing over; walked where it is drawn for" & T.Walked_S'Image
                               & " s: in serf-seconds, within it" & T.Within_S'Image & ", where its blocks stand"
                               & T.On_Blocks_S'Image & ", in a wall as drawn" & T.In_Wall_S'Image & ";"
                               & (if T.Build_Wall_S > 0 then " while its walls went up" & T.Build_Wall_S'Image & " more;" else "")
                               & V.Got (Castle.Colony.Stone)'Image & " stones in its ground");
                  end;
               elsif V.Turn /= 0.0 then
                  declare
                     G : constant Castle.Colony.Drawn_Ground := Castle.Colony.House_Drawn_Ground (K);
                     T : Turn_Rec renames Turn_Was (K);
                  begin
                     Put_Line ("  house" & K'Image & " (" & V.Phase'Image & ", its door at " & Img (V.Door.X, 1) & " "
                               & Img (V.Door.Y, 1) & (if V.Owner > 0 then ", " & Castle.Colony.Name_Of (V.Owner) & "'s" else "")
                               & "):" & G.Columns'Image & " columns,"
                               & G.Off'Image & " not at its pad's level (the most" & G.Most_Off'Image & " rows off),"
                               & G.Grown'Image & " with something growing over; there, in serf-seconds: its builder"
                               & T.Builder_S'Image & ", its owner" & T.Owner_S'Image & ", others" & T.Other_S'Image
                               & " (" & T.Other_Stood_S'Image & " of them in the" & T.Stood_S'Image & " s it stood);"
                               & V.Got (Castle.Colony.Stone)'Image & " stones in its ground"
                               & (if T.Walked_S > 0
                                  then "; walked where it is drawn for" & T.Walked_S'Image & " s: within it"
                                       & T.Within_S'Image & ", where its blocks stand" & T.On_Blocks_S'Image
                                       & ", in a wall as drawn" & T.In_Wall_S'Image
                                       & (if T.Build_Wall_S > 0 then "; while its walls went up" & T.Build_Wall_S'Image & " more" else "")
                                  else "")
                               & "; a way from the stake to its bed: " & Bed_Way (K, V, V.Bed)
                               & (if V.Has_Second_Bed then "; to its second bed: " & Bed_Way (K, V, V.Second_Bed) else ""));
                  end;
               end if;
            end;
         end loop;
      end if;
      if Work_Stats then
         Put_Line ("gatherers, porters and hunters, in serf-hours by what each was doing (an hour or more):");
         loop
            declare
               Best : Natural := 0;
            begin
               for K in 1 .. N_Work loop
                  if Work_Said (K).S > 0 and then (Best = 0 or else Work_Said (K).S > Work_Said (Best).S) then
                     Best := K;
                  end if;
               end loop;
               exit when Best = 0 or else Work_Said (Best).S < 60;
               Put_Line ("  " & Img (Float (Work_Said (Best).S) / 60.0, 1) & "  " & To_String (Work_Said (Best).Text));
               Work_Said (Best).S := 0;
            end;
         end loop;
      end if;
      if Tree_Stats then
         Put_Trees (Ways => True);
         Put_Line ("foresters, in serf-hours by what each was doing:");
         loop
            declare
               Best : Natural := 0;
            begin
               for K in 1 .. N_Said loop
                  if Said (K).S > 0 and then (Best = 0 or else Said (K).S > Said (Best).S) then
                     Best := K;
                  end if;
               end loop;
               exit when Best = 0 or else Said (Best).S < 30;
               Put_Line ("  " & Img (Float (Said (Best).S) / 60.0, 1) & "  " & To_String (Said (Best).Text));
               Said (Best).S := 0;
            end;
         end loop;
      end if;
      if Stair_Stats then
         declare
            C : constant Castle.Colony.Landing_Count := Castle.Colony.Stair_Landings;
         begin
            Put_Line ("stairs at the end:" & C.Ways'Image & " ways from a door to its path, or stairs of the square, with their path"
                      & " laid before them;" & C.Stairs'Image & " of them a stair (the path more than a block off the floor);"
                      & C.Uneven'Image & " land on a path that does not lie at one row across their width," & C.Uneven_Stairs'Image
                      & " of those a stair (the most" & C.Most'Image & " blocks); of the square's" & C.Square_Stairs'Image
                      & " stairs" & C.Square_Uneven'Image & " so"
                      & (if C.Uneven > 0 then "; the first at " & Img (C.First_X, 2) & ", " & Img (C.First_Y, 2) else ""));
         end;
      end if;
      if Site_Map then
         declare
            use Castle.Colony;
            function Mark (P : Vec3) return String is
              (" " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 2));
         begin
            Put_Line ("site samples: occupied" & Site_Beds'Image & " split" & Site_Split'Image
                      & " nearby" & Site_Near'Image & " close" & Site_Touch'Image);
            for H in 1 .. House_Count loop
               declare
                  V : constant House_View := House_At (H);
                  S : constant Site_View := Site_Progress (H);
               begin
                  if V.Phase /= Standing then
                     Show ("house" & H'Image, Castle.Views.House (H));
                     Put_Line ("site" & H'Image & " " & V.Kind'Image & " " & V.Phase'Image
                               & " front" & Mark (V.Drawn (1)) & Mark (V.Drawn (2))
                               & " back" & Mark (V.Drawn (4)) & " door" & Mark (V.Drawn_Door)
                               & " drop" & Mark (Drop_At (H)) & " turn " & Img (V.Turn, 3)
                               & " way" & V.Way'Image & " rise" & V.Rise'Image
                               & " blocks " & S.Placed'Image & " lying wood" & S.Lying (Wood)'Image
                               & " straw" & S.Lying (Straw)'Image & " stone" & S.Lying (Stone)'Image);
                     for Kind in Castle.Piles.Goods loop
                        declare
                           St : constant Site_Stack := Site_Stack_At (H, Kind);
                        begin
                           if St.Bed.Width > 0.0 then
                              Put_Line ("site stock" & H'Image & " " & Kind'Image & " blocks" & St.Blocks'Image
                                        & " at" & Mark (St.Bed.Centre) & " ready " & St.Ready'Image);
                           end if;
                        end;
                     end loop;
                  end if;
               end;
            end loop;
         end;
      end if;
      if Pile_Map and then Tree_Stats then
         declare
            use Castle.Colony;
         begin
            for K in 1 .. Tree_Count loop
               if not Tree_Down (K) and then Tree_At (K).Kind = Apple then
                  Put_Line ("apple tree:" & K'Image & " at " & Img (Tree_Base (K).X, 3) & " "
                            & Img (Tree_Base (K).Y, 3) & " z " & Img (Tree_Base (K).Z, 2)
                            & " reserved by" & Tree_Reserved_By (K)'Image);
               end if;
            end loop;
         end;
      end if;
      Granaries.Report;
      if Castle.Colony.Counsel.Stage not in Castle.Colony.No_Word then
         Put_Line ("counsel: " & Castle.Colony.Counsel.Stage'Image & " " & Castle.Views.Counsel_Text);
      end if;
      if Pile_Map then
         for I in 1 .. Castle.Colony.Members loop
            declare
               use Castle.Colony;
               W : constant Castle.Equipment.Hand_Work := Kitchen_And_Kit (I);
            begin
               if W.Kind in Castle.Equipment.Seed_Work | Castle.Equipment.Reap_Straw or else Shovelling (I) then
                  Put_Line ("field hand:" & I'Image & " " & Name_Of (I)
                            & " at " & Img (Where (I).X, 3) & " " & Img (Where (I).Y, 3) & " " & Img (Where (I).Z, 3)
                            & " " & W.Kind'Image & " " & Img (W.Progress, 2) & " " & Status (I));
               end if;
            end;
         end loop;
         for Z in 1 .. Castle.Colony.Zone_Count loop
            declare
               use Castle.Colony;
               V : constant Zone_View := Zone_At (Z);
            begin
               if V.Purpose = Orchard then
                  declare
                     O : constant Orchard_View := Orchard_At (Z);
                     H : constant Apiary_View := Apiary_At (Z);
                  begin
                     Put_Line ("orchard:" & Z'Image & " trees" & O.Standing'Image & " ripe" & O.Ripe'Image
                               & " picking" & O.Picking'Image & " stored" & V.Holds (Apples)'Image);
                     if H.Ordered then
                        Put_Line ("apiary:" & Z'Image & " built " & H.Built'Image & " skeps" & H.Skeps'Image
                                  & " occupied" & H.Occupied'Image & " cut" & H.Cut'Image & " honey" & V.Holds (Honey)'Image
                                  & " wax" & V.Holds (Wax)'Image);
                        Put_Line ("bee bench: " & Img (H.X, 2) & " " & Img (H.Y, 2) & " " & Img (H.Z, 2)
                                  & " yaw " & Img (H.Yaw, 2) & " hand" & H.Keeper'Image & " " & Apiary_Needs (Z));
                     end if;
                     if O.Young > 0 then
                        Put_Line ("apple rows:" & Z'Image & " young" & O.Young'Image & " planted" & O.Set_Out'Image);
                     end if;
                  end;
               end if;
               if V.Purpose = Farmstead then
                  Put_Line ("farmstead:" & Z'Image & " seed grain" & V.Holds (Seed_Grain)'Image
                            & " vegetable seed" & V.Holds (Vegetable_Seed)'Image);
                  for N in Castle.Arable.Number loop
                     declare
                        S : constant Castle.Arable.Strip := Field_At (Z, N);
                     begin
                        if Castle.Arable.Marked (S) then
                           Put_Line ("field:" & Z'Image & " strip" & N'Image & " at " & Img (S.Centre.X, 3)
                                     & " " & Img (S.Centre.Y, 3) & " z " & Img (S.Centre.Z, 2)
                                     & " way" & S.Way'Image & " bays" & S.Bays'Image
                                     & (case Castle.Arable.Coverage (S) is
                                          when Castle.Arable.All_Bays => " water ",
                                          when Castle.Arable.Part => " mixed ",
                                          when Castle.Arable.Rainfed => " rain ")
                                     & Field_Work (Z, N)'Image);
                           if S.Cut.Summer > 0 then
                              Put_Line ("cut:" & Z'Image & " strip" & N'Image & " summer" & S.Cut.Summer'Image
                                        & " mown" & S.Cut.Mown'Image & " of" & Castle.Arable.Area (S)'Image
                                        & " grass" & S.Cut.Green'Image & " hay" & Castle.Arable.Hay_Count (S)'Image
                                        & " dry at" & S.Cut.Dry_At'Image & " cleared " & S.Cut.Cleared'Image);
                           end if;
                           if S.Bed.Reaped > 0 or else S.Last_Harvest > 0 then
                              Put_Line ("harvest:" & Z'Image & " strip" & N'Image & " cleared" & S.Bed.Reaped'Image
                                        & " of" & Natural'Image (S.Bed.Sown * Castle.Arable.Area_Per_Bay)
                                        & " last day" & S.Last_Harvest'Image);
                           end if;
                           if S.Bed.Turned > 0 then
                              Put_Line ("seedbed:" & Z'Image & " strip" & N'Image & " turned" & S.Bed.Turned'Image
                                        & " of" & Castle.Arable.Area (S)'Image & " sown" & S.Bed.Sown'Image
                                        & " of" & S.Bays'Image & " " & S.Bed.Crop'Image);
                           end if;
                        end if;
                     end;
                  end loop;
               end if;
            end;
         end loop;
         for K in 1 .. Castle.Colony.Cell_Count loop
            declare
               C : constant Castle.Colony.Cell_View := Castle.Colony.Cell_At (K);
               Bed : constant Castle.Colony.Stack_Bed := Castle.Colony.Stack_At (K);
            begin
               if C.Count > 0 then
                  Put_Line ("pile" & K'Image & " " & C.Fit'Image & " " & C.Kind'Image & C.Count'Image
                            & " at " & Img (C.Centre.X, 3) & " " & Img (C.Centre.Y, 3)
                            & " z " & Img (C.Centre.Z, 2) & " turn " & Img (C.Turn, 3)
                            & " bed " & Img (Bed.Centre.X, 3) & " " & Img (Bed.Centre.Y, 3)
                            & " " & Img (Bed.Turn, 3) & " " & Img (Bed.Length, 3) & " x " & Img (Bed.Width, 3));
               end if;
            end;
         end loop;
      end if;
      if Store_Stats then
         declare
            S : constant Castle.Colony.Store_Stats := Castle.Colony.Store_Counts;
            --  (a colony second is a game minute at the default timescale)
            Used, Over_Used : Natural := 0;
         begin
            for K in 1 .. Castle.Colony.Cell_Count loop
               if Castle.Colony.Cell_At (K).Count > 0 then
                  Used := Used + 1;
                  if Castle.Colony.Cell_At (K).Overflow then
                     Over_Used := Over_Used + 1;
                  end if;
               end if;
            end loop;
            Put_Line ("stores: stood with a load and nowhere to put it " & Img (S.Holding_S / 60.0, 1)
                      & " serf-hours; stood empty-handed for want of room " & Img (S.Roomless_S / 60.0, 1)
                      & " serf-hours; a load first found no place "
                      & (if S.First_Full < 0.0 then "never"
                         else "on day" & Integer'Image (Integer (Long_Float'Floor (S.First_Full / 24.0)))
                              & " at " & Img (Float (S.First_Full - 24.0 * Long_Float'Floor (S.First_Full / 24.0)), 1) & " h")
                      & "; places in use at the end" & Used'Image & " of" & Castle.Colony.Cell_Count'Image
                      & ";" & S.Overflow_Loads'Image & " loads sent to an overflow place, at most"
                      & S.Overflow_Most'Image & " in use at once," & Over_Used'Image & " at the end;"
                      & S.Overflow_Moves'Image & " loads moved from it into the stockpile; it held something "
                      & Img (S.Busy_S / 60.0, 1) & " game hours");
            --  (the staging area used, 2026-11-28: what the band brought to a stockyard, by where)
            declare
               Staging_N, On_It : Natural := 0;
            begin
               for K in 1 .. Castle.Colony.Cell_Count loop
                  if Castle.Colony."=" (Castle.Colony.Cell_At (K).Fit, Castle.Colony.Staging) then
                     Staging_N := Staging_N + 1;
                     On_It := On_It + (if Castle.Colony.Cell_At (K).Count > 0 then 1 else 0);
                  end if;
               end loop;
               Put_Line ("staging:" & Staging_N'Image & " places," & On_It'Image & " in use at the end; the band set out for it with"
                         & Castle.Colony.Staging_Brought'Image & " loads, and for another place of a stockyard's with"
                         & Castle.Colony.Yard_Brought'Image & "; the stockman and the stockhands took"
                         & Castle.Colony.Staging_Loads'Image & " loads up off it; the stockhands set out for"
                         & Castle.Colony.Hauled'Image & " loads off stockpiles by hand, for it, and on"
                         & Castle.Colony.Cart_Trips'Image & " trips with a cart, which took"
                         & Castle.Colony.Cart_Hauled'Image & " loads; two carts stood together at one place for"
                         & Together_S'Image & " s");
               --  (a cart takes sixteen loads, 2026-12-09: the most one held at once)
               Put_Line ("a cart's load:" & Castle.Colony.Cart_Most'Image & " loads on one cart at the most ("
                         & (if Castle.Colony.Cart_Sixteen then "it takes sixteen" else "it takes eight: --no-cart-sixteen") & ")");
               --  (the faults of a stockhand's cart mended, 2026-11-29: how a cart in tow went, after the arrival)
               Put_Line ("carts in tow: in a stable's pen or building for" & Natural'Image (Natural (Castle.Colony.Tow_In_Pen))
                         & " s, its bed or its horse over one for" & Natural'Image (Natural (Castle.Colony.Bed_In_Pen))
                         & " s; turned at most" & Natural'Image (Natural (Castle.Colony.Tow_Turn_Most)) & " degrees in a step;"
                         & " by a way of a cart's own" & Castle.Colony.Cart_Ways_Found'Image & " times, none found"
                         & Castle.Colony.No_Cart_Way'Image & " times; turned about where they stood"
                         & Castle.Colony.Turned_On_Spot'Image & " times; came to a place from before it"
                         & Castle.Colony.Stood_Flipped'Image & " times; turned about at a path's end, or round where they"
                         & " stood, by a way of a cart's own" & Castle.Colony.End_Turns_Made'Image & " times");
               --  (the square's corners its first store, 2026-12-09)
               Put_Line ("corner places: " & Img (Castle.Colony.Corner_Places) & " in the square's corners at the end"
                         & (if Castle.Colony.Corner_Store then "" else " (--no-corner-store)")
                         & (if Castle.Colony.Corners_Emptied_H >= 0.0
                            then "; the last of them emptied and gone on day"
                                 & Integer'Image (Integer (Long_Float'Floor (Castle.Colony.Corners_Emptied_H / 24.0)))
                                 & " at " & Img (Float (Castle.Colony.Corners_Emptied_H
                                                        - 24.0 * Long_Float'Floor (Castle.Colony.Corners_Emptied_H / 24.0)), 1)
                                 & " h"
                            else "; not gone")
                         & ";" & Castle.Colony.Corner_Moves'Image & " loads set out for off them once the storehouse stood");
               if Castle.Colony.Corner_Places > 0 then
                  Put_Line ("meat in all stores:" & Castle.Colony.Stored (Castle.Colony.Meat)'Image
                            & " stored," & Castle.Colony.Winter_Held (Castle.Colony.Meat)'Image & " held for winter,"
                            & Castle.Colony.Put_In_Pot (Castle.Colony.Meat)'Image & " put in the pot so far");
                  declare
                     use type Castle.Colony.Item_Kind;
                     Said : Unbounded_String;
                     Closed_N, Empty_N : Natural := 0;
                  begin
                     for Kd in Castle.Colony.Item_Kind loop
                        declare
                           Pl, Ct : Natural := 0;
                        begin
                           for K in 1 .. Castle.Colony.Cell_Count loop
                              if Castle.Colony.Zone_Of_Cell (K) = Castle.Colony.Camp_Zone
                                and then Castle.Colony.Cell_At (K).Kind = Kd
                                and then (Kd /= Castle.Colony.Nothing or else Castle.Colony.Cell_At (K).Count = 0)
                              then
                                 Pl := Pl + 1;
                                 Ct := Ct + Castle.Colony.Cell_At (K).Count;
                                 if Kd = Castle.Colony.Nothing and then Castle.Colony.Cell_At (K).Closed then
                                    Closed_N := Closed_N + 1;
                                 end if;
                              end if;
                           end loop;
                           if Kd = Castle.Colony.Nothing then
                              Empty_N := Pl;
                           elsif Pl > 0 then
                              Append (Said, (if Length (Said) > 0 then ", " else "") & Castle.Colony.Name (Kd) & Ct'Image
                                            & " on" & Pl'Image);
                           end if;
                        end;
                     end loop;
                     Put_Line ("corner places hold: " & (if Length (Said) > 0 then To_String (Said) else "nothing") & ";"
                               & Empty_N'Image & " empty (" & Img (Closed_N) & " of them closed)");
                  end;
               end if;
               --  (a cart keeps to a road, 2026-12-09)
               Put_Line ("carts on paths: a cart in tow for" & Natural'Image (Natural (Castle.Colony.Tow_S))
                         & " s, its middle on a path's own ground for" & Natural'Image (Natural (Castle.Colony.Tow_On_Path_S))
                         & " s of them" & (if Castle.Colony.Cart_Roads then "" else " (--no-cart-roads)"));
               if Castle.Colony.Hand_Fires + Castle.Colony.Hand_Stocks > 0 then
                  Put_Line ("turns skipped: fire" & Castle.Colony.Hand_Fires'Image
                            & ", stores" & Castle.Colony.Hand_Stocks'Image);
               end if;
               Put_Line ("turned about by hand: the horse taken out of the shafts and horse and cart turned about where"
                         & " they stood" & Castle.Colony.Hand_Turns_Made'Image & " times, no room for it"
                         & Castle.Colony.Hand_No_Room'Image & " times; a cart swung round by hand over ground a cart"
                         & " does not go over for" & Natural'Image (Natural (Castle.Colony.Hand_Over)) & " s; drawn on along"
                         & " the path to where there was room" & Castle.Colony.Hand_Room_Ahead_Made'Image & " times");
               Put_Line ("deliveries: set out on" & Castle.Colony.Deliver_Trips'Image & " trips to deliver to a hovel,"
                         & Castle.Colony.Delivered'Image & " loads put down at a hovel's door; from a camp, to a hovel"
                         & " first:" & Castle.Colony.Local_Firsts'Image & " trips"
                         & (if Castle.Colony.Local_First then "" else " (--no-local-first)")
                         & "; no way found to a hovel's drop:" & Castle.Colony.Door_Drops_Failed'Image
                         & " times (a cart unloading, a stockman carrying)"
                         & (if Castle.Colony.Drop_Floor then "" else " (--no-drop-floor)"));
               if Castle.Colony.Door_Handoffs > 0 then
                  Put_Line ("door handoffs:" & Castle.Colony.Door_Handoffs'Image & " carts parked for the last walk");
               end if;
               --  (his sixth step, 2026-11-28: who still takes from the stores for themselves, the storehouse standing)
               Put ("taken by the band, the storehouse standing (from behind the staging / off the staging / off a stockpile):");
               declare
                  Any : Boolean := False;
               begin
                  for U in 1 .. Castle.Colony.Take_Uses loop
                     if Castle.Colony.Band_Takes (U, Castle.Colony.In_Stockyard)
                       + Castle.Colony.Band_Takes (U, Castle.Colony.On_Staging)
                       + Castle.Colony.Band_Takes (U, Castle.Colony.On_Stockpile) > 0
                     then
                        Any := True;
                        Put (" " & Castle.Colony.Take_Use_Name (U) & Castle.Colony.Band_Takes (U, Castle.Colony.In_Stockyard)'Image
                             & " /" & Castle.Colony.Band_Takes (U, Castle.Colony.On_Staging)'Image
                             & " /" & Castle.Colony.Band_Takes (U, Castle.Colony.On_Stockpile)'Image & ";");
                     end if;
                  end loop;
                  Put_Line ((if Any then "" else " nothing") & " the stockman and the stockhands set out for the camp's"
                            & Castle.Colony.Camp_Brought'Image & " times");
               end;
               Put_Line ("taken out by hand by the stockman and the stockhands: for a house being built set out"
                         & Castle.Colony.Door_Brought'Image & " times, put down before a door"
                         & Castle.Colony.Door_Put'Image & " loads; for another's bed set out"
                         & Castle.Colony.Bedding_Brought'Image & " times, beds so made"
                         & Castle.Colony.Beds_Laid'Image & "; for the stable's building and walls set out"
                         & Castle.Colony.Stable_Brought'Image & " times, with straw for the horses"
                         & Castle.Colony.Fodder_Brought'Image);
               Put_Line ("handed over by the stockman and the stockhands: set out for a log for the carpenter"
                         & Castle.Colony.Given_Brought (1)'Image & " times, handed it one"
                         & Castle.Colony.Given_Handed (1)'Image & "; for a roof's ladder or its log"
                         & Castle.Colony.Given_Brought (2)'Image & ", handed a builder one"
                         & Castle.Colony.Given_Handed (2)'Image & "; for raw food for the hungry"
                         & Castle.Colony.Given_Brought (3)'Image & ", handed somebody a share"
                         & Castle.Colony.Given_Handed (3)'Image);
               --  (a stockyard replaced: said only where there is a second one, or one has gone)
               declare
                  use Castle.Colony;
                  Sp : constant Natural := Spare_Stockyard;
                  Lv : constant Natural := Leaving_Stockyard;
                  function Lying (Z : Positive) return Natural is
                     N : Natural := 0;
                  begin
                     for K in Item_Kind loop
                        N := N + Zone_At (Z).Holds (K);
                     end loop;
                     return N;
                  end Lying;
                  function When_Said (H : Long_Float) return String is
                    ("on day" & Integer'Image (Integer (Long_Float'Floor (H / 24.0)))
                     & " at " & Img (Float (H - 24.0 * Long_Float'Floor (H / 24.0)), 1) & " h");
                  function Store_Said (Z : Positive) return String is
                    (if Store_Of (Z) = 0 then "no storehouse on it"
                     elsif House_At (Store_Of (Z)).Marked then "its storehouse coming down"
                     elsif House_At (Store_Of (Z)).Phase = Standing then "its storehouse standing"
                     else "its storehouse being built");
               begin
                  if Sp > 0 or else Lv > 0 or else Yard_Moves > 0 or else Yard_Gone_H >= 0.0 then
                     Put_Line ("a stockyard replaced: in use zone" & Stockyard'Image
                               & (if Stockyard > 0 then " (" & Store_Said (Stockyard) & ")" else "")
                               & "; the replacement not yet in use: "
                               & (if Sp > 0 then "zone" & Sp'Image & " (" & Store_Said (Sp) & ")" else "none")
                               & "; ordered removed: "
                               & (if Lv > 0 then "zone" & Lv'Image & " (" & Store_Said (Lv) & ","
                                                 & Natural'Image (Lying (Lv)) & " things lying in it)" else "none")
                               & "; carried out of one ordered removed by the stockman and the stockhands"
                               & Yard_Moves'Image & " loads," & Yard_Astray'Image & " of them put down outside a stockyard"
                               & (if Yard_Emptied_H >= 0.0
                                  then "; it was empty and its storehouse began to come down " & When_Said (Yard_Emptied_H)
                                  else "")
                               & (if Yard_Gone_H >= 0.0 then "; it was gone " & When_Said (Yard_Gone_H) else "")
                               & (if Store_Left_Standing >= 0
                                  then "; of the storehouse taken down" & Store_Left_Standing'Image
                                       & " blocks of its blueprint still stood when the last came off, and"
                                       & Store_Left_Over_Floor'Image & " blocks of anything but ground stood over its floor's row on its site, and"
                                       & Store_Left_Holes'Image & " blocks of its yard's beaten ground were air"
                                  else ""));
                  end if;
               end;
               --  (a stable replaced: said only where there is a second one, or one has gone)
               declare
                  use Castle.Colony;
                  function When_Said (H : Long_Float) return String is
                    ("on day" & Integer'Image (Integer (Long_Float'Floor (H / 24.0)))
                     & " at " & Img (Float (H - 24.0 * Long_Float'Floor (H / 24.0)), 1) & " h");
                  function Stands_Said (Z : Positive) return String is
                    (if Zone_At (Z).Built then "standing" else "being built");
                  In_Yard : constant Natural := Carts_On (Stable);
                  In_Pen  : constant Natural := Horses_On (Stable);
               begin
                  if Spare_Stable > 0 or else Leaving_Stable > 0 or else Stable_Gone_H >= 0.0 then
                     Put_Line ("a stable replaced: in use zone" & Stable'Image
                               & (if Stable > 0 then " (" & Stands_Said (Stable) & ")" else "")
                               & "," & In_Pen'Image & " horses and" & In_Yard'Image & " carts on its ground"
                               & "; the replacement not yet in use: "
                               & (if Spare_Stable > 0 then "zone" & Spare_Stable'Image & " (" & Stands_Said (Spare_Stable) & ")"
                                  else "none")
                               & "; ordered removed: "
                               & (if Leaving_Stable > 0 then "zone" & Leaving_Stable'Image else "none")
                               & "; bouts of taking one down" & Unpen_Bouts'Image
                               & (if Stable_Emptied_H >= 0.0
                                  then "; no horse or cart was left on it " & When_Said (Stable_Emptied_H) else "")
                               & (if Stable_Gone_H >= 0.0 then "; it was gone " & When_Said (Stable_Gone_H) else "")
                               & (if Stable_Left_Standing >= 0
                                  then "; as it went" & Stable_Left_Standing'Image & " blocks of it still stood and"
                                       & Stable_Left_Over'Image & " blocks of timber, plank, thatch or daub stood over its ground"
                                  else ""));
                  end if;
               end;
               Put_Line ("the horses' rounds: put away by a stockhand" & Castle.Colony.Horses_Put_Away'Image
                         & " times, got out" & Castle.Colony.Horses_Got_Out'Image
                         & " times; gone in or come out by themselves while there was a stockhand"
                         & Castle.Colony.Horses_By_Themselves'Image & " times");
            end;
            if S.Holding_S > 0.0 then
               Put ("stores: held with nowhere to put it:");
               for K in Castle.Colony.Item_Kind loop
                  if S.Holding_Of (K) >= 30.0 then
                     Put (" " & Castle.Colony.Name (K) & " " & Img (S.Holding_Of (K) / 60.0, 1));
                  end if;
               end loop;
               New_Line;
            end if;
         end;
      end if;
      if Nav_Stats then
         declare
            N : constant Castle.Nav.Totals_Rec := Castle.Nav.Totals;
         begin
            Put_Line ("nav: the colony's steps took " & Img (Float (Step_Sum), 2) & " s in all; the longest colony second "
                      & Img (Step_Max * 1000.0, 1) & " ms;" & Step_Slow'Image & " took 10 ms or more");
            Put_Line ("nav: the ground's version moved" & Castle.World_Blocks.Stamps_By_Edit'Image
                      & " times for an edited column," & Castle.World_Blocks.Stamps_By_Stack'Image
                      & " for a stack kept anew; a stack's small summary was packed again"
                      & Castle.World_Blocks.Summary_Repacks'Image & " times");
            Put_Line ("nav: the map read anew:" & N.Stacks_Built'Image & " stacks whole," & N.Stacks_Mended'Image
                      & " mended," & N.Cells_Built'Image & " cells in all," & N.Labellings'Image & " labellings, "
                      & Img (Float (N.Map_Seconds), 2) & " s");
            Put_Line ("nav:" & N.Plans'Image & " plans," & N.Plan_Floors'Image & " floors looked at, "
                      & Img (Float (N.Plan_Seconds), 2) & " s in them (the slowest "
                      & Img (N.Longest_Plan * 1000.0, 1) & " ms);" & N.Rewalks'Image & " routes walked again,"
                      & N.Rewalk_Steps'Image & " legs");
            Put_Line ("nav:" & N.Slow_Plans'Image & " plans of 5 ms or more took "
                      & Img (Float (N.Slow_Seconds), 2) & " s;" & N.Spent_Plans'Image & " ran out of budget,"
                      & N.Short_Plans'Image & " ended short of the goal," & N.Unreached'Image
                      & " were known out of reach with no search," & N.Remembered'Image
                      & " were answered from the memory of one that ran out of budget");
            Put_Line ("nav: the herds were frightened" & Castle.Herds.Frights'Image & " times");
            Put_Line ("nav: dry going:" & N.Refused'Image & " ways refused as out of reach ("
                      & Img (Float (N.Refused_Seconds) * 1000.0, 1) & " ms in all);"
                      & N.Dry_Labellings'Image & " times a stack's dry pieces were worked out"
                      & (if Castle.Nav.Prove_Dry
                         then ";" & N.Proved'Image & " answers of out of reach searched for whole and borne out,"
                              & N.Unproved'Image & " not searched whole"
                         else ""));
            if N.Spent_Plans > 0 then
               declare
                  By : constant Castle.Nav.Answer_Counts := Castle.Nav.Spent_By;
               begin
                  Put ("nav: of those that ran out of budget, the pieces of ground had said:");
                  for A in By'Range loop
                     if By (A) > 0 then
                        Put (By (A)'Image & " " & A'Image);
                     end if;
                  end loop;
                  New_Line;
               end;
            end if;
            for P of Castle.Nav.Slowest loop
               exit when P.Seconds <= 0.0;
               Put_Line ("nav:   " & Img (P.Seconds * 1000.0, 1) & " ms," & P.Looked_At'Image & " floors, "
                         & P.Result'Image & ": from " & Img (P.From.X, 1) & " " & Img (P.From.Y, 1) & " "
                         & Img (P.From.Z, 1) & " to " & Img (P.To.X, 1) & " " & Img (P.To.Y, 1) & " " & Img (P.To.Z, 1)
                         & " (" & Img (Ada.Numerics.Elementary_Functions.Sqrt ((P.From.X - P.To.X) ** 2 + (P.From.Y - P.To.Y) ** 2), 0)
                         & " m off), ended " & Img (P.Reached_M, 1) & " m short");
            end loop;
         end;
      end if;
   end;
   --  plants over air within the colony's reach of the stake (John, 2026-11-17: "Grass in the air issue
   --  when compacting ground, grass is visible, not attached to the ground in places. Even before
   --  compacting"): each one, with what is under it and a row or two lower
   if Floating and then Castle.Colony.Has_Stake then
      declare
         S  : constant Vec3 := Castle.Colony.Stake;
         Cx : constant Integer := Integer (Float'Floor (S.X * 4.0));
         Cy : constant Integer := Integer (Float'Floor (S.Y * 4.0));
         Cz : constant Integer := Integer (Float'Floor (S.Z * 4.0));
         R  : constant Integer := Integer (Castle.Colony.Work_Radius_M * 4.0);
         N  : Natural := 0;
      begin
         for X in Cx - R .. Cx + R loop
            for Y in Cy - R .. Cy + R loop
               for Z in Cz - 80 .. Cz + 80 loop
                  if Material_At (X, Y, Z) in Tall_Grass | Wild_Grain | Wild_Vegetables
                    and then Material_At (X, Y, Z - 1) = Air
                  then
                     N := N + 1;
                     if N <= 40 then
                        declare
                           Below : Integer := Z - 1;
                        begin
                           while Below > Z - 40 and then Material_At (X, Y, Below) = Air loop
                              Below := Below - 1;
                           end loop;
                           Put_Line ("floating: " & Material'Image (Material_At (X, Y, Z)) & " at block" & X'Image & Y'Image
                                     & Z'Image & " (" & Img (Float (X) * 0.25, 2) & " " & Img (Float (Y) * 0.25, 2)
                                     & "), over" & Integer'Image (Z - 1 - Below) & " rows of air on "
                                     & Material'Image (Material_At (X, Y, Below)) & "; zone"
                                     & Castle.Colony.Zone_On (Float (X) * 0.25 + 0.125, Float (Y) * 0.25 + 0.125)'Image
                                     & (if Castle.Colony.On_Path (Float (X) * 0.25 + 0.125, Float (Y) * 0.25 + 0.125)
                                        then ", on a path" else ""));
                        end;
                     end if;
                  end if;
               end loop;
            end loop;
         end loop;
         Put_Line ("floating:" & N'Image & " plant blocks over air within" & Integer'Image (R / 4) & " m of the stake");
      end;
   end if;
   if Wright_Stats then
      Put_Line ("spare blocks on the floor: peak wood" & Most_Wood'Image & ", straw" & Most_Straw'Image
                & ", overdrawn" & Overdrawn'Image);
      Put_Line ("timber contacts:" & On_Frame'Image);
      Put_Line ("braced at the frame: posts" & At_Timber (CW.Set_Post)'Image
                & ", joints" & At_Timber (CW.Fit_Joint)'Image & ", on bay" & On_Bay'Image);
      Put_Line ("gables raised:" & Strikes (CW.Raise_Gable)'Image);
      Put_Line ("wright impacts: posts" & Strikes (CW.Set_Post)'Image & ", joints" & Strikes (CW.Fit_Joint)'Image
                & ", thatch" & Strikes (CW.Lay_Thatch)'Image & ", dressing" & Strikes (CW.Dress_Thatch)'Image
                & ", unmatched" & Unmatched'Image & ", early" & Early'Image);
   end if;
   if Hearth_Stats then
      Put_Line ("warm bed minutes:" & Warm_Rest'Image);
   end if;
   if Early_Stats then
      Camp_Hauls.Report;
   end if;
   if Save_Path /= Null_Unbounded_String then
      Save_To (To_String (Save_Path));
      if Natural (Days * 1_440.0) mod Rebuild_S /= 0 then
         Put_Line ("(saved" & Natural'Image (Natural (Days * 1_440.0) mod Rebuild_S)
                   & " colony seconds after the last rebuild of edited ground: a run loaded from this save will not"
                   & " keep step with one run straight on; for that, end the run on a multiple of"
                   & Natural'Image (Rebuild_S) & " colony seconds, 1/48 of a game day)");
      end if;
   end if;
   if Castle.Colony.Razed > 0 then
      Put_Line ("razed:" & Castle.Colony.Razed'Image & " taken down;" & Castle.Colony.Razed_Came_Back (Castle.Colony.Wood)'Image
                & " logs and" & Castle.Colony.Razed_Came_Back (Castle.Colony.Straw)'Image & " sheaves came back to the stores");
   end if;
   if Yard_Walls_Census and then Scan_R = 0.0 and then Castle.Colony.Storehouse > 0 then
      declare
         W : constant Castle.Colony.Yard_Walls := Castle.Colony.Stockyard_Walls;
         Fr : constant Castle.Colony.Yard_Front := Castle.Colony.Stockyard_Front;
         Stone : Natural := 0;
      begin
         for K in 1 .. 4 loop
            Stone := Stone + W.Side (K).Stone;
         end loop;
         Put_Line ("stockyard's stone at the end: on its rim" & Stone'Image & " columns (front" & W.Side (1).Stone'Image
                   & ", back" & W.Side (2).Stone'Image & ", left" & W.Side (3).Stone'Image & ", right" & W.Side (4).Stone'Image
                   & "; the tallest" & Natural'Image (Natural'Max (Natural'Max (W.Side (1).Highest, W.Side (2).Highest),
                                                                    Natural'Max (W.Side (3).Highest, W.Side (4).Highest)))
                   & " blocks); by its design: stair and way" & W.Way'Image & " (" & Img (W.Way_Stair) & " a step of its stair, of"
                   & W.Stair'Image & " columns of steps; the path" & W.Rise'Image & " blocks off its floor; its way in "
                   & (case W.Way_End is when 0 => "at the middle of the storehouse's front",
                                         when 1 => "at its front's low end", when others => "at its front's high end")
                   & "," & W.Way_Deep'Image & " block columns from the front wall's line to the path; the path over its"
                   & " floor at its front's low end, the middle of the storehouse's front, its high end:"
                   & Fr (Castle.Colony.Low_End).Mid'Image & "," & Fr (Castle.Colony.Front_Middle).Mid'Image & ","
                   & Fr (Castle.Colony.High_End).Mid'Image & " blocks)"
                   & ", before its back wall's line" & W.Clear'Image
                   & ", on its fence's line" & W.Fenced'Image & ", on a place for goods" & W.Goods'Image
                   & (if W.Stands
                      then "; as it stands: with the fence's timber over them" & W.Seen_Fence'Image
                        & ", on no place or one kept clear" & W.Seen_Clear'Image
                        & ", on a place that holds goods with no fence over it" & W.Seen_Goods'Image
                      else "; (it does not stand yet)"));
      end;
   end if;
   if Who and then Castle.Colony.Stepped_Aside > 0 then
      Put_Line ("builders:" & Castle.Colony.Stepped_Aside'Image & " times someone stepped aside for a block");
   end if;
   if Who and then Castle.Colony.Builders_Blocked_S > 0.0 then
      Put_Line ("builders: waited " & Img (Castle.Colony.Builders_Blocked_S / 60.0, 1)
                & " game hours in all for someone standing where a block went, the longest wait "
                & Img (Castle.Colony.Builders_Blocked_Longest_S / 60.0, 1) & " game hours");
   end if;
   if Tool_Stats then
      Show_Tools;
   end if;
   Put_Line ("state: " & State_Hash);
   Castle.Streaming.Stop;
   if Expect /= Null_Unbounded_String then
      declare
         E : constant String := To_String (Expect);
         H : constant String := State_Hash;
      begin
         if E'Length > 16 or else H (H'First .. H'First + E'Length - 1) /= E then
            Put_Line ("FAIL: expected state " & E);
            Set_Exit_Status (1);
         else
            Put_Line ("the state is as expected");
         end if;
      end;
   end if;
exception
   --  A run that raises says so and leaves at once, with 1.  (Left to the run-time, what it raised is
   --  said and the run then stands for ever, waiting for the workers' tasks, which nobody has told
   --  to stop: two debug scans of a gate stood so for half an hour, 2026-11-21.)
   when E : others =>
      Put_Line ("");
      Put_Line ("raised " & Ada.Exceptions.Exception_Name (E) & " : " & Ada.Exceptions.Exception_Message (E));
      Put_Line (GNAT.Traceback.Symbolic.Symbolic_Traceback (E));
      Flush;
      GNAT.OS_Lib.OS_Exit (1);
end Colony_Run;
