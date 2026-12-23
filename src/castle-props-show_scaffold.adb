separate (Castle.Props)
procedure Show_Scaffold (S : Castle.Construction.Scaffold; Opening : Float := 1.0;
                         Wing : Castle.Construction.Scaffold_Side := 0) is
   use Castle.Construction;
   Up     : constant Vec3 := (0.0, 0.0, 1.0);
   Across : constant Vec3 := Scaffold_Across (S);
   Base   : constant Vec3 := S.Base + Up * Scaffold_Lift (Opening);
   Top    : constant Float := Scaffold_Height (S, Opening);
   Fixed  : constant Float := Float'Min (Top, Float (Packed_Rungs) * Scaffold_Rise_M);
   Extend : constant Boolean := Top > Fixed + 0.001;
   Steps  : constant Natural := Natural'Max (Packed_Rungs, S.Rungs);
   Edge   : constant Float := Scaffold_Edge_M;
   Front  : constant Float := Scaffold_Front (Opening);
   Rail   : constant Float := Scaffold_Rail_M;
   Back   : constant Float := 2.0 * Scaffold_Deck_M - Edge;
   Inner  : constant Float := Scaffold_Inner_M;
   Sole   : constant := 0.045;
   Beam   : constant := 0.080;
   Radius : constant := 0.0275;
   Board  : constant := 2.0 * Radius;  --  the top rung slides along the bearers
   Seat   : constant Float := Top - Board - 0.5 * Beam;
   --  Let the leading underside swing past the handrails. The hinge
   --  sits between the ends of the two bearers on the wall side.
   Hinge  : constant Float := Back - 0.020;
   Pivot  : constant Float := Top - 0.015;
   Gap    : constant := 0.006;
   Width  : constant Float := (Hinge - (Edge + 0.040) - 2.0 * Gap) / 3.0;

   --  Two sliding leaves with three pairs of short standards.
   Oak   : Castle.Figures.Placements (1 .. 2 * 3 + 3 + 2 + 2 * 4 + 2 * 3 + 3 * 6 + 2);
   Poles : Castle.Figures.Placements (1 .. (if Extend then 10 else 6));
   Ash   : Castle.Figures.Placements (1 .. Steps + 2 * 6 + 1 + 2 * 4 + 3 * 2);
   N, Pins : Natural := 0;

   function Point (X, Y, Z : Float) return Vec3 is
     (Base + Across * X + S.Forward * Y + Up * Z);

   --  The bench boards have a metre of grain along local Y.
   procedure Plank (A, B, Normal : Vec3; Wide, Deep : Float) is
      D : constant Vec3 := B - A;
   begin
      N := N + 1;
      Oak (N) := (Normalize (Cross (D, Normal)) * (Wide / (4.0 * Px)),
                  D, Normal * (Deep / (2.0 * Px)), (A + B) * 0.5);
   end Plank;

   procedure Dowel (Centre : Vec3; Length, R : Float; Inward : Boolean := False) is
      Scale : constant Float := R / (Rung_Half * Px);
   begin
      Pins := Pins + 1;
      Ash (Pins) := (if Inward then (Across * Scale, S.Forward * (Length / (8.0 * Px)), Up * Scale, Centre)
                     else (S.Forward * (-Scale), Across * (Length / (8.0 * Px)), Up * Scale, Centre));
   end Dowel;

   --  A single hinged leaf. Two battens keep all three boards together.
   procedure Deck is
      Angle : constant Float := (1.0 - Scaffold_Drop (Opening)) * (0.5 * Ada.Numerics.Pi);
      Outward : constant Vec3 := Up * Sin (Angle) - S.Forward * Cos (Angle);
      Normal : constant Vec3 := Up * Cos (Angle) + S.Forward * Sin (Angle);
      function At_Deck (X, Along, Depth : Float) return Vec3 is
        (Point (X, Hinge, Pivot) + Outward * Along + Normal * (0.015 - Depth));
   begin
      Dowel (Point (0.0, Hinge, Pivot), 2.0 * Scaffold_Half_M, 0.014);
      for J in 0 .. 2 loop
         declare
            D : constant Float := Width * 0.5 + Float (J) * (Width + Gap);
         begin
            Plank (At_Deck (-Scaffold_Half_M, D, Board * 0.5),
                   At_Deck (Scaffold_Half_M, D, Board * 0.5), Normal, Width, Board);
         end;
      end loop;
      for Side in Boolean loop
         declare
            X : constant Float := (if Side then 0.16 else -0.16);
         begin
            Plank (At_Deck (X, 0.032, Board + 0.012), At_Deck (X, 0.298, Board + 0.012), Normal, 0.045, 0.024);
         end;
      end loop;
   end Deck;

   --  After the hinge comes down, expose the two nested leaves.
   --  Stop the standards below the boards. Only the original
   --  climbing end has grips above the worker's feet.
   procedure Side_Deck is
      T : constant Float := Float'Min (1.0, (Opening - 0.68) / 0.30);
      Travel : constant Float := T * T * (3.0 - 2.0 * T);
      Dir : constant Float := Float (Wing);
      Leaf : constant Float := Scaffold_Span_M * 0.5 * Travel;
      Last : Float := Rail;
      procedure Trestle (Distance : Float) is
         X : constant Float := Dir * Distance;
         Low : constant Float := Sole + 0.034;
         High : constant Float := Seat - 0.035;
      begin
         --  Stacked standards share their outline until they separate.
         if Distance - Last < 0.070 then
            return;
         end if;
         Plank (Point (X, 0.0, Sole * 0.5), Point (X, Back, Sole * 0.5), Up, 0.095, Sole);
         Plank (Point (X, Edge, Seat), Point (X, Back, Seat), Up, 0.075, Beam);
         for Rear in Boolean loop
            declare
               Y : constant Float := (if Rear then Inner else Scaffold_Post_M);
            begin
               Plank (Point (X, Y, Sole), Point (X, Y, Seat), Across, 0.068, 0.068);
               Dowel (Point (X, Y, Seat), 0.114, 0.013, Inward => True);
               if Top >= 2.0 * Scaffold_Rise_M then
                  Plank (Point (Dir * Last, (if not Rear and then Last = Rail then Front else Y),
                                (if Rear then Low else High)),
                         Point (X, Y, (if Rear then High else Low)), S.Forward, 0.047, 0.032);
               end if;
            end;
         end loop;
         Last := Distance;
      end Trestle;
   begin
      if Leaf <= Gap then
         return;
      end if;
      --  A pair of ledgers carries both cut ends at the butt joint.
      for Rear in Boolean loop
         declare
            Y : constant Float := (if Rear then Inner - 0.053 else Edge + 0.087);
         begin
            Plank (Point (Dir * (Rail - 0.065), Y, Top - Board - 0.030),
                   Point (Dir * (Rail + 2.0 * Leaf), Y, Top - Board - 0.030), Up, 0.060, 0.060);
         end;
      end loop;
      for L in 0 .. 1 loop
         declare
            Start : constant Float := Scaffold_Half_M + Float (L) * Leaf;
         begin
            for J in 0 .. 2 loop
               declare
                  Y : constant Float := Hinge - Width * 0.5 - Float (J) * (Width + Gap);
               begin
                  Plank (Point (Dir * (Start + Gap), Y, Top - Board * 0.5),
                         Point (Dir * (Start + Leaf), Y, Top - Board * 0.5), Up, Width, Board);
               end;
            end loop;
         end;
      end loop;
      Trestle (Rail + (Scaffold_Span_M * 0.5 - Rail) * Travel);
      Trestle (Rail + (Scaffold_Span_M - Rail) * Travel);
      Trestle (Rail + Scaffold_Span_M * Travel);
   end Side_Deck;

   --  The upper pin turns in place. The foot slides down the other
   --  post as the frames come together, keeping the timber one length.
   procedure Brace (Sign, Low, High : Float) is
      X : constant Float := Sign * (Rail + 0.051);
      Y1 : constant Float := (if Sign > 0.0 then Front else Inner);
      Y2 : constant Float := (if Sign > 0.0 then Inner else Front);
      Drop : constant Float := Sqrt ((High - Low) ** 2 + (Inner - Edge) ** 2 - (Inner - Front) ** 2);
      Peg : constant Float := Sign * (Rail + 0.030);
   begin
      Plank (Point (X, Y1, High), Point (X, Y2, High - Drop), Across, 0.054, 0.032);
      Dowel (Point (Peg, Y1, High), 0.096, 0.012);
      Dowel (Point (Peg, Y2, High - Drop), 0.096, 0.012);
   end Brace;
begin
   if S.Rungs = 0 then
      return;
   end if;
   for Side in 0 .. 1 loop
      declare
         Sign : constant Float := (if Side = 0 then -1.0 else 1.0);
         X : constant Float := Sign * Rail;
         Bearing : constant Float := Sign * (Rail - 0.065);
         Pin : constant Float := Scaffold_Pin_Y (Opening);
      begin
         --  The two sole plates and rear standards stay together. The
         --  ladder slides outside the beams carrying the hinged deck.
         Plank (Point (X, 0.0, Sole * 0.5), Point (X, Back, Sole * 0.5), Up, 0.11, Sole);
         --  The longer stiles slide inside the pegged lower pair.
         --  Keep the pin and the shoulder of each joint on its sleeve.
         Poles (1 + Side) := (Across, S.Forward, Up * (Fixed + Scaffold_Grip_M - Sole), Point (X, Front, Sole));
         Poles (3 + Side) := (Across, S.Forward, Up * (Fixed - Board - Sole), Point (X, Inner, Sole));
         Dowel (Point (X, Front, Fixed + Scaffold_Grip_M - 0.10), 0.108, 0.012);
         Dowel (Point (X, Inner, Fixed - Board - 0.10), 0.108, 0.012);
         if Extend then
            Poles (7 + Side) := (Across * 0.83, S.Forward * 0.83, Up * (Top - Fixed),
                                 Point (X, Front, Fixed + Scaffold_Grip_M));
            Poles (9 + Side) := (Across * 0.83, S.Forward * 0.83, Up * (Top - Fixed),
                                 Point (X, Inner, Fixed - Board));
         end if;
         Plank (Point (Bearing, 0.0, Seat), Point (Bearing, Back, Seat), Up, 0.060, Beam);
         Plank (Point (Bearing, Hinge, Top - Board + 0.020), Point (Bearing, Back, Top - Board + 0.020),
                Up, 0.050, 0.040);
         Dowel (Point (X - Sign * 0.035, Front, Seat), 0.145, 0.015);
         Dowel (Point (X - Sign * 0.035, Inner, Seat), 0.145, 0.015);
         --  The palm drives the broad end in flush against the collar.
         Poles (5 + Side) := (Across * 0.84, Up * (-0.84), S.Forward * 0.008,
                             Point (X, Front - 0.040, Scaffold_Pin_Z));
         Dowel (Point (X, Pin + 0.063, Scaffold_Pin_Z), 0.094, 0.013, Inward => True);
         Dowel (Point (X, Pin + 0.010, Scaffold_Pin_Z), 0.020, 0.024, Inward => True);
      end;
   end loop;
   Deck;
   if Wing /= 0 and then Opening > 0.68 then
      Side_Deck;
   end if;
   --  Each rung stays with the rising bearer until it reaches its
   --  mortise. Draw the nested group only once, on the leading edge.
   for J in 1 .. Steps - 1 loop
      exit when Float (J) * Scaffold_Rise_M >= Top - 0.001;
      Dowel (Point (0.0, Front, Float (J) * Scaffold_Rise_M - Radius), 2.0 * Rail + 0.070, Radius);
   end loop;
   Dowel (Point (0.0, Front, Top - Radius), 2.0 * Rail + 0.070, Radius);

   --  The second cross rides up with the deck. The two sets lap
   --  until the bay reaches twice its packed height.
   if Top >= 2.0 * Scaffold_Rise_M then
      declare
         Tiers : constant Positive := (if Extend then 2 else 1);
         Room : constant Float := Top - Board - Beam - Sole;
         Span : constant Float := Float'Max (Fixed - Board - Beam - Sole, Room * 0.5);
      begin
         for J in 1 .. Tiers loop
            declare
               Bottom : constant Float := Sole + (if J = 1 then 0.0 else Room - Span);
               Low : constant Float := Bottom + 0.035;
               High : constant Float := Bottom + Span - 0.020;
               Foot : constant Float := Float'Max (Scaffold_Pin_Z, Low);
            begin
               Plank (Point (-Rail, Inner - 0.017, Low), Point (Rail, Inner - 0.017, High), S.Forward, 0.058, 0.030);
               Plank (Point (Rail, Inner + 0.017, Low), Point (-Rail, Inner + 0.017, High), S.Forward, 0.058, 0.030);
               Brace (-1.0, Foot, High);
               Brace (1.0, Foot, High);
            end;
         end loop;
      end;
   end if;
   Castle.Figures.Add_Rigid (Shaft, Poles);
   Castle.Figures.Add_Rigid (Bee_Look (Hive_Wood), Oak (1 .. N));
   Castle.Figures.Add_Rigid (Loose_Rung, Ash (1 .. Pins));
end Show_Scaffold;
