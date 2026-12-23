with Ada.Text_IO; use Ada.Text_IO;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Ada.Numerics;
with Castle.Angling_Geometry;
with Castle.Bodies; use Castle.Bodies;
with Castle.Canvas;
with Castle.Caravan;
with Castle.Equipment;
with Castle.Figures;
with Castle.Fisher_Huts;
with Castle.Fishing_Banks;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Fishing_Tackle; use Castle.Fishing_Tackle;
with Castle.Hand_Tools;
with Castle.Hash;
with Castle.Hut_Fittings;
with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;
with Castle.Props;
with Castle.Rack_Delivery;
with Castle.Rack_Delivery.Hinge;
with Castle.Serfs;
with Castle.Text; use Castle.Text;

procedure Fishing_Tackle_Check is
   package CF renames Castle.Figures;
   package CS renames Castle.Serfs;
   package EQ renames Castle.Equipment;
   type Bone_List is array (Positive range <>) of Bone;
   package Banks renames Castle.Fishing_Banks;
   Pi : constant := Ada.Numerics.Pi;
   Steps : constant := 160;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Tol : constant := 0.0006;
   Largest : Float := 0.0;
   Head_Clearance : Float := Float'Last;

   procedure Check (Ok : Boolean; Reason : String) is
   begin
      if not Ok then
         raise Program_Error with Reason;
      end if;
   end Check;

   function Distance (A, B : Vec3) return Float is (Sqrt (Dot (A - B, A - B)));

   function Palm (Sd : Side) return Vec3 is
      F : constant Frame := CS.Frames_Of (1) (if Sd = Left then Hand_L else Hand_R);
   begin
      return F.O - F.Z * Px;
   end Palm;

   Floor_Z : Float;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < Integer (4.0 * Floor_Z);
   end Ground;

   procedure Spawn (Feet : Vec3; Dom : Side; Child : Boolean := False) is
      G : Genome := Random_Genome (Castle.Hash.U64 (41 + Side'Pos (Dom)), Child => Child);
   begin
      Floor_Z := Feet.Z;
      CS.Clear;
      G.Hand := Dom;
      Check (CS.Spawn_Driven (G, (Hunter, False, False), Feet, -2.7) = 1, "spawn hunter");
   end Spawn;

   procedure Frame_At (Feet : Vec3; Action : CS.Fishing_Work; T : Float; Has_Catch : Boolean := False;
                       Target : Vec3 := (others => <>); Rack : Frame := (others => <>); Which : Slot := 1;
                       Paused : Boolean := False; Motion : CS.Motion_Kind := CS.Stand; Log : Boolean := False) is
      use type CS.Fishing_Work;
   begin
      CS.Drive (1, Feet, Motion, Target, Log => Log, Across => Log);
      if Action /= CS.No_Fishing then
         CS.Work_Rod (1, Action, T, Target, Rack, Which, Has_Catch);
      end if;
      CS.Update ((if Paused then 0.0 else 1.0 / 60.0), Feet + (2.0, 3.0, 2.0));
      CS.Submit;
   end Frame_At;

   function Joint (B : Bone; First : Natural := 0) return Frame is
      A : CF.GPU_Bone renames CF.Bones (First + Bone'Pos (B));
   begin
      return ((Float (A.Xx), Float (A.Xy), Float (A.Xz)),
              (Float (A.Yx), Float (A.Yy), Float (A.Yz)),
              (Float (A.Zx), Float (A.Zy), Float (A.Zz)),
              (Float (A.Ox), Float (A.Oy), Float (A.Oz)));
   end Joint;

   type Bounds is record
      Lo, Hi : Vec3;
   end record;

   --  Each real uploaded box, projected onto the axes of the rack.
   function Span (J : Natural; Base : Frame) return Bounds is
      B : CF.GPU_Box renames CF.Boxes (J);
      F : constant Frame := Joint (Pelvis, Natural (B.Bone_Index));
      C : constant Vec3 := F.O - Base.O +
        (F.X * (Float (B.Lx) + 0.5 * Float (B.Sx))
         + F.Y * (Float (B.Ly) + 0.5 * Float (B.Sy))
         + F.Z * (Float (B.Lz) + 0.5 * Float (B.Sz))) * Px;
      Mid : constant Vec3 := (Dot (C, Base.X), Dot (C, Base.Y), Dot (C, Base.Z));
      function Half (Axis : Vec3) return Float is
        (0.5 * Px * (abs Dot (Axis, F.X) * Float (B.Sx) + abs Dot (Axis, F.Y) * Float (B.Sy)
                     + abs Dot (Axis, F.Z) * Float (B.Sz)));
      D : constant Vec3 := (Half (Base.X), Half (Base.Y), Half (Base.Z));
   begin
      return (Mid - D, Mid + D);
   end Span;

   function Clash (A, B : Bounds) return Boolean is
     (A.Hi.X > B.Lo.X + Tol and then B.Hi.X > A.Lo.X + Tol
      and then A.Hi.Y > B.Lo.Y + Tol and then B.Hi.Y > A.Lo.Y + Tol
      and then A.Hi.Z > B.Lo.Z + Tol and then B.Hi.Z > A.Lo.Z + Tol);

   procedure Continuous (Before, After : Rod_Pose) is
      Step : constant Float := Float'Max (Distance (Before.Float_At, After.Float_At),
        Float'Max (Distance (Before.Tip, After.Tip), Distance (Before.Butt, After.Butt)));
   begin
      Check (Step < 0.05, "jump of " & Img (Step, 4));
      Largest := Float'Max (Largest, Step);
   end Continuous;

   procedure Measured (P : Rod_Pose; Palm : Vec3; First : Natural := 0) is
      Shaft : constant Frame := Joint (Pelvis, First);
      Float_Frame : constant Frame := Joint (Chest, First);
      H : constant Float := Distance (P.Grip, P.Butt);
      End_Of_Line : Vec3 := P.Tip;
      High : Float := 0.0;
   begin
      for I in 0 .. CF.Box_Count - 1 loop
         declare
            B : CF.GPU_Box renames CF.Boxes (I);
         begin
            if Natural (B.Bone_Index) = First then
               Check (Float (B.Lz) * Px in 0.0 .. High + Tol, "gap in pole");
               High := Float'Max (High, (Float (B.Lz) + Float (B.Sz)) * Px);
            end if;
         end;
      end loop;
      Check (abs (High - Rod_M) < Tol, "drawn length");
      Check (abs (Distance (P.Tip, P.Butt) - Rod_M) < Tol
             and then Distance (Shaft.O, P.Butt) < Tol and then Distance (Shaft.O + Shaft.Z * Rod_M, P.Tip) < Tol
             and then Distance (P.Grip, Palm) < Tol and then Distance (Shaft.O + Shaft.Z * H, Palm) < Tol,
             "grip or pole length");
      Check (Distance (P.Float_At, Float_Frame.O) < Tol, "cork missed its mark");
      for B of Bone_List'(Upper_Arm_L, Forearm_L, Upper_Arm_R, Forearm_R) loop
         declare
            Segment : constant Frame := Joint (B, First);
         begin
            Check (Distance (End_Of_Line, Segment.O) < Tol, "broken line");
            End_Of_Line := Segment.O + Segment.Z;
         end;
      end loop;
      Check (Distance (End_Of_Line, P.Float_At + P.Float_Up * 0.078) < Tol, "cord missed cork");
   end Measured;

   procedure Check_Rack (Rack : Frame; Behind : Boolean) is
      Base : constant Frame := On_Sill (Rack, Behind);
      Stock : EQ.Counts := EQ.Opening;
      Kit : array (0 .. 511) of Bounds;
      Last : Natural;
      procedure Clear (Step : Natural; First : Natural := 0) is
      begin
         for I in First .. CF.Box_Count - 1 loop
            declare
               Box : constant Bounds := Span (I, Base);
            begin
               Check (Box.Hi.Y < (if Behind then 0.475 else 0.375), "rod through wall");
               for J in 0 .. Last loop
                  if Clash (Box, Kit (J)) then
                     raise Program_Error with
                       "rack collision with box" & J'Image & " at tackle box" & I'Image & " step" & Step'Image;
                  end if;
               end loop;
            end;
         end loop;
      end Clear;

      procedure Borrow (Which : Slot; Dom : Side) is
         Grip : constant Vec3 := Rack_Grip (Base, Which);
         Feet : constant Vec3 := Castle.Angling_Geometry.Rack_Feet (Base, Which, Dom = Right);
         Before, Body_Boxes : Natural := 0;
         Previous : Rod_Pose := Stored_Pose (Base, Which);
         Hb : Box;
      begin
         Spawn (Feet, Dom);
         Check (abs (Dot (Feet - Rack.O, Rack.Y) - (if Behind then 0.47 else -0.37)) < Tol,
                "worker on wrong side of sill");
         Hb := CS.Rig_Of (1).Boxes (3);
         for K in 0 .. 2 * Steps loop
            declare
               Action : constant CS.Fishing_Work := (if K <= Steps then CS.Take_Rod else CS.Return_Rod);
               T : constant Float := Float (if K <= Steps then K else K - Steps) / Float (Steps);
               In_Hand : constant Boolean := CS.Rod_In_Hand (Action, T);
            begin
               Frame_At (Feet, Action, T, Rack => Base, Which => Which, Paused => K = 0);
               if K = 0 then
                  Before := CF.Figure_Count;
                  Body_Boxes := CF.Box_Count;
               end if;
               Check (In_Hand = (if K <= Steps then T >= 0.30 else T < 0.70)
                      and then CF.Figure_Count = Before + Boolean'Pos (In_Hand),
                      "rack ownership" & K'Image);
               if In_Hand then
                  declare
                     First : constant Natural := CF.Bone_Count - CF.Bones_Each;
                     Shaft : constant Frame := Joint (Pelvis, First);
                     Cork : constant Frame := Joint (Chest, First);
                     P : constant Rod_Pose := (Shaft.O, Palm (Dom), Shaft.O + Shaft.Z * Rod_M,
                                               Cork.O, Shaft.X, Cork.Z, 0.0);
                     Centre : constant Vec3 := Place (CS.Frames_Of (1) (Head), Hb.Lo + Hb.Size * 0.5);
                     Along : constant Float := Float'Min (Rod_M, Float'Max (0.0, Dot (Centre - Shaft.O, Shaft.Z)));
                  begin
                     Head_Clearance := Float'Min (Head_Clearance, Distance (Centre, Shaft.O + Shaft.Z * Along));
                     Check (Distance (Shaft.O + Shaft.Z * Balance_M, P.Grip) < Tol, "unheld rod" & K'Image);
                     Clear (K, Body_Boxes);
                     Continuous (Previous, P);
                     Previous := P;
                  end;
               elsif K > Steps and then T = 0.70 then
                  Check (Distance (Palm (Dom), Grip) < Tol, "put away missed slot");
                  Continuous (Previous, Stored_Pose (Base, Which));
               end if;
            end;
         end loop;
         CS.Clear;
      end Borrow;
   begin
      Stock (EQ.Ladle) := 3;
      CF.Begin_Frame;
      Castle.Props.Put_Tool_Rack (Rack, Stock);
      Last := CF.Box_Count - 1;
      for J in 0 .. Last loop
         Kit (J) := Span (J, Base);
      end loop;
      for I in Slot loop
         declare
            At_Rest : constant Rod_Pose := Stored_Pose (Base, I);
            Grip : constant Vec3 := Rack_Grip (Base, I);
            Previous : Rod_Pose := At_Rest;
         begin
            Check (abs (Dot (At_Rest.Butt - Base.O, Base.Z) - 0.10) < Tol, "butt off sill");
            CF.Begin_Frame;
            Put_Stored (Base, I);
            Measured (At_Rest, Grip);
            CF.Begin_Frame;
            Put_Stored (Base, 3 - I);
            for J in 0 .. CF.Box_Count - 1 loop
               Kit (Last + 1 + J) := Span (J, Base);
            end loop;
            Last := Last + CF.Box_Count;
            for Dom in Side loop
               Borrow (I, Dom);
            end loop;
            for Direction in Side loop
               declare
                  Head : constant Float := Heading_Of (Base.X * (if Direction = Right then 1.0 else -1.0), 0.0);
               begin
                  for K in 0 .. 2 * Steps loop
                     declare
                        T : constant Float := Float (Steps - abs (K - Steps)) / Float (Steps);
                        U : constant Float := Float'Min (1.0, T / 0.35);
                        Palm : constant Vec3 := Grip + (Base.Z * 0.085 - Base.Y * 0.34) * U;
                        P : constant Rod_Pose := Transfer_Pose (Base, I, Palm, Head, T);
                     begin
                        CF.Begin_Frame;
                        Put_Transfer (Base, I, Palm, Head, T);
                        Check (CF.Figure_Count = 1 and then CF.Box_Count <= Max_Boxes, "transfer budget");
                        Clear (K);
                        Measured (P, Palm);
                        Continuous (Previous, P);
                        if K = Steps then
                           Check (P = Carry_Pose (Palm, Head), "carry handover");
                        end if;
                        Previous := P;
                     end;
                  end loop;
                  Check (Previous = At_Rest, "rack handover");
               end;
            end loop;
            Last := Last - CF.Box_Count;
         end;
      end loop;
      Put_Line ("PASS both rods clear" & Natural'Image (Last + 1) & " rack and tool boxes");
   end Check_Rack;

   procedure Recover_Rod is
      package Geometry renames Castle.Angling_Geometry;
      Drop : constant Vec3 := (1231.75, 1003.75, 16.50);
      Ground_Frame : constant Frame := (O => Drop, others => <>);
      Shaft_Box : constant Bounds := ((-0.02, -0.02, 0.0), (0.02, 0.02, Rod_M));
      Worst : Float := 0.0;
      Lowest : Float := Float'Last;

      procedure Lift (G : Genome; Which : Slot; Other_Side : Boolean) is
         Base : constant Frame := Geometry.On_Ground (Drop, Which);
         Grip : constant Vec3 := Rack_Grip (Base, Which);
         --  Also reach from the 8 cm arrival tolerance.
         Feet : constant Vec3 := Geometry.Ground_Feet (Drop, G.Hand = Right, Other_Side)
           + Base.X * (if Which = 1 then 0.0 elsif G.Hand = Right then 0.08 else -0.08);
         Previous : Rod_Pose := Stored_Pose (Base, Which);
         Empty : Natural := 0;
      begin
         Floor_Z := Feet.Z;
         CS.Clear;
         Check (CS.Spawn_Driven (G, (Hunter, False, False), Feet, -2.7) = 1, "recovering worker");
         Check (Distance (Grip, Drop + Up * 0.08) < Tol, "ground binding");
         for K in 0 .. Steps + 1 loop
            declare
               T : constant Float := Float (Natural'Min (K, Steps)) / Float (Steps);
               Cue : constant CS.Fishing_Work := (if K > Steps then CS.Carry_Rod else CS.Take_Rod);
               In_Hand : constant Boolean := CS.Rod_In_Hand (Cue, T);
            begin
               CS.Drive (1, Feet, CS.Stand, Drop, Tools => (True, [EQ.Bow => True, others => False], EQ.At_Rest));
               CS.Work_Rod (1, Cue, T, Drop, Base, Which);
               CS.Update (1.8 / Float (Steps), Feet + (2.0, 3.0, 2.0));
               CS.Submit;
               if K = 0 then
                  Empty := CF.Figure_Count;
               end if;
               Check (In_Hand = (T >= 0.30) and then CF.Figure_Count = Empty + Boolean'Pos (In_Hand),
                      "dropped rod ownership");
               if not In_Hand then
                  Put_Stored (Base, Which);
               end if;
               declare
                  First : constant Natural := CF.Bone_Count - CF.Bones_Each;
                  Shaft : constant Frame := Joint (Pelvis, First);
                  Cork : constant Frame := Joint (Chest, First);
                  Held : constant Vec3 := Shaft.O + Shaft.Z * Balance_M;
                  P : constant Rod_Pose := (Shaft.O, Held, Shaft.O + Shaft.Z * Rod_M, Cork.O, Shaft.X, Cork.Z, 0.0);
               begin
                  if In_Hand then
                     Worst := Float'Max (Worst, Distance (Palm (G.Hand), Held));
                  end if;
                  if T <= 0.30 then
                     Check (Distance (Held, Grip) < Tol and then Distance (Shaft.Z, Base.Z) < Tol,
                            "pole moved before the palm closed");
                  elsif K = Steps then
                     Check (Distance (P.Tip, Carry_Pose (Held, Pi).Tip) < Tol, "carry heading");
                  end if;
                  for J in 0 .. CF.Box_Count - 1 loop
                     declare
                        B : constant Natural := Natural (CF.Boxes (J).Bone_Index);
                     begin
                        if B >= First then
                           Lowest := Float'Min (Lowest, Span (J, Ground_Frame).Lo.Z);
                        elsif B < CF.Bones_Each then
                           if Bone'Val (B) in Hand_L | Hand_R | Forearm_L | Forearm_R then
                              Check (Span (J, Ground_Frame).Lo.Z >= -Tol, "hand through ground");
                           else
                              Check (not Clash (Span (J, Shaft), Shaft_Box), "pole through worker");
                           end if;
                        end if;
                     end;
                  end loop;
                  Continuous (Previous, P);
                  Previous := P;
               end;
            end;
         end loop;
         --  A save opened at contact has no preceding bend or turn.
         CS.Clear;
         Check (CS.Spawn_Driven (G, (Hunter, False, False), Feet, 0.0) = 1, "resume pole lift");
         Frame_At (Feet, CS.Take_Rod, 0.30, Target => Drop, Rack => Base, Which => Which, Paused => True);
         Check (Distance (Palm (G.Hand), Grip) < Tol, "missed dropped grip on resume");
      end Lift;
   begin
      for I in 14 .. 19 loop
         declare
            G : Genome := Random_Genome (Castle.Hash.U64 (I), Elder => I = 14);
         begin
            G.Height := Float (I) * 0.10;
            for Dom in Side loop
               G.Hand := Dom;
               for Which in Slot loop
                  for Other_Side in Boolean loop
                     Lift (G, Which, Other_Side);
                  end loop;
               end loop;
            end loop;
         end;
      end loop;
      CS.Clear;
      Check (Worst < Tol and then Lowest >= 0.04 - Tol, "missed dropped grip or buried tackle");
      Put_Line ("PASS fallen pole from either side, palm error " & Img (Worst, 4) &
                " m, ground clearance " & Img (Lowest, 4) & " m");
   end Recover_Rod;

   procedure Bail_Grips is
      package C renames Castle.Caravan;
      package RD renames Castle.Rack_Delivery;
      package HT renames Castle.Hand_Tools;
      Site : constant RD.Site := ((1222.25, 1050.25, 16.25), (0.80, 0.60, 0.0));
      Y : constant Vec3 := Cross (Up, Site.X);
      Hook : constant Vec3 := RD.Set_Down (Site, C.Pail_1);
      Bail : constant Vec3 := RD.Pail_At (Site, C.Pail_1) + Up * C.Rack_Grip (C.Pail_1);
      R : Rig;
      Skin : Skin_Pixels;
      Worst : Float := 0.0;

      procedure Lift_Or_Lower (Feet : Vec3; Dom : Side; Lift : Boolean) is
         Heading : constant Float := Heading_Of (Bail - Feet, 0.0);
         Previous : Vec3;
      begin
         for K in 0 .. 20 loop
            declare
               P : Pose := Standing (R, Feet, Heading);
               F : Frames;
               Work : constant EQ.Hand_Work :=
                 (Kind => (if Lift then EQ.Take_Tool else EQ.Return_Tool), Which => EQ.Bucket,
                  Target => Bail, Progress => Float (K) / 20.0, others => <>);
               Grip : Vec3;
            begin
               HT.Reach (R, P, Dom, Work);
               Solve (R, P, F);
               Grip := HT.In_Hand (F, Heading, Dom, Work).O;
               if K = (if Lift then 11 else 20) then
                  Worst := Float'Max (Worst, Distance (Grip, Bail));
               end if;
               Check (Distance (F (Foot_L).O, P.Foot (Left)) < Tol and then
                      Distance (F (Foot_R).O, P.Foot (Right)) < Tol, "pail lift moved a boot");
               if not Lift or else K >= 11 then
                  Check (Grip.Z >= Bail.Z - Tol and then Distance (Grip, F (Shin_L).O) > 0.20
                         and then Distance (Grip, F (Shin_R).O) > 0.20, "pail in ground or knee");
               end if;
               Check (K = 0 or else Distance (Grip, Previous) < 0.18, "pail jumped");
               Previous := Grip;
            end;
         end loop;
      end Lift_Or_Lower;
   begin
      for I in 14 .. 19 loop
         declare
            G : Genome := Random_Genome (Castle.Hash.U64 (I));
         begin
            G.Height := Float (I) * 0.10;
            Build (G, (Job => Hunter, others => <>), R, Skin);
         end;
         --  Both faces and all three offsets in Rack_Crew.Approach.
         for Dom in Side loop
            for Behind in Boolean loop
               for D in -1 .. 1 loop
                  for Lift in Boolean loop
                     Lift_Or_Lower (Hook + Y * (if Behind then 0.62 else -0.62)
                                    + Site.X * (0.30 * Float (D)), Dom, Lift);
                  end loop;
               end loop;
            end loop;
         end loop;
      end loop;
      Check (Worst < Tol, "missed pail bail by " & Img (Worst, 4));
      Put_Line ("PASS pail lift and set down on both sides, largest miss " & Img (Worst, 4) & " m");
   end Bail_Grips;

   procedure Folded_Pails is
      package C renames Castle.Caravan;
      use type C.Rack_Load;
      package RD renames Castle.Rack_Delivery;
      package CP renames Castle.Props;
      Site : constant RD.Site := ((1222.25, 1050.25, 16.25), (0.80, 0.60, 0.0));
      X : constant Vec3 := Site.X;
      Y : constant Vec3 := Cross (Up, X);
      Base : constant Frame := (X, Y, Up, Site.Base);
      Angle : constant Float := Heading_Of (X, 0.0);
      Pails : array (RD.Pails) of Bounds;
      Crossing : array (RD.Pails) of Boolean := [others => False];
      Folded : array (RD.Pails) of Boolean := [others => False];
      function Meets (B : Bounds) return Boolean is
        (for some J in 0 .. CF.Box_Count - 1 => Clash (B, Span (J, Base)));

      --  At a tilt the top of a post can overhang a pail. Test on
      --  both sets of axes, including the sides of the moving post.
      function Meets_Rack (B : Bounds; F : Frame) return Boolean is
         Centre : constant Vec3 := (B.Lo + B.Hi) * 0.5;
         D : constant Vec3 := (B.Hi - B.Lo) * 0.5;
         P : constant Vec3 := Base.O + X * Centre.X + Y * Centre.Y + Up * Centre.Z - F.O;
         Mid : constant Vec3 := (Dot (P, X), Dot (P, F.Y), Dot (P, F.Z));
         function Radius (V : Vec3) return Float is (D.Y * abs Dot (Y, V) + D.Z * abs V.Z);
         Extent : constant Vec3 := (D.X, Radius (F.Y), Radius (F.Z));
      begin
         return (for some J in 0 .. CF.Box_Count - 1 =>
                   Clash (B, Span (J, Base)) and then Clash ((Mid - Extent, Mid + Extent), Span (J, F)));
      end Meets_Rack;

      procedure Follow_Rail (F : Frame; T : Float; Behind : Boolean) is
         Feet : constant Vec3 := Site.Base - X * 0.53 + Y * (if Behind then 0.765 else -0.475);
         Face : constant Float := (if Behind then -1.0 else 1.0);
      begin
         if T = 0.0 then
            Spawn (Feet, Right);
         end if;
         CS.Drive (1, Feet, CS.Stand, Site.Base);
         CS.Raise_Rack (1, F, T);
         CS.Update (1.0 / 60.0, Feet + Up * 3.0);
         CS.Submit;
         --  Fit_Rack takes the rail after the first reach, then
         --  slides both palms down to the joint before it separates.
         if T >= 0.08 then
            for Dom in Side loop
               declare
                  Hand : constant Vec3 := Palm (Dom) - F.O;
               begin
                  Check (abs (Dot (Hand, F.X) + 0.53 - Face * (if Dom = Right then 0.19 else -0.19)) < Tol
                         and then abs (Dot (Hand, F.Y) + Face * 0.065) < Tol
                         and then Dot (Hand, F.Z) in 0.32 - Tol .. 0.875 + Tol,
                         "lost the tilting rail");
               end;
            end loop;
         end if;
         if T = 0.5 then
            CS.Clear;
         end if;
      end Follow_Rail;
   begin
      for K in RD.Pails loop
         CF.Begin_Frame;
         Check (RD.Folded_At (Site, K) = RD.Pail_At (Site, K), "pail left its waiting place");
         CP.Put_Rack_Load (RD.Folded_At (Site, K), Angle, K);
         declare
            B : Bounds := Span (0, Base);
         begin
            for J in 1 .. CF.Box_Count - 1 loop
               declare
                  V : constant Bounds := Span (J, Base);
               begin
                  B.Lo := (Float'Min (B.Lo.X, V.Lo.X), Float'Min (B.Lo.Y, V.Lo.Y), Float'Min (B.Lo.Z, V.Lo.Z));
                  B.Hi := (Float'Max (B.Hi.X, V.Hi.X), Float'Max (B.Hi.Y, V.Hi.Y), Float'Max (B.Hi.Z, V.Hi.Z));
               end;
            end loop;
            Pails (K) := B;
            --  The rack base is two 25 cm columns from the centre
            --  of a storehouse wall, on either side of its frontage.
            Check (B.Lo.Y > -0.375 and then B.Hi.Y < -0.150, "between sill and wall");
            Check ((for all J in RD.Pails => J >= K or else not Clash (B, Pails (J))), "pails overlap");
         end;
      end loop;
      --  The nearest seat logs in the small camp, and the north
      --  three-place tent at the large square's working aisle.
      CF.Begin_Frame;
      CP.Put (CP.Seat, Site.Base + X * 1.55 + Y * 0.40, Angle);
      CP.Put (CP.Seat, Site.Base - X * 0.45 - Y * 1.60, Angle + 0.5 * Pi);
      CP.Put_Tent ((Y, X * (-1.0), Up, Site.Base + X * 2.63 - Y), 3.0 * Castle.Canvas.Spacing,
                   Castle.Canvas.Depth, 3, Cleared => False, Packed => 0);
      Check ((for all K in RD.Pails => not Meets (Pails (K))), "pail across seat or tent");
      --  The crew can work from either side. On the square the
      --  rods stay at the front even when the worker is behind.
      for At_Store in Boolean loop
         for Behind in Boolean loop
            for K in 0 .. 40 loop
               declare
                  F : constant Frame := RD.Hinge (Site, Float (K) / 80.0, Behind, At_Store);
               begin
                  if K = 0 then
                     Check (F = Base, "rack moved at the start of folding");
                  elsif K = 40 and then not At_Store and then not Behind then
                     Check (Distance (F.Z, Y) < Tol, "camp rack did not fold flat");
                  end if;
                  CF.Begin_Frame;
                  CP.Put_Tool_Rack (F, [others => 0]);
                  for I in Slot loop
                     Put_Stored (On_Sill (F, At_Store and Behind), I);
                  end loop;
                  if At_Store then
                     Check ((for all J in 0 .. CF.Box_Count - 1 =>
                               (if Behind then Span (J, Base).Lo.Y > -0.375 else Span (J, Base).Hi.Y < 0.375)),
                            "tilted frame or rod through store wall");
                  end if;
                  for J in RD.Pails loop
                     Crossing (J) := Crossing (J) or else Meets_Rack (Pails (J), F);
                  end loop;
                  Follow_Rail (F, Float (K) / 80.0, Behind);
               end;
            end loop;
         end loop;
      end loop;
      CF.Begin_Frame;
      for K in C.Outer_Posts .. C.Spoon_Bundle loop
         CP.Put_Rack_Load (RD.Folded_At (Site, K), Angle, K);
      end loop;
      for K in RD.Pails loop
         Folded (K) := Meets (Pails (K));
         Check (not (Crossing (K) or Folded (K)), K'Image & " in folding rack or packed loads");
      end loop;
      Put_Line ("PASS four waiting pails clear the folds, bundles, walls, seat logs and tent");
   end Folded_Pails;

   procedure Check_Packs is
      package C renames Castle.Caravan;
      package RD renames Castle.Rack_Delivery;
      package CP renames Castle.Props;
      Origin : constant Vec3 := (1222.25, 1050.25, 16.25);
      Inner : constant C.Rack_Load := C.Inner_Posts;
      Layer, Pieces, Handle_Layer : Natural;
      Profile : array (1 .. 2 * Max_Boxes) of Bounds;
      Free : Float := Float'Last;

      function Gap (P : Vec3; Box : Bounds) return Float is
         function Outside (A, L, H : Float) return Float is (Float'Max (0.0, Float'Max (L - A, A - H)));
      begin
         return Sqrt (Outside (P.X, Box.Lo.X, Box.Hi.X) ** 2 + Outside (P.Y, Box.Lo.Y, Box.Hi.Y) ** 2
                      + Outside (P.Z, Box.Lo.Z, Box.Hi.Z) ** 2);
      end Gap;

      function Near (A, B : Bounds) return Boolean is
        (Distance (A.Lo, B.Lo) < Tol and then Distance (A.Hi, B.Hi) < Tol);

      --  If a diagonal cart rope covers a section in projection,
      --  check separation in the rope's own frame too.
      function Across (J : Natural) return Frame is
         F : constant Frame := Joint (Pelvis, Natural (CF.Boxes (J).Bone_Index));
      begin
         return (Normalize (F.X), Normalize (F.Y), Normalize (F.Z), F.O);
      end Across;

      procedure Inspect (Base : Frame; Expected : Boolean := True; First : Natural := 0) is
         N : Natural := 0;
      begin
         for I in First .. CF.Box_Count - 1 loop
            if Natural (CF.Boxes (I).Layer) = Layer then
               N := N + 1;
               declare
                  B : constant Bounds := Span (I, Base);
               begin
                  Check (N <= Pieces and then Near (B, Profile (N)), "rod moved on bundle" & N'Image);
                  for J in First .. CF.Box_Count - 1 loop
                     if Natural (CF.Boxes (J).Layer) /= Layer and then Clash (B, Span (J, Base)) then
                        declare
                           F : constant Frame := Across (J);
                        begin
                           Check (not Clash (Span (I, F), Span (J, F)),
                                  "packed tackle" & N'Image & " crosses kit box" & J'Image);
                        end;
                     end if;
                  end loop;
               end;
            end if;
         end loop;
         Check (N = (if Expected then Pieces else 0), "missing or duplicate packed rods");
      end Inspect;

      procedure Transfer (Angle : Float; X, Y, Place : Vec3; Dom : Side) is
         Feet : constant Vec3 := Origin + X * 0.31 + Y * 0.87;
         Half : constant Float := C.Rack_Half_Width (Inner);
      begin
         Spawn (Feet, Dom);
         for K in 0 .. 60 loop
            CS.Drive (1, Feet, CS.Stand, Place, Log => True, Shoulder => True, Grip_Half => Half);
            CS.Work_With_Pack (1, Y * (-1.0), Place, Angle, Half, Float (K) / 60.0, False, Origin.Z, 0.16);
            CS.Update (1.0 / 60.0, Feet + Up * 3.0);
            CS.Submit;
            declare
               F : constant Frame := CS.Rail_Load (1);
               N : constant Natural := CF.Box_Count;
            begin
               CP.Put_Rack_Load (F.O, Heading_Of (F.X, Angle), Inner);
               Inspect (F, First => N);
               for Sd in Side loop
                  declare
                     D : constant Vec3 := Palm (Sd) - F.O;
                     P : constant Vec3 := (Dot (D, F.X), Dot (D, F.Y), D.Z);
                  begin
                     for J in 1 .. Pieces loop
                        Free := Float'Min (Free, Gap (P, Profile (J)));
                     end loop;
                  end;
               end loop;
            end;
         end loop;
         CS.Clear;
      end Transfer;
   begin
      CF.Begin_Frame;
      CP.Put_Stretched (CP.Shaft_Handle, (0.0, 0.0, 0.0), Up);
      Handle_Layer := Natural (CF.Boxes (0).Layer);
      CF.Begin_Frame;
      Put_Packed (((-1.0, 0.0, 0.0), (0.0, -1.0, 0.0), Up, (0.0, 0.0, 0.0)));
      Layer := Natural (CF.Boxes (0).Layer);
      Pieces := CF.Box_Count;
      Check (CF.Figure_Count = 2 and then Pieces in 2 .. Profile'Last, "two split rods");
      for J in 1 .. Pieces loop
         Profile (J) := Span (J - 1, (others => <>));
         for Sign in -1 .. 1 loop
            if Sign /= 0 then
               Check (Gap ((0.19 * Float (Sign), 0.0, C.Rack_Grip (Inner)), Profile (J)) > 0.08,
                      "rod under the lifting grip");
            end if;
         end loop;
      end loop;
      for K in Slot loop
         for B of Bone_List'(Pelvis, Chest) loop
            declare
               End_M : Float := 0.0;
            begin
               for J in 0 .. CF.Box_Count - 1 loop
                  if Natural (CF.Boxes (J).Bone_Index) = (K - 1) * CF.Bones_Each + Bone'Pos (B) then
                     declare
                        Box : CF.GPU_Box renames CF.Boxes (J);
                     begin
                        Check (abs (Float (Box.Lz) * Px - End_M) < Tol, "gap between packed cane and ferrule");
                        End_M := End_M + Float (Box.Sz) * Px;
                     end;
                  end if;
               end loop;
               Check (abs (2.0 * End_M - Rod_M) < Tol, "lost half a rod");
            end;
         end loop;
      end loop;
      --  Move_Freight takes whichever end of the bundle is
      --  nearer. The rods and corks exchange places exactly.
      CF.Begin_Frame;
      Put_Packed ((others => <>));
      for J in 1 .. Pieces loop
         if Natural (CF.Boxes (J - 1).Bone_Index) mod CF.Bones_Each /= Bone'Pos (Hand_L) then
            Check (Near (Span (J - 1, (others => <>)), Profile (1 + (J - 1 + Pieces / 2) mod Pieces)),
                   "rod shifts when picking up the other end");
         end if;
      end loop;
      for K in 0 .. 7 loop
         declare
            A : constant Float := 0.18 + Float (K) * Pi / 4.0;
            X : constant Vec3 := (Cos (A), Sin (A), 0.0);
            Y : constant Vec3 := Cross (Up, X);
            Site : constant RD.Site := (Origin, X);
            Load : constant Frame := (X, Y, Up, C.Rack_At (Origin, A, Inner));
            Cargo : C.Rack_Cargo := [others => True];
         begin
            for Secured in Boolean loop
               CF.Begin_Frame;
               CP.Put_Packs (Origin, A, False, True, Secured => Secured, Cargo => Cargo);
               Check ((for all J in 0 .. CF.Box_Count - 1 => Natural (CF.Boxes (J).Layer) /= Handle_Layer),
                      "second set of rods on kit cart");
               Inspect (Load);
            end loop;
            for J in C.Pail_1 .. Inner loop
               Cargo (J) := False;
               CF.Begin_Frame;
               CP.Put_Packs (Origin, A, False, True, Secured => False, Cargo => Cargo);
               Inspect (Load, Cargo (Inner));
            end loop;
            CF.Begin_Frame;
            for J in RD.Timber loop
               CP.Put_Rack_Load (RD.Set_Down (Site, J), A, J);
            end loop;
            Inspect ((X, Y, Up, RD.Set_Down (Site, Inner)));
            CF.Begin_Frame;
            for J in C.Rack_Load loop
               CP.Put_Rack_Load (RD.Folded_At (Site, J), A, J);
            end loop;
            Inspect ((X, Y, Up, RD.Folded_At (Site, Inner)));
            if K < 2 then
               for Dom in Side loop
                  Transfer (A, X, Y, Load.O, Dom);
               end loop;
            end if;
         end;
      end loop;
      Put_Line ("PASS packed sections on eight headings, nearest palm " & Img (Free, 4) & " m");
      Check (Free > 0.08, "hand in the packed rod");
   end Check_Packs;

   procedure Reach is
      R : Rig;
      Skin : Skin_Pixels;
      Base : constant Frame := (others => <>);
      Worst : Float := 0.0;
   begin
      for I in 1 .. 16 loop
         Build (Random_Genome (Castle.Hash.U64 (I)), (Job => Hunter, others => <>), R, Skin);
         for S in Side loop
            for K in Slot loop
               declare
                  G : constant Vec3 := Rack_Grip (Base, K);
                  Where : constant Vec3 := G - Base.Y * 0.28 - Up * 0.88 - Base.X * (if S = Right then 0.20 else -0.20);
                  P : Pose := Standing (R, Where, 0.5 * Pi);
                  F : Frames;
                  B : constant Bone := (if S = Right then Hand_R else Hand_L);
               begin
                  P.Reach (S) := True;
                  P.At_Palm := True;
                  P.Hand (S) := G;
                  Solve (R, P, F);
                  Worst := Float'Max (Worst, Distance (F (B).O - F (B).Z * Px, G));
               end;
            end loop;
            declare
               Target : constant Vec3 := (0.0, Banks.Hand_Ahead_M, Banks.Hand_M);
               P : Pose := Standing (R, (0.0, 0.0, 0.0), 0.5 * Pi);
               F : Frames;
               B : constant Bone := (if S = Right then Hand_R else Hand_L);
            begin
               P.Reach (S) := True;
               P.At_Palm := True;
               P.Hand (S) := Target;
               Solve (R, P, F);
               Worst := Float'Max (Worst, Distance (F (B).O - F (B).Z * Px, Target));
            end;
         end loop;
      end loop;
      Put_Line ("Largest palm error " & Img (Worst, 5));
      Check (Worst < Tol, "grip unreachable");
   end Reach;
   --  Angled and straight casts, then a short cast at the drop limit.
   procedure At_Water (Feet, Target : Vec3) is
      Forward : constant Vec3 := Normalize ((Target.X - Feet.X, Target.Y - Feet.Y, 0.0));
      Facing : constant Float := Heading_Of (Forward, 0.0);
      Palm : constant Vec3 := Feet + Up * Banks.Hand_M + Forward * Banks.Hand_Ahead_M;
      Last : Rod_Pose := Carry_Pose (Palm, Facing);
      Peak : Float := 0.0;
   begin
      CF.Begin_Frame;
      Put_Carried (Palm, Facing);
      Measured (Last, Palm);
      for K in 0 .. 2 * Steps loop
         declare
            T : constant Float := Float (Steps - abs (K - Steps)) / Float (Steps);
            P : constant Rod_Pose := Fishing_Pose (Palm, Target, Facing, T);
         begin
            CF.Begin_Frame;
            Put_Fishing (Palm, Target, Facing, T);
            Check (CF.Figure_Count = 1 and then CF.Box_Count <= Max_Boxes, "pole figure budget");
            Measured (P, Palm);
            Continuous (Last, P);
            Check (P.Float_At.Z >= Target.Z - Tol, "submerged cork");
            Check (Dot (P.Tip - Feet, Forward) <= Banks.Hand_Ahead_M + Banks.Rod_M + Tol,
                   "rod beyond the swept cells");
            Peak := Float'Max (Peak, Float'Max (P.Tip.Z, P.Float_At.Z + 0.078) - Feet.Z);
            if K = Steps then
               Check (P.Float_At = Target and then P.Float_Up = Up, "surveyed float");
               Check (abs (Distance (P.Butt, Palm) - Fishing_Grip_M) < Tol, "fishing grip");
            end if;
            Last := P;
         end;
      end loop;
      Check (Last = Carry_Pose (Palm, Facing) and then Peak <= Banks.Sweep_M, "retrieve or sweep");
      Put_Line ("PASS float at " & Img (Target.X, 2) & ", " & Img (Target.Y, 2) & ", "
                & Img (Target.Z, 3) & " peak " & Img (Peak, 3) & " m");
   end At_Water;

   --  The two original seed 1 hunters at the first stream. A
   --  common shoulder height put Isabel's grip inside her face.
   procedure Hunter_Clearance (Member : Positive; Held_At : Float) is
      package H renames Castle.Hash;
      G : constant Genome := Random_Genome (H.Derive (H.Derive (1, 7), H.U64 (1_000 + Member)), Elder => Member = 6);
      Off : constant Side := (if G.Hand = Right then Left else Right);
      Feet : constant Vec3 := (1231.75, 1003.75, 16.50);
      Target : constant Vec3 := (1231.75, 1001.75, 16.136);
      Hb : Box;
      Near_Hand, Near_Rod : Float := Float'Last;

      function Gap (P : Vec3; Face : Frame) return Float is
         D : constant Vec3 := P - Place (Face, Hb.Lo + Hb.Size * 0.5);
         function Outside (Axis : Vec3; Width : Float) return Float is
           (Float'Max (0.0, abs Dot (D, Axis) - 0.5 * Width * Px));
      begin
         return Sqrt (Outside (Face.X, Hb.Size.X) ** 2 + Outside (Face.Y, Hb.Size.Y) ** 2
                      + Outside (Face.Z, Hb.Size.Z) ** 2);
      end Gap;
   begin
      Floor_Z := Feet.Z;
      CS.Clear;
      Check (CS.Spawn_Driven (G, (Hunter, False, False), Feet, 0.0) = 1, "seed 1 hunter");
      Hb := CS.Rig_Of (1).Boxes (3);
      Check (Hb.On = Head, "expected head box");
      for K in 0 .. 100 loop
         declare
            T : constant Float := Float (K) / 100.0;
            Fish : constant Boolean := T >= CS.Catch_Hooked;
         begin
            CS.Drive (1, Feet, CS.Stand, Target,
                      Tools => (True, [EQ.Bow => True, others => False], EQ.At_Rest));
            CS.Work_Rod (1, (if K = 0 then CS.Hold_Line else CS.Retrieve_Line), T, Target, Has_Catch => True);
            CS.Update (1.0 / 60.0, Feet + (2.0, 3.0, 2.0));
            CS.Submit;
            declare
               B : constant Natural := CF.Bone_Count - (1 + Boolean'Pos (Fish)) * CF.Bones_Each;
               Shaft : constant Frame := Joint (Pelvis, B);
               Cork : constant Vec3 := Joint (Chest, B).O;
               Tip : constant Vec3 := Shaft.O + Shaft.Z * Rod_M;
               Face : constant Frame := CS.Frames_Of (1) (Head);
               Grip : constant Vec3 := Palm (G.Hand);
            begin
               Near_Hand := Float'Min (Near_Hand, Float'Min (Gap (Grip, Face), Gap (Palm (Off), Face)));
               for J in 0 .. 24 loop
                  Near_Rod := Float'Min (Near_Rod, Gap (Shaft.O + Shaft.Z * (0.02 * Float (J)), Face));
               end loop;
               Check (Tip.Z - Feet.Z in 0.40 .. Banks.Sweep_M and then
                      Feet.Y - Tip.Y <= Banks.Rod_M + Banks.Hand_Ahead_M + Tol, "tip outside survey");
               if K = 0 then
                  Check (Cork = Target and then abs (Grip.Z - Feet.Z - Held_At) < Tol and then
                         Distance (Shaft.O + Shaft.Z * Fishing_Grip_M, Grip) < Tol, "missed float or binding");
               elsif Fish then
                  Check (Distance (Joint (Upper_Arm_L, B + CF.Bones_Each).O,
                                   (if T < 0.55 then Cork else Palm (Off))) < Tol, "string handover");
               end if;
            end;
         end;
      end loop;
      Check (Near_Hand > 0.10 and then Near_Rod > 0.035, "hand or cane at the face");
      Put_Line ("PASS hunter" & Member'Image & " head clearance, hand " & Img (Near_Hand, 4)
                & " m, pole " & Img (Near_Rod, 4) & " m");
      CS.Clear;
   end Hunter_Clearance;

   --  Follow the actual batches from both the first paused frame
   --  and a hunter who has just been aiming a bow.
   procedure Land_Catch (Feet, Target : Vec3; Dom : Side) is
      Off : constant Side := (if Dom = Left then Right else Left);
      Forward : constant Vec3 := Normalize ((Target.X - Feet.X, Target.Y - Feet.Y, 0.0));
      Facing : constant Float := Heading_Of (Forward, 0.0);
      Before : Natural;
      At_Store : constant Vec3 := Feet - Forward * 2.0;
      Offer : constant Vec3 := At_Store - Forward * 0.47 + Up * 1.05;
      Last : Rod_Pose;
      First : Boolean := True;
      procedure Read_Rod (Loaded : Boolean; Settled : Boolean := False; On_Line : Boolean := False;
                          Turning : Boolean := False) is
         N : constant Natural := 1 + Boolean'Pos (Loaded);
         B : constant Natural := CF.Bone_Count - N * CF.Bones_Each;
         Shaft : constant Frame := Joint (Pelvis, B);
         Cork : constant Frame := Joint (Chest, B);
         P : constant Rod_Pose := (Shaft.O, Palm (Dom), Shaft.O + Shaft.Z * Rod_M, Cork.O, Shaft.X, Cork.Z, 0.0);
         H : constant Vec3 := P.Grip - P.Butt;
      begin
         Check (CF.Figure_Count = Before + N, "catch or rod count");
         Check (Distance (H, Shaft.Z * Dot (H, Shaft.Z)) < Tol
                and then Dot (H, Shaft.Z) in Fishing_Grip_M - Tol .. Balance_M + Tol, "rod out of hand");
         if Settled then
            Check (P.Float_At = Target and then Distance (P.Grip, Feet + Up * Banks.Hand_M
                   + Forward * Banks.Hand_Ahead_M) < Tol, "missed bank pose");
            Check (abs (Unwrap (CS.Heading (1), Facing) - Facing) < 0.01, "facing away from water");
         end if;
         if Loaded then
            for Cord of Bone_List'(Upper_Arm_L, Upper_Arm_R) loop
               Check (Distance (Joint (Cord, B + CF.Bones_Each).O,
                     (if On_Line then P.Float_At else Palm (Off))) < Tol, "loose fish string");
            end loop;
         end if;
         if Turning then
            --  A half turn on the way home, still at 60 frames/s.
            Check (Distance (Last.Tip, P.Tip) < 0.22 and then Distance (Last.Butt, P.Butt) < 0.22
                   and then abs (Unwrap (Heading_Of (Shaft.Z, 0.0), CS.Heading (1)) - CS.Heading (1)) < 0.001,
                   "jump while turning with the pole");
         elsif not First then
            Continuous (Last, P);
         end if;
         Last := P;
         First := False;
      end Read_Rod;
   begin
      Spawn (Feet, Dom);
      Frame_At (Feet, CS.Hold_Line, 0.5, Target => Target, Paused => True);
      Before := CF.Figure_Count - 1;
      Read_Rod (False, Settled => True);
      for K in 0 .. Steps loop
         Frame_At (Feet, CS.Retrieve_Line, Float (K) / Float (Steps), Target => Target);
         Read_Rod (False);
      end loop;
      Frame_At (Feet, CS.No_Fishing, 0.0);
      Check (CF.Figure_Count = Before and then not CS.Posed (1).At_Palm, "stale fishing pose");
      for K in 1 .. 60 loop
         Frame_At (Feet, CS.No_Fishing, 0.0, Target => Target, Motion => CS.Aim);
      end loop;
      First := True;
      for K in 0 .. Steps loop
         Frame_At (Feet, CS.Cast_Line, Float (K) / Float (Steps), Target => Target);
         Read_Rod (False, Settled => K = Steps);
         Check (Last.Tip.Z - Feet.Z <= Banks.Sweep_M, "tip outside surveyed clearance");
      end loop;
      for K in 0 .. Steps loop
         declare
            T : constant Float := Float (K) / Float (Steps);
         begin
            Frame_At (Feet, CS.Retrieve_Line, T, True, Target);
            Read_Rod (T >= CS.Catch_Hooked, On_Line => T < 0.55);
         end;
      end loop;
      Frame_At (Feet, CS.Carry_Rod, 0.0, True);
      Read_Rod (True);
      for K in 1 .. 100 loop
         Frame_At (Feet - Forward * (Float (K) * 0.02), CS.Carry_Rod, 0.0, True, Motion => CS.Walk);
         Read_Rod (True, Turning => True);
      end loop;
      Check (Dot (Last.Tip - Last.Butt, Forward) < -1.42, "pole did not turn with worker");
      for K in 0 .. 100 loop
         declare
            T : constant Float := Float (K) / 100.0;
         begin
            Frame_At (At_Store, CS.Give_Catch, T, Target => Offer);
            Read_Rod (T < CS.Catch_Transfer);
            if T = CS.Catch_Transfer then
               Check (Distance (Palm (Off), Offer) < Tol, "missed store transfer");
            end if;
         end;
      end loop;
      Frame_At (At_Store, CS.Carry_Rod, 0.0);
      Read_Rod (False);
      CS.Restyle (1, (Gatherer, False, False));
      Frame_At (At_Store, CS.No_Fishing, 0.0);
      Before := CF.Figure_Count;
      Frame_At (At_Store, CS.Carry_Rod, 0.0);
      Read_Rod (False);
      Frame_At (At_Store, CS.Carry_Rod, 0.0, True, Log => True);
      Check (CF.Figure_Count = Before and then not CS.Posed (1).At_Palm, "conflicting shoulder load");
      Spawn (Feet, Dom, Child => True);
      Frame_At (Feet, CS.No_Fishing, 0.0);
      Before := CF.Figure_Count;
      Frame_At (Feet, CS.Carry_Rod, 0.0, True);
      Check (CF.Figure_Count = Before and then not CS.Posed (1).At_Palm, "child with fishing tackle");
      CS.Clear;
      Put_Line ("PASS " & Dom'Image & " hand, empty and loaded retrieve, walk, store and release");
   end Land_Catch;

   procedure Catch_And_Budget is
      At_Hand : constant Vec3 := (1231.75, 1003.75, 16.87);
      Heading : constant := 0.42;
      Before : constant Natural := CF.Looks_Used;
      Prev : Vec3;
      Bottom : Float := At_Hand.Z;
   begin
      for K in 0 .. 2 * Steps loop
         CF.Begin_Frame;
         Put_Catch (At_Hand, Heading, 0.18 * Sin (Float (K) / Float (Steps) * Pi));
         Check (CF.Figure_Count = 1 and then CF.Box_Count in 20 .. Max_Boxes, "catch figure budget");
         for I in 0 .. CF.Box_Count - 1 loop
            Bottom := Float'Min (Bottom, Span (I, (others => <>)).Lo.Z);
         end loop;
         for I in Slot loop
            declare
               Cord : constant Frame := Joint (if I = 1 then Upper_Arm_L else Upper_Arm_R);
               Fish : constant Frame := Joint (if I = 1 then Pelvis else Chest);
            begin
               Check (Distance (Cord.O, At_Hand) < Tol and then Distance (Cord.O + Cord.Z, Fish.O) < Tol,
                      "catch off its string");
               --  The store's fish start their fall where these hang still:
               --  nose at the cord, the middle half a length below it.
               if K mod Steps = 0 then
                  declare
                     Hung : constant Frame := On_String (At_Hand, Heading, I);
                  begin
                     Check (Distance (Hung.O + Hung.Z * 0.16, Fish.O) < Tol
                            and then Distance (Hung.X, Fish.X * (-0.875)) < Tol
                            and then Distance (Hung.Z, Fish.Z * 0.875) < Tol,
                            "a stored fish starts away from the string");
                  end;
               end if;
               if I = 1 then
                  if K > 0 then
                     Check (Distance (Fish.O, Prev) < 0.001, "catch swing");
                  end if;
                  Prev := Fish.O;
               else
                  Check (Distance (Fish.O, Prev) >= 0.12, "fish piled together");
               end if;
            end;
         end loop;
         Put_Carried (At_Hand + (0.50, 0.0, 0.0), Heading);
         Check (CF.Figure_Count = 2 and then CF.Box_Count <= 2 * Max_Boxes and then CF.Looks_Used = Before + 2,
                "unbounded looks or figures");
      end loop;
      Check (Bottom in 16.35 .. 16.50, "catch height");
      Put_Line ("PASS two looks and two figures for a pole and a string of two fish"
                & CF.Box_Count'Image & " boxes, clearance " & Img (Bottom - 16.25, 3) & " m");
   end Catch_And_Budget;

   --  A stream caller asks for no count. The lips, the sizes and the way
   --  in from the water are those the pair had before there was a lake.
   procedure Stream_As_Before is
      Palm : constant Vec3 := (8.0, 4.0, 2.0);
      Main : constant Vec3 := (8.0, 3.5, 2.0);
      Float_On : constant Vec3 := (12.0, 4.0, 1.0);
      Fish, Smaller : Frame;
   begin
      CF.Begin_Frame;
      Put_Catch (Palm, 0.0);
      Fish := Joint (Pelvis);
      Smaller := Joint (Chest);
      Check (CF.Box_Count = 28 and then Distance (Fish.O, Palm + (-0.016, 0.062, -0.135)) < 0.0001
             and then Distance (Smaller.O, Palm + (0.016, -0.062, -0.181)) < 0.0001,
             "the stream's pair has moved");
      Check (Distance (Fish.X, (-0.31457, -0.94924, 0.0)) < 0.0001 and then abs (Fish.Z.Z - 1.0) < 0.0001
             and then Distance (Smaller.X, (0.27996, -0.84482, 0.0)) < 0.0001
             and then abs (Smaller.Z.Z - 0.89) < 0.0001, "the stream's pair has turned or grown");
      for Hooked in Boolean loop
         CF.Begin_Frame;
         Put_Landing (Main, Palm, Float_On, 0.0, 0.5 * Catch_In_Palm, Hooked);
         Check (CF.Figure_Count = 1 + Boolean'Pos (Hooked) and then CF.Bone_Count = CF.Figure_Count * CF.Bones_Each
                and then Distance (Joint (Chest).O, (10.0, 4.0, 1.655)) < 0.0001,
                "the stream's landing has changed");
      end loop;
      Put_Line ("PASS a stream catch hangs and lands as before");
   end Stream_As_Before;

   ------------------------------------------------------- five lake fish

   package HF renames Castle.Hut_Fittings;
   Fish_N : constant := 14;     --  boxes of one fish with its cord

   function Lake_Hut return Castle.Fisher_Huts.Plan is
      package LS renames Castle.Fishing_Banks.Lake_Shores;
      Site : LS.Site;
   begin
      Site.Result := LS.Suitable;
      --  Here the rod's rest is the nearest to the wall it can be.
      Site.Centre := (1802.25, 798.0, 21.0);
      Site.U := (1.0, 0.0, 0.0);
      Site.V := (0.0, 1.0, 0.0);
      Site.Landing := Site.Centre - Site.V * 4.0;
      return Castle.Fisher_Huts.Design (Site);
   end Lake_Hut;

   --  Fish N of a line whose bones begin at First, or its cord.
   function Lake_Joint (N : Line_Place; First : Natural; Cord : Boolean := False) return Frame is
      Base : constant Natural := First + ((N - 1) / 2) * CF.Bones_Each;
   begin
      if N mod 2 = 1 then
         return Joint ((if Cord then Upper_Arm_L else Pelvis), Base);
      end if;
      return Joint ((if Cord then Upper_Arm_R else Chest), Base);
   end Lake_Joint;

   type Line_Part is record
      Fish : Line_Place;
      Cord : Boolean;
   end record;

   --  What box J is on a line whose bones begin at First.
   function Part_Of (J, First : Natural) return Line_Part is
      B : constant Natural := Natural (CF.Boxes (J).Bone_Index) - First;
      On : constant Bone := Bone'Val (B mod CF.Bones_Each);
      Second : constant Boolean := On in Chest | Upper_Arm_R | Thigh_L | Thigh_R;
   begin
      return (Fish => 2 * (B / CF.Bones_Each) + 1 + Boolean'Pos (Second),
              Cord => On in Upper_Arm_L | Upper_Arm_R);
   end Part_Of;

   function Join (A, B : Bounds) return Bounds is
     ((Float'Min (A.Lo.X, B.Lo.X), Float'Min (A.Lo.Y, B.Lo.Y), Float'Min (A.Lo.Z, B.Lo.Z)),
      (Float'Max (A.Hi.X, B.Hi.X), Float'Max (A.Hi.Y, B.Hi.Y), Float'Max (A.Hi.Z, B.Hi.Z)));
   Nothing : constant Bounds := ((others => Float'Last), (others => Float'First));

   --  A drawn box, or one of a rig, by its middle, half of each edge and
   --  how far its corners are from the middle.
   type Edges is array (1 .. 3) of Vec3;
   type Solid is record
      Mid    : Vec3;
      Half   : Edges;
      Corner : Float := 0.0;
   end record;
   type Solids is array (Natural range <>) of Solid;

   function Solid_Of (F : Frame; Lo, Size : Vec3) return Solid is
      Half : constant Edges := [F.X * (0.5 * Px * Size.X), F.Y * (0.5 * Px * Size.Y), F.Z * (0.5 * Px * Size.Z)];
   begin
      return (Mid => Place (F, Lo + Size * 0.5), Half => Half,
              Corner => Sqrt (Dot (Half (1), Half (1)) + Dot (Half (2), Half (2)) + Dot (Half (3), Half (3))));
   end Solid_Of;

   function Drawn (J : Natural) return Solid is
      B : CF.GPU_Box renames CF.Boxes (J);
   begin
      return Solid_Of (Joint (Pelvis, Natural (B.Bone_Index)), (Float (B.Lx), Float (B.Ly), Float (B.Lz)),
                       (Float (B.Sx), Float (B.Sy), Float (B.Sz)));
   end Drawn;

   --  The gap between two boxes across whichever of their faces or pair
   --  of edges parts them best. Nought or less where they meet. Once it
   --  is known to be wide, the first such figure will do.
   function Apart (A, B : Solid; Wide : Float := 0.05) return Float is
      D : constant Vec3 := B.Mid - A.Mid;
      function Across (Axis : Vec3) return Float is
         Length : constant Float := Sqrt (Dot (Axis, Axis));
         Taken : Float := 0.0;
      begin
         if Length < 1.0E-9 then
            return Float'First;       --  two parallel edges
         end if;
         for K in Edges'Range loop
            Taken := Taken + abs Dot (A.Half (K), Axis) + abs Dot (B.Half (K), Axis);
         end loop;
         return (abs Dot (D, Axis) - Taken) / Length;
      end Across;
      Best : Float := Sqrt (Dot (D, D)) - A.Corner - B.Corner;
   begin
      if Best < Wide then
         for I in Edges'Range loop
            Best := Float'Max (Best, Float'Max (Across (A.Half (I)), Across (B.Half (I))));
         end loop;
      end if;
      if Best < Wide then
         for I in Edges'Range loop
            for K in Edges'Range loop
               Best := Float'Max (Best, Across (Cross (A.Half (I), B.Half (K))));
            end loop;
         end loop;
      end if;
      return Best;
   end Apart;

   --  Whether the way D from P goes through the box.
   function Hides (S : Solid; P, D : Vec3) return Boolean is
      Enter : Float := 0.0;
      Leave : Float := 1.0;
   begin
      for E of S.Half loop
         declare
            Unit : constant Float := Dot (E, E);
            At_P : constant Float := Dot (P - S.Mid, E) / Unit;     --  in half edges
            Rate : constant Float := Dot (D, E) / Unit;
         begin
            if abs Rate < 1.0E-6 then
               if abs At_P > 1.0 then
                  return False;
               end if;
            else
               Enter := Float'Max (Enter, (-1.0 - At_P * Float'Copy_Sign (1.0, Rate)) / abs Rate);
               Leave := Float'Min (Leave, (1.0 - At_P * Float'Copy_Sign (1.0, Rate)) / abs Rate);
               if Enter > Leave then
                  return False;
               end if;
            end if;
         end;
      end loop;
      return True;
   end Hides;

   --  The line by itself, for either hand and any count.
   procedure Lake_Line is
      At_Hand : constant Vec3 := (1802.5, 797.25, 21.75);
      Heading : constant := 0.42;
      Looks : constant Natural := CF.Looks_Used;
      Hut : constant Castle.Fisher_Huts.Plan := Lake_Hut;
      type Lengths is array (Line_Place) of Vec3;
      On_Line : Lengths;
      Near_Fish, Near_Cord : Float := Float'Last;

      --  How long, deep and thick a fish is along its own axes.
      function Measure (N : Line_Place; Hooked : Boolean) return Vec3 is
         Own : constant Frame := (if Hooked then Joint (Pelvis, CF.Bone_Count - N) else Lake_Joint (N, 0));
         Axes : constant Frame := (Normalize (Own.X), Normalize (Own.Y), Normalize (Own.Z), Own.O);
         B : Bounds := Nothing;
      begin
         for J in 0 .. CF.Box_Count - 1 loop
            if (if Hooked then Natural (CF.Boxes (J).Bone_Index) = CF.Bone_Count - N
                else Part_Of (J, 0) = Line_Part'(N, False))
            then
               B := Join (B, Span (J, Axes));
            end if;
         end loop;
         return B.Hi - B.Lo;
      end Measure;

      procedure Hang (Dom : Side; Count : Line_Count; Swing : Float) is
         Forward : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
         Aside : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0) * (if Dom = Right then -1.0 else 1.0);
         Line : constant Frame := (Forward * Cos (Swing) + Up * Sin (Swing), Aside,
                                   Up * Cos (Swing) - Forward * Sin (Swing), At_Hand);
         Fish : array (Line_Place) of Bounds := [others => Nothing];

         --  The widest of the three gaps between two whole fish.
         function Room (A, B : Bounds) return Float is
           (Float'Max (Float'Max (A.Lo.X - B.Hi.X, B.Lo.X - A.Hi.X),
                       Float'Max (Float'Max (A.Lo.Y - B.Hi.Y, B.Lo.Y - A.Hi.Y),
                                  Float'Max (A.Lo.Z - B.Hi.Z, B.Lo.Z - A.Hi.Z))));
      begin
         CF.Begin_Frame;
         Put_Lake_Catch (At_Hand, Heading, Dom = Right, Count, Swing);
         Check (CF.Figure_Count = (Count + 1) / 2 and then CF.Box_Count = Fish_N * Count,
                "lake catch of" & Count'Image);
         for J in 0 .. CF.Box_Count - 1 loop
            declare
               Part : constant Line_Part := Part_Of (J, 0);
            begin
               if not Part.Cord then
                  Fish (Part.Fish) := Join (Fish (Part.Fish), Span (J, Line));
               end if;
               for K in 0 .. J - 1 loop
                  if Part_Of (K, 0).Fish /= Part.Fish and then Part_Of (K, 0).Cord /= Part.Cord then
                     Near_Cord := Float'Min (Near_Cord, Apart (Drawn (J), Drawn (K)));
                  end if;
               end loop;
            end;
         end loop;
         for N in 1 .. Count loop
            declare
               Hung : constant Frame := Lake_Joint (N, 0);
               Cord : constant Frame := Lake_Joint (N, 0, Cord => True);
               Alone : constant Frame := On_Lake_Line (At_Hand, Heading, Dom = Right, N, Swing);
            begin
               --  The same place whatever the count.
               Check (Distance (Hung.O, Alone.O) < Tol and then Distance (Hung.X, Alone.X) < Tol
                      and then Distance (Hung.Z, Alone.Z) < Tol, "lake fish" & N'Image & " out of place");
               Check (Distance (Cord.O, At_Hand) < Tol and then Distance (Cord.O + Cord.Z, Hung.O) < Tol,
                      "lake fish" & N'Image & " off its cord");
               --  Within half a door, clear of the hand above and short
               --  enough for the smallest worker.
               Check (Fish (N).Lo.X > -0.160 and then Fish (N).Hi.X < 0.172
                      and then Fish (N).Lo.Y > -0.067 and then Fish (N).Hi.Y < 0.067
                      and then Fish (N).Lo.Z > -0.470 and then Fish (N).Hi.Z < -0.110,
                      "lake fish" & N'Image & " sticks out");
               for M in 1 .. N - 1 loop
                  Near_Fish := Float'Min (Near_Fish, Room (Fish (M), Fish (N)));
               end loop;
            end;
         end loop;
      end Hang;
   begin
      CF.Begin_Frame;
      Put_Lake_Catch (At_Hand, Heading, True, 0);
      Check (CF.Figure_Count = 0 and then CF.Looks_Used = Looks, "fish on an empty line");
      for Dom in Side loop
         for Count in Line_Count loop
            for K in -1 .. 1 loop
               Hang (Dom, Count, 0.12 * Float (K));
            end loop;
         end loop;
         Check (On_Lake_Line (At_Hand, Heading, Dom = Right, 3, 0.9)
                = On_Lake_Line (At_Hand, Heading, Dom = Right, 3, 0.12), "lake line swings too far");
      end loop;
      Check (CF.Looks_Used = Looks + 1, "one more look for the odd fish");
      --  3 mm by design, less what a Float loses at 1800 m.
      Check (Near_Fish > 0.0015, "lake fish touch, gap " & Img (Near_Fish, 4));
      Check (Near_Cord > 0.005, "a cord crosses a lake fish, gap " & Img (Near_Cord, 4));

      --  All of a catch or none of it.
      CF.Begin_Frame;
      CF.Figure_Count := CF.Max_Figures - 2;
      Put_Lake_Catch (At_Hand, Heading, True, 5);
      Check (CF.Box_Count = 0 and then CF.Figure_Count = CF.Max_Figures - 2, "part of a lake catch");
      CF.Figure_Count := CF.Max_Figures - 3;
      Put_Lake_Catch (At_Hand, Heading, True, 5);
      Check (CF.Box_Count = 5 * Fish_N and then CF.Figure_Count = CF.Max_Figures, "room for a lake catch");

      --  Fish N of the line can go to hook 6 - N as it is.
      CF.Begin_Frame;
      Put_Lake_Catch (At_Hand, Heading, True, Line_Count'Last);
      for N in Line_Place loop
         On_Line (N) := Measure (N, Hooked => False);
      end loop;
      CF.Begin_Frame;
      HF.Put (Hut, Rack => True, Fish => HF.Hang_Count'Last);
      for N in Line_Place loop
         declare
            Hook : constant HF.Hook_Id := HF.Hook_Id'Last + 1 - N;
            Hung : constant Frame := Joint (Pelvis, CF.Bone_Count - N);
            Off : constant Vec3 := Measure (N, Hooked => True) - On_Line (N);
         begin
            Check (Distance (Hung.O, HF.Hook (Hut, Hook)) < Tol, "wrong hook" & Hook'Image);
            Check (abs (Distance (Hung.Z, (0.0, 0.0, 0.0))
                        - Distance (On_Lake_Line (At_Hand, 0.0, True, N).Z, (0.0, 0.0, 0.0))) < Tol,
                   "lake fish" & N'Image & " changes size on its hook");
            Check (abs Off.X < 0.020 and then abs Off.Y < 0.003 and then abs Off.Z < 0.010,
                   "lake fish" & N'Image & " is another shape on its hook");
         end;
      end loop;
      Put_Line ("PASS a line of up to five lake fish in either hand, fish " & Img (Near_Fish, 4) & " m apart, cords "
                & Img (Near_Cord, 4) & " m clear, sizes as on the hooks");
   end Lake_Line;

   --  What five fish on the line must stay clear of, each with the least
   --  that will do. By_Head is for the arm that has them, By_Sight for how
   --  much of a fish shows, By_Jump for how far one moves in a frame and
   --  By_Stride for what a steady walk loses to them.
   type Thing is (By_Arms, By_Trunk, By_Legs, By_Gear, By_Wall, By_Ground, By_Head, By_Sight, By_Jump, By_Stride);
   Enough : constant array (Thing) of Float :=
     [By_Ground => 0.19, By_Head | By_Sight | By_Jump | By_Stride => 0.0, others => 0.010];
   type Closest is record
      Gap   : Float := Float'Last;
      Where : Castle.Text.Line;
   end record;
   type Closest_List is array (Thing, Boolean) of Closest;     --  and whether the feet are catching up

   function From_Head (R : Rig; F : Frames; K : Positive; Wide : Float) return Float is
      --  The head as it is drawn: smaller than its box and higher on
      --  the neck, narrower towards the jaw and rounded.
      Skull : Box renames R.Boxes (3);
      Soft : constant Float := Rounding (Skull);
      Inset : constant Vec3 :=
        (Soft + 0.25 * Skull.Taper * Skull.Size.X, Soft + 0.25 * Skull.Taper * Skull.Size.Y, Soft);
      Core : constant Solid :=
        Solid_Of ((F (Head).X * Head_Scale, F (Head).Y * Head_Scale, F (Head).Z * Head_Scale,
                   F (Head).O + F (Chest).Z * Neck_Rise), Skull.Lo + Inset, Skull.Size - Inset * 2.0);

      B : Box renames R.Boxes (K);
      Edge : constant Float := Rounding (B);
      Limb : constant Solid :=
        Solid_Of (F (B.On), B.Lo + (Edge, Edge, Edge), B.Size - (Edge, Edge, Edge) * 2.0);
   begin
      return Apart (Core, Limb, Wide => Wide + (Soft * Head_Scale + Edge) * Px) - (Soft * Head_Scale + Edge) * Px;
   end From_Head;

   --  Use the same driven motion and hook transform as the game.
   --  Both stances pass close to the head as the elbow folds up.
   procedure At_Hooks (G : Genome; Hut : Castle.Fisher_Huts.Plan; Nearest : in out Closest) is
      package FH renames Castle.Fisher_Huts;
      Facing : constant Float := Heading_Of (Hut.V, 0.0);
      R : Rig;
      F : Frames;
   begin
      for I in FH.Hook_Id loop
         declare
            Feet : constant Vec3 := FH.At_Rail (Hut, I);
            Point : constant Vec3 := FH.Hook (Hut, I);
         begin
            Floor_Z := Feet.Z;
            CS.Clear;
            Check (CS.Spawn_Driven (G, (Idle, False, False), Feet, Facing) = 1, "at the hooks");
            R := CS.Rig_Of (1);
            for J in 0 .. 32 loop
               CS.Drive (1, Feet, CS.Stand, Point);
               CS.Work_Rod (1, CS.Give_Catch, Float (J) / 32.0, Point, FH.On_Hook (Hut, I),
                            Lake_Fish => FH.Hook_Id'Last + 1 - I);
               CS.Update (1.0 / 60.0, Feet + (2.0, 3.0, 2.0));
               Solve (R, CS.Posed (1), F);
               for K in 1 .. R.Count loop
                  if R.Boxes (K).On in Upper_Arm_L .. Hand_R then
                     declare
                        Gap : constant Float := From_Head (R, F, K, Nearest.Gap);
                     begin
                        if Gap < Nearest.Gap then
                           Nearest := (Gap, To_Line (R.Boxes (K).On'Image & " at hook" & I'Image & " phase"
                             & J'Image & " of 32, " & G.Hand'Image & " hand, " & G.Sex'Image & " " & Img (G.Height, 2)));
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
         end;
      end loop;
   end At_Hooks;

   --  Start with the ordinary rod pose. Add the line once here to
   --  measure its effect on the worker, including the hand that
   --  carries the fish and the legs below them.
   procedure Lake_Catch (Adult : Genome; Feet, Target : Vec3; Hut : Castle.Fisher_Huts.Plan;
                         Room : in out Closest_List) is
      use type CS.Fishing_Work;
      --  The inner face of the hut's walls, from the middle.
      Wall : constant := Castle.Fishing_Banks.Lake_Shores.Hut_M * 0.5 - 0.25;
      Dom : constant Side := Adult.Hand;
      Off : constant Side := (if Dom = Left then Right else Left);
      Forward : constant Vec3 := Normalize ((Target.X - Feet.X, Target.Y - Feet.Y, 0.0));
      Facing : constant Float := Heading_Of (Forward, 0.0);
      Rest : constant Frame := Castle.Fisher_Huts.Rod_Frame (Hut, 1);
      At_Rest : constant Vec3 := Castle.Fisher_Huts.Rod_Feet (Hut, Dom = Right);
      Five : constant Line_Count := Line_Count'Last;
      R : Rig;
      Lips : array (Line_Place) of Vec3;      --  in the last frame, as the worker has them,
      Follows : Boolean := False;             --  if there was one
      Now : Vec3 := Feet;
      Way : Float := Facing;
      Turned : Float := 0.0;                  --  the last turn (radians), nought for a start from standing
      Since : Natural := 0;                   --  and the frames from it
      Unsteady : Boolean := False;            --  so few that the feet are still catching up
      Speed : Float := 0.0;                   --  on the way to a place (m/s)
      Cue : CS.Fishing_Work := CS.Carry_Rod;  --  what a walk is shown as
      Indoors : Boolean := False;             --  in the hut, or on the way in
      Moment : Castle.Text.Line;              --  what is going on, and who it is

      --  Corners of a route, radians and metres a second. A worker takes
      --  them without slowing down, on a path at 2.35 m/s.
      type Corner is record
         Turn, Pace : Float;
      end record;
      Corners : constant array (Positive range <>) of Corner :=
        [(Pi - 0.1, 1.2), (0.25 * Pi, 2.35), (0.5 * Pi, 2.35), (0.75 * Pi, 2.35), (Pi - 0.1, 2.35)];

      --  Keep the least room there has been, and when that was.
      procedure Note (By : Thing; Gap : Float; What : String) is
         Least : Closest renames Room (By, Unsteady);
      begin
         if Gap < Least.Gap then
            Least := (Gap, To_Line (What & ", " & Str (Moment)));
         end if;
      end Note;

      procedure Arrive (Where : Vec3; Heading : Float) is
      begin
         Floor_Z := Where.Z;
         CS.Clear;
         Check (CS.Spawn_Driven (Adult, (Idle, False, False), Where, Heading) = 1, "lake angler");
         R := CS.Rig_Of (1);
         Follows := False;
         Now := Where;
         Way := Heading;
         Since := 91;
         Speed := 0.0;
      end Arrive;

      --  Each fish from the off side and above, as the camera has it.
      --  A few of fifteen points down its middle must be in the open.
      procedure Seen (P : Pose; Flesh, Gear, Line : Solids; First_Bone, First_Box : Natural) is
         Ahead : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
         Aside : constant Vec3 := Cross (Up, Ahead) * (if Dom = Right then 1.0 else -1.0);
         Depth : constant array (1 .. 5) of Float := [0.03, 0.08, 0.13, 0.18, 0.25];
      begin
         for N in Line_Place loop
            for Round in -1 .. 1 loop
               declare
                  A : constant Float := 0.6 * Float (Round);
                  Eye : constant Vec3 := ((Aside * Cos (A) + Ahead * Sin (A)) * Cos (0.62) + Up * Sin (0.62)) * 3.0;
                  Fish : constant Frame := Lake_Joint (N, First_Bone);
                  Open : Natural := 0;
               begin
                  for Down of Depth loop
                     for Side_Step in -1 .. 1 loop
                        declare
                           Point : constant Vec3 := Fish.O - Fish.Z * Down + Fish.X * (0.02 * Float (Side_Step));
                        begin
                           if (for all S of Flesh => not Hides (S, Point, Eye))
                             and then (for all S of Gear => not Hides (S, Point, Eye))
                             and then (for all J in Line'Range =>
                                         Part_Of (First_Box + J, First_Bone).Fish = N
                                         or else not Hides (Line (J), Point, Eye))
                           then
                              Open := Open + 1;
                           end if;
                        end;
                     end loop;
                  end loop;
                  Note (By_Sight, Float (Open) - 2.0, "fish" & N'Image & " hidden");
               end;
            end loop;
         end loop;
      end Seen;

      --  One frame. In 90 of them after a turn the body has come round and
      --  the feet have caught up.
      procedure Step (Where : Vec3; Action : CS.Fishing_Work; T : Float := 0.0; Motion : CS.Motion_Kind := CS.Stand;
                      Paused, Look : Boolean := False; Doing : String := "") is
         Landing : constant Boolean := Action = CS.Retrieve_Line;
         Returning : constant Boolean := Action = CS.Return_Rod;
         Spot : constant Vec3 :=
           (case Action is
               when CS.Return_Rod => Hut.Rod,
               when CS.Give_Catch => Where + (Cos (Way), Sin (Way), 0.0) * 0.47 + Up * 1.05,
               when others => Target);
         Was, P : Pose;
         F : Frames;
         Free, Held : Vec3;
         Figures, First_Box, First_Bone : Natural;
         function Palm_In (Sd : Side) return Vec3 is
           (F (if Sd = Left then Hand_L else Hand_R).O - F (if Sd = Left then Hand_L else Hand_R).Z * Px);
         --  How far ahead of the worker's hips, to their left and up.
         function Own (V : Vec3) return Vec3 is
           ((V.X - P.Pelvis.X) * Cos (P.Heading) + (V.Y - P.Pelvis.Y) * Sin (P.Heading),
            (V.Y - P.Pelvis.Y) * Cos (P.Heading) - (V.X - P.Pelvis.X) * Sin (P.Heading), V.Z - Where.Z);

         --  The one rod is the figure whose bones begin at First.
         procedure Rod_In_Palm (First : Natural) is
            Shaft : constant Frame := Joint (Pelvis, First);
            H : constant Vec3 := Palm_In (Dom) - Shaft.O;
            Along : constant Float := Dot (H, Shaft.Z);
         begin
            Check (Distance (H, Shaft.Z * Along) < Tol and then Along in Fishing_Grip_M - Tol .. Balance_M + Tol,
                   "rod out of the main hand");
         end Rod_In_Palm;
      begin
         if not Paused then
            Since := Since + 1;
         end if;
         Unsteady := Since <= 90;
         Moment := To_Line (Action'Image & " " & Img (T, 3)
                            & (if not Unsteady then "" elsif Turned = 0.0 then " setting off"
                               else " turning " & Img (Turned, 2))
                            & Doing & ", " & Dom'Image & " hand, " & Adult.Sex'Image & " " & Img (Adult.Height, 2)
                            & " m, build " & Img (Adult.Build, 1));
         CS.Drive (1, Where, Motion, Spot);
         CS.Work_Rod (1, Action, T, Spot, Rest, 1, Has_Catch => Landing);
         CS.Update ((if Paused then 0.0 else 1.0 / 60.0), Where + (2.0, 3.0, 2.0));
         Was := CS.Posed (1);
         P := Was;
         Reach_Lake_Line (R, P, Dom = Right, (if Landing then T else 1.0));
         Solve (R, P, F);
         Free := Palm_In (Off);
         Check (Distance (Free, P.Hand (Off)) < Tol, "lake line out of reach, " & Str (Moment));
         if not Unsteady then
            for S in Side loop
               Note (By_Stride, 0.001 - Distance (P.Foot (S), Was.Foot (S)) - abs (P.Pelvis.Z - Was.Pelvis.Z),
                     "a foot or the hips moved");
            end loop;
         end if;
         if Landing then
            CF.Begin_Frame;
            Put_Landing (Palm_In (Dom), Free, Target, P.Heading, T, T >= CS.Catch_Hooked,
                         Lake => Five, Right_Handed => Dom = Right);
            Figures := 1;
            Held := (if T < Catch_In_Palm then Joint (Chest).O else Free);
            Rod_In_Palm (0);
         else
            if Returning then
               --  The worker and the rod as the game draws them, so the
               --  rod is where that hand was before the reach.
               CS.Submit;
               if CS.Rod_In_Hand (Action, T) and then P.Hand (Dom) = Was.Hand (Dom) then
                  Rod_In_Palm (CF.Bone_Count - CF.Bones_Each);
               end if;
               --  Castle.Serfs may have shifted them 2 cm to the wall by the
               --  end, and the fish are less than 3 cm from it.
               Check (T < 1.0 or else Distance ((P.Pelvis.X, P.Pelvis.Y, 0.0), (Where.X, Where.Y, 0.0)) < 0.002,
                      "hips sway beside the rod's rest");
            else
               --  The rod in the palm where the reach has left that.
               CF.Begin_Frame;
               if CS.Rod_In_Hand (Action, T) then
                  Put_Carried (Palm_In (Dom), P.Heading);
                  Rod_In_Palm (0);
               end if;
            end if;
            if Indoors then
               HF.Put (Hut, Rest => True, Pole => (if CS.Rod_In_Hand (Action, T) then 0 else 1));
            end if;
            Figures := CF.Figure_Count;
            Held := Free;
            Put_Lake_Catch (Free, P.Heading, Dom = Right, Five, 0.35 * P.Swing (Off));
         end if;
         if Landing and then T < CS.Catch_Hooked then
            Check (CF.Figure_Count = 1, "lake fish before the bite");
            return;
         end if;
         Check (CF.Figure_Count = Figures + 3 and then CF.Box_Count >= Five * Fish_N, "lake fish missing");
         First_Box := CF.Box_Count - Five * Fish_N;
         First_Bone := CF.Bone_Count - 3 * CF.Bones_Each;

         for N in Line_Place loop
            declare
               Cord : constant Frame := Lake_Joint (N, First_Bone, Cord => True);
               Fish : constant Frame := Lake_Joint (N, First_Bone);
            begin
               Check (Distance (Cord.O, Held) < Tol and then Distance (Cord.O + Cord.Z, Fish.O) < Tol,
                      "loose lake line");
               if Follows then
                  --  As the worker sees it.
                  Note (By_Jump, (if Unsteady then 0.12 else 0.05) - Distance (Own (Fish.O), Lips (N)),
                        "fish" & N'Image & " jumps");
               end if;
               Lips (N) := Own (Fish.O);
            end;
         end loop;

         declare
            Flesh : Solids (1 .. R.Count);
            Gear : Solids (1 .. First_Box);
            Items : Natural := 0;
            Line : Solids (0 .. Five * Fish_N - 1);
            Parts : array (Line'Range) of Line_Part;
            Bottom : Float := Float'Last;
            Top : Float := Float'First;


            --  Whether fish N comes nearer to S than any has yet to such a
            --  thing, and how near. A ball round the whole fish and one
            --  round S spare most of the work.
            Ball : array (Line_Place) of Solid;
            function Nearer (By : Thing; N : Line_Place; S : Solid; Gap : out Float) return Boolean is
               Least : constant Float := Room (By, Unsteady).Gap;
            begin
               Gap := Least;
               if Distance (Ball (N).Mid, S.Mid) - Ball (N).Corner - S.Corner < Least then
                  for J in Line'Range loop
                     if Parts (J) = (N, False) then
                        Gap := Float'Min (Gap, Apart (Line (J), S, Wide => Gap));
                     end if;
                  end loop;
               end if;
               return Gap < Least;
            end Nearer;

            --  Whether box K is on the arm that has the fish.
            function That_Arm (K : Positive) return Boolean is
              (if Off = Left then R.Boxes (K).On in Upper_Arm_L | Forearm_L | Hand_L
               else R.Boxes (K).On in Upper_Arm_R | Forearm_R | Hand_R);

            --  The side wall is flat, and the rod's rest stands by it.
            procedure Off_Wall (S : Solid; Which : String) is
            begin
               Note (By_Wall, Wall - Dot (S.Mid - Hut.Centre, Hut.U) - abs Dot (S.Half (1), Hut.U)
                     - abs Dot (S.Half (2), Hut.U) - abs Dot (S.Half (3), Hut.U), Which & " against the wall");
            end Off_Wall;
         begin
            for K in Flesh'Range loop
               Flesh (K) := Solid_Of (F (R.Boxes (K).On), R.Boxes (K).Lo, R.Boxes (K).Size);
               if That_Arm (K) then
                  Note (By_Head, From_Head (R, F, K, Room (By_Head, Unsteady).Gap), R.Boxes (K).On'Image & " in the head");
                  if Indoors then
                     Off_Wall (Flesh (K), R.Boxes (K).On'Image);
                  end if;
               end if;
            end loop;
            --  In a submitted frame the first figure is the worker, whom
            --  Flesh has already, with the arm where the line needs it.
            for K in 0 .. First_Box - 1 loop
               if not Returning or else Natural (CF.Boxes (K).Bone_Index) >= CF.Bones_Each then
                  Items := Items + 1;
                  Gear (Items) := Drawn (K);
               end if;
            end loop;
            for N in Line_Place loop
               Ball (N).Mid := Lake_Joint (N, First_Bone).O - Lake_Joint (N, First_Bone).Z * 0.16;
            end loop;
            for J in Line'Range loop
               Line (J) := Drawn (First_Box + J);
               Parts (J) := Part_Of (First_Box + J, First_Bone);
               if not Parts (J).Cord then
                  declare
                     Up_By : constant Float :=
                       abs Line (J).Half (1).Z + abs Line (J).Half (2).Z + abs Line (J).Half (3).Z;
                     Whole : Solid renames Ball (Parts (J).Fish);
                  begin
                     Whole.Corner := Float'Max (Whole.Corner, Distance (Whole.Mid, Line (J).Mid) + Line (J).Corner);
                     Bottom := Float'Min (Bottom, Line (J).Mid.Z - Up_By);
                     Top := Float'Max (Top, Line (J).Mid.Z + Up_By);
                     if Indoors then
                        Off_Wall (Line (J), "a fish");
                     end if;
                  end;
               end if;
            end loop;
            for N in Line_Place loop
               for K in Flesh'Range loop
                  declare
                     By : constant Thing := (case R.Boxes (K).On is
                                                when Upper_Arm_L .. Hand_R => By_Arms,
                                                when Thigh_L .. Foot_R => By_Legs,
                                                when others => By_Trunk);
                     Gap : Float;
                  begin
                     if Nearer (By, N, Flesh (K), Gap) then
                        Note (By, Gap, "fish" & N'Image & " against " & R.Boxes (K).On'Image);
                     end if;
                  end;
               end loop;
               for K in 1 .. Items loop
                  declare
                     Gap : Float;
                  begin
                     if Nearer (By_Gear, N, Gear (K), Gap) then
                        Note (By_Gear, Gap, "fish" & N'Image & " against rod or hut box" & K'Image);
                     end if;
                  end;
               end loop;
            end loop;
            if not Landing or else T >= Catch_In_Palm then
               Note (By_Ground, Bottom - Where.Z, "tails near the ground");
            elsif T < CS.Catch_Hooked + 0.004 then
               --  The frame they first show in.
               Check (Top < Target.Z, "lake fish appear above the water, " & Str (Moment));
            elsif Distance ((Held.X, Held.Y, 0.0), (Target.X, Target.Y, 0.0)) > 0.25 then
               --  Over the bank by now, and above it.
               Check (Bottom > Where.Z + 0.10, "lake fish dragged over the bank, " & Str (Moment));
            end if;
            if Look then
               Seen (P, Flesh, Gear (1 .. Items), Line, First_Bone, First_Box);
            end if;
         end;
         Follows := True;
      end Step;

      --  Turn that way, at once.
      procedure Face (Heading : Float) is
         To : constant Float := Unwrap (Heading, Way);
      begin
         if abs (To - Way) > 0.01 then
            Turned := To - Way;
            Since := 0;
         end if;
         Way := To;
      end Face;

      --  The Kth frame of a walk. Every tenth is seen again with the game
      --  paused. In the hut the rest may stand in the view.
      procedure Stride (K : Positive; Pace : Float) is
      begin
         Now := Now + (Cos (Way), Sin (Way), 0.0) * (Pace / 60.0);
         for Paused in Boolean range False .. (K mod 10 = 0) loop
            Step (Now, Cue, Float (K) / 60.0, Motion => CS.Walk, Paused => Paused,
                  Look => K mod 20 = 0 and then not Indoors, Doing => " at " & Img (Pace, 2) & " m/s");
         end loop;
      end Stride;

      --  Off another way at once.
      procedure Walk_On (Turn, Pace : Float; Length : Positive) is
      begin
         Face (Way + Turn);
         for K in 1 .. Length loop
            Stride (K, Pace);
         end loop;
      end Walk_On;

      --  Straight to a place on a route that ends so far Beyond it. As in
      --  Castle.Colony the pace changes by 2 m/s in a second, from
      --  standing and to the end.
      procedure Walk_To (Goal : Vec3; Beyond : Float := 0.0) is
         Left : Float := Distance (Goal, Now);
         K : Natural := 0;
      begin
         if Speed = 0.0 then
            Turned := 0.0;
            Since := 0;
         end if;
         Face (Heading_Of (Goal - Now, Way));
         while Left > 0.0 loop
            K := K + 1;
            Speed := Float'Max (0.05, Float'Min (Float'Min (2.35, Speed + 2.0 / 60.0), Sqrt (4.0 * (Left + Beyond))));
            declare
               Far : constant Float := Float'Min (Left, Speed / 60.0);
            begin
               Stride (K, Far * 60.0);
               Left := Left - Far;
            end;
         end loop;
         Check (Distance (Now, Goal) < 0.01, "a walk past its end");
      end Walk_To;

      type Moments is array (Positive range <>) of Float;
      Opened : constant Moments := [0.20, 0.55, 0.80, 1.00];

      --  The last walking cell before the rod's rest may be round a corner
      --  (radians). A master has the rod back in 48 frames, and a novice
      --  takes twice as long.
      type Arrival is record
         Bend : Float;
         Last : Positive;
      end record;
      Arrivals : constant array (Positive range <>) of Arrival := [(0.0, 48), (0.0, 120), (0.8, 48), (-0.8, 48)];
   begin
      --  Four seconds in from the water, then up to the hut.
      Arrive (Feet, Facing);
      for K in 0 .. 240 loop
         Step (Feet, CS.Retrieve_Line, Float (K) / 240.0, Paused => K = 0, Look => K mod 40 = 0);
      end loop;
      Step (Feet, CS.Carry_Rod, Look => True);
      --  A sharp half turn from standing. Then each corner soon after the
      --  last, and again both ways at three points of the stride.
      Walk_On (Pi, 1.2, 100);
      for C in Corners'Range loop
         Walk_On (Corners (C).Turn, Corners (C).Pace, 20 + C);
         Walk_On (-Corners (C).Turn, Corners (C).Pace, 24 + C);
      end loop;
      for Round in 0 .. 2 loop
         for C in Corners'Range loop
            Walk_On (Corners (C).Turn, Corners (C).Pace, 110 + 6 * Round + C);
            Walk_On (-Corners (C).Turn, Corners (C).Pace, 110 + 6 * Round + C);
         end loop;
      end loop;
      Walk_On (0.0, 1.2, 100);
      for K in 1 .. 40 loop
         Step (Now, CS.Carry_Rod, Look => K = 40);
      end loop;
      --  A handover leans over them. The line stays at the side.
      for K in 0 .. 60 loop
         Step (Now, CS.Give_Catch, Float (K) / 60.0, Look => K = 30);
      end loop;
      --  A paused game shows them at once, with no frame before it.
      for T of Opened loop
         Arrive (Feet, Facing);
         Step (Feet, CS.Retrieve_Line, T, Paused => True, Look => True);
      end loop;
      Arrive (Feet, Facing + Pi);
      Step (Feet, CS.Carry_Rod, Motion => CS.Walk, Paused => True, Look => True);
      --  In through the door to the rod's rest. There the worker turns, the
      --  line between them and the wall, and the rod goes back. That leaves
      --  its hand free for the hooks. They walk off round to the side the
      --  line is on. Round the other way it can hit the rod on its rest.
      Indoors := True;
      for A of Arrivals loop
         declare
            Last_Way : constant Float := Heading_Of (At_Rest - Hut.Inside, 0.0) + A.Bend;
            Corner : constant Vec3 := At_Rest - (Cos (Last_Way), Sin (Last_Way), 0.0) * 0.5;
         begin
            Arrive (Hut.Inside - Hut.V * 1.5, Heading_Of (Hut.V, 0.0));
            Cue := CS.Carry_Rod;
            Walk_To (Hut.Inside, Beyond => Distance (Hut.Inside, At_Rest));
            Walk_To (Corner, Beyond => 0.5);
            Walk_To (At_Rest);
            Face (Heading_Of (Hut.V * (if Dom = Right then -1.0 else 1.0), Way));
            for K in 0 .. A.Last loop
               Step (At_Rest, CS.Return_Rod, Float (K) / Float (A.Last), Doing => " in" & A.Last'Image & " frames");
            end loop;
            Way := Heading_Of (Hut.U, Way);
            Speed := 0.0;
            Cue := CS.No_Fishing;
            Walk_To (if Dom = Right then Hut.Rack_Stand else Hut.Inside);
         end;
      end loop;
      --  The same from a save, paused as it opens.
      Arrive (At_Rest, 0.0);
      for K in 0 .. 120 loop
         Step (At_Rest, CS.Return_Rod, Float (K) / 120.0, Paused => K = 0);
      end loop;
      CS.Clear;
   end Lake_Catch;

   procedure Lake_Catches is
      type Adult is record
         Height : Float;
         Sex    : Sex_Kind;
         Build  : Float;
      end record;
      --  The small and the tall worker of Hut_Fitting_Check, then the
      --  shortest and the widest there are.
      Adults : constant array (Positive range <>) of Adult :=
        [(1.46, Female, 0.0), (1.92, Male, 0.0), (1.40, Female, 0.8), (1.40, Male, -0.8),
         (1.70, Male, 0.8), (1.92, Female, 0.8)];
      Hut : constant Castle.Fisher_Huts.Plan := Lake_Hut;
      Room : Closest_List;
      Near_Hook : Closest;
      Clear : Boolean := True;
      function Least (By : Thing) return Float is (Float'Min (Room (By, False).Gap, Room (By, True).Gap));
   begin
      Check (Dot (Hut.Rod - Hut.Centre, Hut.U) > 2.35, "a rest farther from the wall than it can be");
      for A of Adults loop
         for Dom in Side loop
            declare
               G : Genome := Random_Genome (17);
            begin
               G.Height := A.Height;
               G.Sex := A.Sex;
               G.Build := A.Build;
               G.Hand := Dom;
               G.Hair_Style := Short;
               G.Beard := None;
               G.Coif := False;
               At_Hooks (G, Hut, Near_Hook);
               if Dom = Right then
                  Lake_Catch (G, (1231.75, 1003.75, 16.50), (1231.75, 1001.75, 16.136), Hut, Room);
               else
                  Lake_Catch (G, (1221.75, 1000.25, 16.25), (1223.25, 998.75, 15.919), Hut, Room);
               end if;
            end;
         end loop;
      end loop;
      Check (Near_Hook.Gap > 0.0, "arm across head " & Str (Near_Hook.Where) & " " & Img (Near_Hook.Gap, 4));
      Put_Line ("PASS five hooks, arm clear of head by " & Img (Near_Hook.Gap, 4) & " m");
      for By in Thing loop
         Check (Least (By) < Float'Last, By'Image & " was never measured");
         for Unsteady in Boolean loop
            if Room (By, Unsteady).Gap < Enough (By) then
               Put_Line ("FAIL lake catch, " & Str (Room (By, Unsteady).Where) & ", by "
                         & Img (Room (By, Unsteady).Gap, 4) & " m, less than " & Img (Enough (By), 3));
               Clear := False;
            end if;
         end loop;
      end loop;
      Check (Clear, "a lake catch without enough room");
      Put_Line ("PASS five lake fish in either hand of six adults: " & Img (Least (By_Trunk), 4) & " m from the body, "
                & Img (Least (By_Arms), 4) & " m from the arms, " & Img (Least (By_Legs), 4)
                & " m from the legs and feet, " & Img (Least (By_Gear), 4) & " m from the rod and its rest, "
                & Img (Least (By_Wall), 4) & " m from the wall, tails " & Img (Least (By_Ground), 3)
                & " m up, that arm " & Img (Least (By_Head), 4) & " m from the head");
   end Lake_Catches;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   Catch_And_Budget;
   Stream_As_Before;
   Lake_Line;
   Recover_Rod;
   Bail_Grips;
   Folded_Pails;
   Check_Packs;
   for Behind in Boolean loop
      Check_Rack ((others => <>), Behind);
      Check_Rack (((0.8, 0.6, 0.0), (-0.6, 0.8, 0.0), Up, (1222.25, 1050.25, 16.25)), Behind);
   end loop;
   Put_Line ("Nearest pole to head centre " & Img (Head_Clearance, 4) & " m");
   Check (Head_Clearance > 0.22, "pole too close to face on the turn");
   Reach;
   At_Water ((1231.75, 1003.75, 16.50), (1231.75, 1001.75, 16.136));
   At_Water ((1221.75, 1000.25, 16.25), (1223.25, 998.75, 15.919));
   At_Water ((970.25, 994.75, 16.00), (971.75, 994.75, 15.00));
   Hunter_Clearance (6, 0.85);
   Hunter_Clearance (9, 1.05);
   Land_Catch ((1231.75, 1003.75, 16.50), (1231.75, 1001.75, 16.136), Right);
   Land_Catch ((1221.75, 1000.25, 16.25), (1223.25, 998.75, 15.919), Left);
   Lake_Catches;
   CS.Set_Ground_Source (null);
   Put_Line ("PASS fishing tackle, largest step " & Img (Largest, 4) & " m at" & Steps'Image & " steps");
end Fishing_Tackle_Check;
