with Castle.Cart_Turns;
separate (Castle.Colony)
procedure Step_Cart_Trip (I : Positive; K : Positive) is
   --  A cart drawn into the stable's pen by a horse its leader leads (the spec, "The carts kept there"),
   --  train K's legs from 21: 21 to stand before the horse; 22 with it to beside the cart; 23 on to
   --  before its shafts; 24 the horse backed into them (Back_In_S); 25 horse and cart to a metre behind
   --  the cart's place in the pen (not when the cart stands in line behind its place, turned its way:
   --  In_Line_Behind; in the stalls' yard by way of 29, to the path straight out from there, Yard_Gate);
   --  26 straight on until the cart stands there, where it is set down; 27 the horse led on out of its
   --  shafts; 28 to its own place in the pen, where it is left.
   --  A stockhand's trip with it (the spec, "A stockhand's cart"; T.Haul): 21 to 24 as above, from the stable's
   --  yard; 31 horse and cart to a metre behind where the cart is to stand on the path beside the
   --  stockpile; 32 on until it stands there; 33 the cart stands in its horse's shafts and its leader
   --  carries loads from the stockpile's places to it (Haul_Load); 34 and 35 to the path before the
   --  stockyard's staging likewise; 36 it carries them from the cart to the staging's places
   --  (Haul_Unload); then 31 again, or home by 29, 25 and 26.  37: horse and cart turned about where they
   --  stand, before they leave a stand for a place that lies behind them (Leave_For).  With Cart_Ways, legs
   --  31, 34 and 29 (and 25 from a stand) go by a way of a cart's own (Cart_Way: the spec, "A cart's own
   --  way"), the turn about where they stand only where none is found.  38: on to the end of the path, to turn
   --  about there (End_Turns).  45 to 50: horse and cart turned about by hand where they stand (Hand_Turns:
   --  the spec, "Turned about by hand"; below).
   M     : Member renames Band (I);
   T     : Train_Rec renames Trains (K);
   Early : constant Boolean := Loan.Slot = K;
   Scale : constant Float := Arrival_Pace / Float'Max (0.1, M.Speed);
   Ok    : Boolean;
   A     : constant Vec3 := (Cos (T.Stand_Turn), Sin (T.Stand_Turn), 0.0);
   function Behind_P return Vec3 is (T.Stand - A * 1.0);
   function Ahead_P return Vec3 is (T.Stand + A * Cart_Back_M);
   function Out_P return Vec3 is (T.Stand + A * (Cart_Back_M + 1.4));

   --  Its way, from From to To, as crumbs (a straight line, a crumb every Crumb_M at most).
   procedure Seed (From, To : Vec3) is
      L : constant Float := Flat_Dist (From, To);
      N : constant Positive := Positive'Min (Crumb_Most, Natural (Float'Floor (L / Crumb_M)) + 2);
   begin
      T.N := N;
      for J in 1 .. N loop
         T.Crumbs (J) := From + (To - From) * (Float (J - 1) / Float (N - 1));
      end loop;
   end Seed;

   --  The cart set down: at its place in the pen if its bed fits there, else as near as it fits on the
   --  pen's ground (a metre at a time and round, three at most), else where it is (Set_Cart_Down).
   procedure Set_Down_In_Pen is
      C   : Cart_Rec renames Carts (T.Cart);
      Z   : constant Natural := Stable;
      Row : Integer;
      --  (Clear_Of_Pen: a bed's middle or either end at (Cx, Cy) quarters of a metre, along its place's way, in the
      --  pen or the building: with two stockhands a cart come home to a place the other's bed took was set down
      --  a metre over the yard's back, in the pen, and drawn out of it through the fence by the stable's next trip)
      function In_Pen_Or_Building (Cx, Cy : Integer) return Boolean is
         P  : constant Vec3 := (Float (Cx) * 0.25, Float (Cy) * 0.25, 0.0);
         Ah : constant Vec3 := (Cos (T.Stand_Turn), Sin (T.Stand_Turn), 0.0);
      begin
         for U in -1 .. 1 loop
            if Stable_Part_At (P.X + Ah.X * Float (U), P.Y + Ah.Y * Float (U)) in Building | Pen then
               return True;
            end if;
         end loop;
         return False;
      end In_Pen_Or_Building;
      procedure Stand (Cx, Cy : Integer; Along_X : Boolean; Turn : Float) is
      begin
         C.P := (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (Row + 1) * 0.25);
         C.X := Along_X;
         C.Slant := T.Stand_Slant;                 --  (blob 55) (aslant, where its place is)
         C.Turn := Turn;
         Lay_Bed (C.P, C.X, Lay => True, Slant => C.Slant);
         C.Set := True;
         C.Towed := False;
         C.Bound := False;
         C.By := 0;
      end Stand;
   begin
      if Z > 0 then
         for Ring in 0 .. 3 loop
            for Step in 0 .. (if Ring = 0 then 0 else 11) loop
               declare
                  An : constant Float := Float (Step) * Ada.Numerics.Pi / 6.0;
                  Cx : constant Integer := Integer (Float'Rounding ((T.Stand.X + Float (Ring) * Cos (An)) * 4.0));
                  Cy : constant Integer := Integer (Float'Rounding ((T.Stand.Y + Float (Ring) * Sin (An)) * 4.0));
               begin
                  if Bed_Fits (Cx, Cy, T.Stand_X, Z, B (T.Stand.Z) - 1, Row, Slant => T.Stand_Slant)
                    and then not (Clear_Pen_On and then In_Pen_Or_Building (Cx, Cy))
                  then
                     Stand (Cx, Cy, T.Stand_X, T.Stand_Turn);
                     C.From := C.P;
                     return;
                  end if;
               end;
            end loop;
         end loop;
      end if;
      Set_Cart_Down (C.P, T.Cart);
      C.From := C.P;
   end Set_Down_In_Pen;

   --  The trip over: the cart (in tow) set down where it is, the horse left where it is, the member back
   --  to its work; Fail: it does not try it again for a while.
   procedure Done (Fail : Boolean) is
      Key : constant Natural := (if T.Haul > 0 then Haul_Fail else Stable_Fail);   --  (a stockhand's trip: its memo)
   begin
      if Early then
         if T.Cart > 0 and then Carts (T.Cart).Towed then
            --  A blocked turn or a failed carry never moves the
            --  team. Rejoin the head on foot before trying to tow.
            Early_Hauls.Release_Logs;
            if T.Leg not in 33 | 36 | 53 then
               T.Ahead := M.Pos;
            end if;
            T.Site := 0;
            T.Leg := 53;
            T.Hold := 0.0;
            M.Route.N := 0;
            return;
         end if;
         Early_Hauls.Finish;
      end if;
      if T.Cart in 1 .. N_Carts then
         if Carts (T.Cart).Towed then
            Set_Cart_Down (Carts (T.Cart).P, T.Cart);      --  (where it is, or near)
            Carts (T.Cart).From := Carts (T.Cart).P;
         end if;
         Carts (T.Cart).Bound := False;
         Carts (T.Cart).By := 0;
      end if;
      if T.Horse in 1 .. N_Horses then
         Horses (T.Horse).Cart := 0;
      end if;
      T.Leader := 0;
      T.Cart := 0;
      T.Side := 0;
      M.State := Idle;
      M.Route.N := 0;
      M.Wait := 1.0;
      if Fail then
         Remember_Failure (M, Key, Seconds => Cart_Trip_Wait_S);
      end if;
   end Done;

   --  On to Goal, or (no way) the trip over.
   procedure Next (Leg : Natural; Goal : Vec3) is
   begin
      T.Leg := Leg;
      M.Goal := Goal;
      if not Route_To (M, Goal) then
         Done (Fail => True);
      end if;
   end Next;

   ------------------------------------------------------------------ a stockhand's cart, standing

   Reach_M : constant := 0.55;                    --  (as a place is reached into: Step_Camp)
   --  beside the cart's bed, on the side nearer its leader
   function Beside_Cart return Vec3 is
      C  : Cart_Rec renames Carts (T.Cart);
      N  : constant Vec3 := (-Sin (C.Turn), Cos (C.Turn), 0.0);
      Sd : constant Float := (if (M.Pos.X - C.P.X) * N.X + (M.Pos.Y - C.P.Y) * N.Y >= 0.0 then 1.0 else -1.0);
      Off : constant Float := Float (Cart_Wide_B) * 0.125 + 0.5;
   begin
      return On_Ground (C.P.X + N.X * Off * Sd, C.P.Y + N.Y * Off * Sd);
   end Beside_Cart;
   --  its hour to stop: hungry, or its bed hour within the hour
   function Day_Is_Done return Boolean is
      Hour : constant Float := Float (Now_Hours - 24.0 * Long_Float'Floor (Now_Hours / 24.0));
   begin
      return (Needs_On and then M.Fed < Hungry_At) or else Hour > Bed_Hour - 1.0 or else Hour < Wake_Hour;
   end Day_Is_Done;
   ------------------------------------------------------------------ a cart's own way (the spec, "A cart's own way")

   --  The way horse and cart face: from the horse to its leader (as they came), else as the cart points.
   function Train_Front return Vec3 is
      Hp : constant Vec3 := Horses (T.Horse).P;
      D  : constant Float := Flat_Dist (Hp, M.Pos);
   begin
      if D > 0.3 then
         return ((M.Pos.X - Hp.X) / D, (M.Pos.Y - Hp.Y) / D, 0.0);
      end if;
      return (Cos (Carts (T.Cart).Turn), Sin (Carts (T.Cart).Turn), 0.0);
   end Train_Front;
   --  Whether its leader walks a way of a cart's own (made by Cart_Way, with no stamps: not found again on the
   --  way, nor turned about on it)
   function On_Cart_Way return Boolean is
     (Cart_Ways_On and then M.Route.N >= 2 and then M.Route.N_Stamps = 0
      and then Castle.Nav."=" (M.Route.Result, Castle.Nav.Found));
   --  The way horse and cart are to come to the goal of leg Leg facing (Cart_Ways: a place, along it; the stable's
   --  path, any way, or into the stalls' yard; a hovel's door, any way)
   function Facing_For (Leg : Natural) return Vec3 is
     (if T.Haul = 4 and then Leg = 34 then (0.0, 0.0, 0.0)
      elsif Leg in 31 | 34 | 25 then (Cos (T.Stand_Turn), Sin (T.Stand_Turn), 0.0)
      elsif Leg = 29 and then Stable > 0 then Into_Yard else (0.0, 0.0, 0.0));
   --  On to Goal by leg Leg by a way of a cart's own, coming there facing Facing (none: any way): Ok False where
   --  none is found (nothing done)
   procedure Way_On (Leg : Natural; Goal, Facing : Vec3; Ok : out Boolean) is
   begin
      Ok := False;
      if not Cart_Ways_On then
         return;
      end if;
      if Early and then T.Haul = 4 and then Leg = 34 then
         Ok := Early_Hauls.To_Site (M.Pos, Train_Front, T.Site, Loan, M.Route);
      else
         Cart_Way (M.Pos, Train_Front, Goal, Facing, M.Route, Ok,
                   Last_On_Foot => T.Haul = 4 and then Leg = 34 and then Cargo_Steps,
                   Camp_Team => (if Early then T.Horse else 0));
      end if;
      if not Ok and then not Early and then abs Facing.X + abs Facing.Y > 0.5 then
         Cart_Way (M.Pos, Train_Front, Goal, (0.0, 0.0, 0.0), M.Route, Ok);   --  (come to it any way: Stood_Flipped)
      end if;
      if Ok then
         T.Leg := Leg;
         M.Goal := Goal;
         M.Leg := 1;
         M.Along := 0.0;
         M.Check_Tick := Tick_N + Tick_Hz / 2;
         Ways_Found_N := Ways_Found_N + 1;
      end if;
   end Way_On;

   --  Straight on to Goal by leg Leg (Cart_Ways: a way made straight from where its leader stands, every half
   --  metre, not searched for: legs 26, 32 and 35, the cart drawn straight on to its place from the metre
   --  behind it, and 25, from the stable's path straight into its yard; the way its leader would find began a
   --  little off where it stood, and the cart in tow swung up to 20 degrees in a step at that corner); else its
   --  leader's own way, as before.
   procedure Straight_On (Leg : Natural; Goal : Vec3) is
      L : constant Float := Flat_Dist (M.Pos, Goal);
      N : constant Positive := Positive'Min (Castle.Nav.Max_Points, Natural (Float'Ceiling (L / 0.5)) + 1);
   begin
      if not Cart_Ways_On or else L < 0.05 or else N < 2 then
         Next (Leg, Goal);
         return;
      end if;
      for J in 1 .. N loop
         declare
            P : constant Vec3 := M.Pos + (Goal - M.Pos) * (Float (J - 1) / Float (N - 1));
         begin
            M.Route.Pts (J).P := (if J = 1 then M.Pos else On_Ground (P.X, P.Y));
            M.Route.Pts (J).D := L * Float (J - 1) / Float (N - 1);
            M.Route.Pts (J).T := M.Route.Pts (J).D / Castle.Nav.Walk_Speed;
         end;
      end loop;
      M.Route.N := N;
      M.Route.Result := Castle.Nav.Found;
      M.Route.N_Stamps := 0;
      M.Route.Overflow := False;
      M.Leg := 1;
      M.Along := 0.0;
      M.Check_Tick := Tick_N + Tick_Hz / 2;
      T.Leg := Leg;
      M.Goal := Goal;
   end Straight_On;

   ------------------------------------------------------------------ turned about by hand (the spec, "Turned about by hand")

   --  A bough can be the highest walking floor even when the column
   --  beside the cart is clear. On a larger change than a step, use
   --  the ground Room_For_Hand checks beneath the horse and handler.
   function Hand_Ground (X, Y, Near : Float) return Vec3 is
      P : constant Vec3 := On_Ground (X, Y);
   begin
      if abs (P.Z - Near) > Float (Castle.Nav.Climb_B) * 0.25 then
         declare
            Row : constant Integer := Top_By (B (X), B (Y), B (Near) - 1);
         begin
            if Row >= 0 then
               return (X, Y, Float (Row + 1) * 0.25);
            end if;
         end;
      end if;
      return P;
   end Hand_Ground;

   --  The point A metres on along the way the cart's shafts pointed as the turn began (Goal_Turn), L to the side
   --  of its middle line the turn is done on (T.Side), from where the cart's middle stood then (T.Ahead: its
   --  leader's place at a stand is not wanted again before the next stand's): on the ground
   function Hand_P (A, L : Float) return Vec3 is
      C  : Cart_Rec renames Carts (T.Cart);
      Dx : constant Float := Cos (C.Goal_Turn);
      Dy : constant Float := Sin (C.Goal_Turn);
      S  : constant Float := (if T.Side < 0 then -1.0 else 1.0);
   begin
      return Hand_Ground (T.Ahead.X + Dx * A - Dy * L * S, T.Ahead.Y + Dy * A + Dx * L * S, T.Ahead.Z);
   end Hand_P;
   function Hand_Near return Integer is (B (T.Ahead.Z) - 1);    --  (the row of the ground the cart stood on)
   type Hand_Point is record
      A, L : Float;
   end record;
   type Hand_Points is array (Positive range <>) of Hand_Point;
   --  The cart is swung round about the point so far to the turn's side of its middle (Pivot_L, of Hand_Offs as
   --  T.Side has it), and comes to stand twice that over (Over_L): there the horse is to stand behind it, its
   --  leader before it, the way its shafts are to point (the horse's middle 1.7 m out from where it is to stand in
   --  them, as before a cart's shafts at the stable), and the bend its way comes back on to that line at (straight
   --  on from there)
   function Pivot_L return Float is (Hand_Offs (Integer'Max (1, abs T.Side)));
   function Over_L return Float is (2.0 * Pivot_L);
   Horse_Wait_A : constant Float := -(Cart_Back_M - Horse_Back_M) - 1.7;
   Lead_Wait_A  : constant Float := Horse_Wait_A - Horse_Back_M;
   Bend_A       : constant Float := Lead_Wait_A + Horse_Back_M + 0.6;
   Out_A        : constant Float := Cart_Back_M + Lead_Out_M;
   Round_R      : constant Float := Hand_Pass_M / 2.0;
   --  (its leader at the end of the shafts walks round the pivot, Swing_R from it, from Swing_B0)
   function Swing_R return Float is (Sqrt (Hand_Swing_M ** 2 + Pivot_L ** 2));
   function Swing_B0 return Float is (Arctan (-Pivot_L, Hand_Swing_M));
   --  The ways of its leader: 46 leading the horse on out of the shafts, round on the turn's side and back past
   --  the cart to stand behind where it is to come to; 47 back past horse and cart to the end of the shafts; 48
   --  round the pivot with them; 49 round the horse to its head
   function Way_46 return Hand_Points is
     ([(Out_A, 0.0),
       (Out_A + Round_R * 0.71, Round_R * 0.29), (Out_A + Round_R, Round_R), (Out_A + Round_R * 0.71, Round_R * 1.71),
       (Out_A, Hand_Pass_M), (-1.6, Hand_Pass_M), (Bend_A, Over_L), (Lead_Wait_A, Over_L)]);
   function Way_47 return Hand_Points is
     ([(Lead_Wait_A + 0.85, Over_L + 0.8), (Horse_Wait_A + 1.8, Over_L + 0.8), (-1.3, 1.05), (1.6, 1.05),
       (Hand_Swing_M, 0.7), (Hand_Swing_M, 0.0)]);
   function Way_48 return Hand_Points is
     ([for J in 1 .. 12 => (Swing_R * Cos (Swing_B0 + Ada.Numerics.Pi * Float (J) / 12.0),
                            Pivot_L + Swing_R * Sin (Swing_B0 + Ada.Numerics.Pi * Float (J) / 12.0))]);
   function Way_49 return Hand_Points is
     ([(Horse_Wait_A + 0.6, Over_L + 0.8), (Lead_Wait_A + 0.65, Over_L + 0.8), (Lead_Wait_A, Over_L)]);
   --  The cart swung round by Psi (0 to pi) about the pivot: its middle, and a point A on along its shafts and L
   --  to their side (either), as Hand_P has them
   function Swung (Psi, A, L : Float) return Vec3 is
     (Hand_P (Pivot_L * Sin (Psi) + A * Cos (Psi) - L * Sin (Psi),
              Pivot_L * (1.0 - Cos (Psi)) + A * Sin (Psi) + L * Cos (Psi)));
   --  (a cart's bed's corners and the middles of its sides and its ends; its shafts' middles and their ends)
   Bed_Points : constant Hand_Points :=
     [(Bed_Half_L_M, Bed_Half_W_M), (Bed_Half_L_M, -Bed_Half_W_M), (-Bed_Half_L_M, Bed_Half_W_M),
      (-Bed_Half_L_M, -Bed_Half_W_M), (0.0, Bed_Half_W_M), (0.0, -Bed_Half_W_M), (Bed_Half_L_M, 0.0),
      (-Bed_Half_L_M, 0.0)];
   Shaft_Points : constant Hand_Points := [(1.6, 0.31), (1.6, -0.31), (2.2, 0.35), (2.2, -0.35)];
   --  On by leg Leg from where its leader stands through the points Pts (Hand_P), a route point every half
   --  metre at most, walked as it is (as Straight_On's)
   procedure Walk_Hand (Leg : Natural; Pts : Hand_Points) is
      R  : Castle.Nav.Route renames M.Route;
      N  : Natural := 1;
      Dd : Float := 0.0;
      At_P : Vec3 := M.Pos;
   begin
      R.Pts (1).P := M.Pos;
      R.Pts (1).D := 0.0;
      R.Pts (1).T := 0.0;
      for Q of Pts loop
         declare
            To : constant Vec3 := Hand_P (Q.A, Q.L);
            L  : constant Float := Flat_Dist (At_P, To);
            K  : constant Positive := Positive'Max (1, Natural (Float'Ceiling (L / 0.5)));
         begin
            for J in 1 .. K loop
               exit when N >= Castle.Nav.Max_Points;
               declare
                  P : constant Vec3 := At_P + (To - At_P) * (Float (J) / Float (K));
               begin
                  N := N + 1;
                  Dd := Dd + L / Float (K);
                  R.Pts (N).P := Hand_Ground (P.X, P.Y, R.Pts (N - 1).P.Z);
                  R.Pts (N).D := Dd;
                  R.Pts (N).T := Dd / Castle.Nav.Walk_Speed;
               end;
            end loop;
            At_P := To;
         end;
      end loop;
      R.N := N;
      R.Result := Castle.Nav.Found;
      R.N_Stamps := 0;
      R.Overflow := False;
      M.Leg := 1;
      M.Along := 0.0;
      M.Check_Tick := Tick_N + Tick_Hz / 2;
      M.Goal := R.Pts (N).P;
      T.Leg := Leg;
   end Walk_Hand;

   --  Room to turn horse and cart about by hand on side S of the cart (T.Side, for Hand_P): along each way of its
   --  leader's, every half metre, ground a horse and its leader walk on (no more than two blocks up or down from
   --  the last, nothing over it but what is brushed past, up to a horse's head); and at every fifteen degrees of
   --  the cart's swing round, nothing its bed would go into (ground no more than two blocks over the cart's own,
   --  half a metre, as on the steps of a path; nothing over that up to the top of its sides but what is brushed
   --  past: as Cart_Clear_Over; a fall of any depth no matter), nor its shafts, resting on the ground or held over
   --  it (nothing standing on it up to a metre).
   function Brushed (Bx, By, From, To : Integer) return Boolean is
     (for all Z in From .. To =>
        Mat (Bx, By, Z) in Air | Crown | Tall_Grass | Wild_Grain | Wild_Vegetables | Berry_Bush | Bare_Bush);
   function Swept_Clear (P : Vec3) return Boolean is
      Bx : constant Integer := B (P.X);
      By : constant Integer := B (P.Y);
      Zg : constant Integer := Top_By (Bx, By, Hand_Near);
   begin
      return Zg <= Hand_Near + 2 and then Brushed (Bx, By, Integer'Max (Zg, Hand_Near) + 1, Hand_Near + 5);
   end Swept_Clear;
   function Shaft_Clear (P : Vec3) return Boolean is
      Bx : constant Integer := B (P.X);
      By : constant Integer := B (P.Y);
      Zg : constant Integer := Top_By (Bx, By, Hand_Near);
   begin
      return Zg >= 0 and then Brushed (Bx, By, Zg + 1, Zg + 4);
   end Shaft_Clear;
   --  (the cart swung round by Psi, nothing its bed or its shafts go into)
   Hand_Looks : constant := 36;
   function Pose_Clear (Psi : Float) return Boolean is
     ((for all Q of Bed_Points => Swept_Clear (Swung (Psi, Q.A, Q.L)))
      and then (for all Q of Shaft_Points => Shaft_Clear (Swung (Psi, Q.A, Q.L))));
   --  The ground sweep cannot see objects drawn separately from the
   --  land. Look at the loaded places and the stone rings once per
   --  otherwise possible turn. Empty ground remains usable.
   function Stores_Clear return Boolean is
      Dx : constant Float := Cos (Carts (T.Cart).Goal_Turn);
      Dy : constant Float := Sin (Carts (T.Cart).Goal_Turn);
      Side : constant Float := (if T.Side < 0 then -1.0 else 1.0);
      Pivot : constant Float := Pivot_L;
      function Blocks_Turn (Spot : Vec3; Radius : Float) return Boolean is
         D : constant Vec3 := Spot - T.Ahead;
         A : constant Float := D.X * Dx + D.Y * Dy;
         L : constant Float := (D.Y * Dx - D.X * Dy) * Side;

         --  Distance to each segment of the way the horse and the
         --  stockhand will actually walk, in the cart's initial frame.
         function Crosses (From : Hand_Point; Way : Hand_Points; Width : Float) return Boolean is
            P : Hand_Point := From;
         begin
            for Q of Way loop
               declare
                  X : constant Float := Q.A - P.A;
                  Y : constant Float := Q.L - P.L;
                  Len2 : constant Float := X * X + Y * Y;
                  U : constant Float := (if Len2 < 1.0E-6 then 0.0 else
                    Float'Max (0.0, Float'Min (1.0, ((A - P.A) * X + (L - P.L) * Y) / Len2)));
               begin
                  if (A - P.A - U * X) ** 2 + (L - P.L - U * Y) ** 2 < (Width + Radius) ** 2 then
                     return True;
                  end if;
               end;
               P := Q;
            end loop;
            return False;
         end Crosses;
      begin
         --  Include the long outward walk while unhitching, and the
         --  horse waiting on the opposite end of the cart.
         if abs A > Out_A + Round_R + Radius + 0.5 or else abs L > 4.5 + Radius then
            return False;
         end if;
         if Crosses ((Cart_Back_M, 0.0), Way_46, 0.38)
           or else Crosses ((Lead_Wait_A, Over_L), Way_47, 0.23)
           or else Crosses ((-Hand_Swing_M, Over_L), Way_49, 0.23)
           or else Crosses ((Horse_Wait_A, Over_L), [(-(Cart_Back_M - Horse_Back_M), Over_L)], 0.38)
         then
            return True;
         end if;

         --  Rotate the obstruction about the chosen wheel. Test the
         --  whole bed including the wheels, then the shafts up to the
         --  handler's boots. The allowance covers half a five-degree
         --  step at the outermost point.
         for J in 0 .. Hand_Looks loop
            declare
               Angle : constant Float := Ada.Numerics.Pi * Float (J) / Float (Hand_Looks);
               C : constant Float := Cos (Angle);
               S : constant Float := Sin (Angle);
               X : constant Float := A * C + (L - Pivot) * S;
               Y : constant Float := abs (Pivot + (L - Pivot) * C - A * S);
               function Hits (Mid, Half, Width, Allowance : Float) return Boolean is
                 (Float'Max (0.0, abs (X - Mid) - Half) ** 2 + Float'Max (0.0, Y - Width) ** 2
                    < (Radius + Allowance) ** 2);
            begin
               if Hits (0.0, 1.06, 0.69, 0.09) or else Hits (1.93, 0.93, 0.40, 0.14) then
                  return True;
               end if;
            end;
         end loop;
         return False;
      end Blocks_Turn;
   begin
      if Camp_Built and then Blocks_Turn (Camp_At, 0.65) then
         Hand_Fire_N := Hand_Fire_N + 1;
         return False;
      end if;
      for Z in 1 .. N_Zones loop
         if Zones (Z).Fire.Built and then Blocks_Turn (Zones (Z).Fire.Spot, 0.53) then
            Hand_Fire_N := Hand_Fire_N + 1;
            return False;
         end if;
      end loop;
      for Slot in 1 .. N_Cells loop
         declare
            C : Cell renames Cells (Slot);
         begin
            --  Circumscribe the metre square even on a turned lot.
            if (C.Count > 0 or else C.Incoming > 0
                or else (C.Made and then C.Fit in Shelf | Meat_Barrel | Water_Barrel))
              and then Blocks_Turn (C.Centre, 0.71)
            then
               Hand_Stock_N := Hand_Stock_N + 1;
               return False;
            end if;
         end;
      end loop;
      return True;
   end Stores_Clear;

   function Room_For_Hand (S : Integer) return Boolean is
      Was  : constant Integer := T.Side;
      Ok   : Boolean := True;
      Row  : Integer;
      procedure Walked (Pts : Hand_Points; From : Hand_Point) is
         At_P : Vec3 := Hand_P (From.A, From.L);
      begin
         Row := Top_By (B (At_P.X), B (At_P.Y), Hand_Near);
         if Row < 0 then
            Ok := False;
            return;
         end if;
         for Q of Pts loop
            declare
               To : constant Vec3 := Hand_P (Q.A, Q.L);
               K  : constant Positive := Positive'Max (1, Natural (Float'Ceiling (Flat_Dist (At_P, To) / 0.5)));
            begin
               for J in 1 .. K loop
                  declare
                     P  : constant Vec3 := At_P + (To - At_P) * (Float (J) / Float (K));
                     Bx : constant Integer := B (P.X);
                     By : constant Integer := B (P.Y);
                     Zg : constant Integer := Top_By (Bx, By, Row);
                  begin
                     if Zg < 0 or else abs (Zg - Row) > 2 or else not Brushed (Bx, By, Zg + 1, Zg + 8) then
                        Ok := False;
                        return;
                     end if;
                     Row := Zg;
                  end;
               end loop;
               At_P := To;
            end;
         end loop;
      end Walked;
   begin
      T.Side := S;
      Walked (Way_46, (Cart_Back_M, 0.0));
      if Ok then
         Walked (Way_47, (Lead_Wait_A, Over_L));
      end if;
      if Ok then
         Walked (Way_48, (Hand_Swing_M, 0.0));
      end if;
      if Ok then
         Walked (Way_49, (-Hand_Swing_M, Over_L));
      end if;
      if Ok then
         Walked ([(-(Cart_Back_M - Horse_Back_M), Over_L)], (Horse_Wait_A, Over_L));   --  (backed in)
      end if;
      --  (every five degrees of the swing: at every fifteen, as it was until 2026-12-05, a corner of the bed
      --  went half a metre between two looks, and one cart was swung for a second over a block no look had
      --  met: tools/deliveries.sh, once the band's ways had moved its deliveries by a few minutes)
      for J in 1 .. Hand_Looks loop
         exit when not Ok;
         Ok := Pose_Clear (Ada.Numerics.Pi * Float (J) / Float (Hand_Looks));
      end loop;
      if Ok and then Clear_Turns then
         Ok := Stores_Clear;
      end if;
      T.Side := Was;
      return Ok;
   end Room_For_Hand;

   --  The side a cart standing at T.Ahead, its shafts along Goal_Turn, is to be turned about by hand on, and the
   --  point it is swung round about (T.Side's way): the side with the more ground to walk on out to two metres
   --  from its middle line, else the other, the nearest point of Hand_Offs that has room; 0: room for none
   function Hand_Side return Integer is
      function Out_To (S : Integer) return Natural is
         N : Natural := 0;
      begin
         T.Side := S;
         for A in -2 .. 2 loop
            for L in 1 .. 4 loop
               declare
                  P  : constant Vec3 := Hand_P (Float (A), Float (L) * 0.5);
                  Zg : constant Integer := Top_By (B (P.X), B (P.Y), Hand_Near);
               begin
                  exit when Zg < 0 or else abs (Zg - Hand_Near) > 2
                    or else not Brushed (B (P.X), B (P.Y), Zg + 1, Zg + 8);
                  N := N + 1;
               end;
            end loop;
         end loop;
         T.Side := 0;
         return N;
      end Out_To;
      type Two is array (1 .. 2) of Integer;
   begin
      for S of Two'(if Out_To (-1) > Out_To (1) then [-1, 1] else [1, -1]) loop
         for Off in Hand_Offs'Range loop
            if Room_For_Hand (S * Off) then
               return S * Off;
            end if;
         end loop;
      end loop;
      return 0;
   end Hand_Side;
   --  Horse and cart turned about by hand where they stand, then on to Goal by leg Leg: begun (True); False, room
   --  for none (Hand_Side): nothing done (Hand_No_Room).
   function Begin_Hand_Turn (Leg : Natural; Goal : Vec3) return Boolean is
      C    : Cart_Rec renames Carts (T.Cart);
      Was  : constant Vec3 := T.Ahead;
      Side : Integer;
   begin
      C.Goal_Turn := C.Turn;
      T.Ahead := C.P;
      Side := Hand_Side;
      if Side /= 0 then
         T.Side := Side;
         T.Phase := Leg;
         T.Behind := Goal;
         T.Leg := 45;
         T.Hold := 0.0;
         M.Route.N := 0;
         Hand_Turn_N := Hand_Turn_N + 1;
         return True;
      end if;
      T.Side := 0;
      T.Ahead := Was;
      Hand_No_Room_N := Hand_No_Room_N + 1;
      return False;
   end Begin_Hand_Turn;
   --  No room where they stand: on along the path they stand on, the way they face, to the first place, every
   --  metre, where a cart standing along the path has room (Hand_Side), by a way of a cart's own (leg 39), to be
   --  turned about by hand there and then on to Goal by leg Leg (True); none within Room_Ahead_M, or on past the
   --  path's end more than two metres, or no way there: nothing done (False).
   function Hand_Room_Ahead (Leg : Natural; Goal : Vec3) return Boolean is
      C     : Cart_Rec renames Carts (T.Cart);
      F     : constant Vec3 := Train_Front;
      Was_A : constant Vec3 := T.Ahead;
      Was_T : constant Float := C.Goal_Turn;
      E, Dir : Vec3;
      Ok    : Boolean;
   begin
      if not Path_End_Ahead (M.Pos, F, E, Dir) then
         return False;
      end if;
      for K in 1 .. Room_Ahead_M loop
         exit when Float (K) > (E.X - C.P.X) * Dir.X + (E.Y - C.P.Y) * Dir.Y + 2.0;
         T.Ahead := On_Ground (C.P.X + Dir.X * Float (K), C.P.Y + Dir.Y * Float (K));
         C.Goal_Turn := Arctan (Dir.Y, Dir.X);
         if Hand_Side /= 0 then
            declare
               Lg : constant Vec3 := On_Ground (T.Ahead.X + Dir.X * Cart_Back_M, T.Ahead.Y + Dir.Y * Cart_Back_M);
            begin
               T.Ahead := Was_A;
               C.Goal_Turn := Was_T;
               Cart_Way (M.Pos, F, Lg, Dir, M.Route, Ok);
               if Ok then
                  T.Phase := Leg;
                  T.Behind := Goal;
                  T.Leg := 39;
                  T.Hold := 0.0;
                  M.Goal := Lg;
                  M.Leg := 1;
                  M.Along := 0.0;
                  M.Check_Tick := Tick_N + Tick_Hz / 2;
                  Ways_Found_N := Ways_Found_N + 1;
                  Room_Ahead_N := Room_Ahead_N + 1;
                  return True;
               end if;
            end;
         end if;
      end loop;
      T.Ahead := Was_A;
      C.Goal_Turn := Was_T;
      return False;
   end Hand_Room_Ahead;
   --  45: the horse taken out of the shafts, its leader at its head; then led on out of them and round (46)
   procedure Hand_Unhitch is
   begin
      T.Hold := T.Hold + Tick_S;
      M.Spot := Horses (T.Horse).P + (0.0, 0.0, 0.8);
      if T.Hold >= Unhitch_S then
         Horses (T.Horse).Cart := 0;
         T.Hold := 0.0;
         Walk_Hand (46, Way_46);
      end if;
   end Hand_Unhitch;
   --  48: its leader walks round the pivot with the end of the shafts, the cart swung round so far about it; at
   --  the end of its way, the other way from the way they pointed, twice Hand_Off_M over: then round the horse (49)
   procedure Hand_Swing is
      C   : Cart_Rec renames Carts (T.Cart);
      Psi : Float := Ada.Numerics.Pi;
   begin
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      if not Walk_On (M, 0.0, Scale) then
         declare
            Dx  : constant Float := Cos (C.Goal_Turn);
            Dy  : constant Float := Sin (C.Goal_Turn);
            Rx  : constant Float := M.Pos.X - T.Ahead.X;
            Ry  : constant Float := M.Pos.Y - T.Ahead.Y;
            Ra  : constant Float := Rx * Dx + Ry * Dy;
            Rl  : constant Float := (Ry * Dx - Rx * Dy) * (if T.Side < 0 then -1.0 else 1.0) - Pivot_L;
         begin
            Psi := Arctan (Rl, Ra) - Swing_B0;
            while Psi < -0.5 * Ada.Numerics.Pi loop
               Psi := Psi + 2.0 * Ada.Numerics.Pi;
            end loop;
            Psi := Float'Max (0.0, Float'Min (Ada.Numerics.Pi, Psi));
         end;
      end if;
      C.P := Swung (Psi, 0.0, 0.0);
      C.Turn := C.Goal_Turn + Psi * (if T.Side < 0 then -1.0 else 1.0);
      while C.Turn > Ada.Numerics.Pi loop
         C.Turn := C.Turn - 2.0 * Ada.Numerics.Pi;
      end loop;
      while C.Turn < -Ada.Numerics.Pi loop
         C.Turn := C.Turn + 2.0 * Ada.Numerics.Pi;
      end loop;
      --  (measures: its bed or its shafts over ground a cart does not go over, or over the stable's pen or building)
      if not Pose_Clear (Psi) then
         Hand_Over_N := Hand_Over_N + 1;
      end if;
      if Over_Stable (C.P.X, C.P.Y, C.Turn, Bed_Half_L_M, Bed_Half_W_M, 5) then
         Bed_In_Pen_N := Bed_In_Pen_N + 1;
      end if;
      if Psi >= Ada.Numerics.Pi then
         C.X := Turn_Along_X (C.Turn);
         Walk_Hand (49, Way_49);
      end if;
   end Hand_Swing;
   --  50: the horse backed into the shafts from where it stands, its leader at its head (Back_In_S), and put to
   --  (Unhitch_S); then in tow, on to the goal the turn was begun for: by a way of a cart's own where one is
   --  found, else its leader's own
   procedure Hand_Back_In is
      C  : Cart_Rec renames Carts (T.Cart);
      H  : Horse_Rec renames Horses (T.Horse);
      Tc : constant Vec3 := (-Cos (C.Goal_Turn), -Sin (C.Goal_Turn), 0.0);
      Hp : constant Vec3 := Hand_P (-(Cart_Back_M - Horse_Back_M), Over_L);
      Lp : constant Vec3 := Hand_P (-Cart_Back_M, Over_L);
   begin
      if T.Hold < Back_In_S then
         declare
            F   : constant Float := Float'Min (1.0, Tick_S / Float'Max (Tick_S, Back_In_S - T.Hold));
            Was : constant Vec3 := H.P;
         begin
            H.P := H.P + (Hp - H.P) * F;
            M.Pos := M.Pos + (Lp - M.Pos) * F;
            Led_Step_N := Float'Max (Led_Step_N, Flat_Dist (Was, H.P));     --  (the measure)
         end;
         H.Turn := Arctan (Tc.Y, Tc.X);
      end if;
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      T.Hold := T.Hold + Tick_S;
      if T.Hold >= Back_In_S + Unhitch_S then
         declare
            Leg  : constant Natural := T.Phase;
            Goal : constant Vec3 := T.Behind;
            Ok   : Boolean;
         begin
            H.P := Hp;
            M.Pos := Lp;
            H.Cart := T.Cart;
            C.Turn := Arctan (Tc.Y, Tc.X);
            C.X := Turn_Along_X (C.Turn);
            C.By := I;
            Seed (C.P - Tc, Lp);
            T.Hold := 0.0;
            T.Phase := 0;
            T.Side := 0;
            Way_On (Leg, Goal, Facing_For (Leg), Ok);
            if not Ok then
               No_Way_N := No_Way_N + 1;
               Next (Leg, Goal);
            end if;
         end;
      end if;
   end Hand_Back_In;

   --  Check the drawn walls before choosing a half circle. The
   --  saved side survives a restart during the six-second turn.
   procedure Begin_Spot_Turn (Leg : Natural; Goal : Vec3) is
      C : Cart_Rec renames Carts (T.Cart);
      function Inside (H : Positive; X, Y, Margin : Float) return Boolean is
        ((Houses (H).Built or else
            (Houses (H).Pad_Done and then Houses (H).Placed > Houses (H).Floor_N))
         and then House_Drawn_On (H, X, Y, Margin));
   begin
      case Castle.Cart_Turns.Choose (C.P, C.Turn, N_Houses, Inside'Access) is
         when Castle.Cart_Turns.Left => T.Side := 0;  --  also the direction in older saves
         when Castle.Cart_Turns.Right => T.Side := -1;
         when Castle.Cart_Turns.Blocked =>
            Done (Fail => True);
            return;
      end case;
      T.Phase := Leg;
      T.Behind := Goal;
      T.Leg := 37;
      T.Hold := 0.0;
      C.Goal_Turn := C.Turn;
      M.Route.N := 0;
      Spot_Turn_N := Spot_Turn_N + 1;
   end Begin_Spot_Turn;

   --  From where the cart stands in its horse's shafts, on to Goal by leg Leg: turned about first where
   --  its leader's way to Goal is the shorter from before the cart turned about (leg 37: over
   --  Turn_About_S, the cart swung round about its middle, its horse and its leader with it), a way that
   --  sets out back past the cart counted ten metres longer (as Go_Stable_Cart chooses the way a cart's
   --  shafts point when the horse is backed in), so that horse and cart never turn back on themselves
   --  along their way.  A cart in tow follows its leader's way: where that doubled back it swung 143
   --  degrees in a step (in the game as it is played, before any turn); and turned about only where Goal
   --  lay behind it, beside a square at 45 degrees with a place a quarter turn off, 180 degrees.
   procedure Leave_For (Leg : Natural; Goal : Vec3) is
      C : Cart_Rec renames Carts (T.Cart);
      --  its leader's way to Goal from before the cart, its shafts along H
      function Way_Long (H : Float) return Float is
         Ah : constant Vec3 := (Cos (H), Sin (H), 0.0);
         Lp : constant Vec3 := On_Ground (C.P.X + Ah.X * Cart_Back_M, C.P.Y + Ah.Y * Cart_Back_M);
         R  : constant Castle.Nav.Route := Castle.Nav.Plan (Lp, Goal, Within => Own_Region);
         L  : Float;
      begin
         if not Castle.Nav."=" (R.Result, Castle.Nav.Found) or else R.N < 2 then
            return Float'Last;
         end if;
         L := R.Pts (R.N).D;
         --  (the point of it two metres on behind its leader's back; or, within its first Turn_Back_M, it comes
         --  back more than a metre behind where its leader set out: Sets_Out_Back)
         if Sets_Out_Back (R, Lp, Ah) then
            L := L + 10.0;
         end if;
         return L;
      end Way_Long;
      Ok : Boolean;
   begin
      --  (Cart_Ways: by a way of a cart's own, coming to a place facing along it; to the stable's path, any way;
      --  to a hovel's door, any way)
      Way_On (Leg, Goal, Facing_For (Leg), Ok);
      if Ok then
         return;
      elsif Early then
         Done (Fail => True);
         return;
      end if;
      --  (Hand_Turns: none found: where the way to Goal is the shorter from before the cart turned about, horse and
      --  cart turned about by hand where they stand, leg 45, and on from there; else on by its leader's own way,
      --  as they face; no room for it on either side of the cart: as before)
      if Hand_Turns_On and then Cart_Ways_On and then T.Leg not in 45 .. 50 then
         if Way_Long (C.Turn + Ada.Numerics.Pi) < Way_Long (C.Turn) then
            if Begin_Hand_Turn (Leg, Goal) then
               return;
            end if;
            --  (no room where they stand: on along the path to the first place that has it, and by hand there;
            --  not from there again, unless Room_Again: come to stand short of it or past it, on again from there)
            if (T.Leg /= 39 or else Room_Again_On) and then Hand_Room_Ahead (Leg, Goal) then
               return;
            end if;
         else
            No_Way_N := No_Way_N + 1;
            Next (Leg, Goal);
            return;
         end if;
      end if;
      --  (End_Turns: none: on, the way horse and cart face, to the end of the path they stand on, to turn about
      --  there and come back two metres short of it, facing back; on no path's line, round to where they stand,
      --  facing back; by a way of a cart's own, leg 38, then on to Goal from there; not twice running)
      if End_Turns_On and then Cart_Ways_On and then T.Leg /= 38 then
         declare
            F      : constant Vec3 := Train_Front;
            E, D   : Vec3;
            Tp, Tf : Vec3;
         begin
            if Path_End_Ahead (M.Pos, F, E, D) then
               Tp := On_Ground (E.X - D.X * 2.0, E.Y - D.Y * 2.0);
               Tf := (-D.X, -D.Y, 0.0);
            else
               Tp := M.Pos;
               Tf := (-F.X, -F.Y, 0.0);
            end if;
            Cart_Way (M.Pos, F, Tp, Tf, M.Route, Ok);
            if Ok then
               T.Phase := Leg;
               T.Behind := Goal;
               T.Leg := 38;
               T.Hold := 0.0;
               M.Goal := Tp;
               M.Leg := 1;
               M.Along := 0.0;
               M.Check_Tick := Tick_N + Tick_Hz / 2;
               Ways_Found_N := Ways_Found_N + 1;
               End_Turn_N := End_Turn_N + 1;
               return;
            end if;
         end;
      end if;
      if Cart_Ways_On then
         No_Way_N := No_Way_N + 1;
      end if;
      if Way_Long (C.Turn + Ada.Numerics.Pi) < Way_Long (C.Turn) then
         Begin_Spot_Turn (Leg, Goal);
      else
         Next (Leg, Goal);
      end if;
   end Leave_For;
   procedure Turn_About is
      C  : Cart_Rec renames Carts (T.Cart);
      H  : Horse_Rec renames Horses (T.Horse);
      F  : Float;
      Dir : Vec3;
   begin
      T.Hold := T.Hold + Tick_S;
      F := Float'Min (1.0, T.Hold / Turn_About_S);
      C.Turn := Castle.Cart_Turns.Bearing (C.Goal_Turn, F, Clockwise => T.Side < 0);
      Dir := (Cos (C.Turn), Sin (C.Turn), 0.0);
      H.P := (C.P.X + Dir.X * (Cart_Back_M - Horse_Back_M), C.P.Y + Dir.Y * (Cart_Back_M - Horse_Back_M), H.P.Z);
      H.Turn := C.Turn;
      M.Pos := (C.P.X + Dir.X * Cart_Back_M, C.P.Y + Dir.Y * Cart_Back_M, M.Pos.Z);
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      if F >= 1.0 then
         declare
            Leg  : constant Natural := T.Phase;
            Goal : constant Vec3 := T.Behind;
         begin
            while C.Turn > Ada.Numerics.Pi loop
               C.Turn := C.Turn - 2.0 * Ada.Numerics.Pi;
            end loop;
            C.X := Turn_Along_X (C.Turn);
            M.Pos := On_Ground (M.Pos.X, M.Pos.Y);
            Seed (C.P - Dir, M.Pos);
            T.Side := 0;
            T.Phase := 0;
            T.Hold := 0.0;
            --  (End_Turns: turned about where no way of a cart's own was found, one is looked for again from here,
            --  before its leader's own: whose corners swung a cart in tow 59 degrees in a step after such a turn)
            if End_Turns_On and then Cart_Ways_On then
               declare
                  Ok : Boolean;
               begin
                  Way_On (Leg, Goal, Facing_For (Leg), Ok);
                  if Ok then
                     return;
                  end if;
               end;
            end if;
            Next (Leg, Goal);
         end;
      end if;
   end Turn_About;

   --  Keep the carrier clear of the bed, shafts and horse. Only the
   --  current handler's plans use this temporary footprint.
   function Parked_Team return Castle.Nav.Footprint is
      C : Cart_Rec renames Carts (T.Cart);
      D : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
   begin
      return (if Crock_Steps then (C.P + D * 1.05, D, 2.40, 0.90) else Castle.Nav.No_Footprint);
   end Parked_Team;

   --  Reach the bed from either side. A nearer cell behind
   --  the team does not count as standing beside the cargo.
   function Reach_Bed (Back : Float; Side_Of : Vec3 := M.Pos;
                       Stack : Castle.Nav.Footprint := Castle.Nav.No_Footprint) return Boolean is
      C : Cart_Rec renames Carts (T.Cart);
      D : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
      N : constant Vec3 := (-D.Y, D.X, 0.0);
      Offsets : constant array (1 .. 2) of Float := [1.0, -1.0];
      First : constant Float := (if Dot (Side_Of - C.P, N) >= 0.0 then 1.0 else -1.0);
   begin
      for S of Offsets loop
         declare
            P : constant Vec3 := C.P - D * Back + N * (1.02 * First * S);
         begin
            if Route_To (M, On_Ground (P.X, P.Y), Avoid => Parked_Team, Also_Avoid => Stack)
              and then Flat_Dist ((if M.Route.N < 2 then M.Pos else M.Route.Pts (M.Route.N).P), P) <= 0.15
            then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Reach_Bed;

   --  A cart standing between a fence and the other cart can have
   --  both side boards blocked. The crock pad is 48 cm behind the
   --  middle, within the same 1.02 m reach from the open tail.
   function Reach_Crock return Boolean is
      Team : constant Castle.Nav.Footprint := Parked_Team;
      Tail : constant Vec3 := Team.Middle - Team.Along * (Team.Half_Length + 0.15);
      Pad  : constant Vec3 := EQ.Crock_On_Bed (Carts (T.Cart).P, Team.Along);
      Feet : Vec3;
   begin
      if Reach_Bed (0.48) then
         return True;
      end if;
      --  As on a hand turn, use the floor by the cart even when
      --  the walking map has a second floor above the open tail.
      if not Route_To (M, Hand_Ground (Tail.X, Tail.Y, Tail.Z), Avoid => Team) then
         return False;
      end if;
      Feet := (if M.Route.N < 2 then M.Pos else M.Route.Pts (M.Route.N).P);
      --  A route ending beside another cart is no use. Before taking
      --  stew at the square check the empty walk back to the horse too.
      return Flat_Dist (Feet, Tail) <= 0.15 and then abs (Feet.Z - Tail.Z) <= 0.25
        and then Flat_Dist (Feet, Pad) <= 1.021  --  1 mm for rounding
        and then Castle.Nav.Clear_Of (Feet, Feet, Team)
        and then (T.Leg /= 51 or else Castle.Nav."="
          (Castle.Nav.Plan (Feet, T.Ahead, Within => Own_Region, Avoid => Team).Result, Castle.Nav.Found));
   end Reach_Crock;

   function Cargo_Area return Castle.Nav.Footprint is
     (if Cargo_Steps then Parked_Team else Castle.Nav.No_Footprint);

   --  The pile and cart both matter on the walk out and back. A small
   --  yard may leave neither end open. Never withhold the old approach
   --  in such a yard, or force a longer walk for an unrelated load.
   function Reach_Pile (Pl : Positive; Kind : Item_Kind) return Boolean is
      Cl : Cell renames Cells (Pl);
      N : constant Natural := Cl.Count +
        (if T.Leg /= 36 then 0 elsif M.Carried > 0 then M.Carried else Amount_Off (T, Kind));
   begin
      return (Stack_Steps and then Kind in Wood | Straw and then N > 0
              and then Reach_End (M, Stack_At (Pl), Kind, N, Pl, Cargo_Area))
        or else Route_To (M, Cl.Centre, 0.6, Avoid => Cargo_Area);
   end Reach_Pile;

   function End_Approach return Boolean is
     (Stack_Steps and then M.Cell in 1 .. N_Cells
      and then (if T.Leg = 33 then Cells (M.Cell).Kind else M.Carry) in Wood | Straw
      and then Flat_Dist (M.Goal, Cells (M.Cell).Centre) > 0.60);

   function At_Place return Boolean is
     (if End_Approach then Walk_On (M, 0.0)
      else Walk (M, Cells (M.Cell).Centre, Reach_M));

   function Leaving_Stack return Castle.Nav.Footprint is
   begin
      if Site_Drops and then T.Leg = 36 and then T.Haul = 4 and then T.Site in 1 .. N_Houses then
         return Row_At (M.Spot, Stacks_Of (T.Site, For_Cart => True));
      elsif Stack_Steps and then T.Leg in 33 | 53 and then M.Carry in Wood | Straw then
         for J in 1 .. N_Cells loop
            if Cells (J).Centre = M.Spot and then Cells (J).Count > 0 then
               return Timber_Area (J);
            end if;
         end loop;
      end if;
      return Castle.Nav.No_Footprint;
   end Leaving_Stack;

   function Reach_Cargo return Boolean is
      C : Cart_Rec renames Carts (T.Cart);
   begin
      if Cargo_Steps then
         --  From the horse's head either side is close. Start on
         --  the landing side to avoid a second walk round the tail.
         declare
            Back : constant Float := (if T.Cart = 2 or else C.Salt > 0 then 0.34 else 0.0);
            Side : constant Vec3 := (if T.Haul = 4 and then T.Site in 1 .. N_Houses then House_Drop (T.Site) else M.Pos);
            Stack : constant Castle.Nav.Footprint := Leaving_Stack;
         begin
            --  A log has room for a second grip point along its length.
            --  Coming from the shafts, stop nearer that end of the rail.
            if Stack_Steps and then T.Leg = 33 and then M.Carry = Wood and then Back > 0.0
              and then Dot (M.Pos - C.P, (Cos (C.Turn), Sin (C.Turn), 0.0)) > 0.0
              and then Reach_Bed (Back * 0.5, Side, Stack)
            then
               return True;
            end if;
            --  Keep the ordinary grip when reachable. A post or the
            --  end of a stack can mask the middle of a side board
            --  while leaving a place to set the same log on it.
            if Reach_Bed (Back, Side, Stack) then
               return True;
            elsif Early and then T.Leg in 33 | 53 and then M.Carry = Wood
              and then (Reach_Bed (-0.34, Side, Stack)
                        or else (Back = 0.0 and then Reach_Bed (0.34, Side, Stack)))
            then
               return True;
            end if;
            return Stack.Half_Width > 0.0 and then Reach_Bed (Back, Side);
         end;
      end if;
      return Route_To (M, Beside_Cart);
   end Reach_Cargo;

   --  Two partial bundles can occupy one place. Equally, handing
   --  over the last few stones a house needs can leave a part-load
   --  for the staging. Count places by what is still on the bed.
   procedure Change_Load (Kind : Item_Kind; Amount : Integer) is
      C : Cart_Rec renames Carts (T.Cart);
      Limit : constant Positive := Natural'Max (1, Carry_Limit (Kind));
      function Places return Natural is ((C.Load (Kind) + Limit - 1) / Limit);
      Before : constant Natural := Places;
   begin
      if Kind = Meat then
         if Amount > 0 then
            Cuts.Move (M.Fresh, C.Fresh, Amount);
         else
            Cuts.Move (C.Fresh, M.Fresh, -Amount);
         end if;
      end if;
      C.Load (Kind) := C.Load (Kind) + Amount;
      if Cargo_Steps then
         C.Loads := C.Loads - Before + Places;
      elsif Amount > 0 then
         C.Loads := C.Loads + 1;
      else
         C.Loads := C.Loads - Natural'Min (1, C.Loads);
      end if;
   end Change_Load;

   function Handled (Seconds : Float) return Boolean is
   begin
      T.Hold := T.Hold + Tick_S * Work_Rate (M, Handling);
      if T.Hold < Seconds then
         return False;
      end if;
      T.Hold := 0.0;
      return True;
   end Handled;

   --  The team waits while the stockhand takes a covered crock from the square.
   --  Keep enough for another crock at home, including every bowl already promised.
   function Meal_Load return Natural is
     (if not Camp_Provisions_On or else T.Haul /= 1 or else T.Pile not in 1 .. N_Zones or else not Zones (T.Pile).Fire.Built
        or else Zones (T.Pile).Purpose /= Lumber_Yard or else Zones (T.Pile).Leaving
        or else Carts (T.Cart).Stew > 0 or else Carts (T.Cart).Loads >= Cart_Loads then 0
      else Natural'Min (Camp_Crock - Zones (T.Pile).Fire.Stew, Integer'Max (0, Stew_Free - Camp_Crock)));

   function Fetch_Meals return Boolean is
   begin
      if T.Haul = 1 and then M.Carried_Stew > 0 and then Carts (T.Cart).Stew = 0
        and then Carts (T.Cart).Loads < Cart_Loads
      then
         Carts (T.Cart).Stew := M.Carried_Stew;
         M.Carried_Stew := 0;
      end if;
      if Meal_Load = 0 or else not Route_To (M, Pot_Side (M.Pos), 0.6, Avoid => Parked_Team) then
         return False;
      end if;
      T.Ahead := M.Pos;
      T.Leg := 51;
      if Crock_Steps then
         T.Phase := 0;
         T.Hold := 0.0;
      end if;
      return True;
   end Fetch_Meals;

   --  The handler leaves the lead, fills the crock, carries it to
   --  the cart and walks back empty handed to the horse.
   --  Only take stew once a route to the bed is known. If that fails
   --  the collection trip can still go ahead without camp provisions.
   procedure Bring_Meals is
      Ok : Boolean;
      C : Cart_Rec renames Carts (T.Cart);

      procedure Back_To_Head is
      begin
         T.Leg := 52;
         T.Phase := 2;
         if not Route_To (M, T.Ahead, Avoid => Parked_Team) then
            Done (Fail => True);
         end if;
      end Back_To_Head;
   begin
      if T.Phase = 1 then
         if T.Leg = 51 then
            if Handled (Take_S) then
               declare
                  N : constant Natural := Meal_Load;
               begin
                  if N > 0 and then Reach_Crock then
                     M.Carried_Stew := N;
                     Pot_Stew := Pot_Stew - N;
                     T.Leg := 52;
                     T.Phase := 0;
                  else
                     Back_To_Head;
                  end if;
               end;
            end if;
         elsif Handled (Store_S) then
            C.Stew := M.Carried_Stew;
            M.Carried_Stew := 0;
            Back_To_Head;
         end if;
         return;
      end if;

      Keep_Route_Good (M, Ok, Parked_Team);
      if not Ok then
         Done (Fail => True);
      elsif Walk_On (M, (if T.Leg = 51 then 0.30 else 0.0)) then
         if T.Phase = 2 then
            T.Phase := 0;
            Leave_For (31, Behind_P);
         else
            T.Phase := 1;
            T.Hold := 0.0;
            M.Spot := (if T.Leg = 51 then Camp_At else C.P) + (0.0, 0.0, 0.8);
         end if;
      end if;
   end Bring_Meals;

   --  on, cart in tow, to stand at zone Z (the stockyard: its staging; a stockpile); False: no such place,
   --  or none another stockhand's cart does not hold
   function On_To (Z : Natural; Leg : Natural) return Boolean is
      P, Av : Vec3;
   begin
      if Z = 0 or else not Zone_Stand (Z, Carts (T.Cart).P, P, Av, Own => K) then
         return False;
      end if;
      T.Stand := P;
      T.Stand_Turn := Arctan (Av.Y, Av.X);
      T.Stand_X := abs Av.X > 0.5;
      T.Stand_Slant := 0;
      T.Phase := 0;
      T.Hold := 0.0;
      if Early and then Leg = 34 then
         --  Keep the decision to try another store with the caller.
         --  An empty trip to the camp frontage must gain a team
         --  length on the way home.
         declare
            Ok : Boolean;
         begin
            if Carts (T.Cart).Loads = 0
              and then Flat_Dist (P, Loan.Berth) + Cart_Back_M >= Flat_Dist (Carts (T.Cart).P, Loan.Berth)
            then
               return False;
            end if;
            Way_On (Leg, P - Av, Av, Ok);
            return Ok;
         end;
      elsif Leg /= 31 or else not Fetch_Meals then
         Leave_For (Leg, P - Av * 1.0);
      end if;
      return True;
   end On_To;
   --  (Deliveries) on, cart in tow, to stand before the door of hovel H; False: no such hovel being built
   function On_To_House (H : Natural; Leg : Natural) return Boolean is
      P, Av : Vec3;
   begin
      if H not in 1 .. N_Houses or else Houses (H).Built or else Houses (H).Raze then
         return False;
      end if;
      House_Stand (H, P, Av);
      T.Stand := P;
      T.Stand_Turn := Arctan (Av.Y, Av.X);
      T.Stand_X := abs Av.X > 0.5;
      T.Stand_Slant := 0;
      T.Phase := 0;
      T.Hold := 0.0;
      --  A short stair can put the drop just 0.875 m off the
      --  centre line. Stop the leader at its foot, leaving the
      --  horse, shafts and wheels back along the approach.
      declare
         Goal : constant Vec3 := (if Cargo_Steps then P else P - Av * 1.0);
         Ok   : Boolean;
      begin
         if Cart_Ways_On and then Cart_Tracks_On then
            --  A load can take long enough for a stair to be built.
            --  Recheck the actual team and never tow up a foot route.
            Way_On (Leg, Goal, Facing_For (Leg), Ok);
            if Ok and then Cargo_Steps then
               T.Stand := M.Route.Pts (M.Route.N).P;
               M.Goal := T.Stand;
            elsif not Ok then
               Remember_Failure (M, Door_Cart_Fail + H, Seconds => Cart_Trip_Wait_S);
            end if;
            return Ok;
         end if;
         Leave_For (Leg, Goal);
         return True;
      end;
   end On_To_House;
   --  home: its place in the stable's yard, as a cart is drawn into it; none found: set down where it is
   procedure Home is
   begin
      T.Haul := 0;
      T.Pile := 0;
      T.Phase := 0;
      if Early then
         Early_Hauls.Release_Logs;
         T.Site := 0;
         T.Stand := Loan.Berth;
         T.Stand_Turn := Loan.Turn;
         T.Stand_X := Turn_Along_X (Loan.Turn);
         T.Stand_Slant := 0;
         Carts (T.Cart).Goal_P := Loan.Berth;
         declare
            Front : constant Vec3 := (Cos (Loan.Turn), Sin (Loan.Turn), 0.0);
            Ok : Boolean;
         begin
            Way_On (25, Loan.Berth - Front * 2.25, Front, Ok);
            if not Ok then
               --  A new yard may have split the long turn home.
               --  Use the camp frontage as a stop on the way, only
               --  if it brings the bed a team length closer.
               T.Haul := 2;
               T.Pile := Camp_Zone_N;
               if not On_To (T.Pile, 34) then
                  Done (Fail => True);
               end if;
            end if;
         end;
      elsif Go_Stable_Cart (I, In_Tow => K) then
         declare
            Ah : constant Vec3 := (Cos (T.Stand_Turn), Sin (T.Stand_Turn), 0.0);
            Bh : constant Vec3 := T.Stand - Ah * 1.0;
         begin
            if Stable > 0 and then Zones (Stable).Stalls then
               Leave_For (29, Yard_Gate (Bh));
            else
               Leave_For (25, Bh);
            end if;
         end;
      else
         Done (Fail => False);
      end if;
   end Home;
   --  back to its place before the horse, where it stood when the cart stopped (its crumbs lie to there)
   procedure To_Head is
      Row : constant Castle.Nav.Footprint := (if T.Haul = 4 then Leaving_Stack else Castle.Nav.No_Footprint);
   begin
      T.Phase := 5;
      M.Goal := T.Ahead;
      if not Route_To (M, T.Ahead, Avoid => Cargo_Area, Also_Avoid => Row)
        and then (Row.Half_Width = 0.0 or else not Route_To (M, T.Ahead, Avoid => Cargo_Area))
      then
         Done (Fail => True);
      end if;
   end To_Head;

   --  Leg 33: the cart stands by the stockpile.  Phase 0: the next place to take from, or done; 1 to it;
   --  2 taking; 3 to the cart; 4 putting it on; 5 back to the horse's head, then on to the staging.
   --  A refused delivery goes back with the same team. If the
   --  lumber yard has since closed, use a store still taking wood.
   procedure Return_Freight (At_Pile : Boolean := False) is
      C : Cart_Rec renames Carts (T.Cart);
      Tried : Natural := 0;
   begin
      T.Haul := 2;
      T.Site := 0;
      if C.Loads = 0 then
         Home;
         return;
      end if;
      --  Prefer the original pile. A replacement hand may no
      --  longer know its name, or the nearest store can be cut off.
      --  Try a second frontage before stopping with timber aboard.
      for Attempt in 1 .. 2 loop
         declare
            Best : Float := Float'Last;
            Z : Natural := 0;
         begin
            for Cl in 1 .. N_Cells loop
               declare
                  Cell_Z : constant Natural := Cells (Cl).Zone;
               begin
                  if Cell_Z in 1 .. N_Zones and then Cell_Z /= Tried and then not Zones (Cell_Z).Leaving
                    and then Takes (Cl, Wood, 1) and then not Failed (M, Cell_Base + Cl)
                  then
                     if Cell_Z = T.Pile then
                        Z := Cell_Z;
                        exit;
                     elsif Flat_Dist (C.P, Cells (Cl).Centre) < Best then
                        Z := Cell_Z;
                        Best := Flat_Dist (C.P, Cells (Cl).Centre);
                     end if;
                  end if;
               end;
            end loop;
            exit when Z = 0 or else not Loose_Timber.Room_For_Drop;
            if At_Pile and then Z = T.Pile then
               T.Leg := 36;
               T.Phase := 0;
               T.Hold := 0.0;
               T.Ahead := M.Pos;
               return;
            elsif On_To (Z, 34) then
               T.Pile := Z;
               return;
            end if;
            Tried := Z;
         end;
      end loop;
      Done (Fail => True);
   end Return_Freight;

   procedure Haul_Load is
      C  : Cart_Rec renames Carts (T.Cart);
      Ok : Boolean;
   begin
      --  Removing or repurposing a yard may invalidate a delivery
      --  between stops. The crock stays with the cart in that case.
      if Crock_Steps and then T.Phase in 7 .. 11
        and then (T.Pile not in 1 .. N_Zones or else Zones (T.Pile).Purpose /= Lumber_Yard
                  or else Zones (T.Pile).Leaving or else not Zones (T.Pile).Fire.Built)
      then
         T.Phase := 0;
         T.Hold := 0.0;
         return;
      end if;
      case T.Phase is
         when 7 | 10 =>
            if T.Phase = 7 and then Crock_Steps then
               T.Phase := (if Reach_Crock then 9 else 0);
               return;
            elsif T.Phase = 10 and then not Handled (Take_S) then
               return;
            end if;
            if T.Pile in 1 .. N_Zones and then Zones (T.Pile).Purpose = Lumber_Yard
              and then not Zones (T.Pile).Leaving and then Zones (T.Pile).Fire.Built
              and then Route_To (M, Zones (T.Pile).Fire.Spot, 1.25, Avoid => Parked_Team)
            then
               T.Phase := 8;
            else
               T.Phase := 0;
            end if;
         when 9 =>
            Keep_Route_Good (M, Ok, Parked_Team);
            if not Ok then
               T.Phase := 0;
            elsif Walk_On (M, 0.0) then
               T.Phase := 10;
               T.Hold := 0.0;
               M.Spot := C.P + (0.0, 0.0, 0.8);
            end if;
         when 8 | 11 =>
            if T.Phase = 8 then
               Keep_Route_Good (M, Ok, Parked_Team);
               if not Ok then
                  T.Phase := 0;
                  return;
               elsif not Walk_On (M, (if Crock_Steps then 0.78 else 0.3)) then
                  return;
               elsif Crock_Steps then
                  T.Phase := 11;
                  T.Hold := 0.0;
                  M.Spot := Zones (T.Pile).Fire.Spot + (0.0, 0.0, 0.6);
                  return;
               end if;
            end if;
            if T.Phase = 8 or else Handled (Store_S) then
               if T.Pile in 1 .. N_Zones and then Zones (T.Pile).Purpose = Lumber_Yard
                 and then not Zones (T.Pile).Leaving and then Zones (T.Pile).Fire.Built
               then
                  declare
                     F : Yard_Fire_Rec renames Zones (T.Pile).Fire;
                     N : constant Natural := Natural'Min (C.Stew, Camp_Crock - F.Stew);
                  begin
                     F.Stew := F.Stew + N;
                     F.Delivered := F.Delivered + N;
                     C.Stew := C.Stew - N;

                     --  The stockhand is already at the fire. A long trip
                     --  may have taken the handler past the meal threshold.
                     --  A bowl promised to another worker stays reserved.
                     if Crock_Steps and then Getting_Hungry (M) and then F.Stew > F.Reserved then
                        declare
                           Bowl : constant Positive := Natural'Min (F.Stew - F.Reserved, Want_Stew_Points (M));
                        begin
                           F.Stew := F.Stew - Bowl;
                           T.Phase := Serving_Break;
                           M.From_Pot := True;
                           M.Seat := 0;
                           M.Spot := F.Spot;
                           Start_Eating (M, Bowl);
                           return;
                        end;
                     end if;
                  end;
               end if;
               T.Phase := 0;
            end if;
         when 0 =>
            declare
               Best   : Natural := 0;
               Best_D : Float := Float'Last;
            begin
               if C.Loads + Boolean'Pos (C.Stew > 0) < Cart_Loads and then not Day_Is_Done then
                  declare
                     Yd   : constant Natural := Stockyard;
                     Want : array (Item_Kind) of Boolean := [others => False];
                  begin
                     if not Early and then T.Haul = 3 and then T.Site in 1 .. N_Houses then
                        for Kd in Item_Kind loop
                           Want (Kd) := Kd in Wood | Straw | Stone and then Deliver_N (T.Site, Kd) > 0;
                        end loop;
                     end if;
                     for Cl in 1 .. N_Cells loop
                        if (if Early then Early_Hauls.For_Pickup (T, Cl)
                            else (if T.Haul = 3 then Cells (Cl).Zone = Yd and then Want (Cells (Cl).Kind)
                                  else Cells (Cl).Zone = T.Pile)
                              and then Cells (Cl).Count > Cells (Cl).Outgoing)
                          and then not Seeds.Kept (Cells (Cl)) and then not In_Its_Granary (Cells (Cl))
                          and then Cells (Cl).Kind not in Carcass | Water and then Carry_Limit (Cells (Cl).Kind) > 0
                          and then not Failed (M, Cell_Base + Cl) and then Flat_Dist (M.Pos, Cells (Cl).Centre) < Best_D
                        then
                           Best := Cl;
                           Best_D := Flat_Dist (M.Pos, Cells (Cl).Centre);
                        end if;
                     end loop;
                  end;
               end if;
               if Best = 0 then
                  if Early then
                     Early_Hauls.Release_Logs;
                  end if;
                  To_Head;                           --  (full, or no more of it here)
               elsif Reach_Pile (Best, Cells (Best).Kind) then
                  M.Cell := Best;
                  T.Phase := 1;
               else
                  Remember_Failure (M, Cell_Base + Best);
               end if;
            end;
         when 1 =>
            Keep_Route_Good (M, Ok, Cargo_Area,
                             (if End_Approach then Timber_Area (M.Cell) else Castle.Nav.No_Footprint));
            if not Ok or else M.Cell not in 1 .. N_Cells then
               M.Cell := 0;
               T.Phase := 0;
            elsif At_Place then
               T.Phase := 2;
               M.Work := 0.0;
               M.Spot := Cells (M.Cell).Centre;
            end if;
         when 2 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Cell not in 1 .. N_Cells then
               T.Phase := 0;
            elsif M.Work >= Take_S then
               declare
                  Cl : Cell renames Cells (M.Cell);
                  Kd : constant Item_Kind := Cl.Kind;
                  N  : constant Natural := Amount_From_Stack (T, Cl);
               begin
                  if Early and then N > 0 then
                     Early_Hauls.Release_Logs (M.Cell);
                  elsif Kd = Meat then
                     Cuts.Move (Cl.Fresh, M.Fresh, N, Reserved => Cl.Outgoing);
                  end if;
                  Cl.Count := Cl.Count - N;
                  if Cl.Count = 0 and then Cl.Incoming = 0 and then Cl.Outgoing = 0 then
                     Cl.Kind := Nothing;
                  end if;
                  M.Cell := 0;
                  if N = 0 then
                     T.Phase := 0;
                  else
                     M.Carry := Kd;
                     M.Carried := N;
                     M.Use_For := For_Staging;       --  (the trip broken off, it is carried there by hand)
                     T.Phase := 3;
                     if not Reach_Cargo then
                        Done (Fail => True);
                     end if;
                  end if;
               end;
            end if;
         when 3 =>
            Keep_Route_Good (M, Ok, Cargo_Area,
                             (if M.Replan or else Tick_N >= M.Check_Tick then Leaving_Stack else Castle.Nav.No_Footprint));
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Cargo_Steps then 0.0 else 0.3)) then
               T.Phase := 4;
               M.Work := 0.0;
               M.Spot := C.P + (0.0, 0.0, 0.8);
            end if;
         when 4 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Store_S then
               Change_Load (M.Carry, M.Carried);
               Cart_Hauled_N := Cart_Hauled_N + 1;
               Cart_Most_N := Natural'Max (Cart_Most_N, C.Loads);
               M.Carry := Nothing;
               M.Carried := 0;
               M.Use_For := For_Store;
               T.Phase := 0;
            end if;
         when others =>
            Keep_Route_Good (M, Ok, Cargo_Area);
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Early then 0.0 else 0.3)) then
               if C.Loads = 0 then
                  Home;                              --  (nothing was to be had there after all)
               elsif Early and then T.Haul = 2 then
                  Return_Freight;
               elsif T.Haul = 3 then                 --  (Deliveries: on to the hovel; none: home, the loads with it)
                  T.Haul := 4;
                  if not On_To_House (T.Site, 34) then
                     if Early then
                        Return_Freight (At_Pile => True);
                     else
                        Home;
                     end if;
                  end if;
               else
                  --  (local construction first: loads off a camp, to a hovel being built that is short of them
                  --  first, the rest on to the staging from there: Deliver_Unload)
                  declare
                     Hs : constant Natural :=
                       (if Local_First_On and then T.Haul = 1 and then T.Pile in 1 .. N_Zones
                          and then Zones (T.Pile).Kind = Stockpile_Zone and then not Zones (T.Pile).Yard
                          and then Zones (T.Pile).Purpose /= No_Purpose
                        then Site_For_Load (T.Cart, C.P) else 0);
                  begin
                     if Hs > 0 then
                        T.Haul := 4;                 --  (as a delivery is set out: Haul and Site before the leg)
                        T.Site := Hs;
                        if On_To_House (Hs, 34) then
                           Local_First_N := Local_First_N + 1;
                        else
                           T.Haul := 2;
                           T.Site := 0;
                           if not On_To (Stockyard, 34) then
                              Home;
                           end if;
                        end if;
                     else
                        T.Haul := 2;
                        if not On_To (Stockyard, 34) then
                           Home;
                        end if;
                     end if;
                  end;
               end if;
            end if;
      end case;
   end Haul_Load;

   --  Leg 36: the cart stands before the staging.  Phase 0: the next load of what is on it, and a
   --  staging place for it, or done; 1 to the cart; 2 taking it off; 3 to the place; 4 putting it down;
   --  5 back to the horse's head, then out again or home.
   procedure Haul_Unload is
      C  : Cart_Rec renames Carts (T.Cart);
      Ok : Boolean;
      --  the staging place nearest it that takes N of Kd
      function Place_For (Kd : Item_Kind; N : Natural) return Natural is
         Best   : Natural := 0;
         Best_D : Float := Float'Last;
      begin
         for Cl in 1 .. N_Cells loop
            if (if Early then Cells (Cl).Zone = T.Pile and then T.Pile in 1 .. N_Zones and then not Zones (T.Pile).Leaving
                  else Cells (Cl).Fit = Staging)
              and then Takes (Cl, Kd, N, Only_Staging => not Early)
              and then not Failed (M, Cell_Base + Cl) and then Flat_Dist (M.Pos, Cells (Cl).Centre) < Best_D
            then
               Best := Cl;
               Best_D := Flat_Dist (M.Pos, Cells (Cl).Centre);
            end if;
         end loop;
         return Best;
      end Place_For;
   begin
      case T.Phase is
         when 0 =>
            if First_Off (T) = Nothing then
               C.Loads := 0;
               To_Head;
            elsif Place_For (First_Off (T), Amount_Off (T, First_Off (T))) = 0 then
               T.Hold := T.Hold + Tick_S;            --  (no room on the staging: it waits, so long, and not hungry
               if Early or else T.Hold > Haul_Wait_S or else Day_Is_Done then    --  or at its bed hour: home with the rest)
                  To_Head;
               end if;
            else
               T.Hold := 0.0;
               T.Phase := 1;
               if not Reach_Cargo then
                  Done (Fail => True);
               end if;
            end if;
         when 1 =>
            Keep_Route_Good (M, Ok, Cargo_Area);
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Cargo_Steps then 0.0 else 0.3)) then
               T.Phase := 2;
               M.Work := 0.0;
               M.Spot := C.P + (0.0, 0.0, 0.8);
            end if;
         when 2 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Take_S then
               declare
                  Kd : constant Item_Kind := First_Off (T);
                  N  : constant Natural := (if Kd = Nothing then 0 else Amount_Off (T, Kd));
                  Pl : constant Natural := (if N = 0 then 0 else Place_For (Kd, N));
               begin
                  if Pl = 0 or else not Reach_Pile (Pl, Kd) then
                     if Pl > 0 then
                        Remember_Failure (M, Cell_Base + Pl);
                     end if;
                     T.Phase := 0;
                  else
                     Change_Load (Kd, -N);
                     M.Carry := Kd;
                     M.Carried := N;
                     M.Use_For := For_Staging;
                     M.Cell := Pl;
                     T.Phase := 3;
                  end if;
               end;
            end if;
         when 3 =>
            Keep_Route_Good (M, Ok, Cargo_Area,
                             (if End_Approach then Timber_Area (M.Cell) else Castle.Nav.No_Footprint));
            if not Ok or else M.Cell not in 1 .. N_Cells then
               Done (Fail => True);                  --  (with the load in its hands: to the staging by hand)
            elsif At_Place then
               T.Phase := 4;
               M.Work := 0.0;
               M.Spot := Cells (M.Cell).Centre;
            end if;
         when 4 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Store_S then
               if M.Cell in 1 .. N_Cells and then (not Early or else (T.Pile in 1 .. N_Zones and then not Zones (T.Pile).Leaving))
                 and then Takes (M.Cell, M.Carry, M.Carried, Only_Staging => not Early)
               then
                  Cells (M.Cell).Kind := M.Carry;
                  if M.Carry = Meat then
                     Cuts.Move (M.Fresh, Cells (M.Cell).Fresh, M.Carried);
                  end if;
                  Cells (M.Cell).Count := Cells (M.Cell).Count + M.Carried;
                  M.Carry := Nothing;
                  M.Carried := 0;
                  M.Use_For := For_Store;
                  M.Cell := 0;
                  T.Phase := 0;
               else
                  declare                             --  (taken meanwhile: another place for it)
                     Pl : constant Natural := Place_For (M.Carry, M.Carried);
                  begin
                     if Pl > 0 and then Reach_Pile (Pl, M.Carry) then
                        M.Cell := Pl;
                        T.Phase := 3;
                     else
                        Done (Fail => True);
                     end if;
                  end;
               end if;
            end if;
         when others =>
            Keep_Route_Good (M, Ok, Cargo_Area);
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Early then 0.0 else 0.3)) then
               if Early then
                  Return_Freight;
                  return;
               end if;
               declare
                  More : constant Natural :=
                    (if C.Loads = 0 and then not Day_Is_Done and then not Getting_Hungry (M)   --  (Eat_Ahead)
                       and then Float (Now_Hours - 24.0 * Long_Float'Floor (Now_Hours / 24.0)) <= Bed_Hour - 3.0
                     then Pile_For_Cart (Only_Leaving => False) else 0);
               begin
                  T.Haul := 1;
                  T.Pile := More;
                  if More = 0 or else not On_To (More, 31) then
                     Home;
                  end if;
               end;
            end if;
      end case;
   end Haul_Unload;
   --  Leg 36 of a delivery: the cart stands before the hovel's door.  Phase 0: the next load of what is on it
   --  that the hovel still takes, or done; 1 to the cart; 2 taking it off; 3 to the hovel's door; 4 putting it
   --  down there (the site's: Bring_To_House); 5 back to the horse's head, then on: back to the stockyard with
   --  what the hovel did not take, or for another hovel, or for a load off a stockpile, or home.
   procedure Deliver_Unload is
      C  : Cart_Rec renames Carts (T.Cart);
      Ok : Boolean;
      H  : constant Natural := (if T.Site in 1 .. N_Houses and then not Houses (T.Site).Built
                                  and then not Houses (T.Site).Raze then T.Site else 0);

   begin
      if Early and then T.Phase in 3 .. 4 and then H = 0 then
         Done (Fail => True);
         return;
      end if;
      case T.Phase is
         when 0 =>
            if First_Off (T) = Nothing then
               To_Head;
            else
               T.Phase := 1;
               if not Reach_Cargo then
                  Done (Fail => True);
               end if;
            end if;
         when 1 =>
            Keep_Route_Good (M, Ok, Cargo_Area,
                             (if M.Replan or else Tick_N >= M.Check_Tick then Leaving_Stack else Castle.Nav.No_Footprint));
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Cargo_Steps then 0.0 else 0.3)) then
               T.Phase := 2;
               M.Work := 0.0;
               M.Spot := C.P + (0.0, 0.0, 0.8);
            end if;
         when 2 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Take_S then
               declare
                  Kd : constant Item_Kind := First_Off (T);
                  N  : constant Natural := (if Kd = Nothing then 0 else Amount_Off (T, Kd));
               begin
                  if N = 0 or else H = 0
                    or else not (To_Stack (M, H, Kd, N, Cargo_Area) or else Route_To (M, House_Drop (H), 0.6, Avoid => Cargo_Area))
                  then
                     T.Phase := 0;
                     if N > 0 and then H > 0 then
                        Door_Fail_N := Door_Fail_N + 1;   --  (a measure: no way to the hovel's drop)
                        To_Head;                     --  (no way to its door: on, with the rest)
                     end if;
                  else
                     Change_Load (Kd, -N);
                     M.Carry := Kd;
                     M.Carried := N;
                     M.Use_For := For_Staging;       --  (the trip broken off, it is carried to the staging by hand)
                     T.Phase := 3;
                  end if;
               end;
            end if;
         when 3 =>
            declare
               --  The planned grip, like the approach route, survives
               --  a save. On an ordinary door trip Spot still names
               --  the cart. Only a stack trip must reach the final step.
               Target : constant Boolean := Site_Drops and then H > 0 and then M.Carry in Wood | Straw | Stone;
               St : constant Site_Stack :=
                 (if Target then Delivery_Stack (H, M.Carry) else No_Site_Stack);
               Direct : constant Boolean := St.Ready and then M.Spot = St.Bed.Centre;
            begin
               Keep_Route_Good (M, Ok, Cargo_Area, (if Direct and then (M.Replan or else Tick_N >= M.Check_Tick)
                                                    then Row_At (M.Spot, Stacks_Of (H, M.Carry, For_Cart => True)) else Castle.Nav.No_Footprint));
               if not Ok then
                  if Direct and then Route_To (M, House_Drop (H), 0.6, Avoid => Cargo_Area) then
                     M.Spot := C.P + (0.0, 0.0, 0.8);
                  else
                     Done (Fail => True);
                  end if;
               elsif Walk_On (M, (if Direct then 0.0 else Reach_M)) then
                  T.Phase := 4;
                  M.Work := 0.0;
                  if not Direct then
                     M.Spot := M.Goal;
                  elsif M.Carry = Stone then
                     M.Spot.Z := M.Spot.Z + Castle.Piles.Stone_Height
                       ((St.Blocks + Wall_Per_Stone - 1) / Wall_Per_Stone);
                  end if;
               end if;
            end;
         when 4 =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Store_S then
               if H > 0 and then not (M.Carry = Stone and then Houses (H).Pad_Done and then Survey_Banks (H)) then
                  Bring_To_House (H, M.Carry, M.Carried);
                  Delivered_N := Delivered_N + 1;
                  M.Carry := Nothing;
                  M.Carried := 0;
                  M.Use_For := For_Store;
                  T.Phase := 0;
               else
                  Done (Fail => True);              --  (the hovel gone meanwhile: the load to the staging by hand)
               end if;
            end if;
         when others =>
            Keep_Route_Good (M, Ok, Cargo_Area,
                             (if M.Replan or else Tick_N >= M.Check_Tick then Leaving_Stack else Castle.Nav.No_Footprint));
            if not Ok then
               Done (Fail => True);
            elsif Walk_On (M, (if Early then 0.0 else 0.3)) then
               if Early then
                  Return_Freight;
               elsif C.Loads > 0 then              --  (what the hovel did not take: to the staging)
                  T.Haul := 2;
                  T.Site := 0;
                  if not On_To (Stockyard, 34) then
                     Home;
                  end if;
               else
                  declare
                     Late : constant Boolean :=
                       Day_Is_Done or else Getting_Hungry (M)                                     --  (Eat_Ahead)
                       or else Float (Now_Hours - 24.0 * Long_Float'Floor (Now_Hours / 24.0)) > Bed_Hour - 3.0;
                     Ps, Pa : Vec3;
                     --  (a stockyard's delivery is the first stockhand's alone: a second one's cart here came from a
                     --  camp, local construction first, and goes on to a stockpile or home)
                     Next_H : constant Natural :=
                       (if not Late and then I = Stockhand (1) and then Stockyard > 0
                          and then Zone_Stand (Stockyard, C.P, Ps, Pa, Own => K)
                        then Site_For_Cart (I, Ps, Pa) else 0);
                     More : constant Natural := (if Late or else Next_H > 0 then 0 else Pile_For_Cart (Only_Leaving => False));
                  begin
                     if Next_H > 0 then
                        T.Haul := 3;
                        T.Site := Next_H;
                        if not On_To (Stockyard, 31) then
                           Home;
                        end if;
                     elsif More > 0 then
                        T.Haul := 1;
                        T.Site := 0;
                        T.Pile := More;
                        if not On_To (More, 31) then
                           Home;
                        end if;
                     else
                        Home;
                     end if;
                  end;
               end if;
            end if;
      end case;
   end Deliver_Unload;
   --  Legs 41 to 44: a stockhand's round with a horse, no cart (Go_Horse_Round; the spec, "The stockhands'
   --  rounds with the horses").
   procedure Round is
      Ok : Boolean;
   begin
      if T.Leg = 44 then
         --  (waiting where it stands while the horse comes out of its stall to its front: then in hand)
         declare
            Hk : constant Natural := T.Pile;
         begin
            if Hk not in 1 .. N_Horses or else not Horses (Hk).Here or else Horses (Hk).Night not in 2 | 3 then
               Done (Fail => False);
            elsif Horses (Hk).Night = 3 and then Horses (Hk).Leg = 2 then
               declare
                  Hr : Horse_Rec renames Horses (Hk);
                  Dx : constant Float := M.Pos.X - Hr.P.X;
                  Dy : constant Float := M.Pos.Y - Hr.P.Y;
                  L  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
               begin
                  Hr.Night := 0;
                  Hr.Leg := 0;
                  Hr.Turn := Arctan (Dy, Dx);
                  T.Horse := Hk;
                  T.Pile := 0;
                  Seed ((Hr.P.X - Dx / L, Hr.P.Y - Dy / L, Hr.P.Z), M.Pos);
                  Next (42, Lead_To (T.Home, M.Pos));
               end;
            end if;
         end;
         return;
      end if;
      Keep_Route_Good (M, Ok);
      if not Ok then
         Remember_Failure (M, Round_Fail, Seconds => 300);
         Done (Fail => False);
         return;
      end if;
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      if not Walk_On (M, 0.0, (if T.Leg = 42 then Arrival_Pace / Float'Max (0.1, M.Speed) else 1.0)) then
         return;
      end if;
      case T.Leg is
         when 41 =>
            --  before it: it turns to its leader and is taken by the halter (as leg 21)
            declare
               H  : Horse_Rec renames Horses (T.Horse);
               Dx : constant Float := M.Pos.X - H.P.X;
               Dy : constant Float := M.Pos.Y - H.P.Y;
               L  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
            begin
               H.Turn := Arctan (Dy, Dx);
               Seed ((H.P.X - Dx / L, H.P.Y - Dy / L, H.P.Z), M.Pos);
            end;
            Next (42, Lead_To (T.Home, M.Pos));
         when 43 =>
            --  beside its stall: it comes out to its front (as it did by itself), its leader waiting
            if T.Pile in 1 .. N_Horses and then Horses (T.Pile).Night = 2 then
               Horses (T.Pile).Night := 3;
               Horses (T.Pile).Leg := 1;
               Horses (T.Pile).Goal := T.Out_P;
               T.Leg := 44;
               M.Route.N := 0;
            else
               Done (Fail => False);
            end if;
         when others =>
            --  (42) led there: put away, it walks into its stall from before it by itself; got out, left at its place
            if T.Horse in 1 .. N_Horses then
               declare
                  H : Horse_Rec renames Horses (T.Horse);
               begin
                  if T.Phase = 1 then
                     H.Night := 1;
                     H.Leg := 1;
                     H.Goal := T.Home;
                     Put_Away_N := Put_Away_N + 1;
                  else
                     Got_Out_N := Got_Out_N + 1;
                  end if;
               end;
            end if;
            Done (Fail => False);
      end case;
   end Round;
begin
   if Early and then T.Leg = 54 then
      --  A replacement walks alone. Keep both axles where the
      --  previous leader stopped until the new one has the halter.
      Keep_Route_Good (M, Ok, Cargo_Area);
      if not Ok then
         Early_Hauls.Leave_Team;
         M.State := Idle;
         M.Wait := 1.0;
      elsif Walk_On (M, 0.0) then
         Return_Freight;
      end if;
      return;
   end if;
   if Early and then T.Leg = 53 then
      --  Keep the log in hand until physically beside the bed.
      --  Reuse the normal lift and the walk back to the halter.
      T.Hold := T.Hold + Tick_S;
      if M.Carried = 0 and then (Day_Is_Done or else Thirsty (I)) then
         Early_Hauls.Leave_Team;
         M.State := Idle;
         M.Wait := 1.0;
      elsif T.Hold >= 5.0 then
         T.Hold := 0.0;
         T.Haul := 2;
         M.Cell := 0;
         if M.Carried > 0 then
            if Reach_Cargo then
               T.Leg := 33;
               T.Phase := 3;
            end if;
         elsif Flat_Dist (M.Pos, T.Ahead) > 0.3 then
            T.Leg := 33;
            To_Head;
         else
            Return_Freight;
         end if;
      end if;
      return;
   end if;
   if T.Cart = 0 and then T.Leg in 41 .. 44 then
      Round;
      return;
   end if;
   if T.Horse not in 1 .. N_Horses or else (T.Leg not in 27 .. 28 and then T.Cart not in 1 .. N_Carts) then
      Done (Fail => False);
      return;
   end if;
   if T.Leg in 51 .. 52 then
      if Crock_Steps then
         Bring_Meals;
         return;
      end if;
      Keep_Route_Good (M, Ok);
      if not Ok then
         Done (Fail => True);
      elsif Walk_On (M, 0.3) then
         if T.Leg = 51 then
            --  Only take the food once a return route to the waiting team is known.
            if Route_To (M, T.Ahead, 0.3) then
               declare
                  N : constant Natural := Meal_Load;
               begin
                  M.Carried_Stew := N;
                  Pot_Stew := Pot_Stew - N;
                  T.Leg := 52;
               end;
            else
               Done (Fail => True);
            end if;
         else
            Carts (T.Cart).Stew := M.Carried_Stew;
            M.Carried_Stew := 0;
            Leave_For (31, Behind_P);
         end if;
      end if;
      return;
   elsif T.Leg = 33 then
      Haul_Load;
      return;
   elsif T.Leg = 36 then
      if Early and then T.Phase = 2 and then not Loose_Timber.Room_For_Drop then
         Done (Fail => True);
      elsif T.Haul = 4 then
         Deliver_Unload;
      else
         Haul_Unload;
      end if;
      return;
   elsif T.Leg = 37 then
      Turn_About;
      return;
   elsif T.Leg = 45 then
      Hand_Unhitch;
      return;
   elsif T.Leg = 48 then
      Hand_Swing;
      return;
   elsif T.Leg = 50 then
      Hand_Back_In;
      return;
   end if;
   if T.Leg in 27 .. 28 then
      --  the cart stands; the horse led on out of its shafts, then to its own place
      Keep_Route_Good (M, Ok);
      if not Ok then
         Done (Fail => False);
         return;
      end if;
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      if Walk_On (M, 0.0, Scale) then
         if T.Leg = 27 then
            Next (28, Lead_To (T.Home, M.Pos));
         else
            Done (Fail => False);                     --  (in the pen: the horse left there)
         end if;
      end if;
      return;
   end if;
   declare
      C  : Cart_Rec renames Carts (T.Cart);
      H  : Horse_Rec renames Horses (T.Horse);
      --  the way its shafts are to point when the horse is in them (Out_P, on a cart's trip: chosen when it
      --  was begun), turned so by hand as the horse is backed in; else as they point
      Tc : constant Vec3 :=
        (if abs (T.Out_P.X) + abs (T.Out_P.Y) > 0.5 then T.Out_P else (Cos (C.Turn), Sin (C.Turn), 0.0));
   begin
      if T.Leg = 24 then
         --  backed into the shafts: the horse from where it stood to its place between them, its leader
         --  with it at its head, over Back_In_S; then the cart is lifted and in tow
         if Early and then T.Hold = 0.0 and then
           (for some J in 1 .. N_Horses =>
              J /= T.Horse and then Horses (J).Here
              and then Seg_Dist (Horses (J).P, (A => C.P, B => C.P + Tc * Cart_Back_M, others => <>)) < 2.02)
         then
            --  A spare can have a new post yet still be walking to it.
            --  Leave the bed set rather than backing into that horse.
            Done (Fail => True);
            return;
         end if;
         T.Hold := T.Hold + Tick_S;
         declare
            F  : constant Float := Float'Min (1.0, T.Hold / Back_In_S);
            --  (**on the ground before the shafts**, Set_Shafts_Ground; the spec: not on the cart's own level, which
            --  on a slope is under the ground uphill of it and in the air downhill)
            Hp : constant Vec3 := Before_Shafts (C.P + Tc * (Cart_Back_M - Horse_Back_M));
            Lp : constant Vec3 := Before_Shafts (C.P + Tc * Cart_Back_M);
         begin
            Led_Step_N := Float'Max (Led_Step_N, Flat_Dist (H.P, T.Behind + (Hp - T.Behind) * F));   --  (the measure)
            H.P := T.Behind + (Hp - T.Behind) * F;
            H.Turn := Arctan (Tc.Y, Tc.X);
            M.Pos := T.Ahead + (Lp - T.Ahead) * F;
            M.Spot := M.Pos + (0.0, 0.0, 0.8);
            --  (the cart swung round by hand to the way it is to go, from the way it stood: Goal_Turn)
            declare
               To_T : constant Float := Arctan (Tc.Y, Tc.X);
               D    : Float := To_T - C.Goal_Turn;
            begin
               while D > Ada.Numerics.Pi loop
                  D := D - 2.0 * Ada.Numerics.Pi;
               end loop;
               while D < -Ada.Numerics.Pi loop
                  D := D + 2.0 * Ada.Numerics.Pi;
               end loop;
               C.Turn := C.Goal_Turn + D * F;
            end;
            if F >= 1.0 then
               Lay_Bed (C.P, C.X, Lay => False, Slant => C.Slant);     --  (as it stood, whichever way it is now swung)
               C.Slant := 0;
               C.X := Turn_Along_X (C.Turn);
               C.Set := False;
               C.Towed := True;
               C.By := I;
               C.From := C.P;
               H.Cart := T.Cart;
               Seed (C.P - Tc, Lp);
               if T.Haul > 0 then                       --  (a stockhand's trip: out to the stockpile, or the staging)
                  declare
                     Ok : Boolean;
                  begin
                     if Fetch_Meals then
                        return;
                     end if;
                     Way_On ((if T.Haul in 1 | 3 then 31 else 34), Behind_P, A, Ok);     --  (Cart_Ways)
                     if Early and then not Ok then
                        Done (Fail => True);
                     elsif not Ok then
                        if Cart_Ways_On then
                           No_Way_N := No_Way_N + 1;
                        end if;
                        Next ((if T.Haul in 1 | 3 then 31 else 34), Behind_P);
                     end if;
                  end;
               elsif Tc.X * A.X + Tc.Y * A.Y > 0.99 and then In_Line_Behind (C.P, T.Stand, A) then
                  Straight_On (26, Ahead_P);            --  (straight on to its place: to behind it first, horse
               else                                     --  and cart would be turned back on themselves)
                  --  (Cart_Ways: the stable's own trip too, by a way of a cart's own to the path straight out from
                  --  the cart's place, or to the metre behind it facing along it)
                  declare
                     Stalls : constant Boolean := Stable > 0 and then Zones (Stable).Stalls;
                     Ok     : Boolean;
                  begin
                     Way_On ((if Stalls then 29 else 25), (if Stalls then Yard_Gate (Behind_P) else Behind_P),
                             (if Stalls then Into_Yard else A), Ok);
                     if not Ok then
                        if Cart_Ways_On then
                           No_Way_N := No_Way_N + 1;
                        end if;
                        Next ((if Stalls then 29 else 25), (if Stalls then Yard_Gate (Behind_P) else Behind_P));
                     end if;
                  end;
               end if;
            end if;
         end;
         return;
      end if;
      if not On_Cart_Way then                --  (a cart's own way is walked as it was found)
         Keep_Route_Good (M, Ok);
         if not Ok then
            Done (Fail => True);
            return;
         end if;
      end if;
      --  (a stockhand's horse and cart on their way to a place, legs 31 and 34: where its leader's way turns
      --  back on itself, the next point of it more than a third of a turn off the way the cart points, two
      --  metres and more along it, they are turned about where they stand first and its way found again
      --  from there: with two stockpiles and two stockhands, a way that went on ahead and round swung a
      --  cart in tow 123 degrees in a step)
      --  (End_Turns: and on the way home, legs 25 and 29, where no way of a cart's own was found and its leader
      --  walks its own: with two stockhands and a stockyard's place before which the leader stood past the end
      --  of its path, a cart in tow swung 163 degrees in a step)
      if (T.Leg in 31 | 34 or else (End_Turns_On and then Cart_Ways_On and then T.Leg in 25 | 29))
        and then M.Leg + 1 <= M.Route.N and then M.Route.N >= 2
        and then M.Route.Pts (M.Leg).D + M.Along >= 2.0 and then not On_Cart_Way
      then
         declare
            Nx : constant Vec3 := M.Route.Pts (M.Leg + 1).P;
         begin
            if Castle.Cart_Turns.Doubles_Back (Nx - M.Pos, Train_Front, C.Turn) then
               --  (Hand_Turns: by hand, where there is room for it)
               if Hand_Turns_On and then Cart_Ways_On and then Begin_Hand_Turn (T.Leg, M.Goal) then
                  return;
               end if;
               Begin_Spot_Turn (T.Leg, M.Goal);
               return;
            end if;
         end;
      end if;
      M.Spot := M.Pos + (0.0, 0.0, 0.8);
      if not Walk_On (M, 0.0, (if T.Leg in 21 | 47 | 49 then 1.0 else Scale)) then
         return;
      end if;
      --  At a house the leader has already reached the stair.
      --  Omit the straight pull that would park across it.
      if T.Leg = 34 and then T.Haul = 4 and then Cargo_Steps then
         if Cart_Tracks_On and then T.Site in 1 .. N_Houses then
            declare
               Door, Along : Vec3;
            begin
               House_Stand (T.Site, Door, Along);
               if Flat_Dist (M.Pos, Door) > Way_Near_M then
                  Door_Handoffs_N := Door_Handoffs_N + 1;
               end if;
            end;
         end if;
         T.Leg := 35;
      end if;
      case T.Leg is
         when 21 =>
            --  before it: it turns to its leader and is taken by the halter; its way begins a metre behind
            --  its middle, through it, to its leader
            declare
               Dx : constant Float := M.Pos.X - H.P.X;
               Dy : constant Float := M.Pos.Y - H.P.Y;
               L  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
            begin
               H.Turn := Arctan (Dy, Dx);
               Seed ((H.P.X - Dx / L, H.P.Y - Dy / L, H.P.Z), M.Pos);
            end;
            --  to beside the cart, on the side nearer it (the other if there is no way there)
            declare
               Nc   : constant Vec3 := (-Tc.Y, Tc.X, 0.0);
               Off  : constant Float := Float (Cart_Wide_B) * 0.125 + 1.4;
               Near : constant Float := (if (M.Pos.X - C.P.X) * Nc.X + (M.Pos.Y - C.P.Y) * Nc.Y >= 0.0 then 1.0 else -1.0);
               S1   : constant Vec3 := On_Ground (C.P.X + Nc.X * Off * Near, C.P.Y + Nc.Y * Off * Near);
               S2   : constant Vec3 := On_Ground (C.P.X - Nc.X * Off * Near, C.P.Y - Nc.Y * Off * Near);
            begin
               T.Leg := 22;
               M.Goal := S1;
               if not Route_To (M, S1) then
                  M.Goal := S2;
                  if not Route_To (M, S2) then
                     Done (Fail => True);
                  end if;
               end if;
            end;
         when 22 =>
            Next (23, On_Ground (C.P.X + Tc.X * (Cart_Back_M + 1.5), C.P.Y + Tc.Y * (Cart_Back_M + 1.5)));
         when 23 =>
            T.Behind := H.P;
            T.Ahead := M.Pos;
            T.Hold := 0.0;
            C.Goal_Turn := C.Turn;                 --  (the way it stood, for its swing round)
            T.Leg := 24;
            M.Route.N := 0;
         when 31 | 34 =>
            --  (Cart_Ways: come to the metre behind its place from before it, horse and cart facing back along the
            --  place's way, the place is turned about and they go on straight to it, not back on themselves)
            if Cart_Ways_On then
               declare
                  F : constant Vec3 := Train_Front;
               begin
                  if F.X * A.X + F.Y * A.Y < 0.0 then
                     T.Stand_Turn := T.Stand_Turn + Ada.Numerics.Pi;
                     while T.Stand_Turn > Ada.Numerics.Pi loop
                        T.Stand_Turn := T.Stand_Turn - 2.0 * Ada.Numerics.Pi;
                     end loop;
                     Flipped_N := Flipped_N + 1;
                     Straight_On (T.Leg + 1, T.Stand - A * Cart_Back_M);     --  (Ahead_P of the place turned about)
                     return;
                  end if;
               end;
            end if;
            Straight_On (T.Leg + 1, Ahead_P);
         when 32 | 35 =>
            --  the cart where it is to stand, in its horse's shafts: its leader to the loads
            T.Leg := T.Leg + 1;
            T.Phase := (if T.Leg = 33 and then T.Haul = 1 and then C.Stew > 0 then 7 else 0);
            T.Hold := 0.0;
            T.Ahead := M.Pos;
            M.Route.N := 0;
         when 38 =>
            Leave_For (T.Phase, T.Behind);       --  (End_Turns: turned about at the path's end; on from there)
         when 39 =>
            Leave_For (T.Phase, T.Behind);       --  (Hand_Turns: on to where there is room; turned about by hand there)
         when 46 =>
            Walk_Hand (47, Way_47);               --  (Hand_Turns: the horse left standing behind the cart)
         when 47 =>
            Walk_Hand (48, Way_48);               --  (at the end of the shafts: round with them)
         when 49 =>
            T.Leg := 50;                          --  (at the horse's head: it is backed in)
            T.Hold := 0.0;
            M.Route.N := 0;
         when 29 =>
            Straight_On (25, Behind_P);          --  (Cart_Ways: straight into the yard, as it was meant to)
         when 25 =>
            Straight_On (26, Ahead_P);
         when 26 =>
            --  the cart where it is to stand: set down, the horse led on out of its shafts
            if Early then
               if Flat_Dist (C.P, Loan.Berth) <= 0.30 then
                  Set_Cart_Down (Loan.Berth, T.Cart, Only_Here => True);
               end if;
               if not C.Set then
                  Done (Fail => True);
                  return;
               end if;
               C.From := C.P;
            else
               Set_Down_In_Pen;
            end if;
            H.Cart := 0;
            T.Cart := 0;
            T.Leg := 27;
            M.Goal := Out_P;
            if Flat_Dist (Out_P, M.Pos) < 0.3 or else not Route_To (M, Out_P) then
               Next (28, Lead_To (T.Home, M.Pos));
            end if;
         when others =>
            Done (Fail => False);
      end case;
   end;
end Step_Cart_Trip;
