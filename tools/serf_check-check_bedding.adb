separate (Serf_Check)
procedure Check_Bedding is
   package CS renames Castle.Serfs;
   package CF renames Castle.Figures;
   P : constant Vec3 := (832.0, 848.0, 10.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   N : constant := 16;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Angle (J : Positive) return Float is (Float ((J - 1) mod 8) * 0.785398163);
   function Range_M (J : Positive) return Float is (0.60 + 0.05 * Float (J mod 3));
   function Palm (F : Frames; Sd : Side) return Vec3 is
     (Place (F (if Sd = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0)));

   function Spawn return Boolean is
   begin
      CS.Clear;
      for J in 1 .. N loop
         declare
            G : Genome := Random_Genome (Derive (4242, U64 (J)));
         begin
            G.Sex := (if J mod 2 = 0 then Female else Male);
            G.Hand := (if J <= 8 then Left else Right);
            G.Height := 1.50 + 0.20 * Float (J mod 3);
            if CS.Spawn_Driven (G, (Gatherer, False, False), P, 0.0) /= J then
               return False;
            end if;
            CS.Turn_About (J, P, Angle (J));
         end;
      end loop;
      return True;
   end Spawn;

   procedure Frame_At (T : Integer; Dt : Float) is
   begin
      for J in 1 .. N loop
         CS.Drive (J, P, CS.Stand, P + (Range_M (J), 0.0, 0.0), Log => T in 0 .. 100,
                   Shoulder => T in 0 .. 100, Grip_Half => Castle.Props.Sheaf_Half_M,
                   Tools => (Issued => True, others => <>));
         if T in 0 .. 100 then
            CS.Bed_Stall (J, Float (T) / 100.0, 1.0 / 6.0);
         end if;
      end loop;
      CS.Update (Dt, P + (1.0, 2.0, 3.0));
      CS.Submit;
   end Frame_At;

   Nearest : Float := Float'Last;
   Radius : Float := 0.0;
   --  Include the kicked-out ends of the stalks when checking clearance.
   procedure Inspect (B : Frame; Centre, Fw : Vec3) is
   begin
      CF.Begin_Frame;
      Castle.Props.Spread_Litter (B);
      for K in 0 .. CF.Box_Count - 1 loop
         declare
            A : CF.GPU_Box renames CF.Boxes (K);
            Bone : CF.GPU_Bone renames CF.Bones (Natural (A.Bone_Index));
            X : constant Vec3 := (Float (Bone.Xx), Float (Bone.Xy), Float (Bone.Xz));
            Y : constant Vec3 := (Float (Bone.Yx), Float (Bone.Yy), Float (Bone.Yz));
            O : constant Vec3 := (Float (Bone.Ox), Float (Bone.Oy), Float (Bone.Oz));
         begin
            for I in 0 .. 1 loop
               for J in 0 .. 1 loop
                  declare
                     Pt : constant Vec3 := O + X * (Px * (Float (A.Lx) + Float (I) * Float (A.Sx)))
                       + Y * (Px * (Float (A.Ly) + Float (J) * Float (A.Sy)));
                  begin
                     Nearest := Float'Min (Nearest, Dot (Pt - P, Fw));
                     Radius := Float'Max (Radius, Length (Pt - Centre));
                  end;
               end loop;
            end loop;
         end;
      end loop;
   end Inspect;

   Hem, Headroom : Float := Float'Last;
   Behind, Pin, Slip, Reach : Float := 0.0;
   Hems, Hand_Hits : Natural := 0;

   --  The tunic gathers in the submitted mesh. Check its lower corners
   --  and belt in that mesh, and the boots and hands on the solved rig.
   procedure Inspect_Crouch (T : Natural) is
      Quad : Natural := 0;
   begin
      for J in 1 .. N loop
         exit when Quad >= CF.Vox_List_Count;
         declare
            First : constant Natural := Natural (CF.Vox_List (Quad).Bone_First);
            function Uploaded (B : Bone) return Frame is
               A : CF.GPU_Bone renames CF.Bones (First + Bone'Pos (B));
            begin
               return ((Float (A.Xx), Float (A.Xy), Float (A.Xz)),
                       (Float (A.Yx), Float (A.Yy), Float (A.Yz)),
                       (Float (A.Zx), Float (A.Zy), Float (A.Zz)),
                       (Float (A.Ox), Float (A.Oy), Float (A.Oz)));
            end Uploaded;
            Hips : constant Frame := Uploaded (Pelvis);
            Face : constant Frame := Uploaded (Head);
            R : constant Rig := CS.Rig_Of (J);
            F : constant Frames := CS.Frames_Of (J);
            Fw : constant Vec3 := (Cos (Angle (J)), Sin (Angle (J)), 0.0);
         begin
            Pin := Float'Max (Pin, Length (Hips.O + Hips.Z * R.Joint (Chest).Z - F (Chest).O));
            for K of R.Boxes (1 .. R.Count) loop
               if K.On = Pelvis and then K.Lo.Z < 0.0 then
                  Hems := Hems + 1;
                  for X in 0 .. 1 loop
                     for Y in 0 .. 1 loop
                        declare
                           End_Pt : constant Vec3 := Place (Hips, K.Lo + (Float (X) * K.Size.X, Float (Y) * K.Size.Y, 0.0));
                        begin
                           Hem := Float'Min (Hem, End_Pt.Z - P.Z);
                           if T in 48 .. 100 then
                              Behind := Float'Max (Behind, Dot (F (Pelvis).O - End_Pt, Fw));
                           end if;
                        end;
                     end loop;
                  end loop;
               elsif K.On = Head then
                  declare
                     Low : constant Vec3 := K.Lo + ((if Face.X.Z < 0.0 then K.Size.X else 0.0),
                                                     (if Face.Y.Z < 0.0 then K.Size.Y else 0.0),
                                                     (if Face.Z.Z < 0.0 then K.Size.Z else 0.0));
                  begin
                     Headroom := Float'Min (Headroom, Place (Face, Low).Z - P.Z);
                  end;
               end if;
            end loop;
            for Sd in Side loop
               declare
                  Boot : constant Bone := (if Sd = Left then Foot_L else Foot_R);
                  Wrist : constant Bone := (if Sd = Left then Hand_L else Hand_R);
               begin
                  if In_Head (R, F, F (Wrist).O) > -0.5 or else In_Head (R, F, Palm (F, Sd)) > -0.5 then
                     Hand_Hits := Hand_Hits + 1;
                  end if;
                  if T in 48 .. 100 then
                     Slip := Float'Max (Slip, abs (F (Boot).O.Z - R.Ankle - P.Z));
                  end if;
                  if T in 65 | 96 then
                     Reach := Float'Max (Reach, abs (Palm (F, Sd).Z - P.Z - 0.075));
                  end if;
               end;
            end loop;
            while Quad < CF.Vox_List_Count and then Natural (CF.Vox_List (Quad).Bone_First) = First loop
               Quad := Quad + 1;
            end loop;
         end;
      end loop;
   end Inspect_Crouch;

   Figures : Natural;
   Struck, Extra : Natural := 0;
   Last : array (1 .. N) of Points;
   First, Second, Drop, Loose : Float := Float'Last;
   Miss, Dip, Jump, Reload : Float := 0.0;
   Raised : array (1 .. N) of Vec3;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   if not Spawn then
      Check (False, "spawn stall workers");
      return;
   end if;
   Frame_At (-1, 0.0);
   Figures := CF.Figure_Count;
   for T in 0 .. 100 loop
      Frame_At (T, 0.04);
      Inspect_Crouch (T);
      if CF.Figure_Count /= Figures + N then
         Extra := Extra + 1;
      end if;
      for J in 1 .. N loop
         declare
            F : constant Frames := CS.Frames_Of (J);
            B : constant Frame := CS.Rail_Load (J);
            Fw : constant Vec3 := (Cos (Angle (J)), Sin (Angle (J)), 0.0);
            Rt : constant Vec3 := Cross (Fw, Up);
            Centre : constant Vec3 := P + Fw * Range_M (J);
            Across : constant Float := Dot (Palm (F, Right) - Palm (F, Left), Rt);
         begin
            for Sd in Side loop
               if T > 0 then
                  Jump := Float'Max (Jump, Length (Palm (F, Sd) - Last (J) (Sd)));
               end if;
               Last (J) (Sd) := Palm (F, Sd);
               Dip := Float'Max (Dip, P.Z + 0.04 - Palm (F, Sd).Z);
            end loop;
            if T < 48 then
               for X in -4 .. 4 loop
                  declare
                     V : constant Vec3 := Place (B, (2.0 * Float (X), 0.0, 2.5));
                  begin
                     if In_Head (CS.Rig_Of (J), F, V) > -1.0 then
                        Struck := Struck + 1;
                     end if;
                  end;
               end loop;
            end if;
            if T in 49 | 65 | 96 then
               Inspect (B, Centre, Fw);
            end if;
            if T = 0 then
               Raised (J) := B.O;
            elsif T = 40 then
               Drop := Float'Min (Drop, Raised (J).Z - B.O.Z);
               Miss := Float'Max (Miss, Length (Place (B, (0.0, -2.5, 2.5)) - Centre));
            elsif T = 65 then
               First := Float'Min (First, Across);
            elsif T = 77 then
               Raised (J) := Palm (F, Right);
            elsif T = 96 then
               Second := Float'Min (Second, Across);
               Loose := Float'Min (Loose, Length (B.Y));
            end if;
         end;
      end loop;
   end loop;
   for T in 101 .. 115 loop
      Frame_At (T, 0.04);
      Inspect_Crouch (T);
   end loop;
   Check (Hems = N * 116 and then Hem > 0.01 and then Behind < 0.26 and then Pin < 0.002 and then
          Headroom > 0.20 and then Slip < 0.005 and then Reach < 0.005 and then Hand_Hits = 0,
          "stall crouch, hems" & Hems'Image & " above floor " & Img (Hem, 3) & " m, behind hips " & Img (Behind, 3)
          & ", belt gap " & Img (Pin, 3) & ", head " & Img (Headroom, 3) & ", boot slip " & Img (Slip, 3)
          & ", palm error " & Img (Reach, 3) & " m, hands in head" & Hand_Hits'Image);
   Check (Extra = 0 and then CF.Figure_Count = Figures and then Drop > 1.0 and then Miss < 0.005 and then Struck = 0,
          "one stall tie per worker, drop " & Img (Drop, 3) & " m, miss " & Img (Miss, 3)
          & " m, head contacts" & Struck'Image & ", extra loads" & Extra'Image);
   Check (Nearest >= 0.20 and then Radius <= 1.10,
          "loose ends " & Img (Nearest, 3) & " m ahead of boots, " & Img (Radius, 3) & " m from stall centre");
   if Spawn then
      Frame_At (77, 0.0);
      for J in 1 .. N loop
         Reload := Float'Max (Reload, Length (Palm (CS.Frames_Of (J), Right) - Raised (J)));
      end loop;
   else
      Check (False, "reload stall workers");
   end if;
   Check (First > 0.56 and then Second > 0.71 and then Loose > 0.70 and then Dip < 0.005
          and then Jump < 0.18 and then Reload < 0.005,
          "two sweeps of loose straw " & Img (First, 3) & " and " & Img (Second, 3) & " m apart, width "
          & Img (Loose, 3) & ", below floor " & Img (Dip, 3) & ", jump " & Img (Jump, 3)
          & " m, paused " & Img (Reload, 3) & " m");
   CS.Clear;
   CS.Set_Ground_Source (null);
end Check_Bedding;
