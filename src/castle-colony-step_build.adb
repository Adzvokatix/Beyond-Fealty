separate (Castle.Colony)
procedure Step_Build (I : Positive) is
   M  : Member renames Band (I);
   Ok : Boolean;
   --  it is at a metre of path (else at a patch of the camp's ground)
   At_Path : constant Boolean := M.Site_Seg in 1 .. N_Paths and then M.Site_M > 0;
   --  what it came for is still to do
   --  (stone in its hands for the square's walls: whatever is left to lay at that patch, or near it)
   At_Wall : constant Boolean := not At_Path and then M.Use_For = For_Wall and then M.Carried > 0 and then M.Carry = Stone;
   --  (at the stable's pen: its fence)
   At_Pen  : constant Boolean := not At_Path and then M.Use_For = For_Pen;
   At_Bed : constant Boolean := At_Pen and then (Bedding (M) or else Stall_Care (M));
   Shared_Stand : constant Boolean := At_Pen and then M.Patch = 0 and then Share_Pen_Work;
   --  (stone in its hands for a stockpile's walls, on its floor beside them: Set_Pile_Walls; or empty hands, come
   --  to dig the earth off a ledge of a wall stepped in its strip: Set_Wall_Steps)
   At_Pile_Wall : constant Boolean :=
     not At_Path and then M.Use_For = For_Pile_Wall
     and then ((M.Carried > 0 and then M.Carry = Stone) or else (M.Carried = 0 and then Pile_Digs_Left > 0));
   --  (at a stockpile's ground, to make it level: Set_Pile_Labour)
   At_Pile_Ground : constant Boolean := not At_Path and then M.Use_For = For_Pile_Ground;
   Wanted  : constant Boolean :=
     (if At_Path then Path_Todo (M.Site_Seg, M.Site_M) and then not Waiting_For_Clearance (M.Spot, 0.8)
      elsif At_Wall then M.Patch > 0
      elsif At_Pile_Wall then Pile_Walls_Wanted
      elsif At_Pile_Ground then Pile_Ground_Left > 0
      elsif At_Pen and then M.Patch in 1 .. 3 then Manger_At (Feed_Zone (M.Other_Feed)).Here
      elsif At_Bed then Stall_Beds.Wanted (M)
      elsif At_Pen and then M.Patch = 9 then Unpen_Wanted        --  (a stable ordered removed, taken down)
      elsif At_Pen then Pen_Wanted or else Pen_Walls_Wanted
      else M.Patch > 0 and then not Camp_Built);

   function Change_Kit return Boolean is
     (Site_Tools and then (Stable_Needs_Dig /= M.Gear (EQ.Shovel)
                           or else (Work_Crews and then Stable_Needs_Roll /= M.Gear (EQ.Builders_Roll))));

   --  Done with that metre: its stretch is still its own (it thinks again,
   --  and goes on to the next of it); with no stretches, it has none.
   procedure Leave_Metre is
   begin
      M.Site_M := 0;
      if not Stretches_On then
         M.Site_Seg := 0;
         M.Site_Laid := 0;
      end if;
   end Leave_Metre;
begin
   case M.State is
      when To_Patch =>
         if Cleanout (M) then
            Stall_Beds.Check_Approach (M, Ok);
         elsif At_Pen and then M.Patch = 0 and then M.Site > 0
           and then (M.Replan or else Tick_N >= M.Check_Tick)
         then
            --  Repair a walk from a house with the same clearance as Go_Pen.
            declare
               Beds : constant Site_Areas := Stacks_Of (M.Site);
            begin
               Keep_Route_Good (M, Ok, Beds (1), Beds (2));
            end;
         else
            Keep_Route_Good (M, Ok);
         end if;
         if Ok and then At_Pile_Wall then
            Ok := Reaches_Wall (M, M.Spot);
         elsif Ok and then At_Bed and then Wanted then
            Ok := Stall_Beds.In_Reach (M);
         end if;
         if not Ok or else not Wanted then
            if not Ok and then At_Pen and then On_Feed_Trip (M) then
               Remember_Failure (M, (if M.Other_Feed then Other_Feed_Fail else Feed_Fail), Seconds => 300);
            elsif not Ok and then At_Bed and then Stall_Care (M) then
               Remember_Failure (M, Bed_Fail (M.Patch), Seconds => 120);
            elsif not Ok and then At_Pen then
               Remember_Failure (M, (if M.Patch = 9 then Unpen_Fail else Pen_Fail), Seconds => 120);
            elsif not Ok and then At_Pile_Wall then
               Remember_Failure (M, Pile_Wall_Fail, Seconds => 120);
            elsif not Ok and then At_Pile_Ground then
               Remember_Failure (M, Pile_Ground_Fail, Seconds => 120);
            elsif not Ok and then M.Patch > 0 then
               Remember_Failure (M, Patch_Fail + M.Patch);
            elsif not Ok and then At_Path then
               Remember_Failure (M, Path_Fail + (M.Site_Seg * 33 + M.Site_M) mod 1_400);
            end if;
            Leave_Sweepings (M);
            if At_Pile_Ground or else On_Feed_Trip (M) or else At_Bed then
               M.Other_Feed := False;
               M.Use_For := For_Store;
            end if;
            M.Patch := 0;
            Leave_Metre;
            M.State := Idle;
            M.Wait := 0.3;
         --  Stopping short of the standing place can leave a diagonal
         --  corner beyond reach. Keep walking until the stone can be laid.
         elsif Walk_On (M, (if Shared_Stand then 0.0
                            elsif At_Bed then 0.03
                            elsif At_Pile_Wall and then Flat_Dist (M.Pos, M.Spot) > Wall_Bout_Reach
                            then 0.0 else 0.7)) then
            if Shared_Stand and then not Stand_Clear (I, M.Pos, Arrived => True) then
               --  A repaired route can end beside a different post.
               --  Keep the load and ask for another stand.
               M.State := Idle;
               M.Wait := 0.3;
               return;
            elsif At_Pen and then M.Patch in 1 .. 3 then
               --  straw for the horses put down at its place or in the trough; or (come to the place for
               --  some) taken, and on to the trough with it
               if not Fodder_In (I) then
                  M.Other_Feed := False;
                  M.Use_For := For_Store;
                  M.State := Idle;
                  M.Wait := 0.5;
               end if;
               return;
            elsif At_Pen and then M.Patch = 0 then
               Pen_Log_In (I);                       --  (a log brought: put down there, to be laid)
               if Change_Kit then
                  --  Leave the delivery here. Someone may have finished
                  --  the ground while this worker was on the way.
                  M.State := Idle;
                  M.Wait := 0.0;
                  M.Use_For := For_Store;
                  return;
               end if;
            end if;
            M.State := Tamping;
            M.Work := 0.0;
            if At_Pen and then M.Patch = 0 and then Work_Crews and then Site_Tools
              and then M.Gear (EQ.Builders_Roll) and then Laying_Stable (I)
            then
               --  Keep the step facing this course even as another
               --  builder works ahead. Spot also survives a reload.
               declare
                  First : constant Worksite.Stroke := Stable_Stroke (I);
               begin
                  if First.Kind /= Worksite.No_Work then
                     M.Spot := First.Target;
                  end if;
               end;
            end if;
         end if;

      when Tamping =>
         M.Work := M.Work + Tick_S * Work_Rate (M, Site_Work);
         if not Wanted or else (At_Bed and then not Stall_Beds.In_Reach (M))
           or else (At_Pen and then M.Patch = 0 and then Change_Kit)
         then
            --  A neighbour may have finished the last patch while
            --  this worker was tamping. Change duty before framing.
            Leave_Sweepings (M);
            if At_Pile_Ground or else At_Bed or else (At_Pen and then Site_Tools) then
               M.Use_For := For_Store;
            end if;
            M.Patch := 0;
            Leave_Metre;
            M.State := Idle;
         elsif M.Work >= (if Cleanout (M) then Dress_S else Tamp_S) then
            if Site_Tools and then Shovelling (I) and then not Cleanout (M) then
               Used_Tool (M, EQ.Shovel);
            end if;
            if At_Path then
               Lay_Metre (M.Site_Seg, M.Site_M);
               M.Site_Laid := Natural'Min (255, M.Site_Laid + 1);
            elsif At_Pen and then M.Patch = 9 then
               Unpen_Bout (I);
               M.Use_For := For_Store;
            elsif At_Bed then
               if Mucking (M) or else M.Patch in Reclaim_Litter then
                  if Stall_Beds.Lift (I) then
                     return;
                  end if;
               else
                  Stall_Beds.Spread (I);
               end if;
               M.Use_For := For_Store;
            elsif At_Pen then
               Pen_Bout (I);
               M.Use_For := For_Store;
            elsif At_Pile_Wall then
               --  a stone's worth of a stockpile's walls laid, the nearest first, from what is in its hands
               Pile_Wall_Bout (I);
               if M.Carried = 0 then
                  M.Use_For := For_Store;
               end if;
            elsif At_Pile_Ground then
               --  a square metre of a stockpile's ground made level, the nearest of it first
               Pile_Ground_Bout (I);
               M.Use_For := For_Store;
            elsif At_Wall then
               --  a stone's worth of wall laid, and the earth over a ledge or a stair's steps dug off
               declare
                  Laid, Dug : Natural;
               begin
                  Wall_Bout (M.Patch, I, Wall_Per_Stone, Laid, Dug);
                  if Laid > 0 then
                     M.Carried := M.Carried - 1;
                     if M.Carried = 0 then
                        M.Carry := Nothing;
                        M.Use_For := For_Store;
                     end if;
                  end if;
               end;
            else
               Make_Ready (M.Patch, (if Earth_Loads_On then I else 0));
               if M.Carried > 0 and then M.Carry = Earth then
                  M.Use_For := For_Floor;            --  (what it dug off: for a hollow, if one wants it)
               end if;
               Check_Built;
            end if;
            if Site_Tools and then M.Duty = Level_Ground and then M.Carried = 0 then
               --  Keep this worker's crew place during the short pause
               --  between patches, as on a continuous stretch of path.
               M.After_Rack := Help_Crew;
            end if;
            M.Patch := 0;
            Leave_Metre;
            M.State := Idle;
            M.Wait := 0.2;
         end if;

      when others =>
         null;
   end case;
end Step_Build;
