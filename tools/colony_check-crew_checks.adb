with Castle.Construction;
separate (Colony_Check)
procedure Crew_Checks is
   Laid, Lots, Added : Natural;
   Joined, Inherited, Reloaded, Paired, Aloft_Once, Next_Site : Boolean := False;
   One_Climber, Counted : Boolean := True;
   Braced : Boolean := False;

   type Leg is (Seeking, Lifting, Outbound, Inbound, Lowering_Kit);
   type Leg_Flags is array (Leg) of Boolean;
   type Trip_Samples is record
      Rack : Castle.Construction.Scaffold := Castle.Construction.No_Scaffold;
      Hand : Natural := 0;
      At_Wall : Vec3 := (0.0, 0.0, 0.0);
      Out_M, Back_M : Float := 0.0;
      Replayed : Leg_Flags := [others => False];
      Unique, Valid : Boolean := True;
      Deployed, Returned, Invalid, Changed_Job, Interrupted : Boolean := False;
   end record;

   type Panel_Samples is record
      Trip : Trip_Samples;
      Pressed, Mixed, High : Natural := 0;
      On_Deck, Gable_Presses : Natural := 0;
      Steps, Side_Presses : Natural := 0;
      Footing : Boolean := True;
      Changed_Aside, Walk_Reload, Bad_Deck, Retraced : Boolean := False;
      Clear_Bay, Grounded : Boolean := True;
      Setting, Packing : Natural := 0;
      Setup_Reload, Pack_Reload, Rejected : Boolean := False;
      Deck_Reload, Gable_Reload : Boolean := False;
      Pairs : Natural := 0;
      Closest : Float := Float'Last;
      Paired_Reload : Boolean := False;
      Paid : Boolean := True;
      Saved, Restored : Boolean := False;
   end record;
   Panels : Panel_Samples;

   --  Filter the old columns into lifts. Every coordinate, material
   --  and rafter cut must appear exactly once in the same end.
   procedure Gable_Order (Along_U : Boolean) is
      package CB renames Castle.Buildings;
      F : CB.House := CB.Design (if Along_U then 5 else 0);
      type Piece is record
         X, Y, Z : Integer;
         M : Material;
         State : Natural;
      end record;
      type Ends is array (1 .. 2 * CB.Max_Width_B ** 2) of Piece;
      Columns, Courses : Ends;
      N, Seen : Natural := 0;
      Old : Natural;
      Same : Boolean := not F.Gable_Courses and then F.Ridge_Along_U = Along_U;
      procedure Note (X, Y, Z : Integer; M : Material; S : CB.Stage; State : Natural) is
      begin
         if S in CB.Gables then
            N := N + 1;
            Courses (N) := (X, Y, Z, M, State);
         end if;
      end Note;
      procedure Draw is new CB.Blueprint (Note);
   begin
      --  Design chooses dimensions. Placement supplies orthogonal axes.
      F.Ux := 1;
      F.Uy := 0;
      F.Vx := 0;
      F.Vy := 1;
      F.Pad := 17;
      F.Truss := True;
      F.Full := True;
      Draw (F);
      Old := N;
      Columns (1 .. Old) := Courses (1 .. Old);
      F.Gable_Courses := True;
      N := 0;
      Draw (F);
      for Far in Boolean loop
         for Lift in 0 .. CB.Max_Width_B / 3 loop
            for P of Columns (1 .. Old) loop
               if ((if Along_U then P.X else P.Y) > 0) = Far and then (P.Z - F.Pad - F.Wall_H) / 3 = Lift then
                  Seen := Seen + 1;
                  Same := Same and then Seen <= N and then Courses (Seen) = P;
               end if;
            end loop;
         end loop;
      end loop;
      Check (Same and then Seen = N and then Old = N and then Columns (1 .. Old) /= Courses (1 .. N),
             "three-row lifts retain both ends and all cuts along " & (if Along_U then "U" else "V") & ", blocks" & N'Image);
   end Gable_Order;

   --  Compare the actual stroke, turned back into the frame, with
   --  an independent count of the next paid blocks. Skip openings.
   procedure Infill (Samples : in out Panel_Samples; I : Positive) is
      package C renames Castle.Construction;
      package CB renames Castle.Buildings;
      use type C.Operation, C.Stroke;
      W : constant C.Stroke := Building_Work (I);
      H : constant Natural := Site_Of (I);
   begin
      if H = 0 or else W.Kind not in C.Daub_Work or else W.Progress not in 0.01 .. 0.99 then
         return;
      end if;
      declare
         F : constant CB.House := House_Design (H);
         Site : constant Site_View := Site_Progress (H);
         End_At : constant Natural := Site.Placed + Natural'Min (Lay_Blocks, Site.Lying (Straw));
         X : constant Float := W.Target.X * 4.0 - Float (F.Fx) - 0.5;
         Y : constant Float := W.Target.Y * 4.0 - Float (F.Fy) - 0.5;
         U, V : Float;
         Count : Natural := 0;
         Found, Stopped, Paid_Gable : Boolean := False;
         procedure Note (Bx, By, Bz : Integer; M : Material; S : CB.Stage; State : Natural) is
            Du : constant Float := abs (U - Float ((Bx - F.Fx) * F.Ux + (By - F.Fy) * F.Uy));
            Dv : constant Float := abs (V - Float ((Bx - F.Fx) * F.Vx + (By - F.Fy) * F.Vy));
            Depth : constant Float :=
              (if W.Kind = C.Mix_Daub then 0.0 elsif State in Panel_X | Panel_Y then 0.25 else 0.5);
         begin
            if M = Air or else Found or else Stopped then
               return;
            end if;
            Count := Count + 1;
            Paid_Gable := Paid_Gable or else (S in CB.Gables and then Count <= Site.Placed);
            if Count > Site.Placed then
               Stopped := Count > End_At or else M /= Daub or else S not in CB.Walls | CB.Gables;
               Found := not Stopped and then B (W.Target.Z) = Bz
                 and then Float'Min (Du, Dv) < 0.001 and then abs (Float'Max (Du, Dv) - Depth) < 0.001
                 and then (Depth /= 0.25 or else
                             ((if Du > Dv then F.Ux else F.Vx) /= 0) = (State = Panel_X));
            end if;
         end Note;
         procedure Draw is new CB.Blueprint (Note);
      begin
         CB.Back_Turn (F, X * Float (F.Ux) + Y * Float (F.Uy), X * Float (F.Vx) + Y * Float (F.Vy), U, V);
         Draw (F);
         Samples.Paid := Samples.Paid and then Found and then Owned_Kit (I) (Castle.Equipment.Builders_Roll)
           and then Carried (I) = 0 and then not Aloft (I);
         --  Only a partially paid gable needs a saved order. Change
         --  the default on load to prove the site keeps its own.
         if Paid_Gable and then Found and then not Samples.Gable_Reload then
            declare
               Data : constant Bytes := Save;
               Ok : Boolean;
            begin
               Set_Scaffold_Decks (False);
               Load (Data, Ok);
               Set_Scaffold_Decks (True);
               Samples.Gable_Reload := Ok and then Save = Data and then F.Gable_Courses
                 and then House_Design (H).Gable_Courses and then Site_Progress (H).Placed = Site.Placed
                 and then Site_Progress (H).Lying (Straw) = Site.Lying (Straw) and then Building_Work (I) = W;
               Samples.Paid := Samples.Paid and then Samples.Gable_Reload;
            end;
         end if;
         if W.Kind = C.Press_Daub then
            Samples.Pressed := Samples.Pressed + 1;
            Samples.Paid := Samples.Paid and then C.Can_Press (Flat (Shown_At (I), W.Target), W.Target.Z - Shown_At (I).Z);
            if Scaffold_Of (I).Rungs > 0 then
               Samples.On_Deck := Samples.On_Deck + 1;
               if abs Scaffold_Offset (I) >= C.Scaffold_Step_M - 0.001 then
                  Samples.Side_Presses := Samples.Side_Presses + 1;
               end if;
               if B (W.Target.Z) >= F.Pad + F.Wall_H then
                  Samples.Gable_Presses := Samples.Gable_Presses + 1;
               end if;
               Samples.Paid := Samples.Paid and then Scaffold_Phase (I) = 1.0
                 and then Where (I) = Scaffold_Of (I).Base
                 and then abs (Dot (Scaffold_Of (I).Forward, Scaffold_Of (I).Forward) - 1.0) < 0.000001
                 and then not Scaffold_Walking (I)
                 and then Shown_At (I) = C.Scaffold_Top (Scaffold_Of (I))
                   + C.Scaffold_Across (Scaffold_Of (I)) * Scaffold_Offset (I)
                 and then W.Target.Z - Where (I).Z > 1.375;
               if Samples.On_Deck = 1 then
                  declare
                     Data : constant Bytes := Save;
                     Ok : Boolean;
                  begin
                     Load (Data, Ok);
                     Samples.Deck_Reload := Ok and then Save = Data and then Building_Work (I) = W;
                  end;
               end if;
            end if;
            if not Samples.Saved then
               Samples.Saved := True;
               declare
                  Data : constant Bytes := Save;
                  Ok : Boolean;
               begin
                  Load (Data, Ok);
                  Samples.Restored := Ok and then Save = Data and then Building_Work (I) = W;
               end;
            end if;
         else
            Samples.Mixed := Samples.Mixed + 1;
            if B (W.Target.Z) >= F.Pad + F.Wall_H then
               Samples.High := Samples.High + 1;
            end if;
         end if;
      end;
   end Infill;

   --  A pause with only the frame open must bring back the same
   --  hands, feet, direction of work and peg, before the first rung.
   procedure Observe_Bay (T : in out Panel_Samples; I : Positive) is
      package C renames Castle.Construction;
      use type C.Operation, C.Scaffold, Interfaces.Unsigned_8;
      S : constant C.Scaffold := Scaffold_Of (I);
      Wide : constant Boolean := Scaffold_Wing (I) /= 0;
      Open : constant Float := Scaffold_Opening (I);
      Setting : constant Boolean := Status (I) = "setting up the scaffold";
      Packing : constant Boolean := Status (I) = "packing the scaffold";
   begin
      if not (Setting or Packing) then
         T.Grounded := T.Grounded and then Open = 1.0;
         return;
      end if;
      T.Grounded := T.Grounded and then Scaffold_Phase (I) = 0.0 and then Shown_At (I) = S.Base
        and then Building_Work (I).Kind = C.No_Work and then Carried (I) = 0;
      T.Setting := T.Setting + Boolean'Pos (Setting);
      T.Packing := T.Packing + Boolean'Pos (Packing);
      if Open in 0.20 .. 0.80 and then (if Setting then T.Setting <= 3 else T.Packing <= 3) then
         declare
            Data : constant Bytes := Save;
            Ok, Same : Boolean;
         begin
            if not T.Rejected and then (for all K in 1 .. Members => K = I or else Scaffold_Of (K).Rungs = 0) then
               declare
                  Bad : Bytes := Data;
               begin
                  --  Narrow frames use the shorter clock when climbing.
                  --  A wing cannot be in use during setup or packing.
                  if Wide then
                     Bad (Bad'Last) := 10;
                  else
                     Bad (Bad'Last - 8) := Scaffold_Setup_Ticks + 1;
                  end if;
                  Load (Bad, Ok);
                  T.Rejected := not Ok;
                  Bad := Data;
                  Bad (Bad'Last - (if Wide then 12 else 8)) := 255;
                  Load (Bad, Ok);
                  T.Rejected := T.Rejected and then not Ok;
               end;
            end if;
            Load (Data, Ok);
            Same := Ok and then Data (Data'First) = (if Wide then 141 else 139)
              and then Save = Data and then Scaffold_Of (I) = S
              and then abs (Scaffold_Opening (I) - Open) <= 1.01 / Float (Scaffold_Setup_Ticks)
              and then Scaffold_Phase (I) = 0.0 and then Building_Work (I).Kind = C.No_Work
              and then Status (I) = (if Setting then "setting up the scaffold" else "packing the scaffold");
            T.Grounded := T.Grounded and then Same;
            if Setting then
               T.Setup_Reload := Same;
            else
               T.Pack_Reload := Same;
            end if;
         end;
      end if;
   end Observe_Bay;

   --  Reject a broken v140 outward loan. Its 64-byte trailer contains
   --  the phase, rack, hand, lift, heading, previous step and target.
   function Bad_Loans_Refused (Data : Bytes) return Boolean is
      Start : constant Natural := Data'Last - 63;
      Bad : Bytes (Data'Range);
      Ok : Boolean;
   begin
      for Fault in 1 .. 6 loop
         Bad := Data;
         case Fault is
            when 1 => Bad (Start) := 7;
            when 2 => Bad (Start + 21) := 0;   --  no bearer
            when 3 => Bad (Start + 22) := 1;   --  still lifting while walking
            when 4 => Bad (Start + 23 .. Start + 30) := [others => 0];
            when 5 => Bad (Start + 43) := 1;   --  no one-rung bay
            when 6 => Bad (Start + 44 .. Start + 47) := [0, 0, 128, 127];   --  infinite X
         end case;
         Load (Bad, Ok);
         if Ok then
            return False;
         end if;
      end loop;
      return True;
   end Bad_Loans_Refused;

   --  Turn an outward loan into the 21-byte dropped-frame record.
   --  Raise its walking cell by one block, then follow the next hand
   --  all the way to the new pickup height before restoring the run.
   procedure Recover_On_Fill (Data : Bytes; I : Positive; Rack : Castle.Construction.Scaffold) is
      use type Castle.Construction.Scaffold;
      Ground : Snapshot;
      Before : constant Long_Float := Hours;
      Left : Bytes := Data (Data'First .. Data'Last - 43);
      New_Base : constant Vec3 := Rack.Base + (0.0, 0.0, 0.25);
      X : constant Integer := B (Rack.Base.X) / 2 * 2;
      Y : constant Integer := B (Rack.Base.Y) / 2 * 2;
      Ok, Found : Boolean := False;
   begin
      Take (Ground);
      Left (Left'Last - 20) := 1;
      Load (Left, Ok);
      if Ok and then Save = Left and then Stored_Scaffold = Rack then
         Set_Job (I, Unassigned);
         for U in X .. X + 1 loop
            for V in Y .. Y + 1 loop
               Set (U, V, B (Rack.Base.Z), Dirt);
            end loop;
         end loop;
         Changed_World;
         Index_All;
         if Stored_Scaffold.Base = New_Base then
            for K in 1 .. 180 * Tick_Hz loop
               Hours := Hours + Long_Float (Tick_S) / 60.0;
               Advance (Tick_S, Hours);
               Found := (for some J in 3 .. 4 => J /= I and then Carrying_Scaffold (J)
                         and then Status (J) = "lifting the scaffold" and then Where (J) = New_Base);
               exit when Found;
            end loop;
         end if;
      end if;
      Give_Back (Ground);
      Hours := Before;
      Load (Data, Ok);
      Check (Found and then Ok and then Save = Data, "a second hand lifts a dropped frame from the new path height");
   end Recover_On_Fill;

   --  Branch while actually walking. Even after a job change the
   --  borrower must take the folded frame back before going elsewhere.
   procedure Change_In_Transit (T : in out Trip_Samples; I : Positive) is
      use type Castle.Construction.Scaffold, Interfaces.Unsigned_8;
      Data : constant Bytes := Save;
      Before : constant Long_Float := Hours;
      Ground : Snapshot;
      Ok, Kept : Boolean;
      Turned : Boolean := False;
   begin
      T.Changed_Job := True;
      Recover_On_Fill (Data, I, T.Rack);
      Take (Ground);
      Set_Job (I, Unassigned);
      Kept := Carrying_Scaffold (I) and then Stored_Scaffold.Rungs = 0;
      for K in 1 .. 120 * Tick_Hz loop
         Hours := Hours + Long_Float (Tick_S) / 60.0;
         Advance (Tick_S, Hours);
         exit when not Carrying_Scaffold (I);
         Kept := Kept and then Stored_Scaffold.Rungs = 0 and then Carried (I) = 0
           and then (for all J in 1 .. Members =>
                       Scaffold_Of (J).Rungs = 0 and then (J = I or else not Carrying_Scaffold (J)));
         if not Turned and then Status (I) = "taking the scaffold back" then
            declare
               Back : constant Bytes := Save;
            begin
               Load (Back, Ok);
               Turned := True;
               Kept := Kept and then Ok and then Back (Back'First) = 140 and then Save = Back
                 and then Job_Of (I) = Unassigned and then Carrying_Scaffold (I);
            end;
         end if;
      end loop;
      T.Interrupted := Kept and then Turned and then Stored_Scaffold = T.Rack
        and then Flat (Where (I), T.Rack.Base) < 1.5 and then not Carrying_Scaffold (I);
      Give_Back (Ground);
      Hours := Before;
      Load (Data, Ok);
      T.Valid := T.Valid and then Ok and then Save = Data and then Carrying_Scaffold (I);
   end Change_In_Transit;

   procedure Observe_Trip (T : in out Trip_Samples) is
      package C renames Castle.Construction;
      use type C.Scaffold, C.Operation, Interfaces.Unsigned_8;
      Parked : constant C.Scaffold := Stored_Scaffold;
      Copies : Natural := Boolean'Pos (Parked.Rungs > 0);

      procedure Sample (I : Positive; Part : Leg) is
         P : constant Vec3 := Where (I);
         Held : constant Float := Scaffold_Held (I);
         Face : constant Vec3 := Scaffold_Bearing (I);
         Said : constant String := Status (I);
      begin
         if Part /= Seeking then
            T.Valid := T.Valid and then Carrying_Scaffold (I) and then Carried (I) = 0
              and then Building_Work (I).Kind = C.No_Work and then abs (Dot (Face, Face) - 1.0) < 0.001
              and then Face.Z = 0.0 and then Held in 0.0 .. 1.0 and then Scaffold_Stride (I) in 0.0 .. 1.0;
         end if;
         if Part in Lifting | Lowering_Kit then
            T.Valid := T.Valid and then Flat (P, T.Rack.Base) < 1.5;
            if Held not in 0.2 .. 0.8 then
               return;
            end if;
         elsif Part in Outbound | Inbound then
            T.Valid := T.Valid and then Held = 1.0;
            if Scaffold_Stride (I) < 0.5 then
               return;
            end if;
         end if;
         if not T.Replayed (Part) then
            declare
               Data : constant Bytes := Save;
               Ok : Boolean;
            begin
               if Part = Outbound and then Data (Data'First) = 140 then
                  T.Invalid := Bad_Loans_Refused (Data);
               end if;
               Load (Data, Ok);
               T.Replayed (Part) := True;
               Check (Ok and then Save = Data and then Where (I) = P and then Status (I) = Said,
                      "the carrier resumes the same step, " & Part'Image);
               T.Valid := T.Valid and then Ok and then Data (Data'First) = 140 and then Save = Data
                 and then Where (I) = P and then Status (I) = Said and then Stored_Scaffold = Parked
                 and then Scaffold_Bearing (I) = Face
                 and then Carrying_Scaffold (I) = (Part /= Seeking)
                 and then abs (Scaffold_Held (I) - Held) <= 1.01 / Float (Tick_Hz);
            end;
         end if;
         if Part = Lifting then
            T.Hand := I;
         elsif Part = Outbound then
            T.Out_M := Float'Max (T.Out_M, Flat (P, T.Rack.Base));
            if T.Out_M > 2.5 and then not T.Changed_Job then
               Change_In_Transit (T, I);
            end if;
         elsif Part = Inbound and then T.Deployed then
            T.Back_M := Float'Max (T.Back_M, Flat (P, T.At_Wall));
         end if;
      end Sample;
   begin
      if Parked.Rungs > 0 then
         if T.Rack.Rungs = 0 then
            T.Rack := Parked;
         end if;
         T.Valid := T.Valid and then Parked = T.Rack and then Parked.Rungs = C.Packed_Rungs;
         T.Returned := T.Returned or else (T.Deployed and then T.Replayed (Lowering_Kit));
      end if;
      for I in 1 .. Members loop
         if Scaffold_Of (I).Rungs > 0 then
            Copies := Copies + 1;
            T.At_Wall := Where (I);
            T.Deployed := True;
         end if;
         if Carrying_Scaffold (I) then
            Copies := Copies + 1;
         end if;
         if not T.Returned and then I in 3 .. 4 then
            declare
               Said : constant String := Status (I);
            begin
               if Said = "going for the scaffold" then
                  Sample (I, Seeking);
               elsif Said = "lifting the scaffold" then
                  Sample (I, Lifting);
               elsif Said = "carrying the scaffold to the wall" then
                  Sample (I, Outbound);
               elsif Said = "taking the scaffold back" then
                  Sample (I, Inbound);
               elsif Said = "putting down the scaffold" then
                  Sample (I, Lowering_Kit);
               end if;
               if T.Hand /= 0 and then (Carrying_Scaffold (I) or else Scaffold_Of (I).Rungs > 0) then
                  T.Unique := T.Unique and then T.Hand = I;
               end if;
            end;
         end if;
      end loop;
      T.Unique := T.Unique and then Copies = 1;
   end Observe_Trip;

   --  Interrupt a real outward step. Keep this branch separate from the
   --  ascent test so both builders can finish the original paid run.
   procedure Change_On_Wing (T : in out Panel_Samples; I : Positive) is
      package C renames Castle.Construction;
      use type C.Scaffold, C.Operation, Interfaces.Unsigned_8;
      Data : constant Bytes := Save;
      Last : constant Natural := Data'Last;
      S : constant C.Scaffold := Scaffold_Of (I);
      Wing : constant C.Scaffold_Side := Scaffold_Wing (I);
      P : constant Vec3 := Shown_At (I);
      Start : constant Float := Scaffold_Offset (I);
      Before : constant Long_Float := Hours;
      Ground : Snapshot;
      Ok, Kept : Boolean;
      Back, Centred : Boolean := False;
      Previous : Float := abs Start;
      Bad : Bytes (Data'Range);
   begin
      --  The last clock is the goal. Zero means already walking back.
      if Data (Last) = 0 then
         return;
      end if;
      T.Changed_Aside := True;
      Take (Ground);
      T.Bad_Deck := True;
      for Fault in 1 .. 7 loop
         Bad := Data;
         case Fault is
            when 1 => Bad (Last - 3) := 0;  --  no wing
            when 2 => Bad (Last - 2) := 61;
            when 3 => Bad (Last - 1) := 61;
            when 4 => Bad (Last) := 1;      --  between working places
            when 5 => Bad (Last - 2 .. Last - 1) := [3, 9];
            when 6 => Bad (Last - 12) := 1; --  walking before setup
            when 7 => Bad (Last - 15) := 2;
         end case;
         Load (Bad, Ok);
         T.Bad_Deck := T.Bad_Deck and then not Ok;
      end loop;
      Load (Data, Ok);
      T.Walk_Reload := Ok and then Data (Data'First) = 141 and then Save = Data
        and then Scaffold_Of (I) = S and then Scaffold_Wing (I) = Wing
        and then Scaffold_Walking (I) and then Shown_At (I) = P and then Scaffold_Offset (I) = Start;
      Set_Job (I, Unassigned);
      Kept := True;
      for K in 1 .. 10 * Tick_Hz loop
         Hours := Hours + Long_Float (Tick_S) / 60.0;
         Advance (Tick_S, Hours);
         declare
            D : constant Float := abs Scaffold_Offset (I);
         begin
            Kept := Kept and then Where (I) = S.Base and then Scaffold_Of (I) = S and then Scaffold_Wing (I) = Wing
              and then Building_Work (I).Kind = C.No_Work and then D <= Previous + (if K = 1 then 0.026 else 0.0001)
              and then D >= Previous - 0.026;
            if Scaffold_Phase (I) < 1.0 then
               T.Retraced := Kept and then Back and then Centred and then D = 0.0;
               exit;
            end if;
            if not Back and then D > 0.05 and then D < abs Start - 0.10 then
               declare
                  Returning : constant Bytes := Save;
               begin
                  Load (Returning, Ok);
                  Back := True;
                  Kept := Kept and then Ok and then Save = Returning and then Returning (Returning'Last) = 0
                    and then Scaffold_Walking (I) and then abs Scaffold_Offset (I) = D;
               end;
            end if;
            --  On the last sideways tick the feet interpolate from
            --  tick one to zero. The next tick starts the descent.
            --  Check the actual handoff while still at full height.
            if not Centred and then D <= 0.026 then
               declare
                  At_Ladder : constant Bytes := Save;
                  Tail : constant Natural := At_Ladder'Last;
               begin
                  Centred := At_Ladder (At_Ladder'First) = 141 and then At_Ladder (Tail - 12) = Data (Last - 12)
                    and then At_Ladder (Tail - 2 .. Tail) = [0, 1, 0]
                    and then Shown_At (I) = C.Scaffold_Top (S) + C.Scaffold_Across (S) * Scaffold_Offset (I);
               end;
            end if;
            Previous := D;
         end;
      end loop;
      Give_Back (Ground);
      Hours := Before;
      Load (Data, Ok);
      T.Walk_Reload := T.Walk_Reload and then Ok and then Save = Data and then Shown_At (I) = P;
   end Change_On_Wing;

   procedure Watch_Deck (T : in out Panel_Samples) is
      package C renames Castle.Construction;
      use type C.Operation;
   begin
      for I in 3 .. 4 loop
         if Scaffold_Of (I).Rungs > 0 then
            declare
               S : constant C.Scaffold := Scaffold_Of (I);
               Wing : constant C.Scaffold_Side := Scaffold_Wing (I);
               D : constant Float := Scaffold_Offset (I);
            begin
               T.Footing := T.Footing and then Where (I) = S.Base and then abs D <= C.Scaffold_Span_M + 0.0001
                 and then (D = 0.0 or else (D * Float (Wing) > 0.0 and then Scaffold_Phase (I) = 1.0))
                 and then (Scaffold_Phase (I) < 1.0 or else Shown_At (I) = C.Scaffold_Top (S) + C.Scaffold_Across (S) * D);
               if Scaffold_Walking (I) then
                  T.Steps := T.Steps + 1;
                  T.Footing := T.Footing and then Wing /= 0 and then Scaffold_Phase (I) = 1.0
                    and then Building_Work (I).Kind = C.No_Work and then Carried (I) = 0;
                  if not T.Changed_Aside and then abs D > 0.35 then
                     Change_On_Wing (T, I);
                  end if;
               end if;
            end;
         end if;
      end loop;
   end Watch_Deck;

   procedure Crew_Second (Samples : in out Panel_Samples) is
      T : Trip_Samples renames Samples.Trip;
   begin
      --  Catch both one-second lifts and the first steps along a wing.
      if (not T.Returned and then T.Replayed (Seeking))
        or else (not Samples.Changed_Aside and then (for some I in 3 .. 4 => Scaffold_Wing (I) /= 0))
      then
         for Tick in 1 .. Tick_Hz loop
            Hours := Hours + Long_Float (Tick_S) / 60.0;
            Advance (Tick_S, Hours);
            Observe_Trip (T);
            Watch_Deck (Samples);
         end loop;
      else
         Run (1);
         Observe_Trip (T);
         Watch_Deck (Samples);
      end if;
   end Crew_Second;

   procedure Observe_Pair (T : in out Panel_Samples) is
      package C renames Castle.Construction;
      use type C.Stroke;
      A : constant C.Stroke := Building_Work (3);
      B : constant C.Stroke := Building_Work (4);
   begin
      for I in 3 .. 4 loop
         Infill (T, I);
         if Scaffold_Of (I).Rungs > 0 then
            Observe_Bay (T, I);
            declare
               S : constant C.Scaffold := Scaffold_Of (I);
               Wing : constant C.Scaffold_Side := Scaffold_Wing (I);
               function Distance (J : Positive) return Float is (C.Scaffold_Distance (S, Wing, Where (J)));
            begin
               if T.Clear_Bay then
                  for J in 1 .. Members loop
                     if I /= J and then Distance (J) < 0.699 then
                        Put_Line ("  close to the scaffold " & Name_Of (I) & " and " & Name_Of (J)
                                  & " at " & Distance (J)'Image & " m, " & Status (J));
                     end if;
                  end loop;
               end if;
               T.Clear_Bay := T.Clear_Bay and then S.Base = Where (I)
                 and then (for all J in 1 .. Members => J = I or else Distance (J) >= 0.699);
            end;
         end if;
      end loop;
      if Site_Of (3) /= 0 and then Site_Of (3) = Site_Of (4)
        and then A.Kind in C.Daub_Work and then B.Kind in C.Daub_Work
        and then A.Progress in 0.01 .. 0.99 and then B.Progress in 0.01 .. 0.99
      then
         T.Pairs := T.Pairs + 1;
         T.Closest := Float'Min (T.Closest, Flat (Where (3), Where (4)));
         if T.Pairs = 1 then
            declare
               Data : constant Bytes := Save;
               Ok : Boolean;
            begin
               Load (Data, Ok);
               T.Paired_Reload := Ok and then Save = Data and then Building_Work (3) = A and then Building_Work (4) = B;
            end;
         end if;
      end if;
   end Observe_Pair;

   procedure Check_Pair (T : Panel_Samples) is
      Trip : Trip_Samples renames T.Trip;
   begin
      Check (Trip.Unique and then Trip.Returned and then Trip.Out_M > 2.5 and then Trip.Back_M > 2.5,
             "one folded scaffold travels to the wall and back with the same hand, out" & Trip.Out_M'Image
             & " m, back" & Trip.Back_M'Image & " m");
      Check (Trip.Valid and then Trip.Invalid and then (for all Done of Trip.Replayed => Done),
             "all five scaffold transport phases survive reload and broken loans are refused");
      Check (Trip.Interrupted, "a reassigned carrier returns the frame in person through reload");
      Check (T.Grounded and then T.Setup_Reload and then T.Pack_Reload and then T.Rejected,
             "the crew unfolds and packs the bay on foot through reload, setting" & T.Setting'Image
             & ", packing" & T.Packing'Image & ", invalid clocks rejected");
      Check (T.Clear_Bay and then T.On_Deck > 0, "the crew leaves the occupied scaffold clear");
      Check (T.Footing and then T.Steps > 0 and then T.Side_Presses > 0,
             "the worker crosses the deck before pressing daub, moving samples" & T.Steps'Image
             & ", off-centre presses" & T.Side_Presses'Image);
      Check (T.Walk_Reload and then T.Bad_Deck, "an interrupted step reloads exactly and invalid wing clocks are refused");
      Check (T.Retraced, "a reassigned worker retraces the deck to the ladder before descending");
      Check (T.Gable_Reload, "a partially filled gable keeps its lifts, stroke and remaining straw on reload");
      Check (T.Gable_Presses > 0 and then T.Deck_Reload,
             "the deck supports a paid press through reload, raised samples" & T.On_Deck'Image
             & ", above the wall plate" & T.Gable_Presses'Image);
      Check (T.Pairs > 0 and then T.Closest >= 0.899 and then T.Paired_Reload,
             "builders daub side by side through reload, shared samples" & T.Pairs'Image
             & ", nearest" & T.Closest'Image & " m");
   end Check_Pair;

   --  Interrupt a real ascent. A worker may lose the site before
   --  descending, but the frame and the last rung remain theirs.
   Changed : Natural := 0;
   Last_Level : Float := 0.0;
   On_Floor, Lowering, Kept, Invalid : Boolean := False;

   procedure Change_On_Rung (I : Positive) is
      package C renames Castle.Construction;
      use type C.Operation, C.Scaffold, Interfaces.Unsigned_8;
      S : constant C.Scaffold := Scaffold_Of (I);
      Up : constant Float := Scaffold_Phase (I);
   begin
      if Changed = 0 and then S.Rungs >= 6 and then Up in 0.35 .. 0.96
        and then Status (I) = "climbing the scaffold"
      then
         Changed := I;
         declare
            Data : constant Bytes := Save;
            Bad : Bytes := Data;
            Wide : constant Boolean := Scaffold_Wing (I) /= 0;
            End_Of_Tick : constant Natural := Bad'Last - (if Wide then 12 else 8);
            Ok : Boolean;
         begin
            Bad (End_Of_Tick) := 0;
            Load (Bad, Ok);
            Invalid := not Ok;
            Bad := Data;
            Bad (End_Of_Tick + 1 .. End_Of_Tick + 8) := [others => 0];
            Load (Bad, Ok);
            Invalid := Invalid and then not Ok;
            Load (Data, Ok);
            Kept := Ok and then Data (Data'First) = (if Wide then 141 else 138) and then Save = Data
              and then S = Scaffold_Of (I) and then Building_Work (I).Kind = C.No_Work;
            Last_Level := Scaffold_Opening (I) + Scaffold_Phase (I);
         end;
         Set_Job (I, Unassigned);
      elsif Changed = I and then not On_Floor then
         if S.Rungs > 0 then
            Kept := Kept and then Scaffold_Opening (I) + Up < Last_Level
              and then Building_Work (I).Kind = C.No_Work and then Where (I) = S.Base;
            if not Lowering then
               declare
                  Data : constant Bytes := Save;
                  Ok : Boolean;
               begin
                  Load (Data, Ok);
                  Lowering := Ok and then Save = Data and then S = Scaffold_Of (I);
               end;
            end if;
            Last_Level := Scaffold_Opening (I) + Up;
         else
            On_Floor := Shown_At (I) = Where (I);
            Set_Job (I, Forester);
         end if;
      end if;
   end Change_On_Rung;

   procedure Turned_Panels is
      T : Panel_Samples;
   begin
      Set_Up (With_Bushes => False);
      Set_Task_Tools (True);
      Set_Build_Help (True);
      Set_Work_Crews (True);
      Set_Builders (2);
      Set_Climbing (True);
      Set_Scaffold_Trips (True);
      Set_Scaffold_Decks (True);
      Set_House_Turn (True);
      Set_Turn_Ground (True);
      Set_Hovel_Walk (True);
      Set_Build_Drawn (True);
      Set_Roof_Timbers (True);
      Set_Full_Truss (True);
      Lay_Path ((22.0, 26.0, Ground_M), (42.0, 46.0, Ground_M), Laid);
      Build_Paths_Now;
      Index_All;
      Zone_Housing (21.3, 26.7, 42.0, 46.0, Lots);
      Supply (Straw, 120, Added);
      Supply (Wood, 30, Added);
      Set_Job (3, Forester);
      Set_Job (4, Forester);
      for S in 1 .. 9_000 loop
         Crew_Second (T);
         Observe_Pair (T);
         exit when T.Gable_Presses > 0 and then T.Pairs >= 10 and then T.Trip.Returned
           and then T.Side_Presses > 0 and then T.Changed_Aside and then T.Gable_Reload;
      end loop;
      Check_Pair (T);
      Check (T.Paid and then T.Restored and then House_Count > 0 and then House_Design (1).Turn /= 0
             and then House_Design (1).Full and then House_Design (1).Walk,
             "a recessed panel on a turned home is pressed at its drawn face through reload, mixed" & T.Mixed'Image);
   end Turned_Panels;

   procedure Stable_Crew (Way : Way_Index) is
      package EQ renames Castle.Equipment;
      use Castle.Construction;
      N, Most, Peaks, Pegs, Straw_Work, Trim_Work, Posts, Staged : Natural := 0;
      Nearest : Float := Float'Last;
      Lifts : Natural := 0;
      Guarded : Boolean := False;
      Paid, Tools : Boolean := True;
      Restored, Paused, Saved : Boolean := False;
   begin
      Reset;
      Hours := 16.0 * 24.0 + 9.0;
      Set_Curing (True);
      Set_Needs (False);
      Set_Demand_Chain (False);
      Set_Stable_Stalls (True);
      Set_Roof_Timbers (True);
      Set_Full_Truss (True);
      Set_Stable_Turn (True);
      Set_Stable_Flat (True);
      Set_Pastures (True);
      Set_Build_Drawn (True);
      Set_Task_Tools (True);
      Set_Build_Help (True);
      Set_Work_Crews (True);
      Meadow;
      Place_Stake ((6.0, 32.0, Ground_M), 13, 42);
      Run (1);
      for I in 1 .. Members loop
         Set_Job (I, (if I <= 2 then Forester else Gatherer));
      end loop;
      Place_Box (Stockpile_Box, (23.0, 20.0, Ground_M), 0, N);
      Supply (Wood, 35, N);
      Supply (Straw, 45, N);
      Place_Box (Stable_Box, (40.0, 42.0, Ground_M), Way, N);
      for S in 1 .. 7_200 loop
         Run (1);
         exit when Stable = 0 or else Zone_At (Stable).Built;
         Peaks := 0;
         for I in 1 .. Members loop
            declare
               V : constant Stroke := Building_Work (I);
            begin
               if V.Kind /= No_Work and then Laying_Stable (I) then
                  Peaks := Peaks + 1;
                  for J in 1 .. I - 1 loop
                     if Laying_Stable (J) and then Building_Work (J).Kind /= No_Work then
                        Nearest := Float'Min (Nearest, Flat (Where (I), Where (J)));
                     end if;
                  end loop;
                  Posts := Posts + Boolean'Pos (V.Kind = Set_Post);
                  Pegs := Pegs + Boolean'Pos (V.Kind = Fit_Joint);
                  Straw_Work := Straw_Work + Boolean'Pos (V.Kind = Lay_Thatch);
                  Trim_Work := Trim_Work + Boolean'Pos (V.Kind = Dress_Thatch);
                  Tools := Tools and then Owned_Kit (I) (EQ.Builders_Roll) and then not Owned_Kit (I) (EQ.Shovel)
                    and then not Shovelling (I) and then Flat (Where (I), V.Target) <= Build_Reach_M + Reach_Slack_M;
                  if On_Work_Step (I) and then V.Kind in Lay_Thatch | Dress_Thatch then
                     Staged := Staged + 1;
                     if Fork_Clear (I, V) then
                        Lifts := Lifts + 1;
                        if Lifts = 1 then
                           declare
                              Ground : Test_World.Snapshot;
                              Tie : constant Integer := Integer (Float'Floor ((V.Target.Z - 0.4) * 4.0));
                           begin
                              Take (Ground);
                              Fill (0.0, 0.0, 64.0, 64.0, Tie, Tie, Log);
                              Guarded := not Fork_Clear (I, V);
                              Give_Back (Ground);
                              Guarded := Guarded and then Fork_Clear (I, V);
                           end;
                        end if;
                     end if;
                  end if;
                  if not Saved and then V.Kind in Lay_Thatch | Dress_Thatch then
                     Saved := True;
                     declare
                        Data : constant Bytes := Save;
                        Ok : Boolean;
                        Ground : Test_World.Snapshot;
                     begin
                        Load (Data, Ok);
                        Restored := Ok and then Save = Data and then Building_Work (I) = V;

                        --  The host can query a worker before the stable's
                        --  blocks stream in. The first paused frame with
                        --  ground must show the saved stroke at that tick.
                        Take (Ground);
                        Load (Data, Ok);
                        Fill (0.0, 0.0, 64.0, 64.0, 0, H_B - 1, Air);
                        Paused := Ok and then Status (I) = "building the stable" and then Building_Work (I) /= V;
                        Give_Back (Ground);
                        Advance (0.0, Hours);
                        Paused := Paused and then Building_Work (I) = V and then Save = Data;
                     end;
                  end if;
               end if;
            end;
         end loop;
         Most := Natural'Max (Most, Peaks);
      end loop;
      declare
         T : constant Pen_View := Pen_At;
      begin
         Paid := Stable > 0 and then Zone_At (Stable).Built and then T.Laid = T.Blocks
           and then T.Logs = T.Logs_Got and then T.Sheaves = T.Sheaves_Got;
         Check (Paid, "stable" & Way'Image & " paid once, blocks" & T.Laid'Image & "/" & T.Blocks'Image
                & ", logs" & T.Logs_Got'Image & "/" & T.Logs'Image & ", straw" & T.Sheaves_Got'Image & "/" & T.Sheaves'Image);
      end;
      Check (Tools and then Most in 2 .. 4 and then Posts > 0 and then Pegs > 0 and then Straw_Work > 0 and then Trim_Work > 0 and then Staged > 0,
             "stable" & Way'Image & " crew" & Most'Image & " with rolls, posts" & Posts'Image
             & ", joints" & Pegs'Image & ", straw" & Straw_Work'Image & ", dressing" & Trim_Work'Image & ", on step" & Staged'Image);
      Check (Guarded and then Lifts > 0,
             "stable" & Way'Image & " clear lifts" & Lifts'Image & ", a tie stops the fork below the course");
      Check (Nearest >= 0.899 and then Nearest < Float'Last,
             "stable" & Way'Image & " crew stands apart, nearest" & Nearest'Image & " m");
      Check (Restored, "stable" & Way'Image & " roof stroke survives reload");
      Check (Paused, "stable" & Way'Image & " roof stroke returns as ground loads on pause, without advancing the save");
   end Stable_Crew;

begin
   Gable_Order (True);
   Gable_Order (False);
   Set_Up (With_Bushes => False);
   Set_Task_Tools (True);
   Set_Build_Help (True);
   Set_Work_Crews (True);
   Set_Ladders (True);
   Set_Climbing (True);
   Set_Scaffold_Trips (True);
   Set_Scaffold_Decks (True);
   Set_Builders (2);
   Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
   Zone_Housing (44.6, 22.0, 55.0, 43.0, Lots);
   Supply (Straw, 120, Added);
   Supply (Wood, 30, Added);
   for I in 3 .. 4 loop
      Set_Job (I, Forester);
   end loop;
   for S in 1 .. 14_400 loop
      Crew_Second (Panels);
      Braced := Braced or else (for some I in 3 .. 4 => Building_Work (I).Braced > 0);
      Observe_Pair (Panels);
      for I in 3 .. 4 loop
         Change_On_Rung (I);
      end loop;
      if House_Count >= 2 then
         declare
            V : constant House_View := House_At (1);
         begin
            if Builders_At (1) = 2 and then V.Phase in Framing | Walling then
               if not Joined then
                  Joined := Helping (4) and then V.Builder = 3 and then House_At (2).Placed = 0;
                  declare
                     Data : constant Bytes := Save;
                     Ok : Boolean;
                  begin
                     Load (Data, Ok);
                     Reloaded := Ok and then Save = Data and then Builders_At (1) = 2;
                  end;
                  Set_Job (3, Unassigned);
                  Run (5);
                  Inherited := House_At (1).Builder = 4 and then not Helping (4);
                  Set_Job (3, Forester);
               else
                  Paired := True;
               end if;
            end if;
            Counted := Counted and then V.Got (Wood) <= V.Takes (Wood) and then V.Got (Straw) <= V.Takes (Straw)
              and then Ladders_Add_Up;
            One_Climber := One_Climber and then not (Ladder_Site (3) = 1 and then Ladder_Site (4) = 1);
            if (Ladder_Site (3) = 1 and then Aloft (3)) or else (Ladder_Site (4) = 1 and then Aloft (4)) then
               Aloft_Once := True;
               Next_Site := Next_Site or else Builders_At (2) = 1;
            end if;
            exit when V.Phase = Standing;
         end;
      end if;
   end loop;
   Check (Braced and then Climbing, "a builder reaches a timber joint and uses a working ladder");
   Check (Panels.Paid and then Panels.Restored and then Panels.High > 0,
          "builders use only paid daub in the current bout, presses" & Panels.Pressed'Image
          & ", mixes" & Panels.Mixed'Image & " including upper gables" & Panels.High'Image & ", contact survives reload");
   Check_Pair (Panels);
   Check (Kept and then Invalid and then Lowering and then On_Floor,
          "changing jobs on a rung keeps the platform until descent, bad headings and ticks refused");
   Check (Lots >= 2 and then Joined and then Paired, "builders pair on the first home and rejoin after reassignment");
   Check (Inherited and then Reloaded, "a shared frame survives a reload and a change of lead builder");
   Check (Aloft_Once and then One_Climber and then Next_Site, "one thatcher climbs while the helper starts another site");
   Check (Counted and then House_Count >= 2 and then House_At (1).Phase = Standing,
          "the first home stands without extra loads or lost ladders");
   Turned_Panels;
   Stable_Crew (0);
   Stable_Crew (1);
end Crew_Checks;
