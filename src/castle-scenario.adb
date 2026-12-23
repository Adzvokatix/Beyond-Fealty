with Ada.Command_Line; use Ada.Command_Line;
with Ada.Numerics.Elementary_Functions;
with Ada.Strings.Unbounded;
with Ada.Text_IO;      use Ada.Text_IO;
with Castle.Actions;
with Castle.Climate;
with Castle.Herds;
with Castle.Fishing_Grounds;
with Castle.Deer_Ranges;
with Castle.Job_Ladder;
with Castle.Math;      use Castle.Math;
with Castle.Nav;
with Castle.Text;      use Castle.Text;
with Castle.Buildings;

package body Castle.Scenario is

   use Castle.Colony;
   use type Castle.Buildings.Building_Kind;

   function Parse (S : in out Setup; I : in out Positive) return Boolean is
      function Arg (K : Natural) return String is (Argument (I + K));
      A : constant String := Arg (0);
   begin
      if A = "--stake" then
         S.Stake := True;
         S.Stake_X := Float'Value (Arg (1));
         S.Stake_Y := Float'Value (Arg (2));
         I := I + 3;
      elsif A = "--square" then
         S.Stake := True;
         S.As_Square := True;
         S.Stake_X := Float'Value (Arg (1));
         S.Stake_Y := Float'Value (Arg (2));
         S.Square_Way := Natural'Value (Arg (3)) mod 8;
         I := I + 4;
      elsif A = "--earth-loads" then
         Castle.Colony.Set_Earth_Loads (True);
         I := I + 1;
      elsif A = "--no-floor-load" then
         Castle.Colony.Set_Floor_Load (False);     --  (whoever carries earth to a hollow leaves off on the way, as before 2026-12-09)
         I := I + 1;
      elsif A = "--no-corner-store" then
         Castle.Colony.Set_Corner_Store (False);   --  (a square founded with no places in its corners, as before 2026-12-09)
         I := I + 1;
      elsif A = "--square-11" then
         Castle.Colony.Set_Square_Fifteen (False); --  (a square founded eleven metres, thirteen with its path, as before 2026-12-09)
         I := I + 1;
      elsif A = "--square-10" then
         Castle.Colony.Set_Square_Wide (False);    --  (a square founded ten metres, twelve with its path, as it first was)
         I := I + 1;
      elsif A = "--square-walls-inside" then
         Castle.Colony.Set_Square_Outside (False);  --  (a square's walls on its own outermost quarter metre, its path
         I := I + 1;                                --  a fixed ring, as squares were until 2026-11-21)
      elsif A = "--no-corner-whole" then
         Castle.Colony.Set_Corner_Whole (False);   --  (the square metre where two sides' paths cross laid a quarter
         I := I + 1;                               --  metre of each side's at a time, as before 2026-11-22, later)
      elsif A = "--no-corner-steps" then
         Castle.Colony.Set_Corner_Steps (False);   --  (no step of stone where two sides' paths cross, as before
         I := I + 1;                               --  2026-11-22, later)
      elsif A = "--no-strip-wait" then
         Castle.Colony.Set_Strip_Wait (False);     --  (a column of two sides' strips walled by whichever side's path
         I := I + 1;                               --  is laid first, as before 2026-11-22, later)
      elsif A = "--no-strip-rock" then
         Castle.Colony.Set_Strip_Rock (False);     --  (a strip's column beside a rock in its path's line capped with
         I := I + 1;                               --  stone before its own quarter metre of path is laid, as before 2026-12-10)
      elsif A = "--no-stand-home" then
         Castle.Colony.Set_Stand_Home (False);     --  (a place to stand at for stone taken whether or not it can be
         I := I + 1;                               --  got home from, as before 2026-12-10)
      elsif A = "--no-rock-hollow" then
         Castle.Colony.Set_Rock_Hollow (False);    --  (a hollow of a square's floor shut in by standing rock dug to
         I := I + 1;                               --  the floor's level with the rest, as before 2026-12-10)
      elsif A = "--no-slice-left" then
         Castle.Colony.Set_Slice_Left (False);     --  (a column of a slice of the square's path that is left as the land
         I := I + 1;                               --  lies raised where it lies in a hollow, as before 2026-12-10)
      elsif A = "--no-pastures" then
         Castle.Colony.Set_Pastures (False);
         I := I + 1;
      elsif A = "--no-pen-banks" then
         Castle.Colony.Set_Pen_Banks (False);
         I := I + 1;
      elsif A = "--no-stable-rim" then
         Castle.Colony.Set_Stable_Rim (False);     --  (a stable put down against its path, its banks walled sheer on its
         I := I + 1;                               --  own edge and in the land beside it, as before 2026-12-13)
      elsif A = "--no-front-search" then
         Castle.Colony.Set_Front_Search (False);   --  (a box drawn to the nearest front whether or not it can be put
         I := I + 1;                               --  down there, as before 2026-12-13)
      elsif A = "--no-deep-strips" then
         Castle.Colony.Set_Deep_Strips (False);    --  (a strip for a zone's walls three rings wide at the most, as
         I := I + 1;                               --  before the night of 2026-12-13)
      elsif A = "--no-join-level" then
         Castle.Colony.Set_Join_Level (False);     --  (two paths side by side each brought to its own line, a block
         I := I + 1;                               --  apart along the join where the two differ, as before 2026-12-13)
      elsif A = "--no-site-steps" then
         Castle.Colony.Set_Site_Steps (False);     --  (a hovel's site walled on its own rim however high the land or
         I := I + 1;                               --  the next hovel's floor stands over it, as before 2026-12-14)
      elsif A = "--no-logs-reach" then
         Castle.Colony.Set_Logs_Reach (False);     --  (a felled tree's logs at the highest floor a metre beyond its
         I := I + 1;                               --  trunk whatever that is, as before 2026-12-14)
      elsif A = "--no-yard-pad-limit" then
         Castle.Colony.Set_Yard_Pad_Limit (False);
         I := I + 1;
      elsif A = "--no-yard-rim" then
         Castle.Colony.Set_Yard_Rim (False);       --  (a stockyard put down against its path, walled on its own rim
         I := I + 1;                               --  however high, as before the evening of 2026-12-14)
      elsif A = "--no-home-fires" then
         Castle.Colony.Set_Home_Fires (False);
         I := I + 1;
      elsif A = "--no-farm-pots" then
         Castle.Colony.Set_Farm_Pots (False);
         I := I + 1;
      elsif A = "--no-field-work" then
         Castle.Colony.Set_Field_Work (False);
         I := I + 1;
      elsif A = "--no-farm-strips" then
         Castle.Colony.Set_Farm_Strips (False);
         I := I + 1;
      elsif A = "--no-granary" then
         Castle.Colony.Set_Granary (False);
         I := I + 1;
      elsif A = "--no-node-stores" then
         Castle.Colony.Set_Node_Stores (False);
         I := I + 1;
      elsif A = "--no-camp-terrace" then
         Castle.Colony.Set_Camp_Terrace (False);
         I := I + 1;
      elsif A = "--no-camp-bay" then
         Castle.Colony.Set_Camp_Bay (False);
         I := I + 1;
      elsif A = "--no-caravan" then
         Castle.Colony.Set_Caravan (False);
         I := I + 1;
      elsif A = "--no-drinking" then
         Castle.Colony.Set_Drinking (False);
         I := I + 1;
      elsif A = "--no-camp-provisions" then
         Castle.Colony.Set_Camp_Provisions (False);
         I := I + 1;
      elsif A = "--no-corner-meals" then
         Castle.Colony.Set_Corner_Meals (False);
         I := I + 1;
      elsif A = "--no-wall-shut" then
         Castle.Colony.Set_Wall_Shut (False);      --  (the stepped walls of a stockyard at 45 degrees walked as their
         I := I + 1;                               --  blocks lie: a ledge dropped onto and not left)
      elsif A = "--no-site-setback" then
         Castle.Colony.Set_Site_Setback (False);
         I := I + 1;
      elsif A = "--no-site-crown" then
         Castle.Colony.Set_Site_Crown (False);
         I := I + 1;
      elsif A = "--no-site-inward" then
         Castle.Colony.Set_Site_Inward (False);    --  (a hovel's wall against a path, and one of three lifts between two
         I := I + 1;                               --  hovels, on its rim alone, as before the second piece of 2026-12-14)
      elsif A = "--no-line-down" then
         Castle.Colony.Set_Line_Down (False);      --  (a planned line's point under a bough more than six metres up at
         I := I + 1;                               --  the bough's height, as before 2026-12-12)
      elsif A = "--no-line-ground" then
         Castle.Colony.Set_Line_Ground (False);    --  (a planned line's end under a tree at the height of the bough
         I := I + 1;                               --  over it, as before 2026-11-22, later)
      elsif A = "--no-path-steps" then
         Castle.Colony.Set_Path_Steps (False);     --  (the square's path left to step half a metre and more where a
         I := I + 1;                               --  levelled stretch of it ends, as before 2026-11-22)
      elsif A = "--no-square-walls" then
         Castle.Colony.Set_Square_Walls (False);   --  (a square's banks left earth, as they first were)
         I := I + 1;
      elsif A = "--yard-stair-middle" then
         Castle.Colony.Set_Yard_Stair_Corner (False);     --  (a stockyard's stair at the middle of its storehouse's
         I := I + 1;                                      --  front, as before the evening of 2026-11-21)
      elsif A = "--yard-floor-by-land" then
         Castle.Colony.Set_Yard_Floor_Low (False);        --  (a stockyard's floor chosen from the land under it, as
         I := I + 1;                                      --  before 2026-11-22; its stair in a corner all the same)
      elsif A = "--square-stair-corner" then
         Castle.Colony.Set_Square_Stair_Corner (True);    --  (a square's stair at an end of its side, in a corner of
         I := I + 1;                                      --  the zone: built 2026-11-21 on a misreading, kept off)
      elsif A = "--square-stair-middle" then
         Castle.Colony.Set_Square_Stair_Corner (False);   --  (a square's stair at the middle of its side: as it is
         I := I + 1;                                      --  unless told otherwise; kept, he was given this word)
      elsif A = "--no-path-through" then
         Castle.Colony.Set_Path_Through (False);   --  (a path through housing refused, as before)
         I := I + 1;
      elsif A = "--no-metre-ground" then
         Castle.Colony.Set_Metre_Ground (False);   --  (a metre of path gone to on the first floor there, as before)
         I := I + 1;
      elsif A = "--no-box-fell" then
         Castle.Colony.Set_Box_Fell (False);       --  (a tree in a stockpile leaves places out, as before)
         I := I + 1;
      elsif A = "--no-square-fell" then
         Castle.Colony.Set_Square_Fell (False);    --  (a tree on the square left standing, as it first was)
         I := I + 1;
      elsif A = "--no-square" then
         Castle.Actions.Square_Stake := False;     --  (at once: it is how the player's own order is made)
         I := I + 1;
      elsif A = "--path" then
         if S.Path_N < S.Paths'Last (1) then
            S.Path_N := S.Path_N + 1;
            for K in 1 .. 4 loop
               S.Paths (S.Path_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 5;
      elsif A = "--road" then
         if S.Road_N < S.Roads'Last (1) then
            S.Road_N := S.Road_N + 1;
            for K in 1 .. 4 loop
               S.Roads (S.Road_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 5;
      elsif A = "--stockpile" then
         if S.Pile_N < S.Piles'Last (1) then
            S.Pile_N := S.Pile_N + 1;
            for K in 1 .. 4 loop
               S.Piles (S.Pile_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 5;
      elsif A = "--stockpile-box" then
         if S.Box_N < S.Boxes'Last (1) then
            S.Box_N := S.Box_N + 1;
            for K in 1 .. 3 loop
               S.Boxes (S.Box_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 4;
      elsif A = "--no-fire-ground" then
         Castle.Colony.Set_Fire_Ground (False);    --  (a square founded as it was: its stake looked for near the
         I := I + 1;                               --  highest floor at its middle)
      elsif A = "--no-box-place" then
         S.No_Box_Place := True;
         Castle.Colony.Set_Box_Place (False);      --  (at once too: a colony the player founds by hand is not scripted)
         I := I + 1;
      elsif A = "--housing" then
         if S.Housing_N < S.Housing'Last (1) then
            S.Housing_N := S.Housing_N + 1;
            for K in 1 .. 4 loop
               S.Housing (S.Housing_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 5;
      elsif A = "--housing-pull" then
         if S.Pull_N < S.Pulls'Last (1) then
            S.Pull_N := S.Pull_N + 1;
            for K in 1 .. 5 loop
               S.Pulls (S.Pull_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 6;
      elsif A = "--no-housing-pull" then
         Castle.Actions.Housing_Pull := False;     --  (at once: it is how the player's own order is made)
         I := I + 1;
      elsif A = "--housing-inside" then
         if S.Inside_N < S.Inside'Last (1) then
            S.Inside_N := S.Inside_N + 1;
            for K in 1 .. 2 loop
               S.Inside (S.Inside_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 3;
      elsif A = "--homes-built" then
         S.Homes_Built := True;
         I := I + 1;
      elsif A = "--camp" then
         S.Camp := True;
         S.Camp_X := Float'Value (Arg (1));
         S.Camp_Y := Float'Value (Arg (2));
         I := I + 3;
      elsif A = "--camp-built" then
         S.Camp_Built := True;
         I := I + 1;
      elsif A = "--stoke" then
         S.Stoke := Float'Value (Arg (1));
         I := I + 2;
      elsif A = "--gatherers" then
         S.Gatherers := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--foresters" then
         S.Foresters := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--porters" then
         S.Porters := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--hunters" then
         S.Hunters := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--cooks" then
         S.Cooks := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--households" then
         S.Households := True; I := I + 1;
      elsif A = "--band" then
         S.Households := False;
         S.Band := Positive'Value (Arg (1)); I := I + 2;
      elsif A = "--job" then
         declare
            Who : constant Integer := Integer'Value (Arg (1));
            J   : constant String := Arg (2);
         begin
            if Who not in S.Job_Set'Range
              or else J not in "gatherer" | "forester" | "porter" | "hunter" | "cook" | "none"
            then
               Put_Line ("--job: a member (1 .. " & Img (Integer'(Max_Members))
                         & ") and gatherer, forester, porter, hunter, cook or none, not " & Arg (1) & " " & J);
            else
               S.Job_Set (Who) := True;
               S.Job_Given (Who) :=
                 (if J = "gatherer" then Gatherer elsif J = "forester" then Forester elsif J = "porter" then Porter
                  elsif J = "hunter" then Hunter elsif J = "cook" then Cook else Unassigned);
            end if;
         end;
         I := I + 3;
      elsif A = "--supply" then
         declare
            K : Item_Kind := Nothing;
         begin
            for J in Item_Kind loop
               if Name (J) = Arg (1) then
                  K := J;
               end if;
            end loop;
            if Arg (1) = "logs" then
               K := Wood;
            end if;
            if K = Nothing or else Cell_Limit (K) = 0 then
               Put_Line ("--supply expects a storable good such as wood, grain, honey or wax. Received "
                         & Arg (1));
            else
               S.Supply (K) := Natural'Value (Arg (2));
            end if;
         end;
         I := I + 3;
      elsif A = "--reserve" then
         declare
            K : constant Item_Kind :=
              (if Arg (1) = "straw" then Straw elsif Arg (1) = "meat" then Meat
               elsif Arg (1) = "vegetables" then Vegetables elsif Arg (1) = "apples" then Apples
               elsif Arg (1) = "fish" then Fish
               elsif Arg (1) = "honey" then Honey elsif Arg (1) = "wax" then Wax
               elsif Arg (1) = "grain" then Grain elsif Arg (1) in "wood" | "logs" then Wood else Nothing);
         begin
            if K = Nothing then
               Put_Line ("--reserve expects wood, straw, meat, fish, vegetables, apples, grain, honey or wax. Received " & Arg (1));
            elsif K = Wood then
               S.Wood_Reserve := Natural'Value (Arg (2));
               S.Wood_Given := True;
            else
               S.Reserves (K) := Natural'Value (Arg (2));
            end if;
         end;
         I := I + 3;
      elsif A = "--wood-reserve" then
         S.Wood_Reserve := Natural'Value (Arg (1)); S.Wood_Given := True; I := I + 2;
      elsif A = "--winter-store" then
         S.Winter_Store := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--spare-deer" then
         S.Spare_Deer := True; I := I + 1;
      elsif A = "--fell-apples" then
         S.Fell_Apples := True; I := I + 1;
      elsif A = "--no-skills" then
         S.Skills := False; I := I + 1;
      elsif A = "--no-demand" then
         S.Demand := False; I := I + 1;
      elsif A = "--no-needs" then
         S.Needs := False; I := I + 1;
      elsif A in "--no-labour" | "--instant-camp" then
         S.Labour := False; I := I + 1;
      elsif A = "--paths-built" then
         S.Paths_Built := True; I := I + 1;
      elsif A = "--stone-from" then
         S.Stone_From := Float'Value (Arg (1)); I := I + 2;
      elsif A = "--extra-hands" then
         S.Extra_Hands := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--all-hands" then
         S.All_Hands := True; I := I + 1;
      elsif A = "--no-level" then
         S.No_Level := True; I := I + 1;
      elsif A = "--no-beds" then
         S.No_Beds := True; I := I + 1;
      elsif A = "--no-cook-hold" then
         S.No_Cook_Hold := True; I := I + 1;
      elsif A = "--no-curing" then
         S.No_Curing := True; I := I + 1;
      elsif A = "--no-ladders" then
         S.No_Ladders := True; I := I + 1;
      elsif A = "--no-path-holes" then
         S.No_Path_Holes := True; I := I + 1;
      elsif A = "--no-cart-pull" then
         S.Cart_Pull := False; I := I + 1;
         Castle.Colony.Set_Cart_Pull (False);       --  (at once too: a colony founded by hand obeys it)
      elsif A = "--cart-pull" then
         S.Cart_Pull := True; I := I + 1;
         Castle.Colony.Set_Cart_Pull (True);
      elsif A = "--builders" then
         S.Builders := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--stockpile-least" then
         S.Stockpile_Least := Float'Value (Arg (1)); I := I + 2;
      elsif A = "--no-overflow" then        --  (as it is now: kept for the scripts that say it)
         S.No_Overflow := True; I := I + 1;
      elsif A = "--overflow" then
         S.Overflow := True; I := I + 1;
      elsif A = "--last-places" then
         S.Last_Places := Integer'Value (Arg (1)); I := I + 2;
      elsif A = "--no-storehouse" then
         S.No_Storehouse := True; I := I + 1;
      elsif A = "--no-stockman" then
         S.No_Stockman := True; I := I + 1;
      elsif A = "--no-carpenter" then
         S.No_Carpenter := True; I := I + 1;
      elsif A = "--no-water" then
         S.No_Water := True; I := I + 1;
      elsif A = "--no-top-cut" then
         S.No_Top_Cut := True; I := I + 1;
      elsif A = "--storehouse" then
         --  (LONG DEEP STAGING, metres: 12 8 1.5 unless said; 10 5 4.5 is the storehouse of before
         --  2026-11-21.  Set at once: it speaks of the storehouse begun from now on, in a colony the
         --  player founds by hand too.)
         Castle.Colony.Set_Store_Size (Long_B    => Positive (Float'Rounding (Float'Value (Arg (1)) * 4.0)),
                                       Deep_B    => Positive (Float'Rounding (Float'Value (Arg (2)) * 4.0)),
                                       Staging_B => Positive (Float'Rounding (Float'Value (Arg (3)) * 4.0)));
         I := I + 4;
      elsif A = "--one-cart-place" then
         Castle.Colony.Set_Cart_Search (False);     --  (the cart's one place before the storehouse, as it was)
         I := I + 1;
      elsif A = "--no-store-stacks" then
         Castle.Colony.Set_Store_Stacks (False);    --  (a place in the storehouse its own, one barrel to a place)
         I := I + 1;
      elsif A = "--stockyard-box" then
         S.Yard_Box := True;
         for K in 1 .. 3 loop
            S.Yard_Box_At (1, K) := Float'Value (Arg (K));
         end loop;
         I := I + 4;
      elsif A = "--stable-box" then
         S.Stable_Box := True;
         for K in 1 .. 3 loop
            S.Stable_Box_At (1, K) := Float'Value (Arg (K));
         end loop;
         I := I + 4;
      elsif A = "--no-stable-feed" then
         Castle.Colony.Set_Stable_Feed (False);     --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-stalls" then
         Castle.Colony.Set_Stable_Stalls (False);   --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-flat" then
         Castle.Colony.Set_Stable_Flat (False);     --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-way-out" then
         Castle.Colony.Set_Stable_Way_Out (False);      --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-whole" then
         Castle.Colony.Set_Stable_Whole (False);    --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-canvas" then
         Castle.Colony.Set_Canvas (False);
         I := I + 1;
      elsif A = "--no-door-first" then
         Castle.Colony.Set_Door_First (False);
         I := I + 1;
      elsif A = "--no-timber-clearance" then
         Castle.Colony.Set_Clear_Timber (False);
         I := I + 1;
      elsif A = "--no-cart-clearance" then
         Castle.Colony.Set_Clear_Carts (False);
         I := I + 1;
      elsif A = "--no-night-rack" then
         Castle.Colony.Set_Night_Rack (False);
         I := I + 1;
      elsif A = "--no-path-bends" then
         Castle.Nav.Set_Path_Bends (False);
         I := I + 1;
      elsif A = "--no-path-pull" then
         Castle.Colony.Set_Path_Pull (False);       --  (at once: a way chosen by its time alone, as before)
         I := I + 1;
      elsif A = "--no-build-drawn" then
         Castle.Colony.Set_Build_Drawn (False);     --  (at once: a building at 45 degrees built by its blocks as they stand, as before)
         I := I + 1;
      elsif A = "--no-bed-free" then
         Castle.Colony.Set_Bed_Free (False);        --  (at once: whoever a cart's bed shuts in is left there, as before)
         I := I + 1;
      elsif A = "--no-path-verge" then
         Castle.Colony.Set_Path_Verge (False);      --  (at once: the ground between a path and a zone beside it left as it lies)
         I := I + 1;
      elsif A = "--no-stable-walls" then
         Castle.Colony.Set_Stable_Walls (False);    --  (at once: a stable's banks left bare earth, as before)
         I := I + 1;
      elsif A = "--no-stable-roots" then
         Castle.Colony.Set_Stable_Roots (False);    --  (the land under a tree rooted beside a stable read two blocks low, as before 2026-12-12)
         I := I + 1;
      elsif A = "--no-pile-walls" then
         Castle.Colony.Set_Pile_Walls (False);      --  (at once: a stockpile made one level left with its banks bare, as before)
         I := I + 1;
      elsif A = "--no-pile-labour" then
         Castle.Colony.Set_Pile_Labour (False);     --  (at once: a stockpile made one level by nobody as it is put down, as before)
         I := I + 1;
      elsif A = "--no-whole-bushes" then
         Castle.Colony.Set_Whole_Bushes (False);
         I := I + 1;
      elsif A = "--no-wall-joins" then
         Castle.Colony.Set_Wall_Joins (False);
         I := I + 1;
      elsif A = "--no-wall-steps" then
         Castle.Colony.Set_Wall_Steps (False);     --  (a stockpile put down with a strip of one ring, walled sheer: as on
         I := I + 1;                               --  the morning of 2026-12-12)
      elsif A = "--no-pile-rim" then
         Castle.Colony.Set_Pile_Rim (False);        --  (at once: a stockpile put down against its paths, as before)
         I := I + 1;
      elsif A = "--no-stable-verge" then
         Castle.Colony.Set_Stable_Verge (False);    --  (at once: the strip between a stable and a path beside it left, as before)
         I := I + 1;
      elsif A = "--no-stable-beaten" then
         Castle.Colony.Set_Stable_Beaten (False);   --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-zone-level" then
         Castle.Colony.Set_Zone_Level (False);      --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-haul-carts" then
         Castle.Colony.Set_Haul_Carts (False);      --  (at once, as the stockhands')
         I := I + 1;
      elsif A = "--no-clear-of-pen" then
         Castle.Colony.Set_Clear_Of_Pen (False);    --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-cart-tracks" then
         Castle.Colony.Set_Cart_Tracks (False);
         I := I + 1;
      elsif A = "--no-cart-ways" then
         Castle.Colony.Set_Cart_Ways (False);       --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-eight-ways" then
         Castle.Colony.Set_Eight_Ways (False);      --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-bed-clear" then
         Castle.Colony.Set_Bed_Clear (False);       --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-end-turns" then
         Castle.Colony.Set_End_Turns (False);       --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-hand-turns" then
         Castle.Colony.Set_Hand_Turns (False);      --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-room-again" then
         Castle.Colony.Set_Room_Again (False);      --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-slower-hunger" then
         Castle.Colony.Set_Slower_Hunger (False);   --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-fuller-stew" then
         Castle.Colony.Set_Fuller_Stew (False);     --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-eat-ahead" then
         Castle.Colony.Set_Eat_Ahead (False);       --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-rely" then
         Castle.Colony.Set_Rely (False);            --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-rely-build" then
         Castle.Colony.Set_Rely_Build (False);      --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-rely-beds" then
         Castle.Colony.Set_Rely_Beds (False);       --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-stable-replace" then
         Castle.Colony.Set_Stable_Replace (False);  --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-yard-replace" then
         Castle.Colony.Set_Yard_Replace (False);    --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-rely-stable" then
         Castle.Colony.Set_Rely_Stable (False);     --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-workshop-supply" then
         Castle.Colony.Set_Workshop_Supply (False);
         I := I + 1;
      elsif A = "--no-rely-fit" then
         Castle.Colony.Set_Rely_Fit (False);        --  (the carpenter takes its log from the stockyard itself)
         I := I + 1;
      elsif A = "--no-rely-ladder" then
         Castle.Colony.Set_Rely_Ladder (False);     --  (a builder takes a roof's ladder, or its log, itself)
         I := I + 1;
      elsif A = "--no-rely-food" then
         Castle.Colony.Set_Rely_Food (False);       --  (the hungry eat from the stockyard themselves)
         I := I + 1;
      elsif A = "--no-early-hauls" then
         Castle.Colony.Set_Early_Hauls (False);
         I := I + 1;
      elsif A = "--no-local-first" then
         Castle.Colony.Set_Local_First (False);    --  (a load off a camp all to the staging, as before 2026-12-10)
         I := I + 1;
      elsif A = "--no-drop-floor" then
         Castle.Colony.Set_Drop_Floor (False);     --  (a hovel's drop at the highest floor there, as before 2026-12-11)
         I := I + 1;
      elsif A = "--no-shafts-ground" then
         Castle.Colony.Set_Shafts_Ground (False);  --  (a horse backed into the shafts on the cart's own level, as before 2026-12-12)
         I := I + 1;
      elsif A = "--no-stair-landing" then
         Castle.Colony.Set_Stair_Landing (False);  --  (the path before a stair as it lies, as before 2026-12-12)
         I := I + 1;
      elsif A = "--no-feet-down" then
         Castle.Colony.Set_Feet_Down (False);      --  (one who stops over a hole in its cell left there, as before 2026-12-12)
         I := I + 1;
      elsif A = "--no-deliveries" then
         Castle.Colony.Set_Deliveries (False);      --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-cart-roads" then
         Castle.Colony.Set_Cart_Roads (False);      --  (a cart's own way chosen by its length alone, as before 2026-12-09)
         I := I + 1;
      elsif A = "--no-paths-beside" then
         Castle.Colony.Set_Paths_Beside (False);    --  (a zone takes the path it is put down along, as before 2026-12-09)
         I := I + 1;
      elsif A = "--no-pile-ring" then
         Castle.Colony.Set_Pile_Ring (False);      --  (a stockpile put down with the path along its front alone,
         I := I + 1;                               --  as before 2026-12-10)
      elsif A = "--no-pile-purpose" then
         Castle.Colony.Set_Pile_Purpose (False);   --  (no stockpile designated for a purpose, as before 2026-12-10)
         I := I + 1;
      elsif A = "--no-yard-fire" then
         Castle.Colony.Set_Yard_Fire (False);      --  (a lumber yard with no campfire)
         I := I + 1;
      elsif A = "--lumber-yard" then
         if S.Lumber_N < S.Lumber'Last (1) then
            S.Lumber_N := S.Lumber_N + 1;
            for K in 1 .. 2 loop
               S.Lumber (S.Lumber_N, K) := Float'Value (Arg (K));
            end loop;
         end if;
         I := I + 3;
      elsif A = "--no-cart-sixteen" then
         Castle.Colony.Set_Cart_Sixteen (False);    --  (a cart takes eight loads, as before 2026-12-09)
         I := I + 1;
      elsif A = "--no-carpenter-aside" then
         Castle.Colony.Set_Carpenter_Aside (False); --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-horse-rounds" then
         Castle.Colony.Set_Horse_Rounds (False);    --  (at once, as the carts')
         I := I + 1;
      elsif A = "--no-stockhands" then
         Castle.Colony.Set_Stockhands (False);      --  (at once, as the staging's)
         I := I + 1;
      elsif A = "--name-stockhand" then          --  (member I named a stockhand by hand, as its menu's entry does)
         S.Name_Stockhand := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--no-staging" then
         Castle.Colony.Set_Staging (False);         --  (at once: a stockyard put down by hand is planned by it)
         I := I + 1;
      elsif A = "--no-stable-night" then
         Castle.Colony.Set_Stable_Night (False);    --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-turn" then
         S.No_Stable_Turn := True; I := I + 1;
         Castle.Colony.Set_Stable_Turn (False);     --  (at once, as the fence's)
      elsif A = "--no-stable-carts" then
         Castle.Colony.Set_Stable_Carts (False);    --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-stable-horses" then
         Castle.Colony.Set_Stable_Horses (False);   --  (at once, as the fence's)
         I := I + 1;
      elsif A = "--no-pen-fence" then
         Castle.Colony.Set_Pen_Fence (False);       --  (at once: a stable the player puts down by hand obeys it too)
         I := I + 1;
      elsif A = "--no-yard-box" then
         S.No_Yard_Box := True;
         Castle.Colony.Set_Yard_Box (False);       --  (at once too: a colony the player founds by hand is not scripted)
         I := I + 1;
      elsif A = "--stockyard" then
         S.Yard := True;
         for K in 1 .. 4 loop
            S.Yard_At (1, K) := Float'Value (Arg (K));
         end loop;
         I := I + 5;
      elsif A = "--no-yard-level" then
         S.No_Yard_Level := True; I := I + 1;
      elsif A = "--set-builders" then
         S.Set_Builders := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--name-stockman" then
         S.Name_Stockman := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--name-carpenter" then
         S.Name_Carpenter := Natural'Value (Arg (1)); I := I + 2;
      elsif A = "--no-roof-timbers" then
         S.No_Roof_Timbers := True; I := I + 1;
      elsif A = "--no-window-timber" then
         S.No_Window_Timber := True; I := I + 1;
      elsif A = "--no-path-level" then
         S.No_Path_Level := True; I := I + 1;
      elsif A = "--no-make-way" then
         S.No_Make_Way := True; I := I + 1;
      elsif A = "--no-reach-out" then
         S.No_Reach_Out := True; I := I + 1;
         Castle.Colony.Set_Reach_Out (False);          --  (where it is read: a game founded by hand obeys it too)
      elsif A = "--no-zigzag" then
         S.No_Zigzag := True; I := I + 1;
         Castle.Colony.Set_Zigzag (False);          --  (where it is read: a game founded by hand obeys it too)
      elsif A = "--no-paths-meet" then
         S.No_Paths_Meet := True; I := I + 1;
         Castle.Colony.Set_Paths_Meet (False);          --  (where it is read: a game founded by hand obeys it too)
      elsif A = "--no-path-clear" then
         Castle.Colony.Set_Path_Clear (False);          --  (where it is read: a path laid round what stands on it)
         I := I + 1;
      elsif A = "--no-landing-walls" then
         Castle.Colony.Set_Landing_Walls (False);
         I := I + 1;
      elsif A = "--no-door-treads" then
         Castle.Colony.Set_Door_Treads (False);
         I := I + 1;
      elsif A = "--no-door-meet" then
         S.No_Door_Meet := True; I := I + 1;
         Castle.Colony.Set_Door_Meet (False);
      elsif A = "--no-kill-home" then
         S.No_Kill_Home := True; I := I + 1;
         Castle.Colony.Set_Kill_Home (False);
      elsif A = "--no-full-truss" then
         S.No_Full_Truss := True; I := I + 1;
      elsif A = "--no-floor-boards" then
         S.No_Floor_Boards := True; I := I + 1;
         Castle.Colony.Set_Floor_Boards (False);
      elsif A = "--no-work-crews" then
         S.No_Work_Crews := True; I := I + 1;
         Castle.Colony.Set_Work_Crews (False);
      elsif A = "--no-build-help" then
         S.No_Build_Help := True; I := I + 1;
         Castle.Colony.Set_Build_Help (False);
      elsif A = "--no-arrival" then
         S.No_Arrival := True; I := I + 1;
         Castle.Colony.Set_Arrival (False);
      elsif A = "--no-place-level" then
         S.No_Place_Level := True; I := I + 1;
         Castle.Colony.Set_Place_Level (False);
      elsif A = "--no-cart-room" then
         S.No_Cart_Room := True; I := I + 1;
         Castle.Colony.Set_Cart_Room (False);
      elsif A = "--no-step-at-edge" then
         S.No_Step_At_Edge := True; I := I + 1;
         Castle.Colony.Set_Step_At_Edge (False);
      elsif A = "--pile-flat" then
         S.No_Pile_Flat := False; I := I + 1;       --  (the default since 2026-12-11: said, it undoes a --no-pile-flat before it)
         Castle.Colony.Set_Pile_Flat (True);
      elsif A = "--no-pile-flat" then
         S.No_Pile_Flat := True; I := I + 1;
         Castle.Colony.Set_Pile_Flat (False);       --  (at once too: a colony the player founds by hand is not scripted)
      elsif A = "--no-steep-refuse" then
         S.No_Steep_Refuse := True; I := I + 1;
         Castle.Colony.Set_Steep_Refuse (False);
      elsif A = "--pile-fall" then
         S.No_Pile_Fall := False; I := I + 1;       --  (the default since 2026-12-11, evening: said, it undoes a --no-pile-fall)
         Castle.Colony.Set_Pile_Fall (True);
      elsif A = "--no-pile-fall" then
         S.No_Pile_Fall := True; I := I + 1;
         Castle.Colony.Set_Pile_Fall (False);       --  (at once too: a colony the player founds by hand is not scripted)
      elsif A = "--wood-from" then
         S.Wood_From := Float'Value (Arg (1)); I := I + 2;
      elsif A = "--no-house-turn" then
         S.No_House_Turn := True; I := I + 1;
      elsif A = "--no-turn-ground" then
         S.No_Turn_Ground := True; I := I + 1;
      elsif A = "--no-keep-off" then
         S.No_Keep_Off := True; I := I + 1;
      elsif A = "--turn-fall" then
         S.Turn_Fall := True; I := I + 1;
      elsif A = "--no-ways-told" then
         S.No_Ways_Told := True; I := I + 1;
      elsif A = "--no-document-things" then
         Castle.Actions.Document_Things := False; --  (at once, as the names')
         I := I + 1;
      elsif A = "--no-document-skills" then
         Castle.Actions.Document_Skills := False; --  (at once, as the names')
         I := I + 1;
      elsif A = "--no-document-names" then
         Castle.Actions.Document_Names := False;  --  (at once: it is what is shown, and nothing of the colony's)
         I := I + 1;
      elsif A = "--no-yard-turn" then
         S.No_Yard_Turn := True; I := I + 1;
      elsif A = "--no-hovel-walk" then
         S.No_Hovel_Walk := True; I := I + 1;
      elsif A = "--no-smooth-covers" then
         S.No_Smooth_Covers := True; I := I + 1;
      elsif A = "--no-fence-pieces" then
         S.No_Fence_Pieces := True; I := I + 1;
      elsif A = "--one-stockpile" then
         S.One_Stockpile := True; I := I + 1;
      elsif A = "--stores-move" then
         S.Stores_Move := True; I := I + 1;
      elsif A = "--no-path-snap" then
         S.No_Path_Snap := True; I := I + 1;
         Castle.Actions.Path_Snap := False;       --  (at once: a game that loads a save founds nothing)
      elsif A = "--no-path-cut" then
         S.No_Path_Cut := True; I := I + 1;
         Castle.Actions.Path_Cut := False;        --  (at once, as the snap's)
      elsif A = "--no-wood-reach" then
         S.No_Wood_Reach := True; I := I + 1;
      elsif A = "--stockpile-stays" then
         S.Stockpile_Stays := True; I := I + 1;
      elsif A = "--one-to-a-bush" then
         S.One_To_A_Bush := True; I := I + 1;
      elsif A = "--cart-salt" then
         S.Cart_Salt := Integer'Value (Arg (1)); I := I + 2;
      elsif A = "--pace" then
         S.Pace := Float'Value (Arg (1)); I := I + 2;
      elsif A = "--world-deer" or else A = "--no-world-deer" then
         S.World_Deer := A = "--world-deer"; I := I + 1;
      elsif A = "--deer-scatter" then
         S.Deer_Scatter := True; I := I + 1;
      elsif A = "--herds-anywhere" then
         S.Herds_Anywhere := True; I := I + 1;
      elsif A = "--by-skill" then
         S.By_Skill := True; I := I + 1;
      elsif A = "--skills-at" then
         S.Skills_At := Float'Value (Arg (1)); I := I + 2;
      else
         return False;
      end if;
      return True;
   end Parse;

   function Body_Job (J : Castle.Colony.Job_Kind) return Castle.Bodies.Job_Kind is
     (case J is
         when Unassigned => Castle.Bodies.Idle,
         when Gatherer   => Castle.Bodies.Gatherer,
         when Forester   => Castle.Bodies.Forester,
         when Hunter     => Castle.Bodies.Hunter,
         when Porter     => Castle.Bodies.Porter,
         when Cook       => Castle.Bodies.Idle);

   procedure Apply (S : Setup; Seed : Castle.Hash.U64) is
      use Castle.Actions;
      function At_Ground (X, Y : Float) return Vec3 is ((X, Y, Castle.Nav.Surface_Z (X, Y)));
      P : constant Vec3 := At_Ground (S.Stake_X, S.Stake_Y);
      R : Result;
      Flat_0 : Natural := 0;        --  (the stockpiles made one level before an order: what it made flat is said)
      --  Everything here is the player's doing, through the action table.
      procedure Order_It (O : Order) is
      begin
         Perform (O, R);
      end Order_It;
   begin
      if P.Z < 0.0 then
         Put_Line ("--stake: nowhere to stand at" & Img (S.Stake_X, 1) & "," & Img (S.Stake_Y, 1));
         return;
      end if;
      Set_Skills (S.Skills);                         --  the world's to say, like the band's size
      Set_Demand_Chain (S.Demand);
      Set_Labour (S.Labour);
      if not S.Needs then
         Set_Needs (False);                          --  (said only when asked: a colony's own is on)
      end if;
      Castle.Herds.Set_Scatter (S.Deer_Scatter);     --  (before the stake: the herds are placed by it)
      Castle.Herds.Set_Walk_Off (not S.Herds_Anywhere);
      Set_Arrivals (S.Band, Castle.Hash.Derive (Seed, 7), S.Households);
      Set_Curing (not S.No_Curing);                  --  (before the stake: the cart comes with the band)
      Set_Arrival (not S.No_Arrival);                --  (and so does the way it comes)
      if S.Cart_Salt >= 0 then
         Set_Cart_Salt (S.Cart_Salt);
      end if;
      Order_It ((What => Raise_Stake, By => The_Player, Stake_At => P, As_Square => S.As_Square,
                 Stake_Way => S.Square_Way));
      if S.As_Square then
         Put_Line (if Has_Stake
                   then "the colony founded on a square: its middle at " & Img (Stake.X, 2) & ", " & Img (Stake.Y, 2)
                        & (if S.Square_Way mod 2 = 0 then ", squarely" else ", aslant") & ";"
                        & Natural'Image (Zone_At (Camp_Zone).Blocks) & " block columns of floor"
                        & (if Camp_State.Floor_Z >= 0.0
                           then ", to be level at " & Img (Camp_State.Floor_Z, 2) & " m (" & Img (Camp_State.To_Dig)
                                & " blocks of earth to dig off, " & Img (Camp_State.To_Fill) & " to fill)"
                           else "")
                        & "; a path round it," & Natural'Image (Paths_To_Lay) & " m to lay"
                   else "the square refused: " & Square_Refusal);
      end if;
      Set_Stone_From (S.Stone_From);
      Set_Wood_From (S.Wood_From);
      Set_Levelling (not S.No_Level);
      Set_Beds (not S.No_Beds);
      Set_Cook_Hold (not S.No_Cook_Hold);
      Set_Ladders (not S.No_Ladders);
      Set_Path_Holes (not S.No_Path_Holes);
      Set_Cart_Pull (S.Cart_Pull);
      if S.Builders >= 0 then
         Set_Builders (S.Builders);
      end if;
      if S.Stockpile_Least >= 0.0 then
         Set_Stockpile_Least (S.Stockpile_Least);
      end if;
      Set_Overflow (S.Overflow and then not S.No_Overflow);
      if S.Last_Places >= 0 then
         Set_Last_Places (S.Last_Places);
      end if;
      Set_Storehouse (not S.No_Storehouse);
      Set_Stockman (not S.No_Stockman);
      Set_Carpenter (not S.No_Carpenter);
      Set_Water (not S.No_Water);
      Set_Top_Cut (not S.No_Top_Cut);
      Set_Bush_Sharing (not S.One_To_A_Bush);
      Set_Yard_Level (not S.No_Yard_Level);
      Set_Stores_Move (S.Stores_Move and then not S.Stockpile_Stays);   --  (--stockpile-stays: the default since 2026-11-19)
      Set_One_Stockpile (S.One_Stockpile);
      Set_Box_Place (not S.No_Box_Place);
      Set_Yard_Box (not S.No_Yard_Box);
      Set_Make_Way (not S.No_Make_Way);
      Set_Reach_Out (not S.No_Reach_Out);
      Set_Zigzag (not S.No_Zigzag);
      Set_Paths_Meet (not S.No_Paths_Meet);
      Set_Door_Meet (not S.No_Door_Meet);
      Set_Kill_Home (not S.No_Kill_Home);
      Set_Wood_Reach (not S.No_Wood_Reach);
      Set_House_Turn (not S.No_House_Turn);
      Set_Turn_Ground (not S.No_Turn_Ground);
      Set_Keep_Off (not S.No_Keep_Off);
      Set_Turn_Fall (S.Turn_Fall);
      Set_Ways_Told (not S.No_Ways_Told);
      Set_Yard_Turn (not S.No_Yard_Turn);
      Set_Hovel_Walk (not S.No_Hovel_Walk);
      Set_Smooth_Covers (not S.No_Smooth_Covers);
      Set_Fence_Pieces (not S.No_Fence_Pieces);
      Castle.Actions.Path_Snap := not S.No_Path_Snap;     --  (how a path's line is read when it is ordered)
      Castle.Actions.Path_Cut := not S.No_Path_Cut;       --  (and stopped where it cannot be laid)
      Set_Path_Level (not S.No_Path_Level);
      Set_Roof_Timbers (not S.No_Roof_Timbers);
      Set_Full_Truss (not S.No_Full_Truss);
      Set_Build_Help (not S.No_Build_Help);
      Set_Work_Crews (not S.No_Work_Crews);
      Set_Floor_Boards (not S.No_Floor_Boards);
      Set_Place_Level (not S.No_Place_Level);
      Set_Cart_Room (not S.No_Cart_Room);
      Set_Step_At_Edge (not S.No_Step_At_Edge);
      Set_Pile_Flat (not S.No_Pile_Flat);
      Set_Stable_Turn (not S.No_Stable_Turn);
      Set_Steep_Refuse (not S.No_Steep_Refuse);
      Set_Pile_Fall (not S.No_Pile_Fall);
      Set_Window_Timber (not S.No_Window_Timber);
      if S.Pace > 0.0 then
         Set_Pace (S.Pace);
      end if;
      if S.All_Hands then
         Set_Extra_Hands (Max_Members);
         Set_Stretches (False);
      elsif S.Extra_Hands > 0 then
         Set_Extra_Hands (S.Extra_Hands);
      end if;
      if S.Skills_At >= 0.0 then                     --  a measuring band: nobody's doing
         for I in 1 .. Members loop
            for K in Working_Skill loop
               Set_Skill (I, K, S.Skills_At);
            end loop;
         end loop;
      end if;
      for K in 1 .. S.Path_N loop
         Order_It ((What => Lay_Path, By => The_Player,
                    From => At_Ground (S.Paths (K, 1), S.Paths (K, 2)),
                    To => At_Ground (S.Paths (K, 3), S.Paths (K, 4))));
         Put_Line (if R.Count = 0 then "path refused: " & Path_Refusal
                   elsif Labour then "path planned:" & R.Count'Image & " blocks of footpath to lay"
                   else "path laid:" & R.Count'Image & " blocks of footpath");
         if R.Count > 0 and then R.Stopped /= Not_Stopped then      --  (stopped short of the end asked: Path_Cut)
            Put_Line ("the path stops at " & Img (R.Reached.X, 2) & " " & Img (R.Reached.Y, 2) & ", short of "
                      & Img (S.Paths (K, 3), 2) & " " & Img (S.Paths (K, 4), 2) & ": "
                      & Path_Stop_Words (R.Stopped, None_Laid => False));
         end if;
      end loop;
      for K in 1 .. S.Road_N loop
         Order_It ((What => Lay_Road, By => The_Player,
                    From => At_Ground (S.Roads (K, 1), S.Roads (K, 2)),
                    To => At_Ground (S.Roads (K, 3), S.Roads (K, 4))));
         Put_Line (if R.Count = 0 then "road refused: " & Path_Refusal
                   elsif Labour then "road planned:" & R.Count'Image & " blocks of footpath to lay, two paths side by side"
                   else "road laid:" & R.Count'Image & " blocks of footpath");
         if R.Count > 0 and then R.Stopped /= Not_Stopped then
            Put_Line ("the road stops at " & Img (R.Reached.X, 2) & " " & Img (R.Reached.Y, 2) & ", short of "
                      & Img (S.Roads (K, 3), 2) & " " & Img (S.Roads (K, 4), 2) & ": "
                      & Path_Stop_Words (R.Stopped, None_Laid => False));
         end if;
      end loop;
      if S.Paths_Built and then Paths_To_Lay > 0 then
         Build_Paths_Now;                            --  footpath from nowhere, like the goods below
         Put_Line ("the paths laid");
      end if;
      for K in 1 .. S.Pile_N loop
         Flat_0 := Piles_Flattened;
         Order_It ((What => Zone_Stockpile, By => The_Player, X0 => S.Piles (K, 1), Y0 => S.Piles (K, 2),
                    X1 => S.Piles (K, 3), Y1 => S.Piles (K, 4)));
         declare
            Over : Natural := 0;               --  (of those, its overflow's)
         begin
            for C in Cell_Count - R.Count + 1 .. Cell_Count loop
               if Cell_At (C).Overflow then
                  Over := Over + 1;
               end if;
            end loop;
            Put_Line (if R.Count = 0 then "stockpile refused: " & Stockpile_Refusal
                      else "stockpile zoned:" & Natural'Image (R.Count - Over) & " cells"
                           & (if Over > 0 then " and" & Over'Image & " for its overflow round it" else ""));
            if Piles_Flattened > Flat_0 then
               Put_Line ("stockpile " & Last_Flat_Said);
            end if;
         end;
      end loop;
      for K in 1 .. S.Box_N loop
         declare
            Way : constant Way_Index := Natural (S.Boxes (K, 3)) mod 8;
            Mid : constant Vec3 := At_Ground (S.Boxes (K, 1), S.Boxes (K, 2));
            Plan : constant Box_Plan := Plan_Box (Stockpile_Box, Mid, Way);
         begin
            --  (through the colony's own routine, whatever Set_Box_Place says of the player's tool)
            Flat_0 := Piles_Flattened;
            Place_Box (Stockpile_Box, Mid, Way, R.Count);
            Put_Line (if R.Count = 0 then "stockpile refused: " & Box_Refusal
                      else "stockpile put down:" & R.Count'Image & " cells; its path from "
                           & Img (Plan.Where.From.X, 2) & ", " & Img (Plan.Where.From.Y, 2) & " to "
                           & Img (Plan.Where.To.X, 2) & ", " & Img (Plan.Where.To.Y, 2) & ", "
                           & Img (Plan.New_Path_M, 2) & " m of it new ("
                           & (case Plan.Where.Snap is
                                 when Free => "held free", when Along_Path => "along a path",
                                 when At_End => "at a path's end", when At_Middle => "at a path's middle") & ")"
                           & (if R.Count > 0 and then (Plan.Ring_N > 0 or else Plan.Ring_Left > 0)
                              then "; its pathway round it:" & Plan.Ring_N'Image & " stretches, " & Img (Plan.Ring_M, 2)
                                   & " m," & Plan.Ring_Left'Image & " parts left out"
                              else ""));
            if Piles_Flattened > Flat_0 then
               Put_Line ("stockpile " & Last_Flat_Said);
            end if;
         end;
      end loop;
      if S.Yard_Box then
         declare
            Way : constant Way_Index := Natural (S.Yard_Box_At (1, 3)) mod 8;
            Mid : constant Vec3 := At_Ground (S.Yard_Box_At (1, 1), S.Yard_Box_At (1, 2));
            Plan : constant Box_Plan := Plan_Box (Stockyard_Box, Mid, Way);
         begin
            --  (through the colony's own routine, whatever Set_Yard_Box says of the player's tool)
            Place_Box (Stockyard_Box, Mid, Way, R.Count);
            Put_Line (if R.Count = 0 then "stockyard refused: " & Box_Refusal
                      else "stockyard put down:" & R.Count'Image & " places, closed until its storehouse stands; its path from "
                           & Img (Plan.Where.From.X, 2) & ", " & Img (Plan.Where.From.Y, 2) & " to "
                           & Img (Plan.Where.To.X, 2) & ", " & Img (Plan.Where.To.Y, 2) & ", "
                           & Img (Plan.New_Path_M, 2) & " m of it new ("
                           & (case Plan.Where.Snap is
                                 when Free => "held free", when Along_Path => "along a path",
                                 when At_End => "at a path's end", when At_Middle => "at a path's middle") & ")"
                           & (if Plan.Lot.Ok then "" else "; ITS PLAN SAID NO"));
            if R.Count = 0 and then Plan.Lot.Ok then
               Put_Line ("stockyard: ITS PLAN SAID YES");
            end if;
         end;
      end if;
      if S.Stable_Box then
         declare
            Way : constant Way_Index := Natural (S.Stable_Box_At (1, 3)) mod 8;
            Mid : constant Vec3 := At_Ground (S.Stable_Box_At (1, 1), S.Stable_Box_At (1, 2));
            Plan : constant Box_Plan := Plan_Box (Stable_Box, Mid, Way);
         begin
            Place_Box (Stable_Box, Mid, Way, R.Count);
            Put_Line (if R.Count = 0 then "stable refused: " & Box_Refusal
                      else "stable put down:" & R.Count'Image & " block columns of ground; its path from "
                           & Img (Plan.Where.From.X, 2) & ", " & Img (Plan.Where.From.Y, 2) & " to "
                           & Img (Plan.Where.To.X, 2) & ", " & Img (Plan.Where.To.Y, 2) & ", "
                           & Img (Plan.New_Path_M, 2) & " m of it new ("
                           & (case Plan.Where.Snap is
                                 when Free => "held free", when Along_Path => "along a path",
                                 when At_End => "at a path's end", when At_Middle => "at a path's middle") & ")"
                           & (if Plan.Lot.Ok then "" else "; ITS PLAN SAID NO"));
            if R.Count = 0 and then Plan.Lot.Ok then
               Put_Line ("stable: ITS PLAN SAID YES");
            end if;
         end;
      end if;
      if (S.Box_N > 0 or else S.Yard_Box or else S.Stable_Box) and then S.Paths_Built and then Paths_To_Lay > 0 then
         Build_Paths_Now;
         Put_Line ("their paths laid");
      end if;
      if S.Yard then
         Order_It ((What => Zone_Stockyard, By => The_Player, X0 => S.Yard_At (1, 1), Y0 => S.Yard_At (1, 2),
                    X1 => S.Yard_At (1, 3), Y1 => S.Yard_At (1, 4)));
         Put_Line (if R.Count = 0 then "stockyard refused: " & Stockyard_Refusal
                   else "stockyard zoned:" & R.Count'Image & " places, closed until its storehouse stands");
      end if;
      --  (a stockpile designated a lumber yard, as its menu does it: --lumber-yard X Y; once every stockpile, the
      --  stockyard and the stable are put down, so that naming any of them says what the order says of it)
      for K in 1 .. S.Lumber_N loop
         declare
            Z : constant Natural := Zone_On (S.Lumber (K, 1), S.Lumber (K, 2));
            O : constant Order := (What => Designate_Stockpile, By => The_Player, Yard => Z, As_What => Lumber_Yard);
         begin
            Order_It (O);
            Put_Line (if R.Done then "lumber yard designated: stockpile" & Z'Image & ","
                                     & Natural'Image (Trees_Beside (Z)) & " trees standing within"
                                     & Integer'Image (Integer (Float'(Yard_Wood_M))) & " m of it"
                      else "lumber yard refused: " & Why_Not (O, R));
         end;
      end loop;
      if S.Camp then
         Order_It ((What => Zone_Camp, By => The_Player, Fire_At => At_Ground (S.Camp_X, S.Camp_Y)));
         Put_Line (if R.Done then "camp zoned" else "camp refused: " & Camp_Refusal);
         if R.Done and then Camp_State.Floor_Z >= 0.0 then
            Put_Line ("camp floor: to be level at " & Img (Camp_State.Floor_Z, 2) & " m:" & Camp_State.To_Dig'Image
                      & " blocks of earth to dig off," & Camp_State.To_Fill'Image & " to fill");
         end if;
         if R.Done and then S.Camp_Built and then not Camp_State.Built then
            Build_Camp_Now;                          --  a hearth from nowhere, like the goods below
            Put_Line ("the camp built");
         end if;
         if R.Done and then S.Stoke > 0.0 then       --  a fire from nowhere, like the goods below
            Stoke (S.Stoke);
            Put_Line ("the fire lit, " & Img (S.Stoke, 1) & " hours on it");
         end if;
      end if;
      for K in 1 .. S.Housing_N loop
         Order_It ((What => Zone_Housing, By => The_Player, X0 => S.Housing (K, 1), Y0 => S.Housing (K, 2),
                    X1 => S.Housing (K, 3), Y1 => S.Housing (K, 4)));
         Put_Line (if not R.Done then "housing refused: " & Housing_Refusal
                   else (if Housing_Joined > 0 then "housing extended: room for" else "housing zoned: room for")
                        & R.Count'Image & (if R.Count = 1 then " hovel" else " hovels")
                        & (if Housing_Joined > 0 then " now" else ""));
      end loop;
      for K in 1 .. S.Pull_N loop
         declare
            Begun : constant Vec3 := At_Ground (S.Pulls (K, 1), S.Pulls (K, 2));
            To_P  : constant Vec3 := At_Ground (S.Pulls (K, 3), S.Pulls (K, 4));
            Rows  : constant Pull_Rows := Pull_Rows'Val (Natural (S.Pulls (K, 5)) mod 3);
            Line  : constant Pull_View := Pull_Line (Begun, To_P);
         begin
            Order_It ((What => Pull_Housing, By => The_Player, Begun => Begun, Pulled_To => To_P, Rows => Rows));
            Put_Line (if not R.Done then "housing pull refused: " & Pull_Refusal
                      else "housing pulled " & (if Line.Along_Path then "along a path" else "with a line of its own")
                           & " from " & Img (Line.From.X, 2) & ", " & Img (Line.From.Y, 2) & " to "
                           & Img (Line.To.X, 2) & ", " & Img (Line.To.Y, 2) & ": " & Img (Pull_Path_M, 2)
                           & " m of path new," & Natural'Image (Pull_Rows_Zoned)
                           & (if Pull_Rows_Zoned = 1 then " row" else " rows") & " zoned, room for"
                           & R.Count'Image & (if R.Count = 1 then " hovel" else " hovels")
                           & (if Pull_Gave_Way > 0
                              then ";" & Natural'Image (Pull_Gave_Way) & " block columns of housing gave way under it"
                              else ""));
         end;
      end loop;
      for K in 1 .. S.Inside_N loop
         Order_It ((What => Fill_Housing, By => The_Player, Inside => (S.Inside (K, 1), S.Inside (K, 2), 0.0)));
         Put_Line (if not R.Done then "housing refused: " & Housing_Refusal
                   else (if Housing_Joined > 0 then "housing extended: room for" else "housing zoned: room for")
                        & R.Count'Image & (if R.Count = 1 then " hovel" else " hovels")
                        & (if Housing_Joined > 0 then " now" else ""));
      end loop;
      if S.Homes_Built and then S.Housing_N + S.Inside_N + S.Pull_N > 0 then
         Build_Homes_Now;                            --  houses from nowhere, like the goods below
         Put_Line ("homes built:" & House_Count'Image);
      end if;
      for K in Item_Kind loop                        --  goods from nowhere: no actor's doing
         if S.Supply (K) > 0 then
            declare
               Placed : Natural;
            begin
               Supply (K, S.Supply (K), Placed);
               Put_Line ("supplied" & Placed'Image & " " & Name (K));
            end;
         end if;
      end loop;
      if S.By_Skill and then S.Skills then
         --  each job to whoever of those still without one is best at its skill
         declare
            Wanted : constant array (Job_Kind) of Natural :=
              [Unassigned => 0, Gatherer => S.Gatherers, Forester => S.Foresters, Porter => S.Porters,
               Hunter => S.Hunters, Cook => S.Cooks];
            Order  : constant array (1 .. 5) of Job_Kind := [Gatherer, Forester, Porter, Hunter, Cook];
         begin
            for J of Order loop
               for N in 1 .. Wanted (J) loop
                  declare
                     Best : Natural := 0;
                  begin
                     for I in 1 .. Members loop
                        if Can_Work (I) and then Job_Of (I) = Unassigned
                          and then (Best = 0 or else Skill_Of (I, Job_Skill (J)) > Skill_Of (Best, Job_Skill (J)))
                        then
                           Best := I;
                        end if;
                     end loop;
                     exit when Best = 0;
                     Order_It ((What => Give_Job, By => The_Player, Whom => Best, Job => J));
                  end;
               end loop;
            end loop;
         end;
      else
         for I in 1 .. Members loop
            declare
               J : constant Job_Kind :=
                 (if I <= S.Gatherers then Gatherer
                  elsif I <= S.Gatherers + S.Foresters then Forester
                  elsif I <= S.Gatherers + S.Foresters + S.Porters then Porter
                  elsif I <= S.Gatherers + S.Foresters + S.Porters + S.Hunters then Hunter
                  elsif I <= S.Gatherers + S.Foresters + S.Porters + S.Hunters + S.Cooks then Cook
                  else Unassigned);
            begin
               if J /= Unassigned then
                  Order_It ((What => Give_Job, By => The_Player, Whom => I, Job => J));
               end if;
            end;
         end loop;
      end if;
      for I in 1 .. Members loop                     --  and those said one by one
         if S.Job_Set (I) then
            Order_It ((What => Give_Job, By => The_Player, Whom => I, Job => S.Job_Given (I)));
         end if;
      end loop;
      declare                                        --  (and the first of the foresters set to building)
         Left : Natural := S.Set_Builders;
      begin
         for I in 1 .. Members loop
            if Left > 0 and then Castle.Job_Ladder.Trades (Builder).Rises_From (Job_Of (I)) then
               Order_It ((What => Make_Builder, By => The_Player, Whom => I, Job => Castle.Job_Ladder.Trades (Builder).Base));
               Left := Left - 1;
            end if;
         end loop;
      end;
      if S.Name_Stockhand in 1 .. Members then
         Order_It ((What => Make_Stockhand, By => The_Player, Whom => S.Name_Stockhand,
                    Job => Castle.Job_Ladder.Trades (As_Stockhand).Base));
      end if;
      if S.Name_Stockman in 1 .. Members then        --  (and the stockman and the carpenter named by hand)
         Order_It ((What => Make_Stockman, By => The_Player, Whom => S.Name_Stockman,
                    Job => Castle.Job_Ladder.Trades (As_Stockman).Base));
      end if;
      if S.Name_Carpenter in 1 .. Members then
         Order_It ((What => Make_Carpenter, By => The_Player, Whom => S.Name_Carpenter,
                    Job => Castle.Job_Ladder.Trades (As_Carpenter).Base));
      end if;
      if S.Wood_Given then                           --  else the colony's own: a surplus of 20, or with no chain no limit
         Order_It ((What => Set_Reserve, By => The_Player, Kind => Wood, Amount => S.Wood_Reserve));
      end if;
      Order_It ((What => Spare_Apples, By => The_Player, On => not S.Fell_Apples));
      for K in Item_Kind loop
         if K in Straw | Meat | Vegetables | Apples | Grain or else (K in Hive_Goods | Fish and then S.Reserves (K) > 0) then
            Order_It ((What => Set_Reserve, By => The_Player, Kind => K, Amount => S.Reserves (K)));
         end if;
      end loop;
      Order_It ((What => Castle.Actions.Spare_Deer, By => The_Player, On => S.Spare_Deer));
      Order_It ((What => Set_Winter_Store, By => The_Player, Days => S.Winter_Store));
      Put_Line ("the band:");
      for I in 1 .. Members loop
         Put_Line ("  " & Name_Of (I) & ", "
                   & Castle.Bodies.Describe (Genome_Of (I), (Job => Body_Job (Job_Of (I)), Winter => False, Cloak_Off => False))
                   & (if Skills and then Has_Skill (Job_Of (I))
                      then "; " & Name (Job_Skill (Job_Of (I))) & " " & Img (Skill_Of (I, Job_Skill (Job_Of (I))), 2)
                           & " (learns x" & Img (Aptitude_Of (I, Job_Skill (Job_Of (I))), 1) & ")"
                      else ""));
      end loop;
   end Apply;

   function Deer_Alive return Natural is
      N : Natural := 0;
   begin
      for K in 1 .. Castle.Herds.Deer_Slots loop
         if Castle.Herds.Alive (K) then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Deer_Alive;

   function Colony_Line return String is
      Working, Carried_N, Hungry_N, Asleep_N : Natural := 0;
   begin
      if not Has_Stake then
         return "";
      end if;
      for I in 1 .. Members loop
         if Job_Of (I) /= Unassigned then
            Working := Working + 1;
         end if;
         if Hungry (I) then
            Hungry_N := Hungry_N + 1;
         end if;
         if Asleep (I) then
            Asleep_N := Asleep_N + 1;
         end if;
         if Carrying (I) = Berries then
            Carried_N := Carried_N + Carried (I);
         end if;
      end loop;
      return "colony:" & Members'Image & " in the band," & Living'Image & " living," & Working'Image
        & " at work, tick" & Ticks'Image & ";" & Stored (Berries)'Image & " berries stored,"
        & Carried_N'Image & " carried," & Berries_Left'Image & " on"
        & Bush_Count'Image & " bushes;" & Trees_Felled'Image & " of" & Tree_Count'Image
        & " trees felled," & Stored (Wood)'Image & " logs stored," & Logs_Lying'Image & " lying;"
        & Stored (Straw)'Image & " straw," & Stored (Stone)'Image & " stone," & Stored (Grain)'Image
        & " grain stored;" & Deer_Alive'Image
        & " deer in" & Castle.Herds.Herd_Count'Image & " herds;" & Kills'Image & " killed with" & Shots'Image
        & " arrows," & Stored (Meat)'Image & " meat," & Stored (Hide)'Image & " hides stored;"
        & Eaten'Image & " food eaten," & Hungry_N'Image & " hungry," & Asleep_N'Image & " asleep, food for "
        & Img (Food_Days, 1) & " days, confidence" & Integer (100.0 * Confidence)'Image & " %";
   end Colony_Line;

   --  The water in the square is shared. Report that stock once,
   --  then show needs at the level of the people who have them.
   procedure Put_Households is
      People, Workers, Families : Natural := 0;
   begin
      if not Household_Start then
         return;
      end if;
      for H in 1 .. Members loop
         if (for some I in 1 .. Members => Household_Of (I) = H) then
            Families := Families + 1;
            for I in 1 .. Members loop
               if Household_Of (I) = H then
                  if not Dead (I) then
                     People := People + 1;
                  end if;
                  if Can_Work (I) then
                     Workers := Workers + 1;
                  end if;
                  Put_Line ("household:" & H'Image & " member" & I'Image & " " & Name_Of (I)
                            & " " & Role_Of (I)'Image & " " & Job_Of (I)'Image
                            & " home" & Home_Of (I)'Image & " bed " & Has_Bed (I)'Image
                            & " fed" & Integer'Image (Integer (100.0 * Fed_Of (I))) & " cold " & Cold (I)'Image
                            & " " & Doing (I)'Image & (if Dead (I) then "" else " " & Status (I)));
               end if;
            end loop;
         end if;
      end loop;
      Put_Line ("retinue:" & Families'Image & " households," & People'Image & " living," & Workers'Image
                & " workers," & Food_A_Day'Image & " food points per day," & Stored (Water)'Image & " water stored");
      if Drinking_Water then
         declare
            Taken, Used, Waiting : Natural := 0;
         begin
            for I in 1 .. Members loop
               Taken := Taken + Drinks_Of (I);
               if Thirsty (I) then
                  Waiting := Waiting + 1;
               end if;
               Put_Line ("drink: member" & I'Image & " household" & Household_Of (I)'Image & " cups"
                         & Drinks_Of (I)'Image & " due " & Thirsty (I)'Image);
            end loop;
            for K in 1 .. Cell_Count loop
               if Cell_At (K).Fit = Water_Barrel then
                  Used := Used + Cups_Served (K);
                  Put_Line ("cask:" & K'Image & " pails" & Cell_At (K).Count'Image & " served"
                            & Cups_Served (K)'Image & " at" & Cell_At (K).Centre.X'Image
                            & " " & Cell_At (K).Centre.Y'Image & " closed " & Cell_At (K).Closed'Image);
               end if;
            end loop;
            Put_Line ("water: drawn" & Pails_Drawn'Image & " held" & Have (Water)'Image & " served" & Used'Image
                      & " cups" & Taken'Image & " waiting" & Waiting'Image);
         end;
      end if;
      for K in Cart_Provision loop
         Put_Line ("provision: " & K'Image & " cart" & Cart.Stores (K)'Image & " carried"
                   & Natural'Image (Have (K) - Stored (K)) & " stored" & Stored (K)'Image
                   & " eaten" & Eaten_Raw (K)'Image);
      end loop;
   end Put_Households;

   procedure Put_Report (After_Colony_Line : String := "") is
   begin
      if not Has_Stake then
         return;
      end if;
      Put_Line (Colony_Line & After_Colony_Line);
      if Castle.Herds.World_Deer then
         declare
            Remote : constant Natural := Castle.Deer_Ranges.Count - Castle.Herds.Herd_Count;
            Total : constant Natural := Remote * Castle.Deer_Ranges.Habitat.Initial_Size + Deer_Alive;
         begin
            Put_Line ("wildlife:" & Total'Image & " deer across the map," & Deer_Alive'Image
                      & " in contact," & Remote'Image & " undisturbed families");
         end;
      end if;
      if Stored (Fish) + Put_In_Pot (Fish) > 0 then
         Put_Line ("fish:" & Stored (Fish)'Image & " stored," & Put_In_Pot (Fish)'Image & " put in the pot");
      end if;
      for Id in Fishing.Ground_Id loop
         declare
            G : constant Castle.Fishing_Grounds.Ground := Fishing.Marked (Id);
         begin
            if G.Count > 0 then
               Put_Line ("fishing: bank" & Id'Image & " at " & Img (G.X, 2) & " " & Img (G.Y, 2) &
                         " with" & G.Count'Image & " places");
               for Rod in 1 .. G.Count loop
                  Put_Line ("  cast" & Rod'Image & " " & G.Rods (Rod).Kind'Image & " from " &
                            Img (G.Rods (Rod).Feet.X, 2) & " " & Img (G.Rods (Rod).Feet.Y, 2) &
                            " to " & Img (G.Rods (Rod).Target.X, 2) & " " &
                            Img (G.Rods (Rod).Target.Y, 2) & " " & Fishing.Confirm (Id, Rod)'Image);
               end loop;
            end if;
         end;
      end loop;
      Put_Households;
      if Has_Camp then
         declare
            C : constant Camp_View := Camp_State;
         begin
            if not C.Built then
               Put_Line ("camp: being built:" & C.Ground_Left'Image & " square metres of ground to make ready, stone"
                         & C.Stones'Image & " of" & Integer'Image (Hearth_Stones) & ", wood" & C.Frame'Image & " of"
                         & Integer'Image (Hearth_Wood));
            end if;
            Put_Line ("camp: fire " & (if C.Burning then "burning (" & Img (C.Fuel_H, 1) & " h)"
                                       elsif C.Dying then "dying down (" & Img (C.Ember_H, 1) & " h)" else "out") & ","
                      & C.Logs'Image & " logs stacked," & C.Burnt'Image & " burnt," & C.Seats'Image & " seats; stew"
                      & C.Stew'Image & " in the pot," & Cooked'Image & " cooked from" & Put_In_Pot (Meat)'Image
                      & " meat," & Put_In_Pot (Vegetables)'Image & " vegetables," & Put_In_Pot (Berries)'Image
                      & " berries," & Put_In_Pot (Apples)'Image & " apples," & Put_In_Pot (Grain)'Image
                      & " grain; eaten raw" & Eaten_Raw (Berries)'Image
                      & " berries," & Eaten_Raw (Vegetables)'Image & " vegetables," & Eaten_Raw (Apples)'Image
                      & " apples");
         end;
      end if;
      for I in 1 .. Members loop
         if Job_Of (I) = Cook then
            Put_Line ("the cook, " & Name_Of (I) & ": " & Status (I));
         end if;
      end loop;
      if Skills then
         Put_Line (Skills_Line);
      end if;
      if Demand_Chain then
         Put_Line (Demand_Line);
      end if;
      if Housing_Line /= "" then
         Put_Line (Housing_Line);
      end if;
      if Storehouse_Line /= "" then
         Put_Line (Storehouse_Line);
      end if;
      if Beds_Line /= "" then
         Put_Line (Beds_Line);
      end if;
      if Cart_Line /= "" then
         Put_Line (Cart_Line);
      end if;
      if Arrival_Line /= "" then
         Put_Line (Arrival_Line);
      end if;
      Put_Stables;
      if Ladders_Line /= "" then
         Put_Line (Ladders_Line);
      end if;
   end Put_Report;

   --  Ladders ("": none has been made).
   function Ladders_Line return String is
      Carried_N : Natural := 0;
   begin
      if Ladders_Made = 0 then
         return "";
      end if;
      for I in 1 .. Members loop
         if Carrying (I) = Ladder then
            Carried_N := Carried_N + Carried (I);
         end if;
      end loop;
      return "ladders:" & Ladders_Made'Image & " made," & Ladders_Standing'Image & " standing at a house,"
        & Stored (Ladder)'Image & " stored," & Carried_N'Image & " carried," & Ladders_Lost'Image & " lost";
   end Ladders_Line;

   --  The arrival ("": none, or no stake yet): the way in, where the carts stand and the horses, when
   --  the last of the band was at its place.
   function Arrival_Line return String is
      function Name (D : Integer) return String is
        (case D is
            when 0 => "north", when 1 => "north-north-east", when 2 => "north-east", when 3 => "east-north-east",
            when 4 => "east", when 5 => "east-south-east", when 6 => "south-east", when 7 => "south-south-east",
            when 8 => "south", when 9 => "south-south-west", when 10 => "south-west", when 11 => "west-south-west",
            when 12 => "west", when 13 => "west-north-west", when 14 => "north-west", when others => "north-north-west");
      A : constant Arrival_View := Arrival_Of;
      function Flat_Dist (P, Q : Vec3) return Float is
        (Ada.Numerics.Elementary_Functions.Sqrt ((P.X - Q.X) ** 2 + (P.Y - Q.Y) ** 2));
      function Where_Cart (K : Positive) return String is
         C : constant Cart_View := Cart_Of (K);
      begin
         return (if not C.Here then "none"
                 elsif C.Towed and then C.By = 0 then "waiting in the shafts"
                 elsif C.Towed then "in tow by " & Name_Of (C.By)
                 else Img (Flat_Dist (C.At_P, Stake), 1) & " m from the stake at" & Img (C.At_P.X, 2) & ","
                      & Img (C.At_P.Y, 2));
      end Where_Cart;
      function Horses_At return String is
         R : Ada.Strings.Unbounded.Unbounded_String;
      begin
         for K in 1 .. Horse_Count loop
            Ada.Strings.Unbounded.Append
              (R, (if K = 1 then " (" else ", ") & Img (Horse (K).At_P.X, 2) & "," & Img (Horse (K).At_P.Y, 2)
                  & (if Horse (K).Rider > 0 then " carrying " & Name_Of (Horse (K).Rider)
                     elsif Horse (K).Cart > 0 then " in the shafts" elsif Horse (K).Led_By > 0 then " led" else "")
                  & (if K = Horse_Count then ")" else ""));
         end loop;
         return Ada.Strings.Unbounded.To_String (R);
      end Horses_At;
   begin
      if not Arrival or else not Has_Stake then
         return "";
      elsif not A.Tried then
         return "the arrival: not yet on its way";
      elsif A.Bearing < 0 and then Horse_Count = 0 then
         return "the arrival: no way in found, the band where the stake was raised";
      end if;
      --  (the way in is a measure, not saved: a loaded colony's is not known)
      return "the arrival: "
        & (if A.Bearing < 0 then "its way in not known (loaded)"
           else "a way in of " & Img (A.Long, 1) & " m from the " & Name (A.Bearing)
                & (if A.Cart_M >= A.Long - 0.01 then " (a cart's way all of it)"
                   else " (a cart's way for " & Img (A.Cart_M, 1) & " m of it)"))
        & "; the lord's cart " & Where_Cart (1)
        & (if Cart_Count >= 2 then "; the kit cart " & Where_Cart (2) else "")
        & (if Cart_Count >= 3 then "; the baggage cart " & Where_Cart (3) else "")
        & ";" & Horse_Count'Image & " horses" & Horses_At
        & (if A.In_At >= 0.0 then "; all in at hour " & Img (Float (A.In_At - 24.0 * Long_Float'Floor (A.In_At / 24.0)), 2)
           else "; not all in");
   end Arrival_Line;

   function Stable_Line (Z : Positive) return String is
      P : constant Pen_View := Pen_At (Z);
      G : constant Stable_Ground_View := Stable_Ground (Z);
      Feed : constant Manger_View := Manger_At (Z);
      Horses_In, Carts_In, Stabled : Natural := 0;
      function Spots return String is
         R : Ada.Strings.Unbounded.Unbounded_String;
      begin
         for K in 1 .. Horse_Count loop
            Ada.Strings.Unbounded.Append (R, " " & Img (Horse (K).At_P.X, 1) & "," & Img (Horse (K).At_P.Y, 1));
         end loop;
         Ada.Strings.Unbounded.Append (R, "; carts at");
         for K in 1 .. Cart_Count loop
            Ada.Strings.Unbounded.Append (R, " " & Img (Cart_Of (K).At_P.X, 1) & "," & Img (Cart_Of (K).At_P.Y, 1));
         end loop;
         return Ada.Strings.Unbounded.To_String (R);
      end Spots;
   begin
      for K in 1 .. Horse_Count loop
         if Horse (K).Here and then Zone_On (Horse (K).At_P.X, Horse (K).At_P.Y) = Z then
            Horses_In := Horses_In + 1;
            if In_Stall (K) then
               Stabled := Stabled + 1;
            end if;
         end if;
      end loop;
      for K in 1 .. Cart_Count loop
         if Cart_Of (K).Here and then not Cart_Of (K).Towed and then Zone_On (Cart_Of (K).At_P.X, Cart_Of (K).At_P.Y) = Z then
            Carts_In := Carts_In + 1;
         end if;
      end loop;
      return (if Z = Stable then "the stable: " else "second stable: ")
        & (if Zone_At (Z).Built and then P.Laid = 0 then "nothing built (the stable stands as placed)"
           elsif Zone_At (Z).Built then "its building and its pen stand (" & Img (P.Laid) & " blocks)"
           elsif P.Beds_Left > 0 then "bedding stalls, " & Img (P.Beds_Left) & " left, "
             & Img (Open_Stalls (Z)) & " stalls open"
           elsif P.To_Remove > 0 then "new enclosure standing, " & Img (P.To_Remove)
             & " blocks of the old end and fence left, " & Img (Open_Stalls (Z)) & " stalls open"
           elsif P.Ground_Left > 0 then "its building's ground being made level, " & Img (P.Ground_Left) & " block columns left"
           else "being built, " & Img (P.Laid) & " of " & Img (P.Blocks) & " blocks laid, " & Img (P.Logs_Got)
                & " of " & Img (P.Logs) & " logs and " & Img (P.Sheaves_Got) & " of " & Img (P.Sheaves)
                & " sheaves brought")
        & (if Zone_At (Z).Built and then P.Wall_Blocks > 0 and then Castle.Colony.Stable_Walls
           then "; its banks' walls " & Img (P.Wall_Laid) & " of " & Img (P.Wall_Blocks) & " blocks laid, "
                & Img (P.Stones_Got) & " of " & Img (P.Stones) & " stones brought"
           else "")
        & (if Zone_At (Z).Built and then P.Laid = 0 then ""
           else "; its ground " & Img (G.Its) & " of the " & Img (G.Box) & " block columns of its box, fence on "
                & Img (G.Fenced) & " of " & Img (G.Rim - G.Banked) & " columns round its pen"
                & (if G.Banked > 0 then ", bank enclosing " & Img (G.Enclosed) & " of " & Img (G.Banked) else "")
                & (if G.Rim_Water > 0 then ", " & Img (G.Rim_Water) & " of them water" else "")
                & ", yard bare earth on " & Img (G.Yard_Bare) & " of " & Img (G.Yard) & "," & G.Bush'Image
                & " blocks of bush on it")
        & (if Feed.Here then "; straw at its place" & Feed.Staged'Image & ", in its trough" & Feed.Sheaves'Image
                             & "," & Feed.Eaten'Image & " eaten"
           else "")
        & ";" & Horses_In'Image & " horses in it"
        & (if Stabled > 0 then " (" & Img (Stabled) & " in its stalls)"
           else "")
        & "," & Carts_In'Image & " carts; a led horse or a cart in tow moved at most "
        & Img (Led_Step_Most, 2) & " m in a step, a cart in tow turned at most " & Img (Tow_Turn_Most, 1)
        & " degrees in a step; horses at" & Spots;
   end Stable_Line;

   procedure Put_Stables (Indent : String := "") is
   begin
      if Stable > 0 then
         Put_Line (Indent & Stable_Line (Stable));
         if Spare_Stable > 0 then
            Put_Line (Indent & Stable_Line (Spare_Stable));
         end if;
      end if;
   end Put_Stables;

   --  The lord's cart and the salt ("": no curing, or no stake yet).
   function Cart_Line return String is
   begin
      if not Curing or else not Has_Stake then
         return "";
      end if;
      return "salt:" & (if Cart.Here then Cart.Salt'Image & " lb in the cart" else " no cart") & ","
        & Stored (Salt)'Image & " stored;" & Deer_Salted'Image & " deer salted," & Deer_Unsalted'Image
        & " not," & Meat_Lost'Image & " lb of meat lost"
        & (if Cart.Here and then (Cart_Pull or else Stable > 0 or else Cart.Towed)
           then "; the cart " & (if Cart.Towed and then Cart.By = 0 then "waiting in the shafts"
                                 elsif Cart.Towed then "in tow by " & Name_Of (Cart.By)
                                 elsif Cart_In_Stockpile then "in a stockpile"
                                 elsif Stable > 0 and then Zone_On (Cart.At_P.X, Cart.At_P.Y) = Stable then "in the stable"
                                 else "where it stood")
           else "");
   end Cart_Line;

   --  Beds: who of the living has one where it sleeps, and the straw in
   --  them all ("": nobody makes beds, or there is no camp yet).
   function Beds_Line return String is
      Have : Natural := 0;
      --  whoever has none where it sleeps, once the camp stands, and what it is at
      function Without (I : Positive) return String is
        (if I > Members then ""
         else (if not Dead (I) and then not Has_Bed (I) then "; without one: " & Name_Of (I) & " (" & Status (I) & ")" else "")
              & Without (I + 1));
   begin
      if not Beds or else not Has_Camp then
         return "";
      end if;
      for I in 1 .. Members loop
         if not Dead (I) and then Has_Bed (I) then
            Have := Have + 1;
         end if;
      end loop;
      return "beds:" & Have'Image & " of" & Living'Image & " have one," & Straw_In_Beds'Image & " sheaves in them"
        & (if Camp_State.Built then Without (1) else "");
   end Beds_Line;

   function Housing_Line return String is
      function Dwelling (V : House_View) return Boolean is
        (V.Kind = Castle.Buildings.Hovel and then V.Zone > 0 and then Fisheries.Hut_At (V.Zone) = 0);
      Standing_N, Building_N, Home_N, Razing_N : Natural := 0;
      function From (H : Positive) return String is
      begin
         if H > House_Count then
            return "";
         end if;
         declare
            V : constant House_View := House_At (H);
         begin
            return
              (if V.Phase = Standing or else not Dwelling (V) then ""
               elsif V.Marked
               then "; a hovel being taken down: " & Img (V.Placed) & " of " & Img (V.Blocks) & " blocks left"
                    & (if V.Builder in 1 .. Members then ", by " & Name_Of (V.Builder) else ", no builder") & From (H + 1)
               else "; a hovel: "
                    & (case V.Phase is
                          when Ground => "the ground", when Flooring => "the floor", when Framing => "the frame",
                          when Walling => "the walls",
                          when Roofing => "the roof", when Trimming | Yard | Standing => "the roof's trimming")
                    & " " & Img (Integer (100.0 * Float (V.Placed) / Float (Integer'Max (1, V.Blocks)))) & " %, wood "
                    & Img (V.Got (Wood)) & " of " & Img (V.Takes (Wood)) & ", straw " & Img (V.Got (Straw)) & " of "
                    & Img (V.Takes (Straw))
                    & (if V.Takes (Stone) > 0 then ", stone " & Img (V.Got (Stone)) & " of " & Img (V.Takes (Stone)) else "")
                    & (if V.Builder in 1 .. Members then ", built by " & Name_Of (V.Builder) else ", no builder")
                    & (case V.Waits is
                          when Not_Waiting | For_A_Builder => "", when For_Wood => ", waits for wood",
                          when For_Straw => ", waits for straw", when For_A_Way => ", no way to it",
                          when For_Stone => ", waits for stone"))
              & From (H + 1);
         end;
      end From;
      --  with some at home, whoever has a home and is not in it, and what it is at
      function Away (I : Positive) return String is
        (if I > Members then ""
         else (if Housed (I) and then not Dead (I) and then not At_Home (I)
               then "; not at home: " & Name_Of (I) & " (" & Status (I) & ")" else "")
              & Away (I + 1));
   begin
      if (for all H in 1 .. House_Count => not Dwelling (House_At (H)))
        and then not (for some Z in 1 .. Zone_Count => Zone_At (Z).Kind = Habitation_Zone)
      then
         return "";
      end if;
      for H in 1 .. House_Count loop
         if not Dwelling (House_At (H)) then
            null;                                  --  (the storehouse: its own line)
         elsif House_At (H).Phase = Standing then
            Standing_N := Standing_N + 1;
         elsif House_At (H).Marked then
            Razing_N := Razing_N + 1;              --  (nobody's, coming down: not one being built)
         else
            Building_N := Building_N + 1;
         end if;
      end loop;
      for I in 1 .. Members loop
         if At_Home (I) then
            Home_N := Home_N + 1;
         end if;
      end loop;
      return "housing:" & Standing_N'Image & " standing," & Building_N'Image & " being built,"
        & (if Razing_N > 0 then Razing_N'Image & " being taken down," else "") & Homeless'Image
        & " without a home,"
        & (if not Household_Start then "" elsif Homes_Needed = 1 then " 1 household waiting,"
           else Homes_Needed'Image & " households waiting,")
        & Home_N'Image & " at home, room for" & Lot_Count'Image & " more"
        & (if Room_Short then " (no room for the next)" else "") & From (1)
        & (if Home_N > 0 then Away (1) else "");
   end Housing_Line;

   --  The storehouse: how far on, what it has of what it takes, who builds
   --  it ("" before the second morning, or with it off).
   --  What the storehouse's places hold, by what they are fitted out as,
   --  and who keeps it and makes for it.
   function Fitted_Line return String is
      use Ada.Strings.Unbounded;
      Out_S : Unbounded_String;
      procedure Part (F : Fitting; Title : String) is
         Places, Made_N, Full, Two_High, Stacked : Natural := 0;
         Held : array (Item_Kind) of Natural := [others => 0];
         Parts : Unbounded_String;
      begin
         for K in 1 .. Cell_Count loop
            declare
               C : constant Cell_View := Cell_At (K);
            begin
               if C.Fit = F and then not C.Closed then
                  Places := Places + 1;
                  if C.Made then
                     Made_N := Made_N + 1;
                  end if;
                  if C.Second then
                     Two_High := Two_High + 1;
                  end if;
                  if C.Count > 0 then
                     Full := Full + 1;
                     Held (C.Kind) := Held (C.Kind) + C.Count;
                     if F = Floor and then C.Count > Cell_Limit (C.Kind) then
                        Stacked := Stacked + 1;      --  (more than a place's own: baskets on baskets)
                     end if;
                  end if;
               end if;
            end;
         end loop;
         for K in Item_Kind loop
            if Held (K) > 0 then
               Parts := Parts & (if Length (Parts) > 0 then ", " else "") & Img (Held (K)) & " " & Name (K);
            end if;
         end loop;
         if F = Staging and then Places = 0 then      --  (a storehouse with no places on its staging: as before them)
            return;
         end if;
         Out_S := Out_S & (if Length (Out_S) > 0 then "; " else "") & Title & " " & Img (Places)
           & (if F in Shelf | Meat_Barrel | Water_Barrel
              then " (" & Img (Made_N) & " made" & (if Two_High > 0 then ", " & Img (Two_High) & " two high" else "") & ")"
              else "")
           & (if Stacked > 0 then " (" & Img (Stacked) & " stacked)" else "")
           & (if Full > 0 then ": " & To_String (Parts) else "");
      end Part;
   begin
      Part (Staging, "on the staging");
      Part (Floor, "floor");
      Part (Shelf, "shelves");
      Part (Meat_Barrel, "meat barrels");
      Part (Water_Barrel, "water barrels");
      Part (Cover, "under the coverings");
      Part (Lean, "against the wall");
      return To_String (Out_S)
        & "; stockman " & (if Stockman in 1 .. Members then Name_Of (Stockman) else "none")
        & (if Stockhands
           then "; stockhands "
                & (if Stockhand (1) in 1 .. Members then Name_Of (Stockhand (1)) else "none")
                & (if Stockhand (2) in 1 .. Members then ", " & Name_Of (Stockhand (2)) else "")
           else "")
        & "; carpenter " & (if Carpenter in 1 .. Members then Name_Of (Carpenter) else "none")
        & "; the cart " & (if Cart.Here then (if Cart_At_Storehouse then "at the storehouse's front, " else "elsewhere, ")
                              & Img (Cart.Salt) & " lb of salt in it" else "gone");
   end Fitted_Line;

   function Storehouse_Line return String is
   begin
      if Storehouse = 0 then
         return (if Storehouse_Note = "" then "" else "storehouse: none: " & Storehouse_Note);
      end if;
      declare
         V : constant House_View := House_At (Storehouse);
      begin
         if V.Phase = Standing then
            return "storehouse: on the stockyard, standing; " & Fitted_Line;
         end if;
         return "storehouse: on the stockyard, "
           & (case V.Phase is
                 when Ground => "its ground", when Flooring => "its floor", when Framing => "its frame",
                 when Walling => "its walls", when Roofing => "its roof", when Trimming => "its roof's trimming",
                 when Yard => "its yard", when Standing => "standing")
           & (if V.Phase = Standing then ""
              else " " & Img (Integer (100.0 * Float (V.Placed) / Float (Integer'Max (1, V.Blocks)))) & " %, wood "
                   & Img (V.Got (Wood)) & " of " & Img (V.Takes (Wood)) & ", straw " & Img (V.Got (Straw)) & " of "
                   & Img (V.Takes (Straw))
                   & (if V.Takes (Stone) > 0 then ", stone " & Img (V.Got (Stone)) & " of " & Img (V.Takes (Stone)) else "")
                   & (if V.Builder in 1 .. Members then ", built by " & Name_Of (V.Builder) else ", no builder")
                   & (case V.Waits is
                         when Not_Waiting | For_A_Builder => "", when For_Wood => ", waits for wood",
                         when For_Straw => ", waits for straw", when For_A_Way => ", no way to it",
                         when For_Stone => ", waits for stone"));
      end;
   end Storehouse_Line;

   function Resting_N return Natural is
      N : Natural := 0;
   begin
      for I in 1 .. Members loop
         if Person (I).Resting then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Resting_N;

   function Demand_Line return String is
      F : constant Good_View := Food_Demand;
      function Days (Points : Natural) return String is
        (Img ((if F.A_Day > 0 then Float (Points) / Float (F.A_Day) else 0.0), 1));
      function From (K : Item_Kind) return String is
         G : constant Good_View := Demand_For (K);
      begin
         return (if G.High > 0
                 then "; " & Name (K) & " " & Img (G.Have) & " of " & Img (G.High)
                      & (if G.Asked then (if G.Makers = 0 then ", asked of nobody" else ", asked") else "")
                 else "")
           & (if K = Item_Kind'Last then "" else From (Item_Kind'Succ (K)));
      end From;
   begin
      return "demand: food " & Days (F.Have) & " of " & Days (F.High) & " days"
        & (if F.Asked then (if F.Makers = 0 then ", asked of nobody" else ", asked") else "")
        & From (Item_Kind'First) & ";" & Resting_N'Image & " at rest";
   end Demand_Line;

   function Skills_Line return String is
      function From (S : Skill_Kind) return String is
         Sum : Float := 0.0;
         N   : Natural := 0;
      begin
         for I in 1 .. Members loop
            if not Dead (I) and then Has_Skill (Job_Of (I)) and then Job_Skill (Job_Of (I)) = S then
               Sum := Sum + Skill_Of (I, S);
               N := N + 1;
            end if;
         end loop;
         return (if N = 0 then "" else " " & Name (S) & " " & Img (Sum / Float (N), 2) & " (" & Img (N) & ")")
           & (if S = Working_Skill'Last then "" else From (Skill_Kind'Succ (S)));
      end From;
   begin
      return "skills:" & From (Working_Skill'First);
   end Skills_Line;

   procedure Put_Who is
   begin
      Put_Households;
      for I in 1 .. Members loop
         if not Dead (I) then
            Put_Line ("  who: " & Name_Of (I) & "," & Integer (100.0 * Fed_Of (I))'Image & " % fed: " & Status (I)
                      & (if Aloft (I) then " (up its ladder, " & Img (Shown_At (I).Z - Where (I).Z, 1) & " m)" else "")
                      --  (one that starves, or cannot get somewhere: where it is, to find the pit it is in)
                      & (if Person (I).Starving or else Status (I) = "can't get there"
                         then " (at " & Img (Where (I).X, 1) & " " & Img (Where (I).Y, 1) & " " & Img (Where (I).Z, 2) & ")"
                         else ""));
         end if;
      end loop;
      for H in 1 .. House_Count loop                 --  (and each ladder standing: how far its foot is under the eave)
         if Ladder_At (H).Standing then
            Put_Line ("  ladder: at house" & H'Image & " (" & Img (House_At (H).Door.X, 0) & ", " & Img (House_At (H).Door.Y, 0)
                      & "), side" & Ladder_At (H).Side'Image & ", its foot " & Img (Ladder_At (H).Top.Z - Ladder_At (H).Foot.Z, 2)
                      & " m under the eave and "
                      & Img (Ada.Numerics.Elementary_Functions.Sqrt ((Ladder_At (H).Top.X - Ladder_At (H).Foot.X) ** 2
                                   + (Ladder_At (H).Top.Y - Ladder_At (H).Foot.Y) ** 2), 2) & " m out from it");
         end if;
      end loop;
   end Put_Who;

   function Food_Line (Hours : Long_Float) return String is
      Min_Fed  : Float := 1.0;
      Sum_Fed  : Float := 0.0;
      Hungry_N, Cold_N : Natural := 0;
      H : constant Float := Castle.Climate.Hour_Of_Day (Castle.Climate.Game_Hours (Hours));
   begin
      for I in 1 .. Members loop
         if not Dead (I) then
            Min_Fed := Float'Min (Min_Fed, Fed_Of (I));
            Sum_Fed := Sum_Fed + Fed_Of (I);
         end if;
         if Hungry (I) then
            Hungry_N := Hungry_N + 1;
         end if;
         if Cold (I) then
            Cold_N := Cold_N + 1;
         end if;
      end loop;
      return "food: day"
        & Integer (Float'Floor (Castle.Climate.Day_Of_Year (Castle.Climate.Game_Hours (Hours))))'Image & " "
        & Img (H, 1) & " h: " & Living'Image & " living, confidence" & Integer (100.0 * Confidence)'Image
        & " %, fed " & Img (100.0 * Min_Fed, 0) & "/"
        & Img (100.0 * Sum_Fed / Float'Max (1.0, Float (Living)), 0)
        & " %, hungry" & Hungry_N'Image & ", cold" & Cold_N'Image & ", eaten" & Eaten'Image & ", cooked" & Cooked'Image
        & ", stew" & Camp_State.Stew'Image & ", days " & Img (Food_Days, 2) & " (held " & Img (Store_Held_Days, 1)
        & "), deer" & Deer_Alive'Image & ", burnt" & Camp_State.Burnt'Image
        & "; stored meat" & Stored (Meat)'Image & ", veg" & Stored (Vegetables)'Image & ", berries"
        & Stored (Berries)'Image & ", apples" & Stored (Apples)'Image & ", grain" & Stored (Grain)'Image
        & ", logs" & Stored (Wood)'Image
        & "; in the pot meat" & Put_In_Pot (Meat)'Image & ", veg" & Put_In_Pot (Vegetables)'Image
        & ", berries" & Put_In_Pot (Berries)'Image & ", apples" & Put_In_Pot (Apples)'Image
        & ", grain" & Put_In_Pot (Grain)'Image
        & "; raw" & Natural'Image (Eaten_Raw (Berries) + Eaten_Raw (Vegetables) + Eaten_Raw (Apples))
        & "; kills" & Kills'Image & ", pulled" & Vegetables_Pulled'Image & ", berries left" & Berries_Left'Image
        & ", apples left" & Apples_Left'Image
        & (if Demand_Chain
           then "; asked:" & (if Food_Demand.Asked then " food" else "")
                & (if Demand_For (Meat).Asked then " meat" else "")
                & (if Demand_For (Vegetables).Asked then " vegetables" else "")
                & (if Demand_For (Wood).Asked then " wood" else "")
                & (if Demand_For (Straw).Asked then " straw" else "")
                & (if Demand_For (Stone).Asked then " stone" else "")
                & ", at rest" & Resting_N'Image
           else "")
        & (if Has_Camp and then not Camp_State.Built
           then "; camp to build: ground" & Camp_State.Ground_Left'Image & ", stone" & Camp_State.Stones'Image
                & ", wood" & Camp_State.Frame'Image
                & (if Camp_State.To_Dig + Camp_State.To_Fill > 0
                   then ", to dig" & Camp_State.To_Dig'Image & ", to fill" & Camp_State.To_Fill'Image else "")
           else "")
        & (if Looking_M > 0.0 then "; looking as far as " & Img (Looking_M, 0) & " m" else "")
        & (if Paths_To_Lay > 0 then "; path to lay:" & Paths_To_Lay'Image & " m" else "")
        & (if Housing_Line /= "" then "; " & Housing_Line else "")
        & (if Storehouse_Line /= "" then "; " & Storehouse_Line else "")
        & (if Beds_Line /= "" then "; " & Beds_Line else "")
        & (if Cart_Line /= "" then "; " & Cart_Line else "")
        & (if Labour and then At_Extra > 0 and then Extra_Hands < Members      --  (while there is a limit)
           then "; at extra tasks" & At_Extra'Image & " (of" & Extra_Hands'Image & " at most)" else "");
   end Food_Line;

end Castle.Scenario;
