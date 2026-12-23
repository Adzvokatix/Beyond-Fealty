--  A paused visit and the entire four-second stroke, including a
--  reflected house and a diagonal entrance, across adult heights.
separate (Serf_Check)
procedure Check_Hearth is
   package CS renames Castle.Serfs;
   package CP renames Castle.Props;
   package CF renames Castle.Figures;
   package EQ renames Castle.Equipment;
   Centre : constant Vec3 := (1222.0, 1050.0, 10.0);
   Eye : constant Vec3 := Centre + (1.0, 2.0, 3.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Palm (F : Frames; Sd : Side) return Vec3 is
      B : Frame renames F (if Sd = Left then Hand_L else Hand_R);
   begin
      return B.O - B.Z * Px;
   end Palm;
   Test_Heights : constant array (1 .. 4) of Float := [1.48, 1.58, 1.72, 1.91];
   Miss, Handle, Fuel : Float := 0.0;
   Timber : Float := Float'Last;
   Headroom : Float := Float'Last;
   Visible, Standing : Boolean := True;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   --  Both hands from a central approach and from both sides of the
   --  workshop return. Test the nearest and farthest clear cells.
   for Aisle in -4 .. 4 loop
      for Sd in Side loop
         for Height of Test_Heights loop
            declare
               H : constant Float := (if Sd = Left then 3.14159265 else 0.785398);
               Y : constant Vec3 := (-Cos (H), -Sin (H), 0.0);
               Base : constant Frame := (Cross (Y, Up), Y, Up, Centre);
               --  The middle-door plan leaves 16.25 cm from centre to
               --  post. With a left door it is just 5 cm.
               Gap : constant Float := (if abs Aisle = 1 then 0.1625 else 0.05);
               Sign : constant Float := (if Aisle < 0 then -1.0 else 1.0);
               Feet : constant Vec3 := Centre +
                 (if Aisle /= 0 then Y * (if abs Aisle in 1 | 3 then 0.60 else 0.50) +
                    Base.X * (Sign *
                                (if abs Aisle = 1 then 0.18 elsif abs Aisle = 2 then 0.29 else 0.54))
                  elsif Sd = Left then Y * 0.91 else Base.X * 0.14 + Y * 0.86);
               Angle : constant Float := (if Sd = Left then 0.785398 else 0.0);
               Shown : constant Vec3 := (-Cos (H + Angle), -Sin (H + Angle), 0.0);
               G : Genome := Random_Genome (Derive (4112, U64 (Height * 100.0)));
               Off : constant Side := (if Sd = Left then Right else Left);
               I : Positive;
            begin
               CS.Clear;
               G.Height := Height;
               G.Age := 35.0;
               G.Hand := Sd;
               I := CS.Spawn_Driven (G, (Forester, False, False), Feet, H + 2.4);
               for J in -1 .. 100 loop
                  declare
                     T : constant Float := (if J = -1 then 0.50 else Float (J) / 100.0);
                     W : constant EQ.Hand_Work :=
                       (Kind => EQ.Bank_Hearth, Target => Centre, Tray => Y, Progress => T, others => <>);
                     Lid : constant Frame := CP.Hearth_Cover_At (Base, T);
                     Grip : constant Vec3 := Lid.O + Lid.Z * CP.Hearth_Handle_M;
                     F : Frames;
                  begin
                     CS.Drive (I, Feet, CS.Pick, Centre, Log => True, Shoulder => True,
                               Tools => (True, EQ.Empty, W));
                     CS.Turn_About (I, Centre, Angle);
                     CS.Update ((if J = -1 then 0.0 else 0.04), Eye);
                     CS.Submit;
                     F := CS.Frames_Home (I);
                     if Aisle /= 0 then
                        for B of F loop
                           --  Range swept by a return in the allowed house depths.
                           if Dot (B.O - Centre, Y) in 0.425 .. 1.25 then
                              Timber := Float'Min (Timber, Dot (B.O - Centre, Base.X) * Sign + Gap);
                           end if;
                        end loop;
                     end if;
                     for Hand in Side loop
                        Miss := Float'Max (Miss, Length (Palm (F, Hand) - CS.Posed (I).Hand (Hand)));
                     end loop;
                     if T in 0.16 .. 0.85 then
                        declare
                           D : constant Vec3 := Palm (F, Off) - Grip;
                        begin
                           Handle := Float'Max (Handle, Length (D - Lid.X * Dot (D, Lid.X)));
                           Headroom := Float'Min (Headroom, F (Head).O.Z - Grip.Z);
                        end;
                     elsif J = 100 then
                        Standing := Standing and then F (Pelvis).O.Z > Centre.Z + Height * 0.42;
                     end if;
                     if T = CP.Hearth_Fed then
                        declare
                           Log : constant Frame := Castle.Hand_Tools.Hearth_Fuel (CS.Frames_Of (I), Sd, Shown);
                           Goal : constant Vec3 := Centre + Shown * CP.Hearth_Fuel_At.Y + Up * CP.Hearth_Fuel_At.Z;
                        begin
                           Fuel := Float'Max (Fuel, Length (Log.O + Up * 0.025 - Goal));
                        end;
                     end if;
                     Visible := Visible and then CF.Box_Count = Boolean'Pos (T < CP.Hearth_Fed);
                  end;
               end loop;
            end;
         end loop;
      end loop;
   end loop;
   Check (Timber > 0.06, "joints clear of the passage return by " & Img (Timber, 3) & " m");
   CS.Clear;
   CS.Set_Ground_Source (null);
   Check (Miss < 0.018, "banking both palms, worst reach error " & Img (Miss, 3) & " m");
   Check (Handle < 0.012, "free hand on the rising cover, worst error " & Img (Handle, 3) & " m");
   Check (Visible and then Fuel < 0.012, "one split to hearth, handoff error " & Img (Fuel, 3) & " m");
   Check (Standing and then Headroom > 0.1, "head above grip " & Img (Headroom, 3) & " m and stood up");
end Check_Hearth;
