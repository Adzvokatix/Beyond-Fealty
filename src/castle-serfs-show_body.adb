separate (Castle.Serfs)
procedure Show_Body (S : Serf; F : Frames; H : Float) is
   package BV renames Castle.Bodies.Voxels;
   Draw : Frames := F;
   Dom : constant Side := S.G.Hand;
   Off : constant Side := Other (Dom);
   Closed : Castle.Figures.Grips := [others => False];

   procedure Scale (B : Bone; K : Float) is
      A : Frame renames Draw (B);
   begin
      A.X := A.X * K;
      A.Y := A.Y * K;
      A.Z := A.Z * K;
   end Scale;

   --  The closed hand has a through hole parallel to its Y axis. Centre
   --  it on the solved palm, turning its heel back towards the forearm.
   procedure Grasp (Sd : Side; Shaft : Vec3) is
      A : Frame renames Draw (Hand_Bone (Sd));
      Y : constant Vec3 := Normalize (Shaft);
      Z : Vec3 := A.Z - Y * Dot (Y, A.Z);
   begin
      if Dot (Y, Y) < 1.0E-5 then
         return;
      elsif Dot (Z, Z) < 1.0E-5 then
         Z := Cross (A.X, Y);
      end if;
      Z := Normalize (Z);
      A := (Cross (Y, Z), Y, Z, Palm_Of (F, Sd) + Z * (Px - Float (BV.Grip_Offset) * BV.VM.Vx * BV.Hand_Scale));
      Closed (Sd) := True;
   end Grasp;

   procedure Both (Axis : Vec3) is
   begin
      Grasp (Dom, Axis);
      Grasp (Off, Axis);
   end Both;

   --  The skirt and belt share the pelvis mesh. Gather the cloth
   --  up from the floor, keeping its waist against the chest. As the
   --  worker stands the hem falls back to its ordinary length.
   procedure Gather_Hem is
      A : Frame renames Draw (Pelvis);
      Waist : constant Float := S.R.Joint (Chest).Z;
      Belt : constant Vec3 := A.O + A.Z * Waist;
      Floor : constant Float := Float'Min (F (Foot_L).O.Z, F (Foot_R).O.Z) - S.R.Ankle;
   begin
      for K of S.R.Boxes (1 .. S.R.Count) loop
         if K.On = Pelvis and then K.Lo.Z < 0.0 and then A.Z.Z > 0.0 then
            declare
               Edge : constant Float := Px * (abs (A.X.Z * K.Lo.X) + abs (A.Y.Z * K.Lo.Y));
               Drop : constant Float := (Waist - Px * K.Lo.Z) * A.Z.Z;
               Room : constant Float := Belt.Z - Floor - Edge - 0.02;
            begin
               if Room < Drop then
                  A.Z := A.Z * Float'Max (0.2, Room / Drop);
                  A.O := Belt - A.Z * Waist;
               end if;
               return;
            end;
         end if;
      end loop;
   end Gather_Hem;

   procedure Show_Shafts is
      Bar : array (Side) of Vec3;
   begin
      for Sd in Side loop
         declare
            Base : constant Vec3 := Shaft_Base (S, Sd);
            Palm : constant Vec3 := Palm_Of (F, Sd);
            Axis : constant Vec3 := Normalize (Palm - Base);
            Neck : constant Vec3 := Palm - Axis * 0.13;
         begin
            Bar (Sd) := Palm - Axis * 0.25;
            Castle.Props.Put_Stretched (Castle.Props.Shaft, Base, Neck);
            Castle.Props.Put_Stretched (Castle.Props.Shaft_Handle, Neck, Palm + Axis * 0.08);
            if Serf_Detail and then Reference_Body and then S.Vox > 0 then
               Grasp (Sd, Axis);
            end if;
         end;
      end loop;
      if not S.Swing_Cart then
         --  Brace behind the grips to leave both thighs clear.
         Castle.Props.Put_Stretched (Castle.Props.Shaft, Bar (Left), Bar (Right));
      end if;
   end Show_Shafts;

   procedure Show_Lead is
      --  A short end projects through the hand. Align the fingers with
      --  the first span so the rope can hang slack as the horse closes.
      Palm : constant Vec3 := Palm_Of (F, Dom);
      D : constant Vec3 := S.Halter - Palm;
      Sag : constant Float := Float'Min (0.14, 0.24 * Sqrt (D.X ** 2 + D.Y ** 2))
        * Clamp ((1.65 - Sqrt (Dot (D, D))) / 0.8, 0.0, 1.0);
      P : Vec3 := Palm;
      Spans : constant Positive := 6;
   begin
      if not Serf_Detail or else not Reference_Body or else S.Vox = 0 then
         Castle.Props.Put_Stretched (Castle.Props.Lead_Rope, F (Hand_Bone (Dom)).O, S.Halter);
         return;
      end if;
      for K in 1 .. Spans loop
         declare
            T : constant Float := Float (K) / Float (Spans);
            Q : constant Vec3 :=
              (if K = Spans then S.Halter else Palm + D * T - (0.0, 0.0, 4.0 * Sag * T * (1.0 - T)));
         begin
            if K = 1 and then Dot (Q - P, Q - P) > 1.0E-8 then
               Grasp (Dom, Q - P);
               P := Palm - Normalize (Q - P) * 0.10;
            end if;
            Castle.Props.Put_Stretched (Castle.Props.Lead_Rope, P, Q);
            P := Q;
         end;
      end loop;
   end Show_Lead;

   procedure Show_Hive is separate;

   Work : EQ.Hand_Work renames S.Tools.Work;
begin
   if S.At_Shafts then
      Show_Shafts;
   elsif S.Has_Halter then
      Show_Lead;
   elsif S.Hive.Action /= No_Hive_Work then
      Show_Hive;
   elsif Work.Kind = EQ.Bank_Hearth then
      declare
         Inward : constant Vec3 := Turned_Way (S, Work.Tray);
         Close : constant Boolean := Reference_Body and then Serf_Detail and then S.Vox > 0;
      begin
         if Work.Progress < Castle.Props.Hearth_Fed then
            declare
               Split : constant Frame := Castle.Hand_Tools.Hearth_Fuel (F, Dom, Inward);
            begin
               Castle.Props.Put_In (Castle.Props.Log, Split);
               if Close then
                  Grasp (Dom, Split.X);
               end if;
            end;
         end if;
         if Close and then Work.Progress in 0.16 .. 0.85 then
            Grasp (Off, Cross (Inward, (0.0, 0.0, 1.0)));
         end if;
      end;
   end if;
   --  Keep the frames used to pose the serf, its tools and loads rigid.
   --  Only the copy sent to the renderer uses a different voxel pitch.
   if Reference_Body and then Serf_Detail then
      Draw (Head).O := F (Head).O + F (Chest).Z * Neck_Rise;
      Scale (Head, Head_Scale);
      if S.Vox > 0 then
         if S.Has_Halter or else S.At_Shafts or else S.Hive.Action /= No_Hive_Work or else Work.Kind = EQ.Bank_Hearth then
            null;  --  grip already fitted above
         elsif S.Hoist >= 0.0 or else S.Building.Kind = CW.Take_From_Rests then
            if S.Building.Kind = CW.Take_From_Rests then
               if not Castle.Wrights.Stowed (S.Building) then
                  Grasp (Dom, Castle.Wrights.Held (F, H, Dom, S.Building).Tool.Z);
               end if;
               if S.Building.Progress in 0.14 .. 0.55 then
                  Grasp (Off, Turned_Way (S, S.Rails.X));
               end if;
            end if;
            for Sd in Side loop
               if S.Holding (Sd) then
                  Grasp (Sd, Turned_Way (S, S.Rails.Y));
               end if;
            end loop;
         elsif S.Stage.Rungs > 0 then
            for Sd in Side loop
               if S.Holding (Sd) then
                  Grasp (Sd, (0.0, 0.0, 1.0));
               end if;
            end loop;
         elsif S.On_Ladder >= 0.0 and then S.On_Ladder < 1.0 then
            Both (Turned_Way (S, S.Rung.X));
         elsif CW.Hauling (S.Building) then
            Both (Castle.Wrights.Held (F, H, Dom, S.Building).Tool.Z);
         elsif S.Fork.Active then
            Both (Turned_Way (S, S.Fork.Socket - S.Fork.Heel));
         elsif S.Building.Kind in CW.Daub_Work then
            null;   --  smooth the face with open fingers
         elsif S.Building.Kind /= CW.No_Work then
            Grasp (Dom, Castle.Wrights.Held (F, H, Dom, S.Building, On_Step => At_Eave (S)).Tool.Z);
            if S.Building.Kind = CW.Fit_Rung then
               Grasp (Off, (Cos (H), Sin (H), 0.0));
            end if;
         elsif Castle.Hand_Tools.Holding_Crock (Work) or else Castle.Hand_Tools.Holding_Tray (Work) then
            Both (Castle.Hand_Tools.In_Hand (F, H, Dom, Work).Y);
         elsif Work.Kind = EQ.Stir_Pot or else Castle.Hand_Tools.Held (Work) then
            declare
               Grip : constant Frame := Castle.Hand_Tools.In_Hand (F, H, Dom, Work);
               Axis : constant Vec3 :=
                 (if Work.Which = EQ.Bucket and then Work.Kind /= EQ.Service_Tool then Grip.X else Grip.Z);
            begin
               Grasp (Dom, Axis);
               if Work.Kind in EQ.Service_Tool | EQ.Strike_Stone or else Work.Which = EQ.Bow then
                  Grasp (Off, Axis);
               elsif Castle.Hand_Tools.Gathering_Stems (Work) then
                  Grasp (Off, Palm_Of (F, Off) - Work.Target);
               end if;
            end;
         elsif S.Tools.Issued and then Castle.Hand_Tools.Holds_Pail (S.Tools.Gear, S.Buckets) then
            Grasp (Dom, (Sin (H), -Cos (H), 0.0));
         elsif At_Spade (S) then
            declare
               Tool : constant Frame := Spade_Frame (S, F);
            begin
               Grasp (Dom, Tool.Z);
               Grasp (Off, Tool.X);
            end;
         elsif Carry_Spade (S) then
            Grasp (Dom, Spade_Frame (S, F).Z);
         elsif S1.Value (S.Shovel_W) > 0.8 then
            Both (Shovel_Axis (S, F));
         elsif S.G.Age >= Working_Age and then S1.Value (S.Tool_W) > 0.8 then
            case Equipped (S) is
               when Forester => Both (Axe_In_Hand (S, F).Z);
               when Hunter =>
                  declare
                     T : constant Float := Bow_Angle (S);
                  begin
                     Grasp (Off, (Cos (H) * Cos (T), Sin (H) * Cos (T), Sin (T)));
                  end;
               when others => null;
            end case;
         elsif S.Dining and then S1.Value (S.Work_W) > 0.8 then
            Grasp (Dom, Turned (S, S.Spoon_End) - Palm_Of (F, Dom));
         end if;
         for Sd in Side loop
            Scale (Hand_Bone (Sd), BV.Hand_Scale);
         end loop;
      end if;
   end if;
   if S.Stage.Rungs > 0 or else S.Bedding >= 0.0 or else (S.After_Load.Left > 0.0 and then S.After_Load.Bedding) then
      Gather_Hem;
   end if;
   if S.Vox > 0 then
      Castle.Figures.Add_Voxel (S.Vox, Draw, Closed);
   else
      Castle.Figures.Add (S.Slot, Draw);
   end if;
end Show_Body;
