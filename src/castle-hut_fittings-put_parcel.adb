separate (Castle.Hut_Fittings)
procedure Put_Parcel (Base : Frame; Progress : Float := 0.0) is
   use Ada.Numerics.Elementary_Functions;
   Quarter : constant := Ada.Numerics.Pi * 0.5;
   Packed : constant Boolean := Progress <= 0.0;
   Standing : constant Boolean := Progress >= 1.0;
   Spread : constant Float := Slide (Progress, 0.0, 0.22);
   Angle : constant Float := Lift (Progress);
   Rise : constant Float := Sin (Angle);
   Fold : constant Float := Cos (Angle);
   Bar : constant Vec3 := Front_Bar (Progress);
   function Point (P : Vec3) return Vec3 is (Base.O + Base.X * P.X + Base.Y * P.Y + Base.Z * P.Z);

   --  Apply a single rigid turn to each board. The pieces keep their
   --  skins, end grain, pegs and thickness throughout the fitting.
   function Pose_Of (I : Piece) return Frame is
      D : Part renames Parts (I);
      Sign : constant Float := (if Piece'Pos (I) mod 2 = 0 then -1.0 else 1.0);
      Yaw, Roll, Pitch : Float := 0.0;
      F : Frame;
      M : Vec3 := D.Mounted;
   begin
      if Standing and then I not in Near_Eave | Far_Eave then
         return (Base.X, Base.Y, Base.Z, Point (M));
      end if;
      --  Open the feet and the tray before swinging the paired posts
      --  up from their lower ends. Leave room for the two to pass.
      case I is
         when Foot_L | Foot_R | Low_L .. High_R =>
            Yaw := Sign * Quarter * (1.0 - Spread);
            if I >= Low_L then
               M.Z := D.Packed.Z + (D.Mounted.Z - D.Packed.Z) * Rise;
               if I <= Low_R then
                  M.X := M.X - Sign * 0.262 * Fold;
               end if;
            end if;
         when Front_L .. Back_R =>
            Pitch := -Sign * (Quarter - Angle);
            M.X := Sign * (0.575 - 0.673 * Fold);
            M.Y := M.Y + Sign * 0.027 * (1.0 - Slide (Progress, 0.68, 0.90));
            M.Z := 0.044 + 0.021 * Fold + 0.673 * Rise;
         when Near_Rail =>
            return (Base.X, Base.Y, Base.Z, Point (Bar));
         when Far_Rail =>
            M.Z := D.Packed.Z + (D.Mounted.Z - D.Packed.Z) * Rise;
         when Near_Lip | Far_Lip =>
            Roll := Sign * Quarter * (1.0 - Spread);
         when Lip_L | Lip_R =>
            Pitch := Quarter * (1.0 - Spread);
            Yaw := Sign * Pitch;
         when Tile_1 .. Tile_4 => null;
         when Back_1 .. Back_6 =>
            --  The six slats rise together, turning from flat to
            --  upright as the distance between their centres opens.
            Roll := Quarter - Angle;
            M.Z := M.Z * Rise + (D.Packed.Z - 0.118) * (1.0 - Rise);
         when Near_Eave .. Far_Eave =>
            Roll := -Sign * Arcsin (Sin (Quarter * 0.5) * Rise);
            M.Z := 0.192 + (D.Mounted.Z - 0.192) * Rise;
         when Near_Cap .. Far_Cap =>
            M.Z := 0.204 + (D.Mounted.Z - 0.204) * Rise;
      end case;
      M := D.Packed + (M - D.Packed) * Spread;
      F.X := Base.X * Cos (Yaw) + Base.Y * Sin (Yaw);
      F.Y := Base.Y * Cos (Yaw) - Base.X * Sin (Yaw);
      if Pitch /= 0.0 then
         F.Z := Base.Z * Cos (Pitch) + F.X * Sin (Pitch);
         F.X := Cross (F.Y, F.Z);
      else
         F.Z := Base.Z * Cos (Roll) - F.Y * Sin (Roll);
         F.Y := Cross (F.Z, F.X);
      end if;
      M.Z := Float'Max (M.Z, 0.5 * (D.Size.X * abs F.X.Z + D.Size.Y * abs F.Y.Z + D.Size.Z * abs F.Z.Z));
      F.O := Point (M);
      return F;
   end Pose_Of;

   Timber, Skin : Frames;
   Hooks : Draw.Placements (Hook_Id);
   Bound : constant Natural := Boolean'Pos (Packed);
begin
   if Draw.Figure_Count + 3 + Bound > Draw.Max_Figures then
      return;
   end if;
   for I in Piece loop
      if Group (I) = Trestle then
         Timber (Slot (I)) := Pose_Of (I);
      else
         Skin (Slot (I)) := Pose_Of (I);
      end if;
   end loop;
   Draw.Add (Look (Trestle), Timber);
   Draw.Add (Look (Panels), Skin);

   --  Unlash the five irons, seat them as the rail begins to rise
   --  and swing the shanks down about the top of that same rail.
   declare
      Seat : constant Float := Slide (Progress, 0.0, 0.20);
      Hang : constant Float := Quarter * Slide (Progress, 0.32, 0.64);
      Lip : constant Vec3 :=
        (-0.082 * Cos (Hang), -0.054 + (Bar.Y - 0.004) * Seat,
         0.3045 + (Bar.Z + 0.025 - 0.175 * Sin (Hang) - 0.3045) * Seat);
   begin
      for I in Hook_Id loop
         Hooks (I) := (Base.X * Sin (Hang) - Base.Z * Cos (Hang), Base.Y,
                       Base.Z * Sin (Hang) + Base.X * Cos (Hang), Point (Lip + (Across (I), 0.0, 0.0)));
      end loop;
   end;
   Draw.Add_Rigid (Look (Hanger), Hooks);
   if Packed then
      Draw.Add_Rigid (Look (Ties), [for I in 1 .. 2 =>
        (Base.X, Base.Y, Base.Z, Base.O + Base.X * (if I = 1 then -0.39 else 0.39))]);
   end if;
end Put_Parcel;
