separate (Castle.Colony)
function Think_House (I : Positive; Offer : Natural := 0) return Boolean is
   M : Member renames Band (I);
   H : Natural := M.Site;

   --  House_Short already discounts carts. A second worker must also
   --  leave the last log to the one who has reserved or collected it.
   function To_Fetch (K : Item_Kind) return Natural is
      Need : constant Natural := House_Short (H, K);
   begin
      return (if Work_Crews and then Need > 0
              then Integer'Max (0, Need - Coming_On_Foot (H, K)) else Need);
   end To_Fetch;

   --  Keep any load in hand when accepting the route to the work.
   procedure Set_Out (Hands : Vec3; Patch : Natural) is
      Load   : constant Item_Kind := M.Carry;
      Loaded : constant Natural := M.Carried;
      Use_Of : constant Camp_Use := M.Use_For;
   begin
      Release (M, I);
      M.Carry := Load;
      M.Carried := Loaded;
      M.Use_For := Use_Of;
      M.Site_Patch := Patch;
      M.Spot := Hands;
      M.State := To_Site;
   end Set_Out;

   function Go_To (Spot, Other : Vec3; Hands : Vec3; Patch : Natural) return Boolean is
      A : constant Site_Areas := Stacks_Of (H);

      function Around return Boolean is
      begin
         if A (1).Half_Width = 0.0 or else not Off_Stacks (M.Pos, A) then
            return False;
         end if;
         if Off_Stacks (Spot, A) then
            return Route_To (M, Spot, Stand_Near_M, Avoid => A (1), Also_Avoid => A (2));
         end if;
         --  Work an obstructed patch of floor from across the stack.
         --  Stay within reach of the first block. Never move the ladder
         --  or substitute this for a stance beside an earthwork patch.
         if Patch = 0 and then M.Carry /= Ladder then
            for Area of A loop
               if not Castle.Nav.Clear_Of (Spot, Spot, Area) then
                  for Side in reverse -1 .. 1 loop
                     if Side /= 0 then
                        declare
                           Back : constant Float := Dot (Spot - Area.Middle, Area.Along);
                           P : constant Vec3 := Spot + Area.Along * (Float (Side) * (Area.Half_Length + 0.25) - Back);
                        begin
                           if Flat_Dist (P, Hands) <= Build_Reach_M
                             and then Route_To (M, P, 0.25, Avoid => A (1), Also_Avoid => A (2))
                           then
                              return True;
                           end if;
                        end;
                     end if;
                  end loop;
               end if;
            end loop;
         end if;
         return False;
      end Around;

      --  When the normal approach is taken, move along the wall
      --  before trying the other face. Keep stack detours intact.
      function Beside_Panel return Boolean is
         F : CB.House renames Houses (H).F;
         N : constant Vec3 := Panel_Normal (F, Houses (H).Course (1));
         Along : constant Vec3 := Cross ((0.0, 0.0, 1.0), N);
         Side : constant Float := (if Dot (Route_Feet (M) - Hands, N) < 0.0 then -0.85 else 0.85);
         Base : constant Vec3 := (Hands.X, Hands.Y, Spot.Z);
         type Offsets is array (Positive range <>) of Float;
         Steps : constant Offsets := (0.0, 1.0, -1.0, 2.0, -2.0);
      begin
         for Face in 1 .. 2 loop
            for Step of Steps loop
               declare
                  P : constant Vec3 := Base + N * (if Face = 1 then Side else -Side) + Along * Step;
               begin
                  if Panel_Stand_Clear (I, P) and then Off_Stacks (P, A) and then Frame_Clear (H, P, Hands)
                    and then Route_To (M, P, Beside_Near_M, Refuse => True, Budget => 20_000,
                                       Avoid => A (1), Also_Avoid => A (2))
                    and then Reaches_Wall (M, Hands) and then Off_Stacks (Route_Feet (M), A)
                    and then Frame_Clear (H, Route_Feet (M), Hands) and then Panel_Stand_Clear (I, Route_Feet (M))
                    and then (not Stake_Set or else Castle.Nav.Plan
                                (Route_Feet (M), Stake_At, Budget => 20_000, Refuse => True).Result = Castle.Nav.Found)
                  then
                     return True;
                  end if;
               end;
            end loop;
         end loop;
         return False;
      end Beside_Panel;
   begin
      --  Retain the established approach if a tight lot permits no detour.
      if (Around or else Route_To (M, Spot, Stand_Near_M) or else Route_To (M, Other, Build_Reach_M))
        and then (Patch = 0 or else Patch_Has_Exit (M))
      then
         if Patch = 0 and then Shared_Infill (H)
           and then not Panel_Stand_Clear (I, Route_Feet (M)) and then not Beside_Panel
         then
            --  The way is open but the crew occupies it. Keep the
            --  load in hand and retry without blacklisting the house.
            M.State := Idle;
            M.Wait := 0.5;
            return True;
         end if;
         Set_Out (Hands, Patch);
         return True;
      end if;
      return False;
   end Go_To;

   --  To beside patch P of its house's site, to work it from there (the
   --  spec, "A piece of a site's ground is worked from beside it"): a place
   --  of the walking map within Site_Reach_M of the middle of the work (C),
   --  none of whose four block columns is of that patch, with a floor within
   --  a figure's reach of the work's height; for choice one with no work
   --  left in any of its columns, and of those the nearest to where it
   --  stands.  The three best are tried, each only if there is a way from it
   --  back to the stake.  False: none it can get to and back from.
   function Go_Beside (P : Positive; C : Vec3) return Boolean is
      F : CB.House renames Houses (H).F;
      Across : constant Boolean := Bank_Job (H, P);

      --  Levelling a doorway can uncover a loaded bed in the middle
      --  of a stroke. Leave the future footprint clear before it appears,
      --  including a sheaf or stone another worker has already collected.
      Reserved : constant Site_Areas := Stacks_Of (H, Expected => Work_Crews);
      --  Let a worker already standing in the path of a delivery step out.
      A : constant Site_Areas := (if Work_Crews and then not Off_Stacks (M.Pos, Reserved)
                                 then Stacks_Of (H) else Reserved);
      type Place is record
         At_P : Vec3 := (0.0, 0.0, 0.0);
         Key  : Float := Float'Last;
      end record;
      Best : array (1 .. 3) of Place;
      Cx0 : constant Integer := Integer (Float'Floor ((C.X - Site_Reach_M) * 2.0));
      Cx1 : constant Integer := Integer (Float'Floor ((C.X + Site_Reach_M) * 2.0));
      Cy0 : constant Integer := Integer (Float'Floor ((C.Y - Site_Reach_M) * 2.0));
      Cy1 : constant Integer := Integer (Float'Floor ((C.Y + Site_Reach_M) * 2.0));
      --  a block column this bout writes: of the site and of patch P, or an earlier house's
      --  beside one that is (For_Site visits those with it)
      function Of_Patch (X, Y : Integer) return Boolean is
        (In_Site (F, H_U (F, X, Y), H_V (F, X, Y)) and then Patch_Of (F, H_U (F, X, Y), H_V (F, X, Y)) = P);
      --  (a storehouse's: a column of the strip its stockyard keeps, worked with patch P of its yard)
      function Strip_Of_Patch (X, Y : Integer) return Boolean is
         K : constant Natural := (if Is_Store (F) then Yard_Strip_Index (H, X, Y) else 0);
         Sx, Sy, Px, Py : Integer;
      begin
         if K = 0 then
            return False;
         end if;
         Yard_Strip_At (H, K, Sx, Sy, Px, Py);
         return Patch_Of (F, H_U (F, Px, Py), H_V (F, Px, Py)) = P;
      end Strip_Of_Patch;
      function Written (X, Y : Integer) return Boolean is
        ((Across and then H_V (F, X, Y) < -F.Door_Run
          and then Patch_Of (F, H_U (F, X, Y), Far_Bank_V) = P
          and then Site_Of_Block (X, Y, But => H) /= 0)
         or else Of_Patch (X, Y)
         or else (not In_Site (F, H_U (F, X, Y), H_V (F, X, Y))
                  and then (Of_Patch (X - 1, Y) or else Of_Patch (X + 1, Y) or else Of_Patch (X, Y - 1)
                            or else Of_Patch (X, Y + 1) or else Strip_Of_Patch (X, Y))));
      function Work_Left (X, Y : Integer) return Boolean is
         Work : Ground_Work;
         N    : Natural;
      begin
         --  (of its site, or the land's column beside its rim that its wall takes: Ring_Of)
         if not In_Site (F, H_U (F, X, Y), H_V (F, X, Y)) and then not Ring_Of (H, H_U (F, X, Y), H_V (F, X, Y)).Taken then
            return False;
         end if;
         Work_In (H, H_U (F, X, Y), H_V (F, X, Y), Work, N);
         return Work /= All_Done;
      end Work_Left;
   begin
      for Cx in Cx0 .. Cx1 loop
         for Cy in Cy0 .. Cy1 loop
            declare
               Mid : constant Vec3 := ((Float (Cx) + 0.5) * 0.5, (Float (Cy) + 0.5) * 0.5, C.Z);
               D   : constant Float := Flat_Dist (Mid, C);
               Fl  : Castle.Nav.Floor_List;
               Fn  : Natural;
               Zb  : Integer := Integer'First;
            begin
               if D <= Site_Reach_M and then Off_Stacks (Mid, Reserved)
                 and then not (for some Dx in 0 .. 1 => (for some Dy in 0 .. 1 => Written (2 * Cx + Dx, 2 * Cy + Dy)))
                 and then not (Help_On
                               and then (for some J in 1 .. N_Members =>
                                           J /= I and then not Band (J).Is_Dead and then Band (J).Site = H
                                           and then Flat_Dist (Band (J).Pos, Mid) < 0.45))
               then
                  Castle.Nav.Floors_At (Cx, Cy, Fn, Fl);
                  for K in 1 .. Fn loop
                     if Fl (K).Speed > 0.0 and then Fl (K).Head >= Castle.Nav.Head_B
                       and then abs (Float (Fl (K).Z) * 0.25 - C.Z) <= 1.5
                       and then (Zb = Integer'First
                                 or else abs (Float (Fl (K).Z) * 0.25 - C.Z) < abs (Float (Zb) * 0.25 - C.Z))
                     then
                        Zb := Fl (K).Z;
                     end if;
                  end loop;
                  if Zb /= Integer'First and then (not Across or else Bank_Reach ((Mid.X, Mid.Y, Float (Zb) * 0.25), C)) then
                     declare
                        Spot : constant Vec3 := (Mid.X, Mid.Y, Float (Zb) * 0.25);
                        --  (ground still to be worked counts as ten metres further off)
                        Key  : constant Float :=
                          (if Across then abs (D - 0.64) + abs (C.Z - Spot.Z) * 0.5
                           else Flat_Dist (Spot, M.Pos))
                          + (if (for some Dx in 0 .. 1 => (for some Dy in 0 .. 1 => Work_Left (2 * Cx + Dx, 2 * Cy + Dy)))
                             then 10.0 else 0.0);
                        New_P : Place := (Spot, Key);
                     begin
                        for K in Best'Range loop
                           if New_P.Key < Best (K).Key then
                              declare
                                 Was : constant Place := Best (K);
                              begin
                                 Best (K) := New_P;
                                 New_P := Was;
                              end;
                           end if;
                        end loop;
                     end;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      for K in Best'Range loop
         exit when Best (K).Key = Float'Last;
         --  (and never a place it could not walk out of: the walking map lets one drop a metre and
         --  climb half of one, so a square metre dug down beside higher ground can be got into and
         --  not out of; as Make_Way asks of where it puts someone)
         if (Dig_From_Door or else not Stake_Set
             or else Castle.Nav."=" (Castle.Nav.Plan (Best (K).At_P, Stake_At).Result, Castle.Nav.Found))
           and then Route_To (M, Best (K).At_P, Beside_Near_M, Avoid => A (1), Also_Avoid => A (2))
           and then (not Across or else Bank_Reach (Route_Feet (M), C))
           and then Patch_Has_Exit (M)
         then
            Set_Out (C, P);
            return True;
         end if;
      end loop;
      return False;
   end Go_Beside;

   --  To a patch of its house's site that still has work in it: earth to
   --  move, or stone to lay where some lies there.  The patches nearest its
   --  path first (its door's way among them: the ground is dug from the
   --  front back, so that whoever digs is never left in a pit), and of
   --  those the nearest to where it is.  With no work left the ground is
   --  ready.  No_Stone: stone is still to lay, and none lies there.
   function Go_Level (No_Stone_There : out Boolean) return Boolean is
      Dig, Wall : Site_Flags;
      Sum   : Site_Sums;
      Left  : Natural;
      Any   : Boolean := False;
   begin
      No_Stone_There := False;
      Site_Patches (H, Dig, Wall, Sum, Left);
      if Survey_Banks (H) and then (for all P in Dig'Range => not Dig (P) and then not Wall (P)) then
         --  Cut the path before releasing the crew. Re-read both
         --  banks if this lowered the path or an adjoining seam.
         declare
            Before : constant Natural := Landing_N;
         begin
            Level_Landing (H);
            if Before /= Landing_N then
               Site_Patches (H, Dig, Wall, Sum, Left);
            end if;
         end;
      end if;
      Note_Stone (H, Left);
      for Attempt in 1 .. 3 loop
         declare
            V : constant Ground_Offer := Ground_Target (I, H, Dig, Wall, Sum);
            Best : constant Natural := V.Patch;
            At_P : constant Vec3 := V.Centre;
         begin
            Any := V.Any;
            No_Stone_There := V.Needs_Stone;
            if Best = 0 then
               exit;
            end if;
            if ((Reach_On or else Far_Bank (H, Best)) and then Go_Beside (Best, At_P))
              or else (not Far_Bank (H, Best) and then Go_To (At_P, At_P, At_P, Best))
            then
               No_Stone_There := False;
               return True;
            end if;
            Remember_Failure (M, Site_Patch_Fail + Best);
         end;
      end loop;
      if not Any then
         Meet_Door (H, Beaten => False);       --  (its way's steps to its path as that lies now: the spec)
         Read_Zone_Ground (Houses (H).Zone);   --  (its ground as it is made ready, before anything stands on it)
         Houses (H).Pad_Done := True;
         Houses (H).Lying (Stone) := Spare_Blocks (H);    --  part of a tray is rubble
         Note_Stone (H, 0);
      end if;
      return False;
   end Go_Level;

   --  Find a floor from which the worker can actually brace a timber
   --  in this bout. Use the visible frame, including a turned bay.
   --  Try at most three routes before falling back to loose work.
   function Go_To_Frame (Mid : Vec3) return Boolean is
      Hs : House_Rec renames Houses (H);
      --  A clear place at the wall can still lead through a stack
      --  on the approach. Use the same footprints for both decisions.
      Beds : constant Site_Areas := Stacks_Of (H);
      Wood_Here : constant Natural := Hs.Lying (Wood)
        + (if M.Carry = Wood and then M.Use_For = For_House then M.Carried * Blocks_Per (Wood) else 0);
      G : Worksite.Gable renames Hs.End_Frame;
      Assemble : constant Boolean :=
        G.Blocks in 1 .. Wood_Here and then (Builders_At (H) = 1 or else (Work_Crews and then not Helping (I)))
        and then Room_For_Gable (H, I);
      Pieces : Frame_Points;
      type Place is record
         Feet, Hands : Vec3 := (0.0, 0.0, 0.0);
         Cost : Float := Float'Last;
      end record;
      Best : array (1 .. 3) of Place;

      procedure Consider (P, Q : Vec3; J : Positive) is
         --  Prefer to brace the end of a diagonal board against
         --  its post when it is within a metre of the best stance.
         End_Joint : constant Boolean := Bay_Section (Hs.F, Hs.Course (J)) in 1 | Bay_Steps;
         Choice : Place :=
           (P, Q, Flat_Dist (P, Mid) + 0.25 * Flat_Dist (M.Pos, P) + abs (P.Z + 0.875 - Q.Z)
              - (if End_Joint then 1.0 else 0.0));
      begin
         --  Never reach round the corner, through a wall or beyond
         --  a break in the placement order (see Lay_Bout).
         if Choice.Cost >= Best (Best'Last).Cost
           or else not Off_Stacks (P, Beds)
           or else (Assemble and then (Dot (P - Q, G.Inward) < 0.42 or else abs (P.Z - Pad_Z (Hs.F)) > 0.01))
           or else not Frame_Clear (H, P, Q)
           --  Another builder could still be approaching this work.
           --  Leave both their stance and the peg itself to them.
           or else (Work_Crews and then
                      (for some K in 1 .. N_Members =>
                         K /= I and then Band (K).Site = H and then not Band (K).Is_Dead
                         and then Band (K).State in To_Site | Raising
                         and then (Band (K).Spot = Q or else Flat_Dist (P, Band (K).Goal) < 0.55)))
           or else (for some K in 1 .. J - 1 => Flat_Dist (P, Pieces (K)) > Wall_Bout_Reach)
           or else (for some K in 1 .. N_Members =>
                      K /= I and then not Band (K).Is_Dead and then Flat_Dist (P, Band (K).Pos) < 0.45
                      and then abs (P.Z - Band (K).Pos.Z) < 1.5)
         then
            return;
         end if;
         --  Adjacent pegs often share the same floor. Keep it once.
         for K in Best'Range loop
            if P = Best (K).Feet then
               if Choice.Cost < Best (K).Cost then
                  Best (K) := Choice;
               end if;
               return;
            elsif Choice.Cost < Best (K).Cost then
               declare
                  Old : constant Place := Best (K);
               begin
                  Best (K) := Choice;
                  Choice := Old;
               end;
            end if;
         end loop;
      end Consider;
   begin
      for J in 1 .. (if Assemble then 1 else Natural'Min (Hs.In_Course, Wood_Here)) loop
         declare
            Q : constant Vec3 := (if Assemble then Worksite.Peg (G) else Frame_Point (Hs.F, Hs.Course (J)));
            Cx : constant Integer := Integer (Float'Floor (Q.X / Castle.Nav.Cell_M));
            Cy : constant Integer := Integer (Float'Floor (Q.Y / Castle.Nav.Cell_M));
         begin
            exit when Someone_At (B (Q.X), B (Q.Y), B (Q.Z), But => I);
            Pieces (J) := Q;
            for X in Cx - 2 .. Cx + 2 loop
               for Y in Cy - 2 .. Cy + 2 loop
                  declare
                     P : Vec3 := ((Float (X) + 0.5) * Castle.Nav.Cell_M, (Float (Y) + 0.5) * Castle.Nav.Cell_M, 0.0);
                     D : constant Float := Flat_Dist (P, Q);
                     Floors : Castle.Nav.Floor_List;
                     Count : Natural;
                  begin
                     if D in Bracing_Distance then
                        Castle.Nav.Floors_At (X, Y, Count, Floors);
                        for K in 1 .. Count loop
                           P.Z := Float (Floors (K).Z) * 0.25;
                           if Bracing_Reach (D, Q.Z - P.Z) and then Floors (K).Head >= Castle.Nav.Head_B
                             and then Floors (K).Speed > 2.0 * Castle.Nav.Wall_Speed
                           then
                              Consider (P, Q, J);
                           end if;
                        end loop;
                     end if;
                  end;
               end loop;
            end loop;
         end;
      end loop;
      for S of Best loop
         exit when S.Cost = Float'Last;
         if Route_To (M, S.Feet, Refuse => True, Budget => 20_000, Avoid => Beds (1), Also_Avoid => Beds (2))
           and then M.Goal = S.Feet
           and then (if M.Route.N < 2 then Bracing_Reach (Flat_Dist (M.Pos, S.Hands), S.Hands.Z - M.Pos.Z)
                       and then Frame_Clear (H, M.Pos, S.Hands)
                     else M.Route.Pts (M.Route.N).P = S.Feet)
           and then (not Stake_Set or else
                       Castle.Nav.Plan (S.Feet, Stake_At, Budget => 20_000, Refuse => True).Result = Castle.Nav.Found)
         then
            Set_Out (S.Hands, 0);
            return True;
         end if;
      end loop;
      return False;
   end Go_To_Frame;

   --  To where the next blocks of its house are laid from: beside the
   --  middle of them, outside the walls for what is at or near a wall,
   --  inside for the rest.
   function Go_Lay return Boolean is
      Hs  : House_Rec renames Houses (H);
      F   : CB.House renames Hs.F;
      Su, Sv : Float := 0.0;
      N   : Natural := 0;
      K0  : Item_Kind;
      Fw  : constant Float := Float (F.W);
      Fd  : constant Float := Float (F.D);
      --  (built where it is drawn, Set_Build_Drawn: a place of the house as it stands, where it is seen)
      Seen : constant Boolean := Built_Drawn (F);
      function Dr (P : Vec3) return Vec3 is (if Seen then To_Drawn (F, P) else P);
      --  (the way just found for it ends in no wall of the house as drawn, nor on the walking map's cells
      --  along one: a hovel's wall slows whoever is in a cell it touches, and behind a wall against a bank
      --  those are all the ground there is)
      function End_Clear return Boolean is
         E  : constant Vec3 := (if M.Route.N >= 2 then M.Route.Pts (M.Route.N).P else M.Pos);
         Fl : Castle.Nav.Floor_List;
         Fn : Natural;
      begin
         if House_Place (H, E.X, E.Y) = In_Its_Wall then
            return False;
         end if;
         Castle.Nav.Floors_At (Integer (Float'Floor (E.X / Castle.Nav.Cell_M)),
                               Integer (Float'Floor (E.Y / Castle.Nav.Cell_M)), Fn, Fl);
         return (for all K in 1 .. Fn =>
                   abs (Float (Fl (K).Z) * 0.25 - E.Z) > 0.5 or else Fl (K).Speed > 2.0 * Castle.Nav.Wall_Speed);
      end End_Clear;
   begin
      Blueprint_Of (H);
      if Working_Index (Hs) > BP_N or else (Hs.Raze and then not (Work_Crews and then Roof_Next (Hs))) then
         return False;
      end if;
      if On_Boards (Hs) and then (M.Carried = 0 or else M.Carry /= Ladder) then
         declare
            Hands : Vec3;
         begin
            if Board_Laying.Plan (I, H, Hands) then
               Set_Out (Hands, 0);
               return True;
            end if;
         end;
      end if;
      if not Hs.Raze and then Hs.Infill > 0 and then Scaffolds.Plan (I, H) then
         Set_Out (Frame_Point (F, Hs.Course (1)), 0);
         return True;
      end if;
      --  the roof, from a ladder: with one in its arms, to under the eave
      --  of the slope that is next, to stand it there; with one standing
      --  under that eave, to its foot
      if Ladders_On and then Roof_Next (Hs) then
         declare
            Bk   : BP_Block renames BP (Working_Index (Hs));
            Side : constant Positive := Roof_Side (F, Integer (Bk.X), Integer (Bk.Y));
            Hand : constant Vec3 :=
              ((Float (Bk.X) + 0.5) * 0.25, (Float (Bk.Y) + 0.5) * 0.25, Float (Bk.Z) * 0.25 + 0.125);
         begin
            if M.Carry = Ladder and then M.Carried > 0 then
               --  (built where it is drawn: its foot clear of the wall as drawn, for choice; further out
               --  where the ground by the wall is the wall's own, on the bank behind a house cut into a hill)
               if Seen then
                  for Try in 1 .. 3 loop
                     declare
                        P : constant Vec3 := Dr (Ladder_Place (F, Side, Stand_Off_B * Float (Try)));
                        --  (further out, on the ground as it lies there: the bank's top, not the pad's level under it)
                        G : constant Float := Castle.Nav.Surface_Z (P.X, P.Y);
                        C : constant Vec3 := (if Try > 1 and then G >= 0.0 then (P.X, P.Y, G) else P);
                     begin
                        if Route_To (M, C, Stand_Near_M) and then End_Clear then
                           return Go_To (C, C, Dr (Hand), 0);
                        end if;
                     end;
                  end loop;
               end if;
               if Go_To (Dr (Ladder_Place (F, Side, Stand_Off_B)), Dr (Ladder_Place (F, Side, 0.0)), Dr (Hand), 0) then
                  return True;
               end if;
               Remember_Failure (M, Ladder_Fail + H, Seconds => 600);   --  (nowhere to stand it: from the ground, then)
               return False;
            elsif Hs.Ladder = Side and then not Failed (M, Ladder_Fail + H) then
               if Route_To (M, Ladder_Foot (H), 0.5) then
                  Release (M, I);
                  M.Site_Patch := 0;
                  M.Spot := Dr (Hand);
                  M.State := To_Site;
                  return True;
               end if;
               Remember_Failure (M, Ladder_Fail + H, Seconds => 300);   --  (no way to it: from the ground)
            end if;
         end;
      elsif M.Carry = Ladder and then M.Carried > 0 then
         return False;                         --  (no roof to stand it at: to a stockpile with it)
      end if;
      if Hs.Raze then
         return False;
      end if;
      --  a storehouse's yard: beside the next blocks, on the side toward the
      --  yard's middle
      --  (and the floor of one drawn turned, which is laid where it is drawn: out over its yard)
      if BP (Hs.Placed + 1).S in CB.Beaten | CB.Fence | CB.Cover | CB.Smooth
        or else (Yard_Turned (F) and then BP (Hs.Placed + 1).S = CB.Floor)
      then
         declare
            K1 : constant Item_Kind := Kind_Of (BP (Hs.Placed + 1));
            Cu, Cv : Float;                     --  (the yard's middle, in its frame: where it is made)
         begin
            CB.Fore_Turn (F, Float (F.Yard_U0 + F.Yard_U1) / 2.0, Float (F.Yard_V0 + F.Yard_V1) / 2.0, Cu, Cv);
            if not Yard_Turned (F) then
               Cu := Float (F.Yard_U0 + F.Yard_U1) / 2.0;
               Cv := Float (F.Yard_V0 + F.Yard_V1) / 2.0;
            end if;
            for K in Hs.Placed + 1 .. Integer'Min (BP_N, Hs.Placed + Lay_Blocks) loop
               exit when Kind_Of (BP (K)) /= K1;
               Su := Su + Float (H_U (F, Integer (BP (K).X), Integer (BP (K).Y)));
               Sv := Sv + Float (H_V (F, Integer (BP (K).X), Integer (BP (K).Y)));
               N := N + 1;
            end loop;
            Su := Su / Float (N);
            Sv := Sv / Float (N);
            declare
               L  : constant Float := Float'Max (0.001, Sqrt ((Cu - Su) ** 2 + (Cv - Sv) ** 2));
               Tu : constant Float := Su + (Cu - Su) / L * Float'Min (L, Stand_Off_B);
               Tv : constant Float := Sv + (Cv - Sv) / L * Float'Min (L, Stand_Off_B);
               First : constant Vec3 :=
                 ((Float (BP (Hs.Placed + 1).X) + 0.5) * 0.25, (Float (BP (Hs.Placed + 1).Y) + 0.5) * 0.25,
                  Float (BP (Hs.Placed + 1).Z) * 0.25 + 0.125);
            begin
               return Go_To (H_Point (F, Tu, Tv), H_Point (F, Su, Sv), First, 0);
            end;
         end;
      end if;
      K0 := Kind_Of (BP (Hs.Placed + 1));
      for K in Hs.Placed + 1 .. Integer'Min (BP_N, Hs.Placed + Lay_Blocks) loop
         exit when Kind_Of (BP (K)) /= K0;
         Su := Su + Float (H_U (F, Integer (BP (K).X), Integer (BP (K).Y)));
         Sv := Sv + Float (H_V (F, Integer (BP (K).X), Integer (BP (K).Y)));
         N := N + 1;
      end loop;
      Su := Su / Float (N);
      Sv := Sv / Float (N);
      --  (its floor is laid where it is drawn, block by block of the ground there: the middle of this bout's
      --  as the house's design has it, to say inside or out by; the place itself is where it lies)
      if Seen and then BP (Hs.Placed + 1).S = CB.Floor then
         declare
            Qu, Qv : Float;
         begin
            CB.Back_Turn (F, Su, Sv, Qu, Qv);
            Su := Qu;
            Sv := Qv;
         end;
      end if;
      declare
         function Place (U, V : Float) return Vec3 is (if Seen then Drawn_Point (F, U, V) else H_Point (F, U, V));
         Mid   : constant Vec3 := Place (Su, Sv);
         As_It : constant Vec3 :=
           ((Float (BP (Hs.Placed + 1).X) + 0.5) * 0.25, (Float (BP (Hs.Placed + 1).Y) + 0.5) * 0.25,
            Float (BP (Hs.Placed + 1).Z) * 0.25 + 0.125);
         First : constant Vec3 :=
           (if BP (Hs.Placed + 1).S = CB.Floor then As_It else Frame_Point (F, As_It));
         Tu : Float := Su;
         Tv : Float := Sv;
      begin
         if Steps_To_Joint (F) and then Hs.In_Course > 0 and then Go_To_Frame (Mid) then
            return True;
         end if;
         --  (of a granary always from outside: nobody goes in under its floor or over it)
         if Is_Granary (F)
           or else not (Su in Stand_In_B .. Fw - 1.0 - Stand_In_B and then Sv in Stand_In_B .. Fd - 1.0 - Stand_In_B)
         then
            --  out through the nearest wall, Stand_Off_B clear of it
            declare
               D_Left  : constant Float := Su;
               D_Right : constant Float := Fw - 1.0 - Su;
               D_Front : constant Float := Sv;
               D_Back  : constant Float := Fd - 1.0 - Sv;
               Least   : constant Float := Float'Min (Float'Min (D_Left, D_Right), Float'Min (D_Front, D_Back));
            begin
               if Least = D_Front then
                  Tv := -Stand_Off_B;
               elsif Least = D_Back then
                  Tv := Fd - 1.0 + Stand_Off_B;
               elsif Least = D_Left then
                  Tu := -Stand_Off_B;
               else
                  Tu := Fw - 1.0 + Stand_Off_B;
               end if;
               Tu := Float'Max (-Stand_Off_B, Float'Min (Fw - 1.0 + Stand_Off_B, Tu));
               Tv := Float'Max (-Stand_Off_B, Float'Min (Fd - 1.0 + Stand_Off_B, Tv));
            end;
         end if;
         --  (built where it is drawn: for choice a place that is in no wall of it as drawn.  Out from the wall
         --  as chosen; else as far in from it; else further out.  Behind a wall against a bank the first is
         --  the narrow ground between the two, all of it the wall's own cells: its builder crept along the
         --  wall's line to it and was seen standing in the wall it raised.  With none of the three, as before.)
         if Seen and then (Tu /= Su or else Tv /= Sv) then
            for Try in 1 .. 3 loop
               declare
                  K : constant Float := (case Try is when 1 => 1.0, when 2 => -1.0, when others => 1.8);
                  C : constant Vec3 := Place (Su + (Tu - Su) * K, Sv + (Tv - Sv) * K);
               begin
                  if (Try /= 2 or else not Is_Granary (F)) and then Route_To (M, C, Stand_Near_M) and then End_Clear then
                     return Go_To (C, Mid, First, 0);
                  end if;
               end;
            end loop;
         end if;
         return Go_To (Place (Tu, Tv), Mid, First, 0);
      end;
   end Go_Lay;

   function Take_Down return Boolean is
      Hs : House_Rec renames Houses (H);
      F : CB.House renames Hs.F;
      Receiver : constant Boolean := Work_Crews and then Helping (I);
      Door : constant Vec3 := H_Point (F, Float (Mid_Lo (F) + Mid_Hi (F)) * 0.5, -2.5);
      Entry_Point : constant Vec3 := (if Built_Drawn (F) then To_Drawn (F, Door) else Door);
      Job : Vec3;
   begin
      if not Work_Crews then
         return Go_To (Entry_Point, Entry_Point, Entry_Point + (0.0, 0.0, 1.5), 0);
      end if;
      Blueprint_Of (H);
      --  Take the ladder off the eave while there is still a wall
      --  to lean on. Take_Ladder sends it to storage once the last
      --  slope is down. A blocked return must not strand the job.
      if not Receiver and then Hs.Ladder /= 0 and then not Roof_Next (Hs)
        and then Room_For (Ladder) and then Go_Ladder (I, H)
      then
         return True;
      end if;
      --  Reuse a ladder or make one from available stock. A tight
      --  site or a shortage need not prevent taking a roof down.
      if not Receiver and then Ladders_On and then Roof_Next (Hs)
        and then Hs.Placed in 1 .. BP_N and then not Failed (M, Ladder_Fail + H)
      then
         if Hs.Ladder = 0 then
            declare
               Spare : constant Natural := Spare_Ladder (I);
            begin
               if (Spare > 0 and then Go_Ladder (I, Spare))
                 or else (Free_Stock (Ladder) > 0 and then Go_Take (I, Ladder, 1, For_House))
                 or else (Free_For_Building (Wood) >= Ladder_Wood and then Go_Take (I, Wood, Ladder_Wood, For_Ladder))
               then
                  return True;
               elsif Give_Comes (I, For_Roofer) then
                  M.Why := Ladder_Coming;
                  return False;
               end if;
            end;
         elsif Hs.Ladder = Roof_Side (F, Integer (BP (Hs.Placed).X), Integer (BP (Hs.Placed).Y)) then
            if Go_Lay then
               return True;
            end if;
         elsif Go_Ladder (I, H) then
            return True;
         end if;
      end if;
      if not Receiver and then On_Boards (Hs) and then Board_Laying.Plan (I, H, Job) then
         Set_Out (Job, 0);
         return True;
      end if;
      Job := (if Receiver then Salvage.Station (H) else Salvage.Mark (H));
      if Receiver or else On_Boards (Hs) or else (Hs.Placed in Hs.Floor_N + 1 .. BP_N and then BP (Hs.Placed).S /= CB.Beaten) then
         --  Prefer the side already occupied, then either flank.
         --  Check the route's actual end, including a short last leg.
         declare
            Below : constant Boolean := Receiver and then Salvage.By_Ladder (H);
            Top : constant Vec3 := (if Below then Ladder_Top (Hs) else M.Pos);
            Face : constant Vec3 := (if Below and then Built_Drawn (F) then To_Drawn (F, Top) else Top);
            D : constant Vec3 := (Face.X - Job.X, Face.Y - Job.Y, 0.0);
            V : constant Vec3 := (if Dot (D, D) > 0.01 then Normalize (D) else (1.0, 0.0, 0.0));
            X : constant Vec3 := (V.Y, -V.X, 0.0);
            --  Leave the approach open to a climber. Try the two
            --  flanks, then back off from the wall on either diagonal.
            Offsets : constant array (1 .. 4) of Vec3 :=
              (if Below then [X, X * (-1.0), (X - V) * 0.707, (X + V) * (-0.707)]
               else [V, X, X * (-1.0), V * (-1.0)]);
         begin
            for Delta_P of Offsets loop
               declare
                  P : Vec3 := Job + Delta_P * (if Below then 1.12 else 0.76);
               begin
                  P.Z := (if Below then Ladder_Foot (H).Z else Pad_Z (F));
                  if Route_To (M, P, Refuse => True)
                    and then (if Below then Flat_Dist (Route_Feet (M), Job) in 0.90 .. 1.45
                              else Flat_Dist (Route_Feet (M), Job) in 0.53 .. 1.05)
                    and then abs (Route_Feet (M).Z - P.Z) <= (if Below then 0.50 else 0.80)
                    and then Panel_Stand_Clear (I, Route_Feet (M))
                  then
                     Set_Out (Job, 0);
                     return True;
                  end if;
               end;
            end loop;
         end;
      end if;
      if Receiver then
         --  On a pinched frontage the lead can still work alone.
         return False;
      end if;
      return Go_To (Entry_Point, Entry_Point, Job, 0);
   end Take_Down;

begin
   if not May_Hold (I, Builder) or else N_Houses = 0 then
      return False;
   end if;
   if H > 0 and then (H > N_Houses or else Houses (H).Built) then
      M.Site := 0;                             --  (it stands: its builder is free)
      H := 0;
   end if;
   --  a load for its house: there with it (with no way, or no house any
   --  more, to a stockpile)
   if M.Carried > 0 then
      if M.Use_For /= For_House then
         return False;
      end if;
      if H > 0 and then not Failed (M, Site_Fail + H)
        and then (not Houses (H).Raze or else M.Carry = Ladder)
        and then not (M.Carry = Stone and then Houses (H).Pad_Done and then Survey_Banks (H))
      then
         if Go_Lay then
            return True;
         end if;
         Remember_Failure (M, Site_Fail + H);
      end if;
      M.Use_For := For_Store;
      return False;
   end if;
   if M.Use_For = For_House then
      M.Use_For := For_Store;
   end if;
   --  a ladder left standing at a hovel that is built: back to a stockpile
   --  with it while there is room there (its own roof, if that wants one,
   --  has it instead: below)
   if Offer = 0 and then Ladders_On and then not (H > 0 and then Roof_Next (Houses (H)) and then Houses (H).Ladder = 0)
     and then Room_For (Ladder)
   then
      declare
         K : constant Natural := Spare_Ladder (I);
      begin
         if K > 0 and then Go_Ladder (I, K) then
            return True;
         end if;
      end;
   end if;
   H := (if Offer > 0 then Offer else House_Offer (I));
   if H /= M.Site then
      --  A helper can take a vacant site or leave a roof to one thatcher.
      --  Materials already delivered stay at the old site.
      M.Site := H;
      M.Site_Patch := 0;
   end if;
   if H = 0 then
      return False;
   end if;
   if Failed (M, Site_Fail + H) then
      return False;
   end if;
   if Houses (H).Raze then
      --  a granary's goods first: carried out by whoever is to take it down, and by whoever else empties a
      --  closed place.  While they wait for room, or are in others' hands, it is left as it stands.
      if Is_Granary (Houses (H).F) then
         declare
            Left : Boolean;
         begin
            if Go_Clear_Closed (I, Houses (H).Zone, Left, Granary => True) then
               return True;
            elsif Left then
               M.Site := 0;
               M.Site_Patch := 0;
               Remember_Failure (M, Site_Fail + H, Seconds => 60);
               M.Why := No_Room;
               return False;
            end if;
         end;
      end if;
      if Take_Down then
         return True;
      end if;
      if M.Why /= Ladder_Coming then
         Remember_Failure (M, Site_Fail + H);
      end if;
      return False;
   end if;
   --  a storehouse's: what lies on the places closed for it taken away first
   if not Houses (H).Pad_Done and then Houses (H).F.Kind = CB.Storehouse then
      declare
         Left : Boolean;
      begin
         if Go_Clear_Closed (I, Houses (H).Zone, Left) then
            return True;
         end if;
         if Left then
            M.Why := No_Room;                  --  (no room for it yet, or no way to it: it fells meanwhile)
            return False;
         end if;
      end;
   end if;
   --  a granary's: the places it is to stand on emptied, level and with nobody on them.  Nothing of its ground
   --  is moved.  One that has to wait gives its builder up to the other houses meanwhile.
   if not Houses (H).Pad_Done and then Is_Granary (Houses (H).F) then
      declare
         Left : Boolean;
      begin
         if Go_Clear_Closed (I, Houses (H).Zone, Left, Granary => True) then
            return True;
         end if;
         case Granaries.Ground (H) is
            when Granaries.Free =>
               Granaries.Mark_Out (H);
            when Granaries.Someone_There =>
               Granaries.Send_Off (H);         --  (itself too, if it is the one there)
               if M.State = Idle then
                  M.Wait := 1.0;
               end if;
               return True;
            when Granaries.Goods_Lie | Granaries.Not_Level =>
               M.Site := 0;
               M.Site_Patch := 0;
               Remember_Failure (M, Site_Fail + H, Seconds => 120);
               M.Why := (if Left then No_Room else No_Way);
               return False;
         end case;
      end;
   end if;
   --  a stockyard's trees felled before its ground is touched
   if not Houses (H).Pad_Done and then (Yard_Site (Houses (H).F) or else Houses (H).F.Lumber_Camp)
     and then Own_Logs (I) = 0
   then
      declare
         Standing : Boolean;
      begin
         if Go_Fell_Yard (I, H, Standing) then
            return True;
         end if;
         if Standing then
            --  A worker with a roll alone must leave the site free for
            --  someone who can fell the tree, even with a one-builder cap.
            if not M.Gear (EQ.Axe) then
               M.Site := 0;
               M.Site_Patch := 0;
            end if;
            M.Why := No_Way;                   --  (one stands there that it cannot get to, or another fells it)
            return False;
         end if;
      end;
   end if;
   --  its ground first: the earth, and the walls of stone that hold it
   if not Houses (H).Pad_Done then
      declare
         No_Stone_There : Boolean;
      begin
         if Go_Level (No_Stone_There) then
            return True;
         end if;
         if not Houses (H).Pad_Done and then No_Stone_There then
            declare
               Short : constant Natural := To_Fetch (Stone);
               Free  : constant Natural := Free_For_Building (Stone);
            begin
               if Short > 0 and then Free > 0
                 and then Go_Take (I, Stone, Positive'Min (Short, Positive'Min (Carry_Limit (Stone), Free)), For_House)
               then
                  return True;
               end if;
               --  (it goes on as the forester it is; or, the stockyard's being brought to it, it waits)
               M.Why := (if Door_Comes (H, Stone) then Stock_Coming else No_Stone);
               return False;
            end;
         elsif not Houses (H).Pad_Done then
            Remember_Failure (M, Site_Fail + H);  --  (work left in its ground, and no way to any of it)
            return False;
         end if;
      end;
   end if;
   --  Collect whole trays where they were set down. No room or no
   --  way there today need not hold up the raising of the frame.
   if Spare_Blocks (H) > 0 and then not Failed (M, Spare_Stone_Fail + H)
     and then not No_Way_Told (Spare_Stone_Fail + H)
     and then (for some K in 1 .. N_Cells => Takes (K, Stone, 1) and then not Failed (M, Cell_Base + K))
     and then not (for some J in 1 .. N_Members =>
                     J /= I and then not Band (J).Is_Dead and then Band (J).Site = H
                     and then Band (J).Site_Patch = Spare_Stone_Patch)
   then
      declare
         St : constant Site_Stack := Site_Stack_At (H, Castle.Piles.Stones);
      begin
         if St.Ready and then Go_Beside (Spare_Stone_Patch, St.Bed.Centre) then
            return True;
         end if;
         Defer_Tray (M, H);
      end;
   end if;
   Blueprint_Of (H);
   if Houses (H).Placed >= BP_N then
      Finish_House (H);
      return False;
   end if;
   declare
      Hs : House_Rec renames Houses (H);
      K  : constant Item_Kind := Kind_Of (BP (Hs.Placed + 1));
      Short : constant Natural := (if K = Nothing then 0 else To_Fetch (K));
      Free  : constant Natural := (if K = Nothing then 0 else Free_For_Building (K));
   begin
      --  its roof is thatched from a ladder: with none at the house, one
      --  left at a hovel that stands, or one from a stockpile, or one made
      --  there of a log that building may take; with one under the other
      --  eave, that one carried round.  With none to be had, from the
      --  ground as it was.
      if Ladders_On and then Roof_Next (Hs) and then not Failed (M, Ladder_Fail + H) then
         if Hs.Ladder = 0 then
            declare
               Spare : constant Natural := Spare_Ladder (I);
            begin
               if Spare > 0 and then Go_Ladder (I, Spare) then
                  return True;
               end if;
               if Free_Stock (Ladder) > 0 and then Go_Take (I, Ladder, 1, For_House) then
                  return True;
               end if;
               if Free_For_Building (Wood) >= Ladder_Wood and then Go_Take (I, Wood, Ladder_Wood, For_Ladder) then
                  return True;
               end if;
               --  the stockyard's ladder, or a log of its for one, is brought to it (Set_Rely_Ladder): it waits
               if Give_Comes (I, For_Roofer) then
                  M.Why := Ladder_Coming;
                  return False;
               end if;
               --  no log in the stores that building may take: it goes and fells for one, as the
               --  forester it is (the log is asked for with the house's timber), a tree or two at the most
               if Free_For_Building (Wood) < Ladder_Wood and then Hs.Ladder_Fells < Ladder_Fells_Most
                 and then (M.Gear (EQ.Axe) or else (Task_Tools and then Available (EQ.Axe)))
                 and then Own_Logs (I) = 0 and then Go_Fell (I)
               then
                  Hs.Ladder_Fells := Hs.Ladder_Fells + 1;
                  return True;
               end if;
            end;
         elsif Hs.Ladder /= Roof_Side (Hs.F, Integer (BP (Hs.Placed + 1).X), Integer (BP (Hs.Placed + 1).Y)) then
            if Go_Ladder (I, H) then
               return True;
            end if;
         end if;
      end if;
      --  While the lead works, bring the next load. When the stores
      --  run short a helper can still lay what already lies here.
      if Work_Crews and then Helping (I) and then Short > 0 and then Free > 0
        and then Hs.Lying (K) > 0
        and then Go_Take (I, K, Positive'Min (Short, Positive'Min (Carry_Limit (K), Free)), For_House)
      then
         return True;
      end if;
      --  Bring the next log before spreading a whole end frame on
      --  the floor. With a supply gap, continue piece by piece.
      if K = Wood and then Hs.Lying (Wood) in 1 .. Integer (Hs.End_Frame.Blocks) - 1
        and then Short > 0 and then Free > 0 and then Builders_At (H) = 1
        and then Go_Take (I, Wood, 1, For_House)
      then
         return True;
      end if;
      if K = Nothing or else Hs.Lying (K) > 0 then
         if Go_Lay then
            return True;
         end if;
         Remember_Failure (M, Site_Fail + H);
         return False;
      end if;
      if Short > 0 and then Free > 0
        and then Go_Take (I, K, Positive'Min (Short, Positive'Min (Carry_Limit (K), Free)), For_House)
      then
         return True;
      end if;
      --  nothing to build with: it goes on as the forester it is
      M.Why := (if K /= Nothing and then Door_Comes (H, K) then Stock_Coming elsif K = Straw then No_Thatch else No_Timber);
      return False;
   end;
end Think_House;
