separate (Castle.Colony)
function Go_Stable_Cart
  (I : Positive; Haul_K : Natural := 0; Haul_S : Vec3 := (0.0, 0.0, 0.0); Haul_A : Vec3 := (1.0, 0.0, 0.0);
   Haul_Pile : Natural := 0; In_Tow : Natural := 0; Haul_Kind : Natural := 0; Haul_Site : Natural := 0;
   Draft : Natural := 0) return Boolean
is
   --  A cart drawn into the stable's pen (the spec, "The carts kept there"): the cart outside it nearest
   --  this member, the free horse nearest that cart, the cart's place in the pen; and to the horse.
   M      : Member renames Band (I);
   Z      : constant Natural := Stable;
   Fail_Key : constant Natural :=                  --  (a stockhand's: its own memo, Clear_Of_Pen: the cart's, so that
     (if Haul_K = 0 then Stable_Fail                --  the other is taken where one has no way out)
      elsif Clear_Pen_On then Haul_Cart_Fail + Haul_K else Haul_Fail);
   Any_Way : Boolean := True;          --  (a way along the grid the cart can be swung to and its horse fetched)
   Need_Route : constant Boolean := Haul_K > 0 and then Cart_Ways_On and then Cart_Tracks_On;
   Slot   : Natural := 0;
   K      : Natural := 0;              --  the cart
   H      : Natural := 0;              --  the horse
   Best_D : Float := Float'Last;

   type Stand_Try is record
      Ok      : Boolean := False;
      P       : Vec3 := (0.0, 0.0, 0.0);
      Along_X : Boolean := True;
      A       : Vec3 := (1.0, 0.0, 0.0);
      Slant   : Integer range -1 .. 1 := 0;     --  (beside a path at 45 degrees: its bed aslant along the yard)
   end record;

   --  Its place in the stable's yard (Pen_Cart_Stand; the spec, "The carts kept there"): along one of the
   --  yard's two lanes (its middle 0.9 m and 2.7 m from the path's edge), its bed square to the grid along
   --  the yard, its shafts either way along it: the bed fits on the zone's ground (Bed_Fits), its line
   --  clear (from a metre behind it to where its horse is led out of the shafts, Cart_Room_M either side,
   --  all of it in the box's length), 2.4 m from another cart standing or coming in and its line 1.6 m from
   --  that one's.  The back lane before the front (so that the second comes in before the first, never
   --  across it); in each, the place nearest the end its shafts point away from; of the two ways, the one
   --  whose way from where the cart stands to behind the place is the shorter.
   function Pen_Cart_Stand return Stand_Try is
      Fr   : constant Box_Frame := Stable_Frame (Z);
      Half : constant Float := Path_Width_M / 2.0;
      Row0 : constant Integer := Yard_Row (Z);
      Plan : constant Stable_Plan := Plan_Of (Z);
      --  (the stalls' yard is 3 m deep: two lanes 1.25 m apart on the block grid (the zone's edge lies on
      --  a corner of blocks), the room either side of a line in it 0.6 m, so that the back one's is short
      --  of the building's front and the fence and each is clear of a cart standing in the other: the carts
      --  side by side; and no cart stands before the building, where the way in is)
      Lanes : constant array (1 .. 2) of Float := (if Plan.Stalls then [2.0, 0.75] else [2.7, 0.9]);
      Apart_M : constant Float := (if Plan.Stalls then 1.2 else 2.4);     --  between two carts' middles
      Lines_M : constant Float := (if Plan.Stalls then 1.2 else 1.6);     --  and two carts' lines in
      Room_M  : constant Float := (if Plan.Stalls then 0.6 else Cart_Room_M);
      Along_X : constant Boolean := abs Fr.Ux > 0.5;
      function Clear_Of_Door (U : Float) return Boolean is
        (not Plan.Stalls or else U - Float (Cart_Long_B) * 0.125 >= Plan.Bu1 + 0.25);
      function At_UV (U, V : Float) return Vec3 is
        (Fr.Ox + Fr.Ux * U + Fr.Nx * (Half + V), Fr.Oy + Fr.Uy * U + Fr.Ny * (Half + V), 0.0);
      --  another cart's place: standing, or where another trip is taking one
      function Clear_Of_Others (S, A : Vec3) return Boolean is
      begin
         for J in 1 .. N_Carts loop
            if J /= K and then Carts (J).Set and then Flat_Dist (Carts (J).P, S) < Apart_M then
               return False;
            end if;
         end loop;
         for T of Trains loop
            --  (and a stockhand's cart turned about on its way home: leg 37, its place in the yard given)
            if T.Leader > 0 and then (T.Leg in 21 .. 26 | 29 or else (T.Leg = 37 and then T.Haul = 0))
              and then T.Cart /= K
            then
               declare
                  Oa : constant Vec3 := (Cos (T.Stand_Turn), Sin (T.Stand_Turn), 0.0);
                  O  : constant Vec3 := T.Stand - Oa;
               begin
                  if Flat_Dist (T.Stand, S) < Apart_M then
                     return False;
                  end if;
                  for Step in -2 .. 13 loop
                     declare
                        P : constant Vec3 := S + A * (Float (Step) * 0.5);
                        U : constant Float :=
                          Float'Max (0.0, Float'Min (Cart_Back_M + 2.4, (P.X - O.X) * Oa.X + (P.Y - O.Y) * Oa.Y));
                     begin
                        if Flat_Dist (P, O + Oa * U) < Lines_M then
                           return False;
                        end if;
                     end;
                  end loop;
               end;
            end if;
         end loop;
         return True;
      end Clear_Of_Others;
      --  the line in the box's length and clear (ground a wheel goes over, Cart_Room_M to either side)
      function Line_Ok (S, A : Vec3) return Boolean is
         N   : constant Vec3 := (-A.Y, A.X, 0.0);
         Row : Integer := B (S.Z) - 1;
         T   : Float := -1.0;
      begin
         while T <= Cart_Back_M + 1.4 + 0.01 loop
            declare
               P  : constant Vec3 := S + A * T;
               Pu : constant Float := Box_U (Fr, P.X, P.Y);
               Zg : constant Integer := Cart_Ground (P.X, P.Y, Row, 1);
            begin
               if Pu < 0.3 or else Pu > Fr.L - 0.3 or else Zg < 0
                 or else Cart_Ground (P.X + N.X * Room_M, P.Y + N.Y * Room_M, Zg, 2) < 0
                 or else Cart_Ground (P.X - N.X * Room_M, P.Y - N.Y * Room_M, Zg, 2) < 0
               then
                  return False;
               end if;
               Row := Zg;
            end;
            T := T + 0.5;
         end loop;
         return True;
      end Line_Ok;
      Best   : Stand_Try;
      Best_L : Float := Float'Last;
   begin
      for Lane of Lanes loop
         for Way in Boolean loop
            declare
               A  : constant Vec3 := (if Way then (Fr.Ux, Fr.Uy, 0.0) else (-Fr.Ux, -Fr.Uy, 0.0));
               --  (a stable beside a path at 45 degrees: the yard runs aslant, the way along it is A itself and
               --  the bed lies aslant along it, Cart_Rec.Slant: along (1, 1) or (1, -1); square, A rounded was
               --  the same vector)
               Asl : constant Boolean := Zones (Z).Way mod 2 = 1;
               Ar  : constant Vec3 := (if Asl then A else (Float'Rounding (A.X), Float'Rounding (A.Y), 0.0));
               Sl  : constant Integer := (if not Asl then 0 elsif A.X * A.Y > 0.0 then 1 else -1);
            begin
               --  from the end its shafts point away from, a quarter of a metre at a time
               for Iu in 0 .. 28 loop
                  declare
                     U   : constant Float := (if Way then 1.5 + Float (Iu) * 0.25 else Fr.L - 1.5 - Float (Iu) * 0.25);
                     P0  : constant Vec3 := At_UV (U, Lane);
                     Cx  : constant Integer := Integer (Float'Rounding (P0.X * 4.0));
                     Cy  : constant Integer := Integer (Float'Rounding (P0.Y * 4.0));
                     Row : Integer;
                  begin
                     if Clear_Of_Door (U) and then Bed_Fits (Cx, Cy, Along_X, Z, Row0, Row, Slant => Sl) then
                        declare
                           S : constant Vec3 := (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (Row + 1) * 0.25);
                        begin
                           if Clear_Of_Others (S, Ar) and then Line_Ok (S, Ar)
                             and then Yard_Passage (K, S, Along_X, Sl)
                           then
                              --  of the two ways, the nearer from where the cart stands
                              declare
                                 R : constant Castle.Nav.Route :=
                                   Castle.Nav.Plan (On_Ground (Carts (K).P.X + Cos (Carts (K).Turn) * Cart_Shaft_M,
                                                               Carts (K).P.Y + Sin (Carts (K).Turn) * Cart_Shaft_M),
                                                    S - Ar, Within => Own_Region);
                              begin
                                 if Castle.Nav."=" (R.Result, Castle.Nav.Found) and then R.N >= 1
                                   and then R.Pts (R.N).D < Best_L
                                 then
                                    Best_L := R.Pts (R.N).D;
                                    Best := (Ok => True, P => S, Along_X => Along_X, A => Ar, Slant => Sl);
                                 end if;
                              end;
                              exit;                    --  (the first along this lane that way)
                           end if;
                        end;
                     end if;
                  end;
               end loop;
            end;
         end loop;
         exit when Best.Ok;                             --  (the back lane first)
      end loop;
      return Best;
   end Pen_Cart_Stand;
begin
   if (Draft = 0 and then not Stable_In_Service (Z)) or else not Stable_Carts_On then
      return False;
   end if;
   --  (a stockhand's cart, in tow, home from the staging: its place in the yard, to be drawn to)
   if In_Tow in Trains'Range then
      K := Trains (In_Tow).Cart;
      declare
         S : constant Stand_Try := (if K in 1 .. N_Carts then Pen_Cart_Stand else (others => <>));
      begin
         if not S.Ok then
            return False;
         end if;
         Trains (In_Tow).Stand := S.P;
         Trains (In_Tow).Stand_X := S.Along_X;
         Trains (In_Tow).Stand_Slant := S.Slant;
         Trains (In_Tow).Stand_Turn := Arctan (S.A.Y, S.A.X);
         Carts (K).Goal_P := S.P;
         return True;
      end;
   end if;
   if Failed (M, Fail_Key) then
      return False;
   end if;
   for J in Trains'Range loop
      if Trains (J).Leader = 0 then
         Slot := J;
         exit;
      end if;
   end loop;
   if Slot = 0 then
      return False;
   end if;
   if Haul_K > 0 then
      K := Haul_K;
   else
      for J in 1 .. N_Carts loop
         if Cart_To_Stable (J) and then Flat_Dist (Carts (J).P, M.Pos) < Best_D then
            K := J;
            Best_D := Flat_Dist (Carts (J).P, M.Pos);
         end if;
      end loop;
   end if;
   if K = 0 then
      return False;
   end if;
   Best_D := Float'Last;
   for J in 1 .. Natural'Min (Max_Carts, N_Horses) loop
      if (Draft = 0 or else Draft = J) and then Horses (J).Here and then Horses (J).Cart = 0 and then not Led (J)
        and then (Haul_K = 0 or else Horses (J).Night = 0)          --  (a stockhand's: one that is out in the pen)
        and then Flat_Dist (Horses (J).P, Carts (K).P) < Best_D
      then
         H := J;
         Best_D := Flat_Dist (Horses (J).P, Carts (K).P);
      end if;
   end loop;
   if H = 0 then
      return False;
   end if;
   declare
      S    : constant Stand_Try :=
        (if Haul_K > 0 then (Ok => True, P => Haul_S, Along_X => abs Haul_A.X > 0.5, A => Haul_A, Slant => 0)
         else Pen_Cart_Stand);
      Home : Vec3;
      Turn_To : Vec3;                              --  (the way its shafts are to point: Trains' Out_P, on a cart's trip)
   begin
      if not S.Ok then
         Remember_Failure (M, Fail_Key, Seconds => Cart_Trip_Wait_S);
         return False;
      end if;
      Home := (if Draft > 0 then Horses (H).Stand else Pen_Spot (H));
      if Home.Z < 0.0 then
         Home := S.P + S.A * (Cart_Back_M + 1.4);      --  (no place of its own: left where it is led out)
      end if;
      --  the way its shafts are to point when the horse is backed into them: of the four ways along the
      --  grid with ground and room for the horse and its leader before the cart, the one whose way to
      --  behind its place in the pen, from where its leader then stands, is shortest, a way that sets out
      --  back past the cart counted ten metres longer (turned round by hand as the horse is backed in, so
      --  that horse and cart do not turn back on themselves); none: as it stands.  The way its place is
      --  turned, when the cart stands in line behind its place: as long as it is from there (it is drawn
      --  straight on to it, Step_Cart_Trip; to behind its place first, its leader would turn back over
      --  horse and cart: found at one of the 28 sides tried, a cart in tow turned 180 degrees in a step)
      declare
         C    : Cart_Rec renames Carts (K);
         Row  : constant Integer := B (C.P.Z) - 1;
         Best_L : Float := Float'Last;
         Way_L  : Float;
         --  A pedestrian can reach the gate facing out of the yard. The
         --  next leg then doubles back over the horse and folds the shafts
         --  across the cart. Keep the usual hitch if it can approach facing
         --  into the yard. Otherwise compare the other clear hitch positions.
         To_Yard : constant Boolean := Haul_K = 0 and then Zones (Z).Stalls
           and then Cart_Ways_On and then Cart_Tracks_On;
         Hitches : array (1 .. 8) of Vec3;
         Count   : Natural := 0;

         procedure Check_Approach is
            R     : Castle.Nav.Route;
            Found : Boolean;
            Gate  : constant Vec3 := Yard_Gate (S.P - S.A);
            Face  : constant Vec3 := Into_Yard;
            Short : Float := Float'Last;
            Pick  : Vec3 := Turn_To;
         begin
            if Turn_To.X * S.A.X + Turn_To.Y * S.A.Y > 0.99 and then In_Line_Behind (C.P, S.P, S.A) then
               return;  --  already in line for the straight pull
            end if;
            for J in 0 .. Count loop
               declare
                  D : constant Vec3 := (if J = 0 then Turn_To else Hitches (J));
               begin
                  if J = 0 or else D.X /= Turn_To.X or else D.Y /= Turn_To.Y then
                     Cart_Way (Before_Shafts (C.P + D * Cart_Back_M), D, Gate, Face, R, Found);
                     if Found then
                        if J = 0 then
                           return;
                        elsif R.Pts (R.N).D < Short then
                           Short := R.Pts (R.N).D;
                           Pick := D;
                        end if;
                     end if;
                  end if;
               end;
            end loop;
            Turn_To := Pick;
         end Check_Approach;

         --  (Cart_Ways: the length of a way of a cart's own from where its leader stands with the horse backed in
         --  facing D, to the metre behind its place; none: Float'Last)
         function Cart_Way_Long (D : Vec3) return Float is
            R  : Castle.Nav.Route;
            Ok : Boolean;
         begin
            Cart_Way ((if Need_Route then Before_Shafts (C.P + D * Cart_Back_M)
                       else On_Ground (C.P.X + D.X * Cart_Back_M, C.P.Y + D.Y * Cart_Back_M)), D, S.P - S.A * 1.0,
                      (if Draft = 0 then (0.0, 0.0, 0.0) else S.A), R, Ok, Camp_Team => Draft);
            return (if Ok then R.Pts (R.N).D else Float'Last);
         end Cart_Way_Long;
      begin
         Turn_To := (Cos (C.Turn), Sin (C.Turn), 0.0);
         Any_Way := False;
         for Way in 0 .. (if Eight_Ways_On then 7 else 3) loop
            --  (Eight_Ways: where none of the four has room, the four an eighth of a turn off them: beside a square
            --  at 45 degrees the lord's cart, brought before the storehouse, stood where every way along the grid
            --  ran into a bank or the stockyard's fence, and was never drawn into the stable)
            exit when Way = 4 and then Any_Way;
            declare
               Sq  : constant Vec3 := (Float'Rounding (Cos (Float (Way mod 4) * Ada.Numerics.Pi / 2.0)),
                                       Float'Rounding (Sin (Float (Way mod 4) * Ada.Numerics.Pi / 2.0)), 0.0);
               --  (a stockhand's cart taken out of a stable's yard where it stands aslant, beside a path at 45
               --  degrees: the four ways an eighth of a turn off the grid, along its bed and across it; along
               --  the grid every way from it ran into the yard's fence or the building, and no cart went out)
               D   : constant Vec3 :=
                 (if (Haul_K > 0 and then C.Slant /= 0) /= (Way >= 4)
                  then ((Sq.X - Sq.Y) * 0.70710678, (Sq.X + Sq.Y) * 0.70710678, 0.0) else Sq);
               Ok  : Boolean := True;
               At_Row : Integer := Row;
            begin
               if Haul_K > 0 and then Clear_Pen_On then
                  --  (a stockhand's cart, Clear_Of_Pen: the ground before it every quarter metre from the end of its
                  --  bed to where its leader stands as the horse is backed in, each point within two blocks of the
                  --  last and the first of the cart's own (a step its leader climbs), none of it nor a horse's breadth
                  --  either side the stable's pen or building: from the lane of the yard nearer the pen the eight
                  --  points below stepped over its fence, and the cart was drawn into the pen and turned about there;
                  --  and with four blocks for the first two, as the eight points have it, its leader was stood at the
                  --  top of a bank of three the yard is cut into, off the walking map)
                  declare
                     Nd : constant Vec3 := (-D.Y, D.X, 0.0);
                     U  : Float := Float (Cart_Long_B) * 0.125 + 0.25;
                     function In_Stable (P : Vec3) return Boolean is (Stable_Part_At (P.X, P.Y) in Building | Pen);
                     --  (paths lie side by side, 2026-12-09: nor any of it another zone's ground.  With a path of its
                     --  own before its yard and the square's path beyond that, the leader of a cart backed in toward
                     --  the square stood a metre nearer its edge than before: on the square's own stair in the played
                     --  game, where a way of a cart's own was found from the place reckoned and none from the place
                     --  stood on, eight times in 41 days, each ending in a turn about on the spot.)
                     function Other_Zone (P : Vec3) return Boolean is
                       (Beside_On and then N_Zones > 0 and then Zone_On (P.X, P.Y) not in 0 | Z);
                  begin
                     while Ok and then U <= Cart_Back_M + 1.5 + 0.01 loop
                        declare
                           P  : constant Vec3 := C.P + D * U;
                           Zg : constant Integer := Cart_Ground (P.X, P.Y, At_Row, 2);
                        begin
                           if Zg < 0 or else In_Stable (P) or else In_Stable (P + Nd * 0.35) or else In_Stable (P - Nd * 0.35)
                             or else Other_Zone (P)
                           then
                              Ok := False;
                           else
                              At_Row := Zg;
                           end if;
                        end;
                        U := U + 0.25;
                     end loop;
                  end;
               else
                  for Step in 1 .. 8 loop                   --  (the horse's ground and its leader's, before the bed,
                     declare                                --  each point within two blocks of the last: the cart
                        P  : constant Vec3 := C.P + D * (1.0 + Float (Step) * 0.66);    --  may stand on a pillar
                        Zg : constant Integer := Cart_Ground (P.X, P.Y, At_Row, (if Step = 1 then 4 else 2));
                     begin                                  --  a stockpile's places were levelled round)
                        if Zg < 0 then
                           Ok := False;
                        else
                           At_Row := Zg;
                        end if;
                     end;
                  end loop;
               end if;
               --  (a stable built flat: and its leader can get to before its shafts, where it goes for the horse:
               --  past the edge of ground cut or raised, the land beside may lie a metre and more off it)
               if Ok and then (Draft > 0 or else Zones (Z).Flat) then
                  Ok := Castle.Nav."="
                    (Castle.Nav.Plan (M.Pos, On_Ground (C.P.X + D.X * (Cart_Back_M + 1.5), C.P.Y + D.Y * (Cart_Back_M + 1.5)),
                                      Within => Own_Region).Result, Castle.Nav.Found);
               end if;
               Way_L := (if Ok and then Haul_K > 0 and then Cart_Ways_On then Cart_Way_Long (D) else Float'Last);
               --  The shafts may fit even though a wheel meets the
               --  first riser. Try the diagonal exits as well before
               --  leaving this cart at home and hauling by hand.
               Ok := Ok and then (not Need_Route or else Way_L < Float'Last);
               if Ok and then To_Yard then
                  Count := Count + 1;
                  Hitches (Count) := D;
               end if;
               Any_Way := Any_Way or else Ok;
               if Ok and then D.X * S.A.X + D.Y * S.A.Y > 0.99 and then In_Line_Behind (C.P, S.P, S.A) then
                  if Behind_Of (C.P, S.P, S.A) < Best_L then
                     Best_L := Behind_Of (C.P, S.P, S.A);
                     Turn_To := D;
                  end if;
               elsif Ok and then Way_L < Float'Last then
                  --  (a stockhand's, Cart_Ways: the way whose way of a cart's own to its place is the shortest, before
                  --  any whose way is its leader's alone)
                  if Way_L < Best_L then
                     Best_L := Way_L;
                     Turn_To := D;
                  end if;
               elsif Ok then
                  declare
                     Lp : constant Vec3 := On_Ground (C.P.X + D.X * Cart_Back_M, C.P.Y + D.Y * Cart_Back_M);
                     R  : constant Castle.Nav.Route := Castle.Nav.Plan (Lp, S.P - S.A * 1.0, Within => Own_Region);
                     L  : Float;
                  begin
                     if Castle.Nav."=" (R.Result, Castle.Nav.Found) and then R.N >= 2 then
                        L := R.Pts (R.N).D;
                        --  (the point of it two metres on: behind its leader's back, it turns back)
                        for J in 2 .. R.N loop
                           if R.Pts (J).D >= 2.0 or else J = R.N then
                              if (R.Pts (J).P.X - Lp.X) * D.X + (R.Pts (J).P.Y - Lp.Y) * D.Y < 0.0 then
                                 L := L + 10.0;
                              end if;
                              exit;
                           end if;
                        end loop;
                        if Haul_K > 0 and then Cart_Ways_On then
                           L := L + 1000.0;         --  (Cart_Ways: after any with a way of a cart's own)
                        end if;
                        if L < Best_L then
                           Best_L := L;
                           Turn_To := D;
                        end if;
                     end if;
                  end;
               end if;
            end;
         end loop;
         if To_Yard and then Count > 1 then
            Check_Approach;
         end if;
      end;
      if not Any_Way and then (Need_Route or else Zones (Z).Flat) then
         Remember_Failure (M, Fail_Key, Seconds => Cart_Trip_Wait_S);
         return False;
      end if;
      --  before the horse, the way it faces; else round it, an eighth of a turn at a time
      for Step in 0 .. 7 loop
         declare
            Hr : Horse_Rec renames Horses (H);
            A  : constant Float := Hr.Turn + Float ((if Step mod 2 = 0 then Step / 2 else -(Step + 1) / 2))
                                             * Ada.Numerics.Pi / 4.0;
            F  : constant Vec3 := On_Ground (Hr.P.X + Cos (A) * Horse_Back_M, Hr.P.Y + Sin (A) * Horse_Back_M);
         begin
            if Route_To (M, F, 0.3) then
               if not Ready_To_Lead (I) then
                  return True;
               elsif Draft > 0 and then not Step_Tethers.Free_Rail (K, Draft) then
                  return False;
               end if;
               Trains (Slot) := (Leader => I, Horse => H, Cart => K, Leg => 21, Stand => S.P, Stand_X => S.Along_X, Stand_Slant => S.Slant,
                                 Stand_Turn => Arctan (S.A.Y, S.A.X), Home => Home, Out_P => Turn_To,
                                 Haul => (if Haul_K = 0 then 0 elsif Haul_Kind > 0 then Haul_Kind
                                          elsif Haul_Pile > 0 then 1 else 2), Pile => Haul_Pile, Site => Haul_Site,
                                 others => <>);
               Carts (K).Bound := True;              --  (nobody else's while it goes for it; the place held for it
               Carts (K).By := I;                    --  its place in the pen, where no stockpile's place lies)
               Carts (K).Goal_P := S.P;
               Carts (K).Goal_Turn := Carts (K).Turn;
               M.State := Leading;
               M.Goal := F;
               M.Spot := F + (0.0, 0.0, 0.8);
               return True;
            end if;
         end;
      end loop;
   end;
   Remember_Failure (M, Fail_Key, Seconds => Cart_Trip_Wait_S);
   return False;
end Go_Stable_Cart;
