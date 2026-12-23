separate (Castle.Colony)
package body Early_Hauls is
   function Open_Site (H : Natural) return Boolean is
     (H in 1 .. N_Houses and then Houses (H).F.Kind = CB.Hovel
      and then not Houses (H).Built and then not Houses (H).Raze and then Houses (H).Pad_Done);

   function Open_Pile (Z : Natural) return Boolean is
     (Z in 1 .. N_Zones and then Zones (Z).Kind = Stockpile_Zone and then Zones (Z).Placed
      and then Zones (Z).Purpose = Lumber_Yard and then not Zones (Z).Leaving);

   function Timber (C, Z : Positive) return Boolean is
     (Cells (C).Zone = Z and then Cells (C).Kind = Wood and then Cells (C).Made
      and then not Cells (C).Closed and then not Under_Cart (C) and then not Seeds.Kept (Cells (C))
      and then not In_Its_Granary (Cells (C)));

   function For_Pickup (T : Train_Rec; Cl : Positive) return Boolean is
     (Open_Site (T.Site) and then Open_Pile (T.Pile)
      and then Reserved (Loan.Logs, Cl) > 0 and then Timber (Cl, T.Pile) and then Loose_Timber.Room_For_Drop
      and then Cells (Cl).Count >= Cells (Cl).Outgoing and then Cells (Cl).Outgoing > 0
      and then Houses (T.Site).Takes (Wood) > Houses (T.Site).Got (Wood) + Carts (T.Cart).Load (Wood));

   --  Release one log as it changes hands, or all the unused ones.
   procedure Release_Logs (Cl : Natural := 0) is
   begin
      for C of Loan.Logs loop
         if C > 0 and then (Cl = 0 or else C = Cl) then
            Cells (C).Outgoing := Cells (C).Outgoing - 1;
            C := 0;
            exit when Cl > 0;
         end if;
      end loop;
   end Release_Logs;

   procedure Finish is
   begin
      Release_Logs;
      Loan := (others => <>);
   end Finish;

   --  If the hand dies, keep the team in the shafts. A replacement
   --  walks up to the head, without moving the horse or its cargo.
   procedure Leave_Team is
      T : Train_Rec renames Trains (Loan.Slot);
      C : Cart_Rec renames Carts (Loan.Cart);
   begin
      Release_Logs;
      Loan.Head := (if T.Leg in 33 | 36 | 53 | 54 then T.Ahead else Band (T.Leader).Pos);
      --  The bed can be partway round a bend. A straight line to
      --  the halter would shift both horse and bed on the first step.
      Loan.N := T.N;
      Loan.Crumbs := T.Crumbs;
      Loan.Slot := 0;
      C.By := 0;
      T := (others => <>);
      if C.Towed then
         --  Give the team a full stop before another hand takes it.
         Retry_Early := Tick_N + Tick_Hz;
      else
         C.Turn := Loan.Turn;
         C.Bound := False;
         Finish;
      end if;
   end Leave_Team;

   function Rejoin (I : Positive) return Boolean is
      M : Member renames Band (I);
      C : Cart_Rec renames Carts (Loan.Cart);
      D : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
   begin
      for J in Trains'Range loop
         if Trains (J).Leader = 0 then
            if not Route_To (M, Loan.Head, Avoid => (C.P + D * 1.05, D, 2.40, 0.90)) then
               Retry_Early := Tick_N + Tick_Hz;
               return False;
            elsif not Ready_To_Lead (I) then
               return True;
            end if;
            Loan.Slot := J;
            C.By := I;
            Trains (J) := (Leader => I, Horse => Loan.Cart, Cart => Loan.Cart, Leg => 54, Haul => 2,
                           Home => Loan.Post, Ahead => Loan.Head, Stand => Loan.Berth,
                           N => Loan.N, Crumbs => Loan.Crumbs, others => <>);
            M.State := Leading;
            M.Goal := Loan.Head;
            return True;
         end if;
      end loop;
      return False;
   end Rejoin;

   --  Restore reservations after the members' ordinary claims.
   --  A job change can leave the handler in a different trade, but
   --  it must still be the one hand on this horse and this bed.
   procedure Restore is
      K : constant Positive := Loan.Cart;
      C : Cart_Rec renames Carts (K);
      H : Horse_Rec renames Horses (K);
      function In_World (P : Vec3) return Boolean is
        (F32_Bits (P.X) <= F32_Bits (Float (Size_M)) and then F32_Bits (P.Y) <= F32_Bits (Float (Size_M))
         and then F32_Bits (P.Z) <= F32_Bits (Float (Height_M)) and then P.Z > 0.0);
   begin
      if not H.Here or else H.Rider /= 0 or else H.Night /= 0 or else H.Rail /= 0
        or else not In_World (Loan.Berth) or else not In_World (Loan.Post)
        or else not In_World (C.P) or else not In_World (H.P)
        or else Flat_Dist (Loan.Berth, Loan.Post) not in 1.0 .. 4.0
        or else abs (Loan.Berth.Z - Loan.Post.Z) > 0.5
        or else (if C.Set then Loan.Berth /= C.P else Loan.Berth /= C.From)
        or else (K = 1 and then Stores_Aboard) or else Opening_Cart_Busy (K)
        or else (K = Baggage_Cart and then Packs_Aboard)
        or else C.Loads > Cart_Loads_Now or else C.Loads /= C.Load (Wood) or else C.Stew /= 0
        or else (for some Kind in Item_Kind => Kind /= Wood and then C.Load (Kind) /= 0)
        or else (for some J in Trains'Range => J /= Loan.Slot and then Trains (J).Leader > 0
                 and then (Trains (J).Horse = K or else Trains (J).Cart = K or else Trains (J).Leader = C.By))
      then
         raise Bad_Save;
      end if;
      if Loan.Slot = 0 then
         if not C.Towed or else not C.Bound or else C.Set or else C.By /= 0 or else H.Cart /= K
           or else not In_World (Loan.Head) or else Flat_Dist (Loan.Head, C.P) > Cart_Back_M + 0.5
           or else Loan.N = 0 or else Flat_Dist (Loan.Head, Loan.Crumbs (Loan.N)) > 0.5
         then
            raise Bad_Save;
         end if;
         return;
      end if;
      declare
         T : Train_Rec renames Trains (Loan.Slot);
         In_Shafts : constant Boolean := T.Leg not in 21 .. 24 | 27 .. 28;
      begin
         if T.Leader not in 1 .. N_Members or else not Can_Work (T.Leader)
           or else Band (T.Leader).State /= Leading or else T.Horse /= K
           or else T.Site > N_Houses or else T.Pile > N_Zones
           or else (T.Site > 0 and then Houses (T.Site).F.Kind /= CB.Hovel)
           or else (T.Pile > 0 and then Zones (T.Pile).Kind /= Stockpile_Zone
                    and then not (T.Haul = 2 and then T.Pile = Camp_Zone_N and then Zones (T.Pile).Kind = Camp_Zone))
           or else (case T.Leg is
                      when 21 .. 24 | 31 .. 32 => T.Haul /= 3 or else T.Pile = 0,
                      when 33 => T.Haul not in 2 | 3 or else T.Phase > 5,
                      when 34 .. 36 => T.Haul not in 2 | 4 or else T.Phase > 5,
                      when 25 .. 28 => T.Haul /= 0 or else C.Loads > 0,
                      when 53 => T.Site /= 0 or else T.Haul not in 0 | 2 .. 4 or else Reserved (Loan.Logs) > 0,
                      when 54 => T.Haul /= 2 or else T.Site /= 0 or else not In_World (T.Ahead),
                      when others => True)
           or else (if T.Leg in 27 .. 28 then T.Cart /= 0 or else C.By /= 0 or else C.Bound
                    else T.Cart /= K or else C.By /= T.Leader or else not C.Bound)
           or else C.Towed /= In_Shafts or else C.Set = In_Shafts or else H.Cart /= (if In_Shafts then K else 0)
           or else (In_Shafts and then (T.N = 0 or else (for some J in 1 .. T.N => not In_World (T.Crumbs (J)))))
           or else (T.Leg in 33 | 36 and then (T.Phase in 3 .. 4) /= (Band (T.Leader).Carried = 1))
           or else (T.Leg in 21 .. 24 | 31 .. 32 and then C.Loads > 0)
           or else (Band (T.Leader).Carried > 0 and then
                    (Band (T.Leader).Carried /= 1 or else Band (T.Leader).Carry /= Wood
                     or else T.Leg not in 33 | 36 | 53 or else not Loose_Timber.Room_For_Drop))
           or else C.Loads + Band (T.Leader).Carried + Reserved (Loan.Logs) > Cart_Loads_Now
           or else (T.Haul not in 3 | 4 and then T.Site > 0)
           or else (T.Haul /= 3 and then Reserved (Loan.Logs) /= 0)
         then
            raise Bad_Save;
         end if;
         for Cl of Loan.Logs loop
            if Cl /= 0 then
               if Cl > N_Cells or else T.Pile = 0 or else Cells (Cl).Zone /= T.Pile
                 or else Cells (Cl).Kind /= Wood or else Cells (Cl).Count <= Cells (Cl).Outgoing
               then
                  raise Bad_Save;
               end if;
               Cells (Cl).Outgoing := Cells (Cl).Outgoing + 1;
            end if;
         end loop;
      end;
   end Restore;

   procedure Obstructions (Draft : Positive; Block : not null access procedure (P : Vec3; Radius : Float)) is
   begin
      if Camp_Built then
         Block (Camp_At, 0.65);
      end if;
      for Z of Zones (1 .. N_Zones) loop
         if Z.Fire.Built then
            Block (Z.Fire.Spot, 0.53);
         end if;
      end loop;
      for Cl of Cells (1 .. N_Cells) loop
         if Cl.Count > 0 or else Cl.Incoming > 0 or else (Cl.Made and then Cl.Fit in Shelf | Meat_Barrel | Water_Barrel) then
            Block (Cl.Centre, 0.5 * (abs Cos (Cl.Turn) + abs Sin (Cl.Turn)));
         end if;
      end loop;
      for J in 1 .. N_Horses loop
         if J /= Draft and then Horses (J).Here then
            Block (Horses (J).P, Horse_Half_L_M);
            if Horses (J).Rail > 0 or else Horses (J).Stepping_Aside then
               Block (Horses (J).Stand, Horse_Half_L_M);
            end if;
         end if;
      end loop;
      for J in 1 .. N_Carts loop
         if J /= Draft and then (Carts (J).Set or else Carts (J).Towed) then
            declare
               C : Cart_Rec renames Carts (J);
               Bar : constant Vec3 := Shaft_End (C.P, C.Turn);
            begin
               Block (C.P, Bed_Half_L_M);
               Block ((C.P + Bar) * 0.5, 0.55);
               Block (Bar, 0.55);
            end;
         end if;
      end loop;
      for K in Pitch_Number loop
         if Outer_Pitches (K).Z > 0.0 then
            declare
               Tent : constant Tent_View := Pitch (K);
            begin
               for J in 1 .. Tent.Places loop
                  Block (Tent.Centre + Tent.Across * ((Float (J) - 0.5 * Float (Tent.Places + 1)) * Tent_Spacing),
                         Tent_Depth / 2.0 + Castle.Canvas.Guy_X);
               end loop;
            end;
         end if;
      end loop;
   end Obstructions;

   --  A door reachable in one direction can be a trap. Work back
   --  along the real tow route, one team length at a time. Keep a
   --  stop only if there is room to head home and a walk to the door.
   function Find_Stop (P, A : Vec3; Site : Positive; Trip : Early_Trip;
                       R : in out Castle.Nav.Route; Home_M : out Float) return Boolean is
      Door, Along : Vec3;
      Home : constant Vec3 := (Cos (Trip.Turn), Sin (Trip.Turn), 0.0);
      Back : Castle.Nav.Route;
      Ok : Boolean;
      Next : Float := Float'Last;
      Behind : constant Positive := Positive (Horse_Back_M / Way_Step_M);
      Tries : Natural := 0;
   begin
      Home_M := 0.0;
      House_Stand (Site, Door, Along);
      Cart_Way (P, A, Door, (0.0, 0.0, 0.0), R, Ok, Last_On_Foot => True, Camp_Team => Trip.Cart);
      if not Ok then
         return False;
      end if;
      for J in reverse Behind + 1 .. R.N loop
         exit when Tries >= 4 or else R.Pts (J).D <= Cart_Back_M + Bed_Half_L_M;
         if R.Pts (J).D <= Next then
            declare
               Q : constant Vec3 := R.Pts (J).P;
               D : Vec3 := Q - R.Pts (J - Behind).P;
            begin
               D.Z := 0.0;
               Next := R.Pts (J).D - (if Tries = 0 then Cart_Back_M + 2.0 * Way_Turn_R_M else 3.0 * Way_Step_M);
               if abs D.X + abs D.Y > 0.01
                 and then Flat_Dist (Q, Door) < Float'Min (Door_Walk_M, Flat_Dist (P, Door) - Cart_Back_M - Bed_Half_L_M)
                 and then not Stand_Held (Q, Loan.Slot)
               then
                  Tries := Tries + 1;
                  Cart_Way (Q, Normalize (D), Trip.Berth - Home * 2.25, Home, Back, Ok, Camp_Team => Trip.Cart);
                  if Ok and then Castle.Nav."=" (Castle.Nav.Plan (Q, House_Drop (Site), Budget => 2_000, Within => Own_Region).Result,
                                                 Castle.Nav.Found)
                  then
                     R.N := J;
                     --  Leg 25 stops behind the berth. In leg 26 the
                     --  head pulls on until the bed itself is home.
                     Home_M := Castle.Nav.Length (Back)
                       + Flat_Dist (Back.Pts (Back.N).P, Trip.Berth + Home * Cart_Back_M);
                     return True;
                  end if;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Find_Stop;

   --  The job is already under way. Only access matters on a replan.
   function To_Site (P, A : Vec3; Site : Positive; Trip : Early_Trip; R : in out Castle.Nav.Route) return Boolean is
      Home_M : Float;
   begin
      return Find_Stop (P, A, Site, Trip, R, Home_M);
   end To_Site;

   --  The route belongs to the leader. The bed follows the same trail
   --  through bends, one team length back. Find it on the last few steps.
   function Parked_Bed (R : Castle.Nav.Route) return Vec3 is
      D : constant Float := Castle.Nav.Length (R) - Cart_Back_M;
   begin
      for J in reverse 1 .. R.N - 1 loop
         if R.Pts (J).D <= D then
            return R.Pts (J).P + (R.Pts (J + 1).P - R.Pts (J).P)
              * ((D - R.Pts (J).D) / (R.Pts (J + 1).D - R.Pts (J).D));
         end if;
      end loop;
      return R.Pts (1).P;
   end Parked_Bed;

   --  One log per walk. Start and finish at the halter on each stop.
   --  Use stack centres and the bed as estimates of the hand positions.
   function Handling_M (Trip : Early_Trip; N : Positive; Pickup, Door : Vec3; R : Castle.Nav.Route) return Float is
      Start : constant Vec3 := R.Pts (1).P;
      Stop  : constant Vec3 := R.Pts (R.N).P;
      Bed   : constant Vec3 := Parked_Bed (R);
      Nearest : Float := Float'Last;
      First : Float := 0.0;
      Load  : Float := Flat_Dist (Pickup, Start);
   begin
      for Cl of Trip.Logs (1 .. N) loop
         declare
            P : Vec3 renames Cells (Cl).Centre;
            From_Bed  : constant Float := Flat_Dist (Pickup, P);
            From_Head : constant Float := Flat_Dist (Start, P);
         begin
            Load := Load + 2.0 * From_Bed;
            --  Haul_Load starts with the nearest stack to the head.
            --  Replace just that outward walk from the bed.
            if From_Head < Nearest then
               Nearest := From_Head;
               First := From_Head - From_Bed;
            end if;
         end;
      end loop;
      return Load + First + Flat_Dist (Stop, Bed)
        + Float (2 * N - 1) * Flat_Dist (Bed, Door) + Flat_Dist (Door, Stop);
   end Handling_M;

   --  Defer the stock survey and route workspace until a worker,
   --  a staffed house and enough timber are all available.
   function Find_Work (I, Stock : Positive) return Boolean is
      M : Member renames Band (I);
      type Source is record
         Blocked : Boolean := False;
         Count : Natural := 0;
         Place : Vec3;
         Logs : Reserved_Logs := [others => 0];
      end record;
      Stores : array (1 .. N_Zones) of Source;
      Attempts : Natural := 0;
      Route : Castle.Nav.Route;

      --  Keep the nearest cartful to the loading place at each
      --  lumber yard. Keep a matching count for the camp's walkers
      --  even when no loading stand there could take a cart.
      procedure Count (Cl, Z : Positive) is
         S : Source renames Stores (Z);
         Along : Vec3;
         J : Positive := 1;
      begin
         if Z = Camp_Zone_N then
            S.Place := Camp_At;
         elsif S.Blocked or else (S.Count = 0 and then not Zone_Stand (Z, Cells (Cl).Centre, S.Place, Along)) then
            S.Blocked := True;
            return;
         end if;
         while J <= S.Count and then Flat_Dist (Cells (S.Logs (J)).Centre, S.Place) <= Flat_Dist (Cells (Cl).Centre, S.Place) loop
            J := J + 1;
         end loop;
         for L in 1 .. Cells (Cl).Count - Cells (Cl).Outgoing loop
            exit when J > Cart_Loads;
            S.Count := Natural'Min (S.Count + 1, Cart_Loads);
            S.Logs (J + 1 .. S.Count) := S.Logs (J .. S.Count - 1);
            S.Logs (J) := Cl;
            J := J + 1;
         end loop;
      end Count;

      function Try_Site (Site, Want : Positive) return Boolean is
         Door : constant Vec3 := House_Drop (Site);
         Distance : Float := Float'Last;
         Pile : Natural := 0;
         P, A : Vec3;
         Trip : Early_Trip;
      begin
         --  A remaining singleton at a depleted yard must not hide
         --  another with enough timber for the job.
         for Z in Stores'Range loop
            if Z /= Camp_Zone_N and then Stores (Z).Count >= Haul_Cart_Least then
               for J in 1 .. Stores (Z).Count loop
                  declare
                     D : constant Float := Flat_Dist (Cells (Stores (Z).Logs (J)).Centre, Door);
                  begin
                     if D < Distance then
                        Pile := Z;
                        Distance := D;
                     end if;
                  end;
               end loop;
            end if;
         end loop;
         if Pile = 0 then
            return False;
         end if;
         --  The cost comparison is against logs the builders can
         --  actually fetch. Do not start a distant team when an
         --  entire equivalent load lies closer at camp.
         if Camp_Zone_N in Stores'Range then
            declare
               Camp : Source renames Stores (Camp_Zone_N);
               Closer : Natural := 0;
            begin
               for J in 1 .. Camp.Count loop
                  if Flat_Dist (Cells (Camp.Logs (J)).Centre, Door) < Distance then
                     Closer := Closer + 1;
                  end if;
               end loop;
               if Closer >= Positive'Min (Want, Stores (Pile).Count) then
                  return False;
               end if;
            end;
         end if;
         for K in reverse 1 .. Natural'Min (N_Carts, N_Horses) loop
            declare
               C : Cart_Rec renames Carts (K);
               H : Horse_Rec renames Horses (K);
               N : constant Positive := Positive'Min (Want, Stores (Pile).Count);
               Walk : constant Float := Float (2 * N - 1) * Distance / M.Speed;
               Home_M : Float;
               function Cart_Time (Tow_M, Carry_M : Float) return Float is
                 ((Flat_Dist (M.Pos, H.P) + Flat_Dist (H.P, C.P) * 2.0 + 2.0 * (Cart_Back_M + 1.5)
                   + Flat_Dist (C.P, P) + Tow_M) / Arrival_Pace
                  + Back_In_S + Float (N) * (Take_S + Store_S) + Carry_M / M.Speed);
            begin
               if Free_To_Haul (K) and then C.Loads = 0 and then C.Stew = 0 and then C.Slant = 0
                 and then H.Here and then H.Cart = 0 and then H.Night = 0 and then H.Rider = 0 and then H.Rail = K
                 and then H.P = H.Stand and then not Led (K) and then not Stand_Held (C.P, 0)
                 and then Zone_Stand (Pile, C.P, P, A)
                 --  Keep short jobs out of the route search altogether.
                 and then Walk > Cart_Time (Flat_Dist (P, Door) + Flat_Dist (Door, C.P),
                                            Float (2 * N) * (Cart_Back_M + 2.0))
               then
                  Attempts := Attempts + 1;
                  Retry_Early := Tick_N + Retry_Ticks;
                  Trip := (Cart => K, Berth => C.P, Post => H.P, Turn => C.Turn, others => <>);
                  Trip.Logs (1 .. N) := Stores (Pile).Logs (1 .. N);
                  if Find_Stop (Before_Shafts (P + A * Cart_Back_M), A, Site, Trip, Route, Home_M)
                    and then Walk > Cart_Time (Castle.Nav.Length (Route) + Home_M, Handling_M (Trip, N, P, Door, Route))
                    and then Go_Stable_Cart (I, K, P, A, Pile, Haul_Kind => 3, Haul_Site => Site, Draft => K)
                  then
                     if M.State = Leading then
                        for L in Trains'Range loop
                           if Trains (L).Leader = I then
                              Trip.Slot := L;
                              exit;
                           end if;
                        end loop;
                        Loan := Trip;
                        Deliver_Trips_N := Deliver_Trips_N + 1;
                        Retry_Early := 0;
                        for L of Loan.Logs (1 .. N) loop
                           Cells (L).Outgoing := Cells (L).Outgoing + 1;
                        end loop;
                     end if;
                     return True;
                  end if;
                  exit when Attempts >= 2;
               end if;
            end;
         end loop;
         return False;
      end Try_Site;
   begin
      for Cl in 1 .. N_Cells loop
         declare
            Z : constant Natural := Cells (Cl).Zone;
         begin
            if (Open_Pile (Z) or else (Z /= 0 and then Z = Camp_Zone_N and then not Zones (Z).Leaving))
              and then Timber (Cl, Z) and then Cells (Cl).Count > Cells (Cl).Outgoing
              and then not Failed (M, Cell_Base + Cl)
            then
               Count (Cl, Z);
            end if;
         end;
      end loop;
      for H in 1 .. N_Houses loop
         exit when Attempts >= 2;
         if Open_Site (H) and then House_Short (H, Wood) >= Haul_Cart_Least and then Builders_At (H) > 0 then
            declare
               Short : constant Integer := House_Short (H, Wood) - Coming_On_Foot (H, Wood);
            begin
               if Short >= Haul_Cart_Least and then Try_Site (H, Positive'Min (Stock, Short)) then
                  return True;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Find_Work;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Hour : constant Float := Float (Now_Hours - 24.0 * Long_Float'Floor (Now_Hours / 24.0));
      Stock : Natural;
   begin
      if Loan.Slot /= 0 or else Tick_N < Retry_Early or else not Full_Caravan
        or else M.State /= Idle or else Mount_Of (I) /= 0 or else M.Parcel.Recipient /= 0
        or else Is_Hand (I) or else Is_Carpenter (I) or else Is_Keeper (I)
        or else not Can_Work (I) or else M.Carried > 0 or else M.Parcel.In_Hand or else M.Site > 0
        or else M.Job = Cook or else M.Use_For /= For_Store or else M.Gear /= EQ.Empty
        or else Hungry (I) or else Getting_Hungry (M) or else Thirsty (I)
        or else Hour < Wake_Hour + 0.5 or else Hour > Bed_Hour - 3.0 or else Failed (M, Haul_Fail)
      then
         return False;
      end if;
      if Loan.Cart > 0 then
         return Rejoin (I);
      elsif not Early_On or else not Camp_Built or else Last_Early = Tick_N or else N_Houses = 0 or else N_Horses = 0
        or else not Deliveries_On or else not Haul_Carts_On
        or else not Stable_Carts_On or else not Cart_Ways_On or else not Cart_Tracks_On or else not Cargo_Steps
        or else Stable_In_Service (Stable) or else Staged_Any
      then
         return False;
      end if;
      Last_Early := Tick_N;
      if not (for some Z in 1 .. N_Zones => Open_Pile (Z))
        or else not (for some H in 1 .. N_Houses => Open_Site (H)
                     and then House_Short (H, Wood) >= Haul_Cart_Least and then Builders_At (H) > 0)
      then
         return False;
      end if;
      Stock := Natural'Min (Cart_Loads, Free_For_Building (Wood));
      if Stock < Haul_Cart_Least or else not Loose_Timber.Room_For_Drop then
         return False;
      end if;
      return Find_Work (I, Stock);
   end Offer;
end Early_Hauls;
