with Ada.Numerics.Elementary_Functions;
with Castle.Math; use Castle.Math;
with Castle.Noise;

--  The colony supplies strokes for building and bench work. Its clock
--  is the builder's work, independent of the renderer's frame rate.
package Castle.Construction is
   --  Distances along both rails, in metres. The last step brings
   --  the trailing boot level with the leading one on the work rung.
   Half_Ladder_M : constant := 1.70;
   First_Rung_M : constant := 0.25;
   Rung_Step_M  : constant := 0.32;
   Rung_Count   : constant := 10;
   --  A detachable stage projects towards the climber from the work
   --  rung. The last two steps must lift clear of its outer edge.
   Stage_Depth_M : constant := 0.19;
   Stage_Half_M  : constant := 0.50;
   function Work_Rung (Foot, Top : Vec3) return Positive is
     (1 + Integer'Max (0, Integer ((Float'Min (1.85, 0.75 * Ada.Numerics.Elementary_Functions.Sqrt
       (Dot (Top - Foot, Top - Foot))) - First_Rung_M) / Rung_Step_M)));

   --  A temporary bay against a timber wall. Base is the ground
   --  contact of the approaching worker. Forward points at the face.
   --  The rear pair of standards carry the rungs and handholds.
   Scaffold_Rise_M : constant := 0.28;
   Scaffold_Half_M : constant := 0.39;
   Scaffold_Deck_M : constant := 0.24;
   Scaffold_Edge_M : constant := 0.04;
   Scaffold_Rail_M : constant := 0.30;
   Scaffold_Inner_M : constant := 2.0 * Scaffold_Deck_M - Scaffold_Edge_M - 0.04;
   Packed_Rungs : constant := 3;
   Scaffold_Grip_M : constant := 0.84;
   --  One reversible clock for setting down, opening and pinning a bay.
   --  Until the peg bites both boots stay on the ground. The ladder
   --  and the builder use the same points, even on a turned wall.
   Scaffold_Pin_Z : constant := 0.34;
   function Scaffold_Lift (Opening : Float) return Float is
     (0.10 * (1.0 - Castle.Noise.Smoothstep (0.00, 0.20, Opening)));
   function Scaffold_Front (Opening : Float) return Float is
     (Scaffold_Edge_M + 0.22 * (1.0 - Castle.Noise.Smoothstep (0.20, 0.54, Opening)));
   function Scaffold_Drop (Opening : Float) return Float is
     (Castle.Noise.Smoothstep (0.48, 0.68, Opening));
   function Scaffold_Pin (Opening : Float) return Float is
     (Castle.Noise.Smoothstep (0.73, 0.81, Opening));
   function Scaffold_Pin_Y (Opening : Float) return Float is
     (Scaffold_Front (Opening) - (0.105 - 0.045 * Scaffold_Pin (Opening)));

   type Scaffold is record
      Base, Forward : Vec3 := (0.0, 0.0, 0.0);
      Rungs : Natural range 0 .. 12 := 0;
   end record;
   No_Scaffold : constant Scaffold := (others => <>);
   --  Extend along one straight wall from the climbing end. The
   --  hinge, resting feet and walking clearance share this axis.
   subtype Scaffold_Side is Integer range -1 .. 1;
   Scaffold_Step_M : constant := 0.25;
   Scaffold_Steps : constant := 6;
   Scaffold_Span_M : constant := Scaffold_Step_M * Scaffold_Steps;
   Scaffold_Post_M : constant := Scaffold_Edge_M + 0.040;
   function Scaffold_Across (S : Scaffold) return Vec3 is
     ((S.Forward.Y, -S.Forward.X, 0.0));
   function Scaffold_Distance (S : Scaffold; Wing : Scaffold_Side; P : Vec3) return Float is
     (declare
         D : constant Vec3 := P - (S.Base + S.Forward * Scaffold_Deck_M);
         Axis : constant Vec3 := Scaffold_Across (S) * Float (Wing);
         Away : constant Vec3 := D - Axis * Float'Max (0.0, Float'Min (Scaffold_Span_M, Dot (Axis, D)));
      begin
         Ada.Numerics.Elementary_Functions.Sqrt (Away.X ** 2 + Away.Y ** 2));
   --  Three rises fit under a lintel even with the grips and both
   --  soles lifted. Set down before sliding the pegged rails to size.
   function Scaffold_Height (S : Scaffold; Opening : Float) return Float is
     (Scaffold_Rise_M * (Float (Packed_Rungs) + Float (S.Rungs - Packed_Rungs)
                        * Castle.Noise.Smoothstep (0.20, 0.68, Opening)));
   --  Show_Scaffold includes the lift of the folded frame. Lower it
   --  by that same distance when the feet of the bay rest at the rack.
   function Folded_Scaffold (Feet, Bearing : Vec3; Lift : Float) return Scaffold is
     (Base => Feet - (0.0, 0.0, Scaffold_Lift (0.0) * (1.0 - Lift)),
      Forward => Bearing, Rungs => Packed_Rungs);
   function Scaffold_Top (S : Scaffold) return Vec3 is
     (S.Base + S.Forward * Scaffold_Deck_M + (0.0, 0.0, Float (S.Rungs) * Scaffold_Rise_M));
   function Scaffold_At (S : Scaffold; Phase : Float) return Vec3 is
     (S.Base + (Scaffold_Top (S) - S.Base) * Phase);

   --  A portable low step for a standing worker. The origin is the
   --  worker's starting floor, with the step in front of their boots.
   Step_Half_M : constant := 0.34;
   Step_Depth_M : constant := 0.36;
   Step_Forward_M : constant := 0.36;
   Step_Up_M : constant := 0.30;
   function Step_Facing (Feet, Mark : Vec3) return Vec3 is
     (Normalize ((Mark.X - Feet.X, Mark.Y - Feet.Y, 0.0)));

   --  Shared by the roof survey and the two-handed lift. The shaft
   --  passes the worker's shoulders above the forward edge of the step.
   Fork_Guide_M : constant := Step_Forward_M + 0.32;
   function Fork_In_Range (Offset, Forward, Across : Vec3) return Boolean is
     (Offset.Z in 2.875 .. 3.875 and then Dot (Offset, Forward) in 0.76 .. 1.60
      and then abs Dot (Offset, Across) <= 0.25);

   type Operation is (No_Work, Set_Post, Fit_Joint, Lay_Thatch, Dress_Thatch,
                      Hollow_Bowl, Seat_Staves, Fit_Handle, Fit_Rung, Take_From_Rests, Raise_Gable,
                      Mix_Daub, Press_Daub, Draw_Pin, Lift_Thatch, Lift_Panel, Haul_Timber, Steady_Timber,
                      Lay_Board, Lift_Board);
   subtype Floor_Work is Operation range Lay_Board .. Lift_Board;
   subtype Dismantling is Operation range Draw_Pin .. Steady_Timber;
   --  Presentation only. The extension order, material account and
   --  time when the old opening becomes passable remain Pen_Bout's.
   Show_Dismantling : Boolean := True;
   subtype Daub_Work is Operation range Mix_Daub .. Press_Daub;
   --  Measure to the panel surface. The hand presses a small pat
   --  of clay against it. A higher course calls for mixing by hand.
   Daub_Inset_M : constant := 0.09;
   function Can_Press (Distance, Height : Float) return Boolean is
     (Distance in 0.60 .. 0.86 and then Height in 0.375 .. 1.375
      and then (Height <= 1.125 or else Distance <= 0.74));
   subtype Ladder_Work is Operation range Fit_Rung .. Take_From_Rests;
   type Stroke is record
      Kind     : Operation := No_Work;
      Target   : Vec3 := (0.0, 0.0, 0.0);
      Progress : Float range 0.0 .. 1.0 := 0.0;
      --  Consecutive blocks from the seat of a timber to the blow.
      --  Zero for a loose piece prepared in hand.
      --  For flooring, the board's axis is (Braced - 1) eighth
      --  turns from +X, or zero to lay it across the worker.
      Braced : Natural := 0;
   end record;
   At_Rest : constant Stroke := (others => <>);

   --  A camp end frame. Rest and Seat are the centre of the foot
   --  on the trestles and on the wall. Inward points down the ridge.
   type Gable is record
      Rest, Seat, Inward : Vec3 := (0.0, 0.0, 0.0);
      Rise, Half_Span : Float := 0.0;
      Blocks : Natural := 0;
   end record;
   No_Gable : constant Gable := (others => <>);
   Gable_Rest_M : constant := 0.73;
   Pegged : constant := 0.56;
   function Peg (G : Gable) return Vec3 is
     (G.Rest + G.Inward * G.Rise + (0.0, 0.0, 0.145));
   function Sheave (G : Gable) return Vec3 is
     (G.Seat + (0.0, 0.0, G.Rise + 0.55));
   function Hauling (W : Stroke) return Boolean is
     (W.Kind = Raise_Gable and then W.Progress >= Pegged);

   --  Drive the near end through the rail. The far end is shouldered
   --  in the opposite rail before the mallet descends.
   Rail_Half_M : constant := 0.03;
   Half_Width_M : constant := 0.20;
   Rest_M : constant := 0.88;
   Reach_M : constant := 0.56;
   Rest_Spacing_M : constant := 1.51;
   function Rungs_In (Work : Stroke) return Natural is
     (if Work.Kind = Take_From_Rests then Rung_Count
      else Natural (Float'Floor (Work.Progress * Float (Rung_Count))));
   function Rung_Offset (Index : Natural) return Float is
     (First_Rung_M + Rung_Step_M * Float (Index) - Half_Ladder_M);

   --  The same axe cuts through a trunk from the side and takes out a
   --  stump from above. The last blow completes the tree's work clock.
   type Cut_Kind is (No_Cut, Fell_Tree, Cut_Stump);
   type Axe_Stroke is record
      Kind : Cut_Kind := No_Cut;
      Mark : Vec3 := (0.0, 0.0, 0.0);
      Progress : Float range 0.0 .. 1.0 := 0.0;
   end record;
   Axe_Down : constant Axe_Stroke := (others => <>);
   Swing_S : constant := 1.5;
end Castle.Construction;
