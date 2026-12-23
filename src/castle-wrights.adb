with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Props; use Castle.Props;

package body Castle.Wrights is
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Sign : constant array (Side) of Float := [-1.0, 1.0];
   Other : constant array (Side) of Side := [Right, Left];
   Hand : constant array (Side) of Bone := [Hand_L, Hand_R];

   function Palm (F : Frames; Sd : Side) return Vec3 is
     (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);

   function Face_At (Tool : Frame; Kind : Operation) return Vec3 is
     (Place (Tool, (if Kind = Dress_Thatch and then Tool.Y.Z > 0.0 then
                       (0.0, Paddle_Face, Paddle_Reach + 1.9)  --  leading ridge under an eave
                    elsif Kind in Lay_Thatch | Dress_Thatch then (0.0, Paddle_Face, Paddle_Reach)
                    elsif Kind = Draw_Pin then (0.0, Jaw_Reach, 0.0)
                    elsif Kind = Hollow_Bowl then (0.0, 0.0, Gouge_Reach)
                    else (0.0, Mallet_Face, Mallet_Reach))));

   --  The work timer already accounts for skill, fatigue and game speed.
   --  Two heavy blows set a post. Shorter taps drive the pegs, and a
   --  thatcher presses the straw down and then combs the finished surface.
   function Phase (Work : Stroke) return Float is
      Beats : constant Float := (case Work.Kind is
                                   when Raise_Gable => 12.0,
                                   when Fit_Rung => Float (Rung_Count),
                                   when Fit_Joint | Hollow_Bowl => 3.0,
                                   when Dress_Thatch | Fit_Handle => 1.0,
                                   when others => 2.0);
      T : constant Float := (if Work.Kind = Raise_Gable then Float'Min (Work.Progress, 0.5) else Work.Progress) * Beats;
   begin
      return T - Float'Floor (T);
   end Phase;

   --  Advance the rails while the mallet lifts. The supporting hand
   --  draws a rung over the far rail and lowers it into the two seats.
   function Ease (T, Start, Stop : Float) return Float is
      U : constant Float := Float'Max (0.0, Float'Min (1.0, (T - Start) / (Stop - Start)));
   begin
      return U * U * (3.0 - 2.0 * U);
   end Ease;

   --  The foot slides toward the wall while the head is hauled up.
   --  Turn the whole triangle together. The same clock drives the
   --  four pulls and the small pauses in the lift between grips.
   function Gable_At (G : Gable; Progress : Float) return End_Points is
      T : constant Float := Float'Max (0.0, (Progress - Pegged) / (1.0 - Pegged));
      Steps : constant Float := Float'Min (4.0, T * 4.0);
      K : constant Float := Float'Floor (Steps);
      --  Let the last pull settle on the payment tick.
      Lifted : constant Float := (K + Ease (Steps - K, 0.0, (if K = 3.0 then 1.0 else 0.58))) * 0.25;
      A : constant Float := 0.5 * Ada.Numerics.Pi * Lifted;
      Half : constant Vec3 := Cross (Up, G.Inward) * G.Half_Span;
      Foot : constant Vec3 := G.Rest + (G.Seat - G.Rest) * Lifted;
      Peak : constant Vec3 := Foot + (G.Inward * Cos (A) + Up * Sin (A)) * G.Rise;
   begin
      return (Foot, Peak, Foot - Half, Foot + Half);
   end Gable_At;

   procedure Show_Gable (G : Gable; Progress : Float) is
      P : constant End_Points := Gable_At (G, Progress);
      Across : constant Vec3 := Cross (Up, G.Inward);
      Along : constant Vec3 := Normalize (P.Crown - P.Centre);
      Face : constant Vec3 := Cross (Along, Across);
      Eye : constant Vec3 := Sheave (G);

      procedure Timber (From, To : Vec3) is
         D : constant Vec3 := To - From;
         X : constant Vec3 := Normalize (Cross (Face, D));
      begin
         --  The stock block runs 10 cm below and 15 cm above its origin.
         Put_In (Post_Block, (X * 1.25, Face * 1.1, D * 4.0, From + D * 0.4));
      end Timber;

      procedure Rest_At (Place : Vec3) is
      begin
         Put_In (Rung_Rest, (G.Inward, Across, Up * ((Gable_Rest_M - 0.0825) / Rest_M),
                             Place - Up * Gable_Rest_M));
      end Rest_At;
   begin
      Rest_At (G.Rest - Across * (G.Half_Span - 0.14) + G.Inward * 0.14);
      Rest_At (G.Rest + Across * (G.Half_Span - 0.14) + G.Inward * 0.14);
      Rest_At (G.Rest + G.Inward * (G.Rise - 0.22));
      --  A temporary spreader holds the heels apart. The wall plate
      --  will take its place at the end of the lift.
      Timber (P.Left_Foot, P.Right_Foot);
      Timber (P.Centre, P.Crown);
      Timber (P.Left_Foot, P.Crown);
      Timber (P.Right_Foot, P.Crown);
      Put_In (Pegged_Joint (True), (Across, Along * (-1.0), Face, P.Crown - Face * 0.005));
      if Progress < Pegged then
         --  Rest the hauling end by the foot of the near support
         --  until the builder frees both hands.
         declare
            End_At : constant Vec3 := Peg (G) + G.Inward * 0.36 + Up * 0.28;
         begin
            Put_Stretched (Lead_Rope, Eye, End_At);
            Put_Stretched (Lead_Rope, End_At, End_At - Up * 1.13);
         end;
      end if;
      --  Couple the two poles over the end posts with a rope sling.
      for J in -1 .. 1 loop
         if J /= 0 then
            declare
               Side_At : constant Vec3 := Across * Float (J);
               Toe : constant Vec3 := G.Seat + Side_At * G.Half_Span - Up * 0.10;
               Tip : constant Vec3 := Eye + Side_At * 0.055;
            begin
               --  Each heel rides up a skid while the sling takes
               --  the crown. Keep the guide below the turning beam.
               declare
                  Bearing : constant Vec3 := Side_At * (G.Half_Span - 0.10) - G.Inward * 0.085 - Up * 0.055;
                  Slide : constant Vec3 := G.Seat - G.Rest;
                  Foot : constant Vec3 := G.Rest + Bearing - Slide * ((Gable_Rest_M + Bearing.Z) / Slide.Z);
               begin
                  Put_Stretched (Castle.Props.Shaft, Foot, G.Seat + Bearing);
               end;
               Put_Stretched (Castle.Props.Shaft, Toe, Tip);
               --  Keep both sling legs clear of the pegging hand.
               Put_Stretched (Lead_Rope, Tip, P.Crown + (Side_At * G.Half_Span - Along * G.Rise) * 0.18);
            end;
         end if;
      end loop;
      Put_Stretched (Castle.Props.Shaft, Eye - Across * 0.15, Eye + Across * 0.15);
   end Show_Gable;

   function Cradle (Work : Stroke; Fw, Rt : Vec3) return Frame is
     (Rt, Fw, Up, Work.Target + Fw * Half_Width_M - Up * Rail_Half_M);

   function Rails_At (Work : Stroke; Fw, Rt : Vec3) return Frame is
      K : constant Natural := Rungs_In (Work);
      Rails : Frame := Cradle (Work, Fw, Rt);
      Prev : constant Natural := Integer'Max (0, K - 1);
      Shift : constant Float :=
        (if K = 0 or else K = Rung_Count then 0.0 else Rung_Step_M * Ease (Phase (Work), 0.08, 0.48));
   begin
      Rails.O := Rails.O - Rt * (Rung_Offset (Prev) + Shift);
      return Rails;
   end Rails_At;

   function Tray (Work : Stroke; Fw, Rt : Vec3; Dom : Side) return Frame is
     (Rt, Fw, Up, Cradle (Work, Fw, Rt).O - Fw * 0.46 - Rt * (Sign (Dom) * 0.36) - Up * 0.12);

   function Blank_At (Work : Stroke; Fw, Rt : Vec3; Dom : Side; Index : Natural) return Vec3 is
      Row : constant Positive := Rung_Count / 2;
   begin
      return Tray (Work, Fw, Rt, Dom).O + Rt * ((2.0 - Float (Index mod Row)) * Sign (Dom) * 0.055)
        + Up * (if Index < Row then 0.06 else 0.02);
   end Blank_At;

   Grip_Inset : constant := 0.092;
   function Guide (Work : Stroke; Fw, Rt : Vec3; Dom : Side) return Vec3 is
      Part : constant Float := Phase (Work);
      Seat : constant Vec3 := Cradle (Work, Fw, Rt).O;
      Blank : constant Vec3 := Blank_At (Work, Fw, Rt, Dom, Rungs_In (Work));
      Outward : constant Float := Ease (Part, 0.04, 0.26);
      Inward : constant Float := Ease (Part, 0.38, 0.66);
      Lift : constant Float := 0.16 * (Ease (Part, 0.30, 0.43) - Ease (Part, 0.64, 0.78))
        + 0.09 * Sin (Ada.Numerics.Pi * Outward);
   begin
      return Seat + (Blank - Seat) * (Outward - Inward) + Up * Lift - Fw * Grip_Inset;
   end Guide;

   function Lift (Work : Stroke) return Float is
      Part : constant Float := Phase (Work);
      Peak : constant Float := (if Work.Kind in Lay_Thatch | Dress_Thatch | Hollow_Bowl then 0.42 else 0.70);
      A : constant Float := (if Part <= Peak then Part / Peak else (1.0 - Part) / (1.0 - Peak));
   begin
      return A * A * (3.0 - 2.0 * A);
   end Lift;

   function Direction (Fw, Rt : Vec3; Dom : Side; Work : Stroke) return Frame is
      Rise : constant Float := Lift (Work);
      Angle : constant Float :=
        (case Work.Kind is
            when Hollow_Bowl => -0.40 + 0.24 * Rise,
            when Seat_Staves => 0.51 * Rise,
            when Fit_Handle => 1.04 * Rise,
            when Set_Post => 1.20 * Rise,
            when Fit_Joint | Fit_Rung | Raise_Gable => 0.87 * Rise,
            when Lay_Thatch => 0.42 * Rise,
            when others => 0.20 * Rise);
      --  Bring the handle across the work from outside the cheek. The
      --  heel projects another two body pixels past the closed hand.
      Turn : constant Float :=
        (case Work.Kind is
            when Hollow_Bowl => 2.0,
            when Seat_Staves | Fit_Handle => 1.80 * (1.0 - Rise),
            when others => 1.35 * (1.0 - Rise));
      Along : constant Vec3 := Normalize (Fw - Rt * (Sign (Dom) * Turn));
   begin
      return (X => Cross (Along, Up), Y => Along * Sin (Angle) - Up * Cos (Angle),
              Z => Along * Cos (Angle) + Up * Sin (Angle), O => (0.0, 0.0, 0.0));
   end Direction;

   function Piece_Offset (Rt : Vec3; Dom : Side) return Vec3 is (Rt * (Sign (Dom) * 0.125));

   --  Move a boot, transfer weight onto it, then move the opposite
   --  hand. Play exactly the same contacts backwards on the way down.
   procedure Climb (R : Rig; P : in out Pose; Foot, Top : Vec3; Progress, Height_Above_Ground : Float) is
      N : constant Positive := Work_Rung (Foot, Top);
      Q : constant Float := Progress * Float (N + 1);
      K : constant Natural := Natural'Min (N, Natural (Float'Floor (Q)));
      T : constant Float := Q - Float (K);
      Moving : constant Side := (if K mod 2 = 0 then Left else Right);
      Still : constant Side := Other (Moving);
      Ladder : constant Frame := Ladder_Rung (Foot, Top);
      Fw : constant Vec3 := Ladder.Y;
      Rt : constant Vec3 := Ladder.X;
      Shift : constant Vec3 := Up * Height_Above_Ground;

      function Ease (U : Float) return Float is
        (if U <= 0.0 then 0.0 elsif U >= 1.0 then 1.0 else U * U * (3.0 - 2.0 * U));
      function Edge (J : Natural) return Vec3 is
        (if J = 0 then Foot else Ladder_Rung (Foot, Top, J).O);
      function Hold (J : Positive) return Vec3 is
        (Ladder_Rung (Foot, Top, J, Grip => True).O);
      function Move (A, B : Vec3; U, Back : Float) return Vec3 is
        (A + (B - A) * U - Fw * (4.0 * Back * U * (1.0 - U)));

      Step : constant Float := Ease (T / 0.56);
      Reach : constant Float := Ease ((T - 0.56) / 0.44);
      Lift : constant Float := Ease ((T - 0.14) / 0.65);
      Low : constant Vec3 := Edge (Integer'Max (K - 1, 0));
      Rest : constant Vec3 := Edge (K);
      High : constant Vec3 := Edge (Natural'Min (N, K + 1));
      --  Draw the foot out around the stage, then slide it onto the
      --  plank with the toe still planted at the outer edge of the rung.
      --  Reversing the same curve takes the heel clear before dropping.
      Boarding : constant Boolean := N >= 3 and then K + 1 >= N;
      Stride : Vec3 := Move (Low, High, Step, (if Boarding then Stage_Depth_M + 0.06 else 0.16));
      Settle : constant Float := (if K = N then Lift else 0.0);
      Slope : constant Float := Arctan (Dot (Top - Foot, Fw), Top.Z - Foot.Z);
      Sway : constant Float := 0.035 * Sign (Still) * (1.0 - 2.0 * Lift) * (1.0 - Settle);
   begin
      if Boarding then
         Stride.Z := Low.Z + (High.Z - Low.Z) * Float'Min (1.0, Step / 0.64);
      end if;
      P.Heading := Arctan (Fw.Y, Fw.X);
      P.Pelvis := Low + (Rest - Low) * Lift - Shift - Fw * (0.28 - 0.17 * Slope) + Rt * Sway + Up * (R.Hip - 0.085);
      P.Lean := Slope + 0.06;
      P.Tilt := 0.0;
      P.Bend := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.Look_Pitch := -0.42;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Grip := [others => 0.0];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      for Sd in Side loop
         P.Foot_Heading (Sd) := P.Heading;
         P.Foot (Sd) := (if Sd = Moving then Stride else Rest)
           + Rt * (Sign (Sd) * 0.085) - Fw * 0.09 + Up * R.Ankle - Shift;
         P.Hand (Sd) :=
           (if Sd = Still then Move (Hold (Natural'Max (3, K + 2)), Hold (K + 4), Reach, 0.09)
            else Hold (K + 3)) + Rt * (Sign (Sd) * 0.113) - Shift;
      end loop;
   end Climb;

   --  Drop the leading end from the shoulder, turn the rungs
   --  broadside and pivot on the planted feet for the final lean.
   --  The other hand takes the weight before a grip changes rungs.
   procedure Hoist (R : Rig; P : in out Pose; Dom : Side; Rest, Foot, Top : Vec3;
                    Progress, Incline : Float; Rails : out Frame; Holding : out Flags) is
      Off : constant Side := Other (Dom);
      function Ease (From, To : Float) return Float is
         U : constant Float := (Progress - From) / (To - From);
      begin
         return (if U <= 0.0 then 0.0 elsif U >= 1.0 then 1.0 else U * U * (3.0 - 2.0 * U));
      end Ease;
      function Blend (A, B : Vec3; T : Float) return Vec3 is (A + (B - A) * T);
      Settle : constant Float := Ease (0.08, 0.68);
      Lift : constant Float := Incline + (1.0 - Incline) * Ease (0.0, 0.54);
      Turn : constant Float := Ease (0.44, 0.68);
      Ground : constant Float := (if Progress > 0.0 then Foot.Z else P.Pelvis.Z - R.Hip);
      Roll : constant Float := Ease (0.40, 0.70) * (0.5 * Ada.Numerics.Pi);
      Plant : constant Float := Ease (0.42, 0.72);
      Lean : constant Float := Ease (0.72, 1.0);
      Base : constant Vec3 := Rest - P.Pelvis;
      Heading : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      End_Pose : Pose := P;
      Fw, Rt, Centre : Vec3;
      Theta : Float := Lift * (0.5 * Ada.Numerics.Pi);
      function Grip (Sd : Side; Number : Positive) return Vec3 is
         --  The far rail on the shoulder is uppermost. Slide along
         --  the rung as it turns, clear of the near end of the rail.
         Across : constant Float := -0.113 + (0.113 - Sign (Sd) * 0.113) * Ease (0.28, 0.60);
      begin
         return Rails.O + Rails.X * (First_Rung_M + Float (Number - 1) * Rung_Step_M - Half_Ladder_M)
           + Rails.Y * Across;
      end Grip;
   begin
      if Progress > 0.0 then
         Climb (R, End_Pose, Foot, Top, 0.0, 0.0);
         P.Heading := P.Heading + (Unwrap (End_Pose.Heading, P.Heading) - P.Heading) * Turn;
         P.Lean := P.Lean + (End_Pose.Lean - P.Lean) * Settle;
         P.Bend := P.Bend * (1.0 - Settle);
         P.Twist := P.Twist * (1.0 - Settle);
         P.Tilt := P.Tilt * (1.0 - Settle);
         P.Pelvis := Blend (P.Pelvis, End_Pose.Pelvis, Settle);
         P.Look_Yaw := P.Look_Yaw * (1.0 - Lift);
         P.Look_Pitch := P.Look_Pitch + (End_Pose.Look_Pitch - P.Look_Pitch) * Lift;
         for Sd in Side loop
            declare
               T : constant Float := (if Sd = Off then Ease (0.08, 0.36) else Ease (0.36, 0.68));
               A : Float renames P.Foot_Heading (Sd);
            begin
               P.Foot (Sd) := Blend (P.Foot (Sd), End_Pose.Foot (Sd), T) + Up * (0.24 * T * (1.0 - T));
               A := A + (Unwrap (End_Pose.Heading, A) - A) * T;
            end;
         end loop;
         if Lean > 0.0 then
            Theta := Theta + Arctan (Dot (Top - Foot, Ladder_Rung (Foot, Top).Y), Top.Z - Foot.Z) * Lean;
         end if;
      end if;
      Fw := (Cos (P.Heading), Sin (P.Heading), 0.0);
      Rt := Cross (Fw, Up);
      Rails.X := Up * Sin (Theta) - Fw * Cos (Theta);
      Rails.Y := (Up * Cos (Theta) + Fw * Sin (Theta)) * Cos (Roll) - Rt * Sin (Roll);
      Rails.Z := Cross (Rails.X, Rails.Y);
      Centre := P.Pelvis + Up * (Base.Z + 0.23) + Fw * (Dot (Base, Heading) + 0.18 * Lift)
        + Rt * (Dot (Base, Cross (Heading, Up)) + Sign (Off) * 0.11 * Lift);
      Rails.O := Blend (Centre, Foot + Rails.X * Half_Ladder_M, Plant);
      Rails.O.Z := Float'Max (Rails.O.Z, Ground + Half_Ladder_M * Rails.X.Z + 0.20 * abs Rails.Y.Z);
      P.At_Palm := True;
      Holding (Off) := Progress <= 0.66 or else Progress >= 0.85;
      Holding (Dom) := Progress >= 0.63 and then (Progress <= 0.86 or else Progress >= 0.99);
      for Sd in Side loop
         declare
            T : constant Float := (if Sd = Off then Ease (0.66, 0.85) else Ease (0.86, 0.99));
         begin
            P.Reach (Sd) := True;
            P.Elbows (Sd) := 1.0;
            P.Pole_At (Sd) := (0.0, 0.0, 0.0);
            P.Grip (Sd) := 0.0;
            P.Hand (Sd) := Blend (Grip (Sd, (if Sd = Off then 5 else 4)), Grip (Sd, 3), T)
              - Fw * (0.40 * T * (1.0 - T));
         end;
      end loop;
      --  The free hand comes round the front of the chest to brace
      --  the fourth rung once the ladder has cleared the head.
      P.Hand (Dom) := Blend (P.Pelvis + Rt * (Sign (Dom) * 0.27) + Up * 0.06 + Fw * 0.13,
                             P.Hand (Dom), Ease (0.31, 0.63));
   end Hoist;

   --  Keep both boots on the same rung when the next piece is several
   --  metres along the roof. Turn only as far as a planted stance allows.
   function Turn_From_Rests (Work : Stroke; Dom : Side) return Float is
     (-Sign (Dom) * (0.5 * Ada.Numerics.Pi) * Ease (Work.Progress, 0.65, 0.92));

   function Stowed (Work : Stroke) return Boolean is
     (Work.Kind in Daub_Work | Lift_Thatch .. Steady_Timber | Floor_Work
      or else (Work.Kind = Take_From_Rests and then Work.Progress >= 0.22) or else Hauling (Work));

   --  Put the mallet away. Draw the ladder lengthwise over the rests,
   --  roll it onto its edge and step round beneath the lower rail.
   --  The carrying hand takes the fifth rung before the other lets go.
   procedure Take_Up (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Rest : Vec3;
                      Incline : Float; Rails : out Frame; Holding : out Flags) is
      T : constant Float := Work.Progress;
      Off : constant Side := Other (Dom);
      A : constant Float := P.Heading - Turn_From_Rests (Work, Dom);
      Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
      Rt : constant Vec3 := Cross (Fw, Up);
      Along : constant Vec3 := Rt * (-Sign (Dom));
      Last : constant Stroke := (Fit_Rung, Work.Target, 1.0, 0);
      Start : constant Frame := Rails_At (Last, Fw, Rt);
      Middle : constant Vec3 := Cradle (Work, Fw, Rt).O;
      Slide : constant Float := Ease (T, 0.14, 0.55);
      Rise : constant Float := Ease (T, 0.56, 0.95);
      Stand : constant Float := Ease (T, 0.60, 0.94);
      Roll : constant Float := Ease (T, 0.56, 0.80) * (0.5 * Ada.Numerics.Pi);
      Tilt : constant Float := Ease (T, 0.92, 1.0) * Incline * (0.5 * Ada.Numerics.Pi);
      Pocket : constant Float := Ease (T, 0.0, 0.22);
      Crouch : Pose := P;
      Carry : Frame;
      function Mix (U, V : Vec3; W : Float) return Vec3 is (U + (V - U) * W);
      function Grip (K : Natural) return Vec3 is
        (Rails.O + Rails.X * Rung_Offset (K) - Rails.Y * 0.113);
   begin
      Crouch.Heading := A;
      Reach (R, Crouch, Dom, Last, 0.0);
      Hoist (R, P, Dom, Rest, Rest, Rest, 0.0, Incline, Carry, Holding);
      P.Pelvis := Mix (Crouch.Pelvis, P.Pelvis, Stand);
      P.Lean := Crouch.Lean + (P.Lean - Crouch.Lean) * Stand;
      P.Bend := P.Bend * Stand;
      P.Twist := P.Twist * Stand;
      P.Tilt := P.Tilt * Stand;
      P.Look_Pitch := Crouch.Look_Pitch + (P.Look_Pitch - Crouch.Look_Pitch) * Stand;
      P.Look_Yaw := P.Look_Yaw * Stand;

      Rails.X := Along * Cos (Tilt) + Up * Sin (Tilt);
      Rails.Y := Fw * Cos (Roll) + (Up * Cos (Tilt) - Along * Sin (Tilt)) * Sin (Roll);
      Rails.Z := Cross (Rails.X, Rails.Y);
      Rails.O := Mix (Mix (Start.O, Middle, Slide), Carry.O, Rise);
      --  Pivot on the lower rail until it comes clear of the crossbars.
      Rails.O.Z := Float'Max (Rails.O.Z, Middle.Z + Half_Width_M * abs Rails.Y.Z);
      declare
         Belt : constant Vec3 := P.Pelvis + Rt * (0.26 * Sign (Dom)) + Fw * 0.08 + Up * 0.07;
         Guide : constant Vec3 := Middle - Fw * Half_Width_M
           + Rt * (0.12 * (2.0 * Slide - 1.0) - Sign (Dom) * 0.16);
         Reach : constant Float := Ease (T, 0.23, 0.55);
         Change : constant Float := Ease (T, 0.68, 0.78);
         Release : constant Float := Ease (T, 0.79, 0.97);
         Hand : constant Vec3 := Mix (Crouch.Hand (Dom), Belt, Pocket) + Up * (0.46 * Pocket * (1.0 - Pocket));
      begin
         P.Hand (Dom) := Mix (Mix (Hand, Grip (4), Reach), P.Hand (Dom), Release);
         P.Hand (Off) := Mix (Mix (Crouch.Hand (Off), Guide, Ease (T, 0.0, 0.14)),
                              Mix (Grip (5), Grip (4), Change) + Rails.Y * (0.13 * Change * (1.0 - Release)),
                              Ease (T, 0.55, 0.64));
         Holding (Dom) := T in 0.55 .. 0.79;
         Holding (Off) := T in 0.64 .. 0.68 or else T >= 0.78;
      end;
   end Take_Up;

   --  A pair of short trestles and two planks, kept still for the
   --  whole stroke. The deck and the ankle targets use the same plane.
   procedure Show_Step (Base : Frame) is
      Mid : constant Vec3 := Base.O + Base.Y * Step_Forward_M;
      Board : constant := 0.045;
   begin
      for Sd in Side loop
         Put_In (Rung_Rest,
                 (Base.X * 0.74, Base.Y * 0.54, Up * ((Step_Up_M - Board) / Rest_M),
                  Mid + Base.X * (0.24 * Sign (Sd))));
         Put_In (Rail (Plank => True),
                 (Base.X * (2.0 * Step_Half_M), Base.Y * (Step_Depth_M * 1.96), Up * (4.0 * Board),
                  Mid - Base.X * Step_Half_M + Base.Y * (Sign (Sd) * 0.25 * Step_Depth_M)
                    + Up * (Step_Up_M - 0.5 * Board)));
      end loop;
   end Show_Step;

   function Step_Weight (T : Float) return Float is
     (Ease (Float'Min (T, 1.0 - T) / 0.20, 0.50, 0.90));

   --  Lead with one boot, shift the hips over it, bring the other
   --  level. Reverse the contacts to step back down before walking.
   procedure Mount_Step (R : Rig; P : in out Pose; Base : Frame; Progress : Float) is
      T : constant Float := Float'Min (1.0, Float'Min (Progress, 1.0 - Progress) / 0.20);
      Weight : constant Float := Step_Weight (Progress);
      Face : constant Float := Arctan (Base.Y.Y, Base.Y.X);
   begin
      P.Pelvis := P.Pelvis + (Base.Y * Step_Forward_M + Up * Step_Up_M) * Weight;
      for Sd in Side loop
         declare
            Move : constant Float := (if Sd = Left then Ease (T, 0.0, 0.50) else Ease (T, 0.50, 1.0));
            Forward : constant Float := Ease (Move, 0.34, 1.0);
            Rise : constant Float := Ease (Move, 0.0, 0.41);
            H : Float renames P.Foot_Heading (Sd);
         begin
            P.Foot (Sd) := Base.O + Base.X * (0.092 * Sign (Sd))
              + Base.Y * (Step_Forward_M * Forward - 0.02)
              + Up * (R.Ankle + Rise * Step_Up_M + 0.14 * Move * (1.0 - Move));
            H := H + Unwrap (Face - H, 0.0) * Move;
         end;
      end loop;
   end Mount_Step;

   procedure Balance (R : Rig; P : in out Pose; Rung : Frame; Weight : Float) is
      Face : constant Float := Unwrap (Arctan (Rung.Y.Y, Rung.Y.X), P.Heading);
      Aim : constant Float := Face + Float'Max (-0.52, Float'Min (0.52, P.Heading - Face));
      Seat : constant Vec3 := Rung.O - Rung.Y * 0.28 + Up * (R.Hip - 0.085);
   begin
      P.Pelvis := P.Pelvis + (Seat - P.Pelvis) * Weight;
      P.Heading := P.Heading + (Aim - P.Heading) * Weight;
      for Sd in Side loop
         declare
            Boot : constant Vec3 := Rung.O + Rung.X * (Sign (Sd) * 0.085) - Rung.Y * 0.09 + Up * R.Ankle;
            H : Float renames P.Foot_Heading (Sd);
         begin
            P.Foot (Sd) := P.Foot (Sd) + (Boot - P.Foot (Sd)) * Weight;
            H := H + (Unwrap (Face, H) - H) * Weight;
         end;
      end loop;
   end Balance;

   --  From under the eave the ridges face up. Bring the shaft in
   --  from beside the head, leaving space for the hand under the straw.
   function Upward (Fw, Rt : Vec3; Dom : Side; Kind : Operation) return Frame is
      Along : constant Vec3 := Normalize (Fw - Rt * (Sign (Dom) * 1.10));
      --  Lay with the paddle flat under the bunch. Dress with the
      --  leading ridge tipped up to comb along the underside.
      Angle : constant Float := (if Kind = Dress_Thatch then 0.22 else 0.0);
   begin
      return (Cross (Up, Along), Up * Cos (Angle) - Along * Sin (Angle),
              Along * Cos (Angle) + Up * Sin (Angle), (0.0, 0.0, 0.0));
   end Upward;

   --  Grip the bunch along its nearer edge.
   function Straw_Offset (Fw, Rt : Vec3; Dom : Side) return Vec3 is
     (Piece_Offset (Rt, Dom) + Fw * 0.07);

   Give_Straw : constant := 0.58;

   --  Work in the plane of the trestle. Climbing moves the builder and
   --  fork together. Once both feet are up, the lower hand drives and
   --  the upper guides the pole through its grip. Measure the shaft
   --  back from the socket so it stays the same length at every pitch.
   procedure Lift_Fork (R : Rig; P : in out Pose; Dom : Side; Base : Frame; Progress : Float;
                        Work : Stroke; Fork : out Thatch_Fork) is
      D : constant Vec3 := Work.Target - Base.O;
      T : constant Float := Work.Progress;
      Lay : constant Boolean := Work.Kind = Lay_Thatch;
      Raise_By : constant Float := Ease (T, 0.0, 0.42) - Ease (T, Give_Straw, 0.98);
      Sweep : constant Float :=
        (if Lay then 0.0 else Sign (Dom) * 0.10 * Raise_By * (Ease (T, 0.37, 0.63) - 0.5));
      Deck : constant Vec3 := Base.Y * Step_Forward_M + Up * Step_Up_M;
      Mid : constant Vec3 := Deck + Up * (R.Hip - 0.04 + R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z);
      Guide : constant Vec3 := Mid + Base.Y * (Fork_Guide_M - Step_Forward_M);
      --  The bunch rests on the tines. The board straps directly to
      --  the socket, with the middle ridge against the thatch.
      Face : constant Vec3 := D - Up * (0.125 + (if Lay then (Work_Top - 0.8) * Px else 0.0));
      Socket : constant Vec3 := Face - Base.Y * 0.075 - Up * (if Lay then 0.02 else 0.06);
      Rest : constant Vec3 := Socket - Guide;
      Line : constant Vec3 := Rest + Base.X * Sweep;
      Axis : Vec3;
      Step_Left : constant Float := 1.0 - Step_Weight (Progress);
      Stroke_M, Shift, Slide_M, Grip_M, Guide_M : Float;
   begin
      Fork := (others => <>);
      --  Never lean the shaft back over a head, extend it to a far
      --  slope, or push its heel through the planks on the return.
      if Work.Kind not in Lay_Thatch | Dress_Thatch or else not Fork_In_Range (D, Base.Y, Base.X)
      then
         return;
      end if;
      --  Test the whole sweep up front, within 32 degrees of upright
      --  and with the heel at most 19 cm beyond shoulder level.
      declare
         Run_2 : constant Float := Dot (Rest, Base.Y) ** 2 + (abs Dot (D, Base.X) + (if Lay then 0.0 else 0.05)) ** 2;
      begin
         if Run_2 > 0.39 * Line.Z ** 2 or else Run_2 + Line.Z ** 2 > (Fork_Length_M + 0.19) ** 2 then
            return;
         end if;
      end;
      Axis := Normalize (Line);
      Stroke_M := Float'Min (0.48, (Socket.Z - Step_Up_M - 0.035) / Axis.Z - Fork_Length_M);
      Shift := Stroke_M * (1.0 - Raise_By);
      --  Slide along the actual slope while mounting. Dropping straight
      --  down beside an inclined shaft would bring it into the face.
      Slide_M := Step_Up_M * Step_Left / Axis.Z;
      declare
         Origin : constant Vec3 := Base.O - Deck * Step_Left + Axis * Slide_M + Base.X * Sweep;
         At_Tip : constant Vec3 := Origin + Socket - Axis * Shift;
      begin
         Fork := (True, At_Tip - Axis * Fork_Length_M, At_Tip,
                  (Base.X, Base.Y, Up, Origin + Face - Axis * Shift));
         P.Pelvis := Base.O + Deck * (1.0 - Step_Left) + Up * (R.Hip - 0.04);
      end;
      P.Heading := Unwrap (Arctan (Base.Y.Y, Base.Y.X), P.Heading);
      P.Lean := 0.0;
      P.Bend := 0.0;
      P.Tilt := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.Look_Pitch := -0.25 - Raise_By * 0.35;
      Guide_M := Fork_Length_M - Dot (Line, Axis) - Slide_M;
      Grip_M := Float'Max (0.055, Guide_M - 0.02);
      P.Hand (Dom) := Fork.Heel + Axis * Grip_M;
      P.Hand (Other (Dom)) := Fork.Heel + Axis * Float'Max (Grip_M + 0.21, Guide_M + 0.24 + 0.5 * Shift);
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
   end Lift_Fork;

   function On_Tines (Fork : Thatch_Fork; Work : Stroke) return Frame is
      F : Frame := Fork.Face;
   begin
      F.O := (if Work.Progress < Give_Straw then F.O - Up * (0.8 * Px)
              else Work.Target - Up * (0.125 + Work_Top * Px));
      return F;
   end On_Tines;

   procedure Show_Fork (Fork : Thatch_Fork; Work : Stroke) is
      F : Frame renames Fork.Face;
      Axis : constant Vec3 := Normalize (Fork.Socket - Fork.Heel);
      Across : constant Vec3 := Normalize (Cross (F.Y, Axis));
   begin
      Put_Stretched (Shaft_Handle, Fork.Heel, Fork.Socket);
      --  A short lashing binds either head to the ash shaft.
      Put_In (Lead_Rope, (Across * 2.0, Cross (Axis, Across) * 2.0, Axis * 0.07, Fork.Socket - Axis * 0.07));
      if Work.Kind = Lay_Thatch then
         Put_Stretched (Shaft_Handle, Fork.Socket - F.X * 0.135, Fork.Socket + F.X * 0.135);
         for Sd in Side loop
            declare
               Root : constant Vec3 := Fork.Socket + F.X * (Sign (Sd) * 0.105);
            begin
               Put_Stretched (Shaft_Handle, Root, Root + F.Y * 0.18);
            end;
         end loop;
         --  Keep the bunch seated while the tines withdraw, then let
         --  the fixed course take its place as the builder steps down.
         if Work.Progress < 0.96 then
            Put_In (Straw_Bunch, On_Tines (Fork, Work));
         end if;
      else
         Put_In (Thatch_Paddle, (F.X * (-1.0), Up, F.Y, F.O - Up * (Paddle_Face * Px) - F.Y * (Paddle_Reach * Px)));
      end if;
   end Show_Fork;

   procedure Press_Thatch (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Fw, Rt, Dest : Vec3) is
      Off : constant Side := Other (Dom);
      T : constant Float := Work.Progress;  --  between mounting and stepping down
      Raise_By : constant Float := Ease (T, 0.0, 0.38) - Ease (T, 0.66, 1.0);
      Press : constant Float := Ease (T, 0.21, 0.46) - Ease (T, Give_Straw, 0.78);
      Lay : constant Boolean := Work.Kind = Lay_Thatch;
      Face : constant Vec3 := Face_At (Upward (Fw, Rt, Dom, Work.Kind), Work.Kind);
      --  The middle course of the bunch is 0.8 pixels above its grip.
      Under : constant Float := 0.8 * Px;
      Thickness : constant Float := (if Lay then Work_Top * Px - Under else 0.0);
      Span : constant Float := R.Upper_Arm + R.Forearm + Px - 0.01;
      Shoulder : constant Float := -R.Joint (Upper_Arm_L).X;
      Mid, Mark : Vec3;

      --  Leave each elbow a little bend at the eave.
      function Limit (Sd : Side; Grip_Offset : Vec3) return Float is
         D : constant Vec3 := Mark + Grip_Offset - (Mid + Rt * (Sign (Sd) * Shoulder));
      begin
         return Sqrt (Float'Max (0.0, Span ** 2 - D.X ** 2 - D.Y ** 2)) - Grip_Offset.Z;
      end Limit;

      Support : constant Vec3 :=
        (if Lay then Straw_Offset (Fw, Rt, Dom) * (-1.0) - Up * Under
         else Rt * (Sign (Off) * 0.24) - Fw * 0.08 - Up * 0.20);
      Sweep : constant Float := (if Lay then 0.0 else Sign (Dom) * Press * 0.10 * (Ease (T, 0.36, 0.64) - 0.5));
      Ahead, Across, Height : Float;
   begin
      P.Lean := 0.0;
      P.Bend := 0.0;
      P.Tilt := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.Look_Pitch := -0.10 - Raise_By * 0.45;
      Mid := P.Pelvis + Up * (R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z);
      Ahead := Float'Max (0.40, Float'Min (0.45, Dot (Dest - Mid, Fw)));
      Across := Float'Max (-0.04, Float'Min (0.04, Dot (Dest - Mid, Rt)));
      Mark := Mid + Fw * Ahead + Rt * Across;
      Height := Float'Min (Dest.Z - 0.125 - Thickness - Mid.Z,
                           Float'Min (Limit (Dom, Face * (-1.0)), Limit (Off, Support)));
      Mark := Mark + Up * (-0.17 + (Height + 0.17) * Raise_By);
      P.Hand (Off) := Mark + Support;
      P.Hand (Dom) := Mark - Face - Up * (0.09 * (1.0 - Press)) + Rt * Sweep;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
   end Press_Thatch;

   --  Work straw into the clay over the cupped palm. Take a pat
   --  across to the wattle and smooth it upwards. A hand below a
   --  high gable prepares the next handful at chest height.
   function Pressing (T : Float) return Float is
     (Ease (T, 0.18, 0.40) - Ease (T, 0.78, 0.98));

   procedure Daub_Wall (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Fw, Rt, Dest : Vec3) is
      Off : constant Side := Other (Dom);
      Feet : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
      Spine : constant Float := R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z;
      Span : constant Float := R.Upper_Arm + R.Forearm + Px;
      T : constant Float := Work.Progress;
      Press : constant Float := (if Work.Kind = Press_Daub then Pressing (T) else 0.0);
      Knead : constant Float := Sin (4.0 * Ada.Numerics.Pi * T);
      Rise : constant Float := Ease (T, 0.40, 0.78) - 0.50;
      Mark : constant Vec3 := Dest - Fw * Daub_Inset_M + Up * (0.11 * Rise);
      Forward : constant Float := Dot (Mark - P.Pelvis, Fw) - 0.66 * Span;
      Reach_Lean : constant Float := Arcsin (Float'Min (0.68, Float'Max (0.04, Forward / Spine)));
      Stand : constant Float := Feet + R.Hip - 0.035;
      Bend_To : constant Float := Float'Max (Feet + 0.34, Float'Min (Stand, Mark.Z + 0.16 - Spine * Cos (Reach_Lean)));
      C : Frame;
      Hold, Pinch : Vec3;
   begin
      P.Lean := 0.14 + (Reach_Lean - 0.14) * Press;
      P.Pelvis.Z := Stand + (Bend_To - Stand) * Press;
      P.Bend := 0.0;
      P.Tilt := 0.0;
      P.Twist := 0.0;
      C := Chest_Frame (R, P);
      Hold := C.O + C.Z * R.Joint (Upper_Arm_L).Z + Fw * (0.52 * Span)
        + Rt * (Sign (Off) * (0.075 + 0.085 * Press)) - Up * (0.40 * Span + 0.025 * Knead);
      Pinch := Hold + Rt * (Sign (Dom) * (0.05 + 0.035 * Knead))
        + Up * (0.155 + 0.035 * Sin (8.0 * Ada.Numerics.Pi * T));
      P.Look_Pitch := 0.55 - P.Lean - Press * Float'Min (0.88, Mark.Z - Feet - 0.46);
      P.Look_Yaw := 0.10 * Sign (Off) * (1.0 - Press);
      P.Hand (Off) := Hold;
      P.Hand (Dom) := Pinch + (Mark - Pinch) * Press;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
   end Daub_Wall;

   procedure Climb_Stage (R : Rig; P : in out Pose; Dom : Side; S : Scaffold;
                          Progress : Float; Work : Stroke; Holding : out Flags; Opening : Float := 1.0;
                          Offset : Float := 0.0) is
      N : constant Positive := S.Rungs;
      Q : constant Float := Progress * Float (N + 1);
      K : constant Natural := Natural'Min (N, Natural (Float'Floor (Q)));
      T : constant Float := Q - Float (K);
      Low : constant Natural := Integer'Max (0, K - 1);
      High : constant Positive := Natural'Min (N, K + 1);
      Moving : constant Side := (if K mod 2 = 0 then Left else Right);
      Fw : Vec3 renames S.Forward;
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      Boarding : constant Boolean := K + 1 >= N;
      Step : constant Float := Ease (T, 0.0, 0.65);
      Lift : constant Float := Ease (T, 0.05, 0.76);
      Reach_Up : constant Float := Ease (T, 0.65, 1.0);
      Let_Go : constant Float := (if K = N then Reach_Up else 0.0);
      --  Bend the knees clear of the rungs. Bring them together again
      --  to pass between the uprights as the first boot boards.
      Square : constant Float := (if K = N then 1.0 elsif Boarding then Ease (T, 0.04, 0.22) else 0.0);
      Hips : constant Float := R.Hip - 0.135;
      Span : constant Float := R.Upper_Arm + R.Forearm + Px;
      Back : constant Float := Float'Min (0.43, 0.88 * Span);
      Shoulder : constant Float := Hips + R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z;

      function Rise (J : Natural) return Float is (Float (J) * Scaffold_Rise_M);
      function Rail (J : Natural) return Float is
        (Float'Min (Scaffold_Height (S, Opening) + Scaffold_Grip_M - 0.05, Shoulder + Rise (J)));
      --  A boot extends 17.5 cm ahead of the ankle. Leave the
      --  ball over the rung and the whole sole over the deck.
      function Boot (J : Natural) return Float is
        (if J = N then Scaffold_Deck_M - 0.055 else Scaffold_Edge_M - 0.15);
      function Body_At (J : Natural) return Float is
        (if J > N then Scaffold_Deck_M elsif J = N then -0.30
         elsif J = 0 then -0.89 * Back else -Back);
      Slide : constant Float := (if Boarding then Ease (T, 0.30, 0.68) else Lift);
      Level : constant Float := Rise (Low) + (Rise (K) - Rise (Low)) * Lift;

      --  Open the stance, transfer weight, then bring the trailing
      --  boot in. Returning along the same marks reverses the step.
      --  Use the saved displacement alone, even for a paused frame.
      procedure Side_Step is
         Dir : constant Float := (if Offset < 0.0 then -1.0 else 1.0);
         Travel : constant Float := abs Offset / Scaffold_Step_M;
         Done : constant Float := Float'Floor (Travel);
         Part : constant Float := Travel - Done;
      begin
         P.Pelvis := P.Pelvis + Rt * Offset;
         for Sd in Side loop
            declare
               Swing : constant Float := (if Sign (Sd) = Dir then Ease (Part, 0.0, 0.46)
                                          else Ease (Part, 0.54, 1.0));
            begin
               P.Foot (Sd) := P.Foot (Sd) + Rt * (Dir * Scaffold_Step_M * (Done + Swing))
                 + Up * (0.16 * Swing * (1.0 - Swing));
            end;
         end loop;
      end Side_Step;
   begin
      P.Heading := Arctan (Fw.Y, Fw.X);
      P.Pelvis := S.Base + Fw * (Body_At (K) + (Body_At (K + 1) - Body_At (K)) * Slide)
        + Up * (Level + Hips + 0.10 * Let_Go);
      P.Lean := 0.13 + 0.01 * Let_Go;
      P.Tilt := 0.0;
      P.Bend := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.Look_Pitch := -0.40 + 0.81 * Let_Go;
      P.Knee_Out := 1.45 * (1.0 - Square);
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Grip := [others => 0.0];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      for Sd in Side loop
         declare
            X : Float := Boot (K);
            Z : Float := Rise (K);
            Hand_Z : Float := Rail (K);
            Draw_Back : Float := 0.0;
         begin
            if Sd = Moving then
               --  Withdraw the toe before lifting. Get the sole
               --  above the next step before sliding the boot in.
               X := Boot (Low) + (Boot (High) - Boot (Low)) * Step
                 - 4.0 * (if Boarding then 0.29 else 0.13) * Step * (1.0 - Step);
               Z := Rise (Low) + (Rise (High) - Rise (Low)) * Ease (T, 0.115, 0.39)
                 + 0.045 * (Ease (T, 0.28, 0.47) - Ease (T, 0.50, 0.65));
            elsif K < N then
               --  Only release the other hand after the shoe lands.
               Hand_Z := Rail (Low) + (Rail (K + 1) - Rail (Low)) * Reach_Up;
               if Rail (Low) < Rail (K + 1) then
                  Draw_Back := 0.24 * Reach_Up * (1.0 - Reach_Up);
               end if;
            else
               Hand_Z := Rail (Low);
            end if;
            P.Foot_Heading (Sd) := P.Heading;
            P.Foot (Sd) := S.Base + Rt * (Sign (Sd) * 0.095) + Fw * X + Up * (Z + R.Ankle);
            P.Hand (Sd) := S.Base + Rt * (Sign (Sd) * Scaffold_Rail_M)
              + Fw * (Scaffold_Edge_M - Draw_Back) + Up * Hand_Z;
            Holding (Sd) := Draw_Back < 0.001 and then Let_Go = 0.0;
         end;
      end loop;
      if Opening < 1.0 then
         --  Work back from the first climbing stance. The feet stay
         --  put as the frame touches down and the rungs come towards
         --  the worker. Keep the off hand high to steady the bay.
         declare
            Front : constant Float := Scaffold_Front (Opening);
            Lift_M : constant Float := Scaffold_Lift (Opening);
            Fold : constant Float := (Front - Scaffold_Edge_M) / (Scaffold_Front (0.0) - Scaffold_Edge_M);
            Kneel : constant Float := Ease (Opening, 0.54, 0.73) - Ease (Opening, 0.81, 1.0);
            Lower : constant Float := Ease (Opening, 0.55, 0.72) - Ease (Opening, 0.82, 0.99);
            Arc : constant Float := 4.0 * Lower * (1.0 - Lower);
            --  Shorter workers settle lower and closer to the peg.
            Seat : constant Float := Float'Min (0.32, 0.55 * Span);
            Setback : constant Float := Float'Min (0.46, 0.74 * Span);
            Pin : constant Vec3 := S.Base + Rt * (Sign (Dom) * Scaffold_Rail_M)
              + Fw * Scaffold_Pin_Y (Opening) + Up * (Scaffold_Pin_Z + Lift_M);
         begin
            P.Pelvis := P.Pelvis + Fw * (0.105 * Fold - (Setback + Body_At (0)) * Kneel)
              + Up * (0.78 * Lift_M + (Seat - Hips) * Kneel);
            P.Lean := P.Lean + 0.15 * Fold + 0.04 * Kneel;
            P.Look_Pitch := P.Look_Pitch + 0.45 * Fold + 0.625 * Kneel;
            P.Look_Yaw := -Sign (Dom) * 0.22 * Kneel;
            for Sd in Side loop
               P.Hand (Sd) := P.Hand (Sd) + Fw * (Front - Scaffold_Edge_M) + Up * Lift_M;
            end loop;
            --  Clear the peg head before closing the palm over it.
            --  Keep contact throughout the press and the reverse pull.
            P.Hand (Dom) := P.Hand (Dom) + (Pin - P.Hand (Dom)) * Lower
              + (Rt * (Sign (Dom) * 0.055) - Fw * 0.07) * Arc;
            Holding (Dom) := Lower = 0.0;
         end;
      elsif Let_Go > 0.0 then
         if Progress = 1.0 and then Offset /= 0.0 then
            Side_Step;
         end if;
         --  Wait for both feet to be planted, then release the rails
         --  into the same cupped hands that start and finish a bout.
         declare
            Ready : Pose := P;
            Active : constant Boolean := Progress = 1.0 and then Work.Kind in Daub_Work;
            Job : constant Stroke :=
              (if Active then Work else (Mix_Daub, Scaffold_Top (S) + Fw, 0.0, 0));
            Mark : constant Vec3 := Job.Target - (Scaffold_Top (S) + Rt * Offset);
         begin
            if Job.Kind = Press_Daub then
               Ready.Heading := Arctan (Mark.Y, Mark.X);
            end if;
            Reach (R, Ready, Dom, Job, 0.0);
            if Progress = 1.0 then
               P := Ready;
            else
               for Sd in Side loop
                  P.Hand (Sd) := P.Hand (Sd) + (Ready.Hand (Sd) - P.Hand (Sd)) * Let_Go;
               end loop;
               P.Look_Yaw := Ready.Look_Yaw * Let_Go;
            end if;
         end;
      end if;
   end Climb_Stage;

   --  The last step onto the site ends in the first setup pose. On
   --  the way back the same grip lowers the bay onto its rack before
   --  the hands let go. The poles, shoulders and palms rise together.
   procedure Carry_Stage (R : Rig; P : in out Pose; Dom : Side; Feet, Bearing : Vec3; Held, Stride : Float;
                          Bundle : out Scaffold; Holding : out Flags) is
      Walking : constant Pose := P;
      Contact : constant Float := Ease (Held, 0.0, 0.28);
      Lift : constant Float := Ease (Held, 0.28, 1.0);
   begin
      Bundle := Folded_Scaffold (Feet, Bearing, Lift);
      Climb_Stage (R, P, Dom, Bundle, 0.0, At_Rest, Holding, Opening => 0.0);
      for Sd in Side loop
         P.Foot (Sd).Z := Feet.Z + R.Ankle;
      end loop;
      if Contact < 1.0 then
         declare
            Rest : constant Pose := Standing (R, Feet, P.Heading);
            Free : Frames;
         begin
            Solve (R, Rest, Free);
            P.Pelvis := Rest.Pelvis + (P.Pelvis - Rest.Pelvis) * Contact;
            P.Lean := P.Lean * Contact;
            P.Knee_Out := P.Knee_Out * Contact;
            P.Look_Pitch := P.Look_Pitch * Contact;
            for Sd in Side loop
               P.Foot (Sd) := Rest.Foot (Sd) + (P.Foot (Sd) - Rest.Foot (Sd)) * Contact;
               P.Hand (Sd) := Palm (Free, Sd) + (P.Hand (Sd) - Palm (Free, Sd)) * Contact;
               P.Elbows (Sd) := Contact;
               Holding (Sd) := False;
            end loop;
         end;
      elsif Stride > 0.0 and then Lift = 1.0 then
         --  Keep the regular stepper's footfalls and lateral sway.
         --  Bound the bob between the ground and a two-metre lintel.
         declare
            Shift : Vec3 := Walking.Pelvis - P.Pelvis;
         begin
            Shift.Z := Float'Max (-0.06, Float'Min (0.06, Shift.Z));
            Shift := Shift * Stride;
            Bundle.Base := Bundle.Base + Shift;
            P.Pelvis := P.Pelvis + Shift;
            P.Knee_Out := P.Knee_Out * (1.0 - Stride);
            for Sd in Side loop
               P.Hand (Sd) := P.Hand (Sd) + Shift;
               P.Foot (Sd) := P.Foot (Sd) + (Walking.Foot (Sd) - P.Foot (Sd)) * Stride;
               P.Foot_Heading (Sd) := P.Heading + Unwrap (Walking.Foot_Heading (Sd) - P.Heading, 0.0) * Stride;
            end loop;
         end;
      end if;
   end Carry_Stage;

   --  Work from the existing joint towards the body. Keep both boots
   --  down, including for a high rail brought down on a line.
   procedure Take_Down (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Fw, Rt, Dest : Vec3;
                        Pass_Turn : Float) is
      Off : constant Side := Other (Dom);
      Feet : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
      T : constant Float := Work.Progress;
      Pull : constant Float := Ease (T, 0.46, 0.82);
      Approach : constant Float := 1.0 - Ease (T, 0.0, 0.30);
      Release : constant Float := Ease (T, 0.76, 1.0);
   begin
      P.Bend := 0.0;
      P.Tilt := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
      if Work.Kind in Lift_Thatch | Lift_Panel and then Work.Braced = 0 then
         --  The mark may be a course several metres away. Catch the
         --  loose piece in front of the shoulders, soften the catch
         --  and lower it to the waist. Keep the seat set by Balance.
         declare
            Span : constant Float := R.Upper_Arm + R.Forearm;
            Catch : constant Float := 1.0 - Approach - Pull;
            Give : constant Float := Ease (T, 0.30, 0.42) - Ease (T, 0.42, 0.65);
            Apart : constant Float := (if Work.Kind = Lift_Panel then 0.18 else 0.15);
            Outward : constant Float := Float'Min (0.42, 0.76 * Span);
            Inward : constant Float := Float'Min (0.28, 0.52 * Span);
            Turn : constant Float := Ease (T, 0.28, 0.64) - Ease (T, 0.75, 1.0);
            Front : Vec3 := Fw;
            Across : Vec3 := Rt;
            C : Frame;
            Hold : Vec3;
         begin
            P.Lean := 0.08 - 0.10 * Catch + 0.03 * Give;
            P.Look_Pitch := 0.43 - 0.69 * Catch + 0.12 * Give - P.Lean;
            if Pass_Turn /= 0.0 then
               --  Move the bunch past the side of the ladder before
               --  letting go. Keep the boots on the same rung.
               P.Twist := Pass_Turn * Turn;
               P.Look_Yaw := 0.32 * P.Twist;
               P.Look_Pitch := P.Look_Pitch + 0.29 * Turn;
               Front := Fw * Cos (P.Twist) - Rt * Sin (P.Twist);
               Across := (Front.Y, -Front.X, 0.0);
            end if;
            C := Chest_Frame (R, P);
            Hold := C.O + C.Z * R.Joint (Upper_Arm_L).Z
              + Front * (Inward + (Outward - Inward) * Catch - 0.025 * Give)
              + Up * ((0.68 * Catch - 0.54) * Span - 0.045 * Give);
            for Sd in Side loop
               P.Hand (Sd) := Hold + Across * (Apart * Sign (Sd));
            end loop;
         end;
      elsif Work.Kind = Haul_Timber then
         declare
            Hold, Axis : Vec3;
         begin
            P.Lean := 0.15 - 0.21 * Pull;
            P.Pelvis.Z := Feet + R.Hip - 0.03 - 0.12 * Pull;
            P.Look_Pitch := (if Dest.Z > Feet + 1.45 then -0.30 else 0.32);
            Hold := P.Pelvis + Fw * (0.46 - 0.10 * Approach - 0.17 * Pull)
              + Up * (R.Joint (Chest).Z + 0.08 - 0.10 * Pull);
            Axis := Normalize (Dest - Hold);
            P.Hand (Dom) := Hold + Axis * 0.08;
            P.Hand (Off) := Hold - Axis * 0.08;
         end;
      else
         declare
            Mark : constant Vec3 := Dest - Fw * 0.15;
            Span : constant Float := R.Upper_Arm + R.Forearm;
            Spine : constant Float := R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z;
            Reach : constant Float := Dot (Mark - P.Pelvis, Fw) - 0.70 * Span;
            Back : constant Float := 0.13 * Approach + 0.18 * Pull;
         begin
            P.Lean := Arcsin (Float'Min (0.64, Float'Max (0.02, Reach / Spine)));
            P.Pelvis.Z := Float'Min (Feet + R.Hip - 0.04,
              Float'Max (Feet + R.Hip * 0.44, Mark.Z + 0.14 - Spine * Cos (P.Lean)));
            P.Look_Pitch := 0.35 - P.Lean;
            if Work.Kind = Draw_Pin then
               --  Brace the timber until the end of the peg is free.
               P.Hand (Off) := Mark + Rt * (0.12 * Sign (Off)) - Up * 0.055 - Fw * (0.14 * (Approach + Release));
               P.Hand (Dom) := Mark - Fw * (Jaw_Reach * Px + Back) + Rt * (0.16 * Sign (Dom) * Pull)
                 + Up * (0.02 * Sin (2.0 * Ada.Numerics.Pi * Pull) - 0.05 * Pull);
            else
               for Sd in Side loop
                  P.Hand (Sd) := Mark + Rt * (0.13 * Sign (Sd));
                  if Work.Kind = Steady_Timber then
                     P.Hand (Sd) := P.Hand (Sd) - Fw * (0.17 * (Approach + Release));
                  else
                     P.Hand (Sd) := P.Hand (Sd) - Fw * Back + Up * (0.07 * Sin (Ada.Numerics.Pi * Pull) - 0.14 * Pull);
                  end if;
               end loop;
            end if;
         end;
      end if;
   end Take_Down;

   --  Reverse the same movement to prise up the board. Seat the far
   --  edge first and roll the near one down under the builder's hands.
   function Seating (Work : Stroke) return Float is
     (if Work.Kind = Lay_Board then Work.Progress else 1.0 - Work.Progress);

   function Board_At (Work : Stroke; Rt, Dest : Vec3) return Frame is
      T : constant Float := Seating (Work);
      High : constant Float := 1.0 - Ease (T, 0.03, 0.50);
      Pitch : constant Float := 0.25 * (1.0 - Ease (T, 0.54, 0.77));
      X : Vec3 := Rt;
      Far, Y : Vec3;
   begin
      if Work.Braced in 1 .. 8 then
         declare
            A : constant Float := Float (Work.Braced - 1) * (Ada.Numerics.Pi / 4.0);
         begin
            X := (Cos (A), Sin (A), 0.0);
            if Dot (X, Rt) < 0.0 then
               X := X * (-1.0);
            end if;
         end;
      end if;
      Far := Cross (Up, X);
      Y := Far * Cos (Pitch) - Up * Sin (Pitch);
      return (X, Y, Cross (X, Y), Dest + (Far - Y) * 0.125
              + Up * (0.002 + 0.36 * High) - Far * (0.09 * High));
   end Board_At;

   procedure Seat_Board (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Fw, Rt, Dest : Vec3) is
      T : constant Float := Seating (Work);
      High : constant Float := 1.0 - Ease (T, 0.03, 0.50);
      Free : constant Float := Ease (T, 0.83, 1.0);
      Board : constant Frame := Board_At (Work, Rt, Dest);
      --  Fold both legs about the planted ankles. The knees come
      --  level with them, the hips sit further back at closer marks.
      Ankles : constant Vec3 := (P.Foot (Left) + P.Foot (Right)) * 0.5;
      Spine : constant Float := R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z;
      Back : constant Float := Float'Max (0.025, Float'Min (0.66 * R.Thigh,
        R.Shin + Spine + 0.10 - Dot (Dest - Ankles, Fw)));
      Rise : constant Float := Sqrt (R.Thigh ** 2 - Back ** 2);
      Shoulder : constant Float := 0.82 * (R.Upper_Arm + R.Forearm + Px) + 0.045;
   begin
      P.Pelvis := Ankles + Fw * (R.Shin - Back) + Up * Rise;
      P.Knee_Out := 0.0;
      P.Lean := Arccos (Float'Min (0.53, Float'Max (0.16, (Shoulder - Rise - R.Ankle) / Spine)))
        - 0.16 - 0.43 * High - 0.22 * Free;
      P.Bend := 0.28;
      P.Tilt := 0.0;
      P.Twist := 0.0;
      P.Look_Yaw := 0.0;
      P.Look_Pitch := 1.45 - P.Lean - P.Bend - 0.25 * High;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Grip := [others => 0.0];
      for Sd in Side loop
         declare
            --  The strong hand rolls over the lip first, the other
            --  holds the edge until the board is lined up.
            U : constant Float := T - (if Sd = Dom then 0.0 else 0.065);
         begin
            P.Pole_At (Sd) := Rt * Sign (Sd) - Fw * 0.65;
            P.Hand (Sd) := Board.O + Board.X * (0.23 * Sign (Sd))
              + Board.Y * (0.10 * Ease (U, 0.43, 0.64) - 0.15)
              + Board.Z * (0.055 * Ease (U, 0.35, 0.52) - 0.013)
              + (Up * 0.16 - Fw * 0.09) * Free;
         end;
      end loop;
   end Seat_Board;

   procedure Reach (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Height_Above_Ground : Float;
                    On_Step : Boolean := False; Pass_Turn : Float := 0.0) is
      Off : constant Side := Other (Dom);
      Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      C : constant Frame := Chest_Frame (R, P);
      Mid : constant Vec3 := C.O + C.Z * R.Joint (Upper_Arm_L).Z;
      Dest : constant Vec3 := Work.Target - Up * Height_Above_Ground;
      Span : constant Float := R.Upper_Arm + R.Forearm;
      --  One bout can span a course or the slope above the ladder. Work
      --  the piece in hand facing that course, within this person's reach.
      On_Bench : constant Boolean := Work.Kind in Hollow_Bowl | Seat_Staves | Fit_Handle;
      Forward : constant Float :=
        (if On_Bench then 0.85 * Span
         else Float'Min (0.78 * Span, Float'Max (0.72 * Span, Dot (Dest - Mid, Fw) - 0.12)));
      --  The croft and yard tops are both 80 cm high. Keep the supporting
      --  palm and the lower end of the haft above the planks.
      Drop : constant Float :=
        (if On_Bench then Float'Min (0.43 * Span, Mid.Z - Dest.Z - 0.06)
         else Float'Min (0.57 * Span, Float'Max (0.43 * Span, Mid.Z - Dest.Z + Work_Top * Px)));
      Mark : Vec3 := Mid + Fw * Forward - Up * (Drop - Work_Top * Px);
      Rise : constant Float := Lift (Work);
      High : constant Float := (case Work.Kind is
                                 when Set_Post => 0.19, when Fit_Joint | Fit_Rung | Raise_Gable => 0.13,
                                 when Seat_Staves => 0.075, when Fit_Handle => 0.16,
                                 when Lay_Thatch => 0.10, when others => 0.055);
      Side_Way : constant Float := (if Work.Kind in Lay_Thatch | Dress_Thatch then 0.10 else 0.22);
      Along : constant Float := (if Work.Kind = Dress_Thatch then 0.17 else 0.035);
      --  The back of the mallet passes the jaw halfway through the
      --  lift. Carry it forward on the arc and back over the shoulder.
      Arc : constant Float := (if Work.Kind in Set_Post | Fit_Joint | Fit_Handle | Fit_Rung | Raise_Gable then 0.12 * Sin (Ada.Numerics.Pi * Rise) else 0.0);
      Flat : constant Frame := Direction (Fw, Rt, Dom, (Kind => Work.Kind, others => <>));
      Goal : Points;
      F : Frames;
   begin
      if Work.Kind in Floor_Work then
         Seat_Board (R, P, Dom, Work, Fw, Rt, Dest);
         return;
      elsif Work.Kind in Dismantling then
         Take_Down (R, P, Dom, Work, Fw, Rt, Dest, Pass_Turn);
         return;
      elsif Work.Kind in Daub_Work then
         Daub_Wall (R, P, Dom, Work, Fw, Rt, Dest);
         return;
      elsif On_Step then
         Press_Thatch (R, P, Dom, Work, Fw, Rt, Dest);
         return;
      end if;
      if Hauling (Work) then
         --  Take a fresh grip above the belt. Sink at the knees and
         --  draw the line down with both hands in four short pulls.
         declare
            T : constant Float := (Work.Progress - Pegged) / (1.0 - Pegged);
            Pull : constant Float := 0.5 - 0.5 * Cos (8.0 * Ada.Numerics.Pi * T);
            Feet : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
            Hold, Axis : Vec3;
         begin
            P.Lean := 0.09 * (1.0 - Pull);
            P.Bend := 0.0;
            P.Tilt := 0.0;
            P.Twist := 0.0;
            P.Pelvis.Z := Feet + R.Hip - 0.04 - 0.12 * Pull;
            P.Look_Pitch := -0.30;
            P.Look_Yaw := 0.0;
            Hold := P.Pelvis + Fw * (0.53 * Span) + Up * (R.Joint (Chest).Z + 0.07 - Pull * 0.12);
            Axis := Normalize (Dest - Hold);
            P.Hand (Dom) := Hold + Axis * 0.085;
            P.Hand (Off) := Hold - Axis * 0.085;
            P.At_Palm := True;
            P.Reach := [others => True];
            P.Elbows := [others => 1.0];
            P.Pole_At := [others => (0.0, 0.0, 0.0)];
            P.Grip := [others => 0.0];
            return;
         end;
      end if;
      if Work.Braced > 0 or else Work.Kind in Fit_Rung | Raise_Gable then
         --  The timber stays put. Bend the knees and lean in until
         --  both hands can work at the near edge of its upper face.
         declare
            Feet : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
            Spine : constant Float := R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z;
            Contact : constant Vec3 := (if Work.Kind in Fit_Rung | Raise_Gable then Dest else Dest - Fw * 0.10 + Up * 0.125);
            Reach : constant Float := Dot (Contact - P.Pelvis, Fw) - 0.77 * Span;
         begin
            Mark := Contact;
            P.Lean := Arcsin (Float'Min (0.64, Float'Max (0.03, Reach / Spine)));
            P.Bend := 0.0;
            P.Tilt := 0.0;
            P.Twist := 0.0;
            P.Pelvis.Z := Float'Min (Feet + R.Hip - 0.05,
              Float'Max (Feet + R.Hip * 0.50, Mark.Z + 0.25 * Span - Spine * Cos (P.Lean)));
            P.Look_Pitch := 0.38 - P.Lean;
            P.Look_Yaw := 0.0;
            P.At_Palm := True;
         end;
      end if;
      Goal (Off) := (if Work.Kind = Fit_Rung then Guide (Work, Fw, Rt, Dom)
                     else Mark - Up * (Work_Top * Px) - Piece_Offset (Rt, Dom));
      if Work.Kind = Hollow_Bowl then
         --  Retract along the handle, then cut forward through the bowl.
         --  Aim the edge itself so the change in pitch keeps it on the cut.
         declare
            Edge : constant Frame := Direction (Fw, Rt, Dom, Work);
            Draw : constant Float := 0.075 * Sin (2.0 * Ada.Numerics.Pi * Phase (Work));
         begin
            Goal (Dom) := Mark - Face_At (Edge, Work.Kind) - Edge.Z * Draw + Up * (Rise * 0.075);
         end;
      else
         Goal (Dom) := Mark - Face_At (Flat, Work.Kind)
           + (Up * High + Rt * (Sign (Dom) * Side_Way)) * Rise + Fw * (Along * Rise + Arc);
      end if;
      if Work.Kind = Raise_Gable and then Work.Progress > 0.50 then
         declare
            T : constant Float := Ease (Work.Progress, 0.50, Pegged);
            Hook : constant Vec3 := P.Pelvis + Rt * (Sign (Off) * 0.20) + Fw * 0.12 + Up * 0.10;
         begin
            Goal (Dom) := Goal (Dom) + (Hook - Goal (Dom)) * T;
         end;
      end if;
      P.Hand := Goal;
      P.Reach := [others => True];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Grip := [others => 0.0];
      if P.At_Palm then
         return;
      end if;
      --  The solver targets wrists. Correct for the palm beyond the
      --  wrist as the elbow rotates. The bones keep their measured lengths.
      for Pass in 1 .. 2 loop
         Solve (R, P, F);
         for Sd in Side loop
            P.Hand (Sd) := Goal (Sd) + F (Hand (Sd)).Z * Px;
         end loop;
      end loop;
   end Reach;

   --  F is already in world coordinates, including ladder height and
   --  any turn about a doorway. The check reads exactly these frames.
   function Held (F : Frames; Heading : Float; Dom : Side; Work : Stroke; On_Step : Boolean := False) return Grip is
      Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      Tool : Frame := (if On_Step then Upward (Fw, Rt, Dom, Work.Kind) else Direction (Fw, Rt, Dom, Work));
      Turn : constant Float := (if Work.Kind in Hollow_Bowl | Seat_Staves then Sign (Dom) else 1.0);
   begin
      Tool.O := Palm (F, Dom);
      if Work.Kind in Floor_Work then
         return (Tool, Board_At (Work, Rt, Work.Target));
      elsif Work.Kind in Dismantling then
         return ((Rt, Fw, Up, Tool.O), (Rt, Fw, Up, Palm (F, Other (Dom))));
      elsif Work.Kind in Daub_Work then
         return ((Rt, Up, Fw * (-0.65), Tool.O + Fw * Daub_Inset_M),
                 (Rt, Fw, Up, Palm (F, Other (Dom)) + Up * 0.033));
      elsif On_Step then
         return (Tool, (Rt, Fw, Up, Palm (F, Other (Dom)) + Straw_Offset (Fw, Rt, Dom)));
      elsif Hauling (Work) then
         Tool.Z := Normalize (Work.Target - Tool.O);
         Tool.X := Normalize (Cross (Tool.Z, Up));
         Tool.Y := Cross (Tool.Z, Tool.X);
         return (Tool, (Tool.X, Tool.Y, Tool.Z, Palm (F, Other (Dom))));
      elsif Work.Kind = Take_From_Rests then
         declare
            A : constant Float := Heading - Turn_From_Rests (Work, Dom);
         begin
            return (Tool, Cradle (Work, (Cos (A), Sin (A), 0.0), (Sin (A), -Cos (A), 0.0)));
         end;
      elsif Work.Kind = Fit_Rung then
         return (Tool, (Rt, Fw, Up, Palm (F, Other (Dom)) + Fw * Grip_Inset));
      end if;
      return (Tool, (Rt * Turn, Fw * Turn, Up, Palm (F, Other (Dom)) + Piece_Offset (Rt, Dom)));
   end Held;

   function Bunch_Centre (A, B : Vec3) return Vec3 is ((A + B) * 0.5 - Up * 0.08);

   function Passed_Thatch (Lead : Frames; Lead_Yaw : Float; Receiver : Frames;
                           Receiver_Yaw, Progress : Float) return Frame is
      --  Let go as the upper hands draw back. The helper catches
      --  the bunch at full reach, just as in a solo lift.
      U : constant Float := Float'Max (0.0, Float'Min (1.0, (Progress - 0.06) / 0.24));
      A : constant Vec3 := Bunch_Centre (Palm (Lead, Left), Palm (Lead, Right));
      B : constant Vec3 := Bunch_Centre (Palm (Receiver, Left), Palm (Receiver, Right));
      Yaw : constant Float := Lead_Yaw + (Unwrap (Receiver_Yaw, Lead_Yaw) - Lead_Yaw) * Ease (U, 0.0, 1.0);
      Fw : constant Vec3 := (Cos (Yaw), Sin (Yaw), 0.0);
   begin
      return ((Fw.Y, -Fw.X, 0.0), Fw, Up, A + (B - A) * U + Up * (0.80 * U * (1.0 - U)));
   end Passed_Thatch;

   procedure Show (G : Grip; Work : Stroke; Dom : Side; Ladder_In_Hand : Frame;
                   On_Step : Boolean := False; Loose_Straw : Boolean := False) is
      Kind : Operation renames Work.Kind;
   begin
      case Kind is
         when Floor_Work =>
            --  The standing floor supplies the resting board on a lift.
            --  Crop the plank rail to a 5 cm board, top centred on O.
            if (Kind = Lay_Board and then Work.Progress < 1.0)
              or else (Kind = Lift_Board and then Seating (Work) < 0.77)
            then
               declare
                  B : Frame renames G.Piece;
               begin
                  Put_In (Rail (Plank => True), (B.X, B.Y, B.Z * 0.20, B.O - B.X * 0.50 - B.Z * 0.025));
               end;
            end if;
         when Draw_Pin =>
            Put_In (Pincers, G.Tool);
            if Work.Progress >= 0.30 then
               Put_In (Oak_Pin, (G.Tool.X, G.Tool.Y, G.Tool.Z, Face_At (G.Tool, Draw_Pin)));
            end if;
         when Lift_Thatch | Lift_Panel =>
            if Work.Progress >= 0.30 then
               declare
                  Mid : Frame := G.Tool;
               begin
                  if Kind = Lift_Thatch then
                     Mid.O := Bunch_Centre (G.Tool.O, G.Piece.O);
                     Put_In (Straw_Bunch, Mid);
                  else
                     Mid.O := (G.Tool.O + G.Piece.O) * 0.5;
                     Put_In (Wattle_Piece, Mid);
                  end if;
               end;
            end if;
         when Steady_Timber =>
            null;
         when Haul_Timber =>
            Put_Stretched (Lead_Rope, Work.Target, G.Tool.O);
            Put_Stretched (Lead_Rope, G.Tool.O, G.Piece.O);
            Put_Stretched (Lead_Rope, G.Piece.O, G.Piece.O - Up * 0.36);
         when Daub_Work =>
            Put_In (Daub_Pat, G.Piece);
            if Kind = Press_Daub and then Work.Progress in 0.20 .. 0.78 then
               Put_In (Daub_Pat, G.Tool);
            end if;
         when Raise_Gable =>
            if Hauling (Work) then
               Put_Stretched (Lead_Rope, Work.Target, G.Tool.O);
               Put_Stretched (Lead_Rope, G.Tool.O, G.Piece.O);
               Put_Stretched (Lead_Rope, G.Piece.O, G.Piece.O - Up * 0.52);
            else
               Put_In (Mallet, G.Tool);
            end if;
         when Set_Post | Fit_Joint =>
            Put_In (Mallet, G.Tool);
            Put_In ((if Kind = Set_Post then Post_End (Work.Braced > 0) else Pegged_Joint (Work.Braced > 0)), G.Piece);
            for J in 1 .. Work.Braced - 1 loop
               declare
                  Shaft : Frame := G.Piece;
               begin
                  Shaft.O := Shaft.O - Up * (0.25 * Float (J));
                  Put_In (Post_Block, Shaft);
               end;
            end loop;
         when Ladder_Work =>
            declare
               Fw : constant Vec3 := G.Piece.Y;
               Rt : constant Vec3 := G.Piece.X;
               Rails : constant Frame := Rails_At (Work, Fw, Rt);
               Rest : constant Frame := Cradle (Work, Fw, Rt);
               K : constant Natural := Rungs_In (Work);
            begin
               for J in -1 .. 1 loop
                  Put_In (Rung_Rest, (Rt, Fw, Up, Rest.O - Up * (Rest_M + Rail_Half_M) + Rt * (Float (J) * Rest_Spacing_M)));
               end loop;
               Put_In (Rung_Tray, Tray (Work, Fw, Rt, Dom));
               if Work.Kind = Take_From_Rests then
                  Put_In (Ladder, Ladder_In_Hand);
                  if not Stowed (Work) then
                     Put_In (Mallet, G.Tool);
                  end if;
                  return;
               end if;
               Put_In (Ladder (Rails_Only => True), Rails);
               for J in 0 .. Rung_Count - 1 loop
                  if J < K then
                     Put_In (Loose_Rung, (Rt, Fw, Up, Rails.O + Rt * Rung_Offset (J)));
                  elsif J = K and then Phase (Work) >= 0.28 then
                     Put_In (Loose_Rung, G.Piece);
                  else
                     Put_In (Loose_Rung, (Rt, Fw, Up, Blank_At (Work, Fw, Rt, Dom, J)));
                  end if;
               end loop;
               Put_In (Mallet, G.Tool);
            end;
         when Hollow_Bowl =>
            Put_In (Gouge, G.Tool);
            Put_In (Bowl_Blank, G.Piece);
         when Seat_Staves | Fit_Handle =>
            Put_In (Mallet, G.Tool);
            Put_In ((if Kind = Seat_Staves then Stave_Pair else Wedged_Haft), G.Piece);
         when Lay_Thatch | Dress_Thatch =>
            Put_In (Thatch_Paddle, G.Tool);
            --  Release a seated bunch under the eave. Out of reach,
            --  prepare a loose bunch and keep it in hand.
            if Loose_Straw or else (Kind = Lay_Thatch and then (not On_Step or else Work.Progress < Give_Straw)) then
               Put_In (Straw_Bunch, G.Piece);
            end if;
         when No_Work => null;
      end case;
   end Show;
end Castle.Wrights;
