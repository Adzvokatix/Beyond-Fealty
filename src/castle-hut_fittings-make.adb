separate (Castle.Hut_Fittings)
function Make (Kind : Model) return Draw.Look_Id is
   use Castle.Bodies;
   R : Rig;
   Skin : Skin_Pixels := [others => [others => 16#FF00_0000#]];
   Dyes : array (1 .. Max_Boxes) of Finish;
   Joint : Bone := Pelvis;
   Fits : Boolean;

   --  X and Y through the middle, Z at the lower end. World metres.
   procedure Part (Dye : Finish; X, Y, Z, W, D, H : Float;
                   Round : Float := 0.004; Taper : Float := 0.0) is
      Pitch : constant Float :=
        (case Kind is
            when Trestle | Panels => 0.035,
            when Ties => 0.012,
            when Hanger  => 0.005,
            when Catch   => 0.005,
            when Embers  => 0.022,
            when Stand   => 0.014);
      function Texels (Length : Float) return Positive is (Positive (Float'Ceiling (Length / Pitch)));
   begin
      if R.Count = Max_Boxes then
         raise Program_Error with "hut fitting exceeds figure size";
      end if;
      R.Count := R.Count + 1;
      Dyes (R.Count) := Dye;
      R.Boxes (R.Count) :=
        (On => Joint, Lo => (X - W * 0.5, Y - D * 0.5, Z) * (1.0 / Px),
         Size => Vec3'(W, D, H) * (1.0 / Px),
         W => Texels (W), D => Texels (D), H => Texels (H),
         Round => Round / Px, Taper => Taper, Glow => Dye = Hot, others => <>);
   end Part;

   procedure Rack is
   begin
      for I in Piece loop
         if Group (I) = Kind then
            declare
               S : Vec3 renames Parts (I).Size;
            begin
               Joint := Slot (I);
               Part (Parts (I).Dye, 0.0, 0.0, -S.Z * 0.5, S.X, S.Y, S.Z,
                     (if I in Near_Lip .. Far_Cap then 0.002 else 0.005),
                     (if I in Front_L .. Back_R then -0.10 else 0.0));
               if I in Low_L .. High_R then
                  Part (Peg, 0.0, -S.Y * 0.5 - 0.007, -0.011, 0.023, 0.020, 0.022, 0.005);
               elsif I in Near_Cap | Far_Cap then
                  Part (Slat, 0.0, 0.0, 0.006, 1.085, 0.116, 0.006, 0.002);
               end if;
            end;
         end if;
      end loop;
   end Rack;

   procedure Lash is
   begin
      Part (Binding, 0.0, 0.0, 0.0, 0.032, 0.200, 0.004);
      for Sign in Side loop
         Part (Binding, 0.0, (if Sign = Left then -0.097 else 0.097), 0.004, 0.032, 0.006, 0.311);
      end loop;
      Part (Binding, 0.0, 0.0, 0.315, 0.032, 0.200, 0.005);
      Part (Binding, 0.0, -0.097, 0.242, 0.048, 0.006, 0.023);
   end Lash;

   procedure Iron is
   begin
      --  Folded over the top of the rail with the long shank behind
      --  it. The return rises through the mouth, clear of the eye.
      Part (Forged, 0.0, 0.054,  0.175, 0.021, 0.111, 0.014);
      Part (Forged, 0.0, 0.003,  0.136, 0.021, 0.015, 0.044);
      Part (Forged, 0.0, 0.104, -0.023, 0.014, 0.014, 0.205);
      Part (Forged, 0.0, 0.046, -0.025, 0.014, 0.122, 0.014);
      Part (Forged, 0.0, -0.011, -0.019, 0.013, 0.013, 0.053, 0.003, -0.50);
   end Iron;

   procedure Trout is
   begin
      --  One small lake fish. The dorsal ridge, pale jaw, gill
      --  plate and separated rays of the fork read from either side.
      Part (Head,    -0.001, 0.0, -0.070, 0.070, 0.045, 0.066, 0.007, -0.47);
      Part (Silver,   0.006, 0.0, -0.016, 0.033, 0.030, 0.018, 0.004, -0.43);
      Part (Iris,    -0.011, 0.0, -0.041, 0.017, 0.047, 0.017, 0.006);
      Part (Pupil,   -0.011, 0.0, -0.037, 0.010, 0.049, 0.010, 0.004);
      Part (Gill,     0.000, 0.0, -0.072, 0.071, 0.048, 0.013);
      Part (Scales,   0.000, 0.0, -0.192, 0.084, 0.049, 0.126, 0.007, 0.46);
      Part (Fin,     -0.036, 0.0, -0.136, 0.038, 0.013, 0.057, 0.004, -0.53);
      Part (Fin,      0.013, 0.0, -0.117, 0.024, 0.058, 0.034, 0.003, 0.52);
      Part (Fin,      0.027, 0.0, -0.169, 0.024, 0.011, 0.032, 0.003, -0.53);
      Part (Scales,   0.000, 0.0, -0.231, 0.043, 0.027, 0.047, 0.005, 0.50);
      Part (Fin,      0.000, 0.0, -0.261, 0.063, 0.015, 0.038, 0.003, -0.58);
      Part (Fin,     -0.025, 0.0, -0.281, 0.033, 0.014, 0.039, 0.004, -0.45);
      Part (Fin,      0.023, 0.0, -0.278, 0.033, 0.014, 0.036, 0.004, -0.45);
   end Trout;

   procedure Fire_Bed is
      --  Short, uneven coals. Keep the brightest seams mostly
      --  covered, with only a few hot patches through the ash.
      procedure Char (X, Y, W, D, H : Float) is
      begin
         Part (Coal, X, Y, 0.098, W, D, H, 0.019, -0.20);
      end Char;

      procedure Seam (X, Y, W, D : Float) is
      begin
         Part (Hot, X, Y, 0.100, W, D, 0.036, 0.012, -0.15);
      end Seam;
   begin
      Char (-0.356,  0.032, 0.115, 0.251, 0.063);
      Char (-0.300, -0.158, 0.206, 0.108, 0.077);
      Char (-0.214,  0.020, 0.132, 0.196, 0.085);
      Char (-0.122,  0.148, 0.206, 0.078, 0.055);
      Char (-0.062, -0.167, 0.236, 0.103, 0.059);
      Char (-0.041, -0.002, 0.152, 0.140, 0.102);
      Char ( 0.091,  0.094, 0.136, 0.143, 0.064);
      Char ( 0.127, -0.112, 0.091, 0.187, 0.082);
      Char ( 0.249,  0.061, 0.122, 0.208, 0.072);
      Char ( 0.305, -0.146, 0.214, 0.135, 0.079);
      Char ( 0.363,  0.027, 0.080, 0.141, 0.058);
      Seam (-0.289,  0.036, 0.058, 0.126);
      Seam (-0.215, -0.088, 0.204, 0.053);
      Seam (-0.133,  0.017, 0.065, 0.132);
      Seam (-0.029, -0.093, 0.113, 0.079);
      Seam ( 0.036,  0.004, 0.060, 0.107);
      Seam ( 0.170,  0.066, 0.049, 0.137);
      Seam ( 0.234, -0.059, 0.157, 0.066);
      Seam ( 0.314,  0.022, 0.049, 0.072);
   end Fire_Bed;

   procedure Rest is
   begin
      --  Coordinates about the butt on the 10 cm block. The two
      --  forks open towards the aisle, leaving the grip in the clear.
      Part (End_Grain, 0.0, 0.0, -0.10, 0.188, 0.190, 0.100, 0.009);
      --  The little line winder reaches 4 cm behind the cane.
      Part (Post, 0.0, 0.069, -0.003, 0.071, 0.052, 1.322, 0.005, -0.25);
      Part (Binding, 0.0, 0.066, 0.109, 0.077, 0.060, 0.050, 0.005);
      Part (Binding, 0.0, 0.066, 1.168, 0.063, 0.053, 0.041, 0.005);
      for Sign in -1 .. 1 loop
         if Sign /= 0 then
            Part (Peg, Float (Sign) * 0.040, 0.020, 0.044, 0.024, 0.123, 0.031, 0.006);
            Part (Peg, Float (Sign) * 0.037, 0.024, 1.210, 0.024, 0.127, 0.035, 0.006);
         end if;
      end loop;
      Part (Rail, 0.0, 0.055, 1.207, 0.098, 0.037, 0.040);
      Part (Rail, 0.0, 0.055, 0.042, 0.107, 0.037, 0.035);
   end Rest;
begin
   case Kind is
      when Trestle | Panels => Rack;
      when Ties    => Lash;
      when Hanger  => Iron;
      when Catch   => Trout;
      when Embers  => Fire_Bed;
      when Stand   => Rest;
   end case;
   Pack_Nets (R, R.Count, Fits);
   if not Fits then
      raise Program_Error with "hut fitting skin full " & Kind'Image;
   end if;
   for I in 1 .. R.Count loop
      for Side in Face loop
         declare
            X, Y, W, H : Natural;
         begin
            Face_Rect (R.Boxes (I), Side, X, Y, W, H);
            for U in 0 .. W - 1 loop
               for V in 0 .. H - 1 loop
                  Skin (Y + V, X + U) := Paint (Dyes (I), I, Side, U, V, W, H);
               end loop;
            end loop;
         end;
      end loop;
   end loop;
   return Draw.New_Look (R, Skin);
end Make;
