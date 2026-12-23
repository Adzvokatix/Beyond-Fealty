separate (Castle.Colony)
procedure Step_House (I : Positive) is
   M    : Member renames Band (I);
   H    : constant Natural := M.Site;
   Ok   : Boolean;
   Beside : Boolean := False;     --  it is going to the place chosen beside its work (Goes_Beside)
   --  the house it came for is still to be built
   Live : constant Boolean := H in 1 .. N_Houses and then not Houses (H).Built;

   At_Panel : constant Boolean := Live and then M.Site_Patch = 0 and then Shared_Infill (H);

   --  A bout: the next blocks of its blueprint laid from what lies there,
   --  Lay_Blocks at most, as far as they are within reach of where it
   --  stands (the first always is) and nobody stands where one goes.
   procedure Lay_Bout (Laid : out Natural) is
      Hs : House_Rec renames Houses (H);
      --  from its ladder every block of the slope it stands under is within reach
      On_It : constant Boolean := At_Ladder (I);
      Assemble : constant Boolean := On_Rests (Hs, M);
      Limit : constant Natural :=
        (if On_Boards (Hs) then Board_Laying.Count (H)
         elsif Assemble then Hs.End_Frame.Blocks
         elsif Scaffolds.Deck_Work (M) then Scaffolds.Reachable (M) else Lay_Blocks);
   begin
      Laid := 0;
      Bout_Blocked := False;
      Blueprint_Of (H);
      if Hs.Placed = 0 and then Is_Granary (Hs.F) then
         Granaries.Cut_Growth (H);
      end if;
      if Assemble then
         --  One lift, one payment. Check the whole run first so that
         --  an obstruction cannot leave half a gable in the air.
         for J in Hs.Placed + 1 .. Hs.Placed + Limit loop
            declare
               Bk : BP_Block renames BP (J);
               Q : constant Vec3 := Frame_Point
                 (Hs.F, ((Float (Bk.X) + 0.5) * 0.25, (Float (Bk.Y) + 0.5) * 0.25, (Float (Bk.Z) + 0.5) * 0.25));
            begin
               if Someone_At (B (Q.X), B (Q.Y), B (Q.Z), But => I) then
                  Bout_Blocked := True;
                  return;
               end if;
            end;
         end loop;
      end if;
      while Hs.Placed < BP_N and then Laid < Limit loop
         exit when Laid > 0 and then not Assemble and then Gable_Start (Hs.F, BP (Hs.Placed + 1));
         declare
            Bk : BP_Block renames BP (Hs.Placed + 1);
            K  : constant Item_Kind := Kind_Of (Bk);
            X  : constant Integer := Integer (Bk.X);
            Y  : constant Integer := Integer (Bk.Y);
            Yard : constant Boolean := Bk.S in CB.Beaten | CB.Fence | CB.Cover | CB.Smooth;
            --  a storehouse's yard is laid on the ground as it lies: its rows
            --  counted from the row over the ground's top (a covering's: the
            --  highest under it); nothing laid where something else stands
            Top : Integer := -1;
            Z  : Integer := Integer (Bk.Z);
            Skip : Boolean := False;
         begin
            if Yard then
               Yard_Row (Hs, Bk, Z, Top, Skip);
            end if;
            declare
               As_It : constant Vec3 :=
                 ((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25, Float (Z) * 0.25 + 0.125);
               --  (built where it is drawn, Set_Build_Drawn: a block of the building itself is within reach,
               --  and somebody stands in its way, by where it is seen; its floor and its yard lie where
               --  they are seen already)
               At_Block : constant Vec3 :=
                 (if Yard or else Bk.S = CB.Floor then As_It else Frame_Point (Hs.F, As_It));
               Xs : constant Integer := B (At_Block.X);
               Ys : constant Integer := B (At_Block.Y);
            begin
               exit when K /= Nothing and then Hs.Lying (K) = 0 and then not Skip;
               --  The crew may have reached the opposite wall during
               --  this walk. Retarget an obsolete stroke rather than
               --  placing even the first block across the building.
               exit when Laid = 0 and then Work_Crews and then not (On_It or Assemble)
                 and then Flat_Dist (M.Pos, At_Block) > Wall_Bout_Reach
                 and then Flat_Dist (M.Spot, At_Block) > Wall_Bout_Reach
                 and then Builders_At (H) > 1;
               exit when Laid > 0 and then not Assemble
                 and then (if On_It and then Hs.Placed < Hs.Dress_N and then Roof_Side (Hs.F, X, Y) = Hs.Ladder then False
                           else Flat_Dist (M.Pos, At_Block) > Build_Reach_M + Reach_Slack_M);
               if not Skip and then Someone_At (Xs, Ys, Z, But => I) then
                  if Way_On then
                     Make_Way (Xs, Ys, Z, But => I);    --  (one standing there steps aside; one walking is let pass)
                  end if;
                  if Someone_At (Xs, Ys, Z, But => I) then
                     Bout_Blocked := True;
                     exit;
                  end if;
               end if;
               if not Skip then
                  if Floor_Boards and then Bk.S = CB.Floor and then Bk.M = Plank then
                     Compact_Sill (Hs.F, Bk);
                     Cut_Plants (X, Y, Z);
                  elsif Bk.S = CB.Beaten then
                     Cut_Plants (X, Y, Z);       --  (what grows on it cut, the whole of it: John, 2026-11-17,
                  end if;                        --  "Grass in the air issue when compacting ground")
                  if Hs.F.Fitted and then Bk.S /= CB.Floor then
                     Write_Frame (Bk);
                  else
                     Write_Src (X, Y, Z, (Mat => Bk.M, State => Bk.St));
                  end if;
                  --  a covering's post stands on its own ground: down to it
                  if Bk.S = CB.Cover and then Bk.M = Log and then Integer (Bk.Z) = Hs.F.Pad then
                     for Zf in Top + 1 .. Z - 1 loop
                        if Mat (X, Y, Zf) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables then
                           Write_Src (X, Y, Zf, (Mat => Log, State => 0));
                        end if;
                     end loop;
                  end if;
                  if K /= Nothing then
                     Hs.Lying (K) := Hs.Lying (K) - 1;
                  end if;
               end if;
               Hs.Placed := Hs.Placed + 1;
               Laid := Laid + 1;
               M.Spot := At_Block;
            end;
         end;
      end loop;
      if Hs.Placed >= BP_N then
         Finish_House (H);
      else
         Next_Piece (Hs);
      end if;
   end Lay_Bout;

   --  A bout of taking down (a house marked for razing): its blueprint's
   --  last blocks laid come off, twice as many as a bout lays; what each
   --  took lies at the site again.  Its floor of beaten earth stays, as
   --  ground.  With none left the house is gone (Remove_House).
   procedure Raze_Bout is
      Hs : House_Rec renames Houses (H);

      --  Beaten earth and a road use the same material. Loosen just
      --  this hut's paid floor at the same grade as it comes up. A
      --  real path across other ground must still block a new order.
      procedure Lift_Floor (Bk : BP_Block) is
         X : constant Integer := Integer (Bk.X);
         Y : constant Integer := Integer (Bk.Y);
         Z : constant Integer := Integer (Bk.Z);
      begin
         if Hut_Zone (Hs.Zone) and then Bk.S = CB.Floor and then Bk.M = Footpath
           and then Mat (X, Y, Z) = Footpath
         then
            Write_Src (X, Y, Z, (Mat => Dirt, State => 0));
         end if;
      end Lift_Floor;
   begin
      Blueprint_Of (H);
      if Hs.Smoking_Rack then
         Strip_Smoking_Rack (H);
         return;
      end if;
      if On_Boards (Hs) and then Board_Laying.Strip_Fitting (H) then
         return;
      end if;
      Hs.Placed := Natural'Min (Hs.Placed, BP_N);
      for N in 1 .. (if On_Boards (Hs) then Board_Laying.Count (H) else 2 * Lay_Blocks) loop
         exit when Hs.Placed = 0;
         --  Finish a slope before shifting the ladder. Leave the next
         --  material to its own approach and pair of hands.
         exit when Work_Crews and then N > 1 and then
           (BP (Hs.Placed).S /= BP (Hs.Placed + 1).S
            or else (At_Ladder (I) and then
                       Roof_Side (Hs.F, Integer (BP (Hs.Placed).X), Integer (BP (Hs.Placed).Y)) /= Hs.Ladder));
         declare
            Bk : BP_Block renames BP (Hs.Placed);
            K  : constant Item_Kind := Kind_Of (Bk);
            X  : constant Integer := Integer (Bk.X);
            Y  : constant Integer := Integer (Bk.Y);
            Z  : constant Integer := Integer (Bk.Z);
         begin
            if Bk.S = CB.Floor and then Bk.M = Footpath then
               Lift_Floor (Bk);
            elsif Hs.F.Fitted and then Bk.S /= CB.Floor then
               Write_Frame (Bk, Undo => True);
            elsif Floor_Boards and then Bk.S = CB.Floor and then Bk.M = Plank then
               --  Only recover a board still in place. The compacted
               --  bed below it remains walkable at the same elevation.
               Compact_Sill (Hs.F, Bk);
               if Mat (X, Y, Z) = Plank then
                  Write_Src (X, Y, Z, (Mat => Footpath, State => 0));
                  Hs.Lying (Wood) := Hs.Lying (Wood) + 1;
               end if;
            elsif Bk.S = CB.Smooth then
               --  (a covering's smoothing undone: its thatch as it was laid, stepped, until it comes off)
               declare
                  Zr, Top : Integer;
                  Skip    : Boolean;
               begin
                  Yard_Row (Hs, Bk, Zr, Top, Skip);
                  if not Skip and then Mat (X, Y, Zr) = Bk.M then
                     Write_Src (X, Y, Zr, (Mat => Bk.M, State => 0));
                  end if;
               end;
            elsif Bk.S in CB.Fence | CB.Cover and then Bk.M /= Air then
               --  (a storehouse's fence or covering: from the row it was laid at, counted from the ground
               --  as Lay_Bout counted it, and a covering's post down to its own ground)
               declare
                  Zr, Top : Integer;
                  Skip    : Boolean;
               begin
                  Yard_Row (Hs, Bk, Zr, Top, Skip);
                  if Zr > 0 and then Mat (X, Y, Zr) = Bk.M then
                     Write_Src (X, Y, Zr, Air_Block);
                     if Bk.S = CB.Cover and then Bk.M = Log and then Z = Hs.F.Pad and then Top >= 0 then
                        for Zf in Top + 1 .. Zr - 1 loop
                           if Mat (X, Y, Zf) = Log then
                              Write_Src (X, Y, Zf, Air_Block);
                           end if;
                        end loop;
                     end if;
                  end if;
               end;
            elsif Bk.S not in CB.Floor | CB.Dress | CB.Beaten and then Bk.M /= Air and then Mat (X, Y, Z) = Bk.M then
               --  (a storehouse's beaten yard stays, as a floor does: taken as a block it left the yard a
               --  row deep in air, 4,073 blocks of it)
               Write_Src (X, Y, Z, Air_Block);
            end if;
            if K /= Nothing and then Bk.S /= CB.Dress
              and then not (Floor_Boards and then Bk.S = CB.Floor and then Bk.M = Plank)
            then
               Hs.Lying (K) := Hs.Lying (K) + 1;
            end if;
            Hs.Placed := Hs.Placed - 1;
         end;
      end loop;
      --  The beaten yard and earthen floors remain in place. They
      --  cost no removal strokes and release no materials.
      while Work_Crews and then Hs.Placed > 0 and then BP (Hs.Placed).S in CB.Floor | CB.Beaten
        and then Kind_Of (BP (Hs.Placed)) = Nothing
      loop
         Lift_Floor (BP (Hs.Placed));
         Hs.Placed := Hs.Placed - 1;
      end loop;
      if Hs.Placed = 0 then
         if Is_Store (Hs.F) then
            --  (a measure: what of it still stands, read from the world)
            Store_Left_N := 0;
            Store_Over_N := 0;
            Store_Holes_N := 0;
            for K in 1 .. BP_N loop
               if Floor_Boards and then BP (K).S = CB.Floor and then BP (K).M = Plank then
                  case Mat (Integer (BP (K).X), Integer (BP (K).Y), Integer (BP (K).Z)) is
                     when Plank => Store_Left_N := Store_Left_N + 1;
                     when Air => Store_Holes_N := Store_Holes_N + 1;
                     when others => null;
                  end case;
               elsif BP (K).S = CB.Beaten and then Mat (Integer (BP (K).X), Integer (BP (K).Y), Integer (BP (K).Z)) = Air then
                  Store_Holes_N := Store_Holes_N + 1;
               end if;
               if BP (K).S not in CB.Floor | CB.Dress | CB.Smooth | CB.Beaten and then BP (K).M /= Air then
                  declare
                     Zr   : Integer := Integer (BP (K).Z);
                     Top  : Integer;
                     Skip : Boolean;
                  begin
                     if BP (K).S in CB.Fence | CB.Cover then
                        Yard_Row (Hs, BP (K), Zr, Top, Skip);
                     end if;
                     if Zr > 0 and then Mat (Integer (BP (K).X), Integer (BP (K).Y), Zr) = BP (K).M then
                        Store_Left_N := Store_Left_N + 1;
                     end if;
                  end;
               end if;
            end loop;
            for U in Site_U_Lo (Hs.F) .. Site_U_Hi (Hs.F) loop
               for V in Site_V_Lo (Hs.F) .. Site_V_Hi (Hs.F) loop
                  if In_Site (Hs.F, U, V) then
                     for Zr in Hs.F.Pad .. Hs.F.Pad + 47 loop
                        if Mat (H_X (Hs.F, U, V), H_Y (Hs.F, U, V), Zr) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
                          and then not Is_Ground (Mat (H_X (Hs.F, U, V), H_Y (Hs.F, U, V), Zr))
                        then
                           Store_Over_N := Store_Over_N + 1;
                        end if;
                     end loop;
                  end if;
               end loop;
            end loop;
         end if;
         Remove_House (H);
      else
         Next_Piece (Hs);
      end if;
   end Raze_Bout;

   procedure Take_Ladder is
   begin
      Houses (M.Ladder_Of).Ladder := 0;
      M.Carry := Ladder;
      M.Carried := 1;
      M.Use_For := (if Live and then Roof_Next (Houses (H)) and then Houses (H).Ladder = 0 then For_House else For_Store);
      M.Ladder_Of := 0;
      M.State := Idle;
      M.Wait := 0.3;
   end Take_Ladder;
begin
   --  The house owns the ladder throughout the lift. A fresh order
   --  cancels To_Ladder, so the builder eases it back onto the eave
   --  from the current angle before walking away.
   if M.Lift_Tick > 0 then
      if M.State = To_Ladder then
         M.Lift_Tick := M.Lift_Tick - 1;
         if M.Lift_Tick = 0 then
            Take_Ladder;
         end if;
      elsif M.Lift_Tick < Ladder_Lift_Ticks then
         M.Lift_Tick := M.Lift_Tick + 1;
      else
         M.Lift_Tick := 0;
         M.Ladder_Of := 0;
      end if;
      return;
   end if;
   case M.State is
      when To_Site =>
         Beside := Goes_Beside (M);
         if M.Replan or else Tick_N >= M.Check_Tick then
            declare
               A : constant Site_Areas := Stacks_Of (H);
            begin
               Keep_Route_Good (M, Ok, A (1), A (2));
            end;
         else
            Ok := True;
         end if;
         if not Ok or else not Live then
            --  (the place beside its work lost on the way: it chooses again at once, another place
            --  or the work itself; the house is not left alone for it)
            if Live and then M.Site_Patch = Spare_Stone_Patch and then Survey_Banks (H) then
               Defer_Tray (M, H);
            elsif not Ok and then H > 0 and then not Beside then
               Remember_Failure (M, Site_Fail + H, Seconds => 30);
            end if;
            M.Site_Patch := 0;
            M.State := Idle;
            M.Wait := 0.3;
         elsif Walk_On (M, (if Beside then 0.0 else 0.5)) then
            --  A repair can change the last floor after reserving it.
            --  Reconsider the approach before putting down a load.
            if M.Site_Patch > 0 and then Bank_Job (H, M.Site_Patch) and then not Bank_Reach (M.Pos, M.Spot) then
               if M.Site_Patch = Spare_Stone_Patch then
                  Defer_Tray (M, H);
               end if;
               M.Site_Patch := 0;
               M.State := Idle;
               M.Wait := 0.2;
               return;
            end if;
            if At_Panel and then not Panel_Stand_Clear (I, M.Pos, Arrived => True) then
               M.State := Idle;
               M.Wait := 0.3;
               return;
            end if;
            --  what it carried there is the site's now
            if M.Carried > 0 and then M.Use_For = For_House and then M.Carry = Ladder then
               --  the ladder stood under the eave of the slope that is next (of a roof none is next of: the front)
               Blueprint_Of (H);
               Houses (H).Ladder :=
                 (if Roof_Next (Houses (H)) and then Working_Index (Houses (H)) <= BP_N
                  then Roof_Side (Houses (H).F, Integer (BP (Working_Index (Houses (H))).X),
                                  Integer (BP (Working_Index (Houses (H))).Y))
                  else 1);
               --  (kept as the house stands: of one built where it is drawn, back through its turn)
               Houses (H).Ladder_P :=
                 (if Built_Drawn (Houses (H).F) then To_Frame (Houses (H).F, M.Pos) else M.Pos);
               Houses (H).Ladder_Fells := 0;
               if Ladder_Handling then
                  M.Ladder_Of := H;
                  M.Lift_Tick := 1;
               end if;
               M.Carry := Nothing;
               M.Carried := 0;
            elsif M.Carried > 0 and then M.Use_For = For_House and then M.Carry in Wood | Straw | Stone then
               --  An older save can still have an uncommitted load en
               --  route to a marked site. Return it intact to storage.
               if Houses (H).Raze or else (M.Carry = Stone and then Houses (H).Pad_Done and then Survey_Banks (H)) then
                  M.Use_For := For_Store;
                  M.Site_Patch := 0;
                  M.State := Idle;
                  M.Wait := 0.2;
                  return;
               end if;
               Bring_To_House (H, M.Carry, M.Carried);
               M.Carry := Nothing;
               M.Carried := 0;
            end if;
            M.Use_For := For_Store;
            --  A stone delivery can finish the pad while another builder
            --  is walking in. Replan before the first timber stroke.
            --  Another worker may have crossed the floor since the
            --  route was chosen. Reconsider the lift before setting out.
            M.State := (if (Task_Tools and then M.Site_Patch = 0 and then not M.Gear (EQ.Builders_Roll))
                          or else (On_Rests (Houses (H), M) and then not Room_For_Gable (H, I))
                        then Idle else Raising);
            M.Work := 0.0;
         end if;

      when Raising =>
         if not Live then
            M.Site_Patch := 0;
            M.State := Idle;
            M.Wait := 0.2;
         elsif At_Panel and then not Panel_Stand_Clear (I, M.Pos, Arrived => True) then
            --  A timber stroke can expose a panel between two workers
            --  already in place. Only one keeps a contested stance.
            M.State := Idle;
            M.Wait := 0.1;
         elsif Work_Crews and then M.Site_Patch = 0 and then Helping (I)
           and then not Shared_Stage (Houses (H))
         then
            --  A workmate finished the last wall while we were walking
            --  or swinging. Keep any delivery but leave the lift to one.
            M.State := Idle;
            M.Wait := 0.1;
         elsif M.Site_Patch = Spare_Stone_Patch and then Survey_Banks (H) then
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Take_S then
               M.Work := 0.0;
               M.Site_Patch := 0;
               --  A store may have filled since the worker set out.
               --  Debit only the load reserved at a reachable store.
               if Houses (H).Pad_Done and then not Houses (H).Raze and then Bank_Reach (M.Pos, M.Spot) then
                  for N in reverse 1 .. Natural'Min (Carry_Limit (Stone), Spare_Blocks (H) / Wall_Per_Stone) loop
                     M.Carry := Stone;
                     M.Carried := N;
                     M.Use_For := For_Store;
                     if Go_Store (I) then
                        Houses (H).Lying (Stone) := Houses (H).Lying (Stone) - N * Wall_Per_Stone;
                        return;
                     end if;
                     M.Carry := Nothing;
                     M.Carried := 0;
                  end loop;
               end if;
               --  A blocked store need not call the crew away from
               --  the frame again for half a game day.
               Defer_Tray (M, H, Seconds => 720);
               M.State := Idle;
               M.Wait := 0.2;
            end if;
         elsif M.Site_Patch > 0 and then Houses (H).Pad_Done and then Survey_Banks (H) then
            M.Site_Patch := 0;
            M.State := Idle;
            M.Wait := 0.2;
         elsif M.Site_Patch > 0 then
            M.Work := M.Work + Tick_S * Work_Rate (M, Site_Work);
            if M.Work >= Tamp_S then
               --  its earth moved; then, of the stone that lies there, a bout's worth laid
               if Site_Tools and then Shovelling (I) then
                  Used_Tool (M, EQ.Shovel);
               end if;
               --  Set out the landing as the crew breaks ground. Its
               --  recovered caps can pay for the rest of this site.
               if Survey_Banks (H) then
                  Level_Landing (H);
               end if;
               Level_Patch (H, M.Site_Patch);
               declare
                  Laid : Natural;
               begin
                  Wall_Patch (H, M.Site_Patch, Natural'Min (Lay_Blocks, Houses (H).Lying (Stone)), Laid);
                  Houses (H).Lying (Stone) := Houses (H).Lying (Stone) - Laid;
                  Note_Stone (H, (if Houses (H).Stone_Left > Laid then Houses (H).Stone_Left - Laid else 0));
               end;
               if Reach_On then
                  Stand_On_Fill (H);          --  (whoever the earth or the stone closed over stands on it)
               end if;
               M.Site_Patch := 0;
               M.State := Idle;
               M.Wait := 0.2;
            end if;
         else
            if (if On_Boards (Houses (H)) then not Board_Laying.Current (I)
                else Floor_Boards and then Houses (H).F.Floor = Plank and then M.Spot.Z = Pad_Z (Houses (H).F))
            then
               --  A partner finished this strip or the approach moved.
               M.State := Idle;
               M.Wait := 0.1;
               return;
            end if;
            if Houses (H).Raze and then Work_Crews and then not Helping (I)
              and then M.Spot = Salvage.Station (H)
            then
               --  The lead left. Walk to the work before taking over.
               M.State := Idle;
               M.Wait := 0.1;
               M.Work := 0.0;
               return;
            end if;
            if Houses (H).Raze and then Work_Crews and then Helping (I) then
               --  The lead owns the cursor. Sorting helps as long as
               --  the receiver stays here, even across a save.
               if M.Spot /= Salvage.Station (H) or else not Panel_Stand_Clear (I, M.Pos, Arrived => True) then
                  M.State := Idle;
                  M.Wait := 0.5;
               end if;
               return;
            end if;
            M.Work := M.Work + Tick_S * (if Houses (H).Raze then Salvage.Work_Done (I) else Work_Rate (M, House_Raising));
            if Houses (H).Raze then
               if M.Work >= Lay_S then
                  if Work_Crews then
                     Used_Tool (M, EQ.Builders_Roll);
                  end if;
                  Raze_Bout;                      --  (the house may be gone after it: H is not used again)
                  M.State := Idle;
                  M.Wait := 0.1;
               end if;
            elsif (if On_Boards (Houses (H)) then Board_Laying.Shared_Work (I) else M.Work)
              >= Bout_Duration (Houses (H), M)
            then
               declare
                  Laid : Natural;
                  Blow : constant Worksite.Stroke := Building_Work (I);
               begin
                  if Houses (H).Infill > 0 and then Scaffolds.Prepare_Only (H, I) then
                     --  The hands on the ground prepared the next pat.
                     --  The builder at the face places and pays for it.
                     if M.State = Raising then
                        M.State := Idle;
                        M.Wait := 0.5;
                     end if;
                     return;
                  end if;
                  Lay_Bout (Laid);
                  if Laid > 0 then
                     Used_Tool (M, EQ.Builders_Roll);
                  end if;
                  if Laid > 0 and then Blow.Kind /= Worksite.No_Work then
                     Last_Blow (I) := (Tick_N, Blow);
                  end if;
                  if Laid > 0 and then Scaffolds.Continue_On_Deck (I) then
                     Blocked_Run (I) := 0.0;
                     return;
                  end if;
                  M.State := Idle;
                  M.Wait := (if Laid = 0 then 2.0 else 0.1);
                  if Laid = 0 and then Bout_Blocked then          --  (a measure: someone stood in the way)
                     Blocked_Run (I) := Blocked_Run (I) + 2.0 + M.Work;
                     Blocked_Total := Blocked_Total + 2.0 + M.Work;
                     Blocked_Longest := Float'Max (Blocked_Longest, Blocked_Run (I));
                  else
                     Blocked_Run (I) := 0.0;
                  end if;
               end;
            end if;
         end if;

      when Making =>
         --  a ladder, of the log in its arms, where it stands
         M.Work := M.Work + Tick_S * Work_Rate (M, House_Raising);
         if M.Carry /= Wood or else M.Carried < Ladder_Wood then
            M.Use_For := For_Store;
            M.State := Idle;
            M.Wait := 0.2;
         elsif M.Work >= Ladder_S then
            M.Carry := Ladder;
            M.Carried := 1;
            M.Use_For := For_House;
            N_Ladders := N_Ladders + 1;
            Used_Tool (M, EQ.Builders_Roll);
            M.State := Idle;
            M.Wait := 0.2;
         end if;

      when To_Ladder =>
         --  to where a ladder stands, to take it away: for its own roof if that wants one, else to a stockpile
         Keep_Route_Good (M, Ok);
         if not Ok or else M.Ladder_Of not in 1 .. N_Houses or else Houses (M.Ladder_Of).Ladder = 0
           or else (Climbing and then Ladder_Busy (M.Ladder_Of))
         then
            if not Ok and then M.Ladder_Of in 1 .. N_Houses then
               Remember_Failure (M, Ladder_Fail + M.Ladder_Of, Seconds => 120);
            end if;
            M.Ladder_Of := 0;
            M.State := Idle;
            M.Wait := 0.5;
         elsif Walk_On (M, 0.6) then
            if Ladder_Handling then
               M.Lift_Tick := Ladder_Lift_Ticks;
            else
               Take_Ladder;
            end if;
         end if;

      when others =>
         null;
   end case;
end Step_House;
