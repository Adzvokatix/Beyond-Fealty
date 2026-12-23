separate (Castle.Colony)
function Park_Clear (K : Positive; A, Last : Vec3; Depth : Float; Moves : in out Cart_Moves;
                     Back : Float := 0.0) return Boolean is
   C : Cart_Rec renames Carts (K);
   Start : constant Vec3 :=
     (if C.Towed and then C.By in 1 .. N_Members then Band (C.By).Pos else Shaft_End (C.P, C.Turn));
   --  A to Last is the path centreline. Its positive normal points
   --  into the plot. The space behind the path stays available too.
   L : constant Float := Flat_Dist (A, Last);
   Along : constant Vec3 := (Last.X - A.X, Last.Y - A.Y, 0.0) * (1.0 / Float'Max (0.001, L));
   Inward : constant Vec3 := (-Along.Y, Along.X, 0.0);
   function Outside (Point : Vec3; Margin : Float) return Boolean is
     (Dot (Point - A, Along) not in -Margin .. L + Margin
      or else Dot (Point - A, Inward) not in -Path_Width_M / 2.0 - Margin - Back .. Path_Width_M / 2.0 + Depth + Margin);

   function Clear_Of_Camp (Point : Vec3) return Boolean is
     ((Loan.Cart = 0 or else (Flat_Dist (Loan.Berth, Point) > 2.6
         and then Flat_Dist (Shaft_End (Loan.Berth, Loan.Turn), Point) > 2.6
         and then Flat_Dist (Loan.Post, Point) > 1.9))
      and then (for all J in 1 .. N_Carts =>
         J = K or else
           ((not Carts (J).Set or else Flat_Dist (Carts (J).P, Point) > 2.6)
            and then (not Carts (J).Bound or else Flat_Dist (Carts (J).Goal_P, Point) > 2.6)
            and then (not Moves (J).Needed or else Flat_Dist (Moves (J).Spot, Point) > 2.6)))
      and then (for all H in 1 .. N_Horses =>
                  not Horses (H).Here or else Flat_Dist (Horses (H).P, Point) > 1.9)
      and then (for all M in 1 .. N_Members =>
                  not Band (M).Placed or else Flat_Dist (Band (M).Bed_At, Point) > 3.2));

   --  A passing serf can brush through berries or take a narrow
   --  shortcut. Trace the axle behind the actual walk as in Step_Tow.
   function Can_Pull (Spot, Bar : Vec3) return Boolean is
      Walk : constant Castle.Nav.Route := Castle.Nav.Plan (Start, Bar, Budget => 2_000, Within => Own_Region);
      Axle : Vec3 := C.P;
      Hand : Vec3 := Start;

      function Clear (P : Vec3; Near : Integer) return Boolean is
         X : constant Integer := B (P.X);
         Y : constant Integer := B (P.Y);
         Z : Integer;
      begin
         if C.Set and then Bed_On_Block (C.P, C.X, X, Y, Slant => C.Slant) then
            return True;  --  the deck comes out as the shafts are lifted
         end if;
         Z := Cart_Ground (P.X, P.Y, Near, 1);
         return Z >= 0 and then (for all J in Z + 1 .. Z + 5 => Mat (X, Y, J) not in Berry_Bush | Bare_Bush);
      end Clear;
   begin
      if not Castle.Nav."=" (Walk.Result, Castle.Nav.Found)
        or else Castle.Nav.Length (Walk) > Flat_Dist (Start, Bar) * 1.5 + 2.0
      then
         return False;
      end if;
      for J in 2 .. Walk.N loop
         declare
            A : constant Vec3 := Walk.Pts (J - 1).P;
            D : constant Vec3 := Walk.Pts (J).P - A;
            Steps : constant Positive := Integer'Max (1, Integer (Float'Ceiling (Flat_Dist (A, Walk.Pts (J).P) * 4.0)));
         begin
            for I in 1 .. Steps loop
               Hand := A + D * (Float (I) / Float (Steps));
               declare
                  Gap : constant Float := Flat_Dist (Axle, Hand);
                  U : constant Vec3 := (Hand - Axle) * (1.0 / Float'Max (0.01, Gap));
                  Wheel : constant Vec3 := (-U.Y * Cart_Room_M, U.X * Cart_Room_M, 0.0);
                  Row : Integer;
               begin
                  if Gap > Cart_Shaft_M then
                     Axle := Axle + U * (Gap - Cart_Shaft_M);
                  end if;
                  Row := Top_By (B (Axle.X), B (Axle.Y), B (Axle.Z) - 1);
                  if Row < 0 or else abs (Row + 1 - B (Axle.Z)) > 1
                    or else not Clear (Axle, Row)
                    or else not Clear (Axle + Wheel, Row) or else not Clear (Axle - Wheel, Row)
                    or else not Clear (Hand, B (Hand.Z) - 1)
                  then
                     return False;
                  end if;
                  Axle.Z := Float (Row + 1) * 0.25;
               end;
            end loop;
         end;
      end loop;
      return Flat_Dist (Axle, Spot) <= 1.0;
   end Can_Pull;

   --  Prefer pulling straight out. Search progressively wider rings
   --  and test the shafts as well as the rectangle under the wheels.
   function Try (Dx, Dy : Integer) return Boolean is
      X : constant Integer := B (C.P.X + 0.125) + Dx;
      Y : constant Integer := B (C.P.Y + 0.125) + Dy;
      Spot : Vec3 := (Float (X) * 0.25, Float (Y) * 0.25, 0.0);
      Ax : constant Boolean := abs Dx >= abs Dy;
      T : constant Float :=
        (if Ax then (if Dx < 0 then Ada.Numerics.Pi else 0.0)
         else (if Dy < 0 then -Ada.Numerics.Pi / 2.0 else Ada.Numerics.Pi / 2.0));
      Row : Integer;
      Bar : Vec3;
   begin
      if not Outside (Spot, 1.55) or else not Clear_Of_Camp (Spot)
        or else not Bed_Fits (X, Y, Ax, 0, B (C.P.Z) - 1, Row)
      then
         return False;
      end if;
      Spot.Z := Float (Row + 1) * 0.25;
      Bar := Shaft_End (Spot, T);
      if not Outside (Bar, 0.65) or else Zone_Of_Block (B (Bar.X), B (Bar.Y)) /= 0
        or else Cart_Ground (Bar.X, Bar.Y, Row, 1) < 0
        or else not Clear_Of_Camp (Bar)
        or else not Can_Pull (Spot, Bar)
      then
         return False;
      end if;
      Moves (K) := (Needed => True, Spot => Spot, Turn => T);
      return True;
   end Try;
begin
   if Loan.Cart = K then
      --  The held stand remains at camp while the bed is away.
      --  Protect the actual cart, the hitch and the horse's post.
      return Outside (Loan.Berth, 1.55) and then Outside (Shaft_End (Loan.Berth, Loan.Turn), 0.65)
        and then Outside (Loan.Post, 1.2)
        and then Outside (C.P, 1.55) and then Outside (Shaft_End (C.P, C.Turn), 0.65);
   elsif Moves (K).Needed then
      return True;
   elsif C.Bound and then Outside (C.Goal_P, 1.55)
     and then Outside (Shaft_End (C.Goal_P, C.Goal_Turn), 0.65)
   then
      return True;
   elsif C.Bound then
      --  Only a move to open ground can change course. Leave a team
      --  bound for the stable or a delivery to the storehouse alone.
      if not Clearing (K) then
         return False;
      end if;
   elsif not Clear_Carts_On or else not Labour_On or else not C.Set or else C.Towed then
      return False;
   end if;
   --  A strip between a tent line and a lot may be little wider
   --  than a cart. Only fill in the angles between bearings when
   --  the usual search fails. A full stockyard can use up the entire
   --  twenty metres. Look for a stand beyond the far edge
   --  before refusing the order, with the same wheel and shaft checks.
   for Pass in 1 .. 3 loop
      declare
         Step : constant Positive := (if Pass = 1 then 4 else 1);
         First_Ring : constant Positive := (if Pass = 3 then 21 else 3);
         Last_Ring : constant Positive := (if Pass = 3 then Cart_Search_M else 20);
      begin
         for R in First_Ring .. Last_Ring loop
            for J in 0 .. 64 / Step - 1 loop
               if Pass /= 2 or else J mod 4 /= 0 then
                  declare
                     T : constant Float := C.Turn + Ada.Numerics.Pi / 32.0 * Float (J * Step);
                  begin
                     if Try (Integer (4.0 * Float (R) * Cos (T)), Integer (4.0 * Float (R) * Sin (T))) then
                        return True;
                     end if;
                  end;
               end if;
            end loop;
         end loop;
      end;
   end loop;
   return False;
end Park_Clear;
