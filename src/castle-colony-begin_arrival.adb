separate (Castle.Colony)
procedure Begin_Arrival is
   Pi    : constant := Ada.Numerics.Pi;
   --  Allow the mounted pair and the longer column a stretch of
   --  open road before the head of the party is already at the square.
   Approach : constant Float := Arrival_Dist +
     (if Full_Caravan and then Curing_On and then Arrival_Dist = Arrival_M then 24.0 else 0.0);
   Goals : array (1 .. Max_Members) of Vec3 := [others => (0.0, 0.0, 0.0)];
   Way   : Castle.Nav.Route;          --  the way in, from its start to the stake
   Try   : Castle.Nav.Route;
   Found : Boolean := False;
   Best_All  : Boolean := False;      --  the way kept is a cart's way all the way
   Best_Cart : Float := 0.0;          --  of it a cart can take, from its start (metres)
   Best_T    : Float := Float'Last;

   function Len (V : Vec3) return Float is (Sqrt (V.X * V.X + V.Y * V.Y));
   function Unit (V : Vec3) return Vec3 is
     (if Len (V) > 1.0E-6 then (V.X / Len (V), V.Y / Len (V), 0.0) else (1.0, 0.0, 0.0));
   function Total (R : Castle.Nav.Route) return Float is (R.Pts (R.N).D);

   --  The point S metres along route R from its start (its height the ground's where it is walked: the
   --  height of the point it has left, as a walker's is), and the way it runs there.
   function Along (R : Castle.Nav.Route; S : Float) return Vec3 is
   begin
      if S <= 0.0 then
         return R.Pts (1).P;
      end if;
      for K in 1 .. R.N - 1 loop
         if S <= R.Pts (K + 1).D then
            declare
               L : constant Float := R.Pts (K + 1).D - R.Pts (K).D;
               T : constant Float := (if L > 0.0 then (S - R.Pts (K).D) / L else 0.0);
               A : constant Vec3 := R.Pts (K).P;
               C : constant Vec3 := R.Pts (K + 1).P;
            begin
               return (A.X + (C.X - A.X) * T, A.Y + (C.Y - A.Y) * T, (if T >= 1.0 then C.Z else A.Z));
            end;
         end if;
      end loop;
      return R.Pts (R.N).P;
   end Along;
   function Way_Dir (R : Castle.Nav.Route; S : Float) return Vec3 is
     (Unit (Along (R, Float'Min (Total (R), S + 0.75)) - Along (R, Float'Max (0.0, S - 0.75))));

   --  A floor at (X, Y) within Within metres of height Z that can be walked on: its height, or -1.
   function Floor_Near (X, Y, Z, Within : Float) return Float is
      Fl : Castle.Nav.Floor_List;
      Fn : Natural;
      Best : Float := -1.0;
   begin
      Castle.Nav.Floors_At (Integer (Float'Floor (X * 2.0)), Integer (Float'Floor (Y * 2.0)), Fn, Fl);
      for F in 1 .. Fn loop
         declare
            H : constant Float := Float (Fl (F).Z) * 0.25;
         begin
            if Fl (F).Speed > 0.0 and then abs (H - Z) <= Within
              and then (Best < 0.0 or else abs (H - Z) < abs (Best - Z))
            then
               Best := H;
            end if;
         end;
      end loop;
      return Best;
   end Floor_Near;

   --  A cart's way (the spec, "The arrival"): no step up or down of more than a block from one
   --  point of the way to the next, and ground a wheel can go over Cart_Room_M to either side within
   --  half a metre of the way's height, every half metre (Cart_Ground: a trunk, a boulder or a bush
   --  there is in its way, a crown's leaves over it are not); as far as a cart is brought, Cart_Near_M
   --  from the stake (what stands at the stake itself, its post, is no cart's business).  How far from
   --  its start route R stays one (its length: all of it).
   function Cart_Way (R : Castle.Nav.Route) return Float is
      S : Float := 0.0;
      L : constant Float := Total (R);
   begin
      for K in 1 .. R.N - 1 loop
         if abs (R.Pts (K + 1).P.Z - R.Pts (K).P.Z) > 0.26
           and then Flat_Dist (R.Pts (K + 1).P, Stake_At) >= Cart_Near_M
         then
            return Float'Max (0.0, R.Pts (K + 1).D - 0.5);
         end if;
      end loop;
      while S <= L loop
         declare
            P : constant Vec3 := Along (R, S);
            D : constant Vec3 := Way_Dir (R, S);
            N : constant Vec3 := (-D.Y, D.X, 0.0);
         begin
            for Side in -1 .. 1 loop
               if Side /= 0 and then Flat_Dist (P, Stake_At) >= Cart_Near_M
                 and then Cart_Ground (P.X + N.X * Cart_Room_M * Float (Side), P.Y + N.Y * Cart_Room_M * Float (Side),
                                       B (P.Z) - 1, 2) < 0
               then
                  return Float'Max (0.0, S - 0.5);
               end if;
            end loop;
         end;
         S := S + 0.5;
      end loop;
      return L;
   end Cart_Way;

   --  The way in from Arrival_M off along Bearing (from the east, anticlockwise, radians): the ground
   --  followed out from the stake a metre at a time, keeping to its top; the start open ground with
   --  room over it and no water on it; a way found from there to the stake within the colony's own
   --  ground.
   function Way_From (Bearing : Float; R : out Castle.Nav.Route) return Boolean is
      Row : Integer := B (Stake_At.Z) - 1;
      X, Y : Float := 0.0;
   begin
      R.N := 0;
      R.Result := Castle.Nav.None;
      for Step in 1 .. Integer (Approach) loop
         X := Stake_At.X + Float (Step) * Cos (Bearing);
         Y := Stake_At.Y + Float (Step) * Sin (Bearing);
         Row := Top_By (B (X), B (Y), Row);
         if Row < 0 then
            return False;
         end if;
      end loop;
      if Mat (B (X), B (Y), Row + 1) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables then
         return False;
      end if;
      for Z in Row + 2 .. Row + Castle.Nav.Head_B loop
         if Class_Of (Mat (B (X), B (Y), Z)) = Solid then
            return False;
         end if;
      end loop;
      R := Castle.Nav.Plan ((X, Y, Float (Row + 1) * 0.25), Stake_At, Within => Own_Region);
      return Castle.Nav."=" (R.Result, Castle.Nav.Found) and then R.N >= 2
        and then Flat_Dist (R.Pts (1).P, (X, Y, 0.0)) < 2.0 and then Total (R) > 0.45 * Approach;
   end Way_From;

   --  Where a cart is to stand, and the line its leader walks it in along (the spec, "The arrival").
   type Stand_Plan is record
      Ok      : Boolean := False;
      P       : Vec3 := (0.0, 0.0, 0.0);
      Along_X : Boolean := True;
      A       : Vec3 := (1.0, 0.0, 0.0);      --  the way its shafts point, along the line
      Lined   : Boolean := False;            --  walked in along its own line (else along the way in)
   end record;
   Stands : array (1 .. Max_Carts) of Stand_Plan;

   function Behind_Of (S : Stand_Plan) return Vec3 is (S.P - S.A * (1.0 + 1.6));
   function Ahead_Of (S : Stand_Plan) return Vec3 is (S.P + S.A * Cart_Back_M);
   function Out_Of (S : Stand_Plan) return Vec3 is (S.P + S.A * (Cart_Back_M + 2.6));

   --  The line from behind the stand to where the horse is led out can be walked by a horse and its
   --  cart: ground every half metre within a block of the last, and Cart_Room_M to either side; and
   --  none of it within Apart metres of the other stand's line, if Other.
   function Line_Clear (S : Stand_Plan; Other : Stand_Plan; Apart : Float) return Boolean is
      From : constant Vec3 := Behind_Of (S);
      L    : constant Float := Len (Out_Of (S) - From);
      Row  : Integer := B (S.P.Z) - 1;
      N    : constant Vec3 := (-S.A.Y, S.A.X, 0.0);
      T    : Float := 0.0;
   begin
      while T <= L loop
         declare
            P  : constant Vec3 := From + S.A * T;
            Zg : constant Integer := Cart_Ground (P.X, P.Y, Row, 1);
         begin
            if Zg < 0
              or else Floor_Near (P.X, P.Y, Float (Zg + 1) * 0.25, 0.26) < 0.0       --  (and a horse walks there)
              or else Cart_Ground (P.X + N.X * Cart_Room_M, P.Y + N.Y * Cart_Room_M, Zg, 2) < 0
              or else Cart_Ground (P.X - N.X * Cart_Room_M, P.Y - N.Y * Cart_Room_M, Zg, 2) < 0
            then
               return False;
            end if;
            Row := Zg;
            if Other.Ok then
               declare
                  O0 : constant Vec3 := Behind_Of (Other);
                  OL : constant Float := Len (Out_Of (Other) - O0);
                  U  : constant Float := Float'Max (0.0, Float'Min (OL, (P.X - O0.X) * Other.A.X + (P.Y - O0.Y) * Other.A.Y));
               begin
                  if Len (P - (O0 + Other.A * U)) < Apart then
                     return False;
                  end if;
               end;
            end if;
         end;
         T := T + 0.5;
      end loop;
      return True;
   end Line_Clear;

   --  A stand at block corner (Cx, Cy) with its bed along X or Y: open ground (Place_Cart's), a way
   --  from where the first of the band stands at the founding to beside it (as Place_Cart asks), and
   --  a clear line in from behind it, its shafts pointing away from the way in where that line is
   --  clear, else the other way.
   function Try_Stand (Cx, Cy : Integer; Along_X : Boolean; In_Dir : Vec3; Other : Stand_Plan) return Stand_Plan is
      Row : Integer;
      S   : Stand_Plan;
   begin
      if not Stand_Fits (Cx, Cy, Along_X, Row) then
         return S;
      end if;
      S.P := (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (Row + 1) * 0.25);
      S.Along_X := Along_X;
      if Other.Ok and then Len (S.P - Other.P) < 2.4 then
         return (others => <>);
      end if;
      declare
         Off  : constant Float := Float (Cart_Wide_B) * 0.125 + 0.6;
         Side : constant Vec3 :=
           (if Along_X then (S.P.X, S.P.Y + (if Stake_At.Y >= S.P.Y then Off else -Off), S.P.Z)
            else (S.P.X + (if Stake_At.X >= S.P.X then Off else -Off), S.P.Y, S.P.Z));
      begin
         if not Castle.Nav."=" (Castle.Nav.Plan (Goals (1), Side, Within => Own_Region).Result, Castle.Nav.Found) then
            return (others => <>);
         end if;
      end;
      --  the shafts the way the band comes in, so that it is walked in straight on; or across that way,
      --  never back against it (its leader would turn back past its own horse and cart)
      declare
         Ax : constant Vec3 := (if Along_X then (1.0, 0.0, 0.0) else (0.0, 1.0, 0.0));
         Sg : constant Float := (if Ax.X * In_Dir.X + Ax.Y * In_Dir.Y < 0.0 then -1.0 else 1.0);
      begin
         for Way in 1 .. 2 loop
            S.A := Ax * (if Way = 1 then Sg else -Sg);
            if S.A.X * In_Dir.X + S.A.Y * In_Dir.Y >= -0.35 and then Line_Clear (S, Other, 2.0) then
               S.Ok := True;
               S.Lined := True;
               return S;
            end if;
         end loop;
      end;
      return (others => <>);
   end Try_Stand;

   --  The lord's cart's stand: where Place_Cart would stand it (out from the stake a metre at a time
   --  and round it from the north, its long side to the stake), with a clear line in.
   function Lord_Stand (In_Dir : Vec3) return Stand_Plan is
   begin
      for Ring in 0 .. Integer (Cart_Far_M - Cart_Near_M) loop
         for Step in 0 .. 11 loop
            declare
               R   : constant Float := Cart_Near_M + Float (Ring);
               A   : constant Float := Pi / 2.0 - Float (Step) * Pi / 6.0;
               Cx  : constant Integer := B (Stake_At.X + R * Cos (A));
               Cy  : constant Integer := B (Stake_At.Y + R * Sin (A));
               S   : constant Stand_Plan := Try_Stand (Cx, Cy, abs Sin (A) > 0.7, In_Dir, (others => <>));
            begin
               if S.Ok then
                  return S;
               end if;
            end;
         end loop;
      end loop;
      return (others => <>);
   end Lord_Stand;

   --  The kit cart's: beside the lord's, Kit_Apart_M further from the stake, or nearer it, or else
   --  wherever the same search finds one whose line keeps clear of the lord's cart's.
   function Kit_Stand (Lord : Stand_Plan; In_Dir : Vec3) return Stand_Plan is
   begin
      if Lord.Ok then
         declare
            N  : constant Vec3 := (-Lord.A.Y, Lord.A.X, 0.0);
            Sg : constant Float := (if N.X * (Lord.P.X - Stake_At.X) + N.Y * (Lord.P.Y - Stake_At.Y) >= 0.0 then 1.0 else -1.0);
         begin
            for Way in 1 .. 2 loop
               declare
                  P : constant Vec3 := Lord.P + N * (Kit_Apart_M * Sg * (if Way = 1 then 1.0 else -1.0));
                  S : Stand_Plan;
               begin
                  if Flat_Dist (P, Stake_At) >= Cart_Near_M then
                     S := Try_Stand (Integer (Float'Rounding (P.X * 4.0)), Integer (Float'Rounding (P.Y * 4.0)),
                                     Lord.Along_X, In_Dir, Lord);
                     --  (walked in the same way as the lord's cart, beside it)
                     if S.Ok and then S.A.X * Lord.A.X + S.A.Y * Lord.A.Y > 0.0 then
                        return S;
                     end if;
                  end if;
               end;
            end loop;
         end;
      end if;
      for Ring in 0 .. Integer (Cart_Far_M - Cart_Near_M) loop
         for Step in 0 .. 11 loop
            declare
               R  : constant Float := Cart_Near_M + Float (Ring);
               A  : constant Float := Pi / 2.0 - Float (Step) * Pi / 6.0;
               S  : constant Stand_Plan :=
                 Try_Stand (B (Stake_At.X + R * Cos (A)), B (Stake_At.Y + R * Sin (A)), abs Sin (A) > 0.7, In_Dir, Lord);
            begin
               if S.Ok and then (not Lord.Ok or else Line_Clear (Lord, S, 2.0)) then
                  return S;
               end if;
            end;
         end loop;
      end loop;
      return (others => <>);
   end Kit_Stand;

   --  Where a cart that cannot be brought to the stake stands: the last place before Until metres
   --  along the way in where its bed fits, no nearer its start than Least, its bed square to the
   --  grid along the way the way runs there (call 3 of 2026-11-22, by default).
   function Way_Stand (Until_M, Least : Float) return Stand_Plan is
      S : Float := Until_M;
      Row : Integer;
   begin
      while S >= Least loop
         declare
            P  : constant Vec3 := Along (Way, S);
            D  : constant Vec3 := Way_Dir (Way, S);
            Ax : constant Boolean := abs D.X >= abs D.Y;
            Cx : constant Integer := Integer (Float'Rounding (P.X * 4.0));
            Cy : constant Integer := Integer (Float'Rounding (P.Y * 4.0));
         begin
            if Bed_Fits (Cx, Cy, Ax, 0, B (P.Z) - 1, Row) then
               return (Ok => True, P => (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (Row + 1) * 0.25),
                       Along_X => Ax,
                       A => (if Ax then (if D.X >= 0.0 then (1.0, 0.0, 0.0) else (-1.0, 0.0, 0.0))
                             else (if D.Y >= 0.0 then (0.0, 1.0, 0.0) else (0.0, -1.0, 0.0))),
                       Lined => False);
            end if;
         end;
         S := S - 0.5;
      end loop;
      return (others => <>);
   end Way_Stand;

   --  Where else a cart may stand, as near Centre as there is ground its bed fits on (the tow's test,
   --  Bed_Fits, on ground nobody has marked): a metre at a time and round, ten at most, its bed along X
   --  or along Y, clear of the other cart's place; walked in to along its own line all the same, as
   --  straight as the way there lets it be.
   function Near_Stand (Centre : Vec3; In_Dir : Vec3; Other : Stand_Plan) return Stand_Plan is
      Row : Integer;
   begin
      for Ring in 0 .. 10 loop
         for Step in 0 .. (if Ring = 0 then 0 else 11) loop
            for Along_X in reverse Boolean loop
               declare
                  A  : constant Float := Pi / 2.0 - Float (Step) * Pi / 6.0;
                  Cx : constant Integer := Integer (Float'Rounding ((Centre.X + Float (Ring) * Cos (A)) * 4.0));
                  Cy : constant Integer := Integer (Float'Rounding ((Centre.Y + Float (Ring) * Sin (A)) * 4.0));
                  P  : constant Vec3 := (Float (Cx) * 0.25, Float (Cy) * 0.25, Centre.Z);
               begin
                  if (not Other.Ok or else Len (P - Other.P) >= 2.4)
                    and then Flat_Dist (P, Stake_At) >= Cart_Near_M
                    and then Bed_Fits (Cx, Cy, Along_X, 0, B (Centre.Z) - 1, Row)
                  then
                     declare
                        Ax : constant Vec3 := (if Along_X then (1.0, 0.0, 0.0) else (0.0, 1.0, 0.0));
                        Sg : constant Float := (if Ax.X * In_Dir.X + Ax.Y * In_Dir.Y < 0.0 then -1.0 else 1.0);
                     begin
                        return (Ok => True, P => (P.X, P.Y, Float (Row + 1) * 0.25), Along_X => Along_X,
                                A => Ax * Sg, Lined => True);
                     end;
                  end if;
               end;
            end loop;
         end loop;
      end loop;
      return (others => <>);
   end Near_Stand;

   --  Each of the band where it starts: S metres along the way in, Side metres to its right if there
   --  is ground there near the way's height.
   function Start_At (S, Side : Float) return Vec3 is
      P : constant Vec3 := Along (Way, S);
      D : constant Vec3 := Way_Dir (Way, S);
      Q : constant Vec3 := (P.X + D.Y * Side, P.Y - D.X * Side, P.Z);
      Z : constant Float := (if Side /= 0.0 then Floor_Near (Q.X, Q.Y, P.Z, 0.3) else -1.0);
   begin
      return (if Z >= 0.0 then (Q.X, Q.Y, Z) else P);
   end Start_At;

   Lead : array (1 .. Max_Carts) of Natural := [others => 0];   --  who leads each cart in
   Extended : constant Boolean := Full_Caravan and then Curing_On;
   Teams : constant Positive := (if Extended then Castle.Caravan.Choose (Starting_Loads)'Length else 2);
   Lead_At : constant array (1 .. Max_Carts) of Float :=
     (if Extended then [21.8, 14.5, 7.2] else [14.5, 7.2, 0.0]);

   Head_Of_Column : Float := 0.0;
   function Away_From_Teams (P : Vec3) return Boolean is
   begin
      if Zone_Of_Block (B (P.X), B (P.Y)) /= 0 or else Near_Path (P.X, P.Y, 1.75) then
         return False;
      end if;
      for T of Trains loop
         if T.Leader > 0 then
            declare
               R : Castle.Nav.Route renames Band (T.Leader).Route;
            begin
               if Seg_Dist (P, (A => T.Behind, B => T.Out_P, others => <>)) < 3.2 then
                  return False;
               end if;
               for J in 2 .. R.N loop
                  if Seg_Dist (P, (A => R.Pts (J - 1).P, B => R.Pts (J).P, others => <>)) < 3.2 then
                     return False;
                  end if;
               end loop;
            end;
         end if;
      end loop;
      return True;
   end Away_From_Teams;

   --  A route tests a walker at half-metre intervals. A mount needs
   --  the space between those samples too, including the landing on
   --  its left. Check the quarter-metre columns up to the rider's head.
   function Landing_Clear (P : Vec3) return Boolean is
      Z : constant Integer := B (P.Z);
   begin
      for X in B (P.X - 1.35) .. B (P.X + 1.35) loop
         for Y in B (P.Y - 1.35) .. B (P.Y + 1.35) loop
            if (for some H in Z + 1 .. Z + 10 => Class_Of (Mat (X, Y, H)) = Solid) then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Landing_Clear;

   --  Stop off the line of the carts. Use a dry shoulder with room
   --  for a horse and a way for its rider to walk back to camp.
   procedure Ride_In (I, K : Positive; S : Float) is
      M : Member renames Band (I);
      Hr : Horse_Rec renames Horses (K);
      Side : constant Float := (if M.Role = Lord then 1.0 else -1.0);
      Place : constant Float := Float'Min (S, Way_Long - (if M.Role = Lord then 14.0 else 17.5));
      Dir : constant Vec3 := Way_Dir (Way, Place);

      --  Walk stops at the last point of the accepted route. Even a
      --  level verge may have a berry bush in that particular column.
      --  The rider could walk away, leaving the horse unable to take
      --  its first step towards a tether.
      function Can_Lead_Away return Boolean is
         Stop : constant Vec3 := (if M.Route.N >= 2 then M.Route.Pts (M.Route.N).P else M.Pos);
      begin
         return Step_Tethers.Floor_At (Stop, Stop.Z) >= 0.0;
      end Can_Lead_Away;
   begin
      M.Pos := Along (Way, Place);
      Hr := (Here => True, Coat => (if M.Role = Lord then 3 else 1), Rider => I, P => M.Pos,
             Turn => Arctan (Dir.Y, Dir.X), Goal => Goals (I), others => <>);
      M.Work := 0.0;
      --  Look down to the actual bank. Start_At is for two walkers
      --  abreast and retreats to the road when their levels differ.
      --  Even on the opposite bank reserve the other rider's place.
      for Pass in 1 .. 2 loop
         for Step in 0 .. 111 loop
            declare
               Off : constant Float := Way_Long - 10.0 - Float (Step / 8);
               C : constant Vec3 := Along (Way, Off);
               D : constant Vec3 := Way_Dir (Way, Off);
               Width : constant Float := (3.5 + 0.75 * Float (Step mod 8)) * Side * (if Pass = 1 then 1.0 else -1.0);
               P : Vec3 := C + Vec3'(D.Y, -D.X, 0.0) * Width;
            begin
               P.Z := Floor_Near (P.X, P.Y, C.Z, 2.0);
               if P.Z >= 0.0 and then Flat_Dist (P, Stake_At) >= 9.0
                 and then Away_From_Teams (P)
                 and then (for all J in Max_Carts + 1 .. K - 1 =>
                             Horses (J).Rider = 0 or else Flat_Dist (Band (Horses (J).Rider).Goal, P) >= 3.0)
                 and then (for all J in 0 .. 7 =>
                             Floor_Near (P.X + Cos (Float (J) * Pi / 4.0), P.Y + Sin (Float (J) * Pi / 4.0),
                                         P.Z, 0.26) >= 0.0)
                 and then Landing_Clear (P)
                 and then Castle.Nav."=" (Castle.Nav.Plan (P, Goals (I)).Result, Castle.Nav.Found)
                 and then Route_To (M, P)
                 and then Can_Lead_Away
               then
                  return;
               end if;
            end;
         end loop;
      end loop;
      M.Route.N := 0;
      M.Goal := M.Pos;
   end Ride_In;
begin
   Band_Placed := True;
   for I in 1 .. N_Members loop
      Goals (I) := Band (I).Pos;           --  where Place_Stake put each: its place at the founding
   end loop;

   --  the way in: of the sixteen bearings, a cart's way all the way first, then the way a cart can
   --  take furthest, then the quickest
   for Dir in 0 .. 15 loop
      if Way_From (Pi / 2.0 - Float (Dir) * Pi / 8.0, Try) then
         declare
            C   : constant Float := Cart_Way (Try);
            All_Of : constant Boolean := C >= Total (Try) - 0.01;
            T   : constant Float := Try.Pts (Try.N).T;
         begin
            if not Found
              or else (All_Of and then not Best_All)
              or else (All_Of = Best_All and then not All_Of and then C > Best_Cart + 0.01)
              or else (All_Of = Best_All and then (All_Of or else abs (C - Best_Cart) <= 0.01) and then T < Best_T)
            then
               Found := True;
               Way := Try;
               Best_All := All_Of;
               Best_Cart := C;
               Best_T := T;
               Way_Bearing := Dir;
            end if;
         end;
      end if;
   end loop;
   if not Found then
      --  (none: the band is where the stake was raised, as before)
      Way_Bearing := -1;
      if Curing_On then
         Place_Cart;
      end if;
      return;
   end if;
   Way_Long := Total (Way);
   Way_Cart_M := Best_Cart;

   --  the carts' stands
   if Curing_On then
      declare
         --  (the way the band is going as it comes in: the way in's last metres)
         In_Dir : constant Vec3 := Way_Dir (Way, Float'Max (0.0, Way_Long - 6.0));
      begin
         --  In order, for each: by the stake along its own line (a cart's way all the way in), the
         --  lord's cart where Place_Cart stands it and the kit cart beside it; near the way's end, where
         --  the tow's test finds its bed a place (a cart's way all the way); the last place on the way in
         --  its bed fits, as far as a cart can go along it (behind the lord's cart for the kit cart, the
         --  lord's standing on it); near the furthest a cart can go.  None of those: where it starts.
         declare
            Reach : constant Float := Best_Cart - Cart_Back_M - 3.0;       --  (the furthest a cart's middle goes)
            --  how far along the way a place is: the nearest point of the way to it
            function Along_Of (P : Vec3) return Float is
               S1 : Float := 0.0;
            begin
               for K in 0 .. Integer (Way_Long * 2.0) loop
                  if Flat_Dist (Along (Way, Float (K) * 0.5), P) < Flat_Dist (Along (Way, S1), P) then
                     S1 := Float (K) * 0.5;
                  end if;
               end loop;
               return S1;
            end Along_Of;
            procedure Try (K : Positive; S : Stand_Plan; Kind : Stand_Kind) is
            begin
               if not Stands (K).Ok and then S.Ok then
                  Stands (K) := S;
                  Carts_Stood (K) := Kind;
               end if;
            end Try;
         begin
            if Best_All then
               Try (1, Lord_Stand (In_Dir), By_Stake);
               Try (1, Near_Stand (Along (Way, Way_Long - 3.0), In_Dir, (others => <>)), Near_Way_End);
            end if;
            Try (1, Way_Stand (Reach, Lead_At (1) + 1.0), On_The_Way);
            Try (1, Near_Stand (Along (Way, Float'Max (0.0, Reach)), In_Dir, (others => <>)), Near_Way_End);
            if Best_All then
               Try (2, Kit_Stand (Stands (1), In_Dir), By_Stake);
               Try (2, Near_Stand ((if Stands (1).Ok then Stands (1).P else Along (Way, Way_Long - 3.0)),
                                   In_Dir, Stands (1)),
                    Near_Way_End);
            end if;
            if Stands (1).Ok and then not Stands (1).Lined then
               Try (2, Way_Stand (Along_Of (Stands (1).P) - 6.5, Lead_At (2) + 1.0), On_The_Way);
            else
               Try (2, Way_Stand (Reach, Lead_At (2) + 1.0), On_The_Way);
            end if;
            Try (2, Near_Stand ((if Stands (1).Ok then Stands (1).P else Along (Way, Float'Max (0.0, Reach))),
                                In_Dir, Stands (1)),
                 Near_Way_End);
            if Extended then
               --  Outboard of the kit cart, with its own approach and
               --  space to lead the horse out. On bad ground stop short.
               if Best_All and then Stands (2).Ok then
                  declare
                     S : constant Stand_Plan := Kit_Stand (Stands (2), In_Dir);
                  begin
                     if S.Ok and then Line_Clear (S, Stands (1), 2.5) then
                        Try (3, S, By_Stake);
                     end if;
                  end;
               end if;
               if not Stands (3).Ok then
                  declare
                     Stop : Float := Reach;
                  begin
                     for J in 1 .. 2 loop
                        if Stands (J).Ok then
                           Stop := Float'Min (Stop, Along_Of (Stands (J).P) - 7.0);
                        end if;
                     end loop;
                     Try (3, Way_Stand (Stop, Lead_At (3) + 1.0), On_The_Way);
                  end;
               end if;
            end if;
         end;
      end;
      --  One able adult takes each team. The last two members ride.
      for I in 1 .. N_Members loop
         if not Band (I).Elder and then not Band (I).Child then
            for K in 1 .. Teams loop
               if Lead (K) = 0 then
                  Lead (K) := I;
                  exit;
               end if;
            end loop;
         end if;
      end loop;
   end if;

   --  the band on the way in: the leaders where their carts are behind them, the rest ahead
   declare
      Next : Float := Lead_At (1) + 1.5;
      Side : Float := 0.7;
   begin
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
            K : constant Natural := (if Curing_On and then I = Lead (1) then 1
                                     elsif Curing_On and then I = Lead (2) then 2
                                     elsif Extended and then I = Lead (3) then 3 else 0);
            Rides : constant Boolean := Extended and then M.Role in Lord | Priest;
         begin
            M.Goal := Goals (I);
            M.Route.N := 0;
            if K > 0 then
               M.Pos := Along (Way, Lead_At (K));
            elsif Rides then
               Head_Of_Column := Next;
            else
               M.Pos := Start_At (Next, Side);
               Next := Next + 0.8;
               Side := -Side;
            end if;
            M.Prev := M.Pos;
            M.State := Arriving;
            if K = 0 and then not Rides and then not Route_To (M, Goals (I)) then   --  (Goals is not M's: no overlap)
               M.Pos := Goals (I);                   --  (no way from there: it is at its place at once)
               M.Prev := M.Pos;
               M.State := Idle;
            end if;
         end;
      end loop;
   end;

   --  the carts and their horses, each behind its leader
   if Curing_On then
      N_Carts := Teams;
      if Extended and then Teams >= 2 and then Rack_Delivery_On then
         Rack_Move := RD.Pack (Kit_On_Rack, (Proposed_Rack, Proposed_Across));
      end if;
      N_Horses := Teams + (if Extended then 2 else 0);
      declare
         First : constant Natural := Natural (Castle.Hash.Mix (Band_Seed + 71) mod 4);
         Second : constant Natural := (First + 1 + Natural (Castle.Hash.Mix (Band_Seed + 72) mod 3)) mod 4;
      begin
         for K in 1 .. N_Carts loop
            declare
               T : Train_Rec renames Trains (K);
               C : Cart_Rec renames Carts (K);
               S : constant Float := Lead_At (K);
            begin
               T := (others => <>);
               --  the way it has come: the way in up to where its leader stands, a crumb every Crumb_M
               for J in reverse 1 .. Crumb_Most loop
                  declare
                     At_S : constant Float := S - Float (J) * Crumb_M;
                  begin
                     if At_S >= -6.0 then
                        T.N := T.N + 1;
                        T.Crumbs (T.N) :=
                          (if At_S >= 0.0 then Along (Way, At_S)
                           else Way.Pts (1).P + Way_Dir (Way, 0.0) * At_S);   --  (before its start: on the same line)
                     end if;
                  end;
               end loop;
               Horses (K) := (Here => True, P => (0.0, 0.0, 0.0), Turn => 0.0,
                              Coat => (if K = 1 then First elsif K = 2 then Second else (Second + 1) mod 4),
                              Cart => K, others => <>);
               C.Set := False;
               C.Towed := True;
               C.Bound := False;
               C.Salt := (if K = 1 then Cart_Salt_N else 0);
               C.From := Along (Way, Float'Max (0.0, S - Cart_Back_M));
               C.P := C.From;
               C.X := True;
               if Lead (K) = 0 or else not Stands (K).Ok then
                  Carts_Stood (K) := Where_It_Started;
                  --  (nobody to lead it, or no place for it by the stake or on the way in nearer than where it
                  --  starts: it stands at once where it starts, as near as it gets, its horse before it, and
                  --  whoever was to lead it walks in)
                  C.Towed := False;
                  C.By := 0;
                  Set_Cart_Down (C.P, K);
                  Horses (K).Cart := 0;
                  Horses (K).P := Along (Way, S);
                  Horses (K).Turn := Arctan (Way_Dir (Way, S).Y, Way_Dir (Way, S).X);
                  if Lead (K) > 0 then
                     declare
                        M : Member renames Band (Lead (K));
                     begin
                        M.State := Arriving;
                        M.Goal := Goals (Lead (K));
                        if not Route_To (M, Goals (Lead (K))) then
                           M.Pos := Goals (Lead (K));
                           M.Prev := M.Pos;
                           M.State := Idle;
                        end if;
                     end;
                  end if;
               else
                  declare
                     M : Member renames Band (Lead (K));
                  begin
                     C.By := Lead (K);
                     T.Leader := Lead (K);
                     T.Horse := K;
                     T.Cart := K;
                     T.Home := Goals (Lead (K));
                     T.Stand := Stands (K).P;
                     T.Stand_X := Stands (K).Along_X;
                     T.Stand_Turn := Arctan (Stands (K).A.Y, Stands (K).A.X);
                     T.Behind := Behind_Of (Stands (K));
                     T.Ahead := Ahead_Of (Stands (K));
                     T.Out_P := Out_Of (Stands (K));
                     T.Leg := (if Stands (K).Lined then 1 else 2);
                     C.From := Stands (K).P;               --  (with nowhere else where it is set down: there)
                     M.State := Leading;
                     M.Goal := (if T.Leg = 1 then T.Behind else T.Ahead);
                     if not Route_To (M, (if T.Leg = 1 then T.Behind else T.Ahead)) then
                        --  (no way to its stand: set down where it starts, the leader on to its place)
                        T.Leader := 0;
                        C.Towed := False;
                        C.By := 0;
                        Set_Cart_Down (C.P, K);
                        Horses (K).Cart := 0;
                        Horses (K).P := Along (Way, S);
                        Horses (K).Turn := Arctan (Way_Dir (Way, S).Y, Way_Dir (Way, S).X);
                        M.State := Arriving;
                        M.Goal := Goals (Lead (K));
                        if not Route_To (M, Goals (Lead (K))) then
                           M.Pos := M.Goal;
                           M.Prev := M.Pos;
                           M.State := Idle;
                        end if;
                     end if;
                  end;
               end if;
            end;
         end loop;
      end;
      --  Plan the riders last. A team's actual route to its stand
      --  can leave the shared trail many metres before the square.
      if Extended then
         for I in 1 .. N_Members loop
            if Band (I).Role in Priest | Lord then
               Ride_In (I, (if Band (I).Role = Lord then Max_Horses else Max_Horses - 1),
                        Head_Of_Column + (if Band (I).Role = Lord then 6.2 else 2.7));
               Band (I).Prev := Band (I).Pos;
            end if;
         end loop;
      end if;
      Step_Trains;                                  --  (each horse and cart where its leader's way puts it)
   end if;
end Begin_Arrival;
