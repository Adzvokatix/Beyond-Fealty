with Ada.Numerics;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;

package body Castle.Poses is

   Pi : constant := Ada.Numerics.Pi;

   function Hive_Tilt (Action : Hive_Work; Phase : Float) return Float is
      T : constant Float := Float'Max (0.0, Float'Min
        (1.0, Float'Min ((Phase - 0.20) / 0.22, (0.86 - Phase) / 0.20)));
   begin
      return (if Action in Check_Comb | Cut_Comb then 0.58 * T * T * (3.0 - 2.0 * T) else 0.0);
   end Hive_Tilt;

   function Rotate (V, Axis : Vec3; Angle : Float) return Vec3 is
      C : constant Float := Cos (Angle);
      S : constant Float := Sin (Angle);
   begin
      --  Rodrigues: v cos + (k x v) sin + k (k . v)(1 - cos)
      return V * C + Cross (Axis, V) * S + Axis * (Dot (Axis, V) * (1.0 - C));
   end Rotate;

   function Turned (F : Frame; Axis : Vec3; Angle : Float) return Frame is
     ((X => Rotate (F.X, Axis, Angle), Y => Rotate (F.Y, Axis, Angle),
       Z => Rotate (F.Z, Axis, Angle), O => F.O));

   function Place (F : Frame; P : Vec3) return Vec3 is
     (F.O + F.X * (P.X * Px) + F.Y * (P.Y * Px) + F.Z * (P.Z * Px));

   function Offset (F : Frame; J : Vec3) return Vec3 is
     (F.O + F.X * J.X + F.Y * J.Y + F.Z * J.Z);

   function Unwrap (Angle, Near : Float) return Float is
     (Angle - 2.0 * Pi * Float'Rounding ((Angle - Near) / (2.0 * Pi)));

   function Yaw_Frame (H : Float; O : Vec3) return Frame is
     ((X => (Sin (H), -Cos (H), 0.0), Y => (Cos (H), Sin (H), 0.0), Z => (0.0, 0.0, 1.0), O => O));

   --  A bone from its joint to the next one down, its forward axis the
   --  pole made square to it.
   function Along (From, To, Pole : Vec3) return Frame is
      Z : constant Vec3 := Normalize (From - To);
      Y : Vec3 := Pole - Z * Dot (Pole, Z);
   begin
      if Dot (Y, Y) < 1.0E-8 then
         Y := Cross (Z, (1.0, 0.0, 0.0));
      end if;
      Y := Normalize (Y);
      return (X => Cross (Y, Z), Y => Y, Z => Z, O => From);
   end Along;

   procedure Two_Bone
     (Root, Target, Pole : Vec3;
      A, B               : Float;
      Mid, Tip           : out Vec3;
      Reached            : out Boolean)
   is
      D : constant Vec3 := Target - Root;
      C : constant Float := Sqrt (Dot (D, D));
   begin
      Reached := C <= A + B;
      if C < 1.0E-5 then
         Mid := Root + Normalize (Pole) * A;
         Tip := Root;
         return;
      end if;
      declare
         Cc : constant Float := Float'Max (abs (A - B) + 1.0E-4, Float'Min (A + B - 1.0E-5, C));
         J  : constant Vec3 := D * (1.0 / C);
         I0 : constant Vec3 := Pole - J * Dot (Pole, J);
         I  : constant Vec3 :=
           (if Dot (I0, I0) > 1.0E-10 then Normalize (I0) else Normalize (Cross (J, (0.0, 0.0, 1.0))));
         T  : constant Float := (Cc * Cc + A * A - B * B) / (2.0 * Cc);   --  along the line, by the law of cosines
         S  : constant Float := Sqrt (Float'Max (0.0, A * A - T * T));    --  and out to the side
      begin
         Mid := Root + J * T + I * S;
         Tip := Root + J * Cc;
      end;
   end Two_Bone;

   function Standing (R : Rig; Ground : Vec3; Heading : Float) return Pose is
      P   : Pose;
      Rt  : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0);
   begin
      P.Pelvis  := Ground + (0.0, 0.0, R.Hip);
      P.Heading := Heading;
      P.Foot (Left)  := Ground + Rt * (-R.Hip_Half) + (0.0, 0.0, R.Ankle);
      P.Foot (Right) := Ground + Rt * R.Hip_Half + (0.0, 0.0, R.Ankle);
      P.Foot_Heading := [others => Heading];
      return P;
   end Standing;

   Upper : constant array (Side) of Bone := [Left => Upper_Arm_L, Right => Upper_Arm_R];
   Fore  : constant array (Side) of Bone := [Left => Forearm_L, Right => Forearm_R];
   Hand  : constant array (Side) of Bone := [Left => Hand_L, Right => Hand_R];
   Thigh : constant array (Side) of Bone := [Left => Thigh_L, Right => Thigh_R];
   Shin  : constant array (Side) of Bone := [Left => Shin_L, Right => Shin_R];
   Foot  : constant array (Side) of Bone := [Left => Foot_L, Right => Foot_R];
   Out_Sign : constant array (Side) of Float := [Left => 1.0, Right => -1.0];   --  spreading turns -Z toward -X on the left

   --  The pelvis and the chest: the two frames everything else hangs from.
   procedure Trunk (R : Rig; P : Pose; Pelvis_F, Chest_F : out Frame) is
      Body_F : Frame := Yaw_Frame (P.Heading, P.Pelvis);
   begin
      --  pelvis: lean forward (up toward forward), then roll
      Body_F := Turned (Body_F, Body_F.X, -P.Lean);
      Body_F := Turned (Body_F, Body_F.Y, P.Tilt);
      Pelvis_F := Body_F;
      Chest_F := Body_F;
      Chest_F.O := Offset (Body_F, R.Joint (Chest));
      Chest_F := Turned (Chest_F, Chest_F.Z, P.Twist);
      Chest_F := Turned (Chest_F, Chest_F.X, -P.Bend);
   end Trunk;

   function Chest_Frame (R : Rig; P : Pose) return Frame is
      Pelvis_F, Chest_F : Frame;
   begin
      Trunk (R, P, Pelvis_F, Chest_F);
      return Chest_F;
   end Chest_Frame;

   --  (as Solve places it)
   function Head_Of (R : Rig; P : Pose; Chest_F : Frame) return Frame is
      H : Frame := Chest_F;
   begin
      H.O := Offset (Chest_F, R.Joint (Head));
      H := Turned (H, H.Z, P.Look_Yaw);
      H := Turned (H, H.X, -P.Look_Pitch);
      return H;
   end Head_Of;

   function Head_Frame (R : Rig; P : Pose) return Frame is
      Pelvis_F, Chest_F : Frame;
   begin
      Trunk (R, P, Pelvis_F, Chest_F);
      return Head_Of (R, P, Chest_F);
   end Head_Frame;

   procedure Solve (R : Rig; P : Pose; F : out Frames) is
   begin
      Trunk (R, P, F (Pelvis), F (Chest));
      F (Head) := Head_Of (R, P, F (Chest));

      for S in Side loop
         declare
            Shoulder : constant Vec3 := Offset (F (Chest), R.Joint (Upper (S)));
         begin
            if P.Reach (S) then
               declare
                  Back : constant Vec3 := F (Chest).Y * (-1.0) + F (Chest).Z * (-0.4)
                    + F (Chest).X * (-0.5 * Out_Sign (S));      --  elbows back, down and out
                  --  (a hand held before the chest: the elbow down by the ribs and out.  Back, with a
                  --  hand near the chest's middle, puts the elbow behind the back and the forearm
                  --  through the body: Pose.Elbows)
                  Down : constant Vec3 := F (Chest).Y * (-0.25) + F (Chest).Z * (-1.0)
                    + F (Chest).X * (-0.9 * Out_Sign (S));
                  E    : constant Float := Float'Max (0.0, Float'Min (1.0, P.Elbows (S)));
                  Pole : constant Vec3 :=
                    (if P.Pole_At (S) /= (0.0, 0.0, 0.0) then P.Pole_At (S)
                     elsif E = 0.0 then Back else Back * (1.0 - E) + Down * E);
                  Elbow, Wrist : Vec3;
                  --  For a two-handed tool, solve to the palm centre. The
                  --  wrist stays one pixel back on the same forearm.
                  Extra : constant Float := (if P.At_Palm then Px else 0.0);
                  Lower : constant Float := R.Forearm + Extra;
                  Ok : Boolean;
               begin
                  if R.Elbow_Out > 0.0 then
                     --  The elbow turns about its outer edge, Elbow_Out off the arm's line on the outside
                     --  of the bend.  From the shoulder to that edge and from it to the wrist are two
                     --  lengths as any two bones are, so the wrist is where it is asked for; the upper
                     --  arm's line then ends Elbow_Out inside the edge, and the forearm's begins
                     --  Elbow_Out inside it, each square to its own bone.
                     declare
                        Hh  : constant Float := R.Elbow_Out;
                        A2  : constant Float := Sqrt (R.Upper_Arm ** 2 + Hh * Hh);
                        B2  : constant Float := Sqrt (Lower ** 2 + Hh * Hh);
                        Edge : Vec3;
                     begin
                        Two_Bone (Shoulder, P.Hand (S), Pole, A2, B2, Edge, Wrist, Ok);
                        declare
                           Sw   : constant Vec3 := Wrist - Shoulder;
                           J    : constant Vec3 :=
                             (if Dot (Sw, Sw) > 1.0E-10 then Normalize (Sw) else (0.0, 0.0, -1.0));
                           Off0 : constant Vec3 := (Edge - Shoulder) - J * Dot (Edge - Shoulder, J);
                           Off1 : constant Vec3 := Pole - J * Dot (Pole, J);
                           Off  : constant Vec3 :=       --  out from the line shoulder to wrist: the outside
                             (if Dot (Off0, Off0) > 1.0E-10 then Off0          --  (the arm straight: the pole's
                              elsif Dot (Off1, Off1) > 1.0E-10 then Off1       --  side, and if the pole lies
                              else F (Chest).X * (-Out_Sign (S)));              --  along the arm, its outer side)
                           E1   : constant Vec3 := Normalize (Edge - Shoulder);
                           E2   : constant Vec3 := Normalize (Wrist - Edge);
                           O1   : constant Vec3 := Normalize (Off - E1 * Dot (Off, E1));
                           O2   : constant Vec3 := Normalize (Off - E2 * Dot (Off, E2));
                           Zu   : constant Vec3 := (E1 * R.Upper_Arm - O1 * Hh) * (1.0 / A2);   --  down the upper arm
                           Nf   : constant Vec3 := (O2 * Lower - E2 * Hh) * (1.0 / B2);     --  out of the forearm
                        begin
                           Elbow := Edge - Nf * Hh;
                           F (Upper (S)) := Along (Shoulder, Shoulder + Zu * R.Upper_Arm, F (Chest).Y);
                           F (Fore (S)) := Along (Elbow, Wrist, F (Chest).Y);
                        end;
                     end;
                  else
                     Two_Bone (Shoulder, P.Hand (S), Pole, R.Upper_Arm, Lower, Elbow, Wrist, Ok);
                     F (Upper (S)) := Along (Shoulder, Elbow, F (Chest).Y);
                     F (Fore (S)) := Along (Elbow, Wrist, F (Chest).Y);
                  end if;
                  F (Hand (S)) := F (Fore (S));
                  F (Hand (S)).O := Wrist + F (Fore (S)).Z * Extra;
               end;
            else
               declare
                  U : Frame := F (Chest);
               begin
                  U.O := Shoulder;
                  U := Turned (U, U.X, P.Swing (S));
                  U := Turned (U, U.Y, Out_Sign (S) * P.Spread (S));
                  F (Upper (S)) := U;
                  declare
                     Fa : Frame := U;
                  begin
                     Fa.O := Offset (U, R.Joint (Fore (S)));
                     if P.Fore_In (S) /= 0.0 then
                        Fa := Turned (Fa, Fa.Y, -Out_Sign (S) * P.Fore_In (S));
                     end if;
                     Fa := Turned (Fa, Fa.X, P.Elbow (S));
                     if R.Elbow_Out > 0.0 then
                        --  (about the outer edge of the elbow: the forearm set off by as far as its own
                        --  outer edge has turned from the upper arm's)
                        declare
                           Zu : constant Vec3 := U.Z * (-1.0);
                           Zf : constant Vec3 := Fa.Z * (-1.0);
                           N  : constant Vec3 := Zu - Zf;
                        begin
                           if Dot (N, N) > 1.0E-6 then
                              declare
                                 Nu0 : constant Vec3 := N - Zu * Dot (N, Zu);
                                 Nf0 : constant Vec3 := N - Zf * Dot (N, Zf);
                              begin
                                 if Dot (Nu0, Nu0) > 1.0E-10 and then Dot (Nf0, Nf0) > 1.0E-10 then
                                    Fa.O := Fa.O + (Normalize (Nu0) - Normalize (Nf0)) * R.Elbow_Out;
                                 end if;
                              end;
                           end if;
                        end;
                     end if;
                     F (Fore (S)) := Fa;
                     F (Hand (S)) := Fa;
                     F (Hand (S)).O := Offset (Fa, R.Joint (Hand (S)));
                  end;
               end;
            end if;
         end;

         --  the hand turned at the wrist: what it holds (along the hand's Z)
         --  swings from along the forearm to upright across it
         if P.Grip (S) > 0.0 then
            declare
               Zo : constant Vec3 := F (Hand (S)).Z;
               Zu : constant Vec3 := (0.0, 0.0, 1.0) - Zo * Zo.Z;
            begin
               if Dot (Zu, Zu) > 1.0E-4 then
                  F (Hand (S)) := Turned (F (Hand (S)), Normalize (Cross (Zo, Zu)),
                                          Float'Min (1.0, P.Grip (S)) * Pi / 2.0);
               end if;
            end;
         end if;

         declare
            Hip   : constant Vec3 := Offset (F (Pelvis), R.Joint (Thigh (S)));
            Basis : constant Frame := Yaw_Frame (P.Heading, Hip);
            Pole  : constant Vec3 := Basis.Y + Basis.X * (P.Knee_Out * (if S = Left then -1.0 else 1.0));
            Knee, Ankle : Vec3;
            Ok    : Boolean;
         begin
            Two_Bone (Hip, P.Foot (S), Pole, R.Thigh, R.Shin, Knee, Ankle, Ok);
            F (Thigh (S)) := Along (Hip, Knee, Pole);
            F (Shin (S)) := Along (Knee, Ankle, Pole);
            F (Foot (S)) := Yaw_Frame (P.Foot_Heading (S), Ankle);
         end;
      end loop;
   end Solve;

end Castle.Poses;
