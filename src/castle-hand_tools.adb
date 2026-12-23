with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Props;
with Castle.Fish_Stock;

package body Castle.Hand_Tools is
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Hand : constant array (Side) of Bone := [Hand_L, Hand_R];
   Sign : constant array (Side) of Float := [-1.0, 1.0];
   Other : constant array (Side) of Side := [Right, Left];
   function Palm (F : Frames; Sd : Side) return Vec3 is
     (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);

   function Ease (T : Float) return Float is
      X : constant Float := Float'Min (1.0, Float'Max (0.0, T));
   begin
      return X * X * (3.0 - 2.0 * X);
   end Ease;

   function Stir_Point (Work : Hand_Work) return Vec3 is
      A : constant Float := Work.Progress * 2.0 * Ada.Numerics.Pi;
   begin
      return Work.Target + (0.095 * Cos (A), 0.095 * Sin (A), -0.035 + 0.015 * Sin (2.0 * A));
   end Stir_Point;

   function Pick_Point (Grip : Frame) return Vec3 is
     (Grip.O + Grip.Z * Castle.Props.Pick_Eye_M + Grip.Y * Castle.Props.Pick_Point_M);

   function Sickle_Edge (Grip : Frame) return Vec3 is
     (Grip.O + Grip.Z * Castle.Props.Sickle_Edge_M + Grip.X * Castle.Props.Sickle_In_M);

   --  Sweep the hook inward across the stems. Its inside edge, the
   --  centre of the handle and the wrist all follow the same rotation.
   function Hook_At (Palm : Vec3; Heading : Float; Dom : Side; T : Float) return Frame is
      Sweep : constant Float := Ease ((T - 0.16) / 0.64);
      A : constant Float := Heading - Sign (Dom) * (0.65 - 0.78 * Sweep);
      Pitch : constant Float := 0.28 + 0.41 * Sweep;
      Z : constant Vec3 := (Cos (A) * Cos (Pitch), Sin (A) * Cos (Pitch), -Sin (Pitch));
      X : constant Vec3 := (-Sin (A) * Sign (Dom), Cos (A) * Sign (Dom), 0.0);
   begin
      return (X, Cross (Z, X), Z, Palm);
   end Hook_At;

   function Leading_Point (Shaft : Vec3) return Vec3 is
      Across : constant Vec3 := Cross (Up, Shaft);
   begin
      return Normalize (Cross (Across, Shaft));
   end Leading_Point;

   --  The two measures make one dip. Tip the open rim under first,
   --  right the pail as it fills, then lift the weight by the dowel.
   function Depth (W : Hand_Work) return Float is
     (if W.Amount = 0 then Ease (W.Progress / 0.90) else 1.0 - Ease ((W.Progress - 0.15) / 0.85));
   function Tip (W : Hand_Work) return Float is
     (if W.Amount = 0 then 0.86 * Ease ((W.Progress - 0.25) / 0.60) else 0.86 * (1.0 - Ease (W.Progress / 0.48)));

   procedure Work_Source (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work) is separate;

   function Towards_Bed (W : Hand_Work) return Float is
     (if W.Kind = Stow_Stones then W.Progress elsif W.Kind = Unload_Stones then 1.0 - W.Progress else 0.0);

   function Stone_At_Rail (Held, Rest : Frame; Clear_Z : Float; Work : Hand_Work; J : Positive) return Frame is
      C : constant Vec3 := Castle.Props.Stone_In_Tray (J);
      Start : constant Vec3 := Held.O + Held.X * C.X + Held.Y * C.Y + Held.Z * (0.02 - Castle.Props.Tray_Grip);
      --  The far pair clears the rim first. Bring the stones over
      --  the board before letting them settle into their separate rows.
      T : constant Float := Towards_Bed (Work) - (if C.Y > 0.0 then 0.0 else 0.095);
      Rise : constant Float := Ease ((T - 0.23) / 0.20);
      Slide : constant Float := Ease ((T - 0.40) / 0.37);
      Drop : constant Float := Ease ((T - 0.74) / 0.16);
      High : constant Float := Float'Max (Clear_Z + 0.025, Start.Z + 0.16);
      Here : Vec3 := Start + (Rest.O - Start) * Slide;
      X, Z : Vec3;
   begin
      Here.Z := Start.Z + (High - Start.Z) * Rise + (Rest.O.Z - High) * Drop;
      Z := Normalize (Held.Z + (Up - Held.Z) * Rise);
      X := (if Dot (Held.X, Rest.X) < 0.0 then Rest.X * (-1.0) else Rest.X);
      X := Normalize (Held.X + (X - Held.X) * Slide);
      return (X, Cross (Z, X), Z, Here);
   end Stone_At_Rail;

   Fish_Clear_M : constant := 0.07;   --  the palms with whole fish over the top of a cart's side board

   function Over_Side (Feet, Across, Cart : Vec3; Aboard : Float) return Hand_Work is
      Push : constant Float := Ease (Aboard / 0.42) - Ease ((Aboard - 0.68) / 0.32);
      Rim  : constant Vec3 := Feet + Across * 0.54;
   begin
      return (Kind => Carry_Food, Food => River_Fish, Tray => Cart,
              Progress => Float'Max (0.0, Float'Min (1.0, 1.0 - Push)),
              Target => (Rim.X, Rim.Y, Cart.Z + Castle.Props.Cart_Side_M + Fish_Clear_M), others => <>);
   end Over_Side;

   procedure Move_Stones (R : Rig; P : in out Pose; Work : Hand_Work) is
      Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      Floor : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
      Wall : constant Boolean := Work.Kind = Lay_Stone;
      Target : constant Vec3 := (if Wall then Work.Tray else Work.Target);
      Down : constant Float :=
        (if Wall then Ease (Work.Progress / Grounded)
         elsif Work.Kind in Carry_Stones | Rail_Stones then 0.0
         elsif Work.Kind = Set_Stones then Ease (Work.Progress / 0.94)
         elsif Work.Amount = 0 then Ease (Work.Progress)
         else 1.0 - Ease (Work.Progress));
      Low : constant Float := Down * Ease ((Floor + 0.70 - Target.Z) / 0.70);
      Half : Float := Castle.Props.Tray_Half;
      Grip : Vec3;
   begin
      --  Carry the weight close to the body. Keep both hands level as
      --  the knees bend. A high stack needs less of a crouch.
      P.Lean := 0.12 + 0.63 * Low;
      P.Bend := 0.05 + 0.23 * Low;
      P.Twist := 0.0;
      P.Pelvis.Z := Float'Min (P.Pelvis.Z, Floor + R.Hip - 0.40 * Low);
      --  Stand up for the top rows under a cover. The usual pickup
      --  crouch would leave a short worker reaching above the shoulder.
      P.Pelvis.Z := P.Pelvis.Z + Down * Ease ((Target.Z - Floor - 0.60) / 0.45)
        * (Floor + R.Hip - 0.07 - P.Pelvis.Z);
      Grip := P.Pelvis + Fw * 0.39 + Up * 0.08;
      if Work.Kind in Rail_Stones or else (Work.Kind = Carry_Stones and then Dot (Work.Tray, Work.Tray) > 0.0) then
         declare
            D : constant Vec3 := Work.Tray - P.Pelvis;
            Near : constant Float := (if Work.Kind in Rail_Stones then 1.0
              else Ease ((2.05 - Sqrt (D.X * D.X + D.Y * D.Y)) / 0.75));
            Board : constant Float := (if Work.Kind in Rail_Stones then Target.Z else Work.Tray.Z + Castle.Props.Cart_Side_M);
            Push : constant Float := Ease (Towards_Bed (Work) / 0.42) - Ease ((Towards_Bed (Work) - 0.68) / 0.32);
            Raised : constant Float := Board + Castle.Props.Tray_Grip + 0.02 + Push * 0.04;
            Chest : Frame;
            Span : constant Float := 0.97 * (R.Upper_Arm + R.Forearm + Px);
            Ahead : Float := 0.39 + 0.13 * Near + 0.11 * Push;
         begin
            P.Lean := P.Lean - 0.09 * Near + 0.065 * Push;
            P.Bend := P.Bend - 0.035 * Near;
            --  Look up with a tray that comes level with the face.
            P.Look_Pitch := 0.10 + 0.10 * Push - 0.44 * Near * Ease ((Raised - Floor - 0.73 * R.Height) / 0.34);
            Chest := Chest_Frame (R, P);
            Grip.Z := Grip.Z + Near * Float'Max (0.0, Raised - Grip.Z);
            --  Keep the handles level and in reach for both arms on
            --  either side of a quarter-metre step.
            for Sd in Side loop
               declare
                  J : constant Vec3 := R.Joint (if Sd = Left then Upper_Arm_L else Upper_Arm_R);
                  Shoulder : constant Vec3 := Chest.O + Chest.X * J.X + Chest.Y * J.Y + Chest.Z * J.Z;
                  Delta_R : constant Float := Dot (Shoulder - P.Pelvis, Rt) - Sign (Sd) * Half;
                  Room : constant Float := Span ** 2 - Delta_R ** 2 - (Grip.Z - Shoulder.Z) ** 2;
               begin
                  Ahead := Float'Min (Ahead, Dot (Shoulder - P.Pelvis, Fw) + Sqrt (Float'Max (0.0, Room)));
               end;
            end loop;
            Grip := Grip + Fw * (Ahead - 0.39);
         end;
      elsif Down > 0.0 then
         declare
            D : constant Vec3 := Target - P.Pelvis;
            Flat : constant Vec3 := (D.X, D.Y, 0.0);
            Reach : constant Float := Sqrt (Dot (Flat, Flat));
            Place : Vec3 := P.Pelvis
              + (if Reach < 0.01 then Fw * 0.34
                 else Flat * (Float'Max (0.34, Float'Min (0.62, Reach)) / Reach));
         begin
            Place.Z := Float'Max (Floor, Float'Min (Floor + 1.05, Target.Z)) + Castle.Props.Tray_Grip;
            Grip := Grip + (Place - Grip) * Down;
         end;
      end if;
      if Wall and then Work.Progress >= Grounded and then Work.Amount > 0 then
         --  Take just the last stone and clear the rim before reaching
         --  over the wall. The rest wait in the tray by the boots.
         declare
            C : constant Vec3 := Castle.Props.Stone_In_Tray (Work.Amount);
            Start : constant Vec3 := Work.Tray + Rt * C.X + Fw * C.Y + Up * C.Z;
            Hold : constant Float := Ease ((Work.Progress - Grounded) / (Taken - Grounded));
            Lay : constant Float := Ease ((Work.Progress - Taken) / (0.94 - Taken));
            Arc : constant Float := Sin (Ada.Numerics.Pi * Lay);
            Edge : Vec3 := Work.Tray + Fw * 0.26;
         begin
            Edge.Z := Float'Max (Floor, Float'Min (Floor + 0.55, Work.Target.Z)) + 0.075;
            Grip := Grip + (Start - Grip) * Hold;
            Grip := Grip + (Edge - Grip) * Lay + Up * (0.16 * Arc);
            Half := Half + (0.10 - Half) * Hold;
            --  Rise with the weight so the hands clear the face. Stay
            --  a little higher to meet the next course on a slope.
            P.Pelvis.Z := P.Pelvis.Z - 0.09 * Hold + 0.14 * Arc + 0.78 * (Edge.Z - Floor - 0.075) * Lay;
            P.Lean := P.Lean - 0.23 * Arc - 0.19 * (Edge.Z - Floor - 0.075) * Lay;
            P.Look_Pitch := 0.22;
         end;
      end if;
      P.Reach := [others => True];
      P.At_Palm := True;
      P.Grip := [others => 0.0];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      for Sd in Side loop
         P.Hand (Sd) := Grip + Rt * (Sign (Sd) * Half);
      end loop;
   end Move_Stones;

   --  Slide the crock between the pad and the near board. The hands
   --  open as the weight settles, and close after drawing it near.
   function Released (W : Hand_Work) return Float is
     (case W.Kind is
         when Stow_Crock => Ease ((W.Progress - 0.74) / 0.26),
         when Unload_Crock => 1.0 - Ease (W.Progress / 0.26),
         when Set_Crock => Ease ((W.Progress - 0.84) / 0.16),
         when others => 0.0);

   procedure Move_Crock (R : Rig; P : in out Pose; Work : Hand_Work) is
      Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      Floor : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
      At_Bed : constant Boolean := Work.Kind in Stow_Crock | Unload_Crock;
      Down : constant Float :=
        (case Work.Kind is
            when Fill_Crock   => 1.0 - Ease (Work.Progress),
            when Stow_Crock   => Ease (Work.Progress / 0.74),
            when Unload_Crock => Ease ((1.0 - Work.Progress) / 0.74),
            when Set_Crock    => Ease (Work.Progress / 0.84),
            when others       => 0.0);
      Low : constant Float := Down * Ease ((Floor + 1.16 - Work.Target.Z) / 0.86);
      C : Frame;
      Mid, Grip, Goal : Vec3;
      Reach : constant Float := (R.Upper_Arm + R.Forearm + Px) * 0.94;
      Span : Float := Reach;
   begin
      P.Lean := 0.07 + 0.34 * Down + 0.32 * Low;
      P.Bend := 0.03 + 0.24 * Low;
      P.Twist := 0.0;
      P.Look_Pitch := 0.10 + 0.26 * Down;
      P.Pelvis.Z := Float'Min (P.Pelvis.Z, Floor + R.Hip - 0.47 * Low);
      C := Chest_Frame (R, P);
      Mid := C.O + C.Z * R.Joint (Upper_Arm_L).Z;
      Grip := Mid + Fw * 0.315 - Up * (R.Height * 0.16);
      Goal := Work.Target - Fw * (if At_Bed then 0.29 else 0.0);
      Goal := Mid + Fw * Float'Max (0.235, Dot (Goal - Mid, Fw)) + Up * (Goal.Z - Mid.Z);
      Grip := Grip + (Goal - Grip) * Down + Up * (0.12 * Sin (Ada.Numerics.Pi * Down));

      --  Lift before meeting the wheel. Keep the foot of the pot
      --  above the side board until it can drop inside the bed.
      if At_Bed or else Work.Kind = Carry_Crock then
         declare
            D : constant Vec3 := Work.Tray - P.Pelvis;
            Near : constant Float := (if At_Bed then 1.0
              else Ease ((2.05 - Sqrt (D.X * D.X + D.Y * D.Y)) / 0.75));
            High : constant Float := Work.Tray.Z + (1.05 - 0.865) + 0.06 + Crock_Grip_M;
         begin
            Grip.Z := Grip.Z + Near * Float'Max (0.0, High - Grip.Z);
         end;
      end if;

      --  Shorten the common reach before solving the two arms. A
      --  shorter handler keeps the same level span between the ears.
      for Sd in Side loop
         declare
            J : constant Vec3 := R.Joint (if Sd = Left then Upper_Arm_L else Upper_Arm_R);
            Shoulder : constant Vec3 := C.O + C.X * J.X + C.Y * J.Y + C.Z * J.Z;
            Offset : constant Float := Length (Shoulder - Mid - Rt * (Sign (Sd) * Crock_Half_M));
         begin
            Span := Float'Min (Span, Reach - Offset);
         end;
      end loop;
      if Length (Grip - Mid) > Span then
         --  Preserve height first over a rail. Leave room in front
         --  of the face even on the low side of a step.
         if At_Bed or else Work.Kind = Carry_Crock then
            declare
               Vertical : constant Float := Float'Min (Span * 0.86, Float'Max (-Span * 0.86, Grip.Z - Mid.Z));
            begin
               Grip := Mid + Fw * Sqrt (Span * Span - Vertical * Vertical) + Up * Vertical;
            end;
         else
            Grip := Mid + Normalize (Grip - Mid) * Span;
         end if;
      end if;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Elbows := [others => 0.68];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
      for Sd in Side loop
         P.Hand (Sd) := Grip + Rt * (Sign (Sd) * Crock_Half_M);
      end loop;
   end Move_Crock;

   --  The quiver peg is to the left of the bow. Use the nearer
   --  hand for each piece, including for a left-handed hunter.
   function At_Bows (Work : Hand_Work) return Boolean is
     (Work.Which = Bow and then Work.Kind in Take_Tool | Return_Tool);

   Fuel_Grip : constant := 0.105;
   procedure Bank_Fire (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work) is separate;

   function Hearth_Fuel (F : Frames; Dom : Side; Inward : Vec3) return Frame is
      Y : constant Vec3 := Normalize (Inward);
      X : constant Vec3 := Cross (Y, Up);
      Centre : constant Vec3 := Palm (F, Dom) + X * (Sign (Dom) * Fuel_Grip);
   begin
      --  A split 34 by 7 by 5 cm. Log's origin is underneath.
      return (X * 0.34, Y * 0.35, Up * 0.25, Centre - Up * 0.025);
   end Hearth_Fuel;

   procedure Reach (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work) is
      Off : constant Side := Other (Dom);
      Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      T : constant Float := Work.Progress;
      Span : constant Float := R.Upper_Arm + R.Forearm;
      Goal : Points;
      F : Frames;
      function Ground return Float is (Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle);
      Low_Pail : constant Boolean := Work.Kind in Take_Tool | Return_Tool and then Work.Which = Bucket
        and then Work.Target.Z < Ground + 0.65;
      function To_Tool return Float is
        (if Work.Kind not in Take_Tool | Unhook_Tool then Ease (T / 0.94)
         elsif T < 0.55 then Ease (T / 0.55)
         else 1.0 - Ease ((T - 0.55) / 0.45));
   begin
      if Work.Kind = Free then
         return;
      elsif Work.Kind = Bank_Hearth then
         Bank_Fire (R, P, Dom, Work);
         return;
      elsif Work.Kind in Crock_Work then
         Move_Crock (R, P, Work);
         return;
      elsif Work.Kind in Stone_Handling then
         Move_Stones (R, P, Work);
         return;
      elsif Work.Kind in Strike_Stone | Dip_Bucket | Reap_Straw then
         Work_Source (R, P, Dom, Work);
         return;
      end if;
      if Low_Pail then
         --  The pails by a folded rack stand on the floor. Crouch
         --  between parted knees and turn the shoulder over the bail.
         declare
            Low : constant Float := To_Tool * Ease ((Ground + 0.65 - Work.Target.Z) / 0.36);
            Far : constant Float := Ease ((Dot (Work.Target - P.Pelvis, Fw) - 0.43) / 0.38);
         begin
            P.Pelvis := P.Pelvis + Fw * (0.13 * Far * Low);
            P.Pelvis.Z := Float'Min (P.Pelvis.Z, Ground + R.Hip * (1.0 - Low * 0.53));
            P.Lean := P.Lean + (0.70 + 0.18 * Far - P.Lean) * Low;
            P.Bend := P.Bend + (0.22 - P.Bend) * Low;
            P.Twist := P.Twist + (0.21 * Sign (Dom) - P.Twist) * Low;
            P.Knee_Out := 0.70 * Low;
            P.Look_Pitch := P.Look_Pitch + (0.18 - P.Look_Pitch) * Low;
         end;
      elsif Work.Kind in Give_Tool | Receive_Tool then
         --  Stand upright to meet the other worker at arm's length.
         P.Lean := 0.0;
         P.Bend := 0.0;
         P.Look_Pitch := Float'Min (P.Look_Pitch, 0.22);
      elsif Work.Kind in Seed_Work then
         P.Look_Pitch := (if Work.Kind = Fill_Pouch then 0.4 else 0.16);
         P.Lean := (if Work.Kind = Fill_Pouch then 0.52 * Sin (Ada.Numerics.Pi * T) else 0.07);
         P.Bend := (if Work.Kind = Fill_Pouch then 0.21 * Sin (Ada.Numerics.Pi * T) else 0.0);
      elsif Work.Kind in Hang_Tool | Unhook_Tool | Fit_Shelf then
         --  Face the upper peg without ducking into the rising hand.
         P.Lean := 0.13;
         P.Bend := 0.0;
         P.Look_Pitch := Float'Min (P.Look_Pitch, 0.16);
      end if;
      --  For a low basket the knees do the lowering. Rise again while
      --  bringing the food to the chest. A barrel needs very little bend.
      if Work.Kind in Lift_Food | Carry_Food then
         declare
            Down : constant Float := (if Work.Kind = Lift_Food then Ease (T / 0.80) else 1.0 - Ease (T));
            Floor : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
            --  Measure from standing height, even on the way back up.
            Drop : constant Float := (Floor + R.Hip - Work.Target.Z + 0.21) / 0.92;
            Low : constant Float := Down * Float'Max (0.0, Float'Min (1.0, Drop));
         begin
            --  Reach forward for a hanging cut. The usual stoop for a
            --  low stack brings the shorter cooks' faces into their hands.
            if Work.Food = Red_Meat and then Work.Target.Z > Floor + 0.90
              and then (Work.Kind = Lift_Food or else T < 1.0)
            then
               P.Lean := 0.10;
               P.Bend := 0.0;
               P.Look_Pitch := Float'Min (P.Look_Pitch, 0.18);
            end if;
            P.Pelvis.Z := Float'Min (P.Pelvis.Z, Floor + R.Hip - Low * 0.46);
            P.Lean := Float'Max (P.Lean, Low * 0.80);
            P.Bend := Float'Max (P.Bend, Low * 0.26);
         end;
      end if;
      declare
         C : constant Frame := Chest_Frame (R, P);
         Mid : constant Vec3 := C.O + C.Z * R.Joint (Upper_Arm_L).Z;
         Rest : constant Vec3 := Mid + Fw * (Span * 0.57) - Up * (Span * 0.57);
         Belt : constant Vec3 := P.Pelvis + Rt * (Sign (Dom) * 0.24) + Fw * 0.17 + Up * 0.06;
         Point : Vec3 := Rest;
      begin
         case Work.Kind is
            when Free | Strike_Stone | Dip_Bucket | Reap_Straw | Stone_Handling | Crock_Work | Bank_Hearth => null;
            when Seed_Work =>
               --  The off hand holds the mouth of the bag. Reach
               --  across, dip into the seed, then open the working arm.
               declare
                  Outward : constant Vec3 := Rt * Sign (Dom);
                  Rim : constant Vec3 := Rest - Outward * 0.19 - Up * 0.02;
                  Take : constant Vec3 := Rim + Outward * 0.11;
                  Home : constant Vec3 := Rest + Outward * 0.10 - Up * 0.04;
               begin
                  Goal (Off) := Rim;
                  Goal (Dom) := Home;
                  if Work.Kind = Fill_Pouch then
                     Goal (Dom) := Home + (Work.Target - Home) * Ease (T / 0.53)
                       + (Take - Work.Target) * Ease ((T - 0.53) / 0.36)
                       + (Home - Take) * Ease ((T - 0.89) / 0.11);
                  elsif Work.Kind = Scatter_Seed then
                     declare
                        Sweep : constant Float := Ease ((T - 0.33) / 0.36);
                        Throw : constant Vec3 := Mid + Fw * (0.73 * Span) + Outward * 0.42 - Up * 0.22;
                     begin
                        Goal (Dom) := Home + (Take - Home) * Ease (T / 0.27)
                          + (Throw - Take) * Sweep + (Home - Throw) * Ease ((T - 0.69) / 0.31)
                          + Up * (0.10 * Sin (Ada.Numerics.Pi * Sweep)
                                  + 0.06 * Sin (Ada.Numerics.Pi * Ease (T / 0.27)));
                     end;
                  end if;
               end;
            when Service_Tool =>
               --  Turn the handle across the body, run the free hand
               --  down its length, then seat it back at the hook.
               declare
                  Lift : constant Float := Ease (Float'Min (T, 1.0 - T) / 0.12);
                  Sweep : constant Float := Sin (12.0 * Ada.Numerics.Pi * T);
                  Grip : constant Vec3 := Rest + Rt * (Sign (Dom) * 0.12) + Up * 0.16 - Fw * 0.10;
                  Shaft : constant Vec3 := Normalize (Rt * (Sign (Dom) * Lift)
                    + Up * (1.0 - Lift * (0.85 + 0.12 * Sweep)));
               begin
                  Goal (Dom) := Work.Target + (Grip - Work.Target) * Lift;
                  Goal (Off) := Goal (Dom) - Shaft * (0.09 + Lift * (0.09 + 0.065 * Sweep));
               end;
            when Fit_Shelf =>
               --  The off hand supports the backboard. Press the
               --  two pegs home in turn, then let go of the shelf.
               declare
                  Both : constant Float := Ease (T / Shelf_Turn);
                  Hold : constant Float := 1.0 - Ease ((T - 0.89) / 0.11);
               begin
                  for Sd in Side loop
                     declare
                        Offset : constant Float := Sign (Sd) * Hook_Spacing * 0.5;
                        Press : constant Float := (T - (if Sd = Dom then 0.57 else 0.77)) / 0.10;
                        Peg : constant Vec3 := Work.Target + Rt * Offset - Fw * (0.045 * Ease (abs Press));
                        Start : constant Vec3 := Rest + Rt * Offset +
                          (if Sd = Off then Up * 0.22 - Fw * 0.10 + Rt * (Sign (Sd) * 0.12)
                           else (0.0, 0.0, 0.0));
                     begin
                        Goal (Sd) := Start + (Peg - Start) * Both * Hold;
                     end;
                  end loop;
               end;
            when Carry_Tool =>
               Goal (Dom) := Rest + Rt * (Sign (Dom) * 0.20);
               Goal (Off) := Belt - Rt * (Sign (Dom) * 0.5);
            when Take_Tool | Return_Tool | Give_Tool | Receive_Tool | Hang_Tool | Unhook_Tool =>
               declare
                  Amount : constant Float := To_Tool;
               begin
                  if Work.Kind in Give_Tool | Receive_Tool then
                     Point := Rest + Rt * (Sign (Dom) * 0.20);
                  else
                     Point := Belt;
                  end if;
                  if At_Bows (Work) then
                     for Sd in Side loop
                        Point := P.Pelvis + Rt * (Sign (Sd) * 0.24) + Fw * 0.17 + Up * 0.06;
                        Goal (Sd) := Point + ((if Sd = Left then Work.Quiver else Work.Target) - Point) * Amount
                          + Up * (0.5 * Amount * (1.0 - Amount));
                     end loop;
                  else
                     Goal (Dom) := Point + (Work.Target - Point) * Amount + Up * (0.5 * Amount * (1.0 - Amount));
                     Goal (Off) := Rest + Rt * (Sign (Off) * 0.21) - Up * 0.09;
                  end if;
               end;
            when Stir_Pot =>
               declare
                  Tip : constant Vec3 := Stir_Point (Work);
                  Grip : constant Vec3 := Rest + Rt * (Sign (Dom) * 0.18) + Up * 0.10;
               begin
                  Goal (Dom) := Tip + Normalize (Grip - Tip) * Castle.Props.Ladle_Length;
                  Goal (Off) := P.Pelvis + Rt * (Sign (Off) * 0.23) + Fw * 0.13 + Up * 0.1;
               end;
            when Lift_Food | Carry_Food | Tip_Food =>
               if Work.Kind = Lift_Food then
                  Point := Rest + (Work.Target - Rest) * Ease (T / 0.95);
               elsif Work.Kind = Carry_Food then
                  Point := Rest + (Work.Target - Rest) * (1.0 - Ease (T));
                  if Work.Food = Red_Meat then
                     --  Lift clear of the rim before drawing the cut in.
                     --  Keep it raised even while the hips are still low.
                     declare
                        Floor : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
                     begin
                        Point.Z := Point.Z + Ease (T) * Float'Max (0.0, Floor + 0.84 - Rest.Z)
                          + 0.08 * Sin (Ada.Numerics.Pi * T);
                     end;
                  elsif Work.Food = River_Fish and then Dot (Work.Tray, Work.Tray) > 0.0 then
                     --  Come up over the side board before the last step
                     --  to the cart, as the stone tray does.
                     declare
                        D : constant Vec3 := Work.Tray - P.Pelvis;
                        Near : constant Float := Ease ((2.05 - Sqrt (D.X * D.X + D.Y * D.Y)) / 0.75);
                        Board : constant Float := Work.Tray.Z + Castle.Props.Cart_Side_M;
                        High : constant Vec3 := Rest + Fw * (0.06 * Near)
                          + Up * (Near * Float'Max (0.0, Board + Fish_Clear_M - Rest.Z));
                        Most : Float;
                     begin
                        Point := High + (Work.Target - High) * (1.0 - Ease (T));
                        if Work.Target.Z > Board then
                           --  Short arms on the low side of a step reach
                           --  less far across it, never lower.
                           Most := Sqrt (Float'Max (0.04, (0.97 * (Span + Px)) ** 2 - 0.02 - (Point.Z - Mid.Z) ** 2));
                           Point := Point - Fw * Float'Max (0.0, Dot (Point - Mid, Fw) - Most);
                        end if;
                        --  Eyes on the pair, or over it where it comes
                        --  level with the face, as with the stone tray.
                        P.Look_Yaw := P.Look_Yaw * (1.0 - Near);
                        P.Look_Pitch := P.Look_Pitch + Near * (0.14 - P.Look_Pitch
                          - 0.44 * Ease ((Point.Z - Ground - 0.73 * R.Height) / 0.34));
                     end;
                  end if;
               else
                  --  Bring a jar's lip over the rim before turning it.
                  Point := Rest + (Work.Target - Fw * (if Work.Food = Honey then 0.14 else 0.23)
                    + Up * 0.21 - Rest) * Ease (T / 0.76);
                  Point := Point + Up * (0.105 * Sin (Ada.Numerics.Pi * T));
               end if;
               for Sd in Side loop
                  Goal (Sd) := Point + Rt * (Sign (Sd) * Width (Work.Food));
               end loop;
         end case;
      end;
      P.Hand := Goal;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
      --  Whoever puts whole fish down eases up again from these palms.
      if Low_Pail or else (Work.Kind = Carry_Food and then Work.Food = River_Fish) then
         P.At_Palm := True;
         return;
      end if;
      --  Aim the palm instead of the wrist. Keep the arm lengths fixed.
      for Pass in 1 .. 2 loop
         Solve (R, P, F);
         for Sd in Side loop
            P.Hand (Sd) := Goal (Sd) + F (Hand (Sd)).Z * Px;
         end loop;
      end loop;
   end Reach;

   function In_Hand (F : Frames; Heading : Float; Dom : Side; Work : Hand_Work) return Frame is
      Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      G : Frame := (Rt, Fw, Up, Palm (F, Dom));
   begin
      if Work.Kind in Seed_Work then
         G.O := Palm (F, Other (Dom)) + Rt * (Sign (Dom) * 0.105);
      elsif At_Bows (Work) then
         G.O := Palm (F, Right);
      elsif Work.Kind in Stone_Handling | Crock_Work then
         G.O := (Palm (F, Left) + Palm (F, Right)) * 0.5;
         G.X := Normalize (Palm (F, Right) - Palm (F, Left));
         G.Y := Normalize (Cross (Up, G.X));
         G.Z := Cross (G.X, G.Y);
         if Work.Kind in Rail_Stones then
            declare
               T : constant Float := Towards_Bed (Work);
               Tip : constant Float := 0.32 * (Ease ((T - 0.20) / 0.34) - Ease ((T - 0.64) / 0.33));
            begin
               G.Y := G.Y * Cos (Tip) - G.Z * Sin (Tip);
               G.Z := Cross (G.X, G.Y);
            end;
         end if;
      elsif Work.Kind = Reap_Straw then
         return Hook_At (Palm (F, Dom), Heading, Dom, Work.Progress);
      elsif Work.Kind = Strike_Stone then
         G.O := Palm (F, Other (Dom));
         G.Z := Normalize (Palm (F, Dom) - G.O);
         G.Y := Leading_Point (G.Z);
         G.X := Cross (G.Y, G.Z);
      elsif Work.Kind = Dip_Bucket then
         G.Z := Up * Cos (Tip (Work)) + Fw * Sin (Tip (Work));
         G.Y := Cross (G.Z, G.X);
      elsif Work.Kind in Stir_Pot | Service_Tool then
         G.Z := Normalize (G.O - (if Work.Kind = Stir_Pot then Stir_Point (Work) else Palm (F, Other (Dom))));
         G.X := Normalize (Cross (Fw, G.Z));
         G.Y := Cross (G.Z, G.X);
      elsif Work.Kind in Carry_Food | Tip_Food then
         G.O := (G.O + Palm (F, Other (Dom))) * 0.5;
         if Work.Kind = Tip_Food then
            declare
               Drop : constant Float := Ease ((Work.Progress - 0.72) / 0.28);
               A : constant Float :=
                 (if Work.Food = Honey then 2.05 * Ease ((Work.Progress - 0.56) / 0.26) else 1.1 * Drop);
            begin
               G.Y := Fw * Cos (A) - Up * Sin (A);
               G.Z := Up * Cos (A) + Fw * Sin (A);
               if Work.Food in Red_Meat | River_Fish then
                  G.O := G.O + (Work.Target - G.O) * Drop;
               end if;
            end;
         end if;
      end if;
      return G;
   end In_Hand;

   procedure Show (F : Frames; Heading : Float; Dom : Side; Work : Hand_Work; Gear : Kit;
                   Building, Drawing_Water : Boolean) is
      Belt : Frame renames F (Pelvis);
      function Stowed (T : Tool) return Boolean is
        (Gear (T) and then not (Work.Kind in Return_Tool | Hang_Tool and then Work.Which = T));
      procedure Hang (T : Tool; Sd : Side) is
         Hook : constant Vec3 := Belt.O + Belt.X * (Sign (Sd) * 0.24) - Belt.Y * 0.10 + Belt.Z * 0.06;
      begin
         if T = Sickle then
            --  The point hangs back, away from the walking thigh.
            Castle.Props.Put_Tool (T, (Belt.Y * (-1.0), Belt.X * (-1.0), Belt.Z * (-1.0), Hook));
         elsif T = Ladle then
            --  Tuck part of the long handle through the belt, with the
            --  bowl back clear of the boots even when the cook crouches.
            declare
               Shaft : constant Vec3 := Belt.Z * 0.8 + Belt.Y * 0.6;
            begin
               Castle.Props.Put_Tool (T, (Belt.X, Cross (Shaft, Belt.X), Shaft, Hook + Shaft * 0.27));
            end;
         else
            Castle.Props.Put_Tool (T, (Belt.X, Belt.Y, Belt.Z, Hook));
         end if;
      end Hang;
   begin
      if Stowed (Builders_Roll) and then not Building then
         Hang (Builders_Roll, Other (Dom));
      end if;
      if Stowed (Ladle) and then Work.Kind /= Stir_Pot then
         Hang (Ladle, Dom);
      end if;
      if Stowed (Sickle) and then Work.Kind /= Reap_Straw then
         Hang (Sickle, Dom);
      end if;
      if Stowed (Pickaxe) and then Work.Kind /= Strike_Stone then
         Hang (Pickaxe, Dom);
      end if;
      if Stowed (Bucket) and then Work.Kind /= Dip_Bucket then
         if Holds_Pail (Gear, Drawing_Water) then
            --  The same hand holds the bail on both legs of the trip.
            declare
               Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
            begin
               Castle.Props.Put_In (Castle.Props.Pail (Drawing_Water),
                                    (Cross (Fw, Up), Fw, Up, Palm (F, Dom) - Up * Castle.Props.Bail_M));
            end;
         else
            Hang (Bucket, Other (Dom));
         end if;
      end if;
      if Work.Kind in Free | Lift_Food | Bank_Hearth then
         return;
      end if;
      declare
         G : Frame := In_Hand (F, Heading, Dom, Work);
      begin
         if Work.Kind in Seed_Work then
            Castle.Props.Put_Pouch (G, (G.X, G.Y, G.Z, Palm (F, Dom)), Work.Food = Grain,
                                    (if Work.Kind = Scatter_Seed then Work.Progress else 0.0));
         elsif Work.Kind in Crock_Work then
            G.O := G.O - G.Z * Crock_Grip_M;
            declare
               Slide : constant Float := Released (Work);
               D : constant Vec3 := Work.Tray - G.O;
               Gap : constant Float := (1.0 - Slide) * Sqrt (D.X * D.X + D.Y * D.Y);
               Fall : constant Float := (if Work.Kind in Stow_Crock | Unload_Crock
                                         then Float'Min (Slide, Ease ((0.36 - Gap) / 0.26)) else Slide);
            begin
               G.O := G.O + (D.X * Slide, D.Y * Slide, D.Z * Fall);
            end;
            Castle.Props.Put_In (Castle.Props.Crock, G);
         elsif Work.Kind = Strike_Stone then
            if Gear (Pickaxe) then
               G.O := G.O + G.Z * (Castle.Props.Pick_Eye_M - Castle.Props.Pick_Hook_M);
               Castle.Props.Put_Tool (Pickaxe, G);
               declare
                  Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
               begin
                  Castle.Props.Put_In (Castle.Props.Stone_Tray (Work.Amount), (Cross (Fw, Up), Fw, Up, Work.Tray));
               end;
            end if;
         elsif Work.Kind = Lay_Stone and then not Holding_Tray (Work) then
            declare
               Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
               Out_Of_Tray : constant Boolean := Work.Progress >= Taken and then Work.Amount > 0;
            begin
               Castle.Props.Put_In (Castle.Props.Stone_Tray (Work.Amount - Boolean'Pos (Out_Of_Tray)),
                                    (Cross (Fw, Up), Fw, Up, Work.Tray));
               if Out_Of_Tray then
                  G.O := G.O - G.Z * 0.075;
                  Castle.Props.Put_In (Castle.Props.Stone, G);
               end if;
            end;
         elsif Work.Kind in Stone_Handling then
            G.O := G.O - G.Z * Castle.Props.Tray_Grip;
            Castle.Props.Put_In (Castle.Props.Stone_Tray (if Work.Kind in Rail_Stones then 0 else Work.Amount), G);
         elsif Work.Kind = Reap_Straw then
            if Gear (Sickle) then
               Castle.Props.Put_Tool (Sickle, G);
               if Gathering_Stems (Work) then
                  Castle.Props.Put_Stretched (Castle.Props.Stems (Work.Food = Grain), Work.Target, Palm (F, Other (Dom)));
               end if;
               if Work.Amount > 0 then
                  declare
                     Thick : constant Float := Sqrt (Float'Min (6.0, Float (Work.Amount)) / 6.0);
                  begin
                     Castle.Props.Put_In (Castle.Props.Sheaf, ((1.0, 0.0, 0.0), (0.0, Thick, 0.0),
                                                              Up * Thick, Work.Tray));
                  end;
               end if;
            end if;
         elsif Work.Kind = Dip_Bucket then
            if Gear (Bucket) then
               G.O := G.O - G.Z * Castle.Props.Bail_M;
               Castle.Props.Put_In (Castle.Props.Pail (Work.Amount > 0), G);
            end if;
         elsif Held (Work) then
            Castle.Props.Put_Tool (Work.Which, G);
            if Work.Which = Bow and then Work.Kind /= Service_Tool then
               --  The quiver travels with the bow on the free hand.
               G.O := Palm (F, (if At_Bows (Work) then Left else Other (Dom))) - Up * Castle.Props.Quiver_Mouth_M;
               Castle.Props.Put_In (Castle.Props.Quiver, G);
            end if;
         elsif Work.Kind = Stir_Pot then
            Castle.Props.Put_In (Castle.Props.Ladle, G);
         elsif Work.Kind in Carry_Food | Tip_Food then
            if Work.Food = Red_Meat then
               G.O := G.O - G.Z * Joint_Grip_M;
               Castle.Props.Put_In (Castle.Props.Joint, G);
            elsif Work.Food = River_Fish then
               Castle.Fish_Stock.Carry (G, Work.Amount);
            elsif Work.Food = Honey then
               G.O := G.O - G.Z * 0.108;
               Castle.Props.Put_In (Castle.Props.Honey_Jar (Covered => Work.Kind /= Tip_Food), G);
               if Work.Kind = Tip_Food and then G.Z.Z < 0.0 then
                  declare
                     Lip : constant Vec3 := G.O + G.Z * 0.192 + G.Y * 0.044;
                  begin
                     if Lip.Z > Work.Target.Z then
                        Castle.Props.Put_Stretched (Castle.Props.Keeper_Tool (Castle.Props.Pouring_Honey),
                                                    Lip, (Lip.X, Lip.Y, Work.Target.Z));
                     end if;
                  end;
               end if;
            else
               G.O := G.O - G.Z * 0.10;
               Castle.Props.Put_In (Castle.Props.Basket_Of
                 (case Work.Food is when Fruit => Castle.Props.Berry_Heap, when Grain => Castle.Props.Grain_Heap,
                      when others => Castle.Props.Vegetable_Heap), G);
            end if;
         end if;
      end;
   end Show;
end Castle.Hand_Tools;
