--  A night save must open already settled on the straw. Check both
--  the solved body and the frame used to spread its cloak.
separate (Serf_Check)
procedure Check_Beds is
   package CS renames Castle.Serfs;
   package CP renames Castle.Props;
   P : constant Vec3 := (832.0, 848.0, 10.0);
   Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
   Fw : constant Vec3 := (1.0, 0.0, 0.0);
   Turn : constant Float := 0.7853982;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;

   procedure Fallen (Seed : U64; Child : Boolean; A : Float) is
      Heading : constant Vec3 := (Cos (A), Sin (A), 0.0);
      I : Positive;
   begin
      CS.Clear;
      I := CS.Spawn_Driven (Random_Genome (Seed, Child => Child), (Forester, False, False), P, 2.0);
      CS.Drive (I, P, CS.Lie, P + Heading);
      CS.Lie_Facing (I, False);
      for Frame in 1 .. 2 loop
         CS.Update (0.0, Eye);
         Castle.Figures.Begin_Frame;
         CS.Submit;
         declare
            F : constant Frames := CS.Frames_Of (I);
            H : constant Vec3 := F (Head).O - P;
         begin
            Check (CS.Lies (I) > 0.99 and then H.Z in 0.0 .. 0.4
                   and then Dot (H, Heading) < -0.8
                   and then abs (F (Upper_Arm_L).O.Z - F (Upper_Arm_R).O.Z) < 0.04,
                   "fallen on bare ground, face up on paused frame" & Frame'Image
                   & ", down " & Img (CS.Lies (I), 2) & ", head height " & Img (H.Z, 3)
                   & ", along " & Img (Dot (H, Heading), 3)
                   & ", shoulder rise " & Img (abs (F (Upper_Arm_L).O.Z - F (Upper_Arm_R).O.Z), 3));
         end;
      end loop;

      --  The initial pose must not remove the fall during play.
      CS.Clear;
      I := CS.Spawn_Driven (Random_Genome (Seed, Child => Child), (Forester, False, False), P, A);
      CS.Drive (I, P, CS.Stand, P + Heading);
      CS.Update (1.0 / 60.0, Eye);
      CS.Drive (I, P, CS.Lie, P + Heading);
      CS.Update (1.0 / 60.0, Eye);
      Check (CS.Lies (I) < 0.2, "fall begins standing during play");
      for K in 1 .. 90 loop
         CS.Update (1.0 / 60.0, Eye);
      end loop;
      Check (CS.Lies (I) > 0.99, "fall settles on the ground during play");
   end Fallen;

   procedure Rest (Seed : U64; Child, Camp : Boolean; A : Float; Tuck_M : Float := 0.0) is
      Base : constant Vec3 := P + (0.0, 0.0, (if Camp then 0.5 else 0.0));
      Top : constant Float := CP.Sleeper_Top (True, Base, Base);
      Heading : constant Vec3 := (Cos (A), Sin (A), 0.0);
      End_P : constant Vec3 := Base + Heading * Tuck_M;
      Fire : constant Vec3 := Base + (0.0, 3.0, 0.0);
      I : Positive;
      Hips, Along, Belly, Facing : Vec3;
   begin
      CS.Clear;
      I := CS.Spawn_Driven (Random_Genome (Seed, Child => Child), (Forester, False, True), Base, 2.0);
      CS.Drive (I, Base, CS.Sleep, Base + Fw);
      CS.Lie_Facing (I, Camp, Fire, Pallet_Top => Top, Tuck_M => Tuck_M);
      CS.Turn_About (I, Base, A);
      CS.Update (0.0, Eye);
      CS.Lying_Frame (I, Hips, Along, Belly);
      Facing := Belly;
      Castle.Figures.Begin_Frame;
      CS.Submit;
      declare
         F : constant Frames := CS.Frames_Of (I);
         Head_At : constant Vec3 := F (Head).O - End_P;
         Lower : constant Float := Float'Min (F (Upper_Arm_L).O.Z, F (Upper_Arm_R).O.Z);
      begin
         Check (CS.Lies (I) > 0.99 and then Dot (Along, Heading) < -0.98
                and then Dot (Hips - End_P, Along) in 0.4 .. 1.4 and then abs (Hips.Z - Top) < 0.002
                and then F (Pelvis).O.Z > Top + 0.05 and then Lower > Top
                and then Dot (Head_At, Heading) in -2.0 .. -0.8,
                (if Camp then "two-step camp mat" elsif Child then "child bed" else "indoor bed")
                & ", cloak base " & Img (Hips.Z, 3) & " m, shoulder " & Img (Lower - Top, 3) & " m above straw");
      end;

      --  Getting up keeps the same side while the roll unwinds.
      CS.Drive (I, P, CS.Stand, P + Fw);
      CS.Lie_Facing (I, False);
      CS.Lying_Frame (I, Hips, Along, Belly);
      Check (Dot (Facing, Belly) > 0.99 and then abs (Hips.Z - Top) < 0.002, "no flip at wake-up");
      for K in 1 .. 75 loop
         CS.Update (1.0 / 60.0, Eye);
         CS.Lie_Facing (I, False);
      end loop;
      CS.Lying_Frame (I, Hips, Along, Belly);
      Check (CS.Lies (I) < 0.02 and then abs (Hips.Z - P.Z) < 0.002, "standing before the first reach");
   end Rest;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   Check (CP.Sleeper_Top (False, P, P) < 0.0 and then CP.Sleeper_Top (True, P, P + Fw) < 0.0
          and then CP.Sleeper_Top (True, P, P + (0.0, 0.0, 0.25)) < 0.0, "unmade or unreachable bed leaves bare ground");
   Fallen (4242, False, 0.0);
   Fallen (2301, True, -Turn);
   Rest (4242, False, False, 0.0);
   Rest (514, False, False, Turn);
   Rest (2301, True, False, -Turn);
   Rest (4242, False, True, Turn);
   Rest (514, False, False, Turn, Tuck_M => 0.55);
   Rest (2301, True, False, -Turn, Tuck_M => 0.55);
   CS.Clear;
   CS.Set_Ground_Source (null);
end Check_Beds;
