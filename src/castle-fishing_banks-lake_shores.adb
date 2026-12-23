with Castle.Dims;   use Castle.Dims;
with Castle.Fields; use Castle.Fields;

package body Castle.Fishing_Banks.Lake_Shores is
   use Castle.Math;
   use Castle.Maps;
   use type Castle.Nav.Outcome;
   package Nav renames Castle.Nav;

   function Feedback (Result : Verdict) return String is
     (case Result is
         when Suitable      => "Dry hut site facing a lake",
         when Beyond_Map    => "Keep the whole lot inside the map",
         when Unheld        => "Ground here has not been surveyed",
         when No_Lake       => "Face the hut towards a nearby lake or pond",
         when Running_Water => "This is a stream or river. A fishing hut needs a lake or pond",
         when Thin_Water    => "Choose deeper water connected to the lake",
         when High_Bank     => "The shore is too high above the lake",
         when Uneven_Bank   => "Choose a flatter stretch of shore",
         when No_Cast       => "Leave room beyond the frontage to stand and cast",
         when Wet_Site      => "Keep the whole lot and its frontage dry",
         when Steep_Site    => "Choose gentler ground for the hut and its frontage",
         when Obstruction   => "Clear the lot and its frontage first",
         when Moved         => "The ground or the water level has changed",
         when No_Approach   => "No walk to the fishing place",
         when No_Return     => "No walk back from the fishing place");

   function Bank_Verdict (F : Finding) return Verdict is
     (case F is
         when Ready        => Suitable,
         when Off_Map      => Beyond_Map,
         when Unknown      => Unheld,
         when No_Water     => No_Lake,
         when Wrong_Water  => Running_Water,
         when Too_Shallow  => Thin_Water,
         when Too_High     => High_Bank,
         when Too_Steep    => Uneven_Bank,
         when No_Room      => No_Cast,
         when Changed      => Moved,
         when No_Path      => No_Approach);

   Half : constant := Lot_M * 0.5;
   Front : constant := Half + Front_M;
   function Snap (N : Float) return Float is (Float'Floor (N * 4.0 + 0.5) * 0.25);

   --  Keep the landing between the hut and the lake. A central door
   --  opens on the working strip. The strip can be a path, the lot cannot.
   function Plot (S : in out Site; Within : Nav.Region; Built : Boolean) return Verdict is
      X : constant Integer := Cell (S.Landing.X);
      Y : constant Integer := Cell (S.Landing.Y);
      L : constant Reading := Read (X, Y, Within);
      Span : constant Float := abs S.U.X + abs S.U.Y;
      Margin : constant Float := 0.5 * Nav.Cell_M * Span;
      Reach : constant Integer := Integer (Float'Ceiling (Front * Span / Nav.Cell_M)) + 1;
      I0 : constant Integer := Cell (S.Centre.X);
      J0 : constant Integer := Cell (S.Centre.Y);
      Lo : Integer := L.Lo;
      Hi : Integer := L.Hi;
      Roof : constant Integer := L.Hi + Integer (Float'Ceiling (Roof_M * 4.0));
      Head : constant Integer := L.Hi + Front_Step_B + Integer (Float'Ceiling (Sweep_M * 4.0));
   begin
      if L.Status = Unknown then
         return Unheld;
      elsif L.Status /= Ready then
         return Obstruction;
      elsif L.Wet or else L.High < S.Stand.Target.Z then
         return Wet_Site;
      elsif L.Hi - L.Lo > Front_Step_B then
         return Steep_Site;
      end if;
      S.Centre.Z := Float (L.Hi) * 0.25;
      S.Landing.Z := S.Centre.Z;
      --  Include every half-metre cell touching the turned lot. Testing
      --  just the cell centres can lose a corner or part of a diagonal.
      for I in I0 - Reach .. I0 + Reach loop
         for J in J0 - Reach .. J0 + Reach loop
            declare
               Offset : constant Vec3 := (Middle (I), Middle (J), 0.0) - S.Centre;
               U : constant Float := Dot (Offset, S.U);
               V : constant Float := Dot (Offset, S.V);
               Strip : constant Boolean := V < -Half + Margin;
               Lot   : constant Boolean := V > -Half - Margin;
               R : Reading;
            begin
               if abs U < Half + Margin and then V > -Front - Margin and then V < Half + Margin
                 and then (not Built or else Strip)
               then
                  R := Read (I, J, Within, Allow_Path => Built or else not Lot,
                             Clear_To => (if Lot and then not Built then Roof else Head));
                  if R.Status = Unknown then
                     return Unheld;
                  elsif R.Status /= Ready then
                     return Obstruction;
                  elsif R.Wet then
                     return Wet_Site;
                  end if;
                  Lo := Integer'Min (Lo, R.Lo);
                  Hi := Integer'Max (Hi, R.Hi);
                  if Hi - Lo > Grade_B
                    or else (Strip and then (R.Lo < L.Hi - Front_Step_B or else R.Hi > L.Hi + Front_Step_B))
                  then
                     return Steep_Site;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      return Suitable;
   end Plot;

   --  In addition to a real source under the float, require another
   --  half metre of open lake sharing an edge on the outward side. A
   --  puddle left on an old lake bed cannot support the fishing place.
   function Connected (W : World; P : Spot; Within : Nav.Region) return Finding is
      X : constant Integer := Cell (P.Feet.X);
      Y : constant Integer := Cell (P.Feet.Y);
      A : constant Integer := Cell (P.Target.X);
      B : constant Integer := Cell (P.Target.Y);
      Steps : constant Positive := Integer'Max (abs (A - X), abs (B - Y));
      Dx : constant Integer := (A - X) / Steps;
      Dy : constant Integer := (B - Y) / Steps;
      Wet, Unseen : Boolean := False;

      function Open (I, J : Integer) return Boolean is
         R : Reading;
      begin
         if not Held (I, J, Within) then
            Unseen := True;
            return False;
         elsif W.Kind (Idx (I / 2, J / 2)) /= Lake then
            return False;
         end if;
         R := Read (I, J, Within);
         Unseen := Unseen or else R.Status = Unknown;
         return R.Status = Ready and then R.Source and then R.Depth >= Min_Depth_M
           and then R.Low >= P.Target.Z - 0.25 and then R.High <= P.Target.Z + 0.25;
      end Open;
   begin
      for N in 1 .. Steps - 1 loop
         declare
            R : constant Reading := Read (X + N * Dx, Y + N * Dy, Within);
         begin
            if R.Status /= Ready then
               return R.Status;
            elsif (Wet and then not R.Wet) or else R.Low < P.Target.Z - 0.25 then
               return Too_Shallow;
            end if;
            Wet := R.Wet;
         end;
      end loop;
      if (Dx /= 0 and then Open (A + Dx, B)) or else (Dy /= 0 and then Open (A, B + Dy)) then
         return Ready;
      end if;
      return (if Unseen then Unknown else Too_Shallow);
   end Connected;

   function Layout (X, Y, Z : Float; Way : Front_Way) return Site is
      S : Site;
      type Edges is array (1 .. 2) of Float;
   begin
      if not On_Map (X, Y) then
         return (Result => Beyond_Map, others => <>);
      end if;
      S.Centre := (Snap (X), Snap (Y), Z);
      S.Way := Way;
      S.U := Normalize ((Float (Dir_DX (Flow_Dir (Way))), Float (Dir_DY (Flow_Dir (Way))), 0.0));
      S.V := (-S.U.Y, S.U.X, 0.0);
      for A of Edges'(-Half, Half) loop
         for D of Edges'(-Front, Half) loop
            declare
               Q : constant Vec3 := S.Centre + S.U * A + S.V * D;
            begin
               if not On_Map (Q.X, Q.Y) then
                  return (Result => Beyond_Map, others => <>);
               end if;
            end;
         end loop;
      end loop;
      declare
         Door : constant Vec3 := S.Centre - S.V * (Half + Front_M * 0.5);
      begin
         S.Landing := (Middle (Cell (Door.X)), Middle (Cell (Door.Y)), Z);
      end;
      S.Result := Suitable;
      return S;
   end Layout;

   function Fits_Front (S : Site; P : Spot) return Boolean is
      Offset : constant Vec3 := P.Feet - S.Centre;
      Line : constant Vec3 := P.Target - P.Feet;
      --  A diagonal step has two full cell offsets. Include the
      --  shoulders on that step and the last half cell of ground.
      Dir : constant Vec3 := Line * (1.0 / Float'Max (abs Line.X, abs Line.Y));
      Margin : constant Float := 0.5 * Nav.Cell_M * (abs S.U.X + abs S.U.Y);
      Back : constant Float := -Dot (Dir, S.V) * Step_Back_M + abs Dot (Dir, S.U) * Nav.Cell_M;
   begin
      --  A step back still leaves the working strip clear. Face
      --  the lake within 45 degrees of the outward normal.
      if abs Dot (Offset, S.U) > Half - Step_Back_M or else -Dot (Offset, S.V) < Front + Back + Margin
        or else -Dot (Line, S.V) < abs Dot (Line, S.U)
      then
         return False;
      end if;
      return True;
   end Fits_Front;

   function Restore (Centre : Vec3; Way : Front_Way; Stand : Spot) return Site is
      S : Site;
   begin
      if not Way'Valid or else Centre.Z not in 0.25 .. Float (Height_M) - Roof_M
        or else Centre.Z * 4.0 /= Float'Floor (Centre.Z * 4.0)
      then
         return (Result => Moved, others => <>);
      end if;
      S := Layout (Centre.X, Centre.Y, Centre.Z, Way);
      if S.Result /= Suitable or else S.Centre /= Centre then
         return (Result => Moved, others => <>);
      end if;
      declare
         Aim : constant Vec3 := Centre - S.V * Bank_Offset_M;
      begin
         if not Sound_Cast (Aim.X, Aim.Y, Stand, Still => True) or else not Fits_Front (S, Stand) then
            return (Result => Moved, others => <>);
         end if;
      end;
      S.Stand := Stand;
      return S;
   end Restore;

   function Measure (W : World; X, Y : Float; Way : Front_Way; Within : Nav.Region;
                     Exact : access constant Site := null; Built : Boolean := False) return Site is
      S : Site;
      Aim : Vec3;
      Shore : Bank;

      function Fits (P : Spot) return Finding is
        (if Fits_Front (S, P) then Connected (W, P, Within) else No_Room);
   begin
      S := Layout (X, Y, 0.0, Way);
      if S.Result /= Suitable then
         return S;
      end if;
      if not Held (Cell (S.Centre.X), Cell (S.Centre.Y), Within) then
         S.Result := Unheld;
         return S;
      end if;
      Aim := S.Centre - S.V * Bank_Offset_M;
      if not On_Map (Aim.X, Aim.Y) then
         return (Result => Beyond_Map, others => <>);
      end if;
      if Exact = null then
         Shore := Probe (W, Aim.X, Aim.Y, Within, Lake_Test => Fits'Access);
      else
         declare
            P : aliased constant Spot := Exact.Stand;
            Reach : constant := Integer (Radius_M / Nav.Cell_M);
         begin
            if not On_Map (P.Feet.X, P.Feet.Y) or else not On_Map (P.Target.X, P.Target.Y)
              or else (Cell (P.Feet.X) - Cell (Aim.X)) ** 2 + (Cell (P.Feet.Y) - Cell (Aim.Y)) ** 2 > Reach ** 2
            then
               return (Result => Moved, others => <>);
            end if;
            Shore := Probe (W, P.Feet.X, P.Feet.Y, Within, P'Access, Fits'Access);
         end;
      end if;
      if Shore.Result /= Ready then
         S.Result := Bank_Verdict (Shore.Result);
         return S;
      end if;
      S.Stand := Shore.Rods (1);
      S.Result := Plot (S, Within, Built);
      return S;
   end Measure;

   function Survey (W : World; X, Y : Float; Way : Front_Way; Within : Nav.Region) return Site is
     (Measure (W, X, Y, Way, Within));

   function Confirm (W : World; S : Site; Within : Nav.Region; Built : Boolean := False) return Verdict is
      Original : aliased constant Site := S;
      Candidate : Site;
   begin
      if S.Result /= Suitable or else not S.Way'Valid then
         return Moved;
      end if;
      Candidate := Measure (W, S.Centre.X, S.Centre.Y, S.Way, Within, Original'Access, Built);
      if Candidate.Result = Suitable and then Candidate /= S then
         return Moved;
      end if;
      return Candidate.Result;
   end Confirm;

   --  Nav's dry route uses the ground map. Check live water over the
   --  whole of each straightened leg too, including diagonal corners.
   --  Only the short walk between landing and stand ever comes here.
   function Dry (Route : Nav.Route; Within : Nav.Region) return Boolean is
      Half_Cell : constant := Nav.Cell_M * 0.5;
   begin
      if Route.Pts (Route.N).D > Bank_Walk_M then
         return False;
      end if;
      for K in 2 .. Route.N loop
         declare
            A : Vec3 renames Route.Pts (K - 1).P;
            B : Vec3 renames Route.Pts (K).P;
            R : Reading;
         begin
            for I in Cell (Float'Min (A.X, B.X)) .. Cell (Float'Max (A.X, B.X)) loop
               for J in Cell (Float'Min (A.Y, B.Y)) .. Cell (Float'Max (A.Y, B.Y)) loop
                  if not Nav.Clear_Of (A, B, ((Middle (I), Middle (J), 0.0), (1.0, 0.0, 0.0), Half_Cell, Half_Cell))
                  then
                     R := Read (I, J, Within);
                     if R.Status /= Ready or else R.Wet then
                        return False;
                     end if;
                  end if;
               end loop;
            end loop;
         end;
      end loop;
      return True;
   end Dry;

   procedure Both_Ways
     (W : World; S : Site; A, B : Vec3; Within : Nav.Region; There, Back : out Nav.Route;
      Result : out Verdict; Budget : Positive; Weight : Float; Built, Local : Boolean)
   is
      Walls : constant Nav.Footprint := (S.Centre, S.U, Hut_M * 0.5 + 0.25, Hut_M * 0.5 + 0.25);
      function Walk (P, Q : Vec3; Route : out Nav.Route) return Boolean is
      begin
         Route := Nav.Plan (P, Q, Budget => Budget, Weight => Weight, Within => Within, Refuse => True,
                            Wade => (if Local then 0 else Nav.Wade_B), Avoid => Walls);
         return Route.Result = Nav.Found and then Route.N > 0 and then Route.Pts (1).P = P
           and then Route.Pts (Route.N).P = Q and then (not Local or else Dry (Route, Within));
      end Walk;
   begin
      Result := Confirm (W, S, Within, Built);
      if Result = Suitable then
         if not On_Map (A.X, A.Y) or else A.Z not in 0.25 .. Float (Height_M) then
            Result := Beyond_Map;
         elsif not Held (Cell (A.X), Cell (A.Y), Within) then
            Result := Unheld;
         elsif not Walk (A, B, There) then
            Result := No_Approach;
         elsif not Walk (B, A, Back) then
            Result := No_Return;
         else
            return;
         end if;
      end if;
      There := (others => <>);
      Back := (others => <>);
   end Both_Ways;

   procedure Approach
     (W : World; S : Site; Within : Nav.Region; To_Water, To_Door : out Nav.Route; Result : out Verdict;
      Budget : Positive := 512; Built : Boolean := False) is
   begin
      Both_Ways (W, S, S.Landing, S.Stand.Feet, Within, To_Water, To_Door, Result, Budget,
                 Nav.Heuristic_Weight, Built, True);
   end Approach;

   procedure Village_Access
     (W : World; S : Site; From : Vec3; Within : Nav.Region;
      To_Hut, Home : out Nav.Route; Result : out Verdict; Budget : Positive := 12_000;
      Weight : Float := Nav.Heuristic_Weight; Built : Boolean := False) is
   begin
      Both_Ways (W, S, From, S.Landing, Within, To_Hut, Home, Result, Budget, Weight, Built, False);
   end Village_Access;

   function Work_Footing (P : Vec3; Within : Nav.Region; Row : out Integer) return Verdict is
   begin
      Row := 0;
      if not On_Map (P.X, P.Y) then
         return Beyond_Map;
      end if;
      declare
         X : constant Integer := Cell (P.X);
         Y : constant Integer := Cell (P.Y);
         R : constant Reading := Read (X, Y, Within);
      begin
         if R.Status = Unknown then
            return Unheld;
         elsif R.Status /= Ready then
            return Obstruction;
         elsif R.Wet then
            return Wet_Site;
         elsif R.Hi - R.Lo > Nav.Climb_B then
            return Steep_Site;
         elsif Read (X, Y, Within, Clear_To => R.Hi + Nav.Head_B).Status /= Ready then
            return Obstruction;
         end if;
         Row := R.Hi;
         return Suitable;
      end;
   end Work_Footing;
end Castle.Fishing_Banks.Lake_Shores;
