separate (Castle.Colony)
package body Scaffolds is
   use Worksite;

   --  The folded frame stands at the end of the tool rack, clear of
   --  the hooks. Face it from the same side as a worker taking a tool.
   function Park return Scaffold is
      X : constant Vec3 := Proposed_Across;
      Y : constant Vec3 := Cross ((0.0, 0.0, 1.0), X);
      --  At camp the bench and foot traffic share the right end.
      --  At the store the left end is beside the loading door.
      Offset : constant Float := (if Store_Stands then 1.65 else -1.80);
      P : constant Vec3 := Proposed_Rack + X * Offset - Y * Scaffold_Deck_M;
   begin
      return (On_Ground (P.X, P.Y), Y, Packed_Rungs);
   end Park;

   --  A path can be graded under a folded bay. Resolve the same
   --  nearby walking floor for display and for the next pickup.
   --  Never move it to another storey or across to a different cell.
   function Resting return Scaffold is
      S : Scaffold := Portable.Rack;
      P : Vec3 renames S.Base;
      List : Castle.Nav.Floor_List;
      N : Natural;
      Near : constant Integer := B (P.Z + 0.01);
      Best : Natural := Castle.Nav.Climb_B + 1;
   begin
      Castle.Nav.Floors_At (B (P.X) / Castle.Nav.Cell_B, B (P.Y) / Castle.Nav.Cell_B, N, List);
      for K in 1 .. N loop
         if List (K).Speed > 0.0 and then abs (List (K).Z - Near) < Best then
            Best := abs (List (K).Z - Near);
            P.Z := Float (List (K).Z) * 0.25;
         end if;
      end loop;
      return S;
   end Resting;

   --  The centre line alone can clear the fire while a projecting
   --  foot or rail sweeps a seat. Keep both site stacks in the plan.
   function Seating return Castle.Nav.Footprint is
     (if Camp_Built and then Trips_On then
         (Camp_At, Camp_Off (1.0, 0.0), Seat_R + 0.90, Seat_R + 0.90)
      else Castle.Nav.No_Footprint);

   function In_Use return Boolean is
     (for some J in 1 .. N_Members => Band (J).Stage_Tick > 0);

   --  A dropped kit retains its position. The next builder can
   --  collect it there, even if the tool rack has since moved.
   procedure Drop (I : Positive) is
      M : Member renames Band (I);
   begin
      if Portable.Hand = I then
         if Portable.Phase = Seeking_Bay then
            Portable := (if Portable.Rack = Park then (others => <>)
                         else (Phase => Left_On_Ground, Rack => Portable.Rack, others => <>));
         else
            Portable := (Phase => Left_On_Ground, Rack => (M.Pos, Portable.Heading, Packed_Rungs), others => <>);
         end if;
      elsif Trips_On and then M.Stage_Tick > 0
        and then (for all J in 1 .. N_Members => J = I or else Band (J).Stage_Tick = 0)
      then
         Portable := (Phase => Left_On_Ground, Rack => (M.Pos, M.Stage.Forward, Packed_Rungs), others => <>);
      end if;
   end Drop;

   function Reserved (H, I : Positive) return Boolean is
     (Portable.Phase in Seeking_Bay .. Carrying_Bay and then Portable.Hand /= I
      and then Band (Portable.Hand).Site = H);

   --  There is one current course per house. Keep it for the worker
   --  on the deck while the rest bring straw or prepare the next pat.
   function Occupied (H, Exclude : Positive) return Boolean is
     (Reserved (H, Exclude) or else
      (for some J in 1 .. N_Members => J /= Exclude and then Band (J).Site = H
         and then Band (J).Stage_Tick > 0 and then Band (J).State = Raising));

   function Upper (H : Natural) return Boolean is
     (Climbing and then Work_Crews and then H in 1 .. N_Houses
      and then not Houses (H).Built and then not Houses (H).Raze
      and then Houses (H).Infill > 0 and then Houses (H).Lying (Straw) > 0
      and then (Houses (H).F.Turn = 0 or else Built_Drawn (Houses (H).F))
      and then Houses (H).Course (1).Z > Pad_Z (Houses (H).F) + 1.375);

   --  Both rows of legs must land together. Test between them too,
   --  all the way to the head of the worker on the highest plank.
   function Supported (I, H : Positive; S : Scaffold; Stacks : Site_Areas) return Boolean is
      F : CB.House renames Houses (H).F;
      Across : constant Vec3 := (S.Forward.Y, -S.Forward.X, 0.0);
      Floor : constant Integer := B (S.Base.Z + 0.01);
      Crown : constant Integer := B (Scaffold_Top (S).Z) + Castle.Nav.Head_B;
      Mid : constant Vec3 := S.Base + S.Forward * Scaffold_Deck_M;
      --  Doorway_At is in the unturned frame.
      Local : constant Vec3 := (if Built_Drawn (F) then To_Frame (F, Mid) else Mid);

      function Clear (X, Y : Float) return Boolean is
         P : constant Vec3 := S.Base + Across * X + S.Forward * Y;
         U : constant Integer := B (P.X);
         V : constant Integer := B (P.Y);
      begin
         return Off_Stacks (P, Stacks) and then House_Place (H, P.X, P.Y) /= In_Its_Wall
           and then (Y < 0.0 or else Class_Of (Mat (U, V, Floor - 1)) = Solid)
           and then (for all Z in Floor .. Crown => Class_Of (Mat (U, V, Z)) not in Solid | Liquid);
      end Clear;
   begin
      for K in 1 .. Doorway_Count (H) loop
         declare
            D : constant Doorway_View := Doorway_At (H, K);
         begin
            if Dot (Local - D.Foot, D.Along) in -0.55 .. D.Width + 0.55
              and then abs Dot (Local - D.Foot, D.Inward) < 1.5
            then
               return False;
            end if;
         end;
      end loop;
      for K in 1 .. N_Members loop
         if K /= I and then not Band (K).Is_Dead and then Flat_Dist (Mid, Band (K).Pos) < 0.70 then
            return False;
         end if;
      end loop;
      --  At 45 degrees the standards can fall in different voxels
      --  from every point of the deck grid. Test their real axes.
      for Side in 0 .. 1 loop
         declare
            X : constant Float := (if Side = 0 then -Scaffold_Rail_M else Scaffold_Rail_M);
         begin
            if not Clear (X, Scaffold_Edge_M) or else not Clear (X, Scaffold_Inner_M) then
               return False;
            end if;
         end;
      end loop;
      --  Leave room behind the rungs for the climber's boots and back.
      for X in -2 .. 2 loop
         for Y in -4 .. 1 loop
            if not Clear (Float (X) * Scaffold_Half_M / 2.0,
                          Scaffold_Deck_M + Float (Y) * (Scaffold_Deck_M - Scaffold_Edge_M))
            then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Supported;

   --  Fit the height to this particular panel and this ground. The
   --  builder should arrive with the daub just below shoulder height.
   function Stand (I, H, J : Positive; Base : Vec3; Stacks : Site_Areas) return Scaffold is
      Hs : House_Rec renames Houses (H);
      Raw : Vec3 renames Hs.Course (J);
      Mark : constant Vec3 := Frame_Point (Hs.F, Raw);
      --  Turned normals are differences of world coordinates. Remove
      --  the rounding error before storing a heading in a save.
      N : constant Vec3 := Normalize (Panel_Normal (Hs.F, Raw));
      Forward : constant Vec3 := (if Dot (Mark - Base, N) < 0.0 then N * (-1.0) else N);
      Face : constant Vec3 := Mark - Forward * (if Hs.Recessed (J) then 0.0625 else 0.125);
      --  Leave headroom for the next two rows in a new gable lift.
      Start : constant Float := (if Hs.F.Gable_Courses and then Hs.Gable_First > 0
                                 and then Hs.Placed + J >= Hs.Gable_First then 0.65 else 0.90);
      S : constant Scaffold := (Base, Forward,
        Integer'Max (2, Integer'Min (12, Integer ((Face.Z - Base.Z - Start) / Scaffold_Rise_M))));
      Feet : constant Vec3 := Scaffold_Top (S);
   begin
      if Face.Z > Base.Z + 1.375 and then Can_Press (Flat_Dist (Feet, Face), Face.Z - Feet.Z)
        and then Dot (Mark - Feet, Forward) >= 0.90 * Flat_Dist (Feet, Mark)
        and then Frame_Clear (H, Feet, Mark) and then Supported (I, H, S, Stacks)
      then
         return S;
      end if;
      return No_Scaffold;
   end Stand;

   function Deck_Work (M : Member) return Boolean is
     (M.Wing /= 0 or else (Trips_On and then Decks_On and then M.Stage_Tick > 0));

   --  Only a paid run on the same face can be worked in one stance.
   --  Look at each panel in blueprint order, never across a corner
   --  or through a timber to an easier face further along the wall.
   function Pressable (H, J : Positive; S : Scaffold; Feet : Vec3) return Boolean is
      Hs : House_Rec renames Houses (H);
      Raw : Vec3 renames Hs.Course (J);
      Q : constant Vec3 := Frame_Point (Hs.F, Raw);
      Face : constant Vec3 := Q - S.Forward * (if Hs.Recessed (J) then 0.0625 else 0.125);
   begin
      return abs Dot (Panel_Normal (Hs.F, Raw), S.Forward) > 0.999
        and then Dot (Q - Feet, S.Forward) >= 0.90 * Flat_Dist (Feet, Q)
        and then Can_Press (Flat_Dist (Feet, Face), Face.Z - Feet.Z)
        and then Frame_Clear (H, Feet, Q);
   end Pressable;

   function Feet_On_Deck (M : Member; Tick : Natural) return Vec3 is
     (Scaffold_Top (M.Stage) + Scaffold_Across (M.Stage) * Side_M (M, Float (Tick)));

   function Reachable_At (M : Member; Tick : Natural) return Natural is
      Hs : House_Rec renames Houses (M.Site);
      Feet : constant Vec3 := Feet_On_Deck (M, Tick);
      N : Natural := 0;
   begin
      for J in 1 .. Natural'Min (Hs.Infill, Hs.Lying (Straw)) loop
         exit when not Pressable (M.Site, J, M.Stage, Feet);
         N := J;
      end loop;
      return N;
   end Reachable_At;

   function Reachable (M : Member) return Natural is
     (Reachable_At (M, M.Side_Tick));

   --  A diagonal can put a post just across a voxel edge from the
   --  walking samples. Test the six real bearings when opening and
   --  again while at work in case of grading alongside the house.
   function Trestles_Hold (S : Scaffold; Side : Scaffold_Side) return Boolean is
      Axis : constant Vec3 := Scaffold_Across (S) * Float (Side);
      Floor : constant Integer := B (S.Base.Z + 0.01);
      function Pair (Distance : Float) return Boolean is
         function Bearing (Y : Float) return Boolean is
            P : constant Vec3 := S.Base + Axis * Distance + S.Forward * Y;
         begin
            return Class_Of (Mat (B (P.X), B (P.Y), Floor - 1)) = Solid
              and then Class_Of (Mat (B (P.X), B (P.Y), Floor)) not in Solid | Liquid;
         end Bearing;
      begin
         return Bearing (Scaffold_Post_M) and then Bearing (Scaffold_Inner_M);
      end Pair;
   begin
      return Pair (Scaffold_Span_M * 0.5) and then Pair (Scaffold_Span_M)
        and then Pair (Scaffold_Span_M + Scaffold_Rail_M);
   end Trestles_Hold;

   --  Two sliding planks can reach six quarter-metre stations on
   --  either side. Open them only if there is work beyond the first
   --  stance. Check the full length, including posts at the far end.
   function Extension (I, H : Positive; S : Scaffold) return Scaffold_Side is
      Hs : House_Rec renames Houses (H);
      Top : constant Vec3 := Scaffold_Top (S);
      Across : constant Vec3 := Scaffold_Across (S);
      Stacks : constant Site_Areas := Stacks_Of (H, Expected => True);
      T : Scaffold := S;
      Side : Scaffold_Side := 0;
   begin
      for J in 2 .. Natural'Min (Hs.Infill, Hs.Lying (Straw)) loop
         if not Pressable (H, J, S, Top) then
            declare
               Q : constant Vec3 := Frame_Point (Hs.F, Hs.Course (J));
               Gap : constant Float := Dot (Q - Top, Across);
               Slot : constant Integer := Integer (Gap / Scaffold_Step_M);
            begin
               if abs Slot not in 1 .. Scaffold_Steps
                 or else not Pressable (H, J, S, Top + Across * (Float (Slot) * Scaffold_Step_M))
               then
                  return 0;
               end if;
               Side := (if Slot < 0 then -1 else 1);
               exit;
            end;
         end if;
      end loop;
      if Side = 0 or else not Trestles_Hold (S, Side) then
         return 0;
      end if;
      for K in 1 .. Scaffold_Steps loop
         T.Base := S.Base + Across * (Float (Side * K) * Scaffold_Step_M);
         if not Supported (I, H, T, Stacks) or else not Panel_Stand_Clear (I, T.Base) then
            return 0;
         end if;
      end loop;
      if (for some K in 1 .. N_Members => K /= I and then not Band (K).Is_Dead
          and then Scaffold_Distance (S, Side, Band (K).Pos) < 0.70)
      then
         return 0;
      end if;
      return Side;
   end Extension;

   --  Next_Piece has refreshed the course. Keep both the kit and
   --  the claim while the same person crosses to the next panel.
   function Continue_On_Deck (I : Positive) return Boolean is
      M : Member renames Band (I);
      H : constant Natural := M.Site;
   begin
      if not Deck_Work (M) or else not Upper (H)
        or else (Needs_On and then (Bedtime (M) or else M.Fed < Very_Hungry))
      then
         return False;
      end if;
      declare
         Hs : House_Rec renames Houses (H);
         Goal, Best : Natural := 0;
      begin
         --  A short step past the first mark can put three blocks
         --  within reach. On a tie take the shorter walk.
         for K in 0 .. abs M.Wing * Scaffold_Steps loop
            declare
               Tick : constant Natural := K * Scaffold_Step_Ticks;
               N : constant Natural := Reachable_At (M, Tick);
            begin
               if N > Best or else (N = Best and then abs (Tick - M.Side_Tick) < abs (Goal - M.Side_Tick)) then
                  Best := N;
                  Goal := Tick;
               end if;
            end;
         end loop;
         if Best = 0 then
            return False;
         end if;
         M.Side_Goal := Goal;
         M.Spot := Frame_Point (Hs.F, Hs.Course (1));
         M.Work := 0.0;
         return True;
      end;
   end Continue_On_Deck;

   function Find (I, H : Positive; Target : out Scaffold) return Boolean is
      M : Member renames Band (I);
      Hs : House_Rec renames Houses (H);
   begin
      Target := No_Scaffold;
      if not Upper (H) or else M.Carried > 0 or else not M.Gear (EQ.Builders_Roll)
        or else Occupied (H, I)
      then
         return False;
      end if;
      declare
         Stacks : constant Site_Areas := Stacks_Of (H, Expected => True);
         First : constant Vec3 := Frame_Point (Hs.F, Hs.Course (1));
         Last : constant Natural := Natural'Min (5, Natural'Min (Hs.Infill, Hs.Lying (Straw)));
         Survey : constant Boolean := Trips_On and then Decks_On;
         --  Rank both faces before committing to the route. Stand
         --  opposite the second block when it brings the first three
         --  within reach and prefer a clear span to repeated packing.
         type Candidate is record
            Bay : Scaffold;
            Count : Natural;
         end record;
         Choices : array (1 .. 2 * Last) of Candidate;
         N : Natural := 0;

         procedure Consider (S : Scaffold) is
            Count : Natural := 0;
            J : Positive := N + 1;
            Side : Scaffold_Side := 0;
         begin
            if S.Rungs = 0 then
               return;
            end if;
            if Survey then
               if not Pressable (H, 1, S, Scaffold_Top (S)) then
                  return;
               end if;
               Side := Extension (I, H, S);
               for K in 1 .. Natural'Min (Hs.Infill, Hs.Lying (Straw)) loop
                  exit when not (for some L in 0 .. abs Side * Scaffold_Steps =>
                    Pressable (H, K, S, Scaffold_Top (S) + Scaffold_Across (S) * (Float (L * Side) * Scaffold_Step_M)));
                  Count := K;
               end loop;
            end if;
            while J > 1 and then Choices (J - 1).Count < Count loop
               Choices (J) := Choices (J - 1);
               J := J - 1;
            end loop;
            Choices (J) := (S, Count);
            N := N + 1;
         end Consider;
      begin
         for J in 1 .. Last loop
            declare
               Raw : Vec3 renames Hs.Course (J);
               Q : constant Vec3 := Frame_Point (Hs.F, Raw);
               Normal : constant Vec3 := Panel_Normal (Hs.F, Raw);
               Near : constant Float := (if Dot (M.Pos - Q, Normal) < 0.0 then -1.02 else 1.02);
            begin
               exit when Flat_Dist (First, Q) > 1.05 or else abs (First.Z - Q.Z) > 0.25;
               for Side in 1 .. 2 loop
                  declare
                     P : Vec3 := Q + Normal * (if Side = 1 then Near else -Near);
                  begin
                     P.Z := Castle.Nav.Surface_Z (P.X, P.Y);
                     if P.Z >= 0.0 and then Panel_Stand_Clear (I, P) then
                        Consider (Stand (I, H, J, P, Stacks));
                     end if;
                  end;
               end loop;
            end;
         end loop;
         for K in 1 .. N loop
            declare
               P : Vec3 renames Choices (K).Bay.Base;
            begin
               if Route_To (M, P, Refuse => True, Budget => 20_000,
                            Avoid => Stacks (1), Also_Avoid => Stacks (2), Third_Avoid => Seating)
                 and then Route_Feet (M) = P
                 and then (not Stake_Set or else Castle.Nav.Plan
                             (P, Stake_At, Budget => 20_000, Refuse => True).Result = Castle.Nav.Found)
               then
                  Target := Choices (K).Bay;
                  return True;
               end if;
            end;
         end loop;
      end;
      return False;
   end Find;

   --  The same hand keeps the bay between neighbouring upper panels.
   --  Only the first course needs a trip out to collect it.
   function Dispatch (I, H : Positive; From_Wall : Boolean := False) return Boolean is
      M : Member renames Band (I);
      Target : Scaffold;
      Rack : constant Scaffold := (if Portable.Phase = Left_On_Ground then Resting else Park);
   begin
      if M.Grain > 0 or else M.Carried_Stew > 0 or else M.Parcel.In_Hand
        or else M.Ladder_Log > 0 or else M.Lift_Tick > 0 or else M.Rung_Site > 0
        or else Portable.Hand /= 0 or else In_Use or else not Find (I, H, Target)
      then
         return False;
      end if;
      if From_Wall then
         Portable := (Phase => Carrying_Bay, Hand => I, Rack => Rack, Wall => Target,
                      Heading => M.Stage.Forward, Lift => 0);
         M.Spot := Frame_Point (Houses (H).F, Houses (H).Course (1));
         M.State := To_Site;
         return True;
      end if;
      declare
         A : constant Site_Areas := Stacks_Of (H, Expected => True);
      begin
         if not Route_To (M, Rack.Base, Refuse => True, Budget => 20_000,
                          Avoid => A (1), Also_Avoid => A (2), Third_Avoid => Seating)
           or else Route_Feet (M) /= Rack.Base
           or else Castle.Nav.Plan (Rack.Base, Target.Base, Budget => 20_000, Refuse => True,
                                    Avoid => A (1), Also_Avoid => A (2), Third_Avoid => Seating).Result /= Castle.Nav.Found
         then
            return False;
         end if;
      end;
      Portable := (Phase => Seeking_Bay, Hand => I, Rack => Rack, Wall => Target, Heading => Rack.Forward, Lift => 0);
      return True;
   end Dispatch;

   function Plan (I, H : Positive) return Boolean is
      Target : Scaffold;
   begin
      return (if Trips_On then Upper (H) and then Dispatch (I, H) else Find (I, H, Target));
   end Plan;

   --  A helper can start mixing while a mate is still on the deck
   --  and finish after the mate has been called away. A loan in
   --  progress is not evidence that the wall has no usable footing.
   --  Survey again if the kit became free during this stroke.
   function Prepare_Only (H, I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      if Occupied (H, I) then
         return True;
      elsif not Trips_On or else M.Stage_Tick > 0 or else not Upper (H) then
         return False;
      elsif Portable.Hand /= 0 or else In_Use then
         return True;
      elsif Dispatch (I, H) then
         M.State := To_Site;
         M.Work := 0.0;
         M.Spot := Frame_Point (Houses (H).F, Houses (H).Course (1));
         return True;
      end if;
      return False;
   end Prepare_Only;

   procedure Finish_Trip (M : in out Member) is
   begin
      M.State := Idle;
      M.Wait := 0.1;
      M.Route.N := 0;
      M.Pace := 0.0;
      M.Work := 0.0;
   end Finish_Trip;

   --  This route belongs to the loan, even after an order clears
   --  the worker's site. A blocked return leaves a recoverable frame.
   procedure Go_Back (I : Positive; Forward : Vec3) is
      M : Member renames Band (I);
      Rack : constant Scaffold := Park;
      A : constant Site_Areas := Stacks_Of (M.Site);
   begin
      Finish_Trip (M);
      Portable := (Phase => Returning_Bay, Hand => I, Rack => Rack, Heading => Forward, others => <>);
      if not Route_To (M, Rack.Base, Refuse => True, Budget => 20_000,
                       Avoid => A (1), Also_Avoid => A (2), Third_Avoid => Seating)
        or else Route_Feet (M) /= Rack.Base
      then
         Drop (I);
         Finish_Trip (M);
      end if;
   end Go_Back;

   --  Turn an upright frame gradually, including the half turn at
   --  the wall. Complete the turn on the spot before lowering it.
   function Face (Wanted : Vec3) return Boolean is
      D : Vec3 renames Portable.Heading;
      Angle : constant Float := Arctan (Cross (D, Wanted).Z, Dot (D, Wanted));
      Turn : constant Float := Float'Max (-0.18, Float'Min (0.18, Angle));
   begin
      if abs Angle <= 0.18 then
         D := Wanted;
         return True;
      end if;
      D := Normalize ((D.X * Cos (Turn) - D.Y * Sin (Turn), D.X * Sin (Turn) + D.Y * Cos (Turn), 0.0));
      return False;
   end Face;

   --  The feet, not just the route's last walking cell, must reach
   --  the surveyed spot. Recheck the loaded approach after a repair.
   function Travel (I : Positive) return Boolean is
      M : Member renames Band (I);
      H : constant Natural := M.Site;
      Returning : constant Boolean := Portable.Phase in Returning_Bay | Lowering_Bay;
      Outbound : constant Boolean := Portable.Phase = Carrying_Bay;
      Goal : constant Scaffold := (if Outbound then Portable.Wall else Portable.Rack);
      A : Site_Areas;
      Ok : Boolean;
   begin
      if not Returning and then (M.State /= To_Site or else not Upper (H) or else not M.Gear (EQ.Builders_Roll)) then
         if Portable.Phase = Seeking_Bay then
            Drop (I);
            Finish_Trip (M);
         elsif Portable.Phase = Lifting_Bay then
            Finish_Trip (M);
            Portable.Phase := Lowering_Bay;
            Portable.Wall := No_Scaffold;
         else
            Go_Back (I, Portable.Heading);
         end if;
         return True;
      end if;
      case Portable.Phase is
         when Lifting_Bay =>
            if Portable.Lift < Bay_Lift_Ticks then
               Portable.Lift := Portable.Lift + 1;
               return True;
            end if;
            A := Stacks_Of (H, Expected => True);
            if Route_To (M, Portable.Wall.Base, Refuse => True, Budget => 20_000,
                         Avoid => A (1), Also_Avoid => A (2), Third_Avoid => Seating)
              and then Route_Feet (M) = Portable.Wall.Base
            then
               Portable.Phase := Carrying_Bay;
               Portable.Lift := 0;
            else
               Go_Back (I, Portable.Heading);
            end if;
         when Lowering_Bay =>
            if Portable.Lift > 0 then
               Portable.Lift := Portable.Lift - 1;
            else
               if Portable.Rack.Base = Park.Base then
                  Portable := (others => <>);
               else
                  Drop (I);
               end if;
               Finish_Trip (M);
            end if;
         when Seeking_Bay | Carrying_Bay | Returning_Bay =>
            if M.Replan or else Tick_N >= M.Check_Tick then
               A := Stacks_Of (H, Expected => True);
               Keep_Route_Good (M, Ok, A (1), A (2), Seating);
               if not Ok or else Route_Feet (M) /= Goal.Base then
                  if Outbound then
                     Go_Back (I, Portable.Heading);
                  else
                     Drop (I);
                     Finish_Trip (M);
                  end if;
                  return True;
               end if;
            end if;
            if Walk_On (M, 0.0, (if Portable.Phase = Seeking_Bay then 1.0 else 0.78)) then
               if M.Pos /= Goal.Base then
                  Drop (I);
                  Finish_Trip (M);
               elsif M.Pos /= M.Prev then
                  --  Finish the last walking step before the frame
                  --  changes hands or the feet become a fixed base.
                  return True;
               elsif Portable.Phase = Seeking_Bay then
                  Portable.Phase := Lifting_Bay;
               elsif Face (Goal.Forward) then
                  if Returning then
                     Portable.Phase := Lowering_Bay;
                     Portable.Lift := Bay_Lift_Ticks;
                  else
                     M.State := Raising;
                     M.Work := 0.0;
                     return False;  --  recheck the actual face in Step
                  end if;
               end if;
            elsif Portable.Phase /= Seeking_Bay then
               declare
                  D : Vec3 := M.Pos - M.Prev;
               begin
                  D.Z := 0.0;
                  if Flat_Dist (M.Pos, Goal.Base) < 0.60 then
                     Ok := Face (Goal.Forward);
                  elsif Dot (D, D) > 0.000001 then
                     Ok := Face (Normalize (D));
                  end if;
               end;
            end if;
         when others =>
            raise Program_Error;
      end case;
      return True;
   end Travel;

   function Step (I : Positive) return Boolean is
      M : Member renames Band (I);
      H : constant Natural := M.Site;

      --  Adjacent fill work must not move a worker halfway up a
      --  ladder. Reconcile the floor when the last boot comes down.
      function Moved_Floor return Boolean is
        (Class_Of (Mat (B (M.Pos.X), B (M.Pos.Y), B (M.Pos.Z) - 1)) /= Solid
         or else Class_Of (Mat (B (M.Pos.X), B (M.Pos.Y), B (M.Pos.Z))) = Solid);

      function Working return Boolean is
        (M.State = Raising and then M.Site_Patch = 0 and then M.Carried = 0 and then M.Gear (EQ.Builders_Roll)
         and then M.Rung_Site = 0 and then M.Lift_Tick = 0 and then Upper (H) and then not Occupied (H, I));
   begin
      if Portable.Hand = I and then Travel (I) then
         return True;
      end if;
      if M.Stage_Tick = 0 then
         if not Working then
            if Portable.Hand = I then
               Go_Back (I, Portable.Heading);
               return True;
            end if;
            return False;
         end if;
         --  Even a legacy replay can start from a deployed extension.
         --  Until it folds there can only be one frame in the save.
         if Portable.Hand /= I and then
           (Trips_On or else Portable.Phase /= At_Rack or else (for some J in 1 .. N_Members => Band (J).Wing /= 0))
         then
            --  A delivery may have brought a builder to this course
            --  without passing through the normal work survey.
            if Dispatch (I, H) then
               M.State := To_Site;
               return True;
            end if;
            return False;
         end if;
         --  A different worker may have completed the proposed panel
         --  before arrival. Check the new face and the actual floor.
         declare
            Hs : House_Rec renames Houses (H);
            Stacks : constant Site_Areas := Stacks_Of (H, Expected => True);
         begin
            for J in 1 .. Natural'Min (Hs.Infill, Hs.Lying (Straw)) loop
               exit when Flat_Dist (M.Pos, Frame_Point (Hs.F, Hs.Course (J))) > Wall_Bout_Reach;
               M.Stage := Stand (I, H, J, M.Pos, Stacks);
               exit when M.Stage.Rungs > 0 and then
                 (not Trips_On or else not Decks_On or else Pressable (H, 1, M.Stage, Scaffold_Top (M.Stage)));
               M.Stage := No_Scaffold;
            end loop;
         end;
         if M.Stage.Rungs = 0 then
            if Portable.Hand = I then
               Go_Back (I, Portable.Heading);
               return True;
            end if;
            return False;
         end if;
         if Decks_On and then Trips_On and then Portable.Hand = I then
            M.Wing := Extension (I, H, M.Stage);
         end if;
         Portable := (others => <>);
         Bay_In_Use := True;
      elsif not Working or else Moved_Floor
        or else (M.Wing /= 0 and then not Trestles_Hold (M.Stage, M.Wing))
      then
         if M.State = Raising then
            M.State := Idle;
            M.Wait := 0.1;
         end if;
         --  A change of job may clear the site immediately. Return
         --  on the existing planks before stepping onto any rung.
         M.Side_Goal := 0;
         if M.Side_Tick > 0 then
            M.Side_Tick := M.Side_Tick - 1;
            return True;
         end if;
         M.Stage_Tick := M.Stage_Tick - 1;
         if M.Stage_Tick = 0 then
            if Moved_Floor then
               declare
                  Ground : constant Integer := Ground_Row (B (M.Pos.X), B (M.Pos.Y), B (M.Pos.Z) - 1);
               begin
                  if Ground >= 0 then
                     M.Pos.Z := Float (Ground + 1) * 0.25;
                     M.Prev := M.Pos;
                  end if;
               end;
            end if;
            --  A legacy save can have two builders already aloft.
            --  Recover the shared kit when the last one comes down.
            if Trips_On and then not In_Use
              and then not (M.State = Idle and then M.Wait <= 0.15 and then Upper (H)
                            and then not (Needs_On and then (Bedtime (M) or else M.Fed < Very_Hungry))
                            and then Dispatch (I, H, From_Wall => True))
            then
               Go_Back (I, M.Stage.Forward);
            end if;
            M.Stage := No_Scaffold;
            M.Wing := 0;
         end if;
         return True;
      elsif M.Stage_Tick >= Stage_Length (M.Stage) then
         if M.Side_Tick = M.Side_Goal then
            return False;
         end if;
         M.Side_Tick := (if M.Side_Tick < M.Side_Goal then M.Side_Tick + 1 else M.Side_Tick - 1);
         return True;
      end if;
      M.Stage_Tick := M.Stage_Tick + 1;
      return True;
   end Step;
end Scaffolds;
